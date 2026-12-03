#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLASMOID_ID="io.github.gvkosinberg.agyquota"
PLASMOID_DIR="${ROOT_DIR}/plasmoid/${PLASMOID_ID}"
OUT_DIR="${ROOT_DIR}/dist"

mkdir -p "${OUT_DIR}"

python3 - "${PLASMOID_DIR}" "${OUT_DIR}" <<'PY'
import json
import os
import stat
import sys
import zipfile
from pathlib import Path

plasmoid_dir = Path(sys.argv[1])
out_dir = Path(sys.argv[2])

meta = json.loads((plasmoid_dir / "metadata.json").read_text(encoding="utf-8"))
version = meta["KPlugin"]["Version"]
archive_path = out_dir / f"plasma-antigravity-quota-v{version}.plasmoid"

skip_dirs = {"__pycache__", ".git"}
skip_suffixes = {".pyc", ".pyo", ".swp"}

files = sorted(
    p for p in plasmoid_dir.rglob("*")
    if p.is_file()
    and not any(part in skip_dirs for part in p.parts)
    and p.suffix not in skip_suffixes
)

with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for file_path in files:
        rel = file_path.relative_to(plasmoid_dir).as_posix()
        st = file_path.stat()
        zi = zipfile.ZipInfo(rel)
        zi.date_time = (2026, 1, 1, 0, 0, 0)
        zi.compress_type = zipfile.ZIP_DEFLATED
        mode = stat.S_IMODE(st.st_mode)
        if rel.endswith(".py") or rel.endswith(".sh"):
            mode |= 0o755
        zi.external_attr = (stat.S_IFREG | mode) << 16
        zf.writestr(zi, file_path.read_bytes())

print(archive_path)
PY
