#!/usr/bin/env bash
set -euo pipefail
if (( $# < 2 || $# > 5 )); then echo 'Usage: bash lab/render.sh INPUT OUTPUT.mp4|bench [adaptive|WORLD] [PALETTE] [PIPELINE]' >&2; exit 2; fi
input=$(realpath -e "$1")
output=$(realpath -m "$2")
mode=$2
shift 2
cd "$(dirname "$0")/.."
mkdir -p build
c++ -std=c++17 -O2 lab/renderer/egl.cpp -lEGL -lGL -o build/egl
score=("${DART:-/usr/lib/denial/dart-sdk/bin/dart}" lab/score.dart "$input" "$@")
render=(build/egl shaders/continuum.frag 1280 720)
if [[ $mode == bench ]]; then
  "${score[@]}" | "${render[@]}" bench
else
  "${score[@]}" | "${render[@]}" | ffmpeg -nostdin -n -v error -f rawvideo -pix_fmt rgba -s 1280x720 -framerate 60 -i - -i "$input" \
    -map 0:v:0 -map 1:a:0 -shortest -c:v libx264 -preset veryfast -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$output"
fi
