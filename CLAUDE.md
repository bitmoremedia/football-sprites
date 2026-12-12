# football-sprites

A football game in Defold: an 11 v 11 match played by one posed 3D footballer model, drawn
in a flat, two-tone retro style. The owner plays it in a browser on a phone and an iPad.

## Read before you change

| changing | read |
| --- | --- |
| anything | `README.md`, the part about it (it is long: search it) |
| the stadium | `playground/STADIUM.md` |
| the world beyond the stadium | `playground/WORLD.md` |
| the match's rules, men, ball | the header of the file in `playground/match/sim/`, and `playground/match/SOURCE` (what is this repo's own) |
| what is drawn in a match | the header of `playground/main/match_mode.lua` |
| a `MENU` button | `README.md`, "Adding a button to MENU" |
| anything the owner is still deciding | `README.md`, "Waiting on the owner, known gaps, and things not built" |

Headers say why a thing is as it is, often in the owner's words. Keep them true when you
change the code, and write down there what the owner decides.

## House rules

- **The drawing is the match.** Draw a man or the ball only where the match has him, at the
  match's size. To make something bigger, faster or elsewhere, change the match's value. If
  only the drawing can change, say why and get a yes first. (One exception is agreed: a
  ball near his feet, `playground/play/gameview.lua`. In the game's view the near end of
  the stadium is another: `playground/STADIUM.md`.)
- **The ball never skips** and is never pulled to a man. After a change to how it is
  received or carried, check how far it moves tick by tick
  (`luajit tools/note_trace.lua notes/NAME MAN FROM TO` on a replay note where it happens;
  `test/aim_spec.lua` counts skips through a match).
- **Turning and pace are instant.** No acceleration or turning time. If running looks
  jerky, fix the animation.
- **Sizes are locked:** pitch, goal, ball, footballer. CONTROL HIM and the 11 v 11 match
  take them from the same place (`match.sized()` in `playground/play/match.lua`).
- **Everything is reached from MENU.** Never give the owner an address with parameters, or
  build a feature that needs one. They are for our own stills and tests.
- **The match's code is owned here** (`playground/match/`). Copy nothing from
  `football-game`, and do not change that repo.

## Working

- Commit and push each finished, checked change on the branch you are on, `main` included,
  without being asked. No new branch or worktree for ordinary work unless asked. Never
  force-push. `vendor/` and `notes/` are not committed.
- A change whose effect on the owner's devices is unproven goes on a pushed branch of its
  own, and is merged once they have tried it.
- Other sessions may be working in other worktrees: look at `git worktree list`, and fetch
  before touching `main`. Never use a bare `git stash`: the stash is shared.
- This repository is public: no names, network addresses or keys in it.
- Tell the owner the result first, in plain words: they read on a phone.

## Run, build, test

```bash
tools/playground.sh web --no-serve    # rebuild the page after a change; an open page reloads itself
luajit test/match/run.lua -q          # the match's own tests
luajit test/match_spec.lua            # the match as drawn (minutes)
tools/playground.sh smoke --config=playground.match=1 --config=playground.human=0   # the engine; read playground/build/smoke.log
node --experimental-websocket tools/shot.mjs OUT.png "still=1&match=1&t=200"        # a still: look at it
```

The other specs and what each is for: README.md, "Checks".

- `test/match_spec.lua` and `test/aim_spec.lua` take five to eight minutes each: give them
  a long timeout, and run them one after the other.
- The smoke run ends itself after 240 frames. If it never ends, a script error stopped the
  frames being counted: run it under a time limit and read `playground/build/smoke.log`.

- **One long match run at a time,** and `collectgarbage()` at least every 500 ticks in your
  own scripts: several at once have used up this machine's memory and crashed it.
- **Read a test's own exit code,** not that of a `tail` or `grep` after it.
- **A test that samples one seed's match can fail with nothing wrong:** any change to the
  match plays every seed differently. Compare over several seeds. If it is only that,
  sample more matches; do not loosen the limit.

## The page on the owner's devices

- Port 8112 is the page they open. See which checkout it is served from before you say a
  change is on it. Give them one address to test, and stop servers you started when done.
- A device on iOS 27 is about 30 times slower over plain `http://`: serve over https
  (README.md, "Over https"). Rule this out before blaming a change for a slow device.
- NOTE in a replay saves the owner's comment and the replay to `notes/` in the checkout
  being served: `luajit tools/replay_note.lua notes/NAME`, and `tools/note_trace.lua` for
  what happened in it. Look into a note before you change the match: a note made before a
  change to the match's saved state can only be opened at the note's own commit
  (README.md, "REPLAY NOTES").
