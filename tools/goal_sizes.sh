#!/usr/bin/env bash
# Pictures of the match with goals of several sizes, to choose one by eye.
#
#   tools/goal_sizes.sh OUT_FOLDER [1 1.25 1.5 1.75 1.5:0.8]
#
# A size is GOAL or GOAL:TALL. GOAL is how many times football-game's goal mouth (11 m
# between the posts, 3.17 m under the bar) the match's are, across and up; TALL is how many
# times taller again, under the bar only (1 without it). The pitch, the men, the ball, how
# thick the posts are and how deep the nets stay as they are. It is the match's own goal
# that changes, so the men in a picture are playing to that goal.
#
# For a goal in proportion to a man: a footballer is drawn 2.69 m of the match's tall, and
# the camera draws a height at 0.75 of its length. A real goal is 7.32 m by 2.44 m: three
# times as wide as tall, its bar 1.27 times a 1.92 m keeper.
#
# For each it finds a moment of the computer's matches against itself with the most men
# about each goal (tools/goal_moment.lua), makes the goals' models, builds the page in a folder of its
# own (the page a phone has open, playground/build/web, is not touched), and takes, as a
# phone on its side shows the match:
#   OUT_FOLDER/goal-<goal>-<tall>-far.png    the far end: the goal from the front
#   OUT_FOLDER/goal-<goal>-<tall>-near.png   the near end: the goal from behind
# Then it puts the goals' models back as the match has them (GOAL and GOAL_TALL in
# play/match.lua).
set -euo pipefail
cd "$(dirname "$0")/.."

out="${1:?usage: tools/goal_sizes.sh OUT_FOLDER [goal[:tall] ...]}"
shift
sizes=("$@")
if [ ${#sizes[@]} -eq 0 ]; then
	sizes=(1 1.25 1.5 1.75)
fi
mkdir -p "$out"
out="$(cd "$out" && pwd)"
page="$(mktemp -d "${TMPDIR:-/tmp}/goal_sizes.XXXXXX")"
trap 'rm -rf "$page"; luajit tools/export_goal.lua > /dev/null' EXIT

for both in "${sizes[@]}"; do
	goal="${both%%:*}"
	tall=1
	if [ "$both" != "$goal" ]; then
		tall="${both##*:}"
	fi
	read -r far_seed far near_seed near < <(luajit tools/goal_moment.lua "$goal" "$tall")
	luajit tools/export_goal.lua - - "$goal" "$tall" > /dev/null
	tools/playground.sh web --out "$page/web" > /dev/null 2>&1
	q="match=1&human=0&any_cpu=1&still=1&goal=$goal&tall=$tall"
	tools/shot.mjs --size 1688x780 --web "$page/web" \
		"$out/goal-$goal-$tall-far.png" "$q&end=2&seed=$far_seed&t=$far" \
		"$out/goal-$goal-$tall-near.png" "$q&end=3&seed=$near_seed&t=$near"
done
echo "goal_sizes.sh: the goals' models are the match's own again"
