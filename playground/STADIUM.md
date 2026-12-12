# The stadium

For whoever changes the stadium next: where things are, how to change them, what the
owner has already decided, and what is known to be wrong. How each part works is in the
comments at the top of the files below, and is not repeated here. All of this is on
`main` (merged 12 Dec 2026).

## Where things are

| file | what |
| --- | --- |
| `play/grounds.lua` | the grounds, as descriptions: stands' shapes (tiers, rows, rise, run), which side has which, whose fans, the corners, the shell. **Start here** |
| `play/stadium.lua` | builds whichever ground it is given: boards, stands, round corners, the shell, the fans. Pure Lua; its header has THE TWO VIEWS and the sums for the near stand |
| `main/match_mode.lua` | puts it on the screen (THE STADIUM, ITS TWO VIEWS): what is built at kick-off, what is built behind play, what is drawn |
| `play/crowd.lua` | what the crowd makes of the match: a shot on its way, a near miss, when they are heard |
| `render/stadium.*`, `stadium_free.*`, `stadium_shadow.*` | its meshes, colours (44 slots at most) and the shadow on the grass; `stadium.vp` stands the fans up for a goal |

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
- Every seat full, everyone sat.
- For a goal the fans "should celebrate with arms up, and in a non uniform pattern
  (eventually all stand)" (12 Dec 2026). Built, and not yet seen by the owner: see below.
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

## Sat, the fans are alive

Tried by the owner and merged 12 Dec 2026 ("this is great please commit and get it merged in to main").

- The owner, 12 Dec 2026: "i want to work on the 'neutral' crowd state now. can we have
  some basic movement at random across the crowd, to make them look alive. need to be
  very very subtle tho. also, will this have performance impact?"
- Every sat fan now and then shifts in his seat: his head and shoulders lean about 22 cm
  (of a match's metres; a fan is 47 wide) one way from his hips and come back, over about
  1.4 to 2.3 s, every 3.5 to 8 s, each fan at his own moments and his own way. About one
  in four is at it at any moment; about a third of them also lift their hands a little
  off their knees. Nothing else moves. The owner, 12 Dec 2026, of 13 cm: "it's too subtle
  right now"; of 32 cm: "volume of movement is good, but it's a little bit too
  exaggerated maybe tone the actual movement down by a third". (Those were what they saw:
  until a goal it was drawn 2.7 times the size it was meant to be, and after one at that
  size, which they saw as the fans going "stationary forever more ... also in replays".
  It has its own world's size now, `idle.w`.) `render/stadium.vp` SAT, HE IS ALIVE has
  the numbers.
- Sat is how every fan is whenever his side is not celebrating: before a goal, after it,
  in a replay, and the other side's fans all through it.
- It is the match's clock (`idle` in the shader, the match's tick): it stops when the
  match is paused, and a replay has it as it was.
- What it costs: nothing is built again and nothing more is kept. Each frame the page
  tells the blocks of fans in the picture the match's tick: 0.03 ms on this Mac for all
  64 blocks. The device's graphics now work out every sat fan's corners every frame, as
  they already did for the whole of a goal's celebration, with less to do for each.
  Not yet measured on the owner's devices (`COST` under `MENU`, notes/perf.log).
- For pictures: `idle=0`, the fans sat still.

## The fans stand for a goal

Tried by the owner in CONTROL HIM and changed as they asked, each change below in their
words; merged 12 Dec 2026 ("love all this please commit and merge to master"). Next, in
their words: the fans' "neutral state (which I want to adjust next after we have nailed
celebration)". They have not said what about it.

- From a goal until the kick-off the scoring side's fans get up, each at his own moment:
  a third of them within a tenth of a second of the ball crossing the line, half within a
  fifth, the last under a second after (the owner, 12 Dec 2026: "the fans need to start
  celebrating sooner if possible, often in football some fans stand as the ball goes in
  as they can see it about to happen. we don't need that but it should feel pretty
  instant"). He stands first and his arms go up afterwards, after a wait of his
  own (one in eight has them going up as he stands). About half of them sway on their
  feet, in pockets of the stand and here and there, and the rest stand where they are
  (the owner, 12 Dec 2026, of all of them swaying: "this is better, but i think half of
  the fans should not move side to side at all and just pockets / random fans do");
  about one in ten jumps; about one in four punches the air with one fist and leaves the other arm
  down. When the match goes on they sit down again, each at another moment of his own.
  The owner, 12 Dec 2026, of the first of it (everybody's arms up as they stood,
  everybody jumping): "they should stand first, and then raise their arms - some can
  raise their arms as they stand, at different timings, the bobbing up and down is awful,
  maybe only 10% can do that? if they can slightly turn that could work too? some kind of
  general movement. and punching the air". Nobody turns yet: a corner does not know
  where the middle of its fan is.
- Each stands in a place of his own in his row: up to 0.4 m back from over his feet, a
  little to one side; and stood he is as deep as he is wide (0.8 m; sat, 0.47), his arms
  leaning forward or back, each fan's his own way. The owner, 12 Dec 2026, of the stands
  along the touchlines: "the side on ones look weird tho. I think we need to stagger
  where they are standing in their rows slightly as they get up, so there is not the long
  grey lines between the rows. they also look very thin - could the models be made a bit
  deeper maybe (from the side)", and of the first go at it: "the grey lines on the sides
  are still too much grey". In a picture of a touchline stand with everybody up, 19 in a
  hundred of it is bare step (28 after the first go; a gangway between the tiers is some
  of it). Sat, a fan is as he was (`play/stadium.lua` WHERE HE STANDS). Not done, if it
  is still too grey: seats, or a step in the seats' colour.
- The wall behind the back row is 3.2 m above its step (`M.BACK`; it was 2.4): higher
  than a fan there reaches with his arms up. The owner, 12 Dec 2026: "the fans in the top
  rows hands go in front of the roof! looks daft. they should be 'under' the roof". Sat,
  a band of that wall shows above the back row.
- The other side's fans stay sat. The owner, 12 Dec 2026: "definitely only the home fans
  react - other fans just stay in their neutral state (which I want to adjust next after
  we have nailed celebration)". Read here as: the fans of the side that scored. When the
  away side scores it is the away fans who stand, and the home fans stay sat. If the
  owner meant that the away fans never stand, `cheer_kept` in `main/match_mode.lua` is
  where a goal's side is taken. (How they sit, their neutral state, is what the owner
  wants to change next.)
- In CONTROL HIM too (the owner, 12 Dec 2026: "they need to to help me test it"): his
  goals are the home side's, or with `GOAL: BOTTOM` the away side's, whose fans are
  behind that goal and whose shirt he then wears ("when i flip control him to BOTTOM goal
  can we swap the players shirt to blue and make the away crowd (blue) cheer when he
  scores"). They are on their feet 320 ticks (about 3 s) at the least,
  however soon the match goes on: the kick-about's wait can be shorter than it takes them
  all to get up and put their arms up.
- Nothing is built again. Every corner of a fan carries one more number (`stand`): where it
  goes when he is stood, when he gets up, whose fan he is (`play/stadium.lua` THE FANS
  STAND FOR A GOAL); and which of 32 kinds of fan he is, and whether he sways, in the
  thousands of its colour slot (HOW HE CELEBRATES, WHO SWAYS). The shader moves it. `main/match_mode.lua` tells the fans' meshes how
  many ticks ago the goal was, read off the match's own state, so a replay shows it too.
- What it costs: 4 bytes more a corner (BIG's fans: about 10 MB more), and the fans take
  about a sixth longer to make (17%, timed without a JIT). Not measured on a device: the
  freeze when zooming out early (below) will be that much longer.
- `luajit test/stadium_spec.lua` reads every fan's number back. For a picture:
  `cheer=TICKS` stands everybody as they are that long after a goal (`tools/shot.mjs` only).

## A near miss, and the crowd heard

Asked for by the owner on 12 Dec 2026; built on a branch of its own, **not yet tried by
them**. "when a player shoots on or near goal some of the crowd at the relevant end of the
pitch stand up. if it goes in, that then becomes the celebrating scene (with those already
standing fans then celebrating) but if they miss then those fans slowly sit down", and "a
cheer when a goal scored and an 'oooh' when we have this near miss moment".

- As a shot is struck, about half of the shooting side's fans behind that goal get up, arms
  down, within half a second; fewer of them the further along the sides they are, none
  beyond halfway or so. If it goes in, the celebration takes each from where he is. If not,
  they stay up 0.7 s and sit down over about 3 s, each at his own moment. Another shot
  before they are down has them up again.
- Only the shooting side's fans, as for a goal. After half-time the sides shoot at the other
  side's fans: those behind the goal then stay sat, and it is the shooting side's nearest
  along the touchlines who get up. Not said by the owner either way.
- What counts: `play/crowd.lua` WHAT IS A SHOT, WHAT IS A NEAR MISS (a save, a catch, the
  woodwork, or just past). A shot a defender stops, or one well wide, has them sit down
  without a sound. The computer's matches have 16 to 25 shots, half of them goals.
- The "oooh" is 0.15 s after the miss, as a ball off a post often goes in the next moment.
  A replay is silent, but for the end of the cheer it cut into.
- `SOUND` under `MENU` turns both off, and is kept. A phone plays nothing until it is
  touched, and an iPhone's silent switch silences the page.
- The recordings are real crowds' (`playground/sounds/CREDITS.md`): the "oooh" may be used
  only with its maker named. `tools/crowd_sounds.py` cuts them.
- What it costs: nothing is built again; the meshes are told of it only while somebody is
  up. 165 KB more to load. Not measured on the owner's devices.
- `luajit test/crowd_spec.lua` (`-v`: every shot and what they made of it).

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
- Not looked at: 4 STANDS and BOWL from the free cameras; the two views timed in a browser
  or on a phone.

## To check a change

```bash
luajit test/view_spec.lua
luajit test/stadium_spec.lua
luajit test/crowd_spec.lua
tools/playground.sh smoke --config=playground.match=1 --config=playground.human=0 --config=playground.stadium=big   # and four_stands, bowl, small
tools/playground.sh web --no-serve
node --experimental-websocket tools/shot.mjs --size 960x540 wide.png "still=1&match=1&human=0&t=200&stadium=big&gz=8.6"
```

No test looks at what the stadium looks like: take stills and look at them. For
`tools/shot.mjs` only (the owner is never given an address with these in it): `stadium`
the ground; `gz` how far out (1 as a match opens, 8.6 the whole ground); `look_x`,
`look_y` where the camera looks, from -1 to 1 across and along the pitch and a little more
for the stands; `rp=1&rp_cam=1..5` a replay from GAME, LOW, SIDE, REVERSE, HIGH.
