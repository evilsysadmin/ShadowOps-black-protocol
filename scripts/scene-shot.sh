#!/usr/bin/env bash
# Screenshots of levels for judging set dressing, from where the agent would stand.
#   bash scripts/scene-shot.sh "casino|-3,0.1,8|0|floor;docks|-60,0.1,24|90|pier" [outdir]
# Each shot is  scene | x,y,z of the agent | yaw in degrees (0 faces -z, 90 faces -x) | name.
# Software GL, so it works without a GPU; slow but fine. Uses a scratch save.
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT_BIN:-godot}"
out="${2:-$PWD/visual-captures}"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
export BLACK_PROTOCOL_SMOKE_ROOT="$scratch"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$out"
export SHOT_OUT="$(realpath "$out")" SHOTS="$1"
size=1280x720; extra=()
# A phone held sideways is wider than the desktop window.
if [ "${SHOT_TOUCH:-}" = 1 ]; then size=1560x720; extra=(-- --touch); fi
LIBGL_ALWAYS_SOFTWARE=1 timeout 300 xvfb-run -a -s "-screen 0 ${size}x24" "$engine" --rendering-driver opengl3 --audio-driver Dummy --resolution "$size" --path . res://tests/scene_shot.tscn "${extra[@]}" 2>&1 | grep -iE "error|problem" || true
