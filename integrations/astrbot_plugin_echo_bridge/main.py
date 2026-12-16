"""Project ECHO Bridge plugin for AstrBot 4.x.

Provides a loopback-only (127.0.0.1) HTTP bridge between AstrBot (QQ + memories)
and local Project ECHO Desktop / headless CLI:
- Read-only aggregation of AstrBot memories (private_companion + amadeus_notebook)
- Bidirectional sync of Project ECHO local memories back into AstrBot LLM context
- QQ private + group (@bot) event stream with coexist (default) and heartbeat-guarded
  takeover modes, plus outbound QQ messaging via AstrBot's active platform adapter.
"""
from __future__ import annotations

import asyncio
from pathlib import Path
from typing import Any

from astrbot.api import AstrBotConfig, logger
from astrbot.api.event import AstrMessageEvent, MessageChain, filter
from astrbot.api.message_components import At
from astrbot.api.provider import ProviderRequest
from astrbot.api.star import Context, Star
from astrbot.core.star.star_tools import StarTools

from .bridge_store import BridgeStore
from .http_server import EchoBridgeServer


class EchoBridgePlugin(Star):
    def __init__(self, context: Context, config: AstrBotConfig):
        super().__init__(context)
        self.config = config
        self.data_dir = Path(StarTools.get_data_dir("astrbot_plugin_echo_bridge"))
        self.astrbot_data_dir = self.data_dir.parent.parent
        self.store = BridgeStore(self.data_dir, self.astrbot_data_dir)
        self.server = EchoBridgeServer(
            store=self.store,
            port=int(self.config.get("bind_port", 6189) or 6189),
            initial_config={
                "mode": self.config.get("default_mode", "coexist"),
                "qq_platform_id": self.config.get("qq_platform_id", "napcat"),
                "allow_users": self.config.get("allow_users", ""),
                "allow_groups": self.config.get("allow_groups", ""),
                "group_require_at": self.config.get("group_require_at", True),
                "inject_echo_memories": self.config.get("inject_echo_memories", True),
                "inject_in_groups": self.config.get("inject_in_groups", False),
                "max_inject_items": self.config.get("max_inject_items", 12),
                "max_inject_chars": self.config.get("max_inject_chars", 1200),
            },
            send_qq_callback=self._send_qq_message,
            platform_info_callback=self._collect_platform_info,
        )

    async def initialize(self):
        if not bool(self.config.get("enabled", True)):
            logger.info("[EchoBridge] 插件已配置为禁用状态，跳过启动本地桥接服务。")
            return
        try:
            port = await self.server.start()
            logger.info(
                "[EchoBridge] 本地桥接已启动：http://127.0.0.1:%d（仅本机回环，令牌路径：%s）",
                port,
                self.store.token_path,
            )
        except Exception as err:
            logger.error("[EchoBridge] 启动本地桥接失败: %s", err)

    async def terminate(self):
        try:
            await self.server.stop()
            logger.info("[EchoBridge] 本地桥接已关闭。")
        except Exception as err:
            logger.error("[EchoBridge] 关闭本地桥接失败: %s", err)

    def _enabled(self) -> bool:
        return bool(self.config.get("enabled", True))

    def _collect_platform_info(self) -> dict[str, Any]:
        items = []
        try:
            pm = getattr(self.context, "platform_manager", None)
            if pm is not None:
                for inst in getattr(pm, "platform_insts", []) or []:
                    meta = inst.meta() if hasattr(inst, "meta") else None
                    items.append(
                        {
                            "id": getattr(meta, "id", "") if meta else "",
                            "name": getattr(meta, "name", "") if meta else "",
                        }
                    )
        except Exception:
            pass
        return {
            "active": items,
            "default_qq_platform_id": self.server.config.get("qq_platform_id", "napcat"),
        }

    async def _send_qq_message(self, umo: str, text: str) -> bool:
        chain = MessageChain().message(text)
        result = await self.context.send_message(umo, chain)
        return bool(result)

    @staticmethod
    def _is_qq_event(event: AstrMessageEvent) -> bool:
        pname = str(event.get_platform_name() or "").lower()
        pid = str(event.get_platform_id() or "").lower()
        return (
            pname in ("aiocqhttp", "qq_official", "qq_official_webhook")
            or "qq" in pname
            or "napcat" in pid
            or "onebot" in pid
        )

    @staticmethod
    def _detect_at_bot(event: AstrMessageEvent) -> bool:
        if bool(getattr(event, "is_at_or_wake_command", False)):
            return True
        self_id = str(event.get_self_id() or "")
        try:
            for seg in event.get_messages() or []:
                if isinstance(seg, At) or getattr(seg, "type", "") == "At":
                    qq_val = str(getattr(seg, "qq", "") or "")
                    if qq_val and (not self_id or qq_val == self_id):
                        return True
        except Exception:
            pass
        return False

    @filter.event_message_type(filter.EventMessageType.ALL, priority=50)
    async def on_qq_message(self, event: AstrMessageEvent):
        if not self._enabled() or not self._is_qq_event(event):
            return
        text = str(event.get_message_str() or "").strip()
        if not text:
            return
        sender_id = str(event.get_sender_id() or "")
        self_id = str(event.get_self_id() or "")
        if self_id and sender_id == self_id:
            return

        is_private = bool(event.is_private_chat())
        chat_type = "private" if is_private else "group"
        group_id = "" if is_private else str(event.get_group_id() or "")
        sender_name = str(event.get_sender_name() or sender_id)
        platform_id = str(event.get_platform_id() or self.server.config.get("qq_platform_id") or "napcat")
        umo = str(event.unified_msg_origin or "")
        is_at = False if is_private else self._detect_at_bot(event)

        if not self.server.matches_filter(chat_type, sender_id, group_id, is_at):
            return

        # Keep AstrBot slash commands functioning even in takeover mode.
        is_slash_cmd = text.startswith("/")
        takeover = (not is_slash_cmd) and self.server.is_takeover_active()

        self.server.push_qq_event(
            direction="in",
            chat_type=chat_type,
            platform_id=platform_id,
            unified_msg_origin=umo,
            user_id=sender_id,
            sender_name=sender_name,
            group_id=group_id,
            text=text,
            is_at_bot=is_at,
            needs_reply=takeover,
        )

        if takeover:
            # Intercept AstrBot's default pipeline so Echo produces the single reply.
            event.stop_event()

    @filter.after_message_sent()
    async def on_astrbot_reply_sent(self, event: AstrMessageEvent):
        if not self._enabled() or not self._is_qq_event(event):
            return
        try:
            res = event.get_result()
            reply_text = res.get_plain_text().strip() if res and hasattr(res, "get_plain_text") else ""
        except Exception:
            reply_text = ""
        if not reply_text:
            return

        umo = str(event.unified_msg_origin or "")
        if self.server.was_recently_sent_by_echo(umo, reply_text):
            return

        is_private = bool(event.is_private_chat())
        chat_type = "private" if is_private else "group"
        sender_id = str(event.get_sender_id() or "")
        group_id = "" if is_private else str(event.get_group_id() or "")
        platform_id = str(event.get_platform_id() or self.server.config.get("qq_platform_id") or "napcat")
        is_at = False if is_private else self._detect_at_bot(event)

        if not self.server.matches_filter(chat_type, sender_id, group_id, is_at):
            return

        self.server.push_qq_event(
            direction="out",
            chat_type=chat_type,
            platform_id=platform_id,
            unified_msg_origin=umo,
            user_id=sender_id,
            sender_name="AstrBot",
            group_id=group_id,
            text=reply_text,
            is_at_bot=is_at,
            needs_reply=False,
        )

    @filter.on_llm_request()
    async def inject_echo_memories(self, event: AstrMessageEvent, req: ProviderRequest):
        if not self._enabled():
            return
        if not self.server.config.get("inject_echo_memories", True):
            return
        is_private = bool(event.is_private_chat())
        if not is_private and not self.server.config.get("inject_in_groups", False):
            return
        max_items = int(self.server.config.get("max_inject_items", 12))
        max_chars = int(self.server.config.get("max_inject_chars", 1200))
        try:
            block = await asyncio.to_thread(
                self.store.format_echo_memories_for_prompt,
                max_items,
                max_chars,
            )
        except Exception as err:
            logger.error("[EchoBridge] 读取 Echo 共享记忆失败: %s", err)
            return
        if block:
            req.system_prompt = (req.system_prompt or "") + block

    @filter.command("echo状态")
    async def cmd_echo_status(self, event: AstrMessageEvent):
        """查看 Project ECHO 本地桥接状态"""
        mem = await asyncio.to_thread(self.store.get_all_memories, True, True, True)
        counts = mem["counts"]
        mode = self.server.config.get("mode", "coexist")
        mode_zh = "共存联动" if mode == "coexist" else "Echo 接管白名单"
        online = "在线" if self.server.is_echo_online() else "离线"
        msg = (
            f"Project ECHO 桥接状态：\n"
            f"- 本地服务：127.0.0.1:{self.server.port}\n"
            f"- Echo 客户端：{online}（模式：{mode_zh}）\n"
            f"- 记忆统计：陪伴记忆 {counts['companion']} 条 / 手记本 {counts['notebook']} 条 / Echo 共享 {counts['echo']} 条"
        )
        yield event.plain_result(msg)
