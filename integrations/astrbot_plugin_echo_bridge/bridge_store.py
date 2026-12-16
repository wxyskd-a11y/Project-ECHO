"""Storage and read-only AstrBot memory aggregator for Project ECHO Bridge.

Zero dependency on AstrBot runtime imports so it can be unit-tested standalone
and invoked as an offline read-only fallback CLI.
"""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import hmac
import json
import os
import re
import secrets
import sqlite3
from datetime import datetime
from pathlib import Path
from typing import Any

MAX_MEMORY_CONTENT = 300
MAX_MEMORY_TAG = 24


def _clean_text(value: Any) -> str:
    if value is None:
        return ""
    text = str(value).strip()
    text = re.sub(r"[\r\n]+", " ", text)
    text = re.sub(r"[\x00-\x1f]+", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def _truncate(text: str, limit: int) -> str:
    clean = _clean_text(text)
    if len(clean) <= limit:
        return clean
    return clean[: max(1, limit - 1)].rstrip() + "…"


def _clean_tag(value: Any, fallback: str = "") -> str:
    raw = _clean_text(value).lstrip("#").strip()
    if not raw:
        raw = _clean_text(fallback).lstrip("#").strip()
    return raw[:MAX_MEMORY_TAG].strip()


def _normalize_iso(value: Any) -> str:
    raw = _clean_text(value)
    if not raw:
        return datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
    # Normalize ISO-like timestamps into Echo's yyyy-MM-ddTHH:mm:ss form when possible.
    m = re.match(r"^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2})", raw)
    if m:
        return f"{m.group(1)}T{m.group(2)}"
    return raw[:19]


def parse_id_list(value: Any) -> list[str]:
    if value is None:
        return []
    if isinstance(value, (list, tuple, set)):
        parts = [str(x).strip() for x in value]
    else:
        parts = re.split(r"[\s,;，；]+", str(value).strip())
    seen: set[str] = set()
    out: list[str] = []
    for p in parts:
        cleaned = re.sub(r"[^\w\-]", "", p)
        if cleaned and cleaned not in seen:
            seen.add(cleaned)
            out.append(cleaned)
    return out


def _open_ro_sqlite(db_path: Path) -> sqlite3.Connection:
    # URI read-only connection respects WAL and never creates or mutates foreign DBs.
    uri = db_path.resolve().as_uri() + "?mode=ro"
    con = sqlite3.connect(uri, uri=True, timeout=2.0)
    con.row_factory = sqlite3.Row
    return con


class BridgeStore:
    """Persists Echo-synced memories, runtime config, and token; reads AstrBot memory DBs read-only."""

    def __init__(self, data_dir: Path | str, astrbot_data_dir: Path | str | None = None):
        self.data_dir = Path(data_dir)
        self.data_dir.mkdir(parents=True, exist_ok=True)
        if astrbot_data_dir is not None:
            self.astrbot_data_dir = Path(astrbot_data_dir)
        else:
            # Default layout: <astrbot>/data/plugin_data/astrbot_plugin_echo_bridge -> <astrbot>/data
            self.astrbot_data_dir = self.data_dir.parent.parent
        self.db_path = self.data_dir / "bridge.sqlite3"
        self.token_path = self.data_dir / "bridge_token.txt"
        self._init_db()

    @contextmanager
    def _connect(self):
        con = sqlite3.connect(str(self.db_path), timeout=5.0)
        con.row_factory = sqlite3.Row
        con.execute("PRAGMA journal_mode=WAL;")
        try:
            yield con
            con.commit()
        except Exception:
            con.rollback()
            raise
        finally:
            con.close()

    def _init_db(self) -> None:
        with self._connect() as con:
            con.execute(
                """
                CREATE TABLE IF NOT EXISTS echo_memories (
                    persona_id TEXT NOT NULL,
                    id TEXT NOT NULL,
                    persona_name TEXT NOT NULL DEFAULT '',
                    content TEXT NOT NULL,
                    tag TEXT NOT NULL DEFAULT '',
                    pinned INTEGER NOT NULL DEFAULT 0,
                    updated_at TEXT NOT NULL DEFAULT '',
                    synced_at TEXT NOT NULL DEFAULT '',
                    PRIMARY KEY (persona_id, id)
                )
                """
            )
            con.execute(
                """
                CREATE TABLE IF NOT EXISTS runtime_config (
                    key TEXT PRIMARY KEY,
                    value_json TEXT NOT NULL,
                    updated_at TEXT NOT NULL DEFAULT ''
                )
                """
            )

    def ensure_token(self) -> str:
        if self.token_path.exists():
            existing = self.token_path.read_text(encoding="utf-8-sig").strip()
            if len(existing) >= 16:
                return existing
        token = secrets.token_hex(24)
        tmp = self.data_dir / f"bridge_token.{secrets.token_hex(4)}.tmp"
        tmp.write_text(token + "\n", encoding="utf-8")
        os.replace(tmp, self.token_path)
        return token

    def verify_token(self, candidate: str | None) -> bool:
        if not candidate:
            return False
        expected = self.ensure_token()
        return hmac.compare_digest(candidate.strip(), expected)

    def load_runtime_overrides(self) -> dict[str, Any]:
        out: dict[str, Any] = {}
        with self._connect() as con:
            for row in con.execute("SELECT key, value_json FROM runtime_config WHERE key != 'active_persona_id'"):
                try:
                    out[row["key"]] = json.loads(row["value_json"])
                except Exception:
                    pass
        return out

    def save_runtime_overrides(self, updates: dict[str, Any]) -> dict[str, Any]:
        now = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
        allowed = {
            "mode",
            "allow_users",
            "allow_groups",
            "group_require_at",
            "inject_echo_memories",
            "inject_in_groups",
            "qq_platform_id",
        }
        with self._connect() as con:
            for k, v in updates.items():
                if k not in allowed:
                    continue
                if k == "mode" and v not in ("coexist", "takeover"):
                    continue
                if k in ("allow_users", "allow_groups"):
                    v = parse_id_list(v)
                elif k in ("group_require_at", "inject_echo_memories", "inject_in_groups"):
                    v = bool(v)
                elif k == "qq_platform_id":
                    v = _clean_text(v)[:64]
                con.execute(
                    """
                    INSERT INTO runtime_config (key, value_json, updated_at)
                    VALUES (?, ?, ?)
                    ON CONFLICT(key) DO UPDATE SET value_json=excluded.value_json, updated_at=excluded.updated_at
                    """,
                    (k, json.dumps(v, ensure_ascii=False), now),
                )
        return self.load_runtime_overrides()

    # ---------- Read-only readers for AstrBot memory sources ----------

    def _companion_db_path(self) -> Path:
        return (
            self.astrbot_data_dir
            / "plugin_data"
            / "astrbot_plugin_private_companion"
            / "installations"
            / "main"
            / "runtime"
            / "companion-v2.sqlite3"
        )

    def _notebook_db_path(self) -> Path:
        return self.astrbot_data_dir / "plugin_data" / "astrbot_plugin_amadeus_notebook" / "notebook.db"

    def _core_db_path(self) -> Path:
        return self.astrbot_data_dir / "data_v4.db"

    def read_companion_memories(self) -> list[dict[str, Any]]:
        db_path = self._companion_db_path()
        if not db_path.exists():
            return []
        items: list[dict[str, Any]] = []
        con = _open_ro_sqlite(db_path)
        try:
            tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "memory_atoms" not in tables:
                return []
            rows = con.execute(
                """
                SELECT atom_id, namespace, subject, state, record_json, updated_at
                FROM memory_atoms
                WHERE state = 'active'
                ORDER BY updated_at DESC
                """
            ).fetchall()
            for row in rows:
                try:
                    rec = json.loads(row["record_json"] or "{}")
                except Exception:
                    rec = {}
                prop = rec.get("proposal") if isinstance(rec, dict) else {}
                if not isinstance(prop, dict):
                    prop = {}
                predicate = _clean_text(prop.get("predicate"))
                rep = _clean_text(prop.get("representation") or prop.get("statement") or prop.get("object"))
                if not rep:
                    continue
                if predicate and predicate not in rep[: len(predicate) + 4]:
                    body = f"{predicate}：{rep}"
                else:
                    body = rep
                content = _truncate(body, MAX_MEMORY_CONTENT)
                if not content:
                    continue
                items.append(
                    {
                        "source_id": f"astrbot:companion:{row['atom_id']}",
                        "source_kind": "companion",
                        "content": content,
                        "tag": _clean_tag("陪伴记忆"),
                        "pinned": False,
                        "updated_at": _normalize_iso(row["updated_at"]),
                    }
                )
        finally:
            con.close()
        return items

    def read_notebook_memories(self) -> list[dict[str, Any]]:
        db_path = self._notebook_db_path()
        if not db_path.exists():
            return []
        items: list[dict[str, Any]] = []
        con = _open_ro_sqlite(db_path)
        try:
            tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "entries" not in tables:
                return []
            rows = con.execute(
                """
                SELECT id, content, tag, mood, people, scope_type, group_id, pinned, updated_at, created_at
                FROM entries
                WHERE COALESCE(deleted, 0) = 0
                ORDER BY pinned DESC, updated_at DESC, id DESC
                """
            ).fetchall()
            for row in rows:
                text = _clean_text(row["content"])
                if not text:
                    continue
                people = _clean_text(row["people"])
                if people and people not in text:
                    text = f"{text}（相关：{people}）"
                content = _truncate(text, MAX_MEMORY_CONTENT)
                raw_tag = _clean_text(row["tag"])
                tag = _clean_tag(f"手记·{raw_tag}" if raw_tag else "手记", fallback="手记")
                items.append(
                    {
                        "source_id": f"astrbot:notebook:{row['id']}",
                        "source_kind": "notebook",
                        "content": content,
                        "tag": tag,
                        "pinned": bool(row["pinned"]),
                        "updated_at": _normalize_iso(row["updated_at"] or row["created_at"]),
                    }
                )
        finally:
            con.close()
        return items

    def list_echo_memories(self, persona_id: str | None = None) -> list[dict[str, Any]]:
        with self._connect() as con:
            if persona_id:
                rows = con.execute(
                    """
                    SELECT persona_id, id, persona_name, content, tag, pinned, updated_at
                    FROM echo_memories
                    WHERE persona_id = ?
                    ORDER BY pinned DESC, updated_at DESC, id ASC
                    """,
                    (persona_id,),
                ).fetchall()
            else:
                rows = con.execute(
                    """
                    SELECT persona_id, id, persona_name, content, tag, pinned, updated_at
                    FROM echo_memories
                    ORDER BY pinned DESC, updated_at DESC, id ASC
                    """
                ).fetchall()
        return [
            {
                "id": row["id"],
                "persona_id": row["persona_id"],
                "persona_name": row["persona_name"],
                "source_id": f"echo:{row['persona_id']}:{row['id']}",
                "source_kind": "echo",
                "content": row["content"],
                "tag": row["tag"],
                "pinned": bool(row["pinned"]),
                "updated_at": row["updated_at"],
            }
            for row in rows
        ]

    def sync_echo_memories(
        self,
        persona_id: str,
        items: list[dict[str, Any]],
        persona_name: str = "",
        replace_persona: bool = True,
    ) -> dict[str, int]:
        pid = _clean_text(persona_id) or "claude"
        pname = _clean_text(persona_name) or pid
        now = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
        normalized: list[tuple[str, str, str, str, str, int, str, str]] = []
        seen_ids: set[str] = set()
        for raw in items[:200]:
            if not isinstance(raw, dict):
                continue
            item_id = _clean_text(raw.get("id"))
            content = _truncate(raw.get("content", ""), MAX_MEMORY_CONTENT)
            if not item_id or not content or item_id in seen_ids:
                continue
            seen_ids.add(item_id)
            tag = _clean_tag(raw.get("tag", ""))
            pinned = 1 if raw.get("pinned") else 0
            updated = _normalize_iso(raw.get("updated_at"))
            normalized.append((pid, item_id, pname, content, tag, pinned, updated, now))

        with self._connect() as con:
            if replace_persona:
                con.execute("DELETE FROM echo_memories WHERE persona_id = ?", (pid,))
            for row in normalized:
                con.execute(
                    """
                    INSERT INTO echo_memories (persona_id, id, persona_name, content, tag, pinned, updated_at, synced_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(persona_id, id) DO UPDATE SET
                        persona_name=excluded.persona_name,
                        content=excluded.content,
                        tag=excluded.tag,
                        pinned=excluded.pinned,
                        updated_at=excluded.updated_at,
                        synced_at=excluded.synced_at
                    """,
                    row,
                )
            con.execute(
                """
                INSERT INTO runtime_config (key, value_json, updated_at)
                VALUES ('active_persona_id', ?, ?)
                ON CONFLICT(key) DO UPDATE SET value_json=excluded.value_json, updated_at=excluded.updated_at
                """,
                (json.dumps(pid, ensure_ascii=False), now),
            )
            total = con.execute("SELECT COUNT(*) FROM echo_memories WHERE persona_id = ?", (pid,)).fetchone()[0]
        return {"stored": len(normalized), "total": int(total)}

    def get_all_memories(
        self,
        include_companion: bool = True,
        include_notebook: bool = True,
        include_echo: bool = False,
    ) -> dict[str, Any]:
        items: list[dict[str, Any]] = []
        counts = {"companion": 0, "notebook": 0, "echo": 0}
        if include_notebook:
            nb = self.read_notebook_memories()
            counts["notebook"] = len(nb)
            items.extend(nb)
        if include_companion:
            comp = self.read_companion_memories()
            counts["companion"] = len(comp)
            items.extend(comp)
        if include_echo:
            ec = self.list_echo_memories()
            counts["echo"] = len(ec)
            items.extend(ec)
        return {"items": items, "counts": counts}

    def get_active_persona_id(self) -> str | None:
        with self._connect() as con:
            row = con.execute("SELECT value_json FROM runtime_config WHERE key = 'active_persona_id'").fetchone()
        if not row:
            return None
        try:
            val = json.loads(row["value_json"])
            if isinstance(val, str) and val.strip():
                return val.strip()
        except Exception:
            pass
        return None

    def format_echo_memories_for_prompt(
        self,
        max_items: int = 12,
        max_chars: int = 1200,
        persona_id: str | None = None,
    ) -> str:
        target_pid = _clean_text(persona_id) if persona_id else self.get_active_persona_id()
        items = self.list_echo_memories(persona_id=target_pid)
        if not items or max_items <= 0 or max_chars <= 0:
            return ""
        header = (
            "\n\n【来自本地 Project ECHO 桌面端的共享长期记忆】\n"
            "以下是用户在本地 ECHO 桌面端主动保存的长期信息，自然参考即可，不要生硬复述：\n"
        )
        lines: list[str] = []
        used = len(header)
        for it in items:
            if len(lines) >= max_items:
                break
            pin = "★ " if it["pinned"] else ""
            tag = f"[{it['tag']}] " if it["tag"] else ""
            line = f"- {pin}{tag}{it['content']}"
            if used + len(line) + 1 > max_chars:
                break
            lines.append(line)
            used += len(line) + 1
        if not lines:
            return ""
        return header + "\n".join(lines) + "\n"

    def get_recent_qq_targets(self, limit: int = 12) -> list[dict[str, str]]:
        db_path = self._core_db_path()
        if not db_path.exists():
            return []
        targets: list[dict[str, str]] = []
        seen: set[str] = set()
        con = _open_ro_sqlite(db_path)
        try:
            tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "conversations" not in tables:
                return []
            rows = con.execute(
                """
                SELECT platform_id, user_id, updated_at
                FROM conversations
                WHERE user_id LIKE '%FriendMessage:%' OR user_id LIKE '%GroupMessage:%'
                ORDER BY updated_at DESC
                LIMIT 60
                """
            ).fetchall()
            for row in rows:
                umo = str(row["user_id"] or "")
                m = re.match(r"^([^:]+):(FriendMessage|GroupMessage):(\d+)$", umo)
                if not m:
                    continue
                platform_id, msg_kind, target_id = m.group(1), m.group(2), m.group(3)
                chat_type = "private" if msg_kind == "FriendMessage" else "group"
                key = f"{chat_type}:{target_id}"
                if key in seen:
                    continue
                seen.add(key)
                targets.append(
                    {
                        "chat_type": chat_type,
                        "target_id": target_id,
                        "platform_id": platform_id,
                        "unified_msg_origin": umo,
                        "updated_at": _normalize_iso(row["updated_at"]),
                    }
                )
                if len(targets) >= limit:
                    break
        finally:
            con.close()
        return targets


def _cli_main() -> int:
    parser = argparse.ArgumentParser(description="Read-only AstrBot memory exporter for Project ECHO.")
    parser.add_argument("--astrbot-data", required=True, help="Path to AstrBot data directory (e.g. C:\\AstrBot\\data)")
    parser.add_argument("--bridge-data", default="", help="Optional bridge plugin_data directory")
    parser.add_argument("--no-companion", action="store_true")
    parser.add_argument("--no-notebook", action="store_true")
    args = parser.parse_args()

    astrbot_data = Path(args.astrbot_data)
    bridge_dir = (
        Path(args.bridge_data)
        if args.bridge_data
        else astrbot_data / "plugin_data" / "astrbot_plugin_echo_bridge"
    )
    store = BridgeStore(bridge_dir, astrbot_data)
    payload = store.get_all_memories(
        include_companion=not args.no_companion,
        include_notebook=not args.no_notebook,
        include_echo=False,
    )
    payload["targets"] = store.get_recent_qq_targets()
    print(json.dumps(payload, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(_cli_main())
