#!/usr/bin/env bash
# Build the Synesthesia mobile-shell wallpaper client.
#
# Run on the target device (needs wayland-scanner, pkg-config, EGL/GLES3 and
# wayland development headers; on Arch these are the `wayland`,
# `wayland-egl`, `mesa` and `pkgconf` packages).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${1:-$here/build}"

mkdir -p "$out"
out="$(cd "$out" && pwd)"

cc="${CC:-cc}"
cxx="${CXX:-c++}"
pkg_config="${PKG_CONFIG:-pkg-config}"
wayland_scanner="${WAYLAND_SCANNER:-wayland-scanner}"

echo "Building Synesthesia wallpaper client in $out"
echo "  using $("$cxx" --version | head -n1)"

# The protocol argument is called `namespace`, which is a C++ keyword. Rename
# only that XML argument so the generated client header is valid C++.
sed 's/name="namespace"/name="namespace_"/g' \
  "$here/protocols/wlr-layer-shell-unstable-v1.xml" \
  > "$out/wlr-layer-shell-unstable-v1.xml"

"$wayland_scanner" client-header \
  "$out/wlr-layer-shell-unstable-v1.xml" "$out/layer-shell.h"
"$wayland_scanner" private-code \
  "$out/wlr-layer-shell-unstable-v1.xml" "$out/layer-shell.c"

# wlr-layer-shell's generated code references xdg_shell interface symbols
# (the protocol XML includes xdg-shell enums and popup interface structures).
"$wayland_scanner" private-code \
  "$here/protocols/xdg-shell.xml" "$out/xdg-shell.c"

wayland_cflags=()
read -r -a wayland_cflags <<< "$("$pkg_config" --cflags wayland-client)" || true
"$cc" -O2 -Wall -Wextra "${wayland_cflags[@]}" -c "$out/layer-shell.c" \
  -o "$out/layer-shell.o"
"$cc" -O2 -Wall -Wextra "${wayland_cflags[@]}" -c "$out/xdg-shell.c" \
  -o "$out/xdg-shell.o"

"$cxx" -O2 -std=c++17 -Wall -Wextra -I"$out" \
  "$here/client.cpp" "$out/layer-shell.o" "$out/xdg-shell.o" \
  $("$pkg_config" --cflags --libs wayland-client wayland-egl egl glesv2) \
  -pthread -o "$out/synesthesia-wallpaper"

echo "Built $out/synesthesia-wallpaper"
