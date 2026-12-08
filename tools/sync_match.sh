#!/bin/bash
# Bring football-game's match over, unchanged: its boundary (match/api.lua), its numbers
# (match/config/) and its simulation (match/sim/: the rules, the ball, the keepers, both
# teams' brains). That is the whole game as plain Lua; nothing in it calls the engine or
# requires anything outside those three (that repo's tools/check_sim_purity.sh holds it to
# that). Its view, input, art and tooling stay there.
#
# The copy lands in playground/match/, because its modules are require("match. ...") and
# playground/ is the Defold project's root. It is never edited here: run this again to
# take a newer one. playground/match/SOURCE says which commit it is.
#
#   tools/sync_match.sh              # from ~/Dev/projects/football-game, or $FOOTBALL_GAME
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${FOOTBALL_GAME:-$HOME/Dev/projects/football-game}"
DST="$ROOT/playground/match"

[ -f "$SRC/match/api.lua" ] || { echo "no football-game at $SRC (set FOOTBALL_GAME)" >&2; exit 1; }
if [ -n "$(git -C "$SRC" status --porcelain -- match/api.lua match/config match/sim)" ]; then
	echo "football-game has uncommitted changes under match/: commit them first, so SOURCE names what was copied" >&2
	exit 1
fi

rm -rf "$DST"
mkdir -p "$DST"
cp "$SRC/match/api.lua" "$DST/api.lua"
cp -R "$SRC/match/config" "$DST/config"
cp -R "$SRC/match/sim" "$DST/sim"
find "$DST" -type f ! -name '*.lua' -delete

{
	echo "football-game $(git -C "$SRC" rev-parse HEAD)"
	echo "$(git -C "$SRC" log -1 --format='%cd  %s' --date=short)"
	echo "match/api.lua, match/config/, match/sim/ copied by tools/sync_match.sh. Do not edit."
} > "$DST/SOURCE"

echo "playground/match: $(find "$DST" -name '*.lua' | wc -l | tr -d ' ') files, $(cat "$DST"/*.lua "$DST"/*/*.lua "$DST"/*/*/*.lua "$DST"/*/*/*/*.lua 2>/dev/null | wc -l | tr -d ' ') lines"
cat "$DST/SOURCE"
