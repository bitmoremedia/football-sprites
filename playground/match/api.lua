-- match/api.lua
-- The public boundary of the match module. Game shells, views, input layers
-- and tools talk to a match ONLY through this file. It is plain Lua with no
-- engine calls and requires nothing outside match/.
--
--   local api = require("match.api")
--   local m = assert(api.new({ player = { top_speed = 15 } }, { seed = 42 }))
--   m:step({ { mx = 0, my = 1, kick = true } })    -- once per 1/60 s
--   for _, e in ipairs(m:events()) do ... end
--   local s = m:state()                            -- draw from this
--
-- ---------------------------------------------------------------------------
-- COORDINATES AND UNITS
--   Metres, seconds, metres per second. One tick = 1 / config.sim.hz s; the
--   rate is fixed at 60 Hz (every *_ticks value assumes it).
--   Origin at the centre spot. +x runs along the pitch toward the goal the
--   sandbox keeper defends (goal 2); goal 1 is the -x end. y runs across the
--   pitch. z is height above the grass. The axes are right-handed: a view
--   that draws +x as screen-up (play is always vertical on screen) must draw
--   +y to the screen-LEFT, with z toward the viewer. Every "left" in this
--   contract (positive spin, direction indices counting up) means toward +y
--   when travelling along +x. The simulation itself does not know about
--   screens.
--   The ball's z is the height of the BOTTOM of the ball, so a ball lying on
--   the grass has z = 0; its centre is at z + config.ball.radius.
--   Directions are indices: 0 = none, 1 = +x, 2 = +x+y, 3 = +y, 4 = -x+y,
--   5 = -x, 6 = -x-y, 7 = -y, 8 = +x-y, and unit vectors (fx, fy).
--
-- INPUT FRAME  (the only way anything outside influences the simulation)
--   m:step(inputs), where inputs[slot] = {
--     mx, my    stick as a vector in PITCH coordinates, each in [-1, 1]. Pass
--               the raw device vector rotated into pitch axes (screen-up =
--               +x); do NOT snap it. The simulation snaps it to the 8
--               directions (or to neutral inside config.player.stick_deadzone)
--               so keyboard, d-pad, analogue stick and touch stick behave
--               identically. A direction change takes effect on the same tick.
--     kick      boolean, kick button currently held (Square/Circle)
--     through   boolean, Triangle currently held (carried, no effect yet)
--     reset     boolean, debug: respawn the ball (acts on the press)
--     ends      boolean, debug: swap ends (acts on the press). Each team
--               then attacks the goal it defended, the keeper changes
--               goal, and the kick-about restarts as reset does, with
--               the config's starts turned half a turn about the centre
--               spot. state.teams[1].attacks says which goal is attacked.
--   }
--   Slot 1 is the human player of the sandbox. Missing slots or fields mean
--   neutral. Values are sanitised (clamped; NaN and non-numbers become 0; only
--   boolean true counts as held). The simulation works out presses, releases
--   and hold lengths itself: just report what is held right now, every tick.
--   THE KICK BUTTON. There are two kicks and nothing in between: a PASS and
--   a POWER kick. Each is always struck with the same strength; how long the
--   button is held only picks which one. How it is struck, and how high it
--   goes, follows from where he stands (see HOW A KICK IS STRUCK).
--     * Released before the hold reaches config.kick.hold_ticks: a pass,
--       struck on the tick the button comes up (not the tick it goes down).
--     * Still down when the hold reaches config.kick.hold_ticks (the press
--       tick counts as 1): the power kick is struck ON THAT TICK, without
--       waiting for the release. The rest of that press does nothing,
--       releasing it does not kick, and a new kick needs a new press.
--   So every press gives exactly one kick, at the latest hold_ticks - 1
--   ticks after the press. There is no charge and no power value anywhere:
--   nothing for a power meter to show.
--   If the ball is not within reach when the foot swings, the swing stays
--   open for config.kick.swing_window_ticks and connects on the first tick
--   the ball arrives; if it never does, a "miss" event ends it. A swing also
--   waits out the kicker's own kick cooldown: he cannot strike the ball he
--   has just struck a second time.
--   THE PRESS LOCKS THE RUN (plan 13). The stick on the tick the button goes
--   down still steers him. From the next tick, until that press's kick has
--   gone (struck or missed) or the button is released, the stick neither
--   moves nor turns him: he carries on as he was (running that way, or
--   slowing and standing with his facing). The release tick is still
--   locked, so a pass leaves the way he was going. The stick is then read
--   for aftertouch from the first tick after the ball is struck.
--
-- STATE  (m:state(); READ-ONLY by convention: never write to it, and fetch it
--         again after m:restore, which replaces the table)
--   tick, dt, format (state layout version), mode ("sandbox")
--   ball     { x, y, z, vx, vy, vz, spin (rad/s, + bends left of travel),
--              wx, wy, wz (rad/s: how it is turning, about x, y and up; a
--              ball rolling toward +x turns about +y) and qx, qy, qz, qw
--              (how it is turned, a quaternion): THE BALL'S TURNING,
--              match/sim/turn.lua; for drawing it, and nothing moves by them,
--              last_touch (player id or 0), rebound (1 once it has come off
--              post, bar, net or wall since a player last played it),
--              in_goal (0 or goal index), held_by (0 or the id of the keeper
--              holding it), owner (0 or the id of the outfield player who has
--              it under control at his feet: see CLOSE CONTROL below),
--              lift (m/s^2, the upward push a punt is struck with; it fades
--              while the ball flies, 0 = a plain arc), fly_n, fly_h, fly_up,
--              fly_jump, fly_hang (a shot's flight plan, fly_n 0 =
--              none: see HOW A KICK IS STRUCK below and match/sim/ball.lua),
--              at_ticks (aftertouch ticks left), at_player, at_dir, at_kind
--              ("pass" | "power": the button's kick being bent, a finish is a
--              "pass"; only meaningful while at_ticks > 0), at_curl (rad/s
--              of spin it has given the last kick so far, + = left of the
--              kick): see AFTERTOUCH below; chip_by, chip_t, chip_s, chip_k
--              (plan 67, only while a chip is in the air, else absent:
--              internal, see match/sim/chip.lua) }
--   players  array. Every player: { id, team, role ("outfield" | "keeper"),
--              slot (input slot, 0 = AI), x, y, vx, vy (actual velocity),
--              speed (running speed; vx, vy = speed * facing unless a wall or
--              net holds him up), dir (1..8), fx, fy (facing unit vector),
--              move_dir (0 = not pushing), kick_spent (1 once the current
--              press of the kick button has swung for its power kick, so the
--              rest of that press does nothing; 0 otherwise),
--              watch_ticks (> 0 while he stands still watching his power
--              kick or finish go, plan 14),
--              run_back (0 = on the stick; 1 = running back to the halfway
--              line on his own after his goal, 2 = slowing to a stop there or
--              stopped, until the restart; plan 41), celebration (0 = none; while run_back is
--              set: 1 cheer, 2 punch, 3 plane; goal by goal they go plane,
--              cheer, punch, plane, ...;
--              the plane weaves back, plan 42),
--              swing_ticks (> 0 while a kick swing is open), swing_kind
--              ("pass" | "power": which kick the open swing is; only
--              meaningful while swing_ticks > 0),
--              touch_cooldown (ticks before he can gather a ball again: set
--              by his kick and by losing or letting go of the ball),
--              kick_cooldown (ticks before he can strike again the ball he
--              has just struck),
--              ctl_dir, ctl_ticks, ctl_roll, ctl_run, ctl_idle, turn_from,
--              turn_ticks, turn_lead (close-control bookkeeping, internal:
--              only meaningful while ball.owner is his id; ctl_ticks > 0
--              while the ball is still coming to his feet after a gather, a
--              kept turn or a stop),
--              floored (plan 65: ticks left lying on the grass after a
--              keeper's dive at feet took him out; absent or 0 = on his
--              feet), floor_dir (while floored: the way he lies, feet to
--              head, 1..8), run_lock (plan 65: the id of the keeper whose
--              dive at feet has locked his run, so his stick neither turns,
--              stops nor moves him; absent or 0 = none), chip_wait (plan
--              67: the tick his tap finish, waiting for a second tap, is
--              struck on; his run stays locked till then; absent or 0 =
--              none),
--              head (plan 68) and slide (plan 77, team match: a sliding
--              tackle; only while he slides, lies or gets up: { dir, x, y
--              (its unit way), v (m/s), ph (1 sliding, 2 down, 3 getting
--              up), k (ticks in ph), t (ticks since the press), hit (1 =
--              he has knocked the ball), foul (1 = he has fouled), judged
--              (id of the man whose touch was judged, 0 = none) }), each
--              with feet_z, hand_x, hand_y, hand_z (his body's two ends:
--              a slide's feet lead, its head end trails, hand_z the body
--              radius while he lies; never both at once),
--              attrs (this player's attribute OVERRIDES; empty in the
--              sandbox. The value in force is m:attr(player, name)) }
--            A keeper also has: k_state ("set" | "dive" | "down" | "hold"),
--              hand_x, hand_y, hand_z (hands), feet_z (height of his feet).
--              His body is the capsule of radius r = config.keeper.body_radius
--              around the segment from (x, y, feet_z + r) to (hand_x, hand_y,
--              hand_z): standing, it reaches from the grass to
--              config.keeper.stand_height. In a dive or a jump (plan 64)
--              only y and the heights move: x and hand_x stay where he took
--              off (k_feet 1: a dive at feet, the same dive but short). For a view of the shot he faced: k_read_tick (the tick he
--              first read the present threat), k_read_y (his y then),
--              k_read_ticks (the ticks it then had to reach his plane, x =
--              his x), k_iy, k_iz (the latest predicted crossing of his
--              plane, ball centre). Also k_threat (1 while he has read a
--              shot), k_ready_tick, k_ticks, k_goal (goal index he defends),
--              k_phase (0 standing; 1 crouch and 2 flight while "dive"; 3
--              lying after a dive and 4 on his feet after a jump while
--              "down"), k_tx, k_ty, k_tz (where the hands were sent), k_ox,
--              k_oy (take-off point), k_jump, k_side, and the body's own
--              numbers k_n, k_tot, k_spring, k_N, k_g, k_cy, k_cz, k_vy,
--              k_vz, k_uy, k_uz, k_h, k_ua_y,
--              k_ua_z, k_travel, k_throw_x, k_throw_y (internal; see
--              match/sim/keeper.lua). Only during a dive at feet (plan 65;
--              absent reads as 0): k_take (1 while it can floor a man, 2
--              once judged), k_got (1 once he has touched the ball in it),
--              k_foul (id of the first man he floored inside his penalty
--              area), k_man (id of the man he went down at). k_owe (plan
--              67; absent = none): the id of the man whose penalty waits
--              on his own kick still on its way. k_vx (absent = 0): his
--              speed along the pitch while a dive at feet slides out
--              (keeper.feet_slide). k_back (absent = not): 1 from the
--              tick he is up off the grass after a dive until he is back
--              at his place (he runs there, keeper.back_run). His ratings are attrs agility, speed
--              and handling (0..1; config.attrs.default unless he has his
--              own). His kick_* and swing_* fields exist but are unused.
--            players[1] is the human (team 1, attacks goal 2), players[2] the
--            keeper (team 2, in goal 2).
--   teams    array by team number: { attacks = goal index, defends = goal index }
--   geom     pitch geometry derived from the config: half_length, half_width,
--            wall_x, wall_y, post_y, goal_half_width, bar_height, top,
--            goal_depth, post_radius, end_wall_height, shot_zone (how far
--            from the goal line he attacks a power kick is a shot: see HOW A
--            KICK IS STRUCK), goals[1|2] = { side,
--            line_x, plane, back, back_x, kind, stop }, and the markings (penalty_area_x,
--            penalty_area_half_width, goal_area_x, goal_area_half_width,
--            penalty_spot_x, line_width, and the ovals centre_circle_rx /
--            _ry, penalty_arc_rx / _ry and corner_arc_rx / _ry: rx along the
--            pitch, ry across). See match/sim/pitch.lua.
--            kind is what stands at that end (config ends.kind_1 / kind_2):
--            0 = a goal with posts, bar and net; 1 = a WALL on the goal line
--            with the goal painted on it; 2 = a RAILING with the goal posts
--            in it (see WALL ENDS). stop is |x| of the
--            solid boundary at that end (the run-off wall, or the end wall).
--   events   same array as m:events()
--   stats    the counters m:result() reports
--   sandbox  the sandbox mode's bookkeeping, view-readable: reset_timer
--            (ticks until the respawn after a goal, also m:result().reset_in;
--            it holds at 1 while the scorer is still running back, plan 41),
--            dead_ticks, toucher (id of the last outfield player to touch
--            the ball since the last reset: the scorer if it goes in)
--   cfg      same table as m:config()
--   pads, rng   internal (per-slot input state; PRNG state)
--
--   CLOSE CONTROL. A player OWNS the ball (ball.owner is his id) or nobody
--   does. A free ball within config.dribble.gather_radius of his centre, from
--   any side, becomes his and the speed it had is thrown away; it then comes
--   to the CARRY SPOT config.dribble.carry_distance in front of his feet
--   (0.86 m in this repo, 0.3 in football-game since its plan 91; with
--   dribble.sticky 1, what the game ships with, it is held there, and with
--   dribble.pivot a turn leaves the ball where it lies and moves HIM round
--   it: match/sim/dribble.lua HE STEPS ROUND IT). With dribble.prod 1, this
--   repo's and shipped, the sticky ball is not dead on the carry spot as he
--   runs: once a stride he prods it up to dribble.prod_distance further
--   ahead and catches it up (match/sim/dribble.lua THE PROD). Every player
--   has a stride (0..1, how far through the two steps of his run he is) and
--   stride_step (how much of it this tick was): the prod comes as it passes
--   dribble.prod_at, so a view that runs his legs by it has a boot at the
--   ball when the ball is touched. ctl_lead (and ctl_l0, ctl_bump,
--   ctl_since, ctl_pace, ctl_tick) are the prod's bookkeeping: internal.
--   With dribble.juggle 1, this repo's and shipped, a person's man stood
--   dribble.juggle_after ticks with a ball that was in play keeps it up,
--   feet, knees and head (match/sim/dribble.lua KEEPIE-UPPIES): the ball is
--   his all the while, its place and its z and vz the keeping up. jug is
--   his touches this spell (0 = not at it), jug_tick the tick of the last
--   and jug_n the ticks from it to the next; jug_was, jug_by what the last
--   was made with (1 a foot, 2 a knee, 3 his head) and on which side (1
--   right, -1 left), jug_kind, jug_foot the same of the next; jug_l0,
--   jug_s0, jug_z0 where the ball was at the last (m ahead of him, to his
--   left, its underside's height) and jug_l1, jug_s1, jug_z where it will
--   be at the next, so a view can bring that part of him to it. jug_wait,
--   jug_live, jug_down, jug_lead, jug_side: internal. His button then is
--   the first-time ball's (match/sim/head.lua): struck at once.
--   HE IS RUN ONTO IT (match/sim/dribble.lua): drag is the ticks left of
--   the touch that brings a ball a person's man has just run onto round to
--   his carry spot (0 = not), drag_n of how many, drag_tick the tick he had
--   it, drag_foot the foot it is on the side of (1 right, -1 left), so a
--   view can reach that leg to the ball. drag_x, drag_y, drag_vx, drag_vy:
--   internal.
--   Running, he plays it on with small touches so that it stays between
--   carry_distance and carry_distance + push_distance ahead of him; standing,
--   it lies dead on the carry spot. Turning keeps the ball only if it was
--   near enough for the size of the turn (config.dribble.turn_reach_*);
--   letting go of the stick lets go of the ball (release_on_stop). The ball
--   is moved by its own velocity throughout, so a view needs nothing special:
--   draw the ball where the state says it is. With config.dribble.sticky = 1
--   the ball is instead written to the carry spot every tick and jumps there
--   on a gather and on a turn (up to about 1.5 m: snap, do not blend).
--   Every change of owner is announced by an event: a "touch" of kind
--   "gather" (it is his), "lose" or "release" (it no longer is), a "kick",
--   a "goal" or a "reset". match/sim/dribble.lua has the whole model.
--
--   HOW A KICK IS STRUCK (plans 19 to 28). How a kick is struck, and above
--   all how HIGH it goes, is decided for the player by where he stands:
--   nothing on the stick lifts the ball. That is the kick's style, the
--   `style` of the "kick" event:
--     "shot"    the power kick within geom.shot_zone of the goal line he
--               attacks (the opposition half, plan 71; a pitch shorter than
--               config.kick.punt_min_pitch is all shot zone): all of its
--               speed along the grass, its height flown to a plan set at the
--               strike (ball.fly_*): it is up, at config.kick.shot_top (the
--               top of the ball, just under the bar), as far as the goal is,
--               or would be when struck square or back, and then falls as
--               any ball does. Struck at the goal it never goes over the
--               bar. It is up no further than his shooting carries it
--               (config.kick.shot_carry, shot_carry_5, shot_carry_1; plan
--               72): from further out it falls, bounces and rolls out.
--     "punt"    the power kick from his own half (softer where it would
--               otherwise get within config.kick.punt_short of the goal line
--               he attacks): launched at
--               config.kick.punt_loft and struck with lift (ball.lift,
--               config.kick.punt_lift times gravity), which fades by
--               config.ball.lift_decay.
--     "pass"    the tap: config.kick.pass_speed at pass_loft.
--     "finish"  the tap within config.kick.finish_range of the middle of the
--               goal he attacks while he faces its goal line (straight or a
--               forward diagonal): a firm low shot, config.kick.finish_speed
--               at finish_loft. He then stands and watches it as after a
--               power kick (config.kick.watch_ticks).
--     "chip"    THE CHIP (plan 67, both modes, a person's pad only). The
--               release of a person's tap in open play where the tap would
--               be the finish, with the ball his at his feet, strikes
--               nothing: the finish WAITS config.kick.chip_ticks ticks for a
--               second tap (his run stays locked as while the button is
--               down: the stick neither moves nor turns him, the ball stays
--               at his feet). No second press: the finish is struck as the
--               wait runs out, exactly as ever. A second press in the wait
--               is the chip, struck from his feet on that press, exactly
--               along his facing: no spin, no aftertouch, no stray, its
--               height a flight plan (it climbs until its middle is at
--               config.kick.chip_top in chip_climb_ticks, shaped by
--               chip_jump, then falls under gravity and comes down through
--               config.kick.chip_drop at the goal: at a net end at the line,
--               or a little short of it from close in so that it passes
--               under the bar; at a wall or railing end where it meets it;
--               the pace along the grass found on the real ball model; the
--               same for every player). The second press is spent (no swing,
--               pass, tackle or switch). From right under the bar (within
--               about 2.3 m of a net's line) there is no chip: the finish
--               is struck on that press instead, no roll. A roll for the
--               keeper of that goal (the one draw, from the match's PRNG;
--               none with no keeper or config.keeper.active 0): fooled with
--               chance config.kick.chip_even + chip_point x (kicker's
--               shooting - keeper's agility, 1-to-10 ratings), held to
--               chip_least .. chip_most. On his feet then: fooled, he goes
--               down sideways under it at once (a short dive like his dive
--               at feet; nobody is floored, no penalty) and his body is not
--               there for it while it climbs; read, he stays on his feet,
--               runs to where it comes down within his reach and holds it
--               (a catch whatever its speed). Off his feet: fooled, the chip
--               is struck and he goes on as he was; read, the chip does not
--               come off and the plain finish is struck instead. Its "kick"
--               event has kind "pass" and style "chip". The wait ends with
--               nothing struck the moment the ball is no longer his at his
--               feet, a penalty or restart is given, or another player is
--               handed his controller. config.kick.chip_ticks 0: no wait, no
--               chip. The brains never wait or chip.
--   The flight plan and the lift end at the first bounce, touch, post, net,
--   wall, save or catch; from then on the ball is ordinary. The whole model
--   is in match/sim/kick.lua.
--
--   AFTERTOUCH. For config.aftertouch.window_ticks ticks after a kick (while
--   ball.at_ticks > 0) the stick of the kicker (ball.at_player) bends the
--   ball he has just struck. The stick is the same snapped 8-way direction
--   that moves him, read against the direction of the kick (ball.at_dir) in
--   45 degree steps. There is one effect and no other:
--     CURL  any sideways part: square left, square right and all four
--           diagonals. Each tick it is held adds spin toward that side.
--   Straight forward, straight back and a stick at rest do nothing: there is
--   no dip and, since plan 19, no lift. On a diagonal, forward or back, curl
--   builds at config.aftertouch.diagonal_factor of its rate (1 = in full).
--   Nothing fades over the window. Curl builds while a side is held and
--   stays where it is when the stick leaves it, so how long the stick is
--   held decides how much the ball bends, at one steady rate (a whole
--   window of one side is the whole limit). Curl also turns the
--   ball's line directly as it is added (curl_turn of the ball's speed,
--   sideways, for the whole limit), because spin alone takes a moment to
--   show. Holding one side for the whole window gives exactly the limit:
--   config.aftertouch.curl_max (rad/s) for a power kick,
--   config.aftertouch.tap_scale of it for a tap (a pass or a finish).
--   ball.at_curl (minus .. plus the curl limit, + = left of the kick) is what
--   this kick has been given so far. The limit applies to it however the
--   stick moves: curl to the other side brings it back down through zero.
--   It is set to 0 by every kick and keeps its last value after the window
--   has closed, so a view can show it as a share of the limit (at_curl /
--   curl limit) while at_ticks > 0.
--   The window ends early (at_ticks = 0) on any later touch by any player, a
--   post, the bar, the net, a wall, a save, a catch, a goal or a respawn.
--
--   WALL ENDS. At an end with kind 1 a wall stands on the goal line, from the
--   ground to geom.end_wall_height, across the whole width; the goal is
--   painted on it, its posts centred at y = +-geom.post_y up to the bar
--   centred at height geom.top. The ball comes straight back off the wall
--   (config ends.wall_restitution, wall_friction, wall_spin_loss). It is a
--   GOAL when the ball meets the wall with its centre between the middles of
--   the painted posts and below the middle of the painted bar: a "goal" event
--   (where it met the wall), then the "wall" event, ball.in_goal is set, and
--   the ball drops dead: only config ends.goal_keep (default 0) of its
--   rebound is left, so it falls to the ground at the foot of the paint,
--   dead (nobody can play it), until the sandbox respawns it. There is no woodwork or net at a wall end, and
--   players cannot pass the wall. A ball that goes over the wall is out and
--   respawns ("reset" with reason "bounds").
--   A RAILING end (kind 2) is the same with iron bars instead of the wall
--   (config ends.rail_restitution, rail_friction, rail_spin_loss), up to the
--   top rail, centred at geom.top across the whole width. The goal posts are
--   real posts at y = +-geom.post_y and the top rail between them is the bar:
--   both play like woodwork ("post" events, part "post" | "bar"); the top
--   rail elsewhere gives a "wall" event with part "railing". A ball over the
--   railing is out.
--
--   WHAT MOVES IN ONE TICK. A view that interpolates between ticks must snap,
--   not blend, across these (every one is announced by an event or a field):
--     * respawn ("reset" event): the ball jumps to its spawn point and the
--       keeper to his set position.
--     * a catch ("catch" event; ball.held_by becomes non-zero): the ball
--       jumps up to about a metre onto the keeper's hands, and while held it
--       is written from his pose each tick: at his hands while k_state is
--       "dive" or "down", at the carry point config.keeper.body_radius in
--       front of him at config.keeper.carry_height while "hold". It moves
--       between the two (up to about 1.6 m) on the tick he stands up, and
--       with his facing while he holds it.
--     * a throw ("throw" event; ball.held_by back to 0): he turns to the
--       direction he throws in (the event's dir, which is not always the one
--       he was facing: he never throws into an opponent) and the ball leaves
--       from the carry point on that side, up to about 0.7 m from where he
--       held it. A keeper whose k_state is "hold" with k_ticks 0 is holding
--       on because an opponent is standing inside him.
--     * standing up (k_state "down" -> "set"): his hands go back above his
--       feet (up to about 2.6 m). The feet do not move.
--     * landing (k_state "dive" -> "down"): an end of his body that meets
--       the grass is drawn in, so his hands may come in by a few tenths of
--       a metre on that tick.
--   Everything else is continuous: players never move more than top speed
--   allows, and a diving keeper is a thrown body (plan 64): his body's
--   middle flies at no more than his leap speed (config.keeper.leap_speed_1
--   .. _10) under config.keeper.gravity; his body turns and stretches over
--   the flight he has, so in a very short flight his hands can whip round
--   fast (a ball they meet is met at no more than config.keeper.swing_speed
--   on top of his middle's speed). A dive commit ("dive" event) no longer
--   jumps: he crouches from standing over config.keeper.spring_ticks.
--   keeper.can_reach(cfg, attrs, from_y, y, z, ticks) (match/sim/keeper.lua,
--   pure) says whether a keeper with those attributes standing at from_y
--   would get any part of his body to a ball whose centre crosses his plane
--   at (y, z) that many ticks after he first reads it: it flies his own dive
--   on a stand-in by his own rules. A view can draw the part of the goal he
--   could have reached from k_read_y, k_read_ticks.
--
-- EVENTS  (m:events(): what happened in the most recent step, in order. The
--          array is reused: copy anything you need to keep. Every event has
--          type and tick; the other fields are small numbers and strings.)
--   "kick"    { player, x, y, z, dir, kind ("pass" | "power": the button),
--               style ("pass" | "finish" | "punt" | "shot": how it was
--               struck, see HOW A KICK IS STRUCK), speed (launch speed in
--               m/s: config.kick.pass_speed for a pass, the same for
--               everybody; config.kick.finish_speed for a finish and
--               config.kick.power_speed for a punt or a shot), volley
--               (boolean) }
--   "miss"    { player, kind ("pass" | "power") }   a kick swing met nothing
--   "chip"    { player, keeper (id, or 0), chance, fooled, off, feet }  plan
--             67: a person's second press in his finish's wait, when there
--             is a chip from there (see HOW A KICK IS STRUCK, "chip"):
--             keeper the one rolled for (0 = none:
--             no roll, chance 0), chance of fooling him, fooled (the roll),
--             feet (he was on his feet), off (the chip was struck: a "kick"
--             event with style "chip" follows on the same tick; else one
--             with style "finish")
--   "touch"   { player, kind, x, y, z, speed }  feet or body on the ball
--               without the kick button. (x, y, z) is the ball, speed its
--               ground speed in m/s. kind is one of
--               "gather"   the ball became his (ball.owner); speed is the
--                          speed it ARRIVED with, which he killed; body =
--                          true when his body took it (team match,
--                          fixture.no_deflect: a ball too high to gather,
--                          or while his kick swing was open)
--               "dribble"  a carry touch on the run; speed it leaves with
--               "turn"     he turned and kept the ball; steps = size of the
--                          turn in 45 degree steps, 0..4 (turns made in quick
--                          succession count as one, from where he started)
--               "lose"     he lost it; reason = "turn" (too sharp, with
--                          steps), "range" (it got too far from him) or
--                          "contact" (post, bar, net, wall, another player's
--                          body, a keeper); speed it goes on with
--               "release"  he stopped and let it roll on
--               "deflect"  it bounced off the body of a player who does not
--                          own it; speed after. Soft contacts (slower than
--                          config.ball.contact_event_speed) make no event.
--                          Never in a team match with fixture.no_deflect.
--               New kinds may be added; ignore the ones you do not know.
--   "bounce"  { x, y, speed }                   ball on the grass
--   "post"    { goal, part = "post" | "bar", x, y, z, speed }
--   "pole"    { goal, x, y, z, speed }: the ball hit one of the two poles
--             behind a net goal (plan 36). Not woodwork: no "post" event
--   "net"     { goal, x, y, z, speed }
--   "wall"    { x, y, z, speed, goal, part }    invisible wall (config.walls),
--               or with goal (the end's index) an end wall or railing, part
--               "wall" | "railing"; then x, y, z is where the ball met it
--   "goal"    { goal (1 = -x end, 2 = +x end), x, y, z, speed }
--   "head"    { player, touch, dive, miss }  a person's press has sent him for
--             a ball in the air, first time (plan 68, match/sim/head.lua):
--             touch "header" | "diving" | "overhead" | "volley"; miss: mistimed. While it lasts player.head is there, with feet_z and
--             hand_x, hand_y, hand_z (his head's end). Meeting the ball is a
--             "kick" event with header ("shot" | "pass" | "clear"), touch and
--             dive; its style is "header" or "volley" (a pass: "pass", with to)
--   "cross"   { x, y }  sandbox.crosses served a ball (header practice)
--   THE SLIDING TACKLE (plan 77, team match only: config section `slide`;
--   match/sim/slide.lua has the rules). The kick button pressed by a man
--   without the ball (the ball an opponent's, or free and out of his kick
--   zone; slide.can) slides him feet first the way he faces:
--   slide.speed_k of his pace, slowing by slide.decel, then
--   slide.down_ticks on the grass and slide.rise_ticks getting up. His
--   body knocks a ball lower than slide.ball_high on along his slide at
--   slide.knock_speed (off an opponent who had it, who may not gather for
--   take.retake_ticks); into the man with the ball first it is judged:
--   from behind straight through the back slide.foul_back, a diagonal
--   slide.foul_diag, anything else slide.foul_side (one draw from the
--   PRNG only for a chance between 0 and 1). A foul floors the man for
--   slide.floor_ticks (player.floored) and gives a penalty in the box of
--   the goal the fouled side attacks, the dial free kick in its attacking
--   final third, else the plain free kick (restart kind "free", TEAM
--   MATCH below).
--   "slide"   { player, x, y, dir }   the press: he slides along dir
--   "tackle"  { player, from (who had it, 0 = nobody), x, y (the ball),
--             dir }   his body has knocked the ball on
--   "foul"    { by, on, x, y (the fouled man), dir (the slide's), back (1
--             straight through the back, 2 a diagonal, 0 any other way),
--             chance }   through the back: the man is floored
--   "dive"    { player, x, y, tx, ty, tz, side, jump }  keeper committed;
--             hand target; side -1 / +1 the way he dives along y (0 a jump),
--             jump = true for a jump straight up (feet = true for a dive at
--             feet; chip = true for his dive or jump at a chip, plan 67)
--   "save"    { player, x, y, z, speed, out, back }   keeper parried it
--             (back = true: it came off the back of him, a ball coming out
--             from his own goal that he was not facing; never caught)
--   "catch"   { player, x, y, z, speed }        keeper holds it
--   "floored" { player, by, x, y, dir, area, backstop }  a keeper's dive at
--             feet (by) took a man (player) down where he stood (plan 65);
--             dir the way he lies (1..8), area = true inside that keeper's
--             penalty area, backstop = true when the keeper's body never
--             touched the man he went down at and he was floored anyway as
--             the dive was judged
--   "throw"   { player, x, y, z, dir, speed }   keeper released it along dir
--             (team match, fixture.keeper_throw_to_man: a throw to a man
--             also has to, his id; it leaves at the true angle to him and
--             dir is the nearest of the 8, the way the keeper faces)
--   "reset"   { reason = "goal" | "dead" | "debug" | "bounds", x, y }
--   PENALTIES (plan 66, both modes; match/sim/penalty.lua has the rules;
--   given by plan 65's foul through penalty.award, and forgotten by every
--   respawn, kick-off, ball given to a keeper and whistle):
--   "penalty" { goal, team (the side taking it), by, on (player ids: who
--             fouled, who was fouled and takes it), x, y (the penalty
--             spot) }   given: the ball is dead and every pad neutral for
--             config.penalty.pause_ticks; then it is set up (no event): the
--             ball on the spot at the taker's feet, the taker behind it
--             facing the goal, the keeper set on the middle of his line and
--             held there until the kick, everybody else outside the area
--             and the arc. A goal given before or on that tick stands
--             instead (no event).
--   The kick: the taker's two presses (a tap, soft and low along the
--             grass at his finish's pace; a hold, high and hard, at his
--             shot's pace, its middle config.penalty.high_share of the bar
--             up at the line), to the side of the goal his stick points as
--             it leaves (across the pitch: side -1 = -y, 0 = the middle, +1
--             = +y; config.penalty.side_share of the way to the post). No
--             aftertouch, no stray. Its "kick" event has style "finish" (the
--             tap) or "shot" (the hold), penalty = true and side. A person's
--             is never taken for him; a CPU taker's after
--             config.penalty.cpu_wait_ticks, his side and press drawn from
--             the PRNG.
--   "restart_taken" { kind = "penalty", team, player, x, y, forced,
--             style ("tap" | "hold"), side }   on the tick it is struck (in
--             the kick-about too; forced = true for a CPU taker's)
--   "penalty_guess" { player (the keeper), goal, guess, side (the kick's),
--             chance }   the same tick: the keeper's guess, -1 / 0 / +1 as
--             side, drawn from the PRNG with `chance` of it being the way of
--             the kick (one third, moved toward config.penalty.guess_most /
--             guess_least when his agility and the taker's shooting are at
--             least config.penalty.mismatch_from rating points apart). He
--             goes that way at once: a "dive" event with penalty = true and
--             guess (none when he stays standing for a low ball to the
--             middle). Right guess: his body is in the ball's way; wrong:
--             it goes in.
--   STATE adds state.penalty while one is given or being taken ({ stage
--   "given" | "set" | "taken", goal, team, by, on, ... }: penalty.lua);
--   absent otherwise, so an older snapshot has none.
--   New types may be added; ignore the ones you do not know.
--
-- FORMATION EDITOR  (plan 76; no match is made)
--   api.tactic({ formation = "4-4-2", moves = nil | { ... }, venue = nil,
--                steps = nil }) -> picture, or nil and a message
--   What a team match would play for a side with built-in formation
--   `formation` and moves `moves` (as sides[t].moves in TEAM MATCH), worked
--   out by the same arithmetic as the match (match/sim/segments.lua), in
--   metres on the pitch the match uses for `venue` (nil = "stadium"; a team
--   match takes a venue's ends, never its pitch size, so every venue gives
--   the same picture today) with the default config's segment knobs, for
--   the side attacking +x, then given back in the formation file's own
--   units as the team sees it: along 0 = its own goal line, 1 = the goal
--   it attacks; across -1 = its own right touchline, +1 = its own left.
--   `steps` (a whole number >= 1; nil = match/config/formations.lua
--   editor.steps) sets how many set positions lie along each way.
--   picture = {
--     formation, n (outfield players), venue,
--     pitch = { length, width } (m),
--     kickoff[i] = { along, across }   his kick-off spot (never moved)
--     ball = { def, mid = 0.5, att }    how far up the pitch (0..1) the ball
--                                       is taken to be in each phase (config
--                                       brain_a.phase_def, phase_att)
--     phases = { def = list, mid = list, att = list }, list[i] = {
--       home = { along, across }        his built-in anchor in that phase
--       at = { along, across }          where he stands with `moves`
--       move = { along, across } | nil  his move in that phase
--       spots = { { move = { along, across }, along, across }, ... }
--                                       every set position he may be given:
--                                       first his own spot (move { 0, 0 }),
--                                       then for each of the 8 ways (+along,
--                                       then round toward +across: axes and
--                                       diagonals, a diagonal's parts
--                                       0.7071067811865476) k / steps of a
--                                       whole move, k = 1..steps (17 spots
--                                       with steps 2). Given as his move,
--                                       a spot's move puts his `at` exactly
--                                       on it; one man's move never changes
--                                       another's.
--     } }
--   api.formations(n, true) lists the built-in names only (the formations
--   a tactic may be made from).
--   api.tactic_moves_ok(formation, moves) -> true, or false and a message:
--   whether a saved tactic can be played (a built-in formation; moves nil
--   or as sides[t].moves).
--
-- TEAM MATCH  (opts.mode = "fixture"; match/sim/fixture.lua has the rules)
--   api.new(overrides, { seed = 1, mode = "fixture",
--     sides = { { brain = "chase", formation = "4-4-2" },
--               { brain = "chase", formation = "4-3-3" } },
--     players = 4,                       -- outfield a side (optional)
--     humans = { { team = 1, player = 2 } } })
--   Two teams of N outfield players and a keeper. A formation is a name from
--   match/config/formations.lua (api.formations(n)); its digits add up to N,
--   so it sets N. It may be a person's own formation (formations.lua
--   custom, listed after the built-in names): a built-in one plus moves,
--   each man's phase anchors moved inside his segment (plan 74;
--   match/sim/fixture.lua SEGMENTS). A side may also carry its own moves
--   on a BUILT-IN formation (plan 76, a person's tactic from the formation
--   editor): sides[t] = { brain = "b", formation = "4-4-2", moves = {
--   [7] = { def = { -1, 0 }, att = { 1, 0 } } } }, keyed by a man's index
--   in the formation's list, each of def, mid, att (any of them) { along,
--   across }, each -1..1 (match/config/formations.lua SEGMENTS has their
--   sense; a person's own formation by name cannot take more moves: it is
--   refused). Moves that move nobody (an empty table, or every move
--   { 0, 0 }) count as none: the match is the plain formation's, bit for
--   bit. api.tactic_moves_ok(formation, moves) checks them without making
--   a match. A bad one (no such base, a man the
--   base has not, a move outside -1..1) is refused with a message like an
--   unknown name. A side without one gets the default shape for N (players,
--   or the other side's formation, or config fixture.players). Both sides
--   have the same N. A brain is a name from api.brains() ("none" when
--   omitted). humans: controller c (inputs[c] in m:step: the usual frame,
--   the kick-about's controls) drives one outfield player of its team, the
--   player'th at the start; every other player is driven by his team's
--   brain. The match moves a controller from player to player inside the
--   step (match/sim/fixture.lua SWITCHING): to the kick-off taker, his side's
--   throw-in or corner taker, a team-mate who gets the ball, the first man
--   to the ball (fixture.auto_switch; with fixture.switch_closer, the
--   default, only ever a man nearer the ball than the one he has, and
--   never off a man at the ball, fixture.switch_keep; without it, when
--   defending, a man goal side of the ball, kept until he is beaten:
--   fixture.switch_goal_side and switch_goal_side_ticks), and on Triangle without the ball to
--   the next nearest. state.control[c].player is who he drives now (a view
--   marks him). A frame may also carry `drive` = the id of an outfield
--   team-mate to take over (match/sim/control.lua). On every hand-over a
--   button already down counts as up until it is let go, except a kick
--   pressed while his side's pass was on its way: it counts for the
--   team-mate who gets that ball at his feet if it is still down or was
--   let go no more than fixture.press_keep_ticks before (control.lua, THE
--   REMEMBERED PRESS). The join-in knobs (M.JOIN_KEYS: fixture.auto_switch,
--   switch_*, press_keep_ticks) are in the config only of
--   a match with a human, so a CPU v CPU match's hashes do not depend on
--   them. Likewise the segment knobs (M.SEGMENT_KEYS: fixture.segment_edge, segment_room,
--   segment_use) are in the config only of a match with moves on a side (a
--   custom formation, or a side's own moves that move somebody).
--   STATE adds: players are the outfield players alternating between the
--   teams, then team 1's keeper, then team 2's; id = index, an outfield
--   player's slot = his id (his pad), and a keeper's too (plan 82 B). fixture { score = { team 1, team 2 },
--   pause (ticks of kick-off pause left), goal_timer, squads = { ids of each
--   team's outfield players }, keepers = { id, id }, home_x, home_y,
--   formations, brains, ... }, control (who drives whom), minds (brain
--   memory). Team 1 attacks goal 2 (+x) in the first half; at half-time the
--   teams change ends (state.teams[t].attacks / defends swap). Events add
--   "reset" reasons "kickoff" and "keeper" (the ball given to a keeper
--   behind his line), "throw_in" and "corner" (the ball put on the spot),
--   "free" (the plain free kick after a slide's foul, plan 77).
--   A "kick" the team match counts as a shot (heading for the goal his side
--   attacks no further than fixture.shot_margin outside a post, from no
--   further than fixture.shot_range out; match/sim/fixture.lua SHOTS) is
--   followed in the same step by a "shot" event { player, team }.
--   THE SOUGHT PASS (config section `pass`, team match only;
--   match/sim/seek.lua): a tap struck as a pass finds the outfield
--   team-mate in the funnel of the way the striker faces (pass.arc, within
--   pass.range of the ball), played to his feet (where his run takes him)
--   at the pace that would take it pass.run_on metres beyond him (no
--   firmer than pass.speed_max; plan 86); nobody there, it goes along his
--   facing at kick.pass_speed as in the kick-about (a team match has its
--   own default for it, match/config/fixture_defaults.lua: 26 m/s, the
--   kick-about's stays 21). Its "kick" event adds
--   to (the team-mate's id), sought = true, and speed is the pace it was
--   struck at. A sought pass has no aftertouch. A through ball's "kick"
--   event (Triangle: through = true, lofted = true for the high one,
--   speed) adds to as well (the team-mate it is for, 0 = nobody), and the
--   low one to a man px, py: the point in the space ahead of him it is
--   aimed at, which he runs for (match/sim/through.lua).
--   CARRYING PACE (config fixture.carry_pace, team match only;
--   match/sim/player.lua M.pace): a man with the ball at his feet runs at
--   that share of his full pace (0.88), for a human as for the CPU, from the
--   tick after he gets it until the tick after it leaves him. Everything
--   else about his running is as ever (it starts and turns at once).
--   A CHALLENGE (config section `take`, team match only; match/sim/take.lua):
--   an opponent whose body gets to a ball someone owns challenges for it,
--   decided by one draw from the match's seeded PRNG with the chance
--   take.win_chance (+ take.skill_spread times his attrs "defending" less
--   the owner's "dribbling"; everybody is equal for now). Won: he takes it
--   cleanly, a "touch" event of kind "take" { player (the taker), from (the
--   man who lost it), x, y, z, speed = 0 }, and the loser's "touch" of kind
--   "lose" with reason "take". Lost: the owner keeps it untouched and the
--   challenger is beaten for take.beaten_ticks (he may not challenge
--   anybody; state.fixture.beaten[id] = the tick he may again), a "beaten"
--   event { player (the challenger), carrier (the owner), x, y, z (the
--   ball) }.
--   THE PASS ON ITS WAY: state.fixture.pass_by (who struck the tap pass
--   or through ball on its way, 0 = none), pass_team, pass_to (the
--   team-mate it is for, 0 = into space), pass_aim, pass_x, pass_y (1 and
--   the point a low through ball was aimed at; 0 = none), pass_recv (1 =
--   a ball to its man's feet: with fixture.receive the game brings him to
--   it until he has it, match/sim/receive.lua) and pass_ticks,
--   until somebody
--   else touches it, it goes out or in, it all but stops
--   (fixture.pass_dead_speed) or after fixture.pass_wait_ticks. While his
--   side's pass is on its way a human's control stays on the man he
--   drives (the brain takes the man it is for to it) until that man has
--   it at his feet. With fixture.no_cut_out (plan 50, A PASS IS NEVER CUT
--   OUT in match/sim/fixture.lua) it is also a kick-off's or corner's tap,
--   the new throw-in's tap and Triangle throws and the keeper's throw to a
--   man, it lives until a man of its side has it, it is a loose ball (on
--   the grass slower than fixture.loose_speed), it comes back off a wall,
--   the woodwork or a net, it is out, in, held or dead, or
--   fixture.pass_max_ticks; and while it lives no outfield man of the
--   other side can take or strike it (it runs on through him, no event)
--   and brain a's men of that side do not go for it.
--   HIDE OPPOSITION (a debug flag, config fixture.hide_side: 0 = off, 1 or
--   2 = that side; match/sim/fixture.lua has the rules): that side's
--   outfield players are out of the match, their keeper plays on. Each of
--   them carries `out = true` in state.players (only while out: a view
--   draws nothing of him) and state.fixture.hide is that side (0 = none).
--   A man out is stood off the pitch and nothing in the match moves him,
--   touches him or counts him: his side's brain does not run. A kick-off
--   or throw-in that would be theirs is the other side's, their corner is
--   a goal kick, their keeper with nobody to throw to throws toward the
--   centre spot. Set it with api.new's overrides or m:set_tuning between
--   steps (it acts at once, and a replay that repeats the write at the
--   same tick repeats it); a side a human plays for is never taken out.
--   It is not tuning: m:tunables() leaves it out (match/config/tuning.lua
--   `debug`).
--   m:result() adds shots, on_target (goals, saves and catches) and saves.
--   THE CLOCK AND THE LINES (plan 33; config fixture.clock and
--   fixture.lines, both 1 by default; match/sim/fixture.lua and
--   match/sim/restart.lua have the rules). Two halves of fixture.half_ticks
--   (90 s of play: the clock holds while the ball is dead, out of play or
--   after a goal) shown as 45 football minutes, added time, half-time, full time;
--   the ball out over a line gives a throw-in, a corner or a goal kick.
--   m:clock() is what a scoreboard shows:
--     { on (false = no clock: the match never ends), phase ("first_half" |
--       "half_time" | "second_half" | "full_time"), half (1 | 2),
--       running (the clock is ticking: false before the half's kick-off
--       and while it is held, the ball dead), minute (football minutes played,
--       0..45 in the first half and 45..90 in the second, held at 45 / 90
--       in added time), second (0..59 of the football minute), stoppage (0,
--       or the minute of added time being played: show minute .. "+" ..
--       stoppage), added (football minutes of added time announced this
--       half, 0 until), announced (true once announced), ticks (ticks
--       played in this half), break_left (ticks of half-time left),
--       finished (full time) }
--   m:result().finished is true from full time on (the score then stands;
--   no extra time). Events:
--     "out"           { kind ("throw_in" | "corner" | "goal_kick"), team (the
--                     side that gets it), x, y (the spot) }
--     "restart_taken" { kind ("throw_in" | "corner" | "kick_off" |
--                     "penalty": PENALTIES above | "free"), team,
--                     player, x, y, forced (true when the match took it
--                     for a taker who waited fixture.restart_wait_ticks;
--                     a kick-off's taker fixture.kickoff_wait_ticks),
--                     style ("tap" | "hold") } (a kick-off's through
--                     ball, Triangle, counts as a "tap"; with the new
--                     throw-in, fixture.throw_in_new, a throw-in's style
--                     may also be "through" and the event has `to`, the
--                     team-mate the throw is for, 0 = nobody)
--     "added_time"    { minutes, half }   announced when a half reaches 45 / 90
--     "half_time"     { score = { team 1, team 2 } }
--     "full_time"     { score = { team 1, team 2 } }
--   While a throw-in, corner, kick-off or penalty (set up, PENALTIES above)
--   is pending, state.fixture.restart =
--   { kind ("throw_in" | "corner" | "kick_off" | "penalty" | "free_kick" |
--   "free"), team, taker (player id),
--   x, y (the spot), sx, sy (where he takes it from), dir, stage ("run": he
--   is on his way | "ready": he has it), ticks, press }, else nil. A
--   throw-in taker holds the ball over his head (ball.held_by = his id,
--   ball.z = fixture.throw_height); a corner or kick-off taker has it at
--   his feet (ball.owner). THE PLAIN FREE KICK (kind "free", plan 77) is a
--   corner on the spot of the foul: the taker (the fouled side's nearest
--   man on his feet) stands just behind the ball facing up the pitch, the
--   ball his at his feet, and takes it as a corner taker does.
--   THE KICK-OFF (match/sim/restart.lua) is held until it is kicked: from
--   the "reset" event (reasons "kickoff", "goal", "debug", "bounds") the
--   restart of kind "kick_off" is pending, stage "ready" at once; during
--   the pause (fixture.pause > 0) nobody moves; then the taker only turns
--   on the spot and kicks (tap, hold, or Triangle's through ball), or after
--   fixture.kickoff_wait_ticks the match turns him to the facing whose
--   sought tap finds the team-mate nearest the ball and taps it (nobody
--   found: the tap the way he faces); his team-mates
--   are kept in their own half, the other side in theirs and outside the
--   centre circle (geom.centre_circle_rx along, centre_circle_ry across),
--   and nobody of theirs can challenge for the ball. Its kick ends it (a
--   "restart_taken" event of kind "kick_off"). The clock holds until then
--   (a half's clock starts with the kick).
--
-- DETERMINISM
--   The same overrides, seed and sequence of input frames (and set_tuning
--   calls at the same ticks) always give the same state, bit for bit:
--   m:hash() values can be compared across machines, and m:snapshot() /
--   m:restore() give rollback. This holds on any Lua VM that does IEEE-754
--   double arithmetic one operation at a time, which is what the simulation
--   is restricted to (+ - * / and sqrt; see tools/check_sim_purity.sh).
--   REQUIREMENT ON THE HOST: the VM must not contract floating point. A
--   fused multiply-add computes a * b + c with one rounding instead of two,
--   and with LuaJIT only in the code it happens to compile, so results can
--   differ between two runs on one machine. With LuaJIT never pass -O+fma or
--   call jit.opt.start("+fma") (it is off by default); any native code doing
--   sim maths must be built with -ffp-contract=off.
--   Two checks to run on every new platform, VM or build flag, and between
--   two peers before an online match:
--     api.fp_strict()  true if this VM rounds a * b + c twice, in compiled
--                      code as well (it catches -O+fma)
--     api.canary()     plays a short fixed session and returns its hash,
--                      which must equal the value pinned in
--                      test/canary_spec.lua (it catches a VM or library that
--                      computes any operation differently)
-- ---------------------------------------------------------------------------

local defaults = require("match.config.defaults")
local fixture_defaults = require("match.config.fixture_defaults")
local formations = require("match.config.formations")
local venues = require("match.config.venues")
local tuning = require("match.config.tuning")
local util = require("match.sim.util")
local attrs = require("match.sim.attrs")
local trig = require("match.sim.trig")
local world = require("match.sim.world")
local control = require("match.sim.control")
local seek = require("match.sim.seek")
local through = require("match.sim.through")
local kick = require("match.sim.kick")
local fixture = require("match.sim.fixture")
local pitch = require("match.sim.pitch")
local segments = require("match.sim.segments")
local brains = require("match.sim.brains.registry")

local M = {}

--- Bumped when this contract changes in a way callers must adapt to.
--   2: api.new validates its overrides and returns nil plus a message on a
--      bad one; players' attrs hold overrides only (m:attr); config section
--      walls replaces sandbox.wall_*; kick_power, kick_cooldown, ball.rebound,
--      state.teams, state.mode, state.format; restore validates snapshots.
--   3: close control (plan 02). ball.owner and the players' ctl_* / turn_*
--      fields; "touch" events have the kinds gather, dribble, turn, lose,
--      release and deflect ("trap" is gone) and no longer carry `error`; the
--      config section dribble has an entirely new set of keys (the touch
--      zone, centring, touch error, trap and charge_speed_factor keys are
--      gone, so overrides naming them are refused); state format 3.
--   4: two kicks, no power. The kick button gives a PASS (released before
--      config.kick.hold_ticks) or a POWER kick (struck on the tick the hold
--      reaches hold_ticks, without waiting for the release), each always at
--      the same strength. Gone: the players' kick_charge, kick_power,
--      swing_power and swing_charge, ball.at_power, the pads' kick_last_ticks,
--      `power` and `charge` on the "kick" event and `power` on "miss", and
--      the config keys kick.tap_ticks, max_charge_ticks, power_curve,
--      speed_min, speed_max, loft_base and loft_power (overrides naming them
--      are refused). New: the players' kick_spent and swing_kind, ball.at_kind,
--      `kind` ("pass" | "power") on "kick" and "miss", and the config keys
--      kick.hold_ticks, pass_speed, pass_loft, power_speed and power_loft;
--      state format 4.
--   5: aftertouch is curl and lift only, built up by how long the stick is
--      held (see AFTERTOUCH above). Any sideways part of the stick adds curl
--      and any backward part adds lift, each at a steady rate up to a limit;
--      straight forward does nothing (no dip) and nothing fades over the
--      window. Gone: the config keys aftertouch.lift, aftertouch.dip and
--      aftertouch.curl (overrides naming them are refused). New: the config
--      keys aftertouch.lift_max and aftertouch.curl_max, and ball.at_lift and
--      ball.at_curl (what aftertouch has given the last kick so far).
--      aftertouch.diagonal_factor now defaults to 1 and tap_scale is the
--      share of the two limits a pass gets; state format 5.
--   6  Aftertouch kicks in at once. New config keys aftertouch.early_ticks
--      and aftertouch.early_share (the build is front-loaded) and
--      aftertouch.curl_turn (adding curl also turns the ball's line
--      directly); aftertouch.curl_max now defaults to 70. No change to the
--      state format (still 5).
--   7  Aimed lift: on a kick heading at the goal, stick back raises where
--      the ball crosses the goal line, up to just under the bar, and never
--      over it. New config keys aftertouch.shot_aim, shot_top and
--      shot_aim_margin, and ball.at_share (the share of the lift asked
--      for); state format 6.
--   8  Keeper parries come back out instead of ballooning up (plan 06). New
--      config keys keeper.parry_hand_share and keeper.parry_max_loft;
--      keeper.parry_restitution now defaults to 0.5 and kick.power_speed to
--      27 (the grass friction, pass speed and curl defaults changed in plan
--      05). No change to the state format (still 6).
--   9  A longer pitch (plan 08): pitch.length now defaults to 120 m (it was
--      105), so geom.half_length is 60 and the goal lines are at x = +-60.
--      sandbox.ball_spawn_x and player_spawn_x moved up with the +x goal
--      (to 37.5 and 29.5), so they are as far from it as before. The
--      goal is bigger: pitch.goal_width 11 m (was 7.32), bar_height 3.17 m
--      (was 2.44), goal_depth 1.9 m (was 2.0); the view draws exactly that
--      goal. Tuning
--      saved under version 8 is not carried over: a saved pitch length or
--      spawn point would undo the change, so saved values start fresh. No
--      change to the state format (still 6).
--      Plan 09 (defaults only, same VERSION; every key keeps its meaning):
--      the shot and curl were matched to the owner's second reference clip.
--      kick.power_speed 43 (was 27), kick.power_loft 0.13 (was 0.17),
--      aftertouch.curl_turn 0.48 (was 0.36), ball.curl_strength 0.002 (was
--      0.003). A saved overlay value set against an old default is dropped
--      by the tuning store, so the new defaults apply.
--  10  An even world, the perspective only in the markings (plan 10). The
--      view no longer squashes the pitch (camera.squash is gone): 1 m is the
--      same on screen across the pitch and along it. Instead the pitch is
--      laid out as plan 08 drew it: pitch.length 90 m (was 120; goal lines
--      at x = +-45), every marking distance along it 0.75 of real football
--      (penalty_area_depth 12.375, goal_area_depth 4.125, penalty_spot
--      8.25) and goal_depth 1.425 (was 1.9). New config key
--      pitch.oval_along (0.75): the centre circle, penalty arcs and corner
--      arcs are ovals, their radius along the pitch this share of the one
--      across (the *_radius keys are now the across radius). In state.geom
--      penalty_arc_radius, centre_circle_radius and corner_arc_radius are
--      replaced by centre_circle_rx / _ry, penalty_arc_rx / _ry and
--      corner_arc_rx / _ry. sandbox.ball_spawn_x 28.125 and player_spawn_x
--      22.125 keep them as far from the +x goal on screen as before. Saved
--      tuning from version 9 is not carried over. No change to the state
--      format (still 6).
--      Speeds now mean even metres too (defaults only; every key keeps its
--      meaning): player.top_speed 12.7 (was 8; the reference clip's run)
--      and player.decel 63.5 (was 40, still 0.2 s to a stop); the shot
--      re-fitted to the clip in its even metres: kick.power_speed 32 (was
--      43), kick.power_loft 0.17 (was 0.13), aftertouch.curl_turn 0.63 (was
--      0.48; its overlay range is now 0..1). The pass, the grass and the
--      dribble knobs are unchanged: close control measures the same at
--      12.7 m/s as at 8 (see _plans/10-even-world-flat-markings.md).
--      Plan 12 (defaults only, same VERSION; every key keeps its meaning):
--      curl is an arc from the spin, not a turn of the line.
--      ball.curl_strength 0.009 (was 0.002), aftertouch.curl_turn 0.12 (was
--      0.63). dribble.sticky ships as 1 for now (was 0). A saved overlay
--      value set against an old default is dropped by the tuning store.
--      Plan 13 (a rule, same VERSION, no new key or state): the kick button
--      locks the run, see THE PRESS LOCKS THE RUN above. The same inputs
--      give a different match from before it.
--      ball.curl_strength 0.016 (owner's tweak, 22 Nov 2026).
--  11: he stands and watches his shot (plan 14). New config key
--      kick.watch_ticks (24; 0 = off): the tick a POWER kick is struck the
--      kicker stops dead where he is and for that many ticks player.move
--      ignores its direction (no step, no turn), so the stick only bends
--      the ball. A pass does not stop him. New player field watch_ticks;
--      state format 7.
--  12  Wall ends (plan 15). New config section ends (kind_1, kind_2,
--      wall_height, wall_restitution, wall_friction, wall_spin_loss,
--      rail_restitution, rail_friction, rail_spin_loss, goal_keep): either end can be a
--      wall with the goal painted on it or a railing with the goal posts in
--      it (see WALL ENDS). New geom fields end_wall_height and
--      goals[i].kind / stop; "wall" events from an end carry goal and part.
--      With both kinds 0 (the default) play is unchanged. Named venues in
--      match/config/venues.lua: a venue is only a pitch (its size and what
--      stands at each end) and a backdrop; it never changes how the ball or
--      the players behave. No change to the state format (still 7).
--      Plan 18 (a default and two rules, same VERSION, no new key or
--      state): the ball is bigger, ball.radius 0.175 m (was 0.11), sized to
--      the owner's sprite reference; what is drawn is what collides. With
--      it: a loose ball jammed between a player's body and a post, the
--      netting, an end wall or a railing is trapped at his feet instead of
--      bouncing back through him (dribble.lua, TRAPPED); and a keeper's
--      parry that is turned down from too steep is turned back out of his
--      goal first if its line runs on into it (keeper.lua, parry). The same
--      inputs give a different match from before. A saved overlay value of
--      ball.radius set against the old default is dropped by the tuning
--      store.
--      Plans 19 to 30 (the owner's shooting work, same VERSION): how high
--      a kick goes is decided by where he stands, not by the stick, and
--      aftertouch is curl only (see HOW A KICK IS STRUCK and AFTERTOUCH).
--      Gone: the config keys kick.power_loft, aftertouch.lift_max,
--      shot_aim, shot_top and shot_aim_margin (overrides naming them are
--      refused), and ball.at_lift and at_share. New: the config keys
--      kick.shot_zone, punt_min_pitch, punt_loft, punt_lift, shot_top,
--      shot_climb_ticks, shot_climb_min_ticks, shot_jump, shot_hang_ticks,
--      shot_drop_ticks, shot_hold_ticks, shot_free_rise, finish_range,
--      finish_speed and finish_loft, and ball.lift_decay; the ball's lift
--      and flight plan (ball.lift, fly_n, fly_h, fly_up, fly_jump,
--      fly_hang, fly_sink); geom.shot_zone; `style` on the "kick" event.
--      A finish stops the kicker for kick.watch_ticks as a power kick does.
--      Defaults: plan 21's reference baseline (ball.gravity 25, air_drag
--      0.005, bounce_restitution 0.65, kick.power_speed 33); the shot and
--      curl trials of 22 Nov 2026 (ball.spin_decay and spin_decay_ground
--      8, curl_strength 0.05, bounce_friction 1.0, bounce_stop_speed 1.3;
--      aftertouch.window_ticks 8, curl_max 86); the size trial
--      (ball.radius 0.27, with the players' and the keeper's bodies, the
--      kick reach and close control scaled to it); and the sandbox spawn
--      (ball 25.5, -4; player 24.96, -4: the ball at his feet at the start
--      and after a debug reset, so a reset step also has his "gather").
--      No change to the state format (still 7), although ball fields were
--      added and removed. The same inputs give a different match from
--      before.
--      Plan 31 (same VERSION, so saved panel values are kept; a saved
--      value for a key that is gone is dropped). Gone, with nothing about
--      play changed at the defaults: aftertouch.early_ticks and
--      early_share (curl builds at one steady rate); kick.shot_hang_ticks
--      and shot_drop_ticks with ball.fly_sink (the one fixed shot shape
--      that kick.shot_hold_ticks 0 gave: shot_hold_ticks is now at least
--      1); kick.shot_margin and shot_range, sandbox.save_confirm_ticks and
--      shot_timeout_ticks, the "kick" event's `shot`, and shots, on_target
--      and saves from m:result() and state.stats (with state.sandbox's
--      shot, shot_saved and shot_ticks); attrs.spread and the attributes
--      pace, shot_power, keeper_reach and keeper_reaction (only control is
--      left). Changed: a player facing a wall he is right up against holds
--      the ball at his feet, never behind him.
--      The team match (plan 32, rung 1; additive, same VERSION: the
--      sandbox contract, its config, its state and its hashes are
--      unchanged, and the saved-tuning file name follows VERSION). api.new
--      takes opts.mode = "fixture" with opts.sides, opts.players and
--      opts.humans (see TEAM MATCH); its config is the defaults plus the
--      sections of match/config/fixture_defaults.lua (fixture, perceive,
--      and one per brain), which only a team match has and accepts.
--      m:step(inputs, probe) hands an optional probe table to the brains;
--      m:set_brain(team, name) swaps a side's brain between steps;
--      m:result() has `score` in a team match; api.brains() and
--      api.formations(n) list what may be chosen. No change to the state
--      format (still 7); the team mode carries its own layout version
--      (match/sim/fixture.lua FORMAT) and adds state.percept, the shared
--      facts its brains read (match/sim/perceive.lua; rung 2a).
--      Plan 33 (team match only, additive, same VERSION): the clock, halves,
--      added time, full time and the ball out of play (throw-ins, corners,
--      goal kicks); m:clock(), m:result().finished, the events "out",
--      "restart_taken", "added_time", "half_time" and "full_time", and the
--      fixture config keys of THE CLOCK AND THE LINES. The team mode's own
--      layout version (match/sim/fixture.lua FORMAT) is 3.
--      The team match on top of plan 31 (team match only, same VERSION):
--      it decides for itself which kicks are shots (config
--      fixture.shot_margin and shot_range, the rule the "kick" event's
--      `shot` carried; a "shot" event) and its m:result() keeps shots,
--      on_target and saves. The high through ball flies its plan's climb
--      and then falls under gravity like any ball (through.high_sink is
--      gone); perception reads its flight from a table of two real
--      flights (match/sim/perceive.lua FORMAT 8).
--      The sought pass (team match only, additive, same VERSION): a tap
--      finds a man (config section `pass`), the "kick" event's to and
--      sought, the pass on its way (state.fixture.pass_*, config
--      fixture.pass_wait_ticks and pass_dead_speed); the team mode's layout
--      version (match/sim/fixture.lua FORMAT) is 4, perception's
--      (match/sim/perceive.lua FORMAT) 9.
--      Switching when defending and the remembered press (team match with
--      a human only, same VERSION): rule 6 picks a goal-side man when the
--      other side has the ball, and a kick pressed during his side's pass
--      counts for the man who gets it (config fixture.switch_goal_side,
--      switch_goal_side_ticks and press_keep_ticks, all in JOIN_KEYS).
--      state.control[c] has kb, mem and mem_up, which its check asks for:
--      a snapshot of a match with a human from before is refused. The team
--      mode's layout version stays 4, so a CPU v CPU match (no controllers)
--      keeps every hash.
--      Never straight back (team match only, same VERSION): brain a never
--      plays the ball to the team-mate who gave it to him; perception keeps
--      who that is (state.percept gv and gl: match/sim/perceive.lua FORMAT
--      10; brain a VERSION 10). The sandbox is untouched.
--      A challenge can fail (team match only, same VERSION): config
--      take.win_chance, beaten_ticks and skill_spread, attrs.default
--      defending and dribbling in the team match's config, the "beaten"
--      event, state.fixture.beaten (match/sim/fixture.lua FORMAT 5). The
--      sandbox is untouched.
--      Hide opposition (team match only, additive, same VERSION): the
--      debug flag fixture.hide_side (match/config/tuning.lua `debug`: not
--      in m:tunables()), state.fixture.hide and a player's `out`
--      (match/sim/fixture.lua FORMAT 7). With the flag off a match plays
--      exactly as before; its hash differs only because the config, which
--      is hashed, has the new key. The sandbox is untouched.
--      The press strike (team match with a human only, additive, same
--      VERSION): config kick.press_strike (match/config/fixture_defaults
--      .lua; left out of a CPU v CPU match's config like M.JOIN_KEYS, so
--      every CPU v CPU hash is unchanged). At 1 a person's kick leaves the
--      foot on the press and may grow into the power kick at
--      kick.hold_ticks (match/sim/kick.lua THE PRESS STRIKE); at 0 a match
--      plays exactly as before. The "kick" event may carry press, open,
--      grown or settled. Since 25 Nov 2026 it covers a person's kick-offs,
--      corners and throw-ins (match/sim/restart.lua) and Triangle's through
--      ball (match/sim/through.lua) too, and the team match's pass is
--      firmer (pass.arrive_speed 27, pass.speed_max 42), which changes
--      every team-match hash, CPU v CPU included.
--      state.control[c] has ps, ps_dir, ps_fx, ps_fy, ps_hx, ps_hy, ps_bx,
--      ps_by, ps_n, ps_rs, tps, tps_q, tps_dir, tps_fx and tps_fy, which
--      its check asks for: a snapshot
--      of a match with a human from before is refused (the team mode's
--      layout version is unchanged, as for the remembered press).
--      Plan 32 (a default and three rules, same VERSION, no new key or
--      state): pitch.post_radius defaults to 0.18 (was 0.06), so the posts
--      and the bar are three times as thick, outward and upward (the mouth
--      is unchanged; geom.post_y and geom.top are 0.12 further out). The
--      line to cross no longer follows the post: goals[i].plane is
--      half_length + pitch.line_width / 2 (the same 45.06 at the
--      defaults), so the back of the frame now stands behind it and a ball
--      in the net can touch it ("post" events may follow a "goal"). A
--      player's body is kept off the whole thickness of a net goal's
--      posts, and a carried ball clear of a railing's posts. The same
--      inputs give a different match from before.
--      Plan 33 (same VERSION, so saved panel values are kept): the frame
--      of a net goal bends where a post meets the bar (a quarter circle of
--      the tube round the mouth's top corner: the mouth is unchanged, the
--      outside corner is round); the netting hangs from the posts' outer
--      faces (new geom.net_y = post_y + post_radius); pitch.goal_depth
--      defaults to 2.3 (was 1.425). New config keys kick.bar_shot (0),
--      kick.bar_in_top and kick.bar_out_top: with bar_shot 1 or 2 a shot
--      struck toward the goal line flies at one of those heights instead
--      of kick.shot_top, so that it hits the bar. A "post" event's part is
--      "post" or "bar" by which half of a bend was hit. The same inputs
--      give a different match from before.
--      Plan 34 (same VERSION): pitch.goal_depth defaults to 1.5 (2.3 was
--      too deep), ball.net_restitution to 0 (was 0.08) and
--      ball.net_friction to 0.85 (was 0.6): a ball that meets the net
--      stops there and falls at its foot. The same inputs give a
--      different match from before.
--      Plan 36 (same VERSION), from the owner's drawing of the goal:
--      pitch.goal_depth defaults to 0.9 (and may be as little as three
--      ball radii, was four); the netting hangs from the middle of the
--      posts again (geom.net_y = post_y); two solid poles stand behind
--      each net goal (new config keys pitch.pole_out, pole_radius,
--      pole_back_1/2, pole_height_1/2; new geom.pole_y, pole_radius and
--      goals[i].pole_d, pole_x, pole_h; new "pole" event). The same
--      inputs give a different match from before.
--      Plan 37 (same VERSION): a ball going in off the underside of the
--      bar keeps its pace and is driven into the grass just over the
--      line (new config keys ball.bar_in_pace, 0 = off, and
--      ball.bar_in_land). The same inputs give a different match from
--      before when a ball goes in off the bar.
--      Plan 38 (same VERSION): a ball that meets the back or a side of
--      a net rides up it (new config key ball.net_lift, 0 = off). The
--      same inputs give a different match from before when a ball
--      meets a net.
--      Plan 39 (same VERSION): the input frame has a debug field
--      "ends" (swap ends). Frames without it play as before.
--      The low through ball into space (25 Nov 2026, same VERSION, team
--      match only): Triangle's low ball is aimed into the space ahead of
--      the man it is for, at a pace that varies (new config keys
--      through.lead_min, lead_max, lead_step, speed_min, speed_max,
--      safe_ticks, safe_most_ticks, w_lines, w_goal, w_safe and
--      perceive.through_every_lines), and he runs for that point
--      (state.fixture.pass_aim, pass_x, pass_y: the team mode's layout
--      version 9; state.percept layout 11). Every team-match hash changes;
--      the kick-about is unchanged.
--      The right man, and no rutting (plan 45 C, 25 Nov 2026, same
--      VERSION, team match only, no new state): config fixture.pass_through
--      (outfield bodies pass through each other: match/sim/contact.lua),
--      and the join-in knobs fixture.switch_closer and switch_keep
--      (JOIN_KEYS: control only moves to a nearer man and stays on a man
--      at the ball, match/sim/fixture.lua SWITCHING rule 6; brain a leaves
--      a ball a person's man is at to him). Each at 0 plays as before.
--      Every team-match hash changes; the kick-about is unchanged.
--      On the pitch and onside (plan 46 A and B, 25 Nov 2026, same
--      VERSION, team match only): config fixture.keep_in (a CPU man off
--      the ball is never run over a line: match/sim/control.lua KEEP IN),
--      brain_a.edge, onside, onside_gap, run_gap and offside_stray
--      (match/sim/brains/a/keep.lua); state.percept gains off and offm
--      (the offside line: layout 12); brain a VERSION 17 (its memory
--      gains ro). With fixture.keep_in 0, brain_a.edge -1 and
--      brain_a.onside 0 every man moves as before, but every team-match
--      hash changes; the kick-about is unchanged.
--      The ball never hits a man (plan 47, 25 Nov 2026, same VERSION,
--      team match only, no new state): config fixture.no_deflect (a free
--      ball that meets an outfield body below his height is his; a man
--      who may not play it is not there for it; no "deflect" event:
--      match/sim/dribble.lua THE BALL NEVER HITS A MAN). A "gather" event
--      may carry body = true. At 0 it plays as before, but every
--      team-match hash changes (the config is hashed); the kick-about is
--      unchanged.
--      The short pass goes to the man (plan 47, 25 Nov 2026, same VERSION,
--      team match only): config pass.lead (a ball to a man is aimed at
--      where he is, not ahead on his run: match/sim/seek.lua),
--      pass.arc_wide (the tap's wide look when its funnel is empty),
--      fixture.receive and receive_line (the man it is for is the game's
--      until he has it: match/sim/receive.lua); state.fixture gains
--      pass_recv (layout 10); brain a VERSION 18. With pass.lead 1,
--      pass.arc_wide 0 and fixture.receive 0 every man and ball moves as
--      before, but every team-match hash changes; the kick-about is
--      unchanged.
--      A pass is never cut out (plan 50, 25 Nov 2026, same VERSION, team
--      match only, no new state: the fixture layout stays 10 and the
--      percept's 12): config fixture.no_cut_out, loose_speed and
--      pass_max_ticks (match/sim/fixture.lua A PASS IS NEVER CUT OUT,
--      match/sim/dribble.lua, kick.lua; perception judges a pass by THE
--      ARRIVAL, match/sim/perceive.lua); brain a VERSION 21. With
--      fixture.no_cut_out 0 every man and ball moves as before, but every
--      team-match hash changes (the config is hashed); the kick-about is
--      unchanged.
--      The man on the way to goal (26 Nov 2026, team match only, a
--      person's controller only, no new state): config fixture.switch_route
--      and fixture.switch_min_defend_ticks (match/sim/fixture.lua SWITCHING
--      rule 6). Every team-match hash changes; the kick-about is unchanged.
--      Their man gets it first (26 Nov 2026, team match only, a person's
--      controller only, no new state): config fixture.switch_their_first
--      (match/sim/fixture.lua nearer_man); kick.press_aim now 0.
--      64. The keeper dives (plan 64, 28 Nov 2026, same VERSION; the
--      kick-about and the team match). His dive is a thrown body: a wait
--      (keeper.spring_ticks), then his body's middle flies under
--      keeper.gravity at a take-off worked out to put his hands on the ball
--      (keeper.lean_share), only to his left or right; over
--      his head in line with him is a jump straight up; he lands, slides
--      (keeper.slide_decel) and gets up. His three ratings, attrs agility,
--      speed and handling (attrs.default.agility, speed, handling, passing:
--      4/9, a 5 of 10), set keeper.react_ticks_1/_10, getup_ticks_1/_10
--      (with getup_min_ticks), leap_speed_1/_10, feet_speed_1/_10,
--      hold_sure_1/_10 and hold_never_1/_10. Catch or parry is a seeded
--      chance (one rng.float, only when the odds are strictly between 0 and
--      1; keeper.hold_stretch_cut, hold_stretch_full), one rule for both
--      modes. Gone (overrides naming them are refused): keeper.reaction_ticks,
--      move_speed, dive_speed, dive_reach, jump_reach, fall_speed,
--      recover_ticks, recover_min_ticks, shuffle_fraction, catch_speed,
--      catch_reach, and the team match's keeper.full_stretch,
--      stretch_catch_speed and catch_speed. New keeper.loose_reach (was
--      catch_reach, read only by match/sim/race.lua). New keeper fields
--      (see players above) and the "dive" event's side and jump; new
--      keeper.can_reach. State format 10, then 11 with the solid body
--      below (a snapshot from before is
--      refused). Every hash changes. After review (same day): the swing
--      limit no longer limits his reach (keeper.swing_speed now caps how
--      hard a part of him meets the ball, for the odds and the parry);
--      keeper.can_reach flies his dive and asks for any part of his body;
--      his hands planted on the grass flatten his body instead of being
--      pulled in; he aims his push-off at the end of his crouch on his
--      latest read (same side, same flight ticks); with no time to leave the
--      grass he stays on his feet; a ball in line just over his best jump's
--      hands is still jumped for; keeper.leap_speed_1/_10 3.2/6.0.
--      One solid body (the owner, 28 Nov 2026, same VERSION): he never
--      stretches or shrinks. His body is one fixed length (stand_height less
--      its two end caps) standing, in the air and on the grass; his whole
--      body is thrown and turns about its middle, so his feet leave where
--      they stood; a far ball is met by his hands' end, a near one nearer
--      his middle (keeper.lean_share), a low one lying level; he gets up
--      about his feet over keeper.rise_ticks (new). Gone: keeper.stretch,
--      keeper.crouch_drop, and the fields k_hf, k_hh, k_h0, k_hc, k_ha.
--      keeper.leap_speed_1/_10 5.9/8.5 (his middle now travels the whole
--      way: the same share of shots saved as before), slide_decel 30. State
--      format 11. Every hash with a dive in it changes.
--      From the owner's shot notes (28 Nov 2026, same VERSION): a ball
--      going wide that passes him inside keeper.wide_margin (new, 3.5 m) of
--      a post is dived for like a shot on target (0 = off); he flies for
--      keeper.dive_ticks (new, 12) from the grass to the ball, waiting on
--      his feet until then, instead of taking the softest leap (99 = that).
--      What he reaches is unchanged; hashes with a dive in them change.
--      The keeper comes out (28 Nov 2026, same VERSION): while an
--      opponent has the ball at his feet inside the close-finish zone
--      (config.kick.finish_range x config.keeper.rush_zone) the keeper
--      runs out (keeper.rush_speed_1, _10) to get beside him and dives
--      sideways at his feet (keeper.smother_ticks); a ball still at an
--      opponent's feet when the keeper meets it is always held. New keeper
--      field k_feet; the "dive" event may carry feet = true. rush_zone 0 =
--      no coming out.
--      65. The keeper takes the man (plan 65, 28 Nov 2026, same VERSION and
--      state format; the kick-about and the team match). At his dive at
--      feet he marks the man with the ball and locks his run (player
--      run_lock): the man's stick (or brain) no longer turns, stops or
--      moves him, he may still strike the ball and is not stopped to watch
--      it, and Triangle does not switch away from him. Every opponent the
--      keeper's body touches in that dive is floored for
--      config.keeper.floor_ticks (new, 75; 0 = nobody, and no lock): he
--      lies still, off his pad, with no kick, no close control, no body
--      and no pass to him, and loses the ball. The marked man always goes
--      down: untouched, he is floored as the dive is judged ("floored"
--      event backstop). Judged when the keeper's slide has stopped: no
--      touch of the ball, the first man floored inside his penalty area,
--      and no goal first: penalty.award (match/sim/penalty.lua, plan 66).
--      New "floored" event; new player fields floored, floor_dir, run_lock
--      and keeper fields k_take, k_got, k_foul, k_man, all absent when not
--      in use, so a snapshot from before restores and plays (world.check
--      takes them as optional). Every hash changes (the config is hashed);
--      play differs only where a keeper dives at feet.
--      The best keeper and the player's ratings (28 Nov 2026, same
--      VERSION): keeper.react_ticks_10 2 (was 8), leap_speed_10 12 (was
--      8.5), and keeper.spin_read is now keeper.spin_read_1/_10 (0.1 and 1:
--      how much of the curl he reads is his agility; a 5 reads the old
--      0.5). An outfield player has three ratings, attrs pace, shooting and
--      curl (attrs.default.*, 0..1, a 5 = 4/9): shares of player.top_speed
--      (player.pace_1/_10), of the power kick's and the finish's speed
--      (kick.shooting_1/_10) and of aftertouch.curl_max (aftertouch.curl_1/
--      _10), exactly 1 at a 5 (match/sim/attrs.lua share), so a match whose
--      players are all 5s plays as before.
--      A 10 is the base, and curl is not a rating (28 Nov 2026, same
--      VERSION): player.top_speed (14.605), kick.power_speed (39.6) and
--      kick.finish_speed (36) are now what a player rated 10 has, and
--      player.pace_1 / pace_5 and kick.shooting_1 / shooting_5 the shares of them
--      a 1 and a 5 have (match/sim/attrs.lua of_top; pace_10 and shooting_10
--      are gone). Every rating runs and strikes as it did. attrs curl and
--      aftertouch.curl_1 / _10 are gone: every player has
--      aftertouch.curl_max, now 64.5 with curl_turn 0.09 (what a 3 had).
--      attrs control is gone (dribbling and passing do what it did).
--      No timer on a person's dead ball (28 Nov 2026): with
--      fixture.restart_yours rule 19 never takes a person's throw-in,
--      corner or kick-off, and with fixture.keeper_yours his keeper waits
--      for his press (the keys fixture.restart_yours_ticks and
--      keeper_yours_ticks are gone).
--      The box is clear at a goal kick (plan 63, 28 Nov 2026, team match
--      only, no new state): config fixture.goal_kick_clear (match/sim/
--      control.lua THE BOX IS CLEAR AT A GOAL KICK): both sides, so a CPU v
--      CPU match with a goal kick in it plays differently from there.
--      66. Penalties (plan 66, 28 Nov 2026, same VERSION, both modes; see
--      PENALTIES under EVENTS): new config section `penalty`
--      (pause_ticks, cpu_wait_ticks, side_share, high_share,
--      mismatch_from, guess_most, guess_least), new events "penalty" and
--      "penalty_guess", "restart_taken" of kind "penalty" (in the
--      kick-about too), new optional state.penalty and the team match's
--      restart kind "penalty". No state format change: a snapshot from
--      before has no penalty and restores (world.check); with its own
--      config it lacks the new section, so m:restore refuses it as
--      incomplete unless today's config is put over it (as a kept shot
--      is). Every hash changes (the config is hashed); nothing plays
--      differently until a penalty is given.
--      67. The chip (plan 67, 28 Nov 2026, same VERSION and state format,
--      both modes, a person's pad only; see HOW A KICK IS STRUCK, "chip"):
--      new config keys kick.chip_ticks (8; 0 = no chip), chip_top, chip_drop,
--      chip_even, chip_point, chip_least, chip_most; new "chip" event; a
--      "kick" event may have style "chip"; a keeper's "dive" event may have
--      chip = true. New optional state, absent when not in use (world.check
--      takes it, so a snapshot from before restores and plays; with its own
--      config it lacks the new keys and m:restore refuses it as incomplete
--      unless today's config is put over it, as a kept shot is): the ball's
--      chip_by, chip_t, chip_s, chip_k (match/sim/chip.lua) and a keeper's
--      k_owe. With it plan 65's judging waits: a dive at feet that floored
--      a man inside the area without getting the ball gives the penalty
--      only once that man's own kick is no longer on its way (it goes in:
--      the goal stands, no penalty; the keeper gets it: none; touched by
--      anybody else, stopped, out or back off the frame or a wall: the
--      penalty, on that tick; keeper.after_ball, world step 7). Every hash
--      changes (the config is hashed); nothing plays differently until a
--      person double taps in the finish zone, or a dive at feet is judged
--      with the floored man's kick still going.
--      Round 2 (28 Nov 2026, same VERSION and state format): a person's tap
--      finish now waits config.kick.chip_ticks (now 12) after the release
--      for the second tap, and the chip is struck from his feet along his
--      facing on that press (the round 1 turning of the flying finish into
--      the chip is gone); the chip flies a flight plan: new config keys
--      kick.chip_climb_ticks (14) and kick.chip_jump (1), chip_top now 4.5,
--      chip_drop now 2.0; kick.finish_range now 11.0 (was 8.25; the
--      keeper's rush zone is a share of it and moves with it). New
--      optional player field chip_wait (world.check takes it). The ball's
--      chip_s no longer has stage 1 (the finish's window); a snapshot that
--      has it is tidied away on its first step. The "kick" event of a
--      chip no longer has grown = true. Every person's tap finish now
--      leaves chip_ticks after the release (0: as he lets go, as before).
--      Goal kicks off the ground; corners and kick-offs at his feet (plan
--      62, 28 Nov 2026, team match only, no new state): config
--      fixture.goal_kick_ground, fixture.goal_kick_across (match/sim/
--      fixture.lua give_to_keeper, keeper.lua THE GOAL KICK IS OFF THE
--      GROUND, seek.from_spot): both sides' goal kicks, so a CPU v CPU
--      match with a goal kick in it plays differently from there (with
--      the key 0, exactly as before). With fixture.restart_yours a
--      person's corner and kick-off no longer leave on the press
--      (match/sim/kick.lua hold_feet). The kick-about is unchanged.
--      Throw-ins are yours, and the keeper's through ball (plan 61, 28
--      Nov 2026, team match only, a person's controller only, no new
--      state): config fixture.restart_yours
--      (match/sim/restart.lua THE THROW-IN IS YOURS); Triangle while his
--      keeper has the ball is through.from_hands (controller kp_cmd 3; the
--      "throw" event has punt, through, lofted and to). A CPU v CPU match
--      plays exactly as before; the kick-about is unchanged.
--      The keeper's ball is yours (plan 60, 27 Nov 2026, team match
--      only, a person's controller only): config fixture.keeper_yours,
--      keeper.throw_yours_speed (match/sim/
--      control.lua THE KEEPER'S BALL IS YOURS, keeper.lua, keeper_throw.to,
--      kick.punt_from_hands). New state on every controller: kp, kp_dir,
--      kp_n, kp_up, kp_cmd, kp_ticks, kp_set (a snapshot without them is
--      refused). A keeper's "throw" event may have punt = true (kicked out
--      of his hands). A CPU v CPU match plays exactly as before (its hash
--      is new only for the config's new keys); the kick-about is
--      unchanged.
--      Held kicks are struck from his feet (plan 59, 27 Nov 2026, team
--      match only, a person's buttons only, no new state): config
--      through.from_feet (match/sim/through.lua: Triangle's high ball) and
--      kick.hold_from_feet (match/sim/kick.lua: the long kick and the
--      shot; a press is the pass at once only while he faces a team-mate).
--      hold_from_feet 2 (plan 73, 29 Nov 2026, the default): nothing leaves
--      on the press at all, so a hold is never a pass.
--      A CPU v CPU match's hashes are unchanged; the kick-about is
--      unchanged.
--      The ball runs on (plan 57) and men keep their direction (plan 58),
--      27 Nov 2026, team match only: config fixture.out_wait_ticks (new
--      state.fixture.out_wait, out_kind, out_team, out_x, out_y, out_gi: a
--      snapshot without them is refused) and fixture.steady (no new
--      state). Every team-match hash changes; the kick-about is unchanged.
--      The shot is struck from his feet (plan 56, 27 Nov 2026, team match
--      only, a person's press only, no new state): config
--      kick.shot_from_feet (match/sim/kick.lua), and kick.press_aim 1 now
--      makes the press the tap pass that stays the pass. Every team-match
--      hash changes; the kick-about is unchanged.
--      Eleven a side only (plan 55, 27 Nov 2026, team match only): the
--      small-sided formations are gone from match/config/formations.lua and
--      config fixture.players is 10; a team match started through the view
--      controller is played on the full pitch in any venue (it takes the
--      venue's ends, not its pitch size). No change to the simulation.
--      A person's own formation (plan 74, 29 Nov 2026, team match only,
--      same VERSION and state format): match/config/formations.lua
--      `custom`, a built-in formation plus moves, each man's phase anchors
--      moved a share of the way to the edge of his segment (his patch of
--      the pitch round the built-in anchors; match/sim/cells.lua); listed
--      by api.formations after the built-in names. The moves travel in
--      sides[t].moves and the mode keeps them as state.fixture.moves
--      (absent when no side has any: world.check takes a state without
--      it) and writes the moved anchors into phase_x, phase_y. Config
--      fixture.segment_edge and segment_use (M.SEGMENT_KEYS), in the config
--      only of a match with a custom formation. A match of built-in
--      formations is unchanged, hashes and all; the kick-about is
--      unchanged.
--      A side's own moves and the formation editor (plan 76, 29 Nov 2026,
--      same VERSION and state format): sides[t].moves on a built-in
--      formation (moves that move nobody are none); api.tactic and
--      api.tactic_moves_ok (FORMATION EDITOR). The per-phase arithmetic
--      of the moves is match/sim/segments.lua, shared by the match and
--      the editor; every hash is unchanged.
--      Through balls and showing for the ball (plan 78, 30 Nov 2026, team
--      match only, same VERSION and state format, no new memory): the low
--      through ball is for the man a tap pass the same way would find
--      (match/sim/funnel.lua, shared with seek.lua; through.low_target)
--      and is weighted for him to run onto, with cut-backs when he has no
--      room ahead (config through.speed_min 12, arrive_min, chase_max,
--      take_over, cut_room, cut_min, cut_max, w_run, w_lead, w_chase,
--      w_back; lead_min, lead_max, lead_step, w_lines, w_goal changed); the
--      high ball's height goes with its length, one even arc
--      (through.high_per_m, high_low, high_step, high_top the highest;
--      through.high_top_of; perception keeps one table a height in the
--      module, not in the percept) and it is for whoever he faces
--      (through.high_forward -1). Every team-match hash changes; the
--      kick-about is unchanged.
--      After a goal everybody runs back (plan 79 item 5, 30 Nov 2026, team
--      match only, same VERSION and state formats): every outfield man runs
--      to his kick-off place from the goal (player.start_return; optional
--      player fields back_x, back_y, cel_at, cel_end, only while he runs
--      back, so an older snapshot still restores), the scorer with a
--      celebration picked from the goal's tick and his id, his team-mates
--      the cheer, staggered; the keepers walk back to their set positions;
--      the kick-off waits for them all (config fixture.celebrate_spread_ticks
--      45, celebrate_ticks 90, goal_back_near 1.0; goal_reset_ticks and
--      celebrate_max_ticks as before). player.celebrating says who
--      celebrates on a tick (the view's anim.lua mirrors it). Every
--      team-match hash changes from the first goal; the kick-about is
--      unchanged.
--      A shot never hits your own men (plan 79 item 8, 30 Nov 2026, team
--      match only; same state formats: state.fixture.shot_by, the man
--      whose shot is on its way, absent in an older snapshot): from the strike of
--      a shot at goal (dribble.through_shot; the line is dribble.aimed, the
--      one the match counts shots by) until anybody else, the woodwork, a
--      net or a wall has touched it, it is out, in or held, or it has
--      slowed to a loose ball, no outfield man of the shooter's side is
--      there for it unless his kick swing is open (dribble.lua A SHOT RUNS
--      THROUGH HIS OWN SIDE); perception gives that side the ball only
--      where it is loose. Config fixture.shot_through 1 (0 = as before).
--      Every team-match hash changes; the kick-about is unchanged.
--      The lofted through ball (plan 79 stream T, 30 Nov 2026, team match
--      only, same VERSION and state format, no new memory): it never
--      comes down nearer than through.high_min (now also a man nearer
--      than it, when nobody is further on, and a ball for nobody cut off
--      at a line: moved out to high_min along its way; through.lua
--      M.high_target, M.high_point). THE CROSS (config through.cross,
--      cross_margin, cross_arc, cross_back, cross_off_line, cross_meet,
--      cross_per_m, cross_low, cross_top): in the final third it looks
--      first for a man in their box and whips it in on its own flatter
--      flight to meet him at head height (M.high_kind, M.in_box,
--      M.final_third, M.meet_of, M.high_keys; M.high_flight, M.landing,
--      M.high_top_of, M.high_tops, M.high_top_at take a `cross` / `meet`
--      argument; M.aim_high returns `cross` ninth; the "kick" event has
--      cross = true and, for a man, px, py: the point he runs for);
--      perception keeps the cross's tables beside the high ball's, in the
--      module. Every team-match hash changes; the kick-about is
--      unchanged.
--      The keeper's overnight list (plan 79 stream K, 30 Nov 2026, same
--      VERSION and state format; match/sim/keeper.lua): NOT EVERY BALL IS
--      A SHOT, a keeper's k_shot (absent = a shot; 1 struck as a shot, 0
--      not; world.check takes a state without it); the wide_margin zone
--      is for shots, and a ball that is not a shot is dived at only while
--      it heads for the frame and none of the men attacking his goal could
--      meet it first. BEATEN, HE STILL GOES: a ball he reads as going in
--      that gets past him before he went (behind his plane, or in the net
--      while he was still reacting) gets a late short dive toward its side
--      once his reaction is over (a "dive" event with late = true); new
--      keeper state k_beat, k_beat_y, k_beat_z (absent when not). THE
--      CHIP ONLY IN A REAL ONE-ON-ONE (match/sim/chip.lua M.chance): config
--      kick.chip_near (4) and chip_far (8), the chance of fooling him scaled
--      by how near the keeper is to the chipper (one draw per chip, as
--      ever). THE SHARP THROW (team match, match/sim/keeper_throw.lua):
--      config keeper.throw_sharp_range (30, fixture_defaults.lua; 0 =
--      none): a person's tap, and the computer's keeper when it is good
--      for the man, bowls the ball along the grass to the feet of a man in
--      that range at the sought pass's pace (keeper_throw.to and pick
--      return a sixth value, true for it). Every hash changes in both
--      modes.
--      Switching sooner (plan 79 stream S item 2, 30 Nov 2026, team match
--      with a person only, same VERSION): config fixture.switch_at_pass,
--      switch_hold_ticks and switch_tri_best (join-in knobs, M.JOIN_KEYS;
--      match/sim/fixture.lua SWITCHING: ON THE RECEIVER AT THE PASS, THE
--      HOLD AFTER A SWITCH, THE BEST PLACED MAN; match/sim/control.lua).
--      state.control[c] gains rv and rv_dir (absent in a snapshot from
--      before: none, which control.check takes); a hand-over may be of the
--      new kind control.PASS (5). With the three keys 0 a person's match
--      plays as before; a CPU v CPU match's config and hashes are
--      unchanged.
--      The best placed man (plan 80, 1 Dec 2026, team match with a person
--      only, same VERSION): config fixture.switch_tri (0: Triangle without
--      the ball does nothing), switch_best, switch_behind_ticks,
--      switch_better_ticks, switch_closing_ticks, switch_sure_ticks, switch_new_ticks (join-in knobs,
--      M.JOIN_KEYS; match/sim/fixture.lua SWITCHING rule 6 THE BEST PLACED
--      MAN); perceive.placed, perceive.closing and perceive.person_goes
--      (read from the percept, nothing stored; brain a's A PERSON TAKES
--      HIM TO IT, brains/a/brain.lua and press.lua). state.control[c]
--      gains sp (absent in a snapshot from before: 0, which control.check
--      takes), and cand, cand_n (absent: 0). A CPU v CPU match's config
--      and hashes are unchanged.
--      He keeps his defender (12 Dec 2026, team match with a person only,
--      no new state): config fixture.switch_new_sure_ticks (a join-in
--      knob); with switch_best the wait between two switches is
--      fixture.switch_min_defend_ticks while the other side has the ball,
--      and a free ball their man gets to first is their pass to him
--      (fixture.switch_their_first; perceive.placed). A CPU v CPU match's
--      config and hashes are unchanged.
--      Not on the receiver until he has it (1 Dec 2026, team match with a
--      person only): config fixture.switch_at_pass is 0 again (plan 79's
--      ON THE RECEIVER AT THE PASS is off: after any pass to a man he
--      stays on the passer until the man has it, or, the pass missed, the
--      best placed man). No new state. A CPU v CPU match is unchanged.
--      Somebody always goes (plan 79 stream S item 6, 30 Nov 2026, team
--      match only, same VERSION, no new state or memory; brain a VERSION
--      unchanged): config brain_a.free_ball and person_close_ticks
--      (match/sim/brains/a/brain.lua SOMEBODY ALWAYS GOES): a pass of
--      theirs into space no longer keeps our first man back, a first man
--      who cannot move yet is replaced by the soonest who can, and a
--      person's man is the first man at a loose ball only when he is at it
--      and about as soon as the soonest CPU team-mate. Every team-match
--      hash changes (the config is hashed); with free_ball 0 every man and
--      ball moves as before. The kick-about is unchanged.
--      The computer heads, volleys and crosses (plan 81, 1 Dec 2026, team
--      match only, same VERSION; brain a VERSION 29, its memory gains
--      `air`, so a snapshot saved with 28 is refused): config
--      fixture.cpu_heads (1: a press on a brain's pad while the ball is in
--      the air is a header or a volley through head.begin, exactly as a
--      person's: match/sim/kick.lua `heads`), brain_a.head_* (brains/a/
--      head.lua FIRST TIME: when a CPU man presses, and which way),
--      brain_a.cross_ready, cross_step_ticks, cross_wide, cross_reach,
--      cross_short (brains/a/cross.lua THE CROSS, JUDGED IN THE AIR; run.lua
--      ATTACK THE BOX). head.path and head.ask let a brain ask what a press
--      would be (they change nothing); race.bodies counts a man in a header
--      as not able to run until he is up (player.head_left), what the
--      brains know. A person's press is unchanged. With cpu_heads 0 and
--      cross_ready 0 a CPU man's press is never a header and the cross is
--      judged as before, but every team-match hash changes (the config is
--      hashed, and a person's dive is now known to the brains); the
--      kick-about is unchanged.
--      A keeper out of his area only runs back (plan 82 C, 1 Dec 2026, both
--      modes, same VERSION and state format): config keeper.out_run_speed
--      (12.7 m/s; 0 = his feet speed). On his feet outside his penalty area
--      without the ball he reads, dives, claims and handles nothing and
--      runs to his place; a ball meeting him there comes off his body
--      (a "touch" deflect event, no draw). Every hash changes (the config
--      is hashed); play differs only while a keeper is out of his area.
--      The pass back to the keeper (plan 82 B, 1 Dec 2026, team match only;
--      world.FORMAT 12, so an older snapshot is refused; brain a VERSION
--      unchanged): config pass.keeper (1: a tap, or a header or volley
--      played as a pass, finds the passer's own keeper when no outfield
--      team-mate is in its funnel: funnel.pick's `keeper`), brain_a.
--      back_keeper, keeper.feet_free_ticks, keeper.feet_press_ticks. A ball
--      a team-mate kicked to him is not his to handle (state.fixture.
--      no_hands, no_hands_by; absent = none: match/sim/back_pass.lua):
--      meanwhile he is moved and plays it as an outfield man (world steps 4
--      and 5) through his own pad, so a keeper has a pad in the team match
--      (slot = his id; state.pads has 2n + 2), filled by control.lua: a
--      person's (control.assign takes a keeper with such a ball at his
--      feet; state.control[c].player may be a keeper), THE MAN IT IS FOR,
--      or match/sim/keeper_feet.lua's (keeper fields k_fp, k_fd, k_ft,
--      absent when not). Every team-match hash changes; the kick-about is
--      unchanged.
--      My men wait for me (plan 82 A, 1 Dec 2026, team match with a person
--      only, same VERSION, brain a VERSION unchanged): kick.waits says
--      whether a man of a person's side is the computer's now; his press
--      plays no ball (kick.step: a slide or nothing; head.begin: only a
--      clearance met in his own box, config fixture.mates_clear, a join-in
--      knob, struck as a clearance; it returns a second value, true when a
--      header was refused), and with the ball at his feet his frame is
--      neutral (control.lua). SWITCHING rule 4 (fixture.lua) comes before
--      the heading and sliding guards and no longer needs auto_switch.
--      A header's optional p.head.mu (absent: 0). A CPU v CPU match's
--      config and hashes are unchanged.
--      A cross is harder to meet (plan 83, 1 Dec 2026, same VERSION, same
--      world.FORMAT, brain a VERSION unchanged): THE CONNECTION WINDOW,
--      head.window (one number for every header and volley, a person's and
--      the computer's; the knob a difficulty level will move), now 7 (was
--      14), read as ONE MOMENT (head.lua): a press more than that many
--      ticks before the last press that still gets him to where the ball
--      comes nearest him is early (he goes and misses); from then until it
--      has gone past him every press meets it, whatever way is still on;
--      the launch looks out to head.M.ahead, so its reach does not shrink.
--      A ball taken out of the air on his body is headed at once only
--      within the window of taking it: optional player field up_t (the
--      tick, set by dribble.lua; absent = never, so an older snapshot
--      restores). head.who: with nobody to meet it, the team-mate who would
--      go for it and miss nearest it now goes (before: nothing). New config
--      through.cross_pace (1.15; 1 = as before): the cross flies its arc
--      that many times as quickly, up and down (through.pace_of, quick;
--      ball.fly_dn, fly_drop as its descent), and through.cross_fastest
--      (36 m/s; 0 = no limit): a cross that would be struck quicker goes
--      higher (through.high_top_of, pace_for, air_for); cross_top 9
--      (was 5). Perception's cross tables follow both. The config is
--      hashed, so every hash changes; a snapshot from before lacks the new
--      keys and is refused as incomplete.
--      The lofted through ball flies low (plan 84, 1 Dec 2026, team match,
--      same VERSION, same world.FORMAT, brain a VERSION unchanged): its top
--      is through.high_low (now 2.75, was 3) at through.high_min and
--      through.high_per_m (now 0.02 a metre beyond it; was 0.2 x the whole
--      length) more, raised while it would be struck quicker than the new
--      through.high_fastest (39 m/s); through.high_step 0.25 (was 0.5).
--      Optional fixture field pass_thru (1 low through ball, 2 lofted, 0
--      anything else; absent = 0). A lofted through ball on its way flies
--      on through any body but its man's above dribble.gather_height
--      (dribble.lua). The computer's men never head or volley a through
--      ball on its way (kick.lua heads; brains/a/head.lua); a person's man
--      may head or volley either side's as before. Every team-match hash
--      changes; a snapshot from before lacks high_fastest and is refused
--      as incomplete.
--      A header goes the way pushed (plan 85, 1 Dec 2026, same VERSION, same
--      world.FORMAT; brain a VERSION 30, its memory gains hw, so a snapshot
--      saved with 29 is refused): a header or volley leaves the way the
--      stick is at the contact (let go: the way pushed at the press), and
--      every movement to meet it is along the way pushed at the press; he
--      meets only a ball within the new head.reach_side (0.75 m) of that
--      line (head.lua M.reach; M.zones returns it as the zone's width).
--      Gone: head.aim_ticks, aim_wait, aim_flick, dive_side, dive_full,
--      head.in_zone, head.late, and begin's `late`. Every hash changes; a
--      snapshot from before carries the old head keys and lacks reach_side
--      and is refused as incomplete.
--      A short pass comes to him at pace, and he does not stand waiting
--      (plan 86, 1 Dec 2026, team match only, same VERSION, same
--      world.FORMAT, no new state, brain a VERSION unchanged): config
--      pass.run_on (27 m, on the panel) replaces pass.arrive_speed and
--      pass.speed_min (both gone): a ball to a man's feet is struck to
--      come to rest run_on metres beyond him (seek.pace, seek.arrive_at;
--      through.lua's surest ball and keeper_throw's sharp throw read the
--      same); pass.speed_max 36 (was 34). The man it is for comes to meet
--      a ball that will reach him (receive.lua) until it is
--      fixture.receive_meet_ticks (10; -1 = he waits, as before) from him,
--      unless that puts one of theirs on him sooner than staying and within
--      fixture.receive_safe_ticks (6). Every team-match hash changes; a
--      snapshot from before lacks run_on and is refused as incomplete.
--      Crosses are mixed, by chance (plan 87, 2 Dec 2026, team match only,
--      same VERSION, same world.FORMAT, no new state, brain a VERSION
--      unchanged): THE DELIVERY (through.lua): every cross to a man,
--      a person's or the computer's, is rolled once as it is struck (one
--      rng.float from the match's PRNG, through.delivery; AGENTS.md section
--      2): ON HIM as before, IN FRONT (config through.cross_front_share;
--      down through cross_meet through.cross_front_by metres goal side of
--      where he will be, along his nearest of the 8 ways toward goal; he is
--      run to his own point) or LOW (through.cross_low_share; to where he
--      will be, down through through.cross_low_meet). M.high_point and
--      M.aim_high take a seventh / sixth argument `deliver` and return the
--      man's point after the rest; a `cross` argument may be through.LOW
--      (M.meet_of); new M.ON_HIM, M.IN_FRONT, M.LOW, M.delivery,
--      M.front_by. The "kick" event of a cross to a man gains deliver.
--      Previews, perception and the brains still judge the cross ON HIM
--      and draw nothing. With both shares 0 no draw is made and every man
--      and ball moves as before; the config is hashed, so every
--      team-match hash changes, and a snapshot from before lacks the new
--      keys and is refused as incomplete.
--      The computer meets a cross every way a person can (plan 89, 2 Dec
--      2026, team match only, same VERSION, same world.FORMAT, no new match
--      state; brain a VERSION 31, a snapshot saved with 30 is refused):
--      config brain_a.head_cross (1; 0 = as before) and
--      brain_a.head_cross_early (1 tick) (match/sim/brains/a/head.lua OUR
--      CROSS TO HIM). On a side no person plays for, the man our cross is
--      for goes to his own point and, with a way at goal on, presses pushed
--      toward goal timed as a person who times it well, whatever kind the
--      sim makes of it. A side a person plays for moves exactly as before.
--      Every team-match hash changes.
--      The ball closer to his feet, and he steps round it (plan 91, 3 Dec
--      2026, every mode, same VERSION, same world.FORMAT, no new state):
--      config dribble.carry_distance 0.3 (was 0.54) and the new
--      dribble.pivot (1: on a turn from standing, with dribble.sticky 1, the
--      ball stays where it lies and the man is moved behind it for his new
--      facing; 2: on every turn; 0: as before), sandbox.player_spawn_x 25.2
--      (was 24.96; the playground's -3.3, was -3.54). Every hash changes,
--      the kick-about's too.
--      In off the bar, now and then (plan 99, 5 Dec 2026, every mode, same
--      VERSION, same world.FORMAT): new config keys kick.bar_chance (0.1;
--      0 = never) and kick.bar_min_shooting (6). A held shot struck toward
--      the goal line at a goal with a net, by a shooter of that rating or
--      better, makes one more draw at its strike; when it comes up the
--      ball carries the new optional field ball.bar_wait (1, else absent)
--      until the kicker's stick is done with it, and is then raised to
--      kick.bar_in_top only if, flown ahead by itself, it scores both as it
--      is and raised (match/sim/kick.lua). A match with such a shot is a
--      different match from before; one without is the same.
--      The low through ball takes its man up the pitch (plan 88, 2 Dec
--      2026, team match only, same VERSION, same world.FORMAT, no new
--      state; brain a VERSION 32, a snapshot saved with 31 is refused):
--      through.aim_for (and with it M.aim, perception's through lines,
--      brain a's through ball and the throw-in's) plays straight up the
--      pitch from its man first, whatever way he runs, the other forward
--      ways only when none is on, the cut-backs after them; a point no ball
--      can beat him to is struck as hard as it goes and played when he has
--      it no more than the new through.late_ticks (8) after he gets there;
--      a forward point whose line would pass within the new through.past
--      (2 m) of him is moved across until it passes that far from him;
--      the last resort runs him straight up the pitch and never gives
--      their keeper the ball first. through.take_over is gone. The search
--      makes no closures; new M.STRIKE_LEAD (for the view's lines, which
--      ask M.aim as the strike does). Brain a: a pass of ours on its way
--      (fixture.pass_by) is never our shot on its way, whatever the
--      brain's intent for its striker. Every team-match hash changes; a
--      snapshot from before carries take_over and lacks late_ticks and
--      past and is refused as incomplete.
--      Three-phase formations (plan 54, 27 Nov 2026, team match only):
--      a home in match/config/formations.lua may carry three anchors (def,
--      mid, att); they travel in sides[t].homes and the mode works them out
--      as state.fixture.phase_x[k][id], phase_y[k][id] (k = 1 def, 2 mid,
--      3 att) and phased[team]; config brain_a.phases, phase_def, phase_att
--      (match/sim/brains/a/shape.lua THREE PHASES); brain a VERSION 26 (a
--      snapshot saved with 25 is refused). The 11-a-side formations have
--      them; with phases 0 every man and ball moves as before. Every
--      team-match hash changes; the kick-about is unchanged.
--      One shape (plan 53, 26 Nov 2026, team match only, no new state):
--      config brain_a.one_shape, play_stretch, play_lift, shape_lean
--      (match/sim/brains/a/shape.lua ONE SHAPE); brain a VERSION 25 (a
--      snapshot saved with 24 is refused). With one_shape 0 every man and
--      ball moves as before, but every team-match hash changes (the config
--      is hashed); the kick-about is unchanged.
--      The open ball goes to its man at once (26 Nov 2026, team match
--      only, a person's press only, no new state): config kick.press_aim
--      and kick.press_aim_wide (match/sim/kick.lua); pass.arrive_speed and
--      pass.speed_max back to 22 and 34. Every team-match hash changes; the
--      kick-about is unchanged.
--      The high ball is a long ball forward (26 Nov 2026, team match
--      only, no new state): config through.high_min and
--      through.high_forward (match/sim/through.lua M.high_target,
--      M.high_point); brain a VERSION 24. Every team-match hash changes;
--      the kick-about is unchanged.
--      At his feet it is his (26 Nov 2026, team match only, no new state):
--      config fixture.ball_through_men (0: a pass on its way is gathered by
--      a man of the other side whose feet it comes to; 1: plan 50 as first
--      built, it runs through him) and fixture.pass_stride_ticks
--      (match/sim/dribble.lua, race.lua sk -2, perceive.lua); brain a
--      VERSION 22. Every team-match hash changes; the kick-about is
--      unchanged.
--      The computer faces it first (plan 52, 26 Nov 2026, team match only,
--      no new match state: the fixture layout and the percept stay as they
--      were; the new memory is the brain's own, state.minds): config
--      brain_a.face_first, face_ticks, face_through, no_turn_back,
--      turn_back_ticks, free_first_turn, hopeful, hopeful_ticks (match/sim/brains/a/face.lua,
--      hopeful.lua, pass.lua, through.lua, brain.lua); brain a VERSION 23
--      (a snapshot saved with 22 is refused). With face_first 0,
--      no_turn_back 0 and hopeful 0 every man and ball moves as before, but
--      every team-match hash changes (the config is hashed); the kick-about
--      is unchanged.
-- Plan 40 (a spike, branch net-bulge): the net is soft from inside the
-- goal. state.ball gains net_goal, net_panel, net_held, net_back, net_a,
-- net_b, net_depth, net_vel, net_peak (the dent the ball makes in a net;
-- match/sim/ball.lua), and config ball gains net_give, net_give_speed,
-- net_give_max, net_return, net_wobble, net_wobble_hz, net_release_keep.
-- A ball in a net now goes on past the panel and is brought back, so
-- snapshots and hashes differ from before. The version number is left alone
-- until the spike is accepted.
M.VERSION = 12

local Match = {}
Match.__index = Match

local floor = math.floor
local huge = math.huge

----------------------------------------------------------------------------
-- Tunables
----------------------------------------------------------------------------

-- Sections in the order an overlay should list them; any others follow in
-- alphabetical order.
local SECTION_ORDER = { "pitch", "ball", "walls", "ends", "player", "dribble", "kick", "head", "aftertouch", "keeper", "penalty", "sandbox", "attrs", "sim" }

local function set_of(list)
	local set = {}
	for _, path in ipairs(list or {}) do
		set[path] = true
	end
	return set
end

-- The schema a team match's config is checked against: the defaults plus
-- the team match's own sections. The sandbox's schema stays the defaults.
local team_defaults = util.deep_merge(defaults, fixture_defaults)

--- The join-in knobs (fixture section, plan 32 rung 3: which player a human
-- drives; match/sim/fixture.lua SWITCHING). They are only part of the config
-- of a team match with a human in it, so a CPU v CPU match's config, and
-- with it every one of its hashes, is what it was before they existed.
M.JOIN_KEYS = { "auto_switch", "switch_min_ticks", "switch_margin_ticks", "switch_hand_ticks", "switch_chain_ticks", "switch_goal_side",
	"switch_goal_side_ticks", "press_keep_ticks", "switch_closer", "switch_keep", "switch_at_pass", "switch_hold_ticks", "switch_tri_best",
	"switch_tri", "switch_best", "switch_behind_ticks", "switch_better_ticks", "switch_closing_ticks", "switch_sure_ticks", "switch_new_ticks", "switch_new_sure_ticks", "mates_clear" }

-- The schema of a team match nobody plays in: the team schema without them.
local team_cpu_defaults = util.deep_copy(team_defaults)
for i = 1, #M.JOIN_KEYS do
	team_cpu_defaults.fixture[M.JOIN_KEYS[i]] = nil
end
-- kick.press_strike only ever changes a person's kick (match/sim/kick.lua
-- THE PRESS STRIKE), so it is a join-in knob too: not in a CPU v CPU
-- match's config, whose hashes it leaves as they were
team_cpu_defaults.kick.press_strike = nil
-- (it has the ratings, match/sim/ratings.lua, since this repo's MENU sets
-- them for a match the computer plays alone too: the two sides' only, there
-- being nobody for attrs.you)

--- The segment knobs (fixture section, plan 74: how a person's own
-- formation moves a man inside his segment; match/sim/fixture.lua
-- SEGMENTS). They are only part of the config of a team match with a
-- custom formation in it, so a match of built-in formations, and every one
-- of its hashes, is what it was before they existed.
M.SEGMENT_KEYS = { "segment_edge", "segment_room", "segment_use" }

-- A copy of a team schema without the segment knobs.
local function unsegmented(schema)
	local out = util.deep_copy(schema)
	for i = 1, #M.SEGMENT_KEYS do
		out.fixture[M.SEGMENT_KEYS[i]] = nil
	end
	return out
end
local team_plain_defaults = unsegmented(team_defaults)
local team_cpu_plain_defaults = unsegmented(team_cpu_defaults)

local TEAM_MODE = "fixture"

-- The schema of a match of this mode; a team match's depends on whether a
-- human plays (humans = how many controllers) and whether a side has a
-- custom formation (moved = true or false); humans and moved nil = the
-- full team schema, what overrides are checked against.
local function schema_of(mode, humans, moved)
	if mode == TEAM_MODE then
		if moved == false then
			if humans == 0 then
				return team_cpu_plain_defaults
			end
			return team_plain_defaults
		end
		if humans == 0 then
			return team_cpu_defaults
		end
		return team_defaults
	end
	return defaults
end

-- Whether a team match state has a side with a custom formation's moves
-- (state.fixture.moves); nil for any other state.
local function moved_in(state)
	if type(state) == "table" and state.mode == TEAM_MODE then
		return type(state.fixture) == "table" and state.fixture.moves ~= nil
	end
	return nil
end

-- How many controllers a team match state has (0 for any other state).
local function humans_in(state)
	if type(state) == "table" and type(state.control) == "table" then
		return #state.control
	end
	return 0
end

local LOCKED = set_of(tuning.locked)
local WHOLE = set_of(tuning.whole)
local UNIT = set_of(tuning.unit)
local RANGES = tuning.ranges or {}
local CREATE = tuning.create or {}
local DEBUG = tuning.debug or {}

local function is_finite(v)
	return type(v) == "number" and v == v and v ~= huge and v ~= -huge
end

-- The power of ten at or just below v (v > 0).
local function decade(v)
	local scale = 1
	while scale * 10 <= v do
		scale = scale * 10
	end
	while scale > v do
		scale = scale / 10
	end
	return scale
end

-- Largest of 1, 2, 5 times a power of ten that is not above v (v > 0).
local function nice_floor(v)
	local scale = decade(v)
	if 5 * scale <= v then
		return 5 * scale
	elseif 2 * scale <= v then
		return 2 * scale
	end
	return scale
end

-- Smallest of 1, 2, 5 times a power of ten that is not below v (v > 0).
local function nice_ceil(v)
	local scale = decade(v)
	if scale >= v then
		return scale
	elseif 2 * scale >= v then
		return 2 * scale
	elseif 5 * scale >= v then
		return 5 * scale
	end
	return 10 * scale
end

local function is_whole(path)
	return WHOLE[path] == true or DEBUG[path] ~= nil or path:sub(-6) == "_ticks"
end

-- Range of a tunable: declared in match/config/tuning.lua, or guessed from
-- the default. Returns min, max, step, whole.
local function range_of(path, default)
	local whole = is_whole(path)
	local declared = RANGES[path]
	if declared then
		return declared[1], declared[2], declared[3], whole
	end
	local flag = DEBUG[path]
	if flag then
		return flag[1], flag[2], 1, true -- a debug flag (whole)
	end
	if UNIT[path] then
		return 0, 1, 0.01, false
	end
	local mag = default
	if mag < 0 then
		mag = -mag
	end
	local top
	if mag == 0 then
		top = whole and 60 or 1
	else
		top = nice_ceil(mag * 4)
	end
	if whole then
		if top < 10 then
			top = 10
		end
		return 0, top, 1, true
	end
	local lo = 0
	if default < 0 then
		lo = -top
	end
	return lo, top, nice_floor(top / 200), false
end

-- THE rule for a config number, shared by api.new (overrides) and
-- set_tuning: nil if `value` may be stored at `path`, else why not.
-- `default` is the shipped default at that path; creating = true allows the
-- locked values that may be chosen when a match is created.
local function refuse(path, value, default, creating)
	if not is_finite(value) then
		return "not a finite number"
	end
	if LOCKED[path] then
		local allowed = creating and CREATE[path]
		if allowed then
			if value ~= floor(value) then
				return "must be a whole number: " .. path
			end
			if value < allowed[1] or value > allowed[2] then
				return "out of range " .. allowed[1] .. " .. " .. allowed[2] .. ": " .. path
			end
			return nil
		end
		if creating and value == default then
			return nil
		end
		return "locked: " .. path
	end
	local lo, hi, _, whole = range_of(path, default)
	if whole and value ~= floor(value) then
		return "must be a whole number: " .. path
	end
	if value < lo or value > hi then
		return "out of range " .. lo .. " .. " .. hi .. ": " .. path
	end
	return nil
end

-- Split "a.b.c" into { "a", "b", "c" }; nil if it is not a dotted path.
local function split(path)
	if type(path) ~= "string" then
		return nil
	end
	local parts = {}
	for part in path:gmatch("[^.]+") do
		parts[#parts + 1] = part
	end
	if #parts < 2 or table.concat(parts, ".") ~= path then
		return nil
	end
	return parts
end

-- The table holding the last key of `parts`, and that key.
local function locate(root, parts)
	local t = root
	for i = 1, #parts - 1 do
		t = t[parts[i]]
		if type(t) ~= "table" then
			return nil
		end
	end
	return t, parts[#parts]
end

local function lookup(root, parts)
	local t, key = locate(root, parts)
	if t == nil then
		return nil
	end
	return t[key]
end

-- Describe every numeric value under `value` (a config table), depth first,
-- keys in sorted order.
local function collect(out, section, path, value, base)
	if type(value) == "table" then
		local keys = util.sorted_keys(value)
		for i = 1, #keys do
			local k = keys[i]
			if type(k) == "string" then
				collect(out, section, path .. "." .. k, value[k], type(base) == "table" and base[k] or nil)
			end
		end
	elseif type(value) == "number" and not LOCKED[path] and DEBUG[path] == nil then
		local default = base
		if not is_finite(default) then
			default = value
		end
		local lo, hi, step, whole = range_of(path, default)
		out[#out + 1] = {
			path = path,
			section = section,
			value = value,
			default = default,
			min = lo,
			max = hi,
			step = step,
			whole = whole,
		}
	end
end

----------------------------------------------------------------------------
-- Construction
----------------------------------------------------------------------------

-- Walk an overrides table against the shipped defaults (the schema),
-- appending one message per problem to `errors`.
local function check_table(over, base, prefix, errors)
	if getmetatable(over) ~= nil then
		errors[#errors + 1] = (prefix or "overrides") .. ": must be a plain table (it has a metatable)"
		return
	end
	local keys = {}
	for k in pairs(over) do
		if type(k) ~= "string" then
			errors[#errors + 1] = (prefix or "overrides") .. ": keys must be strings"
			return
		end
		keys[#keys + 1] = k
	end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local path = prefix and (prefix .. "." .. k) or k
		local v, d = over[k], base[k]
		if d == nil then
			errors[#errors + 1] = "unknown key: " .. path
		elseif type(d) == "table" then
			if type(v) ~= "table" then
				errors[#errors + 1] = "must be a table: " .. path
			else
				check_table(v, d, path, errors)
			end
		elseif type(v) ~= "number" then
			errors[#errors + 1] = "not a finite number: " .. path
		else
			local why = refuse(path, v, d, true)
			if why == "not a finite number" then
				why = why .. ": " .. path
			end
			if why then
				errors[#errors + 1] = why
			end
		end
	end
end

-- True when cfg has every key of the shipped defaults with the right type
-- and only finite numbers (a config the simulation can run on).
local function config_complete(cfg, base)
	if type(cfg) ~= "table" then
		return false
	end
	local keys = util.sorted_keys(base)
	for i = 1, #keys do
		local k = keys[i]
		local d, v = base[k], cfg[k]
		if type(d) == "table" then
			if not config_complete(v, d) then
				return false
			end
		elseif not is_finite(v) then
			return false
		end
	end
	return true
end

--- A deep copy of the default config (match/config/defaults.lua).
function M.defaults()
	return util.deep_copy(defaults)
end

--- Check a config overrides table without creating a match. Returns true,
-- or false and an array of messages, one per problem. The rules are those of
-- api.new; mode (optional) is the match mode it is meant for ("fixture"
-- also accepts the team match's own sections).
function M.check_overrides(overrides, mode)
	if overrides == nil then
		return true
	end
	if type(overrides) ~= "table" then
		return false, { "overrides must be a table" }
	end
	local errors = {}
	check_table(overrides, schema_of(mode), nil, errors)
	if #errors > 0 then
		return false, errors
	end
	return true
end

--- Names of the brains a team match side may have, in a fixed order.
function M.brains()
	local out = {}
	for i = 1, #brains.NAMES do
		out[i] = brains.NAMES[i]
	end
	return out
end

local MOVE_PHASES = { def = true, mid = true, att = true }

-- Why the moves of custom formation `name` (on `base`, a list of homes) are
-- not usable, or nil when they are: keyed by a man's index in the base,
-- each { def, mid, att } (any of them) a pair of finite numbers in -1..1,
-- and every home of the base has its three phases (moves are made to them).
local function bad_moves(name, moves, base)
	if type(moves) ~= "table" then
		return "formation " .. name .. ": moves must be a table"
	end
	for i = 1, #base do
		local h = base[i]
		if type(h.def) ~= "table" or type(h.mid) ~= "table" or type(h.att) ~= "table" then
			return "formation " .. name .. ": its base has no three phases to move"
		end
	end
	local keys = util.sorted_keys(moves)
	for i = 1, #keys do
		local k = keys[i]
		if not is_finite(k) or k ~= floor(k) or k < 1 or k > #base then
			return "formation " .. name .. ": a move for man " .. tostring(k) .. " (the base has " .. #base .. ")"
		end
		local m = moves[k]
		if type(m) ~= "table" then
			return "formation " .. name .. ": the move of man " .. k .. " must be a table"
		end
		local phases = util.sorted_keys(m)
		for j = 1, #phases do
			local ph = phases[j]
			local v = m[ph]
			if not MOVE_PHASES[ph] then
				return "formation " .. name .. ": man " .. k .. " has a move in no phase (" .. tostring(ph) .. "; def, mid or att)"
			end
			if type(v) ~= "table" or not is_finite(v[1]) or not is_finite(v[2]) or v[1] < -1 or v[1] > 1 or v[2] < -1 or v[2] > 1 then
				return "formation " .. name .. ": man " .. k .. "'s " .. ph .. " move must be { along, across }, each -1..1"
			end
		end
	end
	return nil
end

-- The homes of formation `name`, how many outfield players it is for, and
-- (a custom formation: match/config/formations.lua SEGMENTS) its moves; or
-- nil, the count if it was found, nil and a message.
local function find_shape(name)
	if type(name) ~= "string" then
		return nil
	end
	local counts = util.sorted_keys(formations.shapes)
	for i = 1, #counts do
		local shape = formations.shapes[counts[i]][name]
		if shape ~= nil then
			return shape, counts[i]
		end
	end
	counts = util.sorted_keys(formations.custom or {})
	for i = 1, #counts do
		local n = counts[i]
		local c = formations.custom[n][name]
		if c ~= nil then
			local base = type(c) == "table" and formations.shapes[n] ~= nil and formations.shapes[n][c.base] or nil
			if base == nil then
				return nil, n, nil, "formation " .. name .. ": no built-in formation " .. tostring(type(c) == "table" and c.base) .. " for " .. n .. " outfield players to start from"
			end
			local why = bad_moves(name, c.moves, base)
			if why ~= nil then
				return nil, n, nil, why
			end
			return base, n, c.moves
		end
	end
	return nil
end

--- Names of the formations for n outfield players a side, or of every
-- formation when n is nil: the built-in ones (sorted), then a person's own
-- (match/config/formations.lua custom, sorted). builtin_only = true: only
-- the built-in ones (the tactics picker, plan 76).
function M.formations(n, builtin_only)
	local out = {}
	local lists = { formations.shapes, formations.custom or {} }
	for l = 1, builtin_only == true and 1 or 2 do
		local counts = util.sorted_keys(lists[l])
		for i = 1, #counts do
			if n == nil or counts[i] == n then
				local names = util.sorted_keys(lists[l][counts[i]])
				for j = 1, #names do
					out[#out + 1] = names[j]
				end
			end
		end
	end
	return out
end

-- The homes of BUILT-IN formation `name` (formations.shapes) and how many
-- outfield players it is for; or nil, nil and a message (a person's own
-- formation, plan 74, is refused: its moves are its own).
local function builtin_shape(name)
	if type(name) ~= "string" then
		return nil, nil, "formation must be a name"
	end
	local counts = util.sorted_keys(formations.shapes)
	for i = 1, #counts do
		local shape = formations.shapes[counts[i]][name]
		if shape ~= nil then
			return shape, counts[i]
		end
	end
	local _, count = find_shape(name)
	if count ~= nil then
		return nil, nil, "formation " .. name .. " is a person's own formation: moves may only be given with a built-in one"
	end
	return nil, nil, "unknown formation: " .. name
end

-- Whether moves (checked by bad_moves) move anybody: a move in some phase
-- other than { 0, 0 }. Moves that move nobody count as no moves at all.
local function moves_anyone(moves)
	local keys = util.sorted_keys(moves)
	for i = 1, #keys do
		local m = moves[keys[i]]
		local phases = util.sorted_keys(m)
		for j = 1, #phases do
			local v = m[phases[j]]
			if v[1] ~= 0 or v[2] ~= 0 then
				return true
			end
		end
	end
	return false
end

--- Whether a person's tactic can be played (plan 76): moves (nil, or as
-- sides[t].moves in TEAM MATCH) on built-in formation `formation`.
-- Returns true, or false and a message.
function M.tactic_moves_ok(formation, moves)
	local shape, _, why = builtin_shape(formation)
	if shape == nil then
		return false, why
	end
	if moves ~= nil then
		why = bad_moves(formation, moves, shape)
		if why ~= nil then
			return false, why
		end
	end
	return true
end

-- api.tactic: the 8 ways a set position lies from a man's own spot, as a
-- move (the four axes and the four diagonals; a diagonal's parts are 1 / sqrt 2,
-- written out: no trig)
local DIAG = 0.7071067811865476
local SPOT_WAYS = { { 1, 0 }, { DIAG, DIAG }, { 0, 1 }, { -DIAG, DIAG }, { -1, 0 }, { -DIAG, -DIAG }, { 0, -1 }, { DIAG, -DIAG } }
local TACTIC_PHASES = { "def", "mid", "att" }

--- The formation editor's picture of a tactic (plan 76; see FORMATION
-- EDITOR in the header). Returns the table described there, or nil and a
-- message.
function M.tactic(opts)
	if type(opts) ~= "table" then
		return nil, "opts must be a table"
	end
	local name = opts.formation
	local shape, n, why = builtin_shape(name)
	if shape == nil then
		return nil, why
	end
	local moves = opts.moves
	-- (no moves: still checked for its three phases)
	why = bad_moves(name, moves or {}, shape)
	if why ~= nil then
		return nil, why
	end
	moves = moves or {}
	local steps = opts.steps
	if steps == nil then
		steps = formations.editor.steps
	end
	if not is_finite(steps) or steps ~= floor(steps) or steps < 1 then
		return nil, "steps must be a whole number, 1 or more"
	end
	local venue = opts.venue
	if venue == nil then
		venue = "stadium" -- what a match gets when it names none
	end
	local preset = type(venue) == "string" and rawget(venues, venue) or nil
	if type(preset) ~= "table" then
		return nil, "unknown venue: " .. tostring(venue)
	end
	-- the pitch the match would use: a team match takes a venue's ends,
	-- never its pitch size (match/view/controller.lua merge_venue)
	local over = util.deep_copy(preset)
	over.pitch, over.sandbox = nil, nil
	local cfg = util.deep_merge(team_defaults, over)
	local geom = pitch.derive(cfg)
	local fc = cfg.fixture
	local edge, room, use = fc.segment_edge, fc.segment_room, fc.segment_use
	local hl, hw = geom.half_length, geom.half_width
	local x1, y1 = hl - edge, hw - edge
	if not (x1 > 0 and y1 > 0) then
		return nil, "the pitch is too small for segments"
	end
	-- the side attacking +x, as match/sim/fixture.lua place_homes has it
	local s = 1
	local function along_of(x)
		return (x / hl + 1) / 2
	end
	local function across_of(y)
		return y / hw
	end
	local out = {
		formation = name,
		n = n,
		venue = venue,
		pitch = { length = 2 * hl, width = 2 * hw },
		kickoff = {},
		ball = { def = cfg.brain_a.phase_def, mid = 0.5, att = cfg.brain_a.phase_att },
		phases = {},
	}
	for i = 1, n do
		out.kickoff[i] = { shape[i][1], shape[i][2] }
	end
	local sx, sy, nx, ny = {}, {}, {}, {}
	local each = {} -- every man given the same move: each[i] = one
	for k = 1, 3 do
		local ph = TACTIC_PHASES[k]
		for i = 1, n do
			local a = shape[i][ph]
			sx[i] = s * (2 * a[1] - 1) * hl
			sy[i] = s * a[2] * hw
		end
		local list = {}
		segments.move(sx, sy, n, moves, ph, s, x1, y1, room, use, nx, ny)
		for i = 1, n do
			local a = shape[i][ph]
			local v = moves[i] and moves[i][ph]
			list[i] = {
				home = { a[1], a[2] },
				at = { along_of(nx[i]), across_of(ny[i]) },
				move = v and { v[1], v[2] } or nil,
				spots = { { move = { 0, 0 }, along = along_of(sx[i]), across = across_of(sy[i]) } },
			}
		end
		for w = 1, #SPOT_WAYS do
			for j = 1, steps do
				local share = j / steps
				local mv = { SPOT_WAYS[w][1] * share, SPOT_WAYS[w][2] * share }
				local one = { [ph] = mv }
				for i = 1, n do
					each[i] = one
				end
				-- each man's spot is his own: his segment is cut round the
				-- built-in anchors, so the others' moves change nothing of his
				segments.move(sx, sy, n, each, ph, s, x1, y1, room, use, nx, ny)
				for i = 1, n do
					local sp = list[i].spots
					sp[#sp + 1] = { move = { mv[1], mv[2] }, along = along_of(nx[i]), across = across_of(ny[i]) }
				end
			end
		end
		out.phases[ph] = list
	end
	return out
end

-- The team match's sides, numbers for the mode: { sides = { { brain,
-- formation, homes }, ... }, humans }. Returns that, or nil and a message.
local function team_setup(opts, cfg)
	local sides = opts.sides
	if sides ~= nil and type(sides) ~= "table" then
		return nil, "sides must be a table"
	end
	sides = sides or {}
	local n = opts.players
	if n ~= nil and (not is_finite(n) or n ~= floor(n)) then
		return nil, "players must be a whole number"
	end
	for t = 1, 2 do
		local spec = sides[t]
		if spec ~= nil and type(spec) ~= "table" then
			return nil, "sides[" .. t .. "] must be a table"
		end
		if n == nil and spec ~= nil and spec.formation ~= nil then
			local _, count = find_shape(spec.formation)
			n = count
		end
	end
	if n == nil then
		n = cfg.fixture.players
	end
	if formations.shapes[n] == nil then
		return nil, "no formations for " .. tostring(n) .. " outfield players a side"
	end
	local out = { sides = {}, humans = {} }
	for t = 1, 2 do
		local spec = sides[t] or {}
		local brain = spec.brain
		if brain == nil then
			brain = "none"
		end
		if not brains.has(brain) then
			return nil, "unknown brain: " .. tostring(brain)
		end
		local name = spec.formation
		if name == nil then
			name = formations.default[n]
		end
		local shape, count, moves, why = find_shape(name)
		if why ~= nil then
			return nil, why
		end
		if shape == nil then
			return nil, "unknown formation: " .. tostring(name)
		end
		if count ~= n then
			return nil, "formation " .. name .. " is for " .. count .. " outfield players, not " .. n
		end
		-- a side's own moves (plan 76): only on a built-in formation
		if spec.moves ~= nil then
			if moves ~= nil then
				return nil, "formation " .. name .. " is a person's own formation: sides[" .. t .. "].moves may only be given with a built-in one"
			end
			local why2 = bad_moves(name, spec.moves, shape)
			if why2 ~= nil then
				return nil, why2
			end
			moves = spec.moves
		end
		-- moves that move nobody are none: the plain formation, bit for bit
		if moves ~= nil and not moves_anyone(moves) then
			moves = nil
		end
		-- a person's own formation (or a side's own moves): its base's
		-- homes, and its moves (nil for a built-in one)
		out.sides[t] = { brain = brain, formation = name, homes = util.deep_copy(shape), moves = util.deep_copy(moves) }
	end
	local humans = opts.humans
	if humans ~= nil and type(humans) ~= "table" then
		return nil, "humans must be a table"
	end
	for h, spec in ipairs(humans or {}) do
		if type(spec) ~= "table" or (spec.team ~= 1 and spec.team ~= 2) or not is_finite(spec.player) or spec.player ~= floor(spec.player) or spec.player < 1 or spec.player > n then
			return nil, "humans[" .. h .. "] must be { team = 1 or 2, player = 1.." .. n .. " }"
		end
		for g = 1, h - 1 do
			if out.humans[g].team == spec.team and out.humans[g].player == spec.player then
				return nil, "humans[" .. h .. "] drives a player another controller drives"
			end
		end
		out.humans[h] = { team = spec.team, player = spec.player }
	end
	return out
end

--- Create a match (the kick-about sandbox, or a team match: TEAM MATCH).
--   overrides  optional table deep-merged over the defaults, e.g.
--              { ball = { gravity = 12 }, attrs = { default = { passing = 0.8 } } }
--              (anything that is not a table counts as no overrides)
--   opts.seed  optional PRNG seed (a non-negative integer); defaults to
--              config.sim.seed
--   opts.mode  optional match mode: "sandbox" (the default) or "fixture",
--              the team match, which also reads opts.sides, opts.players and
--              opts.humans (see TEAM MATCH in the header)
-- Returns the match. The overrides are validated against the shipped
-- defaults with the rules of set_tuning: every key must exist in
-- match/config/defaults.lua, every value must be a finite number, whole
-- where a whole number is needed and inside the tunable's min..max. Of the
-- locked values sim.seed and sim.slots (1..8) may be chosen here; sim.hz is
-- fixed at 60. On any problem NOTHING is created: the result is
--   nil, message, errors
-- where errors is an array with one message per bad value and message is
-- all of them joined with "; ". Wrap the call in assert() to fail loudly.
function M.new(overrides, opts)
	if type(overrides) ~= "table" then
		overrides = nil
	end
	local seed, mode = nil, nil
	if type(opts) == "table" then
		if is_finite(opts.seed) then
			seed = opts.seed
		end
		mode = opts.mode
	end
	if mode ~= nil and not world.has_mode(mode) then
		local why = "unknown mode: " .. tostring(mode)
		return nil, why, { why }
	end
	local ok, errors = M.check_overrides(overrides, mode)
	if not ok then
		return nil, table.concat(errors, "; "), errors
	end
	local schema = schema_of(mode)
	local cfg = util.deep_merge(schema, overrides)
	local setup = nil
	if mode == TEAM_MODE then
		local why
		setup, why = team_setup(opts, cfg)
		if setup == nil then
			return nil, why, { why }
		end
		-- nobody plays: no join-in knobs; no custom formation: no segment
		-- knobs (unless the overrides set them)
		local moved = setup.sides[1].moves ~= nil or setup.sides[2].moves ~= nil
		if #setup.humans == 0 or not moved then
			schema = schema_of(mode, #setup.humans, moved)
			cfg = util.deep_merge(schema, overrides)
		end
	end
	local self = setmetatable({}, Match)
	self._schema = schema
	self._state = world.new(cfg, seed, mode, setup)
	return self
end

----------------------------------------------------------------------------
-- Running
----------------------------------------------------------------------------

--- Advance the match exactly one tick with this tick's input frame (see the
-- header; nil = everything neutral). Returns the events of the step.
-- probe (optional, team match only) is a table handed to the brains, which
-- may drop what they weighed into it; it never enters the state, so the
-- step is the same with or without it.
function Match:step(inputs, probe)
	world.step(self._state, inputs, probe)
	return self._state.events
end

--- Team match only: give team `team` (1 or 2) the brain called `name`
-- (api.brains()), with fresh memory. Call it between steps; like a tuning
-- write it is part of what a replay has to repeat. Returns true, or false
-- and a message.
function Match:set_brain(team, name)
	local st = self._state
	if st.mode ~= TEAM_MODE then
		return false, "not a team match"
	end
	if team ~= 1 and team ~= 2 then
		return false, "team must be 1 or 2"
	end
	if not brains.has(name) then
		return false, "unknown brain: " .. tostring(name)
	end
	control.set_brain(st, team, name)
	return true
end

--- The simulation state. READ-ONLY by convention: views draw from it and
-- must never write to it. m:restore replaces the table, so do not keep it
-- across a restore.
function Match:state()
	return self._state
end

--- Events of the most recent step, in the order they happened. The array is
-- cleared and reused by the next step.
function Match:events()
	return self._state.events
end

--- Result so far (a fresh table each call). In the sandbox these are the
-- running counters; the shape will grow into a final match result later.
--   { ticks, seconds, goals, woodwork, resets, reset_in }
-- reset_in is the number of ticks until the ball respawns after a goal
-- (0 = no respawn pending): what a goal banner counts down. In the
-- kick-about it holds at 1 while the scorer is still running back to
-- halfway (plan 41). A team match
-- adds score = { team 1, team 2 }, shots, on_target and saves (see TEAM
-- MATCH) and finished (true from full time on: see THE CLOCK AND THE
-- LINES), and counts reset_in to its kick-off.
function Match:result()
	local st = self._state
	local s = st.stats
	if st.mode == TEAM_MODE then
		local fx = st.fixture
		return {
			ticks = st.tick,
			seconds = st.tick * st.dt,
			score = { fx.score[1], fx.score[2] },
			shots = s.shots,
			on_target = s.on_target,
			goals = s.goals,
			saves = s.saves,
			woodwork = s.woodwork,
			resets = s.resets,
			reset_in = fx.goal_timer,
			finished = fx.phase == fixture.FULL_TIME,
		}
	end
	return {
		ticks = st.tick,
		seconds = st.tick * st.dt,
		goals = s.goals,
		woodwork = s.woodwork,
		resets = s.resets,
		reset_in = st.sandbox.reset_timer or 0,
	}
end

--- Team match only: what a scoreboard shows (a fresh table each call; see
-- THE CLOCK AND THE LINES in the header), or nil in the sandbox.
function Match:clock()
	local st = self._state
	if st.mode ~= TEAM_MODE then
		return nil
	end
	return fixture.clock(st)
end

--- The live merged config the simulation reads every step. READ-ONLY: change
-- it with m:set_tuning.
function Match:config()
	return self._state.cfg
end

--- The value in force (0..1) of attribute `name` (match/sim/attrs.lua lists
-- them; there is no "control" since 28 Nov 2026) for a player: his own
-- override if he has one, else config.attrs.default. `player` is a player
-- table from m:state().players or its index in that array.
function Match:attr(player, name)
	local st = self._state
	if type(player) ~= "table" then
		player = st.players[player]
	end
	if type(player) ~= "table" then
		return nil
	end
	return attrs.get(st.cfg, player.attrs, name)
end

--- HIS AIM as it stands (match/sim/funnel.lua; pass.aim), for whoever shows
-- it: the funnel of `player` (a player table or its index), the man a
-- person has. Returns where it is measured from (the ball when it is his,
-- else his middle: x, y), the unit way he faces (x, y), how wide it is
-- (degrees either side), how far it reaches (m) and the id of the man a tap
-- would be for now (or nil); or nil when he does not aim by it (the
-- computer's man, the kick-about, pass.aim 0). Reads only.
function Match:pass_look(player)
	local st = self._state
	if type(player) ~= "table" then
		player = st.players[player]
	end
	if type(player) ~= "table" or st.cfg.pass == nil then
		return nil
	end
	local b = st.ball
	local x, y = player.x, player.y
	if b.owner == player.id then
		x, y = b.x, b.y
	end
	local on, half, range, q = seek.look(st, player, player.fx, player.fy, x, y)
	if not on then
		return nil
	end
	return x, y, player.fx, player.fy, half, range, q and q.id or nil
end

--- For whoever draws the match: the id of the team-mate a low through ball
-- by `player` (a player or his id) would be for if he let it go now, the way
-- he faces (match/sim/through.lua: M.look, the strike's own look), and the
-- unit way that ball would leave on; or nil: nobody, or a match with no
-- through ball. Changes nothing of the match.
function Match:through_look(player)
	local st = self._state
	if type(player) ~= "table" then
		player = st.players[player]
	end
	if type(player) ~= "table" or st.cfg.pass == nil or st.cfg.through == nil or st.fixture == nil then
		return nil
	end
	local q, ux, uy = through.look(st, player, kick)
	if q == nil then
		return nil
	end
	return q.id, ux, uy
end

----------------------------------------------------------------------------
-- Live tuning
----------------------------------------------------------------------------

--- Set one numeric config value between steps, e.g.
--   m:set_tuning("ball.bounce_restitution", 0.5)
--   m:set_tuning("attrs.default.passing", 0.8)
-- Returns true, or false and a message if the path is unknown, locked or not
-- a number, or the value is not finite, not whole where a whole number is
-- needed, or outside the tunable's min..max. Nothing changes on failure.
-- attrs.default.<name> is the attribute of every player who has no override
-- of his own (in the sandbox: everyone). A few values are only read when a
-- match is created or the ball respawns (the spawn points). A keeper that a
-- pitch resize leaves outside the walls is stood back on his set position;
-- an outfield player and a free ball are brought back to the wall at once.
function Match:set_tuning(path, value)
	local parts = split(path)
	if parts == nil then
		return false, "bad path"
	end
	local cfg = self._state.cfg
	local t, key = locate(cfg, parts)
	if t == nil or type(t[key]) ~= "number" then
		return false, "no such number: " .. path
	end
	local default = lookup(self._schema or defaults, parts)
	if not is_finite(default) then
		default = t[key]
	end
	if LOCKED[path] then
		return false, "locked: " .. path
	end
	local why = refuse(path, value, default, false)
	if why then
		return false, why
	end
	t[key] = value
	world.refresh(self._state)
	return true
end

--- Every tunable number of the live config, as an ordered array of
--   { path, section, value, default, min, max, step, whole }
-- path is what set_tuning takes, section its first part, value the live
-- value, default the value in match/config/defaults.lua, whole = true for
-- whole-number values (tick counts, switches). min..max is what set_tuning
-- (and api.new) accepts. Sections come in a fixed order, keys alphabetically
-- within them. The debug flags (match/config/tuning.lua `debug`: the team
-- match's fixture.hide_side) are left out: set_tuning takes them, but they
-- are not tuning, so a panel never lists, counts or saves them.
function Match:tunables()
	local cfg = self._state.cfg
	local schema = self._schema or defaults
	local out = {}
	local done = {}
	for _, section in ipairs(SECTION_ORDER) do
		done[section] = true
		if type(cfg[section]) == "table" then
			collect(out, section, section, cfg[section], schema[section])
		end
	end
	local keys = util.sorted_keys(cfg)
	for i = 1, #keys do
		local section = keys[i]
		if type(section) == "string" and not done[section] and type(cfg[section]) == "table" then
			collect(out, section, section, cfg[section], schema[section])
		end
	end
	return out
end

----------------------------------------------------------------------------
-- Rollback
----------------------------------------------------------------------------

--- An independent copy of the whole simulation state (config and PRNG
-- included). Plain data: it can be kept, compared or serialised.
function Match:snapshot()
	return world.snapshot(self._state)
end

--- Go back to a snapshot. The snapshot is not consumed and can be restored
-- again. m:state() returns a new table afterwards.
-- A snapshot holds the config, so a plain restore also undoes any tuning
-- done since it was taken. opts.keep_tuning = true keeps the config as it is
-- NOW instead (replay the same moment with new values: the tuning overlay's
-- "replay last kick").
-- The snapshot is checked first (state layout version, shape, a complete
-- config): on a table that is not a snapshot of this build nothing changes
-- and the result is false plus a message.
function Match:restore(snapshot, opts)
	local ok, why = world.check(snapshot)
	if not ok then
		return false, why
	end
	local schema = schema_of(snapshot.mode, humans_in(snapshot), moved_in(snapshot))
	if not config_complete(snapshot.cfg, schema) then
		return false, "snapshot config is incomplete"
	end
	local state = world.restore(snapshot)
	if type(opts) == "table" and opts.keep_tuning == true then
		if snapshot.mode ~= self._state.mode then
			return false, "keep_tuning needs a snapshot of the same match mode"
		end
		state.cfg = util.deep_copy(self._state.cfg)
		world.refresh(state)
	end
	self._state = state
	self._schema = schema
	return true
end

--- Hash of the whole state: an integer in [0, 2^53). Equal states give equal
-- hashes on every platform.
function Match:hash()
	return world.hash(self._state)
end

----------------------------------------------------------------------------
-- Canary
----------------------------------------------------------------------------

-- a * b is 1 - 2^-60 exactly, which rounds to 1: with two roundings
-- a * b + c is 0, with a fused multiply-add it is -2^-60.
local PROBE = { a = 1 + 1 / 1073741824, b = 1 - 1 / 1073741824, c = -1 }

--- True when this VM computes a * b + c with two roundings, as IEEE-754
-- double arithmetic one operation at a time does and as the simulation
-- needs. False means multiply-add is being fused (LuaJIT -O+fma, or a build
-- with floating-point contraction): do not trust hashes from this VM. The
-- loop is long enough for a JIT compiler to compile it, because that is
-- where contraction happens.
function M.fp_strict()
	local t = PROBE
	local bad = 0
	for _ = 1, 2000 do
		if t.a * t.b + t.c ~= 0 then
			bad = bad + 1
		end
	end
	return bad == 0
end

local CANARY_TICKS = 3000
local CANARY_SEED = 4242

--- Play a short fixed session (shipped defaults, fixed seed, a scripted
-- player who chases the ball, carries it at goal, strikes it with both kicks
-- from presses of every length and works the stick through every direction
-- for aftertouch) and return the final state hash. The value depends only on
-- the code and the shipped defaults: any platform, VM or build flag that
-- computes differently returns a different number. It is pinned in test/canary_spec.lua; two peers
-- can compare it before playing.
function M.canary()
	local m = M.new(nil, { seed = CANARY_SEED })
	local frame = { mx = 0, my = 0, kick = false, through = false, reset = false }
	local inputs = { frame }
	local hold, held, bend, bend_dir, shots, wait = 0, 0, 0, 0, 0, 0
	for tick = 1, CANARY_TICKS do
		local st = m:state()
		local p, b, geom = st.players[1], st.ball, st.geom
		local dx, dy = b.x - p.x, b.y - p.y
		local near = dx * dx + dy * dy < 2.25 and dx * p.fx + dy * p.fy > 0
		local dir
		if bend > 0 then
			-- aftertouch: hold the stick where the script says
			bend = bend - 1
			dir = bend_dir
		elseif near and b.held_by == 0 then
			-- dribble toward a point in the goal that moves with the shot count
			-- (one 45 degree turn at a time, so the ball stays with him)
			local lane = (shots % 3 - 1) * 2.5
			local want = trig.snap8(geom.half_length - p.x, lane - p.y, 0)
			dir = p.dir
			if wait > 0 then
				wait = wait - 1
			elseif want ~= 0 and want ~= dir then
				dir = trig.turn(dir, (trig.turn_signed(dir, want) > 0) and 1 or -1)
				wait = 12
			end
			if hold == 0 and dir == want and geom.half_length - p.x < 10 + (shots % 4) * 4 then
				-- 2 to 17 ticks: half are passes, half power kicks, some held on
				-- well past the kick (the default hold_ticks is 10)
				hold = 2 + (shots * 5) % 16
			end
		else
			dir = trig.snap8(dx, dy, 0) -- run at the ball
		end
		frame.kick = false
		if hold > 0 then
			held = held + 1
			if held <= hold then
				frame.kick = true
			else
				-- released this tick: next comes the aftertouch
				hold, held = 0, 0
				shots = shots + 1
				bend = 16
				bend_dir = (shots * 3) % 9
			end
		end
		frame.mx, frame.my = trig.dir_vec(dir)
		frame.reset = tick % 600 == 0
		m:step(inputs)
	end
	return m:hash()
end

return M
