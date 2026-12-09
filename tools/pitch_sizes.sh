#!/usr/bin/env bash
# Pictures of the match on pitches of several sizes, to choose one by eye.
#
#   tools/pitch_sizes.sh OUT_FOLDER [1 1.25 1.5 1.75]
#
# A size is how many times football-game's pitch (90 x 68 m) the match is played on: its
# length, width, areas, spot, arcs and circle all by that; the men, the ball and the goals
# as they are. For each it makes the goals' models for that pitch, builds the page, and
# takes, at the kick-off with the computer on both sides:
#   OUT_FOLDER/pitch-<size>-whole.png   the whole pitch from its near end, the same
#                                       nearness for every size (so the men are one size)
#   OUT_FOLDER/pitch-<size>-play.png    an upright phone's view, as the match opens
# Then it puts the goals and the page back as the match has them (PITCH in play/match.lua).
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:?usage: tools/pitch_sizes.sh OUT_FOLDER [sizes...]}"
shift
sizes=("$@")
if [ ${#sizes[@]} -eq 0 ]; then
	sizes=(1 1.25 1.5 1.75)
fi
mkdir -p "$out"

for size in "${sizes[@]}"; do
	luajit tools/export_goal.lua "$size" > /dev/null
	tools/playground.sh web --no-serve > /dev/null 2>&1
	tools/shot.mjs --size 1920x1080 "$out/pitch-$size-whole.png" "match=1&human=0&still=1&t=0.5&gz=6&size=$size"
	tools/shot.mjs --size 540x960 "$out/pitch-$size-play.png" "match=1&human=0&still=1&t=0.5&size=$size"
done

luajit tools/export_goal.lua > /dev/null
tools/playground.sh web --no-serve > /dev/null 2>&1
echo "pitch_sizes.sh: the goals and the page are the match's own again"
