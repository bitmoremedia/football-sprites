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
| `playground/` | the footballer, and the match, live in the engine (below) |
| `CLAUDE.md` | where an agent starts: the house rules, what to read, how to test |
| `playground/STADIUM.md` | the stadium round the match: where it is, how to add a ground, what is decided, what is wrong |
| `playground/WORLD.md` | the world beyond the stadium, out to the planet: how it works, how to build a place, what is decided, what it costs, what is wrong |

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

The page is always opened by its plain address (it is used from a phone's
home screen): everything in the viewer is reached from its `MENU`, and nothing
is ever put in the address. So that the plain address always shows the latest
build, the server (`tools/serve_web.py`) tells browsers to keep no copy, and
the page asks for the latest build's stamp when it opens and whenever it is
brought back, and loads itself again if its own is older. Rebuild with
`tools/playground.sh web --no-serve` while it is being served.

**How many frames a second.** In a browser the page draws at most 60 frames a second, even
on a screen that refreshes 120 times (`cap` in the settings), and when nothing in the picture
is moving and nothing has touched the page for a second and a half it draws 10: every frame
is the whole page's work, and a phone or a tablet gets hot doing it for a picture that has
not changed. A touch ends the rest at once. FRAMES in MENU makes the 60 a 30: half the drawing
again, less smooth, and the match still played at its own pace. It is the page's own doing (`FRAME_PACE` in
`main/main.script`), and with COST on the page says how many frames it drew whatever is on.

**How sharp the picture is.** A phone's screen has two or three pixels each way to a point,
and the picture is worked out for every one of them in every frame: most of what makes a
phone hot. So a page begins by drawing two thirds of them each way (under half the pixels)
and spreads the picture over the same screen, a little softer; SHARP in MENU changes it
(FULL, 2/3, HALF: the page loads again to draw that way, and keeps the choice). It never
draws fewer than one pixel to a point, so a desktop's window is as it was. The grass's
unevenness is looked up in a picture (`render/noise.png`, made by `tools/grass_noise.py`)
where it used to be worked out for every pixel: the grass was nearly half of what a frame
of the match cost the graphics chip, and is now about a quarter.

**Over https, for iOS 27.** From iOS 27 Safari runs a page that came over plain
`http://` without its fast engine ("Enhanced Security", WebKit bug 324968, and
meant): the match is then some thirty times slower on an iPad. Over `https://`
it is as it was. `tools/https_cert.sh` makes this Mac a certificate authority
of its own (held to private networks; its key stays in `~/.football-sprites/https`
and is never copied anywhere) and a server certificate for this Mac's addresses;
`tools/serve_web.py PORT FOLDER server.crt server.key` then serves over https.
Each device is told to trust the authority once: open `ca.crt` on it, install
the profile, and switch it on under Settings, General, About, Certificate Trust
Settings. If this Mac's address changes: `tools/https_cert.sh --again`.

The viewer has its own buttons, kept clear of a phone's notch and home bar:
`<` and `>` step through the poses, and `MENU` opens `CONTROL HIM` (the pad: run him about and kick, in the
match's own kick-about, below), `KEEPIE-UPPIES`, `SHOW POSES` (through every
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

**`CONTROL HIM`** (`MENU`) is the match's own kick-about (`play/match.lua`,
`about`; the match's `sandbox` mode, `playground/match/sim/sandbox.lua`): one
man of yours on the match's pitch, with the match's goals, the match's ball,
and the match's keeper in the far goal. Nothing in it is a copy: his running
and kicks, the ball at a post, in a net or off a keeper's hands, and the
keeper's saves are the 11 v 11 match's own code, with the same goal size, shot
heights, held kick and keeper as that match (`match.sized()`,
`match.GOAL_KEEPER`), and it is drawn the same way (`main/match_mode.lua`).
It is there to try the match's sizes and feel with one man, so no number the
two modes both have may differ: where the team match has its own number for
something `football-game`'s kick-about has too (a tap is struck at 26 m/s and
does not stray, where that kick-about's is 21 and strays a little), this one
takes the team match's (`match.AS_MATCH`).

- It begins with him on the ball 3 m outside the far penalty area
  (`match.ABOUT_OUT`), 4 m right of the middle. After a goal he is put back
  there on the ball; the name bar counts the goals.
- There are no throw-ins or corners: the ball stays in play past the lines, as
  far as the run-off (5 m), where a wall nobody sees turns it back. One lying
  still behind a goal line is fetched back to where he began.
- `GOAL: TOP` / `GOAL: BOTTOM` under `MENU` is which goal he shoots at: the
  far one, or the near one seen from behind. The keeper is in that goal and he
  and the ball begin at that end (the match's own swap of ends).
- `KEEPER: ON` / `KEEPER: OFF` under `MENU` stands the keeper down, to see
  the ball go into the net: the match's own shooting practice
  (`keeper.active` 0: he stands still and its ball passes through him), and
  he is not drawn. It opens on `ON` each time.
- REPLAYS, in the 11 v 11 match and CONTROL HIM (`play/replay.lua`,
  `main/match_mode.lua`). Nothing is filmed: the match takes the same step
  from the same state and the same pad every time, so a tape is kept of every
  tick's pad, of what was written to the match's settings, and once a second
  of the whole match as it stood; a replay puts the match itself back and
  plays the tape into it, so it is drawn by everything that draws the match,
  from any camera, and the match as it was is put back when it ends.
  `REPLAY`, under `II` and `MENU`, shows the last 10 seconds (`REPLAY: LAST`
  under `MENU`: 5, 10 or 20). A goal is shown again by itself just before
  the ball is set down, from 4 seconds before it and at half speed as it goes
  in, and then the match goes on (`GOAL REPLAYS` under `MENU`: on as it
  opens; both are kept between visits). A replay's own buttons, along the
  bottom: `|<` to its start, `-1` and `+1` a tick back and on (held: tick
  after tick), `II` / `>` to stop and run it, `x1` its speed (a quarter,
  half, the match's, double), `CAM` (the game's, then the free camera
  `LOW` from behind him, from the `SIDE`, in `REVERSE` from behind the goal
  and from `HIGH`; a finger turns those and two fingers slide and zoom them),
  `Z -` and `Z +`, and `LIVE` back to the match. Touching any of the first
  five in a goal's own replay keeps it until `LIVE`. For pictures:
  `rp=0.5&rp_cam=3` stands a replay half a second from its end, seen from its
  third camera (and `rp_span=40` draws that camera back: 59 is its furthest).
- REPLAY NOTES: a comment on a moment of a replay, sent with the replay
  itself. `NOTE`, among a replay's buttons, stops it there, asks for the
  comment and posts both to whoever serves the page (`tools/serve_web.py`),
  who keeps them in `notes/` in the checkout (not in git, not served):
  `NAME.md`, the comment with the tick, the mode, the camera, the commit and
  the build; and `NAME.tape.lua`, the replay as text (the match as it stood
  before the replay and every tick's pad since: `play/replay.lua`'s note).
  The name bar says `NOTE SENT`, or `NOTE NOT SENT`. To look into one:
  `luajit tools/replay_note.lua notes/NAME` prints the comment and the match
  tick by tick round that moment (and whether this checkout's match is
  exactly the one the note was made by: if not, check out the note's commit);
  `tools/note_shot.sh notes/NAME out.png [TICK] [CAMERA]` is a still of it
  from the built page. A note is only ever read as a table, never run.
  Looking into one, as it has gone so far:
  - `luajit tools/note_trace.lua notes/NAME` lists every kick, touch and goal
    of the replay with its tick and its men, which is how the moment a
    comment is about is found (the owner need not stop on the exact tick:
    the comment and the whole replay have been enough). With `MAN FROM TO`
    it is that man and the ball tick by tick: how far the ball moved, and
    where it is to him. That column is the check that the ball never
    skips.
  - A note is opened by the match of the checkout it is read in. After a
    change to the match's rules the replay is this checkout's from the
    note's start, and stops being the note's own from the tick the change
    first bites: that is how a fix is tried on the very moment it was
    reported in (the pad's ticks after that are the owner's answers to a
    match that is no longer there, so only the moment itself is evidence).
  - A change to the SHAPE of the match's saved state (a new field of a man,
    of the ball, of a brain's mind) is another matter: no older note can be
    opened at all, and the reader says which commit to check out. A setting
    a note lacks is filled in from this checkout's by the reader, but not by
    the page, so `tools/note_shot.sh` refuses such a note until it is
    re-saved. So: look into a note before changing what it is about, and
    quote what it showed in the header of the rule it led to, because the
    note itself may not open again.
- `CROSSES` under `MENU` has the ball crossed in to him instead, for headers
  and volleys (`FIRE` as it gets to him): the match's own header practice
  (`sandbox.crosses`, `match/sim/cross.lua`). It is put down out wide a moment
  before it is struck, each wing in turn: most are whipped in across the goal
  in front of him, some driven in low, the rest played to where he stands. He
  begins on the edge of the penalty area, is put back there after a goal, and
  the next cross comes once the ball is finished with (one that comes to his
  feet is his to shoot first). On this pitch they come from 41 to 47 m out,
  further than a picture that follows the ball holds, so with crosses on the
  camera holds both him and the ball, drawing back as far as that takes
  (`main/match_mode.lua`, `CROSS_SPARE_M`).
- He runs any way at all (the match's `sandbox.any_way`, which this repo
  added; `STICK` under `MENU` had the choice of the 8 ways until 11 Dec
  2026), and `VIEW` under `MENU` is the match's.
- `RATINGS` under `MENU` sets his (`FOR: YOU`: pace, shooting, heading,
  volley) and the keeper's (`FOR: KEEPER`: agility, speed, handling), 1 to 10,
  as it goes. They are the match's own `YOU` and `OPPOSITION` ratings, so a
  change here is the 11 v 11 match's too, and they are kept between visits.
- `?about=1` (or `--config=playground.about=1`) opens on it, for pictures and
  the smoke run; with `demo=1` the pad plays by itself, and `crosses=1` has the
  crosses on.

**Kicking** (`playground/play/kick.lua`) is what `CONTROL HIM` was before: his
own session with its own copy of the game's kicking rules, its own ball and
football-game's pitch painted on the grass, and no keeper. `MENU` no longer
opens it; `?kick=1` still does, for pictures, its demos and the smoke run, and
`test/kick_spec.lua` still checks it. It was a test of how he would act out what
`football-game` has already decided: running about with the ball at his feet
and kicking it the way he faces. The bottom of the screen is that game's own
touch pad (`playground/pad/`, brought over from its `match/input/`): a floating
stick, which starts wherever a thumb comes down in the bottom left part of the
screen, snapped to 8 ways; and `FIRE` (tap to pass, hold to shoot). On a
keyboard the arrows are the stick and `X` or space is the button. The stick is
the screen's: up is up the screen wherever the camera has been turned to, and
the camera is behind him, so up the pitch is up the screen as in the game.

**A controller** (the owner, 11 Dec 2026: "can we look at getting bluetooth
controller connectivity working so I can test on my phone and ipad with a
controller"). A Bluetooth pad paired with the phone or the iPad plays kicking,
CONTROL HIM and the match (`main/gamepad.lua`). The page reads it itself
(`navigator.getGamepads`, once a frame), by the browser's "standard" layout,
which an Xbox, a PlayStation, a Switch Pro or an MFi pad all have there; the
engine's own gamepad bindings go by each controller's name, which every
browser spells its own way, so they are not used. A controller is not there
for a page until one of its buttons has been pressed.

| On the controller | What it is |
|---|---|
| left stick | the stick, any way |
| the four-way pad | the stick, 8 ways (the arrow keys) |
| A (the bottom of the four; a PlayStation's cross) | `FIRE` |
| B or X (the right, the left) | `THRU` |
| START (OPTIONS, +) | `II` |
| Y (the top) | `REPLAY`; in a replay, `LIVE` |
| in a replay: START | play or stop |
| in a replay: LB / RB, or left / right | a tick back / on (held: a tick a frame) |
| in a replay: up, down | its camera, its speed |

A, B and X do nothing in a replay, so a thumb still on `FIRE` does not stop a
goal's own. Whichever was touched last is the pad in use: the stick and `FIRE`
drawn on the glass go while it is the controller, and a touch on the grass
brings them back. `PAD` under `MENU` says whether the page sees one (`ON`,
`NONE SEEN`, `NO SUPPORT`, `ERROR`), is lit while it is the one in use, and a
press says what it is in the name bar. MENU itself is still worked by touch.
The stick is at rest inside a fifth of its travel and all the way over a
little short of its edge (`DEAD`, `FULL`). A replay keeps what the pad did
tick by tick, whichever pad it was, so a controller's play replays as it was.
`tools/shot.mjs` can give the page a made-up controller (`pad=`, `wait=`) for
pictures of all this; not checked on a real controller here.

**Any way at all.** football-game's stick is snapped to 8 ways. Here it is
not snapped, for anybody (`MENU` had the choice, `STICK`, and for the match
`YOU` and `CPU`, until the owner, 11 Dec 2026: "can we drop eight Ways? i'm
happy with everywhere direction for all"; the match still has its 8 ways,
which only tools and tests ask for): he faces and
runs exactly where the thumb points, still at his one pace and still turning
at once, the ball at his front, and a kick leaves the way he faces. The curl
after a kick goes by the stick's angle off the line of that kick, whatever
line it is: within 15 degrees of it, ahead or straight back, nothing (a thumb
still pointing where he ran does not bend it; CONTROL HIM has the match's two
numbers for this as its own, `aftertouch.any_curl_from` and `any_curl_full`:
without them a thumb held dead still bent every kick all it could, one way
or the other); from there more the further
round it is; and from 45 degrees off it, all it can. No way is a diagonal, so
no kick has the game's lesser curl for one. The arrow keys are 8 ways
whatever. In the rules it is
`any = true` to `kick.new`.

He is on football-game's pitch, drawn to this world's scale (its lines are in
`render/ground.fp`, from the copy of that game's numbers in `play/kick.lua`),
and kicking opens in the **game's view** (`CAMERA: GAME`,
`play/gameview.lua`). football-game draws its pitch flat, as a map: a metre
up the screen is as long as a metre across it, and a height is drawn straight
up the screen at 0.75 of its length. Its players are pictures stood on that
map. So it is here: the grass is the map, and he is drawn as a camera 41
degrees down sees him (where a height is 0.75 of its length), unstretched,
stood on the map where the game has him. A metre of running covers the same
screen in all 8 ways. (From one plain camera at 42 degrees, running up the
screen covered two thirds of what running across it did; and one camera made
to draw the map stretches him a quarter taller.)

What that costs is within his reach. A step up or down the screen is drawn
at two thirds of its length, as his camera sees it, and the map has it whole;
so a ball at his feet is drawn where he is drawn to have it, in his picture
and not on the map. That moves it up or down the screen by a third of its
distance from him: 0.13 m at the furthest of a dribble, never more than
0.19 m, nothing to either side, and nothing at all once it is 1.3 m from
him. Running up or down the screen his feet also cover less grass than he
does. `test/view_spec.lua` holds the view to all of this.

The view is fixed, and as near as the game opens, which on a phone is small:
`ZOOM` steps it, between the game's own nearest and furthest. `CAMERA`
changes it for the `FREE` camera, one plain camera from behind him at 42
degrees, which can be turned and slid about: for a close look, and for
replays, since his pose is worked out from the game's state alone and can be
drawn from anywhere.
`HOLD` under `MENU` says what a held kick is: the shot, or the punt of his own
half. `FOOT` says which foot he kicks with, his right or his left: his own
ball is kicked with it, prodded on with it as he runs and stopped with it (a
loose ball on the other side of him is kicked with the other), and a
left-footed kick is a right-footed one in a mirror. The kicking leg comes
across him: drawn back a little out to its own side, down through the ball,
and up across the front of him. After a kick he can run after the ball and take it again; one that has
gone is replaced by a ball served to his feet, rolled in or dropped in on the
bounce.

- The game's side is a small copy of its rules at its 60 ticks a second, with
  its numbers (`M.game`, from its `match/config/defaults.lua`) scaled by this
  ball's size over that one's. He faces the stick's way and is at his full pace
  on the tick it is pushed: no speeding up, no turning circle, no speed lost in
  a turn, which is that game's rule and is kept here. He stops in a fifth of a
  second when it is let go. A loose ball near enough and low enough is his: it
  settles in front of his feet and goes where he goes; turning on the run it is
  in front of him the new way at once, and turning from a standstill the ball
  stays and he steps round behind it. The button locks his run from the press
  until the kick has gone, so the kick leaves the way he was facing; a power
  kick stops him dead and he watches it for `watch_ticks`.
- Running with the ball he prods it on: once a stride, as his right foot comes
  through, the ball is knocked a little further ahead (`push`, 14 cm) and he
  has caught it up by the next touch. That is football-game's full dribble
  (`dribble.sticky 0`, `push_distance`) rather than the pinned ball it ships
  with, and the touch is timed by his stride so that a boot is there to make
  it. It is the game's ball that moves, so it is drawn where it is. With the
  button down for a kick there are no touches. When the stick is let go the
  ball slows quicker than he does and has stopped in front of his feet when he
  has; as he stops his right foot goes up onto the ball's shoulder, toes up and
  his leg straight out in front of its hip, rests there, and comes back down
  (`trap_*`). Pushing the stick or pressing the button takes it off
  at once: neither waits for it.
- Running: he is drawn where the game has him and facing as it has him, with
  nothing about his place or facing smoothed (a spec checks it). Only his pose
  eases: his legs take a few ticks to get from standing into the run cycle
  (`run_in`) and he leans forward a little as they do. The cycle is taken by
  the ground he has covered, at the game's leg rhythm: `stride` 2.1 m a cycle,
  about four and a half steps a second at his pace (it was 1.5 m, over six
  steps a second, which read as scurrying). His hips are held nearly level
  (`bob`; left to the cycle they bounced 6 cm with every step) and his boots
  kept on the grass by bending the leg. A pass in stride is the kicking leg
  laid over the run, and a shot brings his standing foot down for the strike.
  The camera does as the game's does: it aims a little ahead of where he is
  running and eases onto that.

The grass is mown while he kicks, and in the match: two tones of green in
bands 2.4 of this world's metres wide (6.5 m of the match's), with a grain of
fine fibres lying the way each band was mown and tufts among them
(`render/ground.fp` makes it; the
look is `football-game`'s grass and the owner's drawings of 10 Dec 2026). Where one
band meets the next the edge is not ruled: it strays a little, unevenly, and
is ragged with the grass along it (the owner's choice of four looks tried).
Its two greens are the yellower green of real pitches, the two tones closer
than they were: the owner's choice of five tried, which came from measuring
photographs of real pitches (`render/ground.fp` says what was measured). The
darker tone is 6% less bright than the lighter (the owner's choice of four).
It has no lighter and darker patches: they made the ground look lumpy from
far off, and the owner had them taken out. `GRASS`
under `MENU` goes round the eight ways it can be mown, and the one chosen is
kept between visits: `STRIPES` along the pitch, `BANDS` across it,
`DIAMONDS`, `CHECKS` (as it opens), `DIAGONAL` stripes, `CIRCLES` (rings
about the centre spot, one of their edges under the centre circle's line),
`TARTAN` (stripes along with bands across mown over them: three tones, the
darkest where both fell) and `PLAIN` (no pattern: one tone, between the two). They are mown on
the ground, so the one camera sees them as it sees the centre circle: 0.66 as
long up the screen as across it. The camera goes out after the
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

**The 11 v 11 match** (`MENU`, `11 v 11 MATCH`): `football-game`'s whole match,
played by these footballers.

- The match came from `football-game` and is this repo's now, to change here.
  `playground/match/` (`api.lua`, `config/`, `sim/`) is the whole game as plain
  Lua with no engine calls: the rules, the ball, the goals as the ball meets
  them, the keepers, both teams' brains, throw-ins, corners, free kicks,
  penalties, the clock and the score. Its own tests came with it
  (`test/match/`, run by `luajit test/match/run.lua`), and so did the check
  that keeps it pure and the same on every machine
  (`tools/check_sim_purity.sh`). `playground/match/SOURCE` says which commit of
  `football-game` it was taken at and what has been changed here since. That
  game's view, input and art were not brought over, and nothing is copied
  from it any more.
- `playground/play/match.lua` is the way in and out of it: a pad in (the same
  pad as kicking, driving a man of the home side; the match moves it from man
  to man itself), and every man and the ball out, in this world's places and
  at its scale. Nothing the match says is smoothed: a man is where it has him,
  facing as it has him.
- The match has no limbs. A man in it is a place, one of 8 facings, a pace and
  a few facts (a swing is open, he is in a header, a slide, a keeper's dive),
  and off his feet he is one solid piece from his feet to his head or hands.
  `playground/play/match_pose.lua` works his pose out from that: the run cycle
  by the ground he covers (a shorter stride and less of it at a jog), the
  kick's two poses, the header, volley and overhead kick, the slide, lying
  floored, a keeper ready, diving, down and holding the ball, the three
  celebrations. Off his feet his trunk is laid along the match's own line, and
  the end of him that plays the ball is put where the match has it: a keeper's
  hands, a diving header's head, a slide's feet. Only his joints ease.
- The goals are meshes made from the match's own numbers
  (`tools/export_goal.lua`): the posts, the bends and the bar, and behind
  them a stadium's box net on poles (a first pass, 10 Dec 2026, for the owner
  to look at; `football-game`'s goal was the start): the net hangs free of
  the frame, a white rope along the top of its back bows down in the middle
  and is hung by a string at each end from a thin dark pole outside the post
  and behind the net, and another rope lies along its foot. The net is the
  match's own box, 2.4 m deep (`GOAL_DEEP` in `play/match.lua`), and the
  poles are the match's too (`GOAL_POLE`: its ball and its men meet them);
  the ropes and strings are only drawn (`BOW`, `ROPE`, `STRING` in
  `tools/export_goal.lua`). The shader draws the net's cords
  (`render/net.fp`).
- The net moves (`play/net.lua`, `render/net.vp`). The dent is the match's
  own (`match/sim/ball.lua`, THE SOFT NET; `ball.net_*` in its config): from
  inside the goal its ball goes on into the net, up to three quarters of a
  metre for a full shot, and is stopped. The net has hold of it along itself
  too: a ball that arrives at an angle carries on across the net, taking the
  piece of net that has hold of it with it, is pulled back harder the further
  it goes (`net_pull`) while it rolls on through the net (`net_slip`), and so
  runs out across, losing most of that pace early and easing to rest (at
  `net_pull` 7 and `net_slip` 16 the net rubs it away; at 4 and 3 it was a
  spring that stiffened, and the ball stopped short as at something in its
  way: the owner, "an imaginary blocker"); what little it comes back, the net pulls
  with all it has only while the ball still carries it on, and with
  `net_recoil` of that once it has stopped (the owner's replay note of the
  same day, of one that swung 1.3 m back: "the ball seemed to hit an
  imaginary wall") (the owner, the same
  day: "in a real net it would take into account the angle of the ball as it
  arrives and move accordingly across the net"); the picture's net goes with
  it (`CARRY_SHARE` in `play/net.lua`), bunched up ahead of the ball and
  stretched behind. The net next door gives too: a ball in the back net's
  pocket that runs on into the side net (or one in the side net's that runs
  into the back) is not stopped dead there, that net is pushed out as well and
  brings it back, the net's second dent (`net_p2`, `net_d2`; the owner, the
  same day: "the side net needs to bulge too"). All the while it lies in the
  net's pocket and slides down it, slower than it would
  fall, the pocket closing as it nears the grass, and is eased back to where
  the net hangs and let go there; the dent then swings until it is still
  (the owner, 10 Dec 2026: before, it "just drops dead as it hits the net"); the picture's net is
  bent exactly there, so the deepest point of the net is on the far side of
  the ball. Round it the net wraps the ball, is drawn tight to it like a tent,
  and is pulled in toward it, so the top rope dips to the ball, the roof and
  sides come with it and the strings to the poles follow. Two things are only
  drawn: the net round the strike is thrown out and swings back more slowly,
  and a ripple runs out across it; a ball that hits the net from outside
  throws it inward the same way. The net is tied along the posts and bar and
  free behind them. Its numbers are at the top of `play/net.lua`. For
  pictures: `about=1&demo=1&shot=30` has him shoot with the keeper stood
  down, and `net_panel=1&net_depth=0.6` poses a net with a dent in it.
- The game's view follows the ball as that game's camera does. `ZOOM`
  (or a pinch) goes out until the whole ground is small in the middle of the
  picture, and a replay's free cameras go as far (`ZOOM_OUT_M` in
  `main/match_mode.lua`; the owner, 12 Dec 2026). With `WORLD` on it goes on
  past the stands, over the town round the ground, out to the planet
  (`playground/WORLD.md`). `RESET ZOOM`, under `REPLAY` while the
  zoom is anything but the default, glides it back to the default (`zoom_default` in
  `main/main.script`: 1 for now; the owner wants it to be a setting players choose). Past
  the streets a tap on the football over the ground, or on the stadium, does the same
  (`world/home.lua`). What
  two fingers ask of the zoom, and why a new pinch never zooms at once: `play/pinch.lua`.
  A ring on the grass marks the man the pad
  drives. The name bar has the score and the clock.
- The pad has that game's second button, `THRU` (the through ball; `C` on a
  keyboard), in the match only: kicking has no through ball.
- The ball's turning is the match's (`match/sim/turn.lua`, `ball.turn_*` in its
  config; the owner, 10 Dec 2026: "the ball spin throughout the game, it's very
  basic right now. needs a from scratch rebuild"). Before, the match knew one
  number of it (the curl that bends a kick) and the drawing made up the rest.
  Now the match's ball has all of it: how it is turning about three axes and
  how it is turned, in its state, so in a snapshot and a replay. It is one
  way: the turning never moves the ball (its flight, bounces and curl are as
  they were); it is what the flight and the contacts say it must be.
  - Struck along the grass it skids and then rolls (the grass takes hold in
    about a quarter of a second for a tap); at a man's feet his touches take
    hold of it faster, so it rolls the way he turns with it.
  - A lofted ball spins back by how steeply it climbs, a shot on a flight plan
    as a driven ball does, the chip a lot, a dipping free kick forward. A
    header has less.
  - A ball whose line bends is spinning that way about the upright (a
    kicker's curl, a free kick's bend), and keeps that spin for the rest of
    its flight.
  - A bounce grips it: a ball that lands spinning back leaves rolling forward.
    A post, the bar, a wall, a keeper's hands or a body sets it turning over
    what it met (off a post it comes away spinning like a top).
  - In a net's pocket it rolls over the net as it slides down or across it;
    in a keeper's hands, or put down, it is still.
  - The ball is painted by its own shader (`doll/ball.fp`: the same twelve
    dark panels, worked out, not read from the mesh), which smears the panels
    round the axis over the turn the ball makes while a frame is on screen
    (`SHUTTER` in `doll/puppet.lua`, half a frame). Slowly turning it is
    sharp; quickly it is soft bands about its axis, and it cannot seem to
    turn the wrong way. A paused replay is sharp, and between ticks it is
    turned evenly, so slow motion is smooth. Kicking and keepie-uppies have
    their own balls and their own older turning, on the same shader.
- The match's ball is 0.38 m in radius (`BALL` in `play/match.lua`;
  `football-game`'s is 0.27), and it is drawn exactly that size: what is seen
  to touch a post, a boot or a keeper's hands is what the match has touching
  it. Nothing in the match is drawn a different size from the one it is
  played at; to change how big something looks, change the match's number.
- Every footballer's shadow is thrown long across the grass by a low sun
  (`CAST` in `doll/puppet.lua`), in the match and out of it. A man laid on
  the grass (a keeper down, a slide, a man floored) throws his much less
  (`LAID` in `main/match_mode.lua`). The ball's is straight under it. A
  shadow is shade laid over the grass, leaving it about half as bright as it
  was (`tint` in `doll/shadow.material`), so the mowing, the grain and the
  lines show through it; the render script lays it once on each bit of grass,
  so two shadows that meet are one.
- A man with the ball prods it on as he runs, as in kicking. That is the
  match's own now (`match/sim/dribble.lua`, THE PROD; `dribble.prod*` in
  `match/config/defaults.lua`): once a stride, as his kicking foot comes
  through, the ball is knocked 0.1 of the match's metres further ahead and he
  catches it up (it was 0.38; the owner, 10 Dec 2026, since the men were sped
  up: "the knock ahead looks odd. maybe it should be such a small knock ahead
  it's not actually noticeable", and of four sizes tried on a phone the
  smallest). It is still his all the while. The two steps
  of a man's run cover 11.1 m of the match's (`dribble.prod_stride`): four
  steps a second flat out, where it was 5.67 m and eight (the owner, 10 Dec
  2026: "the leg and arm movement ... happen far too frequently ... I'm happy
  with how fast the player moves across the ground", and of five rhythms
  tried on a phone, "4 A SEC is best"). His pace over the ground is not
  changed; his legs are drawn by the match's stride (`play/match_pose.lua`),
  so his boots slide a little over the grass. The match keeps each man's
  stride and his legs here run by it, so a boot is at the ball when it is
  touched. The ball is carried 0.86 m ahead of his middle
  (`dribble.carry_distance`; `football-game`'s 0.3 is inside this footballer's
  boots).
- A pass goes where you point (the owner, 11 Dec 2026, of the 11 v 11 match:
  passing "seems to disagree with my direction at the moment (prioritise the
  player in that direction, even if no pass is 'on' attempt it anyway - within
  a tolerance level, if multiple players are within a view funnel then pick
  the best option)"; "show the view funnel per player"; "maybe this view
  funnel is the thing that gets wider with a better passing stat?"). It is
  the match's own (`match/sim/funnel.lua`, HIS AIM; `pass.aim`), for the man
  a person has and his keeper, not the computer's men:
  - Measured first: with `ANY WAY`, for 7 stick directions in 10 nobody was
    within 30 degrees of the stick, and more than half of those taps still
    went to a man, 53 degrees off the stick as often as not and up to 90 (the
    funnel's "wide look", from November). A man on the stick's line more
    than 30 m off was passed over for one of those.
  - Now your man has a funnel either side of the way he faces, as wide as
    his passing says: `pass.aim_lo` (18 degrees) for a rating of 1 to
    `pass.aim_hi` (45) for a 10, so a 5 has 30; `pass.aim_range` (40 m)
    long. `PASSING` is on the `RATINGS` page for it.
  - A team-mate in it is who a tap, a low through ball or a header played as
    a pass is for, whether the pass is on or not. Of several, the best: the
    one nearest the stick's line, where each metre he is from the ball
    counts as `pass.aim_far` (0.25) degrees and a man of theirs in the way
    as `pass.aim_block` (12).
  - Nobody in it: the ball goes exactly where he points, into space. Close
    to goal that also means `FIRE` is a shot unless a team-mate is in the
    funnel (it used to be a pass whenever one was anywhere in front of him).
  - `FUNNEL` under `MENU` (on as it opens; it stays a `MENU` option: the
    owner, 11 Dec 2026, "might keep this feature in the game proper for
    training or assistance modes") draws
    your man's funnel on the grass, a blue ring round the man a tap
    would go to now, and an orange ring (outside the blue, when it is the
    same man) round the man `THRU` would go to now, who may stand outside
    the funnel (below; looked for a few times a second, as it is the
    strike's own search). A 5's funnel is 30 degrees either side, a 1's 18
    and a 10's 45 (`pass.aim_lo`, `pass.aim_hi`), the computer's men's too.
    `AIM` under `MENU` tried 20 and 40 for a 5, and the pass as it was; the
    owner fixed it on 30 on 12 Dec 2026 and the button went.
  - His through ball is played ahead of the ringed man (the owner, 11 Dec
    2026, of a replay note: "Why did this not pass to the player in the blue
    circle? The throughball at the end of the move"). In that replay a man of
    theirs stood in the lane, so every ball ahead of the team-mate was
    judged cut out, and the match played a cut-back instead: 4 m behind a
    man sprinting away up the pitch, as hard as it goes. For your man, the
    ball for a team-mate with room ahead of him (`through.cut_room`, 10 m)
    is never a cut-back now: the best ball ahead of him, and when none is
    on, the least bad of them, attempted anyway (`match/sim/through.lua`,
    HIS AIM: AHEAD OF HIM). Close to their goal line the cut-back is still
    his. Re-run on the note's replay, the same press puts the ball 8 m
    ahead of him and he has it.
  - The computer's men's funnel is as wide as their passing says too (the
    owner, 11 Dec 2026, having played it: "the wide/narrow pass funnel works
    really well when linking to the passing stat. can we apply that to CPU
    players too. i think it will help with making teams feel easier/harder
    to play against based on their players stats"; `pass.aim` 2,
    `match/sim/funnel.lua` EVERY MAN'S FUNNEL). The computer's men already
    had a rule of their own from November: a ball is played only within
    22.5 degrees of the way a man faces, and he turns to his man first
    (`brain_a.face_first`). That angle, and the funnel their tap and low
    through ball look in, is now each man's own: 18 degrees either side for
    a passing of 1, 30 for a 5, 45 for a 10 (`PASSING` under `YOUR TEAM`
    and `OPPOSITION` on the `RATINGS` page). A 10 plays the ball to a man
    well off the way he faces without turning to him; a 1 must turn nearly
    square to his man, and has team-mates none of his 8 ways finds. They
    keep their own way of choosing among several (the nearest), their 30 m
    and their brains; a throw-in is as it was.
    Measured, the computer playing both sides, one all 10s and one all 1s:
    in open play a 10's tap leaves 14 degrees off the way he faces on
    average and up to 45, a 1's 9 degrees and never more than 18 (as it
    was: 9 and 10, never past 22.5). Over 54,000 ticks a condition the
    possession and the share of passes completed did not move with it
    beyond what a different seed moves them: by itself it changes how a
    side passes more than how often it keeps the ball. What would make a
    side plainly better or worse: how long a man must have the ball before
    he plays it (TIME ON THE BALL, below) and how far a pass strays
    (`kick.error_control`, 0 in the team match, not rated).
  - TIME ON THE BALL (the owner, 11 Dec 2026, of the opposition's
    passing: "lets definitely play with the 'time to pass' variable as I
    think that will really help"; tried as `PASS TIME` under `MENU`, and
    fixed on its `LONG` by the owner on 12 Dec 2026, when the button went:
    the names below are that button's): how long one of the
    computer's men must have had the ball at his feet, facing his pass,
    before he plays it, by his passing (`pass.face_1`, `pass.face_10`:
    ticks for a 1 and a 10, 105 to the second; `match/sim/brains/a/face.lua`
    TIME ON THE BALL). `LONG`, the match's own (the owner the same day:
    "right now MEDIUM feels too fast for level 1 passing", "LONG feels a bit
    right"): a 1 needs 80
    ticks (0.76 s), a 5 47 (0.45 s), a 10 6. `LONGER`: 120 (1.14 s), 70
    and 8. `SHORT`: 30, 18 and 3. `MEDIUM`: 50, 30 and 4. `AS IT WAS`: 6
    ticks of facing it, whoever he is and however long he has had the
    ball (`pass.face_1` and `face_10` both 0; `match.set_pass_time` in
    `play/match.lua` sets them, for the tests).
    Measured, the computer playing both sides any way, 10s v 1s, 32,000
    ticks a condition: as it was the two sides pass about as often (114 and
    82 passes to a man); at `MEDIUM` the 10s make 100 to 114 and the 1s 26
    to 32, and the 1s lose it on the ball more (53 to 91 times against 41 to
    56) and shoot less (0 to 3 against 16 to 30); at `LONG` the 1s make 10
    to 29.
  - The man a through ball is for turns to it at once (the owner, 11 Dec
    2026, of a replay note: "Why did this throughball get to no one even tho
    there were two players ahead of him?"). The ball is weighted for a man
    who turns to its point as it is struck, but with the computer's men
    running any way his stick went through THE COMPUTER'S THUMB
    (`match/sim/thumb.lua`), which holds a change of mind for 10 ticks and
    then turns in a curve: in that replay a ball struck as hard as it goes
    to a point 10 m off his run crossed 2 m in front of him and ran to the
    goal line. The man a pass is on its way to is not held by the thumb
    now. Measured over two matches the computer plays any way: 95% of low
    through balls are taken by their man within 6 m of the point they were
    aimed at (83% before).
  - A through ball for a man it cannot catch is played to where it can
    reach him (the owner, 11 Dec 2026, of a replay note: "Why didn't this
    throughball make it to my player?"). In that replay the ringed man was
    38 m up the pitch and sprinting away, with three of theirs making
    every ball ahead of him a lost one. The last resort was a ball to
    where he "will be" when it gets there, which for a ball that never
    catches him was a point 87 m off: it stopped 24 m short while he stood
    waiting at the point. That last resort is now never aimed further
    than the hardest ball gets to at a tap pass's pace: it is the furthest
    point of his run it reaches, he pulls up there and has it
    (`match/sim/through.lua` HE CANNOT BE CAUGHT). In the replay: aimed 39
    m off, 1.3 m ahead of him, and his 74 ticks on.
  - His through ball is the one that leaves nearest the way he faces (the
    owner, 12 Dec 2026, of a replay note: "Throughball player selection
    should be based on the direction of pass straight ahead rather than
    standard player in funnel logic ... We should try and play the ball
    along the line they are facing if we can. In this case the throughball
    should have been played to the player on the right of funnel not the
    guy on the left"; and of the short pass: "they should be based on the
    direction directly ahead of the player first and foremost and only
    then take in to account the funnel"). A tap goes to where its man
    stands (`pass.lead` 0), so the man who stands nearest his line IS the
    man whose ball leaves nearest it. A through ball goes into its man's
    run, so it is not: in the replay the man on the left stood 25 degrees
    off his line, inside the funnel, and the ball into his run left 37
    off; the man on the right stood 34 off, outside it, and the ball into
    HIS run leaves 10 off. Now every team-mate within `through.line_look`
    (75) degrees of the way he faces is given his own ball, and the ball
    played is the one that leaves nearest his line, of those that leave
    inside his funnel; scored as a tap's man is (the degrees off, the
    metres away, and `through.line_off`, 12, for a man no ball passes
    for). None leaves inside his funnel: the man his tap would find, as it
    was. So a through ball may also find a man where nobody stands in the
    funnel. Through a match it is another man in about 1 moment in 14
    (`match/sim/through.lua` THE BALL ALONG HIS LINE; a person's man only).
  - The man a through ball is for takes it in his stride (the owner, 12
    Dec 2026, of a replay note: "It felt weird here that he had to turn to
    face the ball to control it and then straight back again the way he
    was facing and running. I'd prefer it if he just carried on running in
    same direction and takes the ball"). In that replay the hardest ball
    there is still reached its point 10 ticks after its man: he pulled up
    there, overran it as he stopped, was sent back at it and so was
    facing the ball as it came. Now a man who would be at the point before
    the ball runs on along its path to where it catches him as he runs
    (`brain_a.run_stride`; `match/sim/brains/a/go.lua` IN HIS STRIDE),
    inside the same safe window as any loose ball he goes for. In the
    replay he has it 12 ticks later and 5 m further up the pitch, running
    the way he was. A man who does have to wait (the ball that cannot
    catch him, above) stands where he pulled up, within
    `brain_a.wait_band` (1.2 m) of the point: he used to shuffle to and
    fro over it until the ball came. The computer's men, both sides.
    Through a match (the computer playing itself, `test/aim_spec.lua`):
    he takes it running 43 times in 49 (17 in 48 as it was), facing the
    ball 5 times (15), and as many reach him (49 of 51; 48 of 50).
  - The ball never skips to a man's feet (the owner, 12 Dec 2026, of the
    above: "the ball has to stay moving in a natural direction ... if ball
    moves even slightly unnaturally I will reject it"). A man the computer
    ran had a free ball the moment it was within `gather_radius` (1.35 m)
    of him at any angle, and it was put on his carry spot at once: through
    a match 103 of his 124 takes moved it more than 0.3 m further in that
    tick than it was rolling, 1.89 m at the most, and a ball coming up
    behind a running man went from his heels to his toes. Now, for every
    outfield man the computer runs, both sides
    (`match/sim/dribble.lua`):
    - THE COMPUTER'S MEN TOO (`dribble.steer_cpu`): as your man, he has a
      free ball only at his feet; he is run straight at one within
      `gather_radius` of him, whatever his stick says; and his foot brings it round to his carry spot
      over `steer_touch_ticks` (6), from where it lay, running on with the
      pace it had. One he takes on his body out of the air is brought
      round the same way as it drops.
    - IT CATCHES HIM UP (`dribble.catch_up`): a ball going his way that is
      not yet level with his carry spot rolls on, nobody's, past his heels
      to his feet, and is his there; sooner only if it will not come level.
    - HE DOES NOT LET IT BY (`dribble.stretch`; the owner, 12 Dec 2026, of a
      replay note: "This was an easy through ball it should not have been
      missed by the player"). A pass is aimed for a man who has it from
      `gather_radius` (1.35 m), and having it only at his feet (0.86 m) he
      let about one in sixty easy through balls roll by a yard from him.
      Now the man a pass is for, and only he, takes one that is too quick
      for him to run down as it goes by within `gather_radius`, and his
      foot takes longer to bring it round. Of 783 staged with nobody near,
      none goes by (12 did), and the ball skips no more than it did.
    Through the same match: 2 of 128 takes move it over 0.3 m further than
    it was rolling, 0.42 m at the most. In the replay the ball rolls
    0.42 to 0.45 m every tick until it is level with his feet, and slows
    to his pace there. His through-ball run is to where it will be at his
    feet, not within the gather zone. Not changed: your own man's take;
    the keepers; CONTROL HIM and kicking mode (no computer's outfield men).
  - Not changed: a throw-in, which is always for somebody.
  - Tested by `test/aim_spec.lua`: through a match, a tap to a man leaves
    12 degrees off the stick on average (34 as it was) and never outside
    the funnel; any other leaves exactly where he points; no through ball
    for a man with room ahead of him is played behind him (as it was: 16 of
    133); and the computer's men's funnels and sectors by their passing,
    staged and through a match of 10s v 1s.
- Your man is run onto a loose ball (the owner, 10 Dec 2026: "it seems a bit
  hard to run a player towards the ball at the moment"; "let the computer
  control my player briefly and move them in line with the ball ... as if
  it's tweaking my controls enough to get me on the ball, then handing back
  immediate control once the player has possession"; "the ball should never
  move of its own accord until under the control of a player"; "this is
  working really nicely. 3m is good"). It is the match's own
  (`match/sim/dribble.lua`, HE IS RUN ONTO IT), in CONTROL HIM and the 11 v
  11 match, for the man a person has and not the computer's:
  - While a loose ball he could have is within `dribble.steer_radius` (3 m)
    of him and the stick is pushed, not away from it, he is run straight at
    it, whatever the stick's exact line. Inside `gather_radius` (1.35 m) he
    goes to it with the stick let go too. A fast ball of the other side
    still runs on past him.
  - The ball does not move until he is on it: it is his only at his feet.
    Then his foot brings it round to the way the stick points over
    `dribble.steer_touch_ticks` (6), and the stick is his again at once.
    Drawn (`play/match_pose.lua`): the leg on the ball's side goes out to
    it, its sole on the ball, and comes in with it.
  - Three things found when the old tests were run again (11 Dec 2026): a
    ball already at his feet is his where he stands (he was run at it for a
    tick, and lurched a metre and a half past it as he slowed); it is his
    too though his first step is across it or away from it (put back on the
    ball with his stick held sideways he left it lying there); and a stick
    on the 8 ways keeps him on the 8 ways while he is run at the ball (only
    `ANY WAY` runs him at it on any line).
  - `ZONES` under `MENU` (off as it opens) shows the two zones as rings
    round your man, for testing: white `gather_radius`, blue
    `steer_radius`.
  - FOR LATER, difficulty levels (the owner: "keep this up our sleeve for
    different levels, eg on amateur mode we might increase it to 5m. and on
    world class we might reduce it further"): `steer_radius` is the one
    number a level would change. Tried on a phone: 2.2 m (a sidestep), 3 m
    (chosen), 4 m and 5 m.
  - The computer's men have it too since 12 Dec 2026, from `gather_radius`
    (`dribble.steer_cpu`, under the through ball above): until then they
    took a loose ball from `gather_radius` with the ball coming to their
    feet.
  - A first go that brought the ball to him instead (he "drags it in" from
    2.2 m) was tried and dropped.
- Your man does keepie-uppies when you leave him standing with the ball for
  one second (the owner, 10 Dec 2026, who first asked for three, then two, then on 11 Dec one: "if a player has the ball at their
  feet without moving in a direction, and while the ball is in play (not a
  kick off etc) can they start doing keepie uppies? and they break out of it
  when a direction is pushed"; then: "it needs to happen on a delay. it will
  be very rare in a game - maybe after 3 seconds of not moving. also we
  should let them knee and header it. and if they press shoot then volley
  [it] the direction they are facing"). It is the match's own
  (`match/sim/dribble.lua`, KEEPIE-UPPIES; `dribble.juggle*` in
  `match/config/defaults.lua`): the ball really is flicked up and kept up,
  with his feet mostly, now and then on a knee or his head, and it is his
  all the while, so another man can still take it. Each touch is where the
  ball has come down to: over the spot it is carried at for a foot, nearer
  him and higher for a knee, over his middle for his head; it goes across
  from one to the next as it flies. Only a person's man, and only with a
  ball that was in play: one he has run with, or that came to him moving,
  not one put down for him (the start of `CONTROL HIM`, a kick-off, a free
  kick). The ball falls at under a third of its own weight while he keeps it
  up (`juggle_gravity`: its lift holds it), which is what sets the rhythm,
  about a touch every 0.55 s. The stick ends it: he is off at once and the
  ball drops to his feet as he goes. `FIRE` volleys it, exactly the way he
  faces at the press, by the match's own first-time ball
  (`match/sim/head.lua`, "A ball he is KEEPING UP"; the owner: "it can then
  wait a bit longer for the ball to fall in to a natural volley position
  (unless it is already at one) before striking it, and if the player
  applies curl after that ... it acts like a normal shot and locks in the
  player in their position and applies that curl to the way the player was
  facing at the time of pressing shoot"). A ball below his waist is struck
  at once; a higher one drops at its own weight, across to in front of his
  foot, and is struck as it comes down to `dribble.juggle_volley` (a tenth to
  a third of a second). The strike is his shot's own (`kick.strike`, the
  power kick; the owner: "make the curl window match a normal shot also it
  needs to have the power of a normal shot too"): its power and flight from
  where he stands, its curl (the stick in the few ticks after the contact,
  from the line he faced), and he stands from the press on and watches it go
  as after a shot. Never a pass. It was three seconds, then a header or an
  overhead kick for a ball up at his head, then the first-time volley's own
  strike, which flew less far and gave the stick longer. Each
  touch spins it back toward him (`ball.turn_juggle`). His body is
  `play/match_pose.lua`'s: the match says when each touch is, where, and
  what it is made with (`jug_tick`, `jug_n`, `jug_kind`, `jug_foot`,
  `jug_l1`, `jug_s1`, `jug_z`), and that boot, that knee or the top of his
  head comes to the ball for it, his arms out and his eyes on it (`jug_*` in
  its `tune`).
- The pitch is 179.55 m by 102 m, for `football-game`'s 90 by 68. Two
  numbers in `play/match.lua` make it from that one. `PITCH` (1.5): that many
  times bigger in its width, its length and every line and area on it.
  `LONG` (1.33): that many times longer again along the pitch only, in its
  length, how deep the two areas are and how far out the spot is; that is a
  real pitch's shape, `football-game`'s being 0.75 of one's length for its
  width. (`ARC` beside them would make the D on each penalty area bigger; it
  is 1, as it is.) The centre circle and the arcs are circles on the grass
  (`football-game`'s are ovals, its flat map's stand-in for a camera). The
  men, the ball and the goals are the size they were. A line is 0.24 m wide
  (`LINE`; `football-game`'s is 0.12), and that is the match's own line: a
  ball is out, or in the goal, past its outer edge. `render/ground.fp` draws
  the lines and the three spots as paint on grass, that wide, their edges a
  little uneven and the grass showing through in places; behind a goal line
  it draws nothing. It is the match's own
  pitch, so the rules and both sides' brains play on that one, and fewer
  goals are scored on it. After changing `PITCH` or `LONG`,
  `luajit tools/export_goal.lua` puts the goals' models at its ends.
  `tools/pitch_sizes.sh FOLDER 1.5:1 1.5:1.33` takes pictures of the match on
  pitches of those sizes and lengths, to choose one by eye.
- Its goals are bigger than `football-game`'s: 14.13 m between the posts and
  4.28 m under the bar, where `football-game`'s are 11 m and 3.17 m (`GOAL`
  1.168 x 1.1 and `GOAL_TALL` 1.052 in `play/match.lua`: how many times
  `football-game`'s the mouth is, across and up, and how many times taller
  again under the bar only; the posts are as thick as they were. `GOAL_DEEP`
  2.4 is how far behind its line the net goes, in metres, whatever its mouth). The shape is from the owner's drawing (the frame four times as
  wide as it is tall on the screen), and `GOAL_MORE` 1.1 makes that mouth 10%
  bigger both ways, which the owner played and chose. It is the match's own
  goal, so its ball hits that frame and its keepers and brains play to that
  mouth. `tools/save_map.sh` draws where a keeper saves in it.
- **These sizes are the ones to keep** (the owner, 10 Dec 2026, after playing
  them in `CONTROL HIM`): the pitch (`PITCH` 1.5, `LONG` 1.33), the goals, the
  ball and the footballer as he is drawn. `CONTROL HIM` and the 11 v 11 match
  have every one of them from the same place (`match.sized()`), and
  `test/match_spec.lua` fails if a number the two modes both have differs.
  What the match flies at a height set against the bar goes up with it, by
  1.11 m: a held shot (the top of the ball 0.47 m under the bar, as it
  was), a free kick's dip, and the shot that goes in off the bar. In off the
  bar is `football-game`'s still: one held shot in ten by a man rated 5 or
  better for shooting is marked for it, and goes in off the underside of the
  bar if it would have scored anyway.
  The keepers are set for that goal (`GOAL_KEEPER` in `play/match.lua`): a held
  shot now flies over a standing keeper, so he has to jump for one straight
  at him, and a post is 0.9 m further off. He throws himself harder (the
  weakest at 8.5 m/s, the best at 14.4; 5.9 and 12 in `football-game`) and
  may still be going up as he meets the ball. In a sweep of held shots from
  10 to 28 m, all across the mouth, keepers rated 1, 5 and 10 let in 62, 35
  and 4 in a hundred; `football-game`'s goal and keeper let in 56, 27 and 2,
  and `football-game`'s keeper in this goal 77, 51 and 16.
  After changing `GOAL` or `GOAL_TALL`, `luajit tools/export_goal.lua` makes
  the goals' models, and the keepers want setting again.
  `tools/goal_sizes.sh FOLDER 1 1.25 1.5 1.5:0.8` takes pictures of both
  goals at those sizes, each at a moment of the computer's match against
  itself with the keeper on his line and men about him, to choose one by
  eye. It builds its pages in a folder of its own, so the page a phone has
  open is not touched.
- Run headless under plain LuaJIT (the tests, the tools), the match makes
  garbage faster than it is collected: about 110 MB for every 1000 ticks,
  all of it collectable. Anything that ticks a match more than a few
  thousand times calls `collectgarbage()` every 500 ticks, as
  `test/match_spec.lua` and `tools/goal_moment.lua` do, and such runs are
  made one at a time. (Three long ones at once filled a 24 GB machine.)
- It is played 1.75 times as fast as `football-game` plays its own (`SPEED` in
  `play/match.lua`; it is the one speed there is: `MENU` had a choice of 1 to
  2 times, and 1.75 was the one kept). The match's men and ball go exactly as
  fast as `football-game`'s in the match's own metres a second: a man rated 5
  runs 12.7 m/s and his shot leaves at 33. But the pitch is 1.5 times as wide
  and twice as long with the men no bigger, and the one camera draws a metre
  up the pitch 0.66 as long as `football-game`'s map does, so the same run
  looked slower and took longer to get anywhere. The speed is that many of the
  match's ticks to a real sixtieth of a second, 105 a second: every man, the
  ball and the keepers alike, nothing between them changed. So a second of the
  match's is 0.57 of a real one. What the match counts in ticks for a person's
  sake is given 1.75 times the ticks, to be as long in real time as
  `football-game` has it: the hold for the power kick (18 ticks), a half, and
  the computer's thumb (below). Everything else the match times is 1.75 times
  as quick in real time as `football-game`'s, as it has been played here: the
  time the stick has to bend a kick, a kick-off's pause, how long a man lies
  floored.
- `RATINGS` under `MENU` opens a page of the match's ratings, 1 to 10, each
  between a `-` and a `+`: `FOR: YOU` (the man the pad drives, whoever he is at
  the moment: pace, shooting, heading, volley), `YOUR TEAM` (the rest of them,
  and their keeper's agility, speed and handling) and `OPPOSITION`. They are
  `football-game`'s own (`match/sim/ratings.lua`) and act from the next tick. A
  5 is the player the game was tuned with; a 10 runs 14.6 m/s and strikes at
  39.6, a 1 runs 10.8 and strikes at 26.4. With the computer against itself
  they are the `HOME TEAM`'s and the `AWAY TEAM`'s. (A free kick's rating is
  not offered: its dial is not drawn here.) The ratings are kept between
  visits.
- Any way at all, for everybody: yours and the computer's men. `football-game`'s
  stick is snapped to 8 ways and every man runs one of them. The match's own
  rules have both (`fixture.any_way` and `fixture.any_way_cpu`, both 0 in the
  match's config), and the playground always asks for any way (`ANY_YOU` and
  `ANY_CPU` in `play/match.lua`, both true). Two switches under `MENU` had
  the choice, and it was kept between visits, until the owner, 11 Dec 2026:
  "can we drop eight Ways? i'm happy with everywhere direction for all".
  - Yours (`YOU: ANY WAY`, as the button was). The man you
    drive faces and runs exactly where the stick points, at his one pace and
    turning at once, as ever; the ball is at his feet on that line; a kick
    leaves along it. After a kick the stick bends the ball by its angle off the
    line he faced as he kicked: nothing within 15 degrees of it, ahead or
    straight back, all it can from 45 degrees round, and no such kick is a
    diagonal with a diagonal's lesser curl. The arrow keys are 8 ways whatever.
  - The computer's (`CPU: ANY WAY`, as the button was; `CPU: 8 WAYS` was
    what it opened with until 11 Dec 2026, when a replay note, "CPU player
    with ball did lots of jittery direction shaking here", showed their man
    on the ball flipping between two of the 8 ways every 3 ticks: measured,
    a man on the ball turned and straight back within 6 ticks 14 times in
    every 1000 ticks he had it on the 8 ways, and not once any way, where
    the thumb below has his stick). A man the
    computer runs goes to where he is going any way at all, and what the
    computer asks of his stick, off the ball and on it, goes through a thumb
    that can only do what a thumb does (`match/sim/thumb.lua`). The computer
    writes a whole new stick every tick and changes its mind and back within
    a tick or two, a few times a second somewhere on the pitch; on the 8 ways
    most of that falls inside one way, but a stick that is not snapped showed
    all of it as jitter no person's thumb could make. The thumb:
    - turns the stick two turns a second at the most (7 degrees a tick of the
      match's), so a turn is a curve: a quarter turn in an eighth of a second;
    - follows a change of mind (a way more than 25 degrees from where it is)
      only once it has been asked for a tenth of a second (10 ticks), so one
      taken back sooner is no move at all;
    - having turned one way, does not turn back the other way for a tenth of
      a second;
    - for a turn sharper than 120 degrees lets go and pushes the new way a
      fifteenth of a second later (7 ticks), as a thumb crosses the middle of
      the stick: he slows and sets off the new way, a stop and a turn;
    - lets go at once, and from standing pushes any way at once.
    Its numbers are for the match's speed here (105 ticks a second).
    A tick with a button down does not go through it (the stick is the
    kick's aim), nor the stick after a kick (its curl). On the ball the
    computer still chooses among the 8 ways, and now turns between them.
  What is still 8 ways whatever these say: the keepers; a slide, a header and a
  volley (the nearest of the 8 to how he faces); a kick-off, corner, throw-in,
  free kick and penalty; a man the game itself runs to a pass; and every rule
  that counts turns (the match keeps the nearest of the 8 beside his real
  facing for those). With both off the match plays exactly as it did, tick for
  tick.
- There is one ball: it is drawn exactly where the match has it. For that the
  match is seen by one camera (`VIEW: ONE CAMERA` under `MENU`, what it
  starts in): the grass, the men and the ball all as the camera the men are
  drawn from sees them, so the grass is 0.66 as long up the screen as across
  it, a run up the pitch covers that much less screen than one across it,
  and a diagonal run goes 33 degrees up the screen, not 45. `VIEW: MAP` is
  `football-game`'s way, kept to compare: the grass flat as a map, as long up
  the screen as across, and each man in his own picture on it
  (`play/gameview.lua`). No one camera sees both like that, so there a ball
  within a man's reach is drawn where he is drawn to have it and not where the
  match has it: off its place about half the time, by 0.25 m on average and
  0.5 m at the most, and shifting as he steps round it (at a kick-off, as the
  stick goes round). `CONTROL HIM` is drawn as the match is; kicking's own
  game view (`?kick=1`) is still the map.
- As he stops with it he puts his foot on it, as in kicking: that is his
  pose, and nothing of the match's.
- `II`, beside `MENU` whenever something is being played (the match, kicking,
  keepie-uppies), stops it where it is; it is then `>`, which lets it go on.
  The camera can still be moved while it is stopped.
- Under `MENU` while it is on, beside `VIEW` and `RATINGS`: `PLAY`
  (you against the computer, or the computer against itself) and `COST`, which
  has the name bar say how many men
  were drawn, what the match's ticks and the posing cost a frame in
  milliseconds, and the frames a second. A man out of the picture is neither
  posed nor drawn, so as near as the view opens that is about a third of them.
  In a browser on this Mac: 9 men, 1.6 + 3.5 ms; all 22 with the whole pitch
  showing, 1.5 + 6.4 ms. On a phone, `COST` says.
  With `COST` on, a browser's page also sends what its frames cost to whoever
  serves it, every five seconds: how long each frame was on the screen, and the
  most the match's ticks and the posing took as well as the average
  (`playground/play/perf.lua`). `tools/serve_web.py` adds each to
  `notes/perf.log`, with what the device says it is: `tail notes/perf.log`.

**The stadium.** The match is played in one of four, GROUND under `MENU`: 4 STANDS,
BOWL, SMALL and BIG. Each is a short description in `playground/play/grounds.lua`, and
`playground/play/stadium.lua` builds it. Before changing anything there read
`playground/STADIUM.md`.

**The world beyond the stadium** (`WORLD` under `MENU`; branch `world-beyond`, not yet
merged). Zoomed out past the stands, the match goes on out over the real streets round
Carrow Road, Norwich, to the whole Earth: eight levels of map painted from OpenStreetMap
and Natural Earth, fetched as the zoom comes near them, with the 3D stadium standing in
them and cars, fans, trains, boats and birds moving in the streets. Before changing
anything there read `playground/WORLD.md`.

What it does not do yet: the kick is two poses, not kicking's leg to the ball
(that is tied to its one-player rules); and the footballer is drawn 2.69 of
the match's metres tall, where the match takes an outfield man for 2.4 m (a
ball higher than that clears him) and a standing keeper for 2.55 m.

How it works:

- `tools/export_engine.py` builds the standing figure with every piece rigid on
  one of 14 bones (the shoulder becomes a ball, as elbows and knees already
  are) and writes one GLB. Each vertex carries its bone and its colour slot.
- `playground/doll/rig.lua` is `rig.py`'s kinematics in plain Lua: a pose in,
  each bone's turn and move out. It also rests the lowest point of any pose on
  the ground. `doll/anim.lua` makes the in-betweens and the run cycle.
  A match poses 22 of them every frame, so posing makes nothing new: bones and
  moves are written into lists kept from the frame before (`rig.bones` and
  `rig.transforms` take the list to write into), a boot is only asked whether
  it is under the grass (`rig.low_of`, which does not ask every point of it),
  and a figure's bones go to its shaders in one `go.set` an array
  (`doll/puppet.lua`), not one a bone.
- `doll/doll.vp` moves each vertex by its bone; `doll/doll.fp` is
  `tools/sprite.py`'s two flat tones with the light fixed to the camera.
  `doll/shadow.*` draws the same figure flattened onto the ground.

### Waiting on the owner, known gaps, and things not built (12 Dec 2026)

Decided by the owner on 12 Dec 2026 (asked one by one):

- `PASS TIME` is fixed on `LONG` and `AIM` on `30 DEG`: both are the
  match's own values now and their buttons are gone.
- `GRASS: CIRCLES` stays as a choice.
- A real controller works on the owner's devices.
- Control flicking between two defenders is to be stopped (HE KEEPS HIS
  DEFENDER, below).
- The fans are to celebrate a goal with their arms up, not all at once,
  until all of them are standing. Built on the branch `fans-celebrate`
  (pushed; its `playground/STADIUM.md` has what it does and costs), not
  merged: the owner has not yet tried it on a phone and the iPad. Only the
  scoring side's fans stand, which the owner has not been asked about.
- Not for now: the freeze as a goal's replay starts, the freeze zooming
  out early in a match, perspective replay cameras, the computer being too
  good.
- Not decided, the owner wanted them explained first: the net holding a
  rising shot, and the ball never skipping for the keepers.

Still under `MENU` by choice:

- `FUNNEL` opens on. The owner, 11 Dec 2026: "might keep this feature in the
  game proper for training or assistance modes": it stays a `MENU` option.
- `ZONES` is a testing aid, off as it opens.

HE KEEPS HIS DEFENDER (the owner's replay note of 12 Dec 2026: "it keeps
switching between my two defenders making it impossible to tackle the
opposing player"; `match/sim/fixture.lua` SWITCHING rule 6,
`test/switch_spec.lua`). In that replay control went to one centre-back and
46 ticks later back to the other; and as their man's shot came back off the
post it went to a man 20 m away for half a second, then back to the
defender who had been a stride from the tackle. Three things now:

- While the other side has the ball, two automatic switches inside one
  state of play are 90 ticks apart at least (0.86 s; it was 30):
  `fixture.switch_min_defend_ticks`.
- A new state of play (their man gets it, it runs free) moves you only to a
  man who has been the best placed 3 ticks running: the tick a ball is
  struck the sums are a tick old (`fixture.switch_new_sure_ticks`).
- A free ball that one of theirs gets to before any of ours counts as their
  pass to him: the best placed man is the one who can get to where he gets
  it, not the one who would have met the ball had he not been there
  (`perceive.placed`, THEIR MAN GETS IT FIRST).

Over six matches with a scripted person chasing the ball, two automatic
switches came within 60 ticks of each other 8 times, against 19 before, and
control went to a man and straight back never, against 4 times. (The
scripted person comes away from a keeper who has the ball: stood on their
keeper he keeps him from letting it go, and the match stands still. Not
looked into: whether a person can hold a match up that way.)
Not looked into: with their man on the ball and every defender near him
beaten, control can still go to a goal-side man a long way off (seen once,
26 m, in that replay played on with the fix).

Known gaps:

- The ball never skips for the computer's outfield men (above). Not done
  for the owner's own man in two cases: a ball that rolls into his feet from
  behind is brought round from behind him (IT CATCHES HIM UP is the
  computer's men's only), and one he takes on his body out of the air is
  put at his feet at once. Nor for the keepers. Check with
  `tools/note_trace.lua` before calling either fine.
- The computer's man's foot may bring a ball in from his side by up to
  0.42 m more in a tick than it was rolling, and a ball alongside him too
  slow to reach his feet is touched on (0.41 m after 0.26 m in one replay).
  Shown to the owner as things to look for, not yet judged.
- The net holds a ball across it, not up and down it: a rising or dipping
  shot keeps most of that pace as it goes in. Its roof cords lean to a ball
  far to one side.
- A replay's `LOW`, `SIDE`, `REVERSE` and `HIGH` cameras are flat, not
  perspective. Stepping back in the 11 v 11 match costs about 6 ms a frame
  on a desktop.
- The grass, the orange ring's search (0.41 ms a look on a desktop, asked
  every 10 frames) and the computer's men's steer have not been measured on
  a phone: `COST` under `MENU`.

Offered, not asked for (so nobody researches them twice):

- Grass: ordinary bands with rings only in the centre circle; bands of two
  widths; `BANDS` sized so their edges land on the penalty-area and
  six-yard lines, as real ones are. (Patterns other than straight bands
  across the pitch were banned in the Premier League from 2017/18.)
- Ratings: how far a pass strays off line by a man's passing (the match has
  it, switched off in the 11 v 11 match). `PASS TIME` was built instead.
- A lofted through ball for a runner too far away for a rolling one.
- A perspective camera for replays.

The world beyond the stadium (branch `world-beyond`, `playground/WORLD.md`):

- The owner has not yet tried the version that keeps the stadium 3D at every
  zoom (their own ask, after trying the first), nor reported what it costs on
  their phone and iPad (`COST` under `MENU`, `notes/perf.log`). Its merge
  waits on that.
- The default zoom, which `RESET ZOOM` glides back to, is to become a setting
  players choose (the owner, 12 Dec 2026): not built, 1 for now.

### Adding a button to MENU

Four places, and the smoke run. Miss the third and the button works but its
label never changes (`PASS TIME` did just that):

1. `main/hud.gui_script`: the `button(...)` line with the modes it shows in,
   its id in the menu's list of ids, and its `gui.set_text` where a state
   message is read. `main/hud.gui`'s `max_nodes` if the scene is full.
2. `main/main.script`, `command()`: what a press does.
3. `main/main.script`, `hud()`: the value in the `key` string (labels are
   only sent again when that string changes) and in the state it posts.
4. The smoke run's presses in `main/main.script`, with an assert that the
   value moved.

This engine (Defold 1.14) has no `gui.get_text_metrics_from_node`: use
`resource.get_text_metrics` (`hud.gui_script`). A script error in the page
leaves it with no buttons at all, so look at a still after any change there.

Checks:

```bash
luajit test/rig_spec.lua                           # the Lua rig against rig.py, every bone of every pose
luajit test/keepy_spec.lua                         # four minutes of keepie-uppies, six sessions: boot, knee and head on the ball, the ball not through his head, nothing under the ground
luajit test/kick_spec.lua                          # the game's rules for running, dribbling and kicking, the boot on the ball at the strike, minutes of running about with nothing that jumps, a rewind drawn the same
luajit test/view_spec.lua                          # the game's view: the grass a map, him as his camera sees him, a ball at his feet drawn with him
luajit test/pinch_spec.lua                         # a pinch: fingers settling zoom nothing, a new pinch never jumps, no event zooms by more than half again
luajit test/world_spec.lua                         # the world beyond the stadium's zoom, play to the globe on phone and iPad windows in both VIEWs: the camera never tips, the map true-shaped, no jumps, at most four levels held, every ground inside the forecourt
luajit test/life_spec.lua                          # the world's moving things over Carrow Road's life.json: on their roads, rails, river and walks, on whole pixels, the same seed the same picture, no memory used up
luajit test/home_spec.lua                          # the football over the ground, far out: how it comes in, and what is a tap on it (or the stadium) and what is not
.venv/bin/python tools/world/test_world.py         # a painted place against the contract (tools/world/place.py): turned the right way, levels lining up, colours, paving and marker in the middle (real places only: it fails on _test)
tools/world_shots.sh OUT                           # stills of the world from play to the globe, to look at (PLACE=carrow_road for the real place)
luajit test/perf_spec.lua                          # what a frame costs, counted up for notes/perf.log
luajit test/match/run.lua -q                       # the match's own tests (399 of them, from football-game, and this repo's since: onto_spec, turn_spec, juggle_spec, net_spec): the rules, the ball, the dribble, the keeper, the same seed the same match, and its code pure
luajit test/aim_spec.lua                           # a pass goes where you point: your man's funnel, who a tap is for, wider with a better passing; real taps and through balls through a match; the computer's men's funnels by their passing
luajit test/switch_spec.lua                        # he keeps his defender: a scripted person chasing the ball through six matches, how often control moves twice in a second while they have it, now and as it was (a minute or two)
luajit test/spread_spec.lua                        # the low through balls judged a search a tick: never two on one, every round to its end, the same seed the same match, and all at once again with the spread off
luajit test/gamepad_spec.lua                       # a controller: what the page says of one, read as the pad's stick and buttons
luajit test/replay_spec.lua                        # replays: the match's own state on every tick, forward, back and sought; the live match as it was afterwards; a note opened in another match the same replay
luajit test/match_spec.lua                         # the match on these footballers: the same seed the same match, twelve minutes of it with every man drawn where it has him, in one piece, on or over the grass, the ball where it has it, his legs on its stride (a minute or two)
tools/playground.sh smoke --config=playground.match=1 --config=playground.human=0   # the engine through 24 seconds of the match
tools/playground.sh smoke --config=playground.about=1                              # and of CONTROL HIM, the match's kick-about
.venv/bin/python tools/export_engine.py --check    # rigid pieces against rig.py's own build of each pose
tools/playground.sh smoke                          # the engine through every pose, some keepie-uppies, a run and a pass, no errors in its log
tools/playground.sh web --no-serve && .venv/bin/python tools/compare_engine.py   # engine stills against tools/sprite.py
tools/shot.mjs out.png 'pose=cheer_1&still=1'      # a still of the browser build (headless Chrome)
tools/shot.mjs out.png 'match=1&menu=1&tap=302,306' # the same after a finger's taps at those places: what a button does
```

| path | what |
| --- | --- |
| `playground/doll/rig.lua`, `anim.lua`, `puppet.lua` | the skeleton, the in-betweens, and the hand-off to the shaders |
| `playground/doll/doll.glb`, `ball.glb`, `rig_data.lua`, `poses.lua`, `playground/render/ground.glb` | written by `tools/export_engine.py`; do not edit |
| `playground/play/keepy.lua` | keepie-uppies: the ball, the touches (feet, knees, head), his body |
| `playground/play/kick.lua` | kicking: the game's run, dribble, button, ball and aftertouch, and his pose from them |
| `playground/pad/` | `football-game`'s touch pad (floating stick, `FIRE`, and `THRU` in the match) |
| `playground/match/` | the match (rules, ball, keepers, brains): from `football-game`, this repo's now |
| `test/match/`, `tools/check_sim_purity.sh` | the match's own tests and its purity check |
| `tools/replay_note.lua`, `tools/note_trace.lua`, `tools/note_shot.sh` | a replay note read back: the match tick by tick, its kicks and touches and the ball by one man, a still of it |
| `tools/pitch_sizes.sh` | pictures of the match on pitches of several sizes |
| `tools/goal_sizes.sh`, `tools/goal_moment.lua` | pictures of the match's goals at several sizes, and the moments they are taken at |
| `tools/save_map.sh`, `tools/save_map.lua` | a diagram of where the match's keeper saves shots, at the match's goal and at others: `tools/save_map.sh OUT.png [--rating N] [GOAL[:TALL] ...]` |
| `playground/play/match.lua`, `match_pose.lua` | the match in this world's places, and a footballer's pose from what it says of a man |
| `playground/main/match_mode.lua` | the match on the screen: 22 of him, the goals, the ring, the camera |
| `playground/render/goal_frame.glb`, `goal_net.glb` | written by `tools/export_goal.lua`; do not edit |
| `playground/render/net.*`, `goals.go`, `goal_*.model` | the goals |
| `playground/render/ground.*` | the mown grass under the kicking and the match, its grain, and the pitch's painted lines |
| `playground/main/main.script`, `hud.gui_script` | the viewer and its buttons |
| `playground/render/playground.render_script` | grass, shadows, figures, buttons |
| `playground/web/page.css` | the browser page: canvas edge to edge, touches go to the viewer |
| `tools/playground.sh` | build, run, smoke, web; uses the installed Defold editor's jar and JDK |

Needs the Defold editor installed (`/Applications/Defold.app`, or set
`DEFOLD_APP`), `luajit` for the Lua test, and Chrome and Node >= 20.10 for the
stills. Sculta is only a build tool here: `playground/` holds the generated
mesh and code written in this repo.

## Credits

- GeoMeshy (MIT), above.
- The world beyond the stadium's maps: map data (c) OpenStreetMap contributors, under
  the Open Database Licence (ODbL), shown in the game as "(c) OpenStreetMap
  contributors" while it is on the screen; and Natural Earth, public domain
  (`playground/WORLD.md`, "Credits").
