#!/usr/bin/env bash
# Deliberately require a fresh, isolated state. Never apply or activate a UI.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
mkdir -p build
out=$(mktemp -d "$root/build/release.XXXXXXXX")
printf 'Build: %s\n' "$out"
state=$(mktemp -d "${TMPDIR:-/tmp}/synesthesia-denial.XXXXXXXX")
printf 'Isolated plugin state: %s\n' "$state"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
plugins=(denial-plugins --state "$state")
kit=$("${plugins[@]}" prepare)
flutter=$(jq -er .flutter <<<"$kit")
engine=$(jq -er '."engine-root"' <<<"$kit")
"${plugins[@]}" add "$root"
"${plugins[@]}" --json plan > "$out/plan.json"
id=$(jq -er .id "$out/plan.json")
cd "$state/candidates/$id/app"
target=denial_host_release
"$flutter" assemble --local-engine-src-path="$engine" --local-engine="$target" --local-engine-host="$target" \
 --suppress-analytics --resource-pool-size=6 --output="$out" -dTargetFile=lib/main.dart -dBuildMode=release \
 -dTargetPlatform=linux-x64 -dDartObfuscation=false -dTrackWidgetCreation=true -dTreeShakeIcons=true release_bundle_linux-x64_assets
test -s "$out/lib/libapp.so"
test -s "$out/flutter_assets/packages/aura_synesthesia/shaders/continuum.frag"
