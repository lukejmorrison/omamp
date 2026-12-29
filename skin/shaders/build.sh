#!/usr/bin/env bash
# Compiles the visualizer's shaders after a change: QSB=/path/to/qsb skin/shaders/build.sh
# qsb comes with qt6-shadertools; the player itself needs only the .qsb files beside this.
set -euo pipefail
cd "$(dirname "$0")"
jobs=()
for one in *.frag; do
  "${QSB:-/usr/lib/qt6/bin/qsb}" --glsl "300 es,330" --hlsl 50 --msl 12 -o "$one.qsb" "$one" &
  jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job"; done
