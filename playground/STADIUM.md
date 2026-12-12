# The stadium

For whoever changes the stadium next: where things are, how to change them, what the
owner has already decided, and what is known to be wrong. How each part works is in the
comments at the top of the files below, and is not repeated here. All of this is on
`main` (merged 12 Dec 2026).

What is beyond the stands, zoomed out past them (the streets, the town, out to the planet):
`playground/WORLD.md`.

## Where things are

| file | what |
| --- | --- |
| `play/grounds.lua` | the grounds, as descriptions: stands' shapes (tiers, rows, rise, run), which side has which, whose fans, the corners, the shell. **Start here** |
| `play/stadium.lua` | builds whichever ground it is given: boards, stands, round corners, the shell, the fans. Pure Lua; its header has THE TWO VIEWS and the sums for the near stand |
| `main/match_mode.lua` | puts it on the screen (THE STADIUM, ITS TWO VIEWS): what is built at kick-off, what is built behind play, what is drawn |
| `render/stadium.*`, `stadium_free.*`, `stadium_shadow.*` | its meshes, colours (44 slots at most) and the shadow on the grass |

## To add or change a ground

1. Add it to `M.GROUNDS` in `play/grounds.lua`, with stands from `M.STANDS` (or a new shape).
2. Add it to `M.ORDER` there too, or GROUND in MENU never gets to it.

Both views of it, its fans, its shadow and its shell follow from the description. Every
match is at `M.DEFAULT` or what GROUND says. When teams have grounds of their own, the
home side's goes into `match_mode.ground`.

## Two things that are not obvious

- **Two models of every ground.** The match's camera sees the near end's stand from
  behind, so in the game's view that stand is built low and shallow and its shell stands
  back from it, lined up to look right from that one camera. A replay's free camera gets
  the real layout. Both are built from the one description: never fix one by hand.
- **Play pays only for what it sees.** Only blocks of fans in the picture are drawn, and
  only the faces the match's camera can see. The rest is built a little a frame after the
  kick-off (`BUDGET`, 2 ms) and drawn only in free-camera replays. A change that looks
  right in play can be hollow in a replay: look at both.

## What the owner has decided

- No floodlights on any ground.
- Every seat full, everyone sat. They are to stand when there is a goal: to come.
- Fans are built like the footballers and as big; shirts in the two sides' colours,
  trousers muted, skin and hair at random. No grey between the rows. The front wall hides
  the front row's legs.
- The near crowd must show, and take up as much of the screen as the far one. The near
  stand built as it really is was tried in the game's view and turned down (branch
  `true-near-end`): it hid too much of the crowd.
- The shell is one simple shape, its top 14 m wide, its edge rounded. Where its height
  changes it goes straight up and down. Steps and extra ledges were turned down.
- Open corners are cut in square. They are not ringed round.
- The wall between two tiers runs evenly right round, corners included.
- The back rows are in shade, round the corners too.
- SMALL has no shell yet ("leave small for now").

## Known to be wrong, or not done

- **Replay cameras behind a stand.** From LOW at the near goal the real stand hides the
  goal; from SIDE on BIG the side stand covers the bottom third. The likely fix is to hide
  the stand between a free camera and the pitch. Offered, not decided.
- **The boards have no height in the match.** They are drawn 1.4 m high, but the match's
  walls stop a ball at any height, so a high one bounces off nothing. It needs a height
  and a rule for a ball in the crowd, which is a change to the match, not the drawing.
- **A match that opens with the camera on a touchline or corner** builds the fans in view
  on the spot: 90 to 220 ms on the Mac in a browser when it was last timed, with earlier
  and lighter grounds. The iPad froze 0.2 to 0.35 s when zoomed out early in a match.
- **Standing for a goal:** one way is for each corner of a fan to carry how far it rises
  when he stands, and the shader to lift it, so that nothing is built again.
- Not looked at: 4 STANDS and BOWL from the free cameras; the two views timed in a browser
  or on a phone.

## To check a change

```bash
luajit test/view_spec.lua
tools/playground.sh smoke --config=playground.match=1 --config=playground.human=0 --config=playground.stadium=big   # and four_stands, bowl, small
tools/playground.sh web --no-serve
node --experimental-websocket tools/shot.mjs --size 960x540 wide.png "still=1&match=1&human=0&t=200&stadium=big&gz=8.6"
```

No test looks at what the stadium looks like: take stills and look at them. For
`tools/shot.mjs` only (the owner is never given an address with these in it): `stadium`
the ground; `gz` how far out (1 as a match opens, 8.6 the whole ground); `look_x`,
`look_y` where the camera looks, from -1 to 1 across and along the pitch and a little more
for the stands; `rp=1&rp_cam=1..5` a replay from GAME, LOW, SIDE, REVERSE, HIGH.
