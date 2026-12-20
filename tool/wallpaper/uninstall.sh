#!/usr/bin/env bash
set -euo pipefail

bin="${HOME}/.local/bin"
data="${XDG_DATA_HOME:-${HOME}/.local/share}/synesthesia"
unit_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user"

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now synesthesia-wallpaper.service 2>/dev/null || true
fi

rm -f "$bin/synesthesia-wallpaper" \
  "$bin/synesthesia-wallpaper-run" \
  "$bin/synesthesia-feed"
rm -rf "$data"
rm -f "$unit_dir/synesthesia-wallpaper.service"

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload 2>/dev/null || true
fi

printf 'removed Synesthesia wallpaper service\n'
