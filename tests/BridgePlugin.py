"""Standalone unit tests for astrbot_plugin_echo_bridge (BridgeStore + EchoBridgeServer)."""
from __future__ import annotations

import asyncio
from contextlib import closing
import json
import sqlite3
import sys
import tempfile
from pathlib import Path

from aiohttp import ClientSession

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "integrations"))

from astrbot_plugin_echo_bridge.bridge_store import BridgeStore  # noqa: E402
from astrbot_plugin_echo_bridge.http_server import EchoBridgeServer  # noqa: E402


def _seed_fake_astrbot_data(astrbot_data: Path) -> None:
    comp_dir = (
        astrbot_data
        / "plugin_data"
        / "astrbot_plugin_private_companion"
        / "installations"
        / "main"
        / "runtime"
    )
    comp_dir.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(str(comp_dir / "companion-v2.sqlite3"))) as con:
        with con:
            con.execute(
                """
                CREATE TABLE memory_atoms (
                    atom_id TEXT, namespace TEXT, subject TEXT, state TEXT, record_json TEXT, updated_at TEXT
                )
                """
            )
            con.execute(
                "INSERT INTO memory_atoms VALUES (?, ?, ?, ?, ?, ?)",
                (
                    "atom-1",
                    "personal",
                    "self",
                    "active",
                    json.dumps(
                        {
                            "proposal": {
                                "predicate": "语言偏好",
                                "representation": "喜欢简洁自然的回复，不要套话。",
                            }
                        },
                        ensure_ascii=False,
                    ),
                    "2026-12-10T11:22:33+00:00",
                ),
            )
            con.execute(
                "INSERT INTO memory_atoms VALUES (?, ?, ?, ?, ?, ?)",
                (
                    "atom-inactive",
                    "personal",
                    "self",
                    "archived",
                    json.dumps({"proposal": {"predicate": "旧", "representation": "不应导出"}}),
                    "2026-12-01T00:00:00+00:00",
                ),
            )

    nb_dir = astrbot_data / "plugin_data" / "astrbot_plugin_amadeus_notebook"
    nb_dir.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(str(nb_dir / "notebook.db"))) as con:
        with con:
            con.execute(
                """
                CREATE TABLE entries (
                    id INTEGER PRIMARY KEY, content TEXT, tag TEXT, mood TEXT, people TEXT,
                    scope_type TEXT, group_id TEXT, pinned INTEGER, updated_at TEXT, created_at TEXT, deleted INTEGER
                )
                """
            )
            con.execute(
                "INSERT INTO entries VALUES (1, '约定每周五一起复盘代码', '约定', '开心', '阿林', 'private', '', 1, '2026-12-12 20:00:00', '2026-12-12 20:00:00', 0)"
            )
            con.execute(
                "INSERT INTO entries VALUES (2, '已删除记录', '日常', '', '', 'private', '', 0, '2026-12-12 20:00:00', '2026-12-12 20:00:00', 1)"
            )

    with closing(sqlite3.connect(str(astrbot_data / "data_v4.db"))) as con:
        with con:
            con.execute("CREATE TABLE conversations (platform_id TEXT, user_id TEXT, updated_at TEXT)")
            con.execute("INSERT INTO conversations VALUES ('napcat', 'napcat:FriendMessage:100001', '2026-12-15 10:00:00')")
            con.execute("INSERT INTO conversations VALUES ('napcat', 'napcat:GroupMessage:200001', '2026-12-15 09:00:00')")


async def _run_tests() -> None:
    with tempfile.TemporaryDirectory(prefix="echo-bridge-test-") as td:
        root = Path(td)
        astrbot_data = root / "astrbot_data"
        _seed_fake_astrbot_data(astrbot_data)
        bridge_data = astrbot_data / "plugin_data" / "astrbot_plugin_echo_bridge"
        store = BridgeStore(bridge_data, astrbot_data)

        # 1. Token creation and verification
        token = store.ensure_token()
        assert len(token) >= 32
        assert store.verify_token(token)
        assert not store.verify_token("wrong-token")

        # 2. Read-only AstrBot memory extraction
        all_mem = store.get_all_memories(include_companion=True, include_notebook=True, include_echo=False)
        assert all_mem["counts"] == {"companion": 1, "notebook": 1, "echo": 0}
        assert all_mem["items"][0]["source_id"] == "astrbot:notebook:1"
        assert all_mem["items"][0]["pinned"] is True
        assert all_mem["items"][0]["tag"] == "手记·约定"
        assert "阿林" in all_mem["items"][0]["content"]
        assert all_mem["items"][1]["source_id"] == "astrbot:companion:atom-1"
        assert "语言偏好：喜欢简洁自然的回复" in all_mem["items"][1]["content"]

        # 3. Recent QQ targets extraction
        targets = store.get_recent_qq_targets()
        assert len(targets) == 2
        assert targets[0]["chat_type"] == "private" and targets[0]["target_id"] == "100001"
        assert targets[1]["chat_type"] == "group" and targets[1]["target_id"] == "200001"

        # 4. Echo -> AstrBot bidirectional memory sync + per-persona prompt isolation
        store.sync_echo_memories(
            "aria",
            [{"id": "a1", "content": "Aria 专属私密记忆", "tag": "隐私", "pinned": True, "updated_at": "2026-12-16T09:00:00"}],
            persona_name="Aria",
        )
        sync_res = store.sync_echo_memories(
            "claude",
            [{"id": "e1", "content": "正在准备数据结构面试", "tag": "目标", "pinned": True, "updated_at": "2026-12-16T10:00:00"}],
            persona_name="Claude",
        )
        assert sync_res == {"stored": 1, "total": 1}
        prompt_block = store.format_echo_memories_for_prompt()
        assert "正在准备数据结构面试" in prompt_block and "[目标]" in prompt_block
        assert "Aria 专属私密记忆" not in prompt_block
        aria_block = store.format_echo_memories_for_prompt(persona_id="aria")
        assert "Aria 专属私密记忆" in aria_block and "数据结构面试" not in aria_block
        store.sync_echo_memories("aria", [], persona_name="Aria")
        store.sync_echo_memories(
            "claude",
            [{"id": "e1", "content": "正在准备数据结构面试", "tag": "目标", "pinned": True, "updated_at": "2026-12-16T10:00:00"}],
            persona_name="Claude",
        )

        # 5. Live loopback HTTP server tests
        sent_log: list[tuple[str, str]] = []

        async def fake_send(umo: str, text: str) -> bool:
            sent_log.append((umo, text))
            return True

        # Pick an ephemeral free port via socket
        import socket

        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]

        server = EchoBridgeServer(store=store, port=port, send_qq_callback=fake_send)
        await server.start()
        try:
            base = f"http://127.0.0.1:{port}"
            headers = {"X-Echo-Token": token}
            async with ClientSession() as session:
                # Health open without token
                async with session.get(f"{base}/health") as r:
                    assert r.status == 200
                    data = await r.json()
                    assert data["ok"] is True

                # Protected route rejects missing/bad token
                async with session.get(f"{base}/v1/status") as r:
                    assert r.status == 401

                # Authenticated status
                async with session.get(f"{base}/v1/status", headers=headers) as r:
                    assert r.status == 200
                    st = await r.json()
                    assert st["memory_counts"]["companion"] == 1
                    assert st["memory_counts"]["notebook"] == 1
                    assert st["memory_counts"]["echo"] == 1
                    assert st["takeover_active"] is False

                # Filter & takeover heartbeat lease
                assert server.matches_filter("group", "111", "200001", is_at_bot=False) is False
                assert server.matches_filter("group", "111", "200001", is_at_bot=True) is True

                async with session.post(
                    f"{base}/v1/config",
                    headers=headers,
                    json={"mode": "takeover", "allow_users": ["100001"], "allow_groups": ["200001"]},
                ) as r:
                    assert r.status == 200
                    cfg_res = await r.json()
                    # No heartbeat yet -> takeover still safely inactive!
                    assert cfg_res["takeover_active"] is False

                assert server.matches_filter("private", "100001", "", False) is True
                assert server.matches_filter("private", "999999", "", False) is False

                async with session.post(f"{base}/v1/heartbeat", headers=headers, json={"client": "desktop"}) as r:
                    assert r.status == 200
                    hb = await r.json()
                    assert hb["takeover_active"] is True

                # Push incoming event & poll via /v1/qq/events
                server.push_qq_event(
                    direction="in",
                    chat_type="private",
                    platform_id="napcat",
                    unified_msg_origin="napcat:FriendMessage:100001",
                    user_id="100001",
                    sender_name="小蓝",
                    group_id="",
                    text="专注 5",
                    is_at_bot=False,
                    needs_reply=True,
                )
                async with session.get(f"{base}/v1/qq/events?after=0", headers=headers) as r:
                    assert r.status == 200
                    ev = await r.json()
                    assert len(ev["events"]) == 1
                    assert ev["events"][0]["text"] == "专注 5"
                    assert ev["events"][0]["needs_reply"] is True

                # Send QQ message via /v1/qq/send and verify dedupe marker
                async with session.post(
                    f"{base}/v1/qq/send",
                    headers=headers,
                    json={"chat_type": "private", "target_id": "100001", "text": "收到，开始 5 分钟专注。"},
                ) as r:
                    assert r.status == 200
                    sr = await r.json()
                    assert sr["unified_msg_origin"] == "napcat:FriendMessage:100001"
                assert sent_log == [("napcat:FriendMessage:100001", "收到，开始 5 分钟专注。")]
                assert server.was_recently_sent_by_echo("napcat:FriendMessage:100001", "收到，开始 5 分钟专注。")

                # Sync memories replace semantics
                async with session.post(
                    f"{base}/v1/memories/sync",
                    headers=headers,
                    json={"persona_id": "claude", "persona_name": "Claude", "items": []},
                ) as r:
                    assert r.status == 200
                    mr = await r.json()
                    assert mr["total"] == 0
        finally:
            await server.stop()

    print("BridgePlugin OK")


if __name__ == "__main__":
    asyncio.run(_run_tests())
