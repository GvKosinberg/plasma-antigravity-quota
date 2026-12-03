#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLASMOID_ID="io.github.gvkosinberg.agyquota"
PLASMOID_SRC="${ROOT_DIR}/plasmoid/${PLASMOID_ID}"
COLLECTOR_SRC="${PLASMOID_SRC}/contents/scripts/agy-quota-collect.py"
LOCAL_BIN="${HOME}/.local/bin"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/agy-quota"

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "Error: kpackagetool6 not found. KDE Plasma 6 is required." >&2
    exit 1
fi

echo "==> Installing collector script to ${LOCAL_BIN}/agy-quota-collect"
install -d -m 755 "${LOCAL_BIN}"
install -m 755 "${COLLECTOR_SRC}" "${LOCAL_BIN}/agy-quota-collect"

echo "==> Creating cache directory ${CACHE_DIR}"
install -d -m 700 "${CACHE_DIR}"

echo "==> Installing systemd user units to ${SYSTEMD_USER_DIR}"
install -d -m 755 "${SYSTEMD_USER_DIR}"
install -m 644 "${ROOT_DIR}/systemd/agy-quota.service" "${SYSTEMD_USER_DIR}/agy-quota.service"
install -m 644 "${ROOT_DIR}/systemd/agy-quota.timer" "${SYSTEMD_USER_DIR}/agy-quota.timer"

echo "==> Installing / upgrading KDE Plasma 6 plasmoid (${PLASMOID_ID})"
if kpackagetool6 --type Plasma/Applet --show "${PLASMOID_ID}" >/dev/null 2>&1; then
    kpackagetool6 --type Plasma/Applet --upgrade "${PLASMOID_SRC}"
else
    kpackagetool6 --type Plasma/Applet --install "${PLASMOID_SRC}"
fi

echo "==> Enabling and starting systemd --user timer"
systemctl --user daemon-reload
systemctl --user enable --now agy-quota.timer

echo "==> Running initial quota collection via systemd --user"
systemctl --user start agy-quota.service || true

echo ""
echo "Done! Add 'Antigravity Quota' to your KDE Plasma panel:"
echo "  Right-click panel -> Add or Manage Widgets -> search 'Antigravity Quota'"
echo "If upgrading an existing panel widget, reload Plasma with:"
echo "  systemctl --user restart plasma-plasmashell.service"
