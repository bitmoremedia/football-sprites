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
#   glide    both VIEWs as the camera's aim glides to the pitch's middle, six each
#   handover the 3D stadium going, under 3 pixels across, and the map's pennant, four either side
#   replay   a replay's free cameras with the world on
#   hud      the caption, the OpenStreetMap credit, RESET ZOOM, and MENU with WORLD
#   off      WORLD: OFF in play and at the whole ground (compare with a build from before the
#            world: tools/shot.mjs --web that build's page, the same addresses)
#   life     the moving things (world/life.lua), the world's clock held (wt): the streets at
#            three zooms, three a second apart, wide enough for the station, the town's dots,
#            and none in play or at the county; on a phone too. Blow them up to look closely:
#            they are a pixel of their level each (PLACE=carrow_road: _test has none)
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
((${#parts[@]})) || parts=(ladder phone grounds glide handover replay hud off life)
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
			# (BIG: the ground is 3 pixels across at about gz 2020 here)
			args=()
			for gz in 1200 1500 1750 1950 2100 2400 3000 4300; do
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
		life)
			L="$Q&stadium=big&wt=110"
			shot --size 960x540 "$OUT/life_gz12.png" "$L&gz=12" "$OUT/life_gz24.png" "$L&gz=24" "$OUT/life_gz40.png" "$L&gz=40" \
				"$OUT/life_town_gz60.png" "$L&gz=60" "$OUT/life_town_gz104.png" "$L&gz=104" \
				"$OUT/life_none_play.png" "$L&gz=1" "$OUT/life_none_county.png" "$L&gz=1690"
			# (the streets, two pixels of the picture to one of its level: crop these and blow them up)
			shot --size 2880x1620 "$OUT/life_fine_wt110.png" "$Q&stadium=big&gz=36&wt=110" "$OUT/life_fine_wt111.png" "$Q&stadium=big&gz=36&wt=111" \
				"$OUT/life_fine_wt112.png" "$Q&stadium=big&gz=36&wt=112"
			# (the station at the top left, a train waiting at wt 110, going out at 150)
			shot --size 3200x1800 "$OUT/life_station_wt110.png" "$Q&stadium=big&gz=52&wt=110" "$OUT/life_station_wt150.png" "$Q&stadium=big&gz=52&wt=150"
			shot --size 390x844 --dpr 3 "$OUT/life_phone_gz16.png" "$L&gz=16" "$OUT/life_phone_gz30.png" "$L&gz=30"
			;;
		*)
			echo "world_shots.sh: no part called $part" >&2
			exit 2
			;;
	esac
done
echo "world_shots.sh: the stills are in $OUT" >&2
