#!/bin/sh
# A PNG of where the match's keeper saves shots, at the match's goal and at others.
#
#   tools/save_map.sh OUT.png [--rating N] [GOAL[:TALL] ...]
#
# tools/save_map.lua plays the shots and draws the diagram (an SVG, kept beside the PNG);
# headless Chrome makes the picture of it. CHROME=... picks the browser.
set -e
cd "$(dirname "$0")/.."
out="$1"
[ -n "$out" ] || { echo "usage: tools/save_map.sh OUT.png [--rating N] [GOAL[:TALL] ...]" >&2; exit 2; }
shift
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
svg="${out%.png}.svg"
size="$(luajit tools/save_map.lua "$svg" "$@")"
w="$(echo "$size" | awk '{print $1}')"
h="$(echo "$size" | awk '{print $2}')"
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
"$chrome" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=2 --window-size="$w,$h" --screenshot="$out" "file://$svg" >/dev/null 2>&1
[ -f "$out" ] || { echo "save_map.sh: no picture (is Chrome at $chrome?)" >&2; exit 1; }
echo "$out"
