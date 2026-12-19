#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
kit=$(denial-plugins prepare)
runtime=$(jq -er '.runtime' <<<"$kit")
flutter=$(jq -er '.flutter' <<<"$kit")
printf 'dependency_overrides:\n  denial_sdk:\n    path: %s/packages/denial_sdk\n  denial_flutter_sdk:\n    path: %s/packages/denial_flutter_sdk\n' "$runtime" "$runtime" > pubspec_overrides.yaml
"$flutter" --no-version-check pub get
