#!/bin/sh
set -eu

data="${XDG_DATA_HOME:-$HOME/.local/share}/synesthesia"
dart=/usr/lib/denial/dart-sdk/bin/dart
if [ ! -x "$dart" ]; then
  dart=$(command -v dart)
fi

exec "$dart" "$data/tool/wallpaper_feed.dart"
