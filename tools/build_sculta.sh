#!/bin/sh
# Build a Sculta model the same way meshcraft builds one: exports + critique sheet + checks.
#   tools/build_sculta.sh models/player_sculta/iter_01_form.sculta
set -e
src="$1"; name=$(basename "$src" .sculta); out="$(dirname "$src")/out"; mkdir -p "$out"
here="$(dirname "$0")"
"$here/sculta" eval --strict --critique --scene --json --out "$out/$name.glb" "$src" > "$out/$name.json"
"$here/sculta" eval --strict --critique --scene --render "$out/$name.png" --size 1024 "$src" | grep -v "^- \|^  tags\|^diff"
