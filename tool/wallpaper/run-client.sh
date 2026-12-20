#!/bin/sh
set -eu

bin=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
data="${XDG_DATA_HOME:-$HOME/.local/share}/synesthesia"
runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

if [ -z "${WAYLAND_DISPLAY:-}" ]; then
  for socket in "$runtime"/wayland-*; do
    [ -S "$socket" ] || continue
    WAYLAND_DISPLAY=${socket##*/}
    export WAYLAND_DISPLAY
    break
  done
fi

while [ -z "${WAYLAND_DISPLAY:-}" ] ||
  [ ! -S "$runtime/$WAYLAND_DISPLAY" ]; do
  sleep 1
done

exec "$bin/synesthesia-wallpaper" \
  --shader "$data/continuum.frag" \
  --feed "$bin/synesthesia-feed"
