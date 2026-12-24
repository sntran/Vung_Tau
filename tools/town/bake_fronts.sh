#!/usr/bin/env bash
# Plan 0036: makes the pictures of the far fronts (tools/town/bake_fronts.gd).
# Run it after a change of town_parts.gd, town_look.gdshaderinc, or town_bake.gdshader.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
godot="${GODOT:-.tools/godot/godot}"
xvfb-run -a -s "-screen 0 1280x720x24" "$godot" --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
  --audio-driver Dummy -s tools/town/bake_fronts.gd
"$godot" --headless --path . --import > /dev/null
