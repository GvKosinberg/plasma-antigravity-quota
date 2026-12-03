"""Unit tests for the official Antigravity CLI quota collector."""

from __future__ import annotations

import importlib.util
import json
import os
import stat
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPT_PATH = (
    Path(__file__).resolve().parent.parent
    / "plasmoid"
    / "io.github.gvkosinberg.agyquota"
    / "contents"
    / "scripts"
    / "agy-quota-collect.py"
)

SPEC = importlib.util.spec_from_file_location("agy_quota_collect", SCRIPT_PATH)
assert SPEC and SPEC.loader
collector = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(collector)

SAMPLE_USAGE_RESPONSE = {
    "conversation_id": "",
    "status": "SUCCESS",
    "duration_seconds": 0,
    "num_turns": 0,
    "usage": {"total_tokens": 0},
    "command": {
        "name": "usage",
        "data": {
            "description": "Shared weekly and 5-hour pools.",
            "groups": [
                {
                    "name": "Claude and GPT models",
                    "description": "Models within this group: Claude Opus, Claude Sonnet",
                    "buckets": [
                        {
                            "id": "3p-weekly",
                            "name": "Weekly Limit Remaining",
                            "window": "weekly",
                            "remaining_fraction": 1,
                            "reset_time": "1970-01-01T00:00:00Z",
                        },
                        {
                            "id": "3p-5h",
                            "name": "Five Hour Limit Remaining",
                            "window": "5h",
                            "remaining_fraction": 1,
                            "reset_time": "1970-01-01T00:00:00Z",
                        },
                    ],
                },
                {
                    "name": "Gemini Models",
                    "description": "Models within this group: Gemini Pro, Gemini Flash",
                    "buckets": [
                        {
                            "id": "gemini-weekly",
                            "name": "Weekly Limit Remaining",
                            "description": "Weekly refresh note",
                            "window": "weekly",
                            "remaining_fraction": 0.974,
                            "reset_time": "2026-12-10T09:03:50Z",
                        },
                        {
                            "id": "gemini-5h",
                            "name": "Five Hour Limit Remaining",
                            "description": "5-hour refresh note",
                            "window": "5h",
                            "remaining_fraction": 0.846,
                            "reset_time": "2026-12-03T14:03:50Z",
                        },
                    ],
                },
            ],
        },
    },
}

SAMPLE_CREDITS_RESPONSE = {
    "status": "SUCCESS",
    "command": {
        "name": "credits",
        "data": {
            "remaining_credits": 42,
            "upgrade_uri": "https://antigravity.google/g1-upgrade",
        },
    },
}


class TestCollectorParsing(unittest.TestCase):
    def test_parse_reset_time_handles_valid_and_epoch_zero(self) -> None:
        iso, epoch, active = collector.parse_reset_time("2026-12-10T09:03:50Z")
        self.assertTrue(active)
        self.assertEqual(iso, "2026-12-10T09:03:50Z")
        self.assertIsInstance(epoch, int)
        self.assertGreater(epoch, 1_700_000_000)

        # Epoch zero sentinel returned when bucket is at 100% unused
        self.assertEqual(collector.parse_reset_time("1970-01-01T00:00:00Z"), (None, None, False))
        self.assertEqual(collector.parse_reset_time(""), (None, None, False))
        self.assertEqual(collector.parse_reset_time(None), (None, None, False))
        self.assertEqual(collector.parse_reset_time("not-a-date"), (None, None, False))

    def test_normalize_groups_orders_primary_and_windows(self) -> None:
        groups, desc = collector.normalize_groups(SAMPLE_USAGE_RESPONSE)
        self.assertEqual(desc, "Shared weekly and 5-hour pools.")
        self.assertEqual([g["id"] for g in groups], ["gemini", "3p"])
        self.assertTrue(groups[0]["is_primary"])
        self.assertFalse(groups[1]["is_primary"])

        # 5h comes before 7d inside each group
        gemini_buckets = groups[0]["buckets"]
        self.assertEqual([b["short_label"] for b in gemini_buckets], ["5h", "7d"])
        self.assertEqual(gemini_buckets[0]["remaining_percent"], 85)
        self.assertEqual(gemini_buckets[0]["used_percent"], 15)
        self.assertTrue(gemini_buckets[0]["has_active_reset"])
        self.assertEqual(gemini_buckets[1]["remaining_percent"], 97)
        self.assertEqual(gemini_buckets[1]["used_percent"], 3)

        # 3P unused buckets have inactive reset
        tp_buckets = groups[1]["buckets"]
        self.assertEqual([b["short_label"] for b in tp_buckets], ["5h", "7d"])
        self.assertFalse(tp_buckets[0]["has_active_reset"])
        self.assertIsNone(tp_buckets[0]["reset_epoch"])

    def test_normalize_credits(self) -> None:
        parsed = collector.normalize_credits(SAMPLE_CREDITS_RESPONSE)
        self.assertEqual(parsed, {"remaining": 42, "upgrade_uri": "https://antigravity.google/g1-upgrade"})
        self.assertIsNone(collector.normalize_credits(None))


class TestCollectorEndToEnd(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.env_patch = mock.patch.dict(
            os.environ,
            {
                "XDG_CACHE_HOME": str(self.root / "cache"),
                "XDG_CONFIG_HOME": str(self.root / "config"),
            },
        )
        self.env_patch.start()

    def tearDown(self) -> None:
        self.env_patch.stop()
        self.tmp.cleanup()

    def test_collect_success_and_stale_preservation(self) -> None:
        def fake_run(_agy_bin: str, cmd: str, _timeout: int):
            if cmd == "/usage":
                return SAMPLE_USAGE_RESPONSE, None
            if cmd == "/credits":
                return SAMPLE_CREDITS_RESPONSE, None
            return None, "unexpected command"

        with (
            mock.patch.object(collector, "find_agy_binary", return_value="/usr/local/bin/agy"),
            mock.patch.object(collector, "run_agy_command", side_effect=fake_run),
            mock.patch.object(collector, "maybe_send_notifications"),
        ):
            rc = collector.collect()

        self.assertEqual(rc, 0)
        status_path = self.root / "cache" / "agy-quota" / "status.json"
        self.assertTrue(status_path.is_file())
        self.assertEqual(stat.S_IMODE(status_path.stat().st_mode), 0o600)

        data = json.loads(status_path.read_text(encoding="utf-8"))
        self.assertTrue(data["ok"])
        self.assertIsNone(data["stale_since"])
        self.assertEqual(data["credits"]["remaining"], 42)
        self.assertEqual(len(data["groups"]), 2)
        first_fetched = data["fetched_epoch"]

        # Simulate offline failure: previous groups & credits must be preserved
        with (
            mock.patch.object(collector, "find_agy_binary", return_value="/usr/local/bin/agy"),
            mock.patch.object(collector, "run_agy_command", return_value=(None, "network down")),
        ):
            rc_fail = collector.collect()

        self.assertEqual(rc_fail, 1)
        stale = json.loads(status_path.read_text(encoding="utf-8"))
        self.assertFalse(stale["ok"])
        self.assertEqual(stale["error"], "network down")
        self.assertIsNotNone(stale["stale_since"])
        self.assertEqual(stale["fetched_epoch"], first_fetched)
        self.assertEqual(len(stale["groups"]), 2)
        self.assertEqual(stale["credits"]["remaining"], 42)

    def test_collection_lock_prevents_overlap(self) -> None:
        lock_path = self.root / "cache" / "agy-quota" / ".collect.lock"
        with collector.collection_lock(lock_path) as first:
            self.assertTrue(first)
            with collector.collection_lock(lock_path) as second:
                self.assertFalse(second)

    def test_set_refresh_interval_clamps_and_writes_dropin(self) -> None:
        timer_dir = self.root / "config" / "systemd" / "user"
        timer_dir.mkdir(parents=True)
        (timer_dir / "agy-quota.timer").write_text("[Timer]\nOnUnitActiveSec=5min\n", encoding="utf-8")

        with mock.patch.object(collector.shutil, "which", return_value=None):
            self.assertEqual(collector.set_refresh_interval(1), 0)

        cfg = json.loads((self.root / "config" / "agy-quota" / "config.json").read_text(encoding="utf-8"))
        self.assertEqual(cfg["refresh_interval_minutes"], 2)

        dropin = (timer_dir / "agy-quota.timer.d" / "interval.conf").read_text(encoding="utf-8")
        self.assertIn("OnUnitActiveSec=\nOnUnitActiveSec=2min\n", dropin)


if __name__ == "__main__":
    unittest.main()
