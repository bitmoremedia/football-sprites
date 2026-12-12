#!/usr/bin/env bash
# Stills of the world beyond the stadium (playground/world/, render/world.*), to look at after
# a change to it: builds the page and takes them into OUT.
#
#   tools/world_shots.sh OUT [--no-build] [PART ...]
#
# PARTs (all of them if none is named):
#   ladder   16 zooms from play to the globe, ground BIG, 960x540
#   phone    six of them on an upright phone (390x844 at 3 pixels a point)
#   grounds  the default ground and SMALL at four zooms (the forecourt up to the walls)
#   glide    both VIEWs through the camera's glide to straight down, six each
#   handover the 3D stadium giving way to the level's painted one, four either side
#   replay   a replay's free cameras with the world on
#   hud      the caption, the OpenStreetMap credit, TO THE MATCH, and MENU with WORLD
#   off      WORLD: OFF in play and at the whole ground (compare with a build from before the
#            world: tools/shot.mjs --web that build's page, the same addresses)
# The addresses' settings are tools/shot.mjs's, for our stills only (main/main.script has
# them: world = 0 or 1, place = _test, gz = how far out, ...): the owner is never given one.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:?usage: tools/world_shots.sh OUT [--no-build] [PART ...]}"
shift
build=1
if [[ "${1:-}" == "--no-build" ]]; then
	build=0
	shift
fi
parts=("$@")
((${#parts[@]})) || parts=(ladder phone grounds glide handover replay hud off)
mkdir -p "$OUT"
cd "$REPO"
((build)) && tools/playground.sh web --no-serve >&2

shot() {
	node --experimental-websocket tools/shot.mjs "$@"
}
# (a moment of a match with nobody at the pad, the made-up place: PLACE=carrow_road for the real one)
PLACE="${PLACE:-_test}"
Q="still=1&match=1&human=0&t=30&place=$PLACE"
# the limit at 960x540 is about 1.1 million; on an upright phone about 830,000
LADDER=(1 2.5 6.4 16 41 104 263 666 1690 4270 10800 27300 69200 175000 443000 1110000)

for part in "${parts[@]}"; do
	case "$part" in
		ladder)
			args=()
			for i in "${!LADDER[@]}"; do
				args+=("$OUT/ladder_$(printf %02d $((i + 1)))_gz${LADDER[$i]}.png" "$Q&stadium=big&gz=${LADDER[$i]}")
			done
			shot --size 960x540 "${args[@]}"
			;;
		phone)
			args=()
			for gz in 1 16 104 1690 27300 830000; do
				args+=("$OUT/phone_gz$gz.png" "$Q&stadium=big&gz=$gz")
			done
			shot --size 390x844 --dpr 3 "${args[@]}"
			;;
		grounds)
			args=()
			for g in four_stands small; do
				for gz in 3 9 16 30; do
					args+=("$OUT/ground_${g}_gz$gz.png" "$Q&stadium=$g&gz=$gz")
				done
			done
			args+=("$OUT/ground_small_corner.png" "$Q&stadium=small&gz=2.5&look_x=1.2&look_y=-1.1")
			args+=("$OUT/ground_four_stands_corner.png" "$Q&stadium=four_stands&gz=2.5&look_x=1.2&look_y=1.1")
			shot --size 960x540 "${args[@]}"
			;;
		glide)
			args=()
			for one in 1 0; do
				for gz in 6 10 15 24 38 60; do
					args+=("$OUT/glide_one${one}_gz$gz.png" "$Q&stadium=four_stands&one=$one&gz=$gz&look_x=0.6&look_y=0.8")
				done
			done
			shot --size 960x540 "${args[@]}"
			;;
		handover)
			# (BIG: the ground is 24 pixels across at about gz 253 here)
			args=()
			for gz in 150 180 210 240 265 300 350 420; do
				args+=("$OUT/handover_gz$gz.png" "$Q&stadium=big&gz=$gz")
			done
			shot --size 960x540 "${args[@]}"
			;;
		replay)
			args=()
			for cam in 2 3 4 5; do
				args+=("$OUT/replay_cam$cam.png" "$Q&stadium=big&rp=1&rp_cam=$cam&rp_span=60")
			done
			shot --size 960x540 "${args[@]}"
			;;
		hud)
			H="match=1&human=0&t=30&place=$PLACE&stadium=big"
			shot --size 960x540 "$OUT/hud_streets.png" "$H&gz=24" "$OUT/hud_county.png" "$H&gz=1690" "$OUT/hud_earth.png" "$H&gz=1110000" \
				"$OUT/hud_menu.png" "$H&gz=1&menu=1"
			shot --size 390x844 --dpr 3 "$OUT/hud_phone_town.png" "$H&gz=104" "$OUT/hud_phone_menu.png" "$H&gz=1&menu=1"
			;;
		off)
			shot --size 960x540 "$OUT/off_play.png" "still=1&match=1&human=0&t=30&world=0&gz=1" "$OUT/off_ground.png" "still=1&match=1&human=0&t=30&world=0&gz=8.6"
			;;
		*)
			echo "world_shots.sh: no part called $part" >&2
			exit 2
			;;
	esac
done
echo "world_shots.sh: the stills are in $OUT" >&2
