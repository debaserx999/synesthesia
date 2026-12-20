#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
bin="${HOME}/.local/bin"
data="${XDG_DATA_HOME:-${HOME}/.local/share}/synesthesia"
unit_dir="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user"

bash "$root/tool/wallpaper/build.sh"

install -Dm755 "$root/tool/wallpaper/build/synesthesia-wallpaper" \
  "$bin/synesthesia-wallpaper"
install -Dm755 "$root/tool/wallpaper/run-client.sh" \
  "$bin/synesthesia-wallpaper-run"
install -Dm755 "$root/tool/wallpaper/synesthesia-feed.sh" \
  "$bin/synesthesia-feed"
install -Dm644 "$root/shaders/continuum.frag" "$data/continuum.frag"
install -Dm644 "$root/tool/wallpaper_feed.dart" \
  "$data/tool/wallpaper_feed.dart"

for source in audio continuum director dynamics matter melody music pulse spatial stage; do
  install -Dm644 "$root/lib/src/${source}.dart" "$data/lib/src/${source}.dart"
done

install -Dm644 "$root/tool/wallpaper/synesthesia-wallpaper.service" \
  "$unit_dir/synesthesia-wallpaper.service"

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload
  systemctl --user enable synesthesia-wallpaper.service
  systemctl --user restart synesthesia-wallpaper.service
fi

printf 'installed Synesthesia wallpaper service\n'
