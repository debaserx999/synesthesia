#!/usr/bin/env bash
# Run only the synthetic monitor and a headless Flutter host. Requires one Vulkan ICD.
set -euo pipefail
ulimit -c 0
cd "$(dirname "$0")/.."
root=$PWD
header=${EMBEDDER_HEADER:-$root/build/embedder.h}
[[ -s $header ]] || { echo 'Set EMBEDDER_HEADER to a matching Flutter embedder.h' >&2; exit 2; }
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
kit=$(denial-plugins prepare)
flutter=$(jq -er '.flutter' <<<"$kit")
engine=$(jq -er '."engine-root"' <<<"$kit")
runtime=$(jq -er '.runtime' <<<"$kit")
target=denial_host_release
lib=$engine/out/$target
mkdir -p build
out=$(mktemp -d "$root/build/smoke.XXXXXXXX")
cp "$header" "$out/embedder.h"
c++ -std=c++17 -I"$out" lab/smoke/runner.cpp -L"$lib" -lflutter_engine -lvulkan -Wl,-rpath,"$lib" -o "$out/runner"
cd "$out"
mkdir -p lib linux/flutter
cp "$root/lab/smoke/main.dart.in" lib/main.dart
cat > pubspec.yaml <<EOF
name: smoke
environment:
  sdk: ^3.13.0
dependencies:
  flutter:
    sdk: flutter
  aura_synesthesia:
    path: $root
dependency_overrides:
  denial_sdk:
    path: $runtime/packages/denial_sdk
  denial_flutter_sdk:
    path: $runtime/packages/denial_flutter_sdk
flutter:
  uses-material-design: true
EOF
"$flutter" --no-version-check pub get --offline
"$flutter" assemble --local-engine-src-path="$engine" --local-engine="$target" --local-engine-host="$target" \
 --suppress-analytics --resource-pool-size=6 --output="$out/release" -dTargetFile=lib/main.dart -dBuildMode=release \
 -dTargetPlatform=linux-x64 -dDartObfuscation=false -dTrackWidgetCreation=true -dTreeShakeIcons=true release_bundle_linux-x64_assets
PATH="$root/lab/smoke/bin" /usr/bin/timeout -k 2 40 ./runner "$out/release/lib/libapp.so" "$out/release/flutter_assets" "$lib/icudtl.dat"
