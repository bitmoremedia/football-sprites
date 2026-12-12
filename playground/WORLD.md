# The world beyond the stadium

For whoever changes the world round the ground next: what it is, where things are, how to
build a place, what the owner has decided and what is known to be wrong. How each part
works is in the comments at the top of the files below, and is not repeated here. All of
this is a proof of concept on the branch `world-beyond`, not yet on `main`: it is merged
once the owner has tried it on their phone and iPad.

## What it is, and how to see it

Zoom out of a match past the stands and the game goes on zooming: over the streets round
Carrow Road, Norwich, the town, the county, the country and Europe, out to the whole Earth.
The stadium stays in its own 3D view, fans and all, until it is about 3 pixels across, and
the map lies flat round it. Cars, buses, fans walking to the ground, trains, boats,
birds and an airship move in the streets.

- `WORLD: ON` / `WORLD: OFF` under `MENU`, in the 11 v 11 match and CONTROL HIM. On as the
  game first opens, then as it was last left. Off, everything is as it was before there
  was a world, the limit of zoom too.
- Zoom out with a pinch, the wheel, or `ZOOM -` / `ZOOM +`. In play a step is as it
  was; past the whole ground it goes further, three times as far from the streets out, so
  that the 60,000 times from the ground to the globe take a few pinches (`zoom.gain`).
- `RESET ZOOM` shows under `REPLAY` whenever the zoom is anything but the default, in the
  ground or out in the world, and glides back to the default in a second and a half.
- Past the ground a caption at the top left names what is on the screen (THE STREETS,
  NORWICH, NORFOLK, EAST ANGLIA, GREAT BRITAIN, EUROPE, EARTH), and under it
  "(c) OpenStreetMap contributors" while a level made from OpenStreetMap is on the screen.

## How it works

- **A ladder of 8 levels.** A place is eight square pictures, 2048 pixels across, one
  byte a pixel: each byte is a colour number into a palette shared by every level (and
  every place). Each level is 4 times as far across as the one before: L1, the streets,
  is 1.2 km across at 0.6 m a pixel; L8, the planet, about 20,000 km. All eight are cut
  from one orthographic projection of the globe, centred on the middle of the real pitch
  and turned so that the pitch's long axis points up, so they line up exactly
  (`tools/world/geo.py`).
- **Fetched as wanted.** The levels are files beside the page, never in the game's
  archive, so they cost nothing until they are asked for. As a match begins `place.json`
  and the palette are fetched, then L1 and L2. A level is fetched when the zoom comes
  within two levels of it and dropped when it is more than two and a half away, four at
  most; at most one is made a texture a frame. Nothing waits: until a level arrives the
  nearest one held is drawn in its place (`world/world.lua`, `world/loader.lua`; the rules
  are `zoom.plan` and `zoom.slots` in `world/zoom.lua`).
- **One quad and its shader.** The map is one flat piece on the ground, put each frame
  under what the camera sees, and `render/world.fp` reads two levels a texel at a time:
  the one under the whole picture and the next finer one inside it, which fades out as
  its texels shrink under a screen pixel, so nothing shimmers. Every texel is a
  hard-edged square of the same size. Past the last level, space and a few stars.
- **The hole for the stadium.** Nothing of the map is drawn inside the stands' fronts,
  where the grass is, and the 3D stands hide it where they stand. While all the picture
  is inside the hole and the stands, as in play, the world is not drawn at all.
- **The map's stretch, k.** The camera never tips, so it still sees the ground at its
  own angle: a metre along the pitch is drawn k of a metre up the screen (about 0.66 in
  ONE CAMERA, 1 in MAP). So the map is laid on the ground 1 / k as long along the pitch,
  and comes out true-shaped on the screen, while the stadium stays on the ground as it
  is. A replay's free cameras use the game view's k too. `world/zoom.lua`, THE MAP'S
  STRETCH.
- **The camera's glide.** From the whole ground filling the screen out to L1 filling it,
  the camera's aim glides from the ball to the middle of the pitch. Its angle never
  changes (`zoom.glide`).
- **What is left out far away.** Men and the ball are not drawn once they are under a
  pixel; the 3D stadium, its fans, shadow, goals and grass once the ground is under 3
  pixels across. The match plays on either way (`zoom.leave`).
- **The way home.** A football marks the ground once the stadium under it is too small to
  make out. It is one of the buttons' things, not the map's: the same size at every zoom.
  It is drawn smooth, at the screen's own pixels, unlike the map (the owner, of a pixel
  one: "works great but that ball is too pixelated").
  A tap on it, or on the stadium, once the picture is past THE STREETS, does what
  `RESET ZOOM` does. A pinch, a drag or a held finger there does not. The owner, 12 Dec
  2026: "rather than a flag when zoomed out can we show a football. and pressing it (or the
  stadium) when zoomed out beyond Streets view zooms back in to stadium (default view)".
  `world/home.lua`.
- **The moving things.** `world/life.lua` works out who is where from the place's
  `life.json`, a seed and the clock; `world/life_draw.lua` and `render/world_life.*` draw
  them on whole pixels of their level, from one small sheet of our own sprites. They are
  drawn only while L1 to L3 show, and cost nothing in play.

## Where things are

| file | what |
| --- | --- |
| `playground/world/zoom.lua` | every rule of the world's zoom: the ladder, the glide, the stretch, which levels, what is held, what is left out. Pure Lua. **Start here** |
| `playground/world/world.lua` | the engine's side: which place, fetching and dropping levels, what the render script and the moving things are told each frame |
| `playground/world/loader.lua` | fetching a place's files, and making them one-byte textures |
| `playground/world/home.lua` | the football over the ground, and what is a tap on it or on the stadium. Pure Lua |
| `playground/world/life.lua` | the moving things: who moves, where each is at a time, which picture in what colour. Pure Lua |
| `playground/world/life_draw.lua` | the moving things on the screen |
| `playground/world/life_sheet.lua` | where each sprite is on the sheet (written by `tools/world/sprites.py`: do not edit) |
| `playground/world/places/carrow_road/` | the place: `L1.png` .. `L8.png`, `palette.png`, `place.json`, `life.json` (written by the tool) |
| `playground/world/places/_test/` | a made-up place with a grid, rings and arrows in each level, for tests and stills (`tools/world/make_test_level.py`) |
| `playground/render/world.*` | the map's quad and shader |
| `playground/render/world_life.*`, `world_sky.*` | the moving things on the ground and in the sky, and their sheet `world_life.png` |
| `playground/render/playground.render_script` | where the map, the moving things and the sky are drawn among the rest (THE WORLD) |
| `playground/main/match_mode.lua` | THE WORLD BEYOND THE STADIUM: the camera's zoom, its glide, what is left out |
| `playground/main/main.script` | the zoom's gain, `PINCH_GAIN`, RESET ZOOM and the default zoom, `WORLD` |
| `playground/main/hud.gui_script` | the `WORLD` and `RESET ZOOM` buttons, the caption and the credit |
| `playground/play/pinch.lua` | what two fingers ask of the zoom |
| `tools/world/build_world.py` | paints a place from OpenStreetMap and Natural Earth; the rest of `tools/world/` is its parts |
| `tools/world/place.py` | the contract between the tool and the game, in its header |
| `tools/world/sprites.py` | the moving things' sheet |
| `tools/world/test_world.py`, `review.py` | checks of a painted place, and blown-up crops of it to look at |
| `tools/world_shots.sh` | stills of the world from the streets to the globe |
| `test/world_spec.lua`, `test/life_spec.lua`, `test/pinch_spec.lua`, `test/home_spec.lua` | the zoom's rules, the moving things, the pinch, the tap that goes home |

## The contract between the tool and the game

The full contract is the header of `tools/world/place.py`; the game is built against
exactly it. In short, a place is a folder `playground/world/places/NAME/` with:

- `L1.png` .. `L8.png`: 2048 x 2048, 8-bit greyscale (not a palette PNG); each grey value
  is a colour number. 0 is nothing, drawn as space, only outside the globe in L8.
- `palette.png`: 256 x 1 RGBA, colour number n at x = n.
- `place.json`: name, title, the pitch's centre and bearing, the real pitch's length and
  width, the size (2048), the eight levels (file, metres a pixel, caption, and credit
  `osm` or `ne`), the palette, the footprint (the forecourt, cleared or paved in L1 to L4,
  where the game's 3D stadium stands at every zoom) and `life.json`.
- `life.json`: real lines in metres on the pitch's axes for roads, rail, the river and the
  fans' walks.

There is no `icon`: no level paints a stadium of its own. The place in use is the first of
`world.PLACES` whose `place.json` is beside the page. `tools/playground.sh web` copies the
places folder beside the page.

## To add or rebuild a place

The tool needs the repository's `.venv` (numpy and Pillow: README.md, "Run"). For Carrow
Road:

```bash
.venv/bin/python tools/world/build_world.py --lat 52.6222 --lon 1.3093 --name carrow_road --bearing 44 --title "CARROW ROAD" --captions "THE STREETS,NORWICH,NORWICH,NORFOLK,EAST ANGLIA,GREAT BRITAIN,EUROPE,EARTH"
.venv/bin/python tools/world/test_world.py playground/world/places/carrow_road
```

- It finds the football pitch nearest the point and centres everything on it.
- Without `--captions` the captions are generic: THE STREETS, THE TOWN, THE CITY, THE
  COUNTY, THE REGION, THE COUNTRY, THE CONTINENT, EARTH.
- Without `--bearing 44` it works the bearing out from the pitch, 43.4 degrees, and since
  every question it asks OpenStreetMap is over a square turned by the bearing, it fetches
  all of that again.
- `--levels 1,2` paints only those levels; the others keep their files and credits.
  `--county ne` does not ask OpenStreetMap for the county and the coast, and paints them
  from Natural Earth instead.
- Everything fetched is kept in `tools/world/cache/` (not committed), so the same inputs
  give the same bytes. A cold county level took about 23 minutes from the Overpass servers
  on a busy day; a warm rebuild takes well under a minute. Requests go one at a time with
  a generic client name and nothing else about who asks.
- A new place is used only if it is first in `world.PLACES` (`world/world.lua`). There is
  no choosing a place in the game yet.

## What the owner has decided

All on 12 Dec 2026. Asked one by one:

- How far out: "Out to the planet".
- Where: "Carrow Road, Norwich".
- What moves: cars and buses, fans walking to the ground, trains and boats, clouds, birds,
  a blimp. All four were chosen.
- How big a pixel is: "About half as chunky" as the reference.
- Which way is up: "Stay turned all the way". The pitch is upright at every zoom, so
  Britain and the globe are turned 44 degrees.
- Men and the ball when smaller than a pixel far out: "Yes, leave them out". This is the
  house rule's "only the drawing changes", agreed: the match plays on.
- To start from `main` with the zoom-out branch on it.

First they chose a flat map with the camera straightening to look down, and a painted
stadium from the town level out. After trying it: "the weird switch we do between 3d and
sd for the stadium feels off.... can we not ust keep the stadium in its normal 3d vie wand
just have te rest be 2d around it?" So the camera never tips, the stadium and its fans
stay 3D until about 3 pixels across, and the map is drawn true-shaped round it.

On the pinch: "the pinch to zoom seems way too sensitive when i'm making initial touches.
it seems to jump to a whole new zoom level sometimes whic is not good. also can we add a
button in the UI to go back to the default stadium zoom level (whic is a setting I want to
add later anyway, that players might set based on their playing enviorn later in teh
game)". So a new pinch starts afresh and settling fingers zoom nothing
(`play/pinch.lua`), and there is RESET ZOOM. The default zoom as a player's setting is
wanted later and not built: it is `zoom_default` in `main/main.script`, 1 for now.

On the clouds, whose shadows drifted over the ground and the pitch: "some pixelated cloud
cover sometimes go over the pitch. not needed. please get rid of that". So there are none
(`M.SKY.clouds` in `world/life.lua`, 0).

## Taken without asking (easy to change)

- The `WORLD` button under `MENU`, on as it first opens.
- The caption at the top left, and its words.
- The credit line, "(c) OpenStreetMap contributors", under the caption.
- A replay's cameras see the world with the game view's stretch, and zoom no further out
  than they could before there was a world.
- The fans are drawn whole with the stadium until it goes, not dissolved.
- Out in the world a pinch is gained half as much as the buttons and the wheel
  (`PINCH_GAIN`: a button's step is raised to the power 3 there, a pinch's to 2).

## What it costs

Measured while it was built, in headless Chrome on a Mac, not on the owner's devices:

- A level decodes in about 5 to 19 ms, on the frame it is made a texture.
- The world's own Lua is about 0.03 ms a frame zoomed out, and nothing in play.
- The moving things are about 0.23 to 0.28 ms a frame at the streets, about 0.003 ms in
  play.
- The download as the page boots grew about 22 kB for the world, and about 42 kB for the
  moving things' sheet (`render/world_life.png`, 17 kB as a file).
- Carrow Road's files are 4 MB in all, fetched a level at a time; the biggest level is
  about 0.9 MB. A level held is a 4 MB texture (one byte a texel; it would be 16 MB as
  colours), and up to 4 are held: about 16 MB.

Nothing has yet been measured on the owner's phone or iPad. `COST` under `MENU` sends
reports, the world's share among them, to `notes/perf.log` in the checkout being served.

## Known to be wrong, or not built

- **WORLD: OFF is not pixel-identical to before** at play zoom: 129 to 164 fan pixels
  differ in one row. Traced to the order fans at equal depth are drawn in, not to the
  world's drawing.
- **Fans twinkle while zooming** when the stadium is about 10 to 25 pixels across. If it
  bothers the owner, one way is coloured seats under a dissolve.
- **In ONE CAMERA the paved forecourt looks deeper** above and below the stadium: the
  footprint has to hold every ground in MAP, where the map is not stretched.
- **The county is hazy** at a zoom of about 1,700 to 2,000, where L4 fades into L5.
- **Walking fans are 1 to 2 pixels** and hard to see; the town's traffic is sparse.
- **One-byte textures (LUMINANCE) are unproven on iOS** until the owner's devices report.
  A device without them shows no world, and nothing else changes.
- Turning WORLD off and on again fetches the levels again.
- One place only, and no choosing one. No space past the Earth, no sound, and nothing in
  the world reacts to the match.
- `tools/world/test_world.py` is for real places and fails on `_test`.

## To check a change

```bash
luajit test/world_spec.lua           # the zoom's rules from play to the globe, phone and iPad windows, both VIEWs
luajit test/life_spec.lua            # the moving things over Carrow Road's life.json, through time
luajit test/pinch_spec.lua           # a pinch never jumps
luajit test/home_spec.lua            # the football, and what is a tap on it
.venv/bin/python tools/world/test_world.py playground/world/places/carrow_road   # the place against the contract
tools/playground.sh smoke --config=playground.match=1 --config=playground.human=0   # SMOKE WORLD and SMOKE LIFE lines
tools/world_shots.sh OUT              # stills, from play to the globe (PLACE=carrow_road for the real place)
```

No test looks at what the world looks like: take stills and look at them. For
`tools/shot.mjs` only (the owner is never given an address with these in it): `gz` how far
out, `world=0` as before there was one, `place=_test` the made-up place, `wt=110` the
moving things held at that many seconds, `one=0` VIEW: MAP.

## Credits

- Map data (c) OpenStreetMap contributors, under the Open Database Licence (ODbL): L1 to
  L4, L5's coast, and the moving things' lines.
- Natural Earth, public domain: L5's lakes, rivers and towns, and L6 to L8.
- The idea came from the owner's own cosmic-zoom layers in another project of theirs. No
  code or art was copied from it.
