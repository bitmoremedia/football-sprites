#!/bin/zsh
# A still of a REPLAY NOTE (notes/NAME.md, NAME.tape.lua: the page's NOTE button).
#
#   tools/note_shot.sh notes/NAME OUT.png                 the moment the note was made on, as the game sees it
#   tools/note_shot.sh notes/NAME OUT.png TICK            ... another tick of its replay
#   tools/note_shot.sh notes/NAME OUT.png TICK CAMERA     ... from a replay's camera (1 the game's, 2 LOW, 3 SIDE, 4 REVERSE, 5 HIGH)
#
# The page in playground/build/web draws it (tools/playground.sh web --no-serve builds
# that): the note's replay is opened in a match begun as its was. If that page's match is
# not the one the note was made by, the picture is of this build's match, not the note's:
# luajit tools/replay_note.lua notes/NAME says which.
set -e
REPO="${0:A:h:h}"
name="${${1:?which note}%.md}"; name="${name%.tape.lua}"
out="${2:?where the picture goes}"
web="$REPO/playground/build/web"
[[ -f "$REPO/$name.tape.lua" || -f "$name.tape.lua" ]] || { echo "note_shot.sh: no such note: $name" >&2; exit 1 }
tape="$name.tape.lua"; [[ -f "$tape" ]] || tape="$REPO/$name.tape.lua"
id="${name:t}"
mkdir -p "$web/notes"
cp "$tape" "$web/notes/$id.tape.lua"
trap 'rm -rf "$web/notes"' EXIT
q="note=$id&still=1&t=0"
[[ -n "$3" ]] && q="$q&note_tick=$3"
[[ -n "$4" ]] && q="$q&rp_cam=$4"
"$REPO/tools/shot.mjs" --size "${NOTE_SHOT_SIZE:-1080x1920}" "$out" "$q"
