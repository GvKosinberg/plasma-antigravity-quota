#!/usr/bin/env bash
set -euo pipefail

PLASMOID_ID="io.github.gvkosinberg.agyquota"
LOCAL_BIN="${HOME}/.local/bin"
SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/agy-quota"

echo "==> Stopping and disabling systemd --user timer"
systemctl --user disable --now agy-quota.timer 2>/dev/null || true
systemctl --user stop agy-quota.service 2>/dev/null || true
rm -f "${SYSTEMD_USER_DIR}/agy-quota.service" "${SYSTEMD_USER_DIR}/agy-quota.timer"
rm -rf "${SYSTEMD_USER_DIR}/agy-quota.timer.d"
systemctl --user daemon-reload 2>/dev/null || true

echo "==> Removing collector script"
rm -f "${LOCAL_BIN}/agy-quota-collect"

echo "==> Removing KDE Plasma 6 plasmoid (${PLASMOID_ID})"
kpackagetool6 --type Plasma/Applet --remove "${PLASMOID_ID}" 2>/dev/null || true

echo "==> Cleaning cache directory (${CACHE_DIR})"
rm -rf "${CACHE_DIR}"

echo "Uninstalled Antigravity Quota cleanly."
