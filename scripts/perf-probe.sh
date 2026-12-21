#!/usr/bin/env bash
# Frame-budget counters for levels (nodes, meshes, lights, draw calls), software GL.
#   bash scripts/perf-probe.sh "hotel;archive"
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT_BIN:-godot}"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
export XDG_DATA_HOME="$scratch/data" XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
export BLACK_PROTOCOL_SMOKE_ROOT="$scratch" PROBE="$1"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
LIBGL_ALWAYS_SOFTWARE=1 timeout 300 xvfb-run -a -s '-screen 0 1280x720x24' "$engine" --rendering-driver opengl3 --audio-driver Dummy --resolution 1280x720 --path . res://tests/perf_probe.tscn 2>&1 | grep -E "^PERF|SCRIPT ERROR" || true
