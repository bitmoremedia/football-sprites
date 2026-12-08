# football-sprites

Proof of concept: a 3D footballer built as code with
[GeoMeshy](https://github.com/LucasLuchetta/GeoMeshy) (MIT, cloned into
`vendor/GeoMeshy`, not committed), matched to `reference/player.png`.

## Run

```bash
git clone https://github.com/LucasLuchetta/GeoMeshy vendor/GeoMeshy   # built against 7934ab7
python3 -m venv .venv && .venv/bin/pip install -e vendor/GeoMeshy   # numpy + pillow

.venv/bin/python -m meshcraft build models/player/player.py   # GLB/OBJ/STL, LODs, viewer, critique sheet
.venv/bin/python tools/compare.py models/player/player.py     # side by side with the reference + silhouette overlap
.venv/bin/python tools/sprite.py models/player/player.py      # transparent sprite + 8-direction turnaround
```

Everything lands in `models/player/out/`.

## Layout

| path | what |
| --- | --- |
| `models/player/player.py` | the current model (points at the latest iteration) |
| `models/player/iter_0N_*.py` | one file per iteration; each docstring is the critique of the one before |
| `tools/compare.py` | reference vs model at the same camera and scale, silhouette IoU, row-by-row outline error |
| `tools/sprite.py` | flat two-tone renderer with alpha (the reference's look), any yaw/pitch |
| `reference/player.png` | the target art |

## The model

1 m tall, Y up, faces +Z, feet on y = 0. Sixteen named parts, each its own GLB
node: `head`, `hair`, `shirt`, `shorts`, and `hand`, `leg`, `sock`, `boot`,
`studs`, `laces` with `_l` / `_r`. Colours are per-vertex; the palette is at the
top of `iter_01_form.py`.

| export | triangles |
| --- | --- |
| `player.glb` | ~125k (for renders) |
| `player_lod1.glb` | ~32k |
| `player_lod2.glb` | ~12k |

`PLAYER_RES=0.01 .venv/bin/python -m meshcraft build ...` changes the main mesh's
cell size (default 0.006 m).

## Second POC: the same footballer with Sculta (branch `poc/sculta`)

[Sculta](https://github.com/wrong-nebula/sculta) (GPL-3.0) is a Rust modelling
kernel with its own pipe language. It runs here from the prebuilt WASM in the
cloned repo, so only Node >= 18 is needed.

```bash
git clone https://github.com/wrong-nebula/sculta vendor/sculta   # built against c2d1aa9 (v0.4.6)

tools/build_sculta.sh models/player_sculta/player.sculta            # GLB + 4-view PNG + checks (JSON)
.venv/bin/python tools/compare.py models/player_sculta/out/player.glb   # same comparison as the GeoMeshy model
.venv/bin/python tools/sprite.py models/player_sculta/out/player.glb    # same sprite renderer
```

`tools/compare.py` and `tools/sprite.py` take either a meshcraft model file or
a GLB (`tools/glb.py`), so both models are measured and rendered the same way.
They still need the `.venv` with meshcraft from the first POC.

| path | what |
| --- | --- |
| `models/player_sculta/player.sculta` | the current Sculta model |
| `models/player_sculta/iter_0N_*.sculta` | its iterations (full copies; Sculta scripts cannot import each other) |
| `models/player_sculta/out/geomeshy_vs_sculta.png` | reference, both models, both turnarounds |

### Poses

`models/player_sculta/rig.py` makes the Sculta model posable: a pose is a dict
of joint angles, the rig works out where every joint ends up and writes a
Sculta script for it. `models/player_sculta/poses.py` holds the poses (stand,
an eight-step run cycle, kick, headers, volley, overhead, slide, floored,
cheer). The sheet shows each pose three times: three-quarter, straight on and
from behind.

```bash
.venv/bin/python tools/pose_sheet.py              # every pose -> out/poses/*.glb + out/pose_sheet.png
.venv/bin/python tools/pose_sheet.py -90 -20      # same, with another three-quarter camera (yaw pitch)
.venv/bin/python models/player_sculta/rig.py run_3 cheer_1   # just these poses
```

## Playground: the footballer posed live in Defold

`playground/` is a small [Defold](https://defold.com) 1.14 project that shows
the Sculta footballer in the engine `football-game` uses. The mesh is the
standing figure, exported once; the engine poses it every frame from the same
joint angles as `rig.py`, so it can glide between poses, cut between them as
sprite frames would, or be driven by code.

```bash
.venv/bin/python tools/export_engine.py     # the model and poses -> playground/doll/ (after changing either)
tools/playground.sh run                     # the viewer, in a window
tools/playground.sh web                     # the same in a browser: open the address it prints on a phone
```

The viewer has its own buttons, kept clear of a phone's notch and home bar:
`<` and `>` step through the poses, and `MENU` opens `CONTROL HIM` (the pad: run him about and kick, called kicking
below), `KEEPIE-UPPIES`, `SHOW POSES` (through every
pose by itself), `RUN CYCLE`, `STEPPED` (cut between poses as sprite
frames would, instead of gliding), `ZOOM -` /
`ZOOM +` (hold to keep going) and `CAMERA` (the pose sheet's, the match's,
straight on). Drag to turn the camera, pinch to zoom, move two fingers together
to slide the view. With a keyboard: left / right, space, `R`, `S`, `K`, `F`,
up / down or the wheel, `1` `2` `3`. Settings (`pose`, `yaw`, `pitch`, `span`,
`run`, `phase`, `snap`, `auto`, `still`, `keepy`, `seed`, `t`, `dolls`,
`ground`, `menu`, `kick`, `punt`, `demo`, `curl`, `serve`, `shooting`,
`follow`) go on the command line as `--config=playground.pose=kick_2` or in the page's address
as `?pose=kick_2&still=1`; they are listed at the top of
`playground/main/main.script`.

**Keepie-uppies** (`playground/play/keepy.lua`): he keeps a ball up, foot to
foot. The ball is a real one (gravity, bounce, roll, spin). He plans each
touch when the one before is made, glides his hips under it, steps a foot that
is left behind, and bends each leg to where its foot must be
(`rig.reach`), so the boot meets the ball where and when it comes down. Now
and then a touch sends it higher, to a knee or to his head, sometimes a few of
those running: for a knee he leans back out of the ball's way and brings the
knee up under it; for a header he gets under it, dips, and comes up through it
with his head tipped back, sending it anywhere from just over his head to well
above it (the top of the picture goes up with a high ball). Most
touches are good, some are loose or high, and now and then one gets away: the
ball drops, he sags, walks to it and flicks it up again. The name bar counts
the touches. It is plain Lua with its own random numbers, so a `seed` always
gives the same session.

**Kicking** (`playground/play/kick.lua`): a test of how he would act out what
`football-game` has already decided: running about with the ball at his feet
and kicking it the way he faces. The bottom of the screen is that game's own
touch pad (`playground/pad/`, brought over from its `match/input/`): a floating
stick, which starts wherever a thumb comes down in the bottom left part of the
screen, snapped to 8 ways; and `FIRE` (tap to pass, hold to shoot). On a
keyboard the arrows are the stick and `X` or space is the button. The stick is
the screen's: up is up the screen wherever the camera has been turned to, and
the camera opens behind him, so up the pitch is up the screen as in the game.
`HOLD` under `MENU` says what a held kick is: the shot, or the punt of his own
half. After a kick he can run after the ball and take it again; one that has
gone is replaced by a ball served to his feet, rolled in or dropped in on the
bounce.

- The game's side is a small copy of its rules at its 60 ticks a second, with
  its numbers (`M.game`, from its `match/config/defaults.lua`) scaled by this
  ball's size over that one's. The stick's way is at once the way he is going
  and the way he will kick. A loose ball near enough and low enough is his: it
  settles in front of his feet and goes where he goes, swinging round with him
  as he turns. The button locks his run from the press until the kick has
  gone, so the kick leaves the way he was going; after a power kick he stops
  and watches it for `watch_ticks`.
- **His body glides, and that is this playground's rule, not football-game's.**
  There he is at full pace and facing the new way on the very tick (its config
  says: no acceleration, no speed lost in a turn). Here the stick moves a
  point that goes exactly as that does, and his body goes after it on a spring
  that never overshoots (`M.tune.glide`, `turn`): up to pace over his first
  strides (about 80% in an eighth of a second), round a quarter turn in a
  fifth of a second keeping most of his pace, and sliding to a stop. That
  gliding place and facing are where the game has him: the ball at his feet,
  what he can gather and what he can reach to kick are all worked from it, and
  he is drawn exactly there. To play this way in `football-game` its rule would
  have to change; the other way to soften its instant moves, easing only the
  drawing, would show him somewhere the game does not have him. A tap is a pass struck as you let go; a button
  still down after `hold_ticks` is the power kick, struck on that tick; a ball
  not yet in his kick zone is struck the moment it arrives, or missed when the
  swing's window runs out; for `window_ticks` after the strike the stick, read
  against the way the kick went, curls the ball (square or diagonal to it: to
  that side; along it or straight back: not at all); a shot's height is a flight
  plan; and the ball drags, bounces and rolls as that game's does.
- The view's side is his pose, worked out from the game's state alone (ticks
  since the press, ticks since the strike, where the ball was struck, the kind
  of kick, the curl so far), with nothing carried from frame to frame, so a
  replay wound back draws the same thing. The leg draws back from the press,
  further the longer the hold; a full hold comes down to meet the ball on the
  tick it is struck; a tap's boot, which cannot see the strike coming, gets
  there in the two ticks after; then the follow-through, and back to standing
  inside the time the game keeps him from kicking again. He leans the way the
  stick bends the ball.
- Running: he is drawn where the game has him and facing as it has him, and
  leans into speeding up, into a turn, and back as he slows. The run cycle is
  taken by the ground he has covered, at the game's leg rhythm (`stride`), with
  his hips held nearly level (`bob`; left to the cycle they bounced 6 cm with
  every step) and his boots kept on the grass by bending the leg. A pass in
  stride is the kicking leg laid over the run, and a shot brings his standing
  foot down for the strike. The camera does as the game's does: it aims a
  little ahead of where he is running and eases onto that.

The grass is mown in squares while he kicks, and the camera goes out after the
ball, so that its pace and its bend can be seen. `DEMO` under `MENU` has the
pad play by itself, each press the next: `RUN` (a run, a pass in stride and a
shot on the run), `TURNS` (through each of the 8 ways), then a standing `PASS`,
`SHOT` and `VOLLEY`, over and over; touching the pad takes him back. The same
are `?kick=1&demo=run` and so on in the address (with `miss` too, and `curl`
for the stick after a standing kick).

**How many can a phone carry?** `?dolls=22` (or
`--config=playground.dolls=22`) stands 21 more round him in two teams, every
one posed every frame, and the name bar shows what the posing costs a frame
and the frames a second. `tools/playground.sh smoke --config=playground.dolls=22
--config=display.vsync=0 --config=display.update_frequency=0` prints the same
for the desktop with the frame rate uncapped.

How it works:

- `tools/export_engine.py` builds the standing figure with every piece rigid on
  one of 14 bones (the shoulder becomes a ball, as elbows and knees already
  are) and writes one GLB. Each vertex carries its bone and its colour slot.
- `playground/doll/rig.lua` is `rig.py`'s kinematics in plain Lua: a pose in,
  each bone's turn and move out. It also rests the lowest point of any pose on
  the ground. `doll/anim.lua` makes the in-betweens and the run cycle.
- `doll/doll.vp` moves each vertex by its bone; `doll/doll.fp` is
  `tools/sprite.py`'s two flat tones with the light fixed to the camera.
  `doll/shadow.*` draws the same figure flattened onto the ground.

Checks:

```bash
luajit test/rig_spec.lua                           # the Lua rig against rig.py, every bone of every pose
luajit test/keepy_spec.lua                         # four minutes of keepie-uppies, six sessions: boot, knee and head on the ball, the ball not through his head, nothing under the ground
luajit test/kick_spec.lua                          # the game's rules for running, dribbling and kicking, the boot on the ball at the strike, minutes of running about with nothing that jumps, a rewind drawn the same
.venv/bin/python tools/export_engine.py --check    # rigid pieces against rig.py's own build of each pose
tools/playground.sh smoke                          # the engine through every pose, some keepie-uppies, a run and a pass, no errors in its log
tools/playground.sh web --no-serve && .venv/bin/python tools/compare_engine.py   # engine stills against tools/sprite.py
tools/shot.mjs out.png 'pose=cheer_1&still=1'      # a still of the browser build (headless Chrome)
```

| path | what |
| --- | --- |
| `playground/doll/rig.lua`, `anim.lua`, `puppet.lua` | the skeleton, the in-betweens, and the hand-off to the shaders |
| `playground/doll/doll.glb`, `ball.glb`, `rig_data.lua`, `poses.lua`, `playground/render/ground.glb` | written by `tools/export_engine.py`; do not edit |
| `playground/play/keepy.lua` | keepie-uppies: the ball, the touches (feet, knees, head), his body |
| `playground/play/kick.lua` | kicking: the game's run, dribble, button, ball and aftertouch, and his pose from them |
| `playground/pad/` | `football-game`'s touch pad (floating stick, `FIRE`), less its second button |
| `playground/render/ground.*` | the mown grass under the kicking |
| `playground/main/main.script`, `hud.gui_script` | the viewer and its buttons |
| `playground/render/playground.render_script` | grass, shadows, figures, buttons |
| `playground/web/page.css` | the browser page: canvas edge to edge, touches go to the viewer |
| `tools/playground.sh` | build, run, smoke, web; uses the installed Defold editor's jar and JDK |

Needs the Defold editor installed (`/Applications/Defold.app`, or set
`DEFOLD_APP`), `luajit` for the Lua test, and Chrome and Node >= 20.10 for the
stills. Sculta is only a build tool here: `playground/` holds the generated
mesh and code written in this repo.
