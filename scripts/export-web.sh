#!/usr/bin/env bash
# Builds the browser version into export/web. Needs GODOT_BIN and the matching
# web export templates. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT_BIN:-godot}"
out="export/web"
mkdir -p export && touch export/.gdignore
rm -rf -- "$out"
mkdir -p "$out"
"$engine" --headless --path . --import >/dev/null
"$engine" --headless --path . --export-release Web "$out/index.html"
[[ -s "$out/index.wasm" && -s "$out/index.pck" ]] || { echo "Web export is incomplete" >&2; exit 1; }
cp web/boot.js "$out/boot.js"
gzip -9 -n -c "$out/index.wasm" > "$out/index.wasm.gzbin"
rm -- "$out/index.wasm"
# Cloudflare Pages per-file limit.
too_big="$(find "$out" -type f -size +25M)"
[[ -z "$too_big" ]] || { echo "Too large for Pages: $too_big" >&2; exit 1; }
du -h "$out"/*
