#!/usr/bin/env bash
# Explicit graphical inspection only; do not use a player's actual save.
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT_BIN:-godot}"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/data"
export XDG_CONFIG_HOME="$scratch/config"
export XDG_CACHE_HOME="$scratch/cache"
export BLACK_PROTOCOL_SMOKE_ROOT="$scratch"
export BLACK_PROTOCOL_CAPTURE_DIR="${1:-$PWD/visual-captures}"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$BLACK_PROTOCOL_CAPTURE_DIR"
export BLACK_PROTOCOL_CAPTURE_DIR="$(realpath "$BLACK_PROTOCOL_CAPTURE_DIR")"
log="$scratch/render.log"
timeout 180 "$engine" --path . --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 res://tests/visual_capture.tscn 2>&1 | tee "$log"
if grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:|Parse Error:)' "$log"; then
  exit 1
fi
grep -Fxq "VISUAL CAPTURE SUITE PASSED" "$log"
for name in scene-safehouse scene-hotel scene-archive scene-relay scene-casino scene-docks scene-villa scene-contact scene-armory pose-idle pose-walk pose-sprint pose-cover pose-reload; do
  test -s "$BLACK_PROTOCOL_CAPTURE_DIR/$name.png"
done
