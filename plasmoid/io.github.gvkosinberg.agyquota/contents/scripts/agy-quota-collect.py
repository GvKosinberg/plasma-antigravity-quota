#!/usr/bin/env python3
"""Official Antigravity CLI quota collector for the KDE Plasma 6 plasmoid.

Queries `agy -p "/usage" --output-format json` (and `/credits`) using the
official Antigravity CLI and atomically writes normalized status JSON to
`${XDG_CACHE_HOME:-$HOME/.cache}/agy-quota/status.json`.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import shutil
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterator

SCHEMA_VERSION = 1
USAGE_TIMEOUT_S = 25
CREDITS_TIMEOUT_S = 20
EPOCH_CUTOFF_YEAR = 2000


def cache_dir() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME")
    base = Path(xdg) if xdg else Path.home() / ".cache"
    return base / "agy-quota"


def config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg) if xdg else Path.home() / ".config"
    return base / "agy-quota"


def find_agy_binary() -> str | None:
    env_bin = os.environ.get("AGY_BIN")
    if env_bin and os.access(env_bin, os.X_OK):
        return env_bin
    found = shutil.which("agy")
    if found:
        return found
    default_local = Path.home() / ".local" / "bin" / "agy"
    if default_local.is_file() and os.access(default_local, os.X_OK):
        return str(default_local)
    return None


def run_agy_command(agy_bin: str, slash_cmd: str, timeout_s: int) -> tuple[dict[str, Any] | None, str | None]:
    print_timeout = max(5, timeout_s - 5)
    env = os.environ.copy()
    local_bin = str(Path.home() / ".local" / "bin")
    path_parts = env.get("PATH", "").split(os.pathsep) if env.get("PATH") else []
    if local_bin not in path_parts:
        env["PATH"] = os.pathsep.join([local_bin, *path_parts])

    try:
        proc = subprocess.run(
            [agy_bin, "-p", slash_cmd, "--output-format", "json", "--print-timeout", f"{print_timeout}s"],
            capture_output=True,
            text=True,
            timeout=timeout_s,
            check=False,
            env=env,
        )
    except subprocess.TimeoutExpired:
        return None, f"agy {slash_cmd} timed out after {timeout_s}s"
    except OSError as exc:
        return None, f"failed to launch agy: {exc}"

    stdout = proc.stdout.strip()
    stderr = proc.stderr.strip()
    if proc.returncode != 0:
        detail = stderr.splitlines()[-1] if stderr else f"exit code {proc.returncode}"
        return None, f"agy {slash_cmd} failed: {detail}"
    if not stdout:
        return None, f"agy {slash_cmd} returned empty output"

    try:
        data = json.loads(stdout)
    except json.JSONDecodeError as exc:
        return None, f"invalid JSON from agy {slash_cmd}: {exc}"

    if not isinstance(data, dict):
        return None, f"unexpected JSON root type from agy {slash_cmd}"
    if data.get("status") != "SUCCESS":
        err = data.get("error") or data.get("status") or "unknown error"
        return None, f"agy {slash_cmd} status error: {err}"
    return data, None


def parse_reset_time(raw: Any) -> tuple[str | None, int | None, bool]:
    if not isinstance(raw, str) or not raw.strip():
        return None, None, False
    text = raw.strip()
    try:
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        return None, None, False
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    dt_utc = dt.astimezone(timezone.utc)
    if dt_utc.year < EPOCH_CUTOFF_YEAR:
        return None, None, False
    iso = dt_utc.strftime("%Y-%m-%dT%H:%M:%SZ")
    return iso, int(dt_utc.timestamp()), True


def short_window_label(window: str, bucket_id: str, name: str) -> str:
    w = (window or "").lower()
    bid = (bucket_id or "").lower()
    nm = (name or "").lower()
    if w in ("5h", "five_hour", "five-hour") or "5h" in bid or "five hour" in nm:
        return "5h"
    if w in ("weekly", "7d", "week") or "weekly" in bid or "weekly" in nm:
        return "7d"
    if w in ("daily", "24h", "day") or "daily" in bid:
        return "24h"
    return w or bucket_id


def window_sort_key(bucket: dict[str, Any]) -> tuple[int, str]:
    order = {"5h": 0, "24h": 1, "7d": 2}
    return (order.get(bucket.get("short_label", ""), 99), bucket.get("id", ""))


def normalize_groups(raw_usage: dict[str, Any]) -> tuple[list[dict[str, Any]], str]:
    cmd_data = (raw_usage.get("command") or {}).get("data") or {}
    description = cmd_data.get("description") if isinstance(cmd_data.get("description"), str) else ""
    raw_groups = cmd_data.get("groups") or []
    groups: list[dict[str, Any]] = []

    for idx, grp in enumerate(raw_groups):
        if not isinstance(grp, dict):
            continue
        name = str(grp.get("name") or f"Group {idx + 1}")
        lower_name = name.lower()
        raw_buckets = grp.get("buckets") or []
        buckets: list[dict[str, Any]] = []

        for b in raw_buckets:
            if not isinstance(b, dict):
                continue
            bid = str(b.get("id") or "")
            bname = str(b.get("name") or bid)
            window = str(b.get("window") or "")
            frac_raw = b.get("remaining_fraction")
            try:
                frac = float(frac_raw)
            except (TypeError, ValueError):
                frac = 0.0
            frac = max(0.0, min(1.0, frac))
            rem_pct = int(round(frac * 100.0))
            used_pct = max(0, min(100, 100 - rem_pct))
            reset_iso, reset_epoch, has_reset = parse_reset_time(b.get("reset_time"))

            buckets.append(
                {
                    "id": bid,
                    "name": bname,
                    "short_label": short_window_label(window, bid, bname),
                    "window": window,
                    "remaining_fraction": round(frac, 6),
                    "remaining_percent": rem_pct,
                    "used_percent": used_pct,
                    "reset_time": reset_iso,
                    "reset_epoch": reset_epoch,
                    "has_active_reset": has_reset,
                    "description": str(b.get("description") or ""),
                }
            )

        buckets.sort(key=window_sort_key)

        is_gemini = "gemini" in lower_name or any(b["id"].startswith("gemini") for b in buckets)
        is_3p = "claude" in lower_name or "gpt" in lower_name or any(b["id"].startswith("3p") for b in buckets)
        if is_gemini:
            gid = "gemini"
            short_name = "Gemini"
        elif is_3p:
            gid = "3p"
            short_name = "Claude/GPT"
        else:
            gid = f"group-{idx}"
            short_name = name.split()[0]

        groups.append(
            {
                "id": gid,
                "name": name,
                "short_name": short_name,
                "description": str(grp.get("description") or ""),
                "is_primary": is_gemini,
                "buckets": buckets,
            }
        )

    groups.sort(key=lambda g: (0 if g["is_primary"] else 1, g["id"]))
    return groups, description


def normalize_credits(raw_credits: dict[str, Any] | None) -> dict[str, Any] | None:
    if not isinstance(raw_credits, dict):
        return None
    cmd_data = (raw_credits.get("command") or {}).get("data")
    if not isinstance(cmd_data, dict):
        return None
    remaining = cmd_data.get("remaining_credits")
    upgrade_uri = cmd_data.get("upgrade_uri")
    return {
        "remaining": remaining if isinstance(remaining, (int, float)) else 0,
        "upgrade_uri": upgrade_uri if isinstance(upgrade_uri, str) else "",
    }


def load_json_file(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def write_json_atomic(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(path.parent, 0o700)
    except OSError:
        pass

    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        os.chmod(tmp_name, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(payload, fh, indent=2, ensure_ascii=False)
            fh.write("\n")
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def load_notify_config() -> dict[str, Any]:
    defaults = {
        "enabled": True,
        "warn_threshold": 20,
        "critical_threshold": 5,
        "include_3p": False,
    }
    user_cfg = load_json_file(config_dir() / "config.json")
    if not user_cfg:
        return defaults
    merged = dict(defaults)
    for k in defaults:
        if k in user_cfg:
            merged[k] = user_cfg[k]
    return merged


def maybe_send_notifications(groups: list[dict[str, Any]], state_path: Path) -> None:
    cfg = load_notify_config()
    if not cfg.get("enabled", True):
        return
    notify_bin = shutil.which("notify-send")
    if not notify_bin:
        return

    warn_th = int(cfg.get("warn_threshold", 20))
    crit_th = int(cfg.get("critical_threshold", 5))
    include_3p = bool(cfg.get("include_3p", False))

    state = load_json_file(state_path) or {}
    changed = False

    for grp in groups:
        if not grp.get("is_primary") and not include_3p:
            continue
        for b in grp.get("buckets") or []:
            bid = b.get("id") or ""
            rem = int(b.get("remaining_percent", 100))
            reset_key = str(b.get("reset_epoch") or "none")
            prev = state.get(bid) if isinstance(state.get(bid), dict) else {}

            # Clear stored alert level if quota recovered above warn threshold or window changed
            if rem > warn_th or prev.get("reset_key") != reset_key:
                if bid in state and rem > warn_th:
                    del state[bid]
                    changed = True
                prev_level = None
            else:
                prev_level = prev.get("level")

            target_level: str | None = None
            urgency = "normal"
            if rem <= crit_th:
                target_level = "critical"
                urgency = "critical"
            elif rem <= warn_th:
                target_level = "warning"
                urgency = "normal"

            if target_level and target_level != prev_level and not (prev_level == "critical" and target_level == "warning"):
                title = f"Antigravity {grp['short_name']} ({b['short_label']}) quota low: {rem}%"
                body = b.get("description") or f"{b['name']}: {rem}% remaining."
                try:
                    subprocess.run(
                        [
                            notify_bin,
                            "-a",
                            "Antigravity Quota",
                            "-i",
                            "utilities-system-monitor",
                            "-u",
                            urgency,
                            title,
                            body,
                        ],
                        check=False,
                        timeout=5,
                    )
                except (OSError, subprocess.TimeoutExpired):
                    pass
                state[bid] = {"reset_key": reset_key, "level": target_level}
                changed = True

    if changed:
        try:
            write_json_atomic(state_path, state)
        except OSError:
            pass


@contextmanager
def collection_lock(lock_path: Path) -> Iterator[bool]:
    """Acquire a non-blocking exclusive lock so concurrent refreshes deduplicate cleanly."""
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(lock_path.parent, 0o700)
    except OSError:
        pass
    fh = open(lock_path, "a+", encoding="utf-8")
    try:
        os.chmod(lock_path, 0o600)
    except OSError:
        pass
    acquired = False
    try:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        acquired = True
        yield True
    except BlockingIOError:
        yield False
    finally:
        if acquired:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
        fh.close()


def collect(skip_credits: bool = False) -> int:
    cdir = cache_dir()
    with collection_lock(cdir / ".collect.lock") as acquired:
        if not acquired:
            # Another collector invocation is already running; let it finish.
            return 0
        return _collect_locked(cdir, skip_credits=skip_credits)


def _collect_locked(cdir: Path, skip_credits: bool = False) -> int:
    now = datetime.now(timezone.utc)
    now_iso = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    now_epoch = int(now.timestamp())

    status_path = cdir / "status.json"
    notify_state_path = cdir / "notify_state.json"
    prev = load_json_file(status_path) or {}

    agy_bin = find_agy_binary()
    if not agy_bin:
        error = "Antigravity CLI (agy) not found in PATH or ~/.local/bin/agy"
        payload = {
            "schema_version": SCHEMA_VERSION,
            "ok": False,
            "checked_at": now_iso,
            "checked_epoch": now_epoch,
            "fetched_at": prev.get("fetched_at"),
            "fetched_epoch": prev.get("fetched_epoch"),
            "stale_since": prev.get("stale_since") or now_iso,
            "error": error,
            "description": prev.get("description", ""),
            "credits": prev.get("credits"),
            "groups": prev.get("groups", []),
        }
        write_json_atomic(status_path, payload)
        print(error, file=sys.stderr)
        return 1

    raw_usage, usage_err = run_agy_command(agy_bin, "/usage", USAGE_TIMEOUT_S)
    if usage_err or raw_usage is None:
        payload = {
            "schema_version": SCHEMA_VERSION,
            "ok": False,
            "checked_at": now_iso,
            "checked_epoch": now_epoch,
            "fetched_at": prev.get("fetched_at"),
            "fetched_epoch": prev.get("fetched_epoch"),
            "stale_since": prev.get("stale_since") or now_iso,
            "error": usage_err or "unknown error",
            "description": prev.get("description", ""),
            "credits": prev.get("credits"),
            "groups": prev.get("groups", []),
        }
        write_json_atomic(status_path, payload)
        print(payload["error"], file=sys.stderr)
        return 1

    groups, description = normalize_groups(raw_usage)

    credits_obj = prev.get("credits")
    if not skip_credits:
        raw_credits, _ = run_agy_command(agy_bin, "/credits", CREDITS_TIMEOUT_S)
        parsed_credits = normalize_credits(raw_credits)
        if parsed_credits is not None:
            credits_obj = parsed_credits

    payload = {
        "schema_version": SCHEMA_VERSION,
        "ok": True,
        "checked_at": now_iso,
        "checked_epoch": now_epoch,
        "fetched_at": now_iso,
        "fetched_epoch": now_epoch,
        "stale_since": None,
        "error": None,
        "description": description,
        "credits": credits_obj,
        "groups": groups,
    }
    write_json_atomic(status_path, payload)
    maybe_send_notifications(groups, notify_state_path)
    return 0


def set_refresh_interval(minutes: int) -> int:
    minutes = max(2, min(120, int(minutes)))

    # Persist in ~/.config/agy-quota/config.json without clobbering user notification prefs
    cfg_path = config_dir() / "config.json"
    cfg = load_json_file(cfg_path) or {}
    cfg["refresh_interval_minutes"] = minutes
    write_json_atomic(cfg_path, cfg)

    # Update systemd --user timer drop-in if timer exists
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME")
    systemd_base = (Path(xdg_cfg) if xdg_cfg else Path.home() / ".config") / "systemd" / "user"
    timer_unit = systemd_base / "agy-quota.timer"
    if timer_unit.is_file():
        dropin_dir = systemd_base / "agy-quota.timer.d"
        dropin_dir.mkdir(parents=True, exist_ok=True)
        dropin_file = dropin_dir / "interval.conf"
        dropin_content = (
            "# Managed by Antigravity Quota widget settings\n"
            "[Timer]\n"
            "OnUnitActiveSec=\n"
            f"OnUnitActiveSec={minutes}min\n"
        )
        dropin_file.write_text(dropin_content, encoding="utf-8")
        systemctl_bin = shutil.which("systemctl")
        if systemctl_bin:
            subprocess.run([systemctl_bin, "--user", "daemon-reload"], check=False, timeout=10)
            subprocess.run([systemctl_bin, "--user", "restart", "agy-quota.timer"], check=False, timeout=10)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Collect Antigravity quota via official agy CLI.")
    parser.add_argument("--skip-credits", action="store_true", help="Skip /credits query.")
    parser.add_argument("--print", dest="print_json", action="store_true", help="Print status.json to stdout after collecting.")
    parser.add_argument("--set-interval", type=int, metavar="MINUTES", help="Update systemd timer refresh interval (2-120 minutes) and exit.")
    args = parser.parse_args()

    if args.set_interval is not None:
        return set_refresh_interval(args.set_interval)

    rc = collect(skip_credits=args.skip_credits)
    if args.print_json:
        status_path = cache_dir() / "status.json"
        if status_path.is_file():
            sys.stdout.write(status_path.read_text(encoding="utf-8"))
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
