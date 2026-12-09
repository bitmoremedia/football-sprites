#!/usr/bin/env bash
# Pictures of the match on pitches of several sizes, to choose one by eye.
#
#   tools/pitch_sizes.sh OUT_FOLDER [1.5:1 1.5:1.15 1.5:1.33 1.5:1.5]
#
# A size is SIZE:LONG. SIZE is how many times football-game's pitch (90 m by 68 m) the
# match is played on, across and along; LONG is how many times longer again it is, along
# only (its length, the depth of its areas, its penalty spot). The men, the ball and the
# goals are as they are. For each it makes the goals' models for that pitch, builds the
# page, and takes, at the kick-off with the computer on both sides:
#   OUT_FOLDER/pitch-<size>-<long>-whole.png   the whole pitch from its near end, the same
#                                              nearness for every size (the men are one size)
#   OUT_FOLDER/pitch-<size>-<long>-area.png    an upright phone's view of the far penalty area
# Then it puts the goals and the page back as the match has them (PITCH and LONG in
# play/match.lua).
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:?usage: tools/pitch_sizes.sh OUT_FOLDER [size:long ...]}"
shift
sizes=("$@")
if [ ${#sizes[@]} -eq 0 ]; then
	sizes=(1.5:1 1.5:1.15 1.5:1.33 1.5:1.5)
fi
mkdir -p "$out"

for both in "${sizes[@]}"; do
	size="${both%%:*}"
	long="${both##*:}"
	luajit tools/export_goal.lua "$size" "$long" > /dev/null
	tools/playground.sh web --no-serve > /dev/null 2>&1
	tools/shot.mjs --size 1200x1500 "$out/pitch-$size-$long-whole.png" "match=1&human=0&still=1&t=0.5&gz=4.5&size=$size&long=$long"
	tools/shot.mjs --size 540x960 "$out/pitch-$size-$long-area.png" "match=1&human=0&still=1&t=0.5&end=1&size=$size&long=$long"
done

luajit tools/export_goal.lua > /dev/null
tools/playground.sh web --no-serve > /dev/null 2>&1
echo "pitch_sizes.sh: the goals and the page are the match's own again"
