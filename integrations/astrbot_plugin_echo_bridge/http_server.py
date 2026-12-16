"""Loopback-only HTTP bridge server for Project ECHO <-> AstrBot."""
from __future__ import annotations

import asyncio
import json
import time
from collections import deque
from datetime import datetime
from typing import Any, Awaitable, Callable

from aiohttp import web

from .bridge_store import BridgeStore, parse_id_list

HEARTBEAT_LEASE_SEC = 18.0
ECHO_OUT_DEDUPE_SEC = 12.0


class EchoBridgeServer:
    """Hosts a strictly loopback (127.0.0.1) JSON bridge API for Project ECHO."""

    def __init__(
        self,
        store: BridgeStore,
        port: int = 6189,
        initial_config: dict[str, Any] | None = None,
        send_qq_callback: Callable[[str, str], Awaitable[bool]] | None = None,
        platform_info_callback: Callable[[], dict[str, Any]] | None = None,
    ):
        self.store = store
        self.port = max(1024, min(65535, int(port)))
        self.send_qq_callback = send_qq_callback
        self.platform_info_callback = platform_info_callback

        cfg = dict(initial_config or {})
        overrides = self.store.load_runtime_overrides()
        cfg.update(overrides)
        self.config: dict[str, Any] = {
            "mode": cfg.get("mode", "coexist") if cfg.get("mode") in ("coexist", "takeover") else "coexist",
            "qq_platform_id": str(cfg.get("qq_platform_id") or "napcat").strip() or "napcat",
            "allow_users": parse_id_list(cfg.get("allow_users", [])),
            "allow_groups": parse_id_list(cfg.get("allow_groups", [])),
            "group_require_at": bool(cfg.get("group_require_at", True)),
            "inject_echo_memories": bool(cfg.get("inject_echo_memories", True)),
            "inject_in_groups": bool(cfg.get("inject_in_groups", False)),
            "max_inject_items": max(0, int(cfg.get("max_inject_items", 12))),
            "max_inject_chars": max(200, int(cfg.get("max_inject_chars", 1200))),
        }

        self._events: deque[dict[str, Any]] = deque(maxlen=250)
        self._seq: int = 0
        self._last_heartbeat_mono: float = 0.0
        self._client_kind: str = ""
        self._recent_echo_sends: deque[tuple[float, str, str]] = deque(maxlen=40)

        self._runner: web.AppRunner | None = None
        self._site: web.TCPSite | None = None
        self.started_at: str = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")

    # ---------- Runtime state helpers ----------

    def touch_heartbeat(self, client_kind: str = "desktop") -> None:
        self._last_heartbeat_mono = time.monotonic()
        self._client_kind = (client_kind or "desktop")[:32]

    def heartbeat_age_sec(self) -> float | None:
        if self._last_heartbeat_mono <= 0:
            return None
        return max(0.0, round(time.monotonic() - self._last_heartbeat_mono, 2))

    def is_echo_online(self) -> bool:
        age = self.heartbeat_age_sec()
        return age is not None and age <= HEARTBEAT_LEASE_SEC

    def is_takeover_active(self) -> bool:
        return self.config.get("mode") == "takeover" and self.is_echo_online()

    def matches_filter(self, chat_type: str, user_id: str, group_id: str, is_at_bot: bool) -> bool:
        if chat_type == "private":
            allow_u = self.config.get("allow_users") or []
            return (not allow_u) or (str(user_id) in allow_u)
        if chat_type == "group":
            allow_g = self.config.get("allow_groups") or []
            if allow_g and str(group_id) not in allow_g:
                return False
            if self.config.get("group_require_at", True) and not is_at_bot:
                return False
            return True
        return False

    def push_qq_event(
        self,
        *,
        direction: str,
        chat_type: str,
        platform_id: str,
        unified_msg_origin: str,
        user_id: str,
        sender_name: str,
        group_id: str,
        text: str,
        is_at_bot: bool = False,
        needs_reply: bool = False,
    ) -> dict[str, Any]:
        self._seq += 1
        evt = {
            "seq": self._seq,
            "timestamp": datetime.now().strftime("%Y-%m-%dT%H:%M:%S"),
            "direction": direction,
            "chat_type": chat_type,
            "platform_id": platform_id,
            "unified_msg_origin": unified_msg_origin,
            "user_id": str(user_id or ""),
            "sender_name": str(sender_name or user_id or ""),
            "group_id": str(group_id or ""),
            "text": str(text or ""),
            "is_at_bot": bool(is_at_bot),
            "needs_reply": bool(needs_reply),
        }
        self._events.append(evt)
        return evt

    def note_echo_sent(self, umo: str, text: str) -> None:
        self._recent_echo_sends.append((time.monotonic(), umo, text.strip()))

    def was_recently_sent_by_echo(self, umo: str, text: str) -> bool:
        now = time.monotonic()
        clean = text.strip()
        for ts, sent_umo, sent_text in list(self._recent_echo_sends):
            if now - ts <= ECHO_OUT_DEDUPE_SEC and sent_umo == umo and sent_text == clean:
                return True
        return False

    def get_events_after(self, after_seq: int = 0, limit: int = 50) -> list[dict[str, Any]]:
        cap = max(1, min(200, int(limit)))
        out = [e for e in self._events if e["seq"] > after_seq]
        return out[:cap]

    # ---------- HTTP lifecycle ----------

    def _extract_token(self, request: web.Request) -> str:
        tok = request.headers.get("X-Echo-Token", "").strip()
        if tok:
            return tok
        auth = request.headers.get("Authorization", "").strip()
        if auth.lower().startswith("bearer "):
            return auth[7:].strip()
        return ""

    def _require_auth(self, request: web.Request) -> web.Response | None:
        if not self.store.verify_token(self._extract_token(request)):
            return web.json_response({"ok": False, "error": "unauthorized"}, status=401)
        return None

    def build_app(self) -> web.Application:
        app = web.Application()
        app.router.add_get("/health", self._handle_health)
        app.router.add_get("/v1/status", self._handle_status)
        app.router.add_get("/v1/memories", self._handle_get_memories)
        app.router.add_post("/v1/memories/sync", self._handle_sync_memories)
        app.router.add_post("/v1/config", self._handle_update_config)
        app.router.add_post("/v1/heartbeat", self._handle_heartbeat)
        app.router.add_get("/v1/qq/events", self._handle_get_events)
        app.router.add_post("/v1/qq/send", self._handle_send_qq)
        return app

    async def start(self) -> int:
        self.store.ensure_token()
        app = self.build_app()
        self._runner = web.AppRunner(app, access_log=None)
        await self._runner.setup()
        # Strictly loopback-only so local memories/QQ bridge are never reachable on LAN.
        self._site = web.TCPSite(self._runner, host="127.0.0.1", port=self.port)
        await self._site.start()
        return self.port

    async def stop(self) -> None:
        if self._runner is not None:
            await self._runner.cleanup()
            self._runner = None
            self._site = None

    # ---------- Route handlers ----------

    async def _handle_health(self, request: web.Request) -> web.Response:
        return web.json_response(
            {
                "ok": True,
                "plugin": "astrbot_plugin_echo_bridge",
                "version": "1.0.0",
                "port": self.port,
                "started_at": self.started_at,
            }
        )

    async def _handle_status(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        mem = await asyncio.to_thread(self.store.get_all_memories, True, True, True)
        targets = await asyncio.to_thread(self.store.get_recent_qq_targets, 12)
        pinfo = self.platform_info_callback() if self.platform_info_callback else {}
        return web.json_response(
            {
                "ok": True,
                "version": "1.0.0",
                "port": self.port,
                "started_at": self.started_at,
                "config": self.config,
                "echo_online": self.is_echo_online(),
                "takeover_active": self.is_takeover_active(),
                "heartbeat_age_sec": self.heartbeat_age_sec(),
                "client_kind": self._client_kind,
                "latest_seq": self._seq,
                "memory_counts": mem["counts"],
                "platforms": pinfo,
                "recent_targets": targets,
            }
        )

    async def _handle_get_memories(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        inc_comp = request.query.get("include_companion", "1") not in ("0", "false", "no")
        inc_nb = request.query.get("include_notebook", "1") not in ("0", "false", "no")
        inc_echo = request.query.get("include_echo", "0") in ("1", "true", "yes")
        data = await asyncio.to_thread(self.store.get_all_memories, inc_comp, inc_nb, inc_echo)
        return web.json_response({"ok": True, **data})

    async def _handle_sync_memories(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        try:
            body = await request.json()
        except Exception:
            return web.json_response({"ok": False, "error": "invalid_json"}, status=400)
        if not isinstance(body, dict):
            return web.json_response({"ok": False, "error": "invalid_body"}, status=400)
        persona_id = str(body.get("persona_id") or "claude")
        persona_name = str(body.get("persona_name") or persona_id)
        items = body.get("items")
        if not isinstance(items, list):
            return web.json_response({"ok": False, "error": "items_must_be_list"}, status=400)
        replace = bool(body.get("replace_persona", True))
        res = await asyncio.to_thread(self.store.sync_echo_memories, persona_id, items, persona_name, replace)
        return web.json_response({"ok": True, **res})

    async def _handle_update_config(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        try:
            body = await request.json()
        except Exception:
            return web.json_response({"ok": False, "error": "invalid_json"}, status=400)
        if not isinstance(body, dict):
            return web.json_response({"ok": False, "error": "invalid_body"}, status=400)
        saved = await asyncio.to_thread(self.store.save_runtime_overrides, body)
        self.config.update(saved)
        return web.json_response(
            {
                "ok": True,
                "config": self.config,
                "takeover_active": self.is_takeover_active(),
            }
        )

    async def _handle_heartbeat(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        client = "desktop"
        try:
            body = await request.json()
            if isinstance(body, dict) and body.get("client"):
                client = str(body["client"])
        except Exception:
            pass
        self.touch_heartbeat(client)
        return web.json_response(
            {
                "ok": True,
                "latest_seq": self._seq,
                "mode": self.config.get("mode", "coexist"),
                "takeover_active": self.is_takeover_active(),
            }
        )

    async def _handle_get_events(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        try:
            after = int(request.query.get("after", "0"))
        except ValueError:
            after = 0
        try:
            limit = int(request.query.get("limit", "50"))
        except ValueError:
            limit = 50
        self.touch_heartbeat(request.query.get("client", self._client_kind or "desktop"))
        events = self.get_events_after(after, limit)
        return web.json_response(
            {
                "ok": True,
                "latest_seq": self._seq,
                "events": events,
                "mode": self.config.get("mode", "coexist"),
                "takeover_active": self.is_takeover_active(),
            }
        )

    async def _handle_send_qq(self, request: web.Request) -> web.Response:
        denied = self._require_auth(request)
        if denied:
            return denied
        try:
            body = await request.json()
        except Exception:
            return web.json_response({"ok": False, "error": "invalid_json"}, status=400)
        if not isinstance(body, dict):
            return web.json_response({"ok": False, "error": "invalid_body"}, status=400)

        text = str(body.get("text") or "").strip()
        if not text or len(text) > 4000:
            return web.json_response({"ok": False, "error": "invalid_text"}, status=400)

        chat_type = str(body.get("chat_type") or "private").strip().lower()
        target_id = str(body.get("target_id") or "").strip()
        platform_id = str(body.get("platform_id") or self.config.get("qq_platform_id") or "napcat").strip()
        umo = str(body.get("unified_msg_origin") or "").strip()

        if not umo:
            if chat_type not in ("private", "group") or not target_id.isdigit():
                return web.json_response({"ok": False, "error": "invalid_target"}, status=400)
            msg_kind = "FriendMessage" if chat_type == "private" else "GroupMessage"
            umo = f"{platform_id}:{msg_kind}:{target_id}"
        else:
            if ":GroupMessage:" in umo:
                chat_type = "group"
                if not target_id:
                    target_id = umo.split(":GroupMessage:", 1)[1]
            elif ":FriendMessage:" in umo:
                chat_type = "private"
                if not target_id:
                    target_id = umo.split(":FriendMessage:", 1)[1]

        if self.send_qq_callback is None:
            return web.json_response({"ok": False, "error": "qq_sender_unavailable"}, status=503)

        self.note_echo_sent(umo, text)
        try:
            sent = await self.send_qq_callback(umo, text)
        except Exception as err:
            return web.json_response({"ok": False, "error": f"send_failed: {err}"}, status=502)
        if not sent:
            return web.json_response({"ok": False, "error": "platform_send_returned_false"}, status=502)

        evt = self.push_qq_event(
            direction="echo_out",
            chat_type=chat_type,
            platform_id=platform_id,
            unified_msg_origin=umo,
            user_id=target_id if chat_type == "private" else "",
            sender_name="ECHO",
            group_id=target_id if chat_type == "group" else "",
            text=text,
            is_at_bot=False,
            needs_reply=False,
        )
        return web.json_response({"ok": True, "unified_msg_origin": umo, "event": evt})
