-- match/sim/kick.lua
-- The one kick button, and aftertouch.
--
-- The button gives exactly two kicks: the PASS (a tap) and the POWER kick (a
-- hold). How long the button is held only picks between the two. Nothing is
-- charged and there is no power in between.
--
-- How each is struck, and above all how HIGH it goes, is decided for the
-- player from where he stands (plan 19; there is no lift on the stick). That
-- is the kick's STYLE (kick.style):
--   "punt"    the power kick from his own half: kick.power_speed,
--             sent well up at kick.punt_loft. It never gets as far as the
--             goal line he attacks (plan 71): one that would is struck
--             softer, so that it stops kick.punt_short short of it. A pitch shorter than
--             kick.punt_min_pitch has no punt: the whole of it is shot zone
--             (geom.shot_zone, match/sim/pitch.lua; plan 22).
--   "shot"    the power kick in the opposition half: the same speed, all of
--             it along the grass. How high it goes is a flight plan (see
--             "The shot's flight plan" below), whichever way he faces: it
--             is at the top, kick.shot_top (just under the bar), when it
--             gets to where the goal line is, or would be, and then falls
--             (plans 21, 23, 27 and 28).
--   "pass"    the tap: kick.pass_speed, kick.pass_loft.
--   "finish"  the tap within kick.finish_range of the middle of the goal he
--             attacks while facing its goal line (straight or a forward
--             diagonal): a firm low shot, kick.finish_speed at
--             kick.finish_loft.
--
-- Kicking (kick.step, once per tick for every outfield player):
--   * Button pressed: a short timer starts (the pad's kick_ticks). The player
--     keeps running and, if he has the ball, carrying it exactly as before
--     (dribble.lua). From the next tick the press locks his run: until its
--     kick has gone or the button is let go, the stick does not move or
--     turn him (player.step, plan 13), so the kick leaves the way he was
--     going when he pressed and the stick is free to be set for aftertouch.
--   * Button released before the hold reaches kick.hold_ticks: the foot swings
--     for a PASS on the release tick, however short the press was.
--   * Button still down when the hold reaches kick.hold_ticks: the foot swings
--     for the POWER kick ON THAT TICK, without waiting for the release. That
--     press is then spent (player.kick_spent): holding on does nothing,
--     letting go does not kick, and the next kick needs a new press. Every
--     press gives exactly one swing. This holds when hold_ticks is tuned in
--     the middle of a press too: a press already held for the new, shorter
--     time swings on the next tick, and a press that has swung never swings
--     again.
--   * The swing: if the ball is in the kick zone at that moment the contact
--     is now. Otherwise the swing stays open for swing_window_ticks more
--     ticks and the first tick the ball is in the zone is the contact. If it
--     never arrives the swing misses and the ball is left untouched. While a
--     swing is open the player gathers no ball (his foot is busy); a ball
--     that reaches his body still bounces off it (in the team match with
--     fixture.no_deflect it is his instead, and the open swing strikes it
--     once it is in front of him: dribble.lua THE BALL NEVER HITS A MAN),
--     and a ball he already owns stays his. A new press abandons an open
--     swing.
--   * After a kick the same player cannot strike that ball again for
--     kick.cooldown_ticks (player.kick_cooldown): a second press in that time
--     (a double tap, a bouncing switch) opens a swing that waits, and cannot
--     turn the shot he has just hit into a pass. The wait only covers the
--     ball he struck while it leaves him: once it has come back off a post,
--     the net, a wall, a keeper or another player (ball.rebound, or a new
--     ball.last_touch) it is a new ball and can be struck first time.
--   * Kick zone: the circle (kick.in_reach) stretching kick.reach ahead of
--     the player's centre and kick.reach_back behind it, so about
--     sqrt(reach * reach_back) to either side, for a ball whose bottom is no
--     higher than kick.max_contact_height. A ball in the air inside it is
--     volleyed by exactly the same rules. This is how a ball nobody owns is
--     struck first time. (Team match with fixture.no_cut_out: never the
--     other side's pass while it is alive, dribble.lua A PASS IS NEVER CUT
--     OUT; the swing waits on as if the ball were not there.)
--   * The ball he OWNS (state.ball.owner, dribble.lua) can also be struck
--     wherever it is in front of him (not behind his centre), at the same
--     height limit: an owned ball is always at his feet. Striking the ball
--     ends its ownership, whoever had it.
--   * The ball leaves along the player's FACING at the moment of contact (one
--     of the 8 directions). A pass or a punt strays by a small seeded error
--     of (error_base + error_control * (1 - passing)) as a sideways
--     fraction. A shot or a finish never does: it leaves exactly along his
--     facing, every time, for every player. There is no aiming help of any
--     kind. (The team match only, whose
--     config has `pass` and `through` sections: a tap finds a team-mate,
--     match/sim/seek.lua, and Triangle is the through ball,
--     match/sim/through.lua. The sandbox never reaches either.)
--   * The loft is vertical speed as a fraction of the launch speed, never
--     above kick.loft_max.
--   * After a power kick or a finish he stops dead and watches it for
--     kick.watch_ticks (plan 14); a pass does not stop him. Nor does
--     anything while the keeper's dive at feet has locked his run (plan
--     65, p.run_lock, player.lua): he runs on until the keeper takes him.
--   * THE SLIDING TACKLE (team match, config `slide`; plan 77,
--     match/sim/slide.lua). A press (a person's or a brain's) with the ball
--     an opponent's, or free and out of his kick zone, by a man free to go
--     (slide.can), after the header and the through ball and before any
--     swing: that press is the slide and nothing else (slide.begin; no
--     swing opens, the press is spent, a person's ps stays PS_NONE). While
--     p.slide lasts M.step runs slide.step in place of his foot: no kick,
--     no gathering.
--
-- THE PRESS STRIKE (team match only, a person's kick button only,
-- kick.press_strike = 1; the owner, 25 Nov 2026: "base it on press down
-- (and then a timer on that?) rather than waiting for the lift up"). With
-- the key absent (the kick-about) or 0, and for every pad a brain drives,
-- the button is exactly as above. Under it the release is never waited for:
--   * The press opens the swing at once. The first tick the ball can be
--     struck while the button is still down (the press tick itself with his
--     own ball at his feet) it is struck, by where he stands (kick.style
--     at that moment):
--       A. a hold there would be the PUNT: the tap pass, exactly as a tap
--          is struck (seek.strike, the team-mate found);
--       B. a hold there would be the SHOT, or the tap the finish: the ball
--          leaves along his facing at the tap pass's pace, unaimed, with no
--          aftertouch (the "kick" event has open = true; it is not yet a
--          pass or a shot).
--     The event has press = true. He stays on his run lock (player.lua).
--   * The hold timer counts from the press (pad.kick_ticks, as above).
--     Still down at kick.hold_ticks and the ball still his kick (nobody
--     else has touched it, it has not come back off anything, gone out, in
--     or into hands): that same ball GROWS into the power kick from where
--     it is: A the punt along the line it is on, B the shot exactly along
--     his facing at the strike (so through his foot there), each with its
--     own speed and flight (its height as from where it now is), no error.
--     Its aftertouch window opens and he stops and watches it from then; a
--     "kick" event of kind "power" with grown = true. The press is spent.
--   * Let go before that: A stays the pass it is. B is SETTLED on the
--     release tick: the finish (judged where he stood and faced at the
--     strike) keeps its line at the finish's pace, and stops him; the pass
--     is aimed as seek.lua would have (seek.reaim: the team-mate judged from
--     where he stood and faced, and where the ball was, at the strike; the
--     ball pointed from where it is now, at that pass's pace, no
--     aftertouch), or with nobody to find rolls on as the pass into space,
--     its aftertouch from now. A "kick" event with settled = true.
--   * The button held to kick.hold_ticks before the ball could be struck:
--     today's power swing from then. Let go before it could be: today's
--     tap swing from then. A press swing waits while the button is down.
--   * One press, one kick: a hand-over ends the press (control.lua: B is
--     settled, an open swing closes); a ball touched, out or back off
--     anything before the timer stays what it was and the rest of the
--     press does nothing.
--   * RESTARTS (the owner, 25 Nov 2026: "needs to be a bit snappier still
--     in the pass"). A corner or kick-off taker's press is the same press
--     (press_ctl lets the taker's new press through while his restart is
--     pending): the ball leaves on the press tick, as that spot's press
--     strike, and restart.lua takes the restart on that tick, once (its
--     "restart_taken" with style "tap"). The rest of that press goes on
--     over the restart: ctl.ps_rs = 1 lets his buttons through the
--     let-go that the taking asks of every controller (control.lua) and
--     through rule 20's lock (restart.lua) while it lasts, so the ball can
--     still grow or be settled; a grown ball is not a second taking. A
--     throw-in is thrown on the press as the tap throw and may grow into
--     the hold throw (restart.lua, THE PRESS STRIKE; ctl.ps = PS_THROW).
--   * THE THROUGH BALL (match/sim/through.lua, THE PRESS STRIKE) is struck
--     the same way: the low ball on the press, the high ball grown from it
--     at kick.hold_ticks (ctl.tps).
--   * Its state is the controller's (ctl.ps, ctl.tps and the facing, place
--     and ball at the strike: control.lua), so a CPU v CPU match carries
--     none.
--   * THE SHOT IS STRUCK FROM HIS FEET (kick.shot_from_feet; plan 56, the
--     owner, 27 Nov 2026: "shooting needs to be consistent with the
--     original kickabout shooting" and "the shooting / passing conflation
--     you've made in match day is a big regression"). Case B above sends the
--     ball off as a pass and makes the shot of it ten ticks later from
--     wherever it has rolled to, and if anybody touches it first there is no
--     shot at all. With shot_from_feet 1 a press where a hold would be the
--     shot (or the tap the finish), made while he faces the goal line he
--     attacks (straight or a forward diagonal), is not a press strike: that
--     whole press is the button of the top of this header, exactly the
--     kick-about's (nothing leaves on the press; let go = the tap, struck
--     as he lets go; still down at kick.hold_ticks = the shot, from his
--     feet). 2 = every press there, whichever way he faces. Not at a
--     restart. Key absent or 0: as above.
--   * THE HELD KICK IS ALWAYS STRUCK FROM HIS FEET (kick.hold_from_feet;
--     plan 59, the owner, 27 Nov 2026, of a rig flag: "this kick should not
--     be possible!! I was facing down pitch, started pressing the kick
--     button and applied a different direction afterwards (which should
--     just apply curl to the eventual shot) but it instead fired the shot
--     out side ways!!!!"). Case A struck the tap pass on the press, to
--     whichever team-mate the tap found (the wide look: anywhere in the half
--     in front of him), and a hold then made the punt of that ball along the
--     pass's line. With hold_from_feet 1, in open play, NO BALL GROWS INTO
--     ANOTHER KICK. When the press's swing meets the ball:
--       - a team-mate is in the funnel of the way he faces (seek.lua, THE
--         FUNNEL: the man he is facing, never the wide look) and the tap
--         there is a pass: the press is that tap pass, struck now, and it
--         stays the pass (the rest of the press does nothing);
--       - nobody is: nothing leaves. The rest of that press is the button
--         of the top of this header, exactly the kick-about's: let go = the
--         tap, struck as he lets go (it still finds a man by the wide
--         look); still down at kick.hold_ticks = the punt or the shot, from
--         his feet, exactly along the way he faces, the stick its
--         aftertouch.
--     It is asked of every press strike, so with it kick.press_aim decides
--     nothing; THE SHOT IS STRUCK FROM HIS FEET still comes first. Not at a
--     restart. Key absent or 0: as above.
--   * A HOLD IS NEVER A PASS (hold_from_feet 2, plan 73; the owner, 29 Nov
--     2026: "if a player is in my eye line when I go to do a punt upfield it
--     will play a short pass to that man instead!!!!! it should not"). As 1,
--     but nothing ever leaves on the press, whoever he faces: every press is
--     the kick-about's button, the tap struck as he lets go.
--
-- THE CHIP (plan 67, both modes, a person's pad only; the owner, 28 Nov
-- 2026: "when close to goal - I guess in the tap finishing zone - if they
-- double tap then it tries a dinky chip over the keeper", and in round 2:
-- "I found myself accidentally doing a low shot ... it felt like it needed
-- to wait a bit longer"; match/sim/chip.lua has the flight and the roll,
-- keeper.lua THE CHIP the keeper's part).
--   * THE FINISH WAITS FOR THE SECOND TAP. The release of a tap by a
--     person, in open play (no penalty, no restart pending), when that tap
--     here and now would be the finish (M.style) and the ball is his, at
--     his feet (he owns it and can reach it): nothing is struck. A wait of
--     kick.chip_ticks ticks starts (p.chip_wait, the tick it ends). In
--     every other case the release is exactly as above (the swing opens at
--     once). In the team match a press in the finish zone is the
--     kick-about's button (THE SHOT IS STRUCK FROM HIS FEET above), so this
--     is the same there.
--   * During the wait he goes on as he does while the button is down: the
--     press's run lock holds (player.lua), so the stick neither moves nor
--     turns him and the kick leaves the way he faced at the press; the ball
--     stays at his feet (dribble.lua). Nothing else of the button runs.
--   * A second PRESS in the wait (on any tick up to and including the one
--     it ends on) is the chip, struck from his feet on that press's tick.
--     That press is spent: it opens no swing, is not a pass, a tackle or a
--     switch, and holding it does nothing (under the press strike his
--     controller's ps stays PS_NONE). The roll is made for the keeper of
--     the goal he attacks (chip.chance; none there or keeper.active 0: no
--     roll), and:
--       - the keeper on his feet (chip.on_feet), or no keeper: the chip is
--         struck (chip.flight: along his facing, no spin, no aftertouch, no
--         stray, its height a flight plan). Fooled: he goes down sideways
--         under it; read: he stands for it and holds it (keeper.lua);
--       - the keeper off his feet: fooled, the chip is struck and he stays
--         as he is; read, the chip does not come off and the plain finish
--         is struck instead, on that tick.
--       - WIDE (chip.wide: its line passes outside the post): nothing to
--         the keeper. No roll, the chip is struck in full, and the ball is
--         marked chip.WIDE: he does not read it as a shot (keeper.lua).
--     No chip from here (chip.flight gives none: his facing does not run to
--     that goal line, the ball is at the frame): the plain finish, no roll.
--   * The wait runs out with no second press: the finish is struck then
--     (M.strike, judged a finish whatever he has run into since), exactly
--     as a tap finish is.
--   * The wait ends with nothing struck the first tick the ball is no
--     longer his at his feet (taken, touched, out, in, in hands, a
--     respawn), or a penalty or a restart is given; and it is dropped
--     wherever the press itself is (a hand-over, his goal's run back, a
--     restart, the whistle, a penalty given, the keeper floors him).
--   * He stops and watches after the chip as after a finish (one watch).
--     The brains never chip or wait (their pads are no person's), and a
--     penalty's kick is its own (penalty.lua). kick.chip_ticks 0: no wait,
--     no chip, the button is exactly as before.
--
-- Aftertouch (kick.aftertouch, once per tick, after the players have moved
-- and before any of them plays the ball):
--   For aftertouch.window_ticks ticks after a kick the kicker's stick (the
--   same snapped 8-way direction that moves him) bends the ball. It is read
--   relative to the kick direction in 45 degree steps, and there is exactly
--   one effect:
--     CURL  any sideways part: square left or right and all four diagonals.
--           Every tick it is held adds spin toward that side.
--   Straight forward and straight back do nothing (there is no dip and no
--   lift), and neither does a stick at rest (nor the stick of a kicker the
--   keeper has floored, plan 65: player.lua). On a diagonal curl builds at
--   aftertouch.diagonal_factor of its rate (1 = in full).
--   ANY WAY (this repo's spike; the team match's fixture.any_way and
--   any_way_cpu, player.lua). A stick that is not snapped (pad.ux, pad.uy)
--   bends the ball by its angle off the line the kicker faced as he kicked,
--   whatever line that is (ball.at_ux, at_uy: only there where his facing
--   was not one of the 8 ways; else at_dir's own): nothing within
--   fixture.any_curl_from (the kick-about: sandbox.any_curl_from, and so
--   for any_curl_full) degrees of that line, ahead or straight back, so
--   that a thumb still pointing where he ran does not bend it; more the
--   further round it is; all it can from fixture.any_curl_full on. And a
--   kick on a line that is not one of the 8 is no diagonal: it may be given
--   the whole limit.
--   Nothing fades. Curl builds for as long as a side is held and stops where
--   it is when the stick leaves it, so a short hold adds a little and a long
--   hold adds a lot. Holding for the whole window gives exactly the limit,
--   aftertouch.curl_max (rad/s). A power kick has the whole limit, a tap (a
--   pass or a finish) aftertouch.tap_scale of it (and so builds that much
--   more slowly). It builds at one steady rate, the limit divided by the
--   window (the front-loaded start of plan 09 was removed in plan 31: at
--   the 8-tick window it gave the same rate).
--   Spin alone needs a moment to pull the ball visibly off its line, so
--   adding curl also turns the ball's line directly, in step with the spin:
--   aftertouch.curl_turn of the ball's speed, sideways, for the whole of
--   aftertouch.curl_max (a tap, with tap_scale of the limit, gets tap_scale
--   of the turn). Taking curl off turns the line back.
--   ball.at_curl holds what this kick has been given so far, and the limit
--   applies to it however the stick is waggled: curl to the other side takes
--   the running total back down through zero, and its size never passes the
--   limit.
--   Any later touch by any player, a post, the net, a wall, a keeper's save
--   or catch, or a respawn ends the window.
--
-- The shot's flight plan (ball.fly_*, see ball.lua; plans 21, 23, 27, 28):
--   A shot's height is not left to how it is launched: it is flown to a
--   shape set at the strike. Along the grass it leaves at the whole launch
--   speed (none of it is spent on height) and moves as any ball does, so
--   it can be curled, and the air takes a little pace off it as it goes.
--   Every hold kick in the shot zone is one, whichever of the 8 ways he
--   faces, and its top is kick.shot_top. It can never go over the bar.
--   (kick.bar_shot, plan 33, makes one struck toward the goal line fly at
--   kick.bar_in_top or bar_out_top instead, so that it hits the bar.)
--   The plan ends at the first bounce, touch, post, net, wall, save or
--   catch.
--   Its shape is one idea (shot_plan below): it is UP TO WHERE THE GOAL IS,
--   OR WOULD BE, AND THEN IT FALLS as any ball does (gravity), and bounces.
--   * Struck while he faces the goal line he attacks (straight, or a
--     forward diagonal; the owner: "I should be able to shoot from anywhere
--     in that shot zone... pace coming off the ball if anything, but never
--     height"): it climbs for shot_climb_ticks (kick.shot_jump shapes the
--     climb), fewer from close in so that it is up as it gets to the goal
--     line, then flies level for as long as it would take to get to the
--     back of the net flying straight on (kick.shot_hold_ticks at the
--     most). So
--     distance costs a shot on target only the time it takes and a little
--     pace. One that is not going in, because it was struck wide or is
--     curled away, comes down from there: the goal line itself is never
--     asked (plan 28, the owner: "detect where it would've hit the back of
--     the net and then start to come down naturally"; held until it was
--     over the line, a ball curled along the line glided on and on).
--   * HOW FAR IT CARRIES IS HIS SHOOTING (plan 72; the owner, 29 Nov 2026:
--     "long range shots for players with lower shooting ability should just
--     bounce and stop before goal naturally ... the weird glide in the air
--     is very odd"). Whatever the two above say, it is up no further than
--     M.shot_carry from his foot, the same from anywhere and whichever way
--     he faces; from there gravity has it. (A free kick has its own bar,
--     plan 69, and is not limited.)
--   * Struck square or back (plan 27, the owner: "it should act like I'm
--     shooting towards goal from that square (in terms of power and height
--     and bounce)... albeit in the wrong direction"): the same strike, at
--     the top as far from him as the goal line is, when and at the pace
--     his shot at goal from there would be going in. It gets up by rising
--     all the way (kick.shot_free_rise 1), not by climbing early and
--     flying level as the shot at goal does (0): seen from the side a
--     level ball hovers (plan 24: "the ball just seems to float forever").
--
-- The punt's lift (ball.lift, see ball.lua):
--   A punt is struck with lift, kick.punt_lift times gravity, so it leaves
--   the foot fairly low, climbs as it goes and drops once the lift has
--   gone. The lift fades (ball.lift_decay) and ends at the first bounce,
--   touch, post, net, wall, save or catch.
--
-- State:
--   player.kick_spent, swing_ticks, swing_kind, touch_cooldown, kick_cooldown,
--   watch_ticks (set here, counted down by player.move)
--                    (see player.lua)
--   player.chip_wait THE CHIP: the tick his waiting tap finish is struck on
--                    (absent or 0 = no wait; see player.lua)
--   ball.at_ticks    aftertouch ticks left, 0 = none
--   ball.at_player   id of the kicker whose stick is read
--   ball.at_dir      direction index 1..8 of the kick
--   ball.at_kind     "pass" | "power": which kick it was (only meaningful
--                    while at_ticks > 0)
--   ball.at_curl     rad/s of spin aftertouch has given the last kick so far,
--                    + = to the left of the kick: between minus and plus the
--                    kick's curl limit. Set to 0 by every kick; keeps its
--                    value after the window has closed.
--   ball.at_long, at_full   a header's or a volley's own window and the ticks
--                    of it that give the whole limit (plan 68); absent =
--                    aftertouch.window_ticks for both
--
-- Events:
--   "kick" { player, x, y, z, dir, kind ("pass" | "power": the button),
--            style ("pass" | "finish" | "punt" | "shot": how it was struck),
--            speed (launch speed, m/s), volley (boolean); under the press
--            strike also press, open, grown or settled (true; see THE
--            PRESS STRIKE) }
--   "miss" { player, kind }   a swing ended without meeting the ball
--   THE CHIP: its "kick" event has kind "pass" and style "chip"; and on
--   every second press in the wait that has a chip to make:
--   "chip" { player, keeper (id, or 0), chance (of fooling him; 0 with no
--            keeper), fooled, off (it became the chip), feet (he was on his
--            feet), wide (true when it is going wide: no keeper, no roll) }

local trig = require("match.sim.trig")
local vec = require("match.sim.vec")
local rng = require("match.sim.rng")
local attrs = require("match.sim.attrs")
local events = require("match.sim.events")
local ball = require("match.sim.ball")
local pitch = require("match.sim.pitch")
local dribble = require("match.sim.dribble")
local through = require("match.sim.through")
local seek = require("match.sim.seek")
local chip = require("match.sim.chip")
local head = require("match.sim.head")
local slide = require("match.sim.slide")

local M = {}

local sqrt = math.sqrt
local whole = vec.whole

--- The two kicks. These strings are the `kind` of the "kick" and "miss"
-- events, of player.swing_kind and of ball.at_kind.
M.PASS = "pass"
M.POWER = "power"

--- How a kick is struck (kick.style): the `style` of the "kick" event. A
-- pass is M.PASS here too.
M.FINISH = "finish"
M.PUNT = "punt"
M.SHOT = "shot"
M.CHIP = "chip" -- (plan 67: the second tap in the finish's wait; only ever a "kick" event's style)

--- Add the aftertouch bookkeeping to a ball table.
function M.init_ball(b)
	b.at_ticks = 0
	b.at_player = 0
	b.at_dir = 0
	b.at_ux, b.at_uy = nil, nil
	b.at_kind = M.PASS
	b.at_curl = 0
	b.at_long, b.at_full = nil, nil
	return b
end

--- End any aftertouch window on ball b.
function M.cancel_aftertouch(b)
	b.at_ticks = 0
end

--- ANY WAY (see the header): the line a stick that is not snapped bends the
-- ball against is (ux, uy), the way kicker p faced as he kicked it, where
-- his facing may be off the 8 ways (p.any) and that is not at_dir's own
-- vector; else it is at_dir's. Called wherever at_dir is set.
local function at_line(b, p, ux, uy)
	local d = b.at_dir
	if p.any and ux ~= nil and (ux ~= trig.DIR_X[d] or uy ~= trig.DIR_Y[d]) then
		b.at_ux, b.at_uy = ux, uy
	else
		b.at_ux, b.at_uy = nil, nil
	end
end

M.at_line = at_line

--- True when `kind` names one of the two kicks.
function M.is_kind(kind)
	return kind == M.PASS or kind == M.POWER
end

--- Ticks the button must be down for the power kick (kick.hold_ticks as a
-- whole number, never below 2: at 1 the press tick itself would already be
-- the power kick and no press could be a pass).
function M.hold_ticks(cfg)
	return whole(cfg.kick.hold_ticks, 2)
end

--- Steepest launch allowed: vertical speed as a share of the launch speed
-- (kick.loft_max, kept below 1 so the ball always has some forward speed).
function M.loft_max(cfg)
	return vec.clamp(cfg.kick.loft_max, 0, 0.99)
end

-- The goal player p's team attacks (geom.goals entry), or nil.
local function goal_of(state, team)
	local side = state.teams[team]
	return side and state.geom.goals[side.attacks]
end

--- How player p would strike the ball right now with the given button kick
-- ("pass" | "power"): "pass", "finish", "punt" or "shot". It depends only on
-- where he stands and, for the finish, which way he faces (see the header).
function M.style(state, p, kind)
	local kc = state.cfg.kick
	local g = goal_of(state, p.team)
	if g == nil then
		return (kind == M.POWER) and M.PUNT or M.PASS
	end
	-- how far he is from the goal line he attacks
	local gap = state.geom.half_length - g.side * p.x
	if kind == M.POWER then
		if gap <= state.geom.shot_zone then -- the opposition half, or the whole of a small pitch (pitch.derive)
			return M.SHOT
		end
		return M.PUNT
	end
	local range = kc.finish_range
	if range > 0 and gap >= 0 and g.side * p.fx > 0 and gap * gap + p.y * p.y <= range * range then
		return M.FINISH
	end
	return M.PASS
end

--- Launch speed in m/s of a kick by player p. kind is the button's kick
-- ("pass" | "power"), style how it is struck (kick.style; nil = the plain
-- pass or power kick). kick.power_speed and kick.finish_speed are what a
-- player rated 10 for shooting strikes them at.
function M.launch_speed(cfg, p, kind, style)
	local kc = cfg.kick
	local speed
	if kind == M.POWER then
		speed = kc.power_speed
	elseif style == M.FINISH then
		speed = kc.finish_speed
	else
		speed = kc.pass_speed
	end
	if not (speed >= 0) then
		speed = 0
	end
	-- his shooting rating: HOW HARD he strikes the power kick and the finish,
	-- as a share of a 10's (kick.shooting_5 at a rating of 5, kick.shooting_1 at
	-- a 1; anyone who is not an outfield player has a 5's). A pass is
	-- weighted for the man it is for, whoever plays it.
	if kind == M.POWER or style == M.FINISH then
		local k = kc.shooting_5
		if p ~= nil and p.role == "outfield" then
			k = attrs.of_top(cfg, p.attrs, "shooting", kc.shooting_1, kc.shooting_5)
		end
		if k > 0 then
			speed = speed * k
		end
	end
	return speed
end

--- Loft of a kick: vertical speed as a share of the launch speed, 0 up to
-- kick.loft_max. kind and style as in launch_speed. A shot has none: all of
-- its speed goes along the grass and kick.strike gives it its flight plan.
function M.launch_loft(cfg, kind, style)
	local kc = cfg.kick
	local loft
	if kind == M.POWER then
		loft = (style == M.PUNT) and kc.punt_loft or 0
	elseif style == M.FINISH then
		loft = kc.finish_loft
	else
		loft = kc.pass_loft
	end
	return vec.clamp(loft, 0, M.loft_max(cfg))
end

-- Ticks a ball leaving at `speed` takes to cover `dist` metres along the
-- grass, counted as ball.step flies it (air drag, fixed for each tick): 1
-- to `most`, and `most` when it has not got there by then.
local function ticks_to(state, dist, speed, most)
	local dt, cd = state.dt, state.cfg.ball.air_drag
	local v, d = speed, 0
	for i = 1, most do
		local k = cd * v
		if not (k > 0) then
			k = 0
		end
		local a = -k / (1 + k * dt) * v
		d = d + v * dt + 0.5 * a * dt * dt
		v = v + a * dt
		if d >= dist then
			return i
		end
	end
	return most
end

-- The climb and the level flight of a shot on a flight plan (plans 23, 27
-- and 28), struck from the ball's place at `speed`. Returns the ticks it
-- climbs for and the ticks it then flies level; after them it falls.
--
-- Everything goes by where goal g's line is from here, and when the ball
-- would get there (counted as ball.step flies it, ticks_to).
--   toward > 0: it is struck toward that line, and toward is how much of
--     its way lies that way (g.side * the x of the unit line it leaves on).
--     It climbs for `climb` ticks (kick.shot_climb_ticks), or fewer from
--     close in so that it is up as it would get to the line flying
--     straight on (never fewer than kick.shot_climb_min_ticks, so from
--     right under the bar it goes in still rising). It then flies level
--     until it would be at the back of the net (the owner: "detect where it
--     would've hit the back of the net and then start to come down"),
--     `most` ticks at the most. Curl makes the way a little longer, and the
--     net's depth covers most of that.
--   toward = nil: it is struck square or back. It is at the top when it has
--     gone as far as the goal line is from here, and does not fly level
--     beyond that. `rise` (0..1, kick.shot_free_rise) is how it gets up: 0 =
--     as above, up early and then level; 1 = it climbs all the way.
--
-- carry (m, nil = no limit) is how far his shooting carries it (plan 72,
-- M.shot_carry): however far the line is, it is up no further than that, and
-- from there it falls, bounces and rolls out as any ball does.
local function shot_plan(state, g, toward, speed, climb, most, rise, carry)
	local cfg = state.cfg
	local least = whole(cfg.kick.shot_climb_min_ticks, 1)
	if least > climb then
		least = climb
	end
	-- how far it flies to the line, and from there to the back of the net
	local gap = state.geom.half_length - g.side * state.ball.x
	local line = (gap > 0) and (gap - cfg.ball.radius) or 0
	local past = 0
	if toward ~= nil then
		if toward > 0 then
			line = line / toward
			past = state.geom.goal_depth / toward
		else
			line = 0
		end
	end
	local held = climb + most -- the longest it is up
	if carry ~= nil then
		held = ticks_to(state, carry, speed, held)
	end
	local n = ticks_to(state, line, speed, held)
	if n < least then
		n = least
	end
	local early = (n < climb) and n or climb
	local up = early
	if toward == nil then
		up = whole(early + (n - early) * vec.clamp(rise, 0, 1) + 0.5, 1)
		if up > n then
			up = n
		end
	end
	local last = n
	if past > 0 then
		last = ticks_to(state, line + past, speed, held)
		if last < n then
			last = n
		end
	end
	return up, last - up
end

--- True when the point (a ahead, l to the side) lies in the reach circle that
-- extends `front` ahead of the player's centre and `back` behind it.
function M.in_reach(a, l, front, back)
	if not (front > 0) or not (back >= 0) then
		return false
	end
	local c = (front - back) * 0.5
	local rho = (front + back) * 0.5
	local da = a - c
	return da * da + l * l <= rho * rho
end

--- True when the ball is where player p's foot can strike it right now: in
-- the kick zone, or his own ball anywhere in front of him.
function M.can_reach(state, p)
	local b = state.ball
	if b.held_by ~= 0 or b.in_goal ~= 0 then
		return false
	end
	if (state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0) then
		return false -- out of play, its restart waiting (fixture.lua THE BALL RUNS ON)
	end
	local kc = state.cfg.kick
	if not (b.z <= kc.max_contact_height) then
		return false
	end
	local rx, ry = b.x - p.x, b.y - p.y
	local a = rx * p.fx + ry * p.fy
	if b.owner == p.id and a >= 0 and (p.drag or 0) == 0 then
		return true
	end
	-- (the ball he is still dragging in, dribble.lua HE DRAGS IT IN: only in the
	-- kick zone, as the free ball it has just been)
	local l = p.fx * ry - p.fy * rx
	return M.in_reach(a, l, kc.reach, kc.reach_back)
end

--- How far in m player p's shot is carried (plan 72): kick.shot_carry at a
-- shooting of 10, a share of it below (kick.shot_carry_5, shot_carry_1), the
-- same from anywhere. nil = no limit (a session saved before plan 72).
function M.shot_carry(cfg, p)
	local kc = cfg.kick
	if kc.shot_carry == nil then
		return nil
	end
	local k = kc.shot_carry_5
	if p ~= nil and p.role == "outfield" then
		k = attrs.of_top(cfg, p.attrs, "shooting", kc.shot_carry_1, kc.shot_carry_5)
	end
	return kc.shot_carry * k
end

-- A PUNT NEVER GETS TO THE GOAL LINE (plan 71; the owner, 29 Nov 2026). How
-- far a punt runs in all (flight, bounces and roll) is flown by the real
-- ball model on a scratch ball, along x over open grass: a pitch with its
-- goals and walls out of reach.
local FAR = 1e9
local OPEN = {
	half_length = FAR,
	wall_x = FAR,
	wall_y = FAR,
	post_radius = 0,
	net_y = 0,
	top = 0,
	goals = {
		{ side = -1, kind = pitch.NET, back = FAR, pole_h = 0, pole_d = 0 },
		{ side = 1, kind = pitch.NET, back = FAR, pole_h = 0, pole_d = 0 },
	},
}
local PUNT_TICKS = 900 -- the longest a punt is followed (the shipped ones stop in 210)
local PUNT_TRIES = 12 -- halvings of the pace: to within a centimetre or two
local scratch = { tick = 0, dt = 0, events = {}, ball = ball.new() }

-- The whole run in m of a punt struck at `speed` from the ball's height, or
-- more than `most` as soon as it is that.
local function punt_run(state, speed, loft, lift, most)
	local sb = scratch.ball
	scratch.cfg, scratch.geom, scratch.dt, scratch.tick = state.cfg, OPEN, state.dt, state.tick
	ball.place(sb, 0, 0, state.ball.z)
	sb.vx, sb.vz = speed * sqrt(1 - loft * loft), speed * loft
	sb.lift = lift
	for _ = 1, PUNT_TICKS do
		events.clear(scratch)
		if not ball.step(scratch) or sb.x > most or (sb.vx == 0 and sb.vz == 0 and sb.z == 0) then
			break
		end
	end
	events.clear(scratch)
	scratch.cfg, scratch.geom = nil, nil
	return sb.x
end

-- The pace a punt is struck at: `speed`, or less where it would otherwise
-- run further than the way from the ball to the goal line his side attacks,
-- less kick.punt_short. It goes by the place only, not by the way he faces,
-- so no curl can take a diagonal one there.
local function punt_pace(state, team, speed, loft, lift)
	local g = goal_of(state, team)
	local short = state.cfg.kick.punt_short
	if g == nil or short == nil then -- (nil: a session saved before plan 71)
		return speed
	end
	local most = state.geom.half_length - g.side * state.ball.x - short
	if not (most > 0) then
		return 0
	end
	if punt_run(state, speed, loft, lift, most) <= most then
		return speed
	end
	local lo, hi = 0, speed
	for _ = 1, PUNT_TRIES do
		local v = (lo + hi) * 0.5
		if punt_run(state, v, loft, lift, most) <= most then
			lo = v
		else
			hi = v
		end
	end
	return lo
end

-- How a kick struck from the ball's place flies: style (kick.style), its
-- launch speed and loft, `fx` the x of the striker's facing and `dx` the x
-- of the unit line it leaves on (a shot's are the same). Returns the speed
-- along the grass, the vertical speed, the punt's lift and the shot's
-- flight plan (climb ticks, 0 = no plan; fly_h, fly_jump, fly_hang). Part
-- of M.strike; the press strike (below) grows a ball with it. top_at: the
-- height a shot flies to in place of kick.shot_top (a free kick's bar, plan
-- 69, match/sim/free_kick.lua). carry: how far a shot is carried
-- (M.shot_carry), nil = as far as the goal (a free kick).
local function flight(state, team, style, speed, loft, fx, dx, top_at, carry)
	local cfg = state.cfg
	local kc = cfg.kick
	local b = state.ball
	-- a punt is struck with lift (kick.punt_lift)
	local lift = 0
	if style == M.PUNT then
		lift = kc.punt_lift * cfg.ball.gravity
		if not (lift > 0) then
			lift = 0
		end
		speed = punt_pace(state, team, speed, loft, lift)
	end
	local vz = speed * loft
	local vh = speed * sqrt(1 - loft * loft)
	-- A shot flies a plan: how far it climbs (from where it is struck, so a
	-- volley tops out at the same height), how, and how fast it comes down.
	local climb = 0 -- ticks of the plan's climb, 0 = no plan
	local fly_h, fly_jump, fly_hang = 0, 0, 0
	if style == M.SHOT then
		local g = goal_of(state, team) -- the goal it is struck at
		climb = whole(kc.shot_climb_ticks, 1)
		local top = top_at or kc.shot_top
		if top_at == nil and g.side * fx > 0 then
			-- made to hit the bar (kick.bar_shot, plan 33): it flies higher
			if kc.bar_shot == 1 then
				top = kc.bar_in_top
			elseif kc.bar_shot == 2 then
				top = kc.bar_out_top
			end
		end
		fly_h = top - 2 * cfg.ball.radius - b.z -- up to where the ball's bottom is then
		if not (fly_h > 0) then
			fly_h = 0
		end
		vh = speed -- all of it along the grass
		if b.z + fly_h > 0 then
			-- Up to where the goal is, or would be, and then it falls
			-- under gravity (shot_plan above). Struck while he faces the
			-- goal line he attacks (p.fx; a shot leaves along it exactly)
			-- it is up early and flies level; struck square or back it
			-- rises all the way.
			local most = whole(kc.shot_hold_ticks, 1)
			fly_jump = vec.clamp(kc.shot_jump, 0, 1)
			if g.side * fx > 0 then
				climb, fly_hang = shot_plan(state, g, g.side * dx, speed, climb, most, 0, carry)
			else
				climb, fly_hang = shot_plan(state, g, nil, speed, climb, most, kc.shot_free_rise, carry)
			end
			vz = 2 * fly_jump * fly_h / (climb * state.dt) -- as ball.step will fly it
		else
			climb, vz = 0, 0 -- shot_top is no higher than the ball: along the grass, no plan
		end
	end
	return vh, vz, lift, climb, fly_h, fly_jump, fly_hang
end

--- (For match/sim/free_kick.lua, plan 69: the ordinary shot's own flight,
-- and the count of ticks a shot takes to a distance.)
M.flight = flight
M.ticks_to = ticks_to

-- IN OFF THE BAR, NOW AND THEN (plan 99; the owner, 5 Dec 2026: "how can we
-- integrate so that it happens on occasion? maybe only for players with
-- shooting 6 and up too. not too frequently so it feels special").
--
-- THE ROLL (bar_roll): one rng.float, drawn at the strike and only for a
-- held shot struck toward the goal line he attacks (fx: the x of his facing
-- at the strike), at a goal with a bar and a net (over a wall's painted bar
-- is no goal), by a shooter of kick.bar_min_shooting (1 to 10) or better,
-- with kick.bar_chance above 0 and nothing forced (kick.bar_shot). So a
-- match with the chance at 0, or no such shooter, draws nothing and is as
-- it was. A roll that comes up only marks the ball (ball.bar_wait): the
-- shot leaves the foot as every shot does.
--
-- THE RAISE (bar_raise, from M.aftertouch): when the stick's moment is over
-- (ball.at_ticks has run out, so its bend is all in it) the marked ball is
-- flown on ahead twice, by itself: as it is, and with the rest of its climb
-- taken on up to kick.bar_in_top. Only if it scores BOTH ways, and the
-- raised one off the bar, is the real ball raised. So the roll never takes
-- a goal from him (raised blindly at the strike, a shot bent in off a post
-- met the angle of post and bar instead and stayed out: about 1 goal in
-- 250, plan 99) and never gives him one an untouched ball would not have
-- been. Players and the keeper are NOT in that look ahead: a keeper plays
-- the higher ball as he finds it, and it is harder for him (plan 99, a
-- keeper in, the roll coming up every time: of 1,105 goals 6 were lost to
-- the raise, and 203 shots he would have saved went in). Where the shot
-- goes, how hard and how it bends are never touched. What happens at the bar is the ball's own
-- contact (ball.lua, plan 37).
local function bar_roll(state, p, style, fx)
	local kc = state.cfg.kick
	local chance = kc.bar_chance
	if style ~= M.SHOT or type(chance) ~= "number" or not (chance > 0) or kc.bar_shot == 1 or kc.bar_shot == 2 then
		return false
	end
	local g = goal_of(state, p.team)
	if g == nil or g.kind ~= pitch.NET or not (g.side * fx > 0) then
		return false
	end
	local least = kc.bar_min_shooting
	if type(least) == "number" and attrs.get(state.cfg, p.attrs, "shooting") < (least - 1) / 9 - 1e-9 then
		return false
	end
	return rng.float(state.rng) < chance -- (THE ROLL: the one draw)
end

-- The rest of ball b's climb taken on up to kick.bar_in_top: a new plan from
-- where it is, over the ticks its climb had left, leaving at the upward
-- speed it has now (so nothing jumps), level after for as long as it was
-- going to be. False (and b untouched) when it is not climbing any more, or
-- is already that high.
local function bar_replan(state, b)
	local i = b.fly_n - 1
	local left = b.fly_up - i
	local h = state.cfg.kick.bar_in_top - 2 * state.cfg.ball.radius - b.z
	if not (b.fly_n > 0) or not (left >= 2) or not (h > 0) then
		return false
	end
	local jump = b.vz * left * state.dt / (2 * h)
	b.fly_n, b.fly_h, b.fly_up, b.fly_jump = 1, h, left, vec.clamp(jump, 0, 1)
	return true
end

-- Scratch for the look ahead, rewritten before every read.
local bar_scratch = { tick = 0, dt = 0, events = {}, ball = ball.new() }
local BAR_AHEAD = 240 -- ticks: a shot is in, out or dead well inside this

-- Ball b flown on by itself (raised first, if asked). Returns whether it
-- ends in a goal, and whether it met the bar on the way.
local function bar_ahead(state, b, raised)
	local sc = bar_scratch
	local sb = sc.ball
	sb.x, sb.y, sb.z = b.x, b.y, b.z
	sb.vx, sb.vy, sb.vz = b.vx, b.vy, b.vz
	sb.spin, sb.lift = b.spin, b.lift
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang
	sb.fly_dn, sb.fly_drop = b.fly_dn, b.fly_drop
	sb.bend, sb.bend_i, sb.bend_n, sb.bend_late = b.bend, b.bend_i, b.bend_n, b.bend_late
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by, sb.owner = b.last_touch, b.rebound, 0, 0, 0
	sb.net_goal, sb.net_panel, sb.net_held, sb.net_back = 0, 0, 0, 0
	sb.net_a, sb.net_b, sb.net_depth, sb.net_vel, sb.net_peak = 0, 0, 0, 0, 0
	sb.net_grip, sb.net_ua, sb.net_ub, sb.net_uva, sb.net_uvb = 0, 0, 0, 0, 0
	sb.net_p2, sb.net_g2, sb.net_d2, sb.net_v2, sb.net_k2, sb.net_h2 = 0, 0, 0, 0, 0, 0
	sc.cfg, sc.geom, sc.dt, sc.tick = state.cfg, state.geom, state.dt, state.tick
	if raised and not bar_replan(sc, sb) then
		return false, false
	end
	local bar = false
	-- (past the back of the nets it cannot be a goal any more; a ball just
	-- over the line under the bar is not yet "in" for a tick or two)
	local dead = state.geom.half_length + (state.geom.goal_depth or 0) + 1
	for k = 1, BAR_AHEAD do
		local evs = sc.events
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		sc.tick = state.tick + k
		if not ball.step(sc) then
			return false, bar
		end
		for e = 1, #evs do
			if evs[e].type == "post" and evs[e].part == "bar" then
				bar = true
			end
		end
		if sb.in_goal ~= 0 then
			return true, bar
		end
		if sb.x > dead or sb.x < -dead or (sb.vx == 0 and sb.vy == 0 and sb.vz == 0 and sb.z <= 0) then
			return false, bar
		end
	end
	return false, bar
end

-- The marked ball, once the stick's moment is over (see above).
local function bar_raise(state)
	local b = state.ball
	b.bar_wait = nil
	if not (b.fly_n > 0) or b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 or b.rebound ~= 0 then
		return
	end
	if not bar_ahead(state, b, false) then
		return -- it was not going in: it is left as it is
	end
	local goal, bar = bar_ahead(state, b, true)
	if goal and bar then
		bar_replan(state, b)
	end
end

----------------------------------------------------------------------------
-- THE CHIP (see the header; plan 67)
----------------------------------------------------------------------------

-- Is player p's pad a person's? In the kick-about every pad is; in the team
-- match only a pad a person's controller drives (state.control), never a
-- brain's.
local function person(state, p)
	if state.pads[p.slot] == nil then
		return false
	end
	local control = state.control
	if control == nil then
		return true
	end
	for c = 1, #control do
		if control[c].player == p.id then
			return true
		end
	end
	return false
end

-- May a press on player p's pad be a header or a volley (head.lua)? A
-- person's always; a brain's too with fixture.cpu_heads 1 (plan 81: the
-- computer's men head and volley through the same press, the same code and
-- the same ratings). 0 or absent: a person's only, as before.
local function heads(state, p)
	if person(state, p) then
		return true
	end
	-- THE COMPUTER'S MEN NEVER HEAD OR VOLLEY A THROUGH BALL in flight, low
	-- or lofted, their own side's or the other's (plan 84; the owner, 1 Dec
	-- 2026: only a person's man heads one). A later "world class" level
	-- would let them here.
	local fx = state.fixture
	if fx ~= nil and fx.pass_by ~= 0 and (fx.pass_thru or 0) ~= 0 then
		return false
	end
	local fc = state.cfg.fixture
	local on = fc ~= nil and fc.cpu_heads
	return type(on) == "number" and on >= 1 and state.pads[p.slot] ~= nil
end

--- Player p strikes the ball with one of the two kicks, wherever it is.
-- kind is "pass" or "power" (anything else is a pass); how it is struck
-- follows from where he stands (kick.style), unless `style` is given (THE
-- CHIP: the finish that waited is the finish it was judged at the release).
-- kick.step calls this at the moment of contact; AI code may call it
-- directly after its own reach test (kick.can_reach). Returns the "kick"
-- event.
function M.strike(state, p, kind, style)
	local cfg = state.cfg
	local kc = cfg.kick
	local b = state.ball
	if kind ~= M.POWER then
		kind = M.PASS
	end
	if style == nil then
		style = M.style(state, p, kind)
	end
	local speed = M.launch_speed(cfg, p, kind, style)
	local loft = M.launch_loft(cfg, kind, style)
	local passing = attrs.get(cfg, p.attrs, "passing")
	local err = (kc.error_base + kc.error_control * (1 - passing)) * rng.tri(state.rng)
	local dx, dy = p.fx, p.fy
	if style ~= M.SHOT and style ~= M.FINISH then
		dx, dy = vec.rotate_tan(dx, dy, err)
	end
	-- A shot or a finish leaves EXACTLY the way he faces, whatever error_* and
	-- his passing say (AGENTS.md section 2: no roll may aim or spoil a shot).
	-- The rng.tri draw above is still made for them and thrown away, so that
	-- every later draw (passes, punts, keeper parries) in a replay is the same.
	local volley = b.z > 0 or b.vz ~= 0
	local vh, vz, lift, climb, fly_h, fly_jump, fly_hang = flight(state, p.team, style, speed, loft, p.fx, dx, nil, M.shot_carry(cfg, p))

	if b.owner ~= 0 then
		-- his own ball simply leaves him; anyone else's is knocked off its owner
		dribble.release(state, (b.owner == p.id) and "kick" or "contact")
	end
	ball.launch(b, dx * vh, dy * vh, vz, 0, p.id)
	b.lift = lift
	if climb > 0 then
		b.fly_n = 1
		b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = fly_h, climb, fly_jump, fly_hang
	end
	b.at_ticks = whole(cfg.aftertouch.window_ticks, 0)
	b.at_player = p.id
	b.at_dir = p.dir
	at_line(b, p, p.fx, p.fy) -- (a kick aimed for him off his facing: its caller says his facing after)
	b.at_kind = kind
	b.at_curl = 0
	b.at_long, b.at_full = nil, nil
	if climb > 0 and bar_roll(state, p, style, p.fx) then
		b.bar_wait = 1 -- (in off the bar, now and then: plan 99)
	end
	p.touch_cooldown = whole(kc.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	if (kind == M.POWER or style == M.FINISH) and (p.run_lock or 0) == 0 then
		-- He stops on the spot and watches it go (player.move runs the count).
		-- Not while a keeper's dive at feet has locked his run (plan 65,
		-- player.lua THE KEEPER HAS HIM): he runs on into the keeper.
		local watch = whole(kc.watch_ticks, 0)
		if watch > 0 then
			p.watch_ticks = watch
			p.speed, p.vx, p.vy = 0, 0, 0
		end
	end

	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = p.dir
	e.kind = kind
	e.style = style
	e.speed = speed
	e.volley = volley
	return e
end

--- Open a swing of the given kind: live on this tick and for
-- swing_window_ticks more. (kick.step's own; the team match's
-- match/sim/control.lua also opens one for a press it carries over a
-- hand-over: THE REMEMBERED PRESS there.)
function M.swing(state, p, kind)
	p.swing_kind = kind
	p.swing_ticks = whole(state.cfg.kick.swing_window_ticks, 0) + 1
end
local swing = M.swing

----------------------------------------------------------------------------
-- THE PRESS STRIKE (see the header): a person's press in the team match
-- with kick.press_strike = 1. Its state is the controller's (state.control
-- [c], match/sim/control.lua), so a match nobody plays in carries none.
----------------------------------------------------------------------------

--- What a controller's press is doing (ctl.ps).
M.PS_NONE = 0 -- nothing: the button code is today's
M.PS_SWING = 1 -- the press's swing is open, the button still down, the ball not yet met
M.PS_PUNT = 2 -- struck as the tap pass; may still grow into the punt
M.PS_SHOT = 3 -- struck along his facing at pass pace; grows into the shot, or is settled as the pass or the finish
M.PS_THROW = 4 -- a throw-in thrown on the press as the tap throw; may grow into the hold throw (restart.lua)

--- Add the press strike's fields to a controller table (control.setup).
function M.init_press(ctl)
	ctl.ps = M.PS_NONE
	ctl.ps_dir, ctl.ps_fx, ctl.ps_fy = 0, 0, 0 -- his facing at the strike
	ctl.ps_hx, ctl.ps_hy = 0, 0 -- where he stood at the strike
	ctl.ps_bx, ctl.ps_by = 0, 0 -- where the ball was struck from
	ctl.ps_n = 0 -- PS_THROW: ticks the button has been down since the press
	ctl.ps_rs = 0 -- 1 = this press took a restart: it goes on over the taking (see the header)
	ctl.tps = 0 -- the through ball: 1 = the low ball struck on the press, may grow into the high ball (through.lua)
	ctl.tps_q = 0 -- the team-mate the high ball is for, judged at the strike (0 = nobody)
	ctl.tps_dir, ctl.tps_fx, ctl.tps_fy = 0, 0, 0 -- his facing at the through ball's strike
	return ctl
end

--- Is controller ctl's press under the press strike still going on (a ball
-- struck on it that may yet grow or be settled, a swing waiting, a throw)?
function M.press_live(ctl)
	return (ctl.ps ~= nil and ctl.ps ~= M.PS_NONE) or (ctl.tps ~= nil and ctl.tps ~= 0)
end

--- Do controller ctl's buttons go on counting over a restart its press has
-- taken (the let-go and rule 20's lock; see RESTARTS in the header)? Not
-- for a throw: restart.lua reads that press from the frame itself.
function M.press_carried(ctl)
	return ctl.ps_rs == 1 and (ctl.ps == M.PS_PUNT or ctl.ps == M.PS_SHOT or ctl.tps == 1)
end

--- The controller driving player p under the press strike (kick.press_strike
-- = 1), or nil: the button code is today's (no key, a brain's pad).
function M.person_ctl(state, p)
	if state.cfg.kick.press_strike ~= 1 then
		return nil
	end
	local control = state.control
	if control == nil then
		return nil
	end
	for c = 1, #control do
		local ctl = control[c]
		if ctl.player == p.id then
			return ctl
		end
	end
	return nil
end

--- MY MEN WAIT FOR ME (plan 82 A; the owner, 1 Dec 2026: "players own team
-- player should never shoot or pass autonomously"): is p an outfield man of
-- a side a person plays for whom no person drives now (the computer runs
-- him)? His kick button and Triangle then play no ball (M.step): a press of
-- his is a sliding tackle or nothing, or a clearance headed or volleyed in
-- his own box (head.begin, fixture.mates_clear); with the ball at his feet
-- his frame is neutral (control.lua). A side with no person: never.
function M.waits(state, p)
	local control = state.control
	if control == nil or p.role ~= "outfield" then
		return false
	end
	local side = false
	for c = 1, #control do
		local ctl = control[c]
		if ctl.player == p.id and ctl.kp ~= 1 and ctl.kp ~= 2 then
			return false -- (a person whose stick is his keeper's has left his man to his brain: control.lua)
		end
		if ctl.team == p.team then
			side = true
		end
	end
	return side
end

-- A stand-in for the striker as he was at the strike (kick.style reads team,
-- x, y and fx only). Scratch, rewritten before every read.
local proxy = { team = 0, x = 0, y = 0, fx = 0, fy = 0 }

local function as_struck(p, ctl)
	proxy.team, proxy.x, proxy.y, proxy.fx, proxy.fy = p.team, ctl.ps_hx, ctl.ps_hy, ctl.ps_fx, ctl.ps_fy
	return proxy
end

-- The controller whose press player p's kick button follows this tick under
-- the press strike, or nil (today's code): only with kick.press_strike = 1,
-- only for a player a person drives, and a new press only while no restart
-- is pending, or by the taker of a corner or kick-off on his spot (RESTARTS
-- in the header; the only button a pending restart lets through).
-- A throw (PS_THROW) is restart.lua's, never this button's.
local function press_ctl(state, p, pad)
	local control = state.control
	if control == nil then
		return nil
	end
	for c = 1, #control do
		local ctl = control[c]
		if ctl.player == p.id then
			if ctl.ps ~= M.PS_NONE and ctl.ps ~= M.PS_THROW then
				return ctl
			end
			if pad.kick_pressed then
				local r = state.fixture and state.fixture.restart
				if r == nil or (r.taker == p.id and r.stage == "ready" and r.kind ~= "throw_in") then
					return ctl
				end
			end
			return nil
		end
	end
	return nil
end

--- Is the ball still the kick p struck on the press: nobody else has touched
-- it, it has not come back off anything, gone out, in or into hands?
function M.still_his(state, p)
	local b = state.ball
	return b.last_touch == p.id and b.rebound == 0 and b.owner == 0 and b.held_by == 0 and b.in_goal == 0
end
local still_his = M.still_his

-- The "kick" event of a press strike's ball as it is now.
local function emit_kick(state, p, dir, kind, style, speed, volley)
	local b = state.ball
	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = dir
	e.kind = kind
	e.style = style
	e.speed = speed
	e.volley = volley
	return e
end

-- Open the kicker's aftertouch window on the ball, as a strike does. (ux,
-- uy): the way he faced as he kicked it, if that is not his facing now
-- (ANY WAY: at_line).
local function open_aftertouch(state, p, dir, kind, ux, uy)
	local b = state.ball
	b.at_ticks = whole(state.cfg.aftertouch.window_ticks, 0)
	b.at_player = p.id
	b.at_dir = dir
	at_line(b, p, ux or p.fx, uy or p.fy)
	b.at_kind = kind
	b.at_curl = 0
	b.at_long, b.at_full = nil, nil
end

--- A header or a volley (head.lua, plan 68): its aftertouch, just opened, is
-- read for `window` ticks, and `full` ticks of a side give the whole limit.
function M.long_aftertouch(b, window, full)
	b.at_ticks, b.at_long, b.at_full = window, window, full
end

-- He stops on the spot and watches it go (as a strike does after a power
-- kick or a finish).
local function watch(state, p)
	local w = whole(state.cfg.kick.watch_ticks, 0)
	if w > 0 then
		p.watch_ticks = w
		p.speed, p.vx, p.vy = 0, 0, 0
	end
end

--- THE KEEPER'S PUNT (team match, plan 60: fixture.keeper_yours; keeper.lua
-- THE KEEPER'S BALL IS YOURS). Keeper p, who has just let go of the ball
-- (it is placed in front of him, in nobody's hands), kicks it out of his
-- hands: the punt (kick.power_speed, kick.punt_loft, kick.punt_lift)
-- exactly along his facing, with no error and no draw, and the aftertouch
-- of a power kick open on it, so the person's stick bends it as it bends
-- any held kick (curl below reads his stick from the controller: a keeper
-- has no pad). Returns its launch speed. The caller emits the event.
function M.punt_from_hands(state, p)
	local cfg = state.cfg
	local b = state.ball
	local speed = M.launch_speed(cfg, p, M.POWER, M.PUNT)
	local loft = M.launch_loft(cfg, M.POWER, M.PUNT)
	local vh, vz, lift = flight(state, p.team, M.PUNT, speed, loft, p.fx, p.fx)
	ball.launch(b, p.fx * vh, p.fy * vh, vz, 0, p.id)
	b.lift = lift
	open_aftertouch(state, p, p.dir, M.POWER)
	return speed
end

local press_aims -- (below: THE OPEN BALL GOES TO ITS MAN AT ONCE)

-- Case B's strike: the ball leaves along his facing at the tap's pace,
-- unaimed and with no aftertouch, so that a shot grown from it is still
-- exactly on his facing. Makes the one draw a strike makes (M.strike),
-- thrown away. Returns the "kick" event.
local function launch_open(state, p)
	local cfg = state.cfg
	local kc = cfg.kick
	local b = state.ball
	local speed = M.launch_speed(cfg, p, M.PASS, M.PASS)
	local loft = M.launch_loft(cfg, M.PASS, M.PASS)
	rng.tri(state.rng) -- one press, one draw, as M.strike
	local volley = b.z > 0 or b.vz ~= 0
	local vz = speed * loft
	local vh = speed * sqrt(1 - loft * loft)
	if b.owner ~= 0 then
		dribble.release(state, (b.owner == p.id) and "kick" or "contact")
	end
	ball.launch(b, p.fx * vh, p.fy * vh, vz, 0, p.id)
	b.lift = 0
	open_aftertouch(state, p, p.dir, M.PASS)
	b.at_ticks = 0 -- none until it is settled
	p.touch_cooldown = whole(kc.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	return emit_kick(state, p, p.dir, M.PASS, M.PASS, speed, volley)
end

-- THE OPEN BALL GOES TO ITS MAN AT ONCE (team match, kick.press_aim; the
-- owner, 26 Nov 2026: "The single tap to pass, still doesn't feel quick
-- enough ... the lag between tapping the button and seeing it leave the
-- players foot"). Case B's ball leaves along his facing and is only turned
-- to its man when the button comes up, 6 or 7 ticks later on the owner's
-- taps. With press_aim, when there is a team-mate the tap would find, the
-- press is that tap pass at once, and it stays the pass (a hold does
-- nothing more; until plan 56 a hold still grew it into the shot, from
-- where the ball had got to): 1 = only when a shot along his facing could
-- not be on target (his facing's line does not meet the goal line he
-- attacks within kick.press_aim_wide of the goal's middle); 2 = always.
-- Never when the tap there is the finish. With nobody to find the ball
-- leaves along his facing as before (a hold grows it into the shot along
-- that same line). Key absent or 0: as before.
function press_aims(state, p)
	local cfg = state.cfg
	local mode = cfg.kick.press_aim
	if type(mode) ~= "number" or mode < 1 or cfg.pass == nil or state.fixture == nil then
		return false
	end
	if M.style(state, p, M.PASS) == M.FINISH then
		return false
	end
	if mode >= 2 then
		return true
	end
	local geom = state.geom
	local ax = geom.goals[state.teams[p.team].attacks].side
	local along = p.fx * ax
	if not (along > 0) then
		return true -- facing level with or away from the goal line
	end
	local b = state.ball
	local y = b.y + p.fy * (geom.half_length - ax * b.x) / along
	local wide = cfg.kick.press_aim_wide
	if type(wide) ~= "number" then
		wide = geom.goal_half_width
	end
	return y > wide or y < -wide
end

-- The press's swing meets the ball while the button is down: strike it now.
-- Where a hold would be the shot (or the tap the finish): case B,
-- launch_open; else case A, the tap pass exactly as a tap is struck.
-- `stay` (THE HELD KICK IS ALWAYS STRUCK FROM HIS FEET): the tap pass to
-- the man he faces, and it stays the pass.
local function press_strike(state, p, ctl, stay)
	local b = state.ball
	ctl.ps_dir, ctl.ps_fx, ctl.ps_fy = p.dir, p.fx, p.fy
	ctl.ps_hx, ctl.ps_hy = p.x, p.y
	ctl.ps_bx, ctl.ps_by = b.x, b.y
	local e
	if stay then
		e = seek.strike(state, p, M)
		ctl.ps = M.PS_NONE
		p.kick_spent = 1 -- the rest of the press does nothing
	elseif M.style(state, p, M.POWER) == M.SHOT or M.style(state, p, M.PASS) == M.FINISH then
		if press_aims(state, p) and seek.pick(state, p, p.fx, p.fy, b.x, b.y, 0) ~= nil then
			-- THE OPEN BALL GOES TO ITS MAN AT ONCE (kick.press_aim): there is
			-- a team-mate the tap finds, so this press is the tap pass, struck
			-- now exactly as a tap is, and it STAYS the pass: a hold does not
			-- make a shot of a ball that is on its way to a man (plan 56; the
			-- owner on rig session 13's flag 1: "this seemed to start as a
			-- pass and then morph in to a curled shot ... it has back fired
			-- royally", and 27 Nov 2026: "the shooting / passing conflation ...
			-- is a big regression"). The rest of the press does nothing.
			e = seek.strike(state, p, M)
			ctl.ps = M.PS_NONE
			p.kick_spent = 1
		else
			e = launch_open(state, p)
			e.open = true -- not yet a pass or a shot: fixture.lua counts neither
			ctl.ps = M.PS_SHOT
		end
	else
		if state.cfg.pass ~= nil then
			e = seek.strike(state, p, M)
		else
			e = M.strike(state, p, M.PASS)
		end
		ctl.ps = M.PS_PUNT
	end
	e.press = true
	-- a corner or kick-off taken on the press: the press goes on over the
	-- taking (RESTARTS in the header)
	ctl.ps_rs = (state.fixture ~= nil and state.fixture.restart ~= nil) and 1 or 0
end

-- The hold timer ran out with the ball still his kick: it grows into the
-- power kick. Case B: the shot, on his facing at the strike, from where the
-- ball is now. Case A: the punt along the line the ball is on. No draw (the
-- strike made it), but for the shot's own: in off the bar, now and then
-- (bar_roll above, plan 99).
local function grow(state, p, ctl)
	local cfg = state.cfg
	local b = state.ball
	local style = M.style(state, as_struck(p, ctl), M.POWER)
	local dx, dy = ctl.ps_fx, ctl.ps_fy
	if ctl.ps == M.PS_PUNT then
		local h = sqrt(b.vx * b.vx + b.vy * b.vy)
		if h > 0 then
			dx, dy = b.vx / h, b.vy / h
		end
	end
	local speed = M.launch_speed(cfg, p, M.POWER, style)
	local loft = M.launch_loft(cfg, M.POWER, style)
	local volley = b.z > 0 or b.vz ~= 0
	local vh, vz, lift, climb, fly_h, fly_jump, fly_hang = flight(state, p.team, style, speed, loft, ctl.ps_fx, dx, nil, M.shot_carry(cfg, p))
	ball.launch(b, dx * vh, dy * vh, vz, 0, p.id)
	b.lift = lift
	if climb > 0 then
		b.fly_n = 1
		b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = fly_h, climb, fly_jump, fly_hang
	end
	open_aftertouch(state, p, ctl.ps_dir, M.POWER, ctl.ps_fx, ctl.ps_fy)
	if climb > 0 and bar_roll(state, p, style, ctl.ps_fx) then
		b.bar_wait = 1 -- (in off the bar, now and then: plan 99)
	end
	watch(state, p)
	local e = emit_kick(state, p, ctl.ps_dir, M.POWER, style, speed, volley)
	e.grown = true
end

-- Case B let go before the timer ran out: it is the tap. The finish keeps
-- its line and takes the finish's pace; the pass is aimed as seek.lua would
-- have aimed it (the team-mate judged from where he stood and faced at the
-- strike, the ball pointed from where it is now), or rolls on into space.
local function settle(state, p, ctl)
	local cfg = state.cfg
	local b = state.ball
	local volley = b.z > 0 or b.vz ~= 0
	local e
	if M.style(state, as_struck(p, ctl), M.PASS) == M.FINISH then
		local speed = M.launch_speed(cfg, p, M.PASS, M.FINISH)
		local loft = M.launch_loft(cfg, M.PASS, M.FINISH)
		local vh = speed * sqrt(1 - loft * loft)
		ball.launch(b, ctl.ps_fx * vh, ctl.ps_fy * vh, speed * loft, 0, p.id)
		open_aftertouch(state, p, ctl.ps_dir, M.PASS, ctl.ps_fx, ctl.ps_fy)
		watch(state, p)
		e = emit_kick(state, p, ctl.ps_dir, M.PASS, M.FINISH, speed, volley)
	else
		local q, ux, uy, sp
		if cfg.pass ~= nil then
			q, ux, uy, sp = seek.reaim(state, M, p, ctl.ps_hx, ctl.ps_hy, ctl.ps_fx, ctl.ps_fy, ctl.ps_bx, ctl.ps_by)
		end
		if q ~= nil then
			local loft = M.launch_loft(cfg, M.PASS, M.PASS)
			local vh = sp * sqrt(1 - loft * loft)
			b.vx, b.vy = ux * vh, uy * vh -- (its rise, if any, kept: it is on its way)
			M.cancel_aftertouch(b) -- no stick on a ball played to a man
			e = emit_kick(state, p, ctl.ps_dir, M.PASS, M.PASS, sp, volley)
			e.to = q.id
			e.sought = true
		else
			-- into space: today's pass into space, its stick from now
			open_aftertouch(state, p, ctl.ps_dir, M.PASS, ctl.ps_fx, ctl.ps_fy)
			e = emit_kick(state, p, ctl.ps_dir, M.PASS, M.PASS, sqrt(b.vx * b.vx + b.vy * b.vy), volley)
		end
	end
	e.settled = true
end

-- The kick button of a press under the press strike (kick.step, before the
-- swing). ctl is the person's controller (press_ctl).
local function press_button(state, p, pad, ctl)
	local hold = M.hold_ticks(state.cfg)
	if pad.kick_pressed then
		-- a new press (any earlier one was let go of, and with that settled)
		if ctl.ps == M.PS_SHOT and still_his(state, p) then
			settle(state, p, ctl)
		end
		p.swing_ticks = 0
		p.kick_spent = 0
		swing(state, p, M.PASS)
		ctl.ps = M.PS_SWING
		return
	end
	if ctl.ps == M.PS_SWING then
		if p.swing_ticks == 0 then
			ctl.ps = M.PS_NONE -- the swing was closed for him (a restart)
		elseif pad.kick then
			if pad.kick_ticks >= hold then
				-- held to the power kick before the ball could be met: today's
				-- power swing, from now
				ctl.ps = M.PS_NONE
				p.kick_spent = 1
				swing(state, p, M.POWER)
			end
			-- else the swing stays open, waiting for the ball
		else
			-- let go before the ball could be met: today's tap swing, from now
			ctl.ps = M.PS_NONE
			p.kick_spent = 0
			if pad.kick_released then
				swing(state, p, M.PASS)
			else
				p.swing_ticks = 0
			end
		end
		return
	end
	-- the ball struck on the press, waiting on the hold timer
	if not still_his(state, p) then
		ctl.ps = M.PS_NONE -- taken, touched, out or back off something: it stays what it was
		if pad.kick then
			p.kick_spent = 1 -- the rest of this press does nothing
		end
		return
	end
	if pad.kick then
		if pad.kick_ticks >= hold then
			grow(state, p, ctl)
			ctl.ps = M.PS_NONE
			p.kick_spent = 1
		end
		return
	end
	if ctl.ps == M.PS_SHOT then
		settle(state, p, ctl)
	end
	ctl.ps = M.PS_NONE
	p.kick_spent = 0
end

-- THE SHOT IS STRUCK FROM HIS FEET (the header; kick.shot_from_feet): is a
-- new press by p, here and now, the kick-about's button and not a press
-- strike? Where a hold would be the shot or the tap the finish, in open
-- play: 1 = while he faces the goal line he attacks, 2 = always.
local function from_feet(state, p)
	local mode = state.cfg.kick.shot_from_feet
	if type(mode) ~= "number" or mode < 1 then
		return false
	end
	if state.fixture ~= nil and state.fixture.restart ~= nil then
		return false
	end
	if M.style(state, p, M.POWER) ~= M.SHOT and M.style(state, p, M.PASS) ~= M.FINISH then
		return false
	end
	if mode >= 2 then
		return true
	end
	local ax = state.geom.goals[state.teams[p.team].attacks].side
	return p.fx * ax > 0
end

-- THE HELD KICK IS ALWAYS STRUCK FROM HIS FEET (the header;
-- kick.hold_from_feet): the press's swing by p has met the ball. Nil: the
-- key is off (or a restart is pending): the press strike as it was. True:
-- nobody is in the funnel of the way he faces (or the tap here is the
-- finish): nothing leaves, the rest of this press is the kick-about's
-- button. False: the man he faces gets the tap pass now, and it stays the
-- pass; never with hold_from_feet 2 (A HOLD IS NEVER A PASS).
local function hold_feet(state, p)
	local mode = state.cfg.kick.hold_from_feet
	if type(mode) ~= "number" or mode < 1 or state.cfg.pass == nil then
		return nil
	end
	if state.fixture == nil then
		return nil
	end
	if state.fixture.restart ~= nil then
		-- A corner and the kick-off (plan 62; the owner, 28 Nov 2026:
		-- "cornwrs agould stay at feet until decided. as sgould lick off"):
		-- with fixture.restart_yours nothing leaves on the press, ever; the
		-- whole press is the kick-about's button. Without it: as before.
		local yours = state.cfg.fixture.restart_yours
		if type(yours) == "number" and yours >= 1 then
			return true
		end
		return nil
	end
	if mode >= 2 or M.style(state, p, M.PASS) == M.FINISH then
		return true
	end
	local b = state.ball
	return seek.pick_funnel(state, p, p.fx, p.fy, b.x, b.y) == nil
end

--- Controller ctl hands over the player p it drove (control.assign): his
-- press is over. A ball struck on the press that has not grown stays the
-- tap (case B settled now); an open press swing closes.
function M.press_handover(state, p, ctl)
	p.chip_wait = nil -- (THE CHIP: a finish waiting for a second tap goes with the press)
	if ctl.ps == M.PS_SWING then
		p.swing_ticks = 0
	elseif ctl.ps == M.PS_SHOT and still_his(state, p) then
		settle(state, p, ctl)
	end
	ctl.ps = M.PS_NONE -- (a throw stays the tap throw, a through ball the low ball)
	if ctl.tps ~= nil then
		ctl.tps = 0
	end
end

--- Open the kicker's aftertouch window on the ball, as a strike does (the
-- through ball grown into the high ball, through.lua).
M.open_aftertouch = open_aftertouch

----------------------------------------------------------------------------
-- THE CHIP: the second press (see the header; plan 67)
----------------------------------------------------------------------------

-- The player with id `id`, or nil.
local function player_of(state, id)
	local p = state.players[id]
	if type(p) == "table" and p.id == id then
		return p
	end
	return nil
end

-- The keeper defending goal gi, if he plays (keeper.active), or nil.
local function keeper_of(state, gi)
	if not (state.cfg.keeper.active > 0) then
		return nil
	end
	local players = state.players
	for i = 1, #players do
		local k = players[i]
		if k.role == "keeper" and k.k_goal == gi then
			return k
		end
	end
	return nil
end

-- THE CHIP'S OWN ZONE (kick.chip_range; the owner, 28 Nov 2026, of a double
-- tap 12 m from the middle of the goal, a metre outside the finish zone:
-- "This should have been a chip but instead was like a weird prod and then
-- low shot": the first tap was a pass, and the second struck that pass as a
-- finish). Is p where a tap waits for a second tap? In the finish zone, or
-- facing the goal line within kick.chip_range of the middle of the goal he
-- attacks (wider than the finish zone, so the double tap can be begun
-- before the keeper, who comes out in the finish zone, is on him). In the
-- band between the two a lone tap is still the pass, struck as the wait
-- runs out. chip_range absent, 0 or inside finish_range: the finish zone
-- alone.
local function chip_zone(state, p)
	if M.style(state, p, M.PASS) == M.FINISH then
		return true
	end
	local range = state.cfg.kick.chip_range
	if type(range) ~= "number" or not (range > 0) then
		return false
	end
	local g = goal_of(state, p.team)
	if g == nil then
		return false
	end
	local gap = state.geom.half_length - g.side * p.x
	return gap >= 0 and g.side * p.fx > 0 and gap * gap + p.y * p.y <= range * range
end

-- Does the release of p's tap start the finish's wait (THE FINISH WAITS
-- FOR THE SECOND TAP in the header)? A person's pad, kick.chip_ticks above
-- 0, open play, the tap here and now the finish, and the ball his at his
-- feet.
local function chip_waits(state, p)
	if chip.window(state.cfg) < 1 or state.penalty ~= nil then
		return false
	end
	if state.fixture ~= nil and state.fixture.restart ~= nil then
		return false
	end
	if state.ball.owner ~= p.id or not person(state, p) then
		return false
	end
	return chip_zone(state, p) and M.can_reach(state, p)
end

-- p's second press in the wait: the chip, struck from his feet (see the
-- header), or the plain finish when there is no chip from here or the
-- keeper, off his feet, has read it.
local function chip_strike(state, p)
	local cfg = state.cfg
	local b = state.ball
	local side = state.teams[p.team]
	local gi = side and side.attacks
	local vh, vz, fly_h, up, jump
	if gi ~= nil and state.geom.goals[gi] ~= nil then
		vh, vz, fly_h, up, jump = chip.flight(state, gi, b.x, b.y, b.z, p.fx, p.fy)
	end
	if vh == nil then
		M.strike(state, p, M.PASS) -- no chip from here: the finish (in the chip's band outside the finish zone, the pass), no roll
		return
	end
	local k = keeper_of(state, gi)
	-- WIDE: a chip whose line passes outside the post is nothing to the
	-- keeper (the owner, 29 Nov 2026: "No need to dive if someone chips it
	-- off the pitch!"). No roll, it is struck in full, as with no keeper
	-- there, and the ball is marked so that he does not dive at it.
	local wide = k ~= nil and chip.wide(state, gi, b.x, b.y, p.fx, p.fy)
	local wk = nil
	if wide then
		wk, k = k, nil
	end
	local fooled, feet, chance = false, false, 0
	if k ~= nil then
		chance = chip.chance(cfg, p, k)
		fooled = rng.float(state.rng) < chance -- (THE ROLL: the one draw)
		feet = chip.on_feet(k)
	end
	local off = k == nil or feet or fooled
	local e = events.emit(state, "chip")
	e.player = p.id
	e.keeper = k and k.id or 0
	e.chance = chance
	e.fooled = fooled
	e.off = off
	e.feet = feet
	if wide then
		e.wide = true
	end
	if not off then
		M.strike(state, p, M.PASS) -- read, and he is off his feet: the plain finish (the pass, outside the finish zone)
		return
	end
	if k ~= nil and feet and not fooled and type(cfg.kick.chip_read_top) == "number" then
		-- READ, on his feet: the chip is under-hit (kick.chip_read_top), low
		-- enough for him to claim with a small jump where he stands (the
		-- owner, 28 Nov 2026: "he should instead jump up where he is to
		-- claim it"). The roll is the chip's own; nothing else is changed.
		local a, b2, c, d, e2 = chip.flight(state, gi, b.x, b.y, b.z, p.fx, p.fy, cfg.kick.chip_read_top)
		if a ~= nil then
			vh, vz, fly_h, up, jump = a, b2, c, d, e2
		end
	end
	local volley = b.z > 0 or b.vz ~= 0
	if b.owner ~= 0 then
		dribble.release(state, (b.owner == p.id) and "kick" or "contact")
	end
	ball.launch(b, p.fx * vh, p.fy * vh, vz, 0, p.id)
	b.lift = 0
	b.fly_n = 1
	b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = fly_h, up, jump, 0 -- (up, then gravity: no level flight)
	open_aftertouch(state, p, p.dir, M.PASS)
	b.at_ticks = 0 -- no aftertouch on the chip
	p.touch_cooldown = whole(cfg.kick.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	if (p.run_lock or 0) == 0 then
		watch(state, p) -- (as after a finish; not while a keeper's dive at feet has him, plan 65)
	end
	if k ~= nil and feet then
		-- the keeper's part (keeper.lua THE CHIP): fooled, he goes down this
		-- tick; read, he stands for it until it is no longer this kick
		b.chip_by, b.chip_t, b.chip_k = p.id, state.tick, k.id
		b.chip_s = fooled and chip.FOOLED or chip.READ
	elseif wk ~= nil then
		-- WIDE: marked so that he does not dive at it (keeper.lua)
		b.chip_by, b.chip_t, b.chip_k = p.id, state.tick, wk.id
		b.chip_s = chip.WIDE
	end
	emit_kick(state, p, p.dir, M.PASS, M.CHIP, sqrt(vh * vh + vz * vz), volley)
end

-- p's finish is waiting for a second tap (p.chip_wait set): this tick of
-- it. Nil: the wait is over with nothing struck (the ball is no longer his
-- at his feet, a penalty or a restart, or it ran out unseen), the button
-- runs as ever. True: struck this tick (the chip on a second press, or the
-- finish as the wait runs out). False: still waiting; nothing else of the
-- button runs.
local function wait_turn(state, p)
	local pad = state.pads[p.slot]
	local b = state.ball
	local last = p.chip_wait
	if state.tick > last or pad == nil or state.penalty ~= nil or (state.fixture ~= nil and state.fixture.restart ~= nil) or b.owner ~= p.id or not M.can_reach(state, p) or not person(state, p) then
		p.chip_wait = nil
		return nil
	end
	if pad.kick_pressed then
		-- the second tap: the chip, on this press. The press is spent.
		p.chip_wait = nil
		chip_strike(state, p)
		p.kick_spent = 1
		p.swing_ticks = 0
		local c = M.person_ctl(state, p)
		if c ~= nil then
			c.ps = M.PS_NONE
		end
		return true
	end
	-- A keeper going down at his feet (plan 65, p.run_lock) cuts the wait
	-- short, so that it does not hand the keeper a ball the tap would have
	-- struck (round 2, measured: tap finishes from 5 to 7 m were smothered
	-- in the wait): but only once he has LANDED. While he is still falling
	-- the wait goes on, so the second tap can still chip him (the owner, 28
	-- Nov 2026, once the keeper slid out and so went down sooner: "double
	-- tapping when through on goal ... I'm barely seeing it now": the
	-- finish was struck the tick he left his feet, before the second tap).
	local landed = false
	if (p.run_lock or 0) ~= 0 then
		local k = player_of(state, p.run_lock)
		landed = k == nil or k.k_state ~= "dive"
	end
	if state.tick >= last or landed then
		-- no second tap: the tap as it is where he now stands, the finish in
		-- the finish zone and the pass in the chip's band outside it
		p.chip_wait = nil
		M.strike(state, p, M.PASS)
		return true
	end
	return false
end

-- World step 5, before any player plays the ball: a chip whose ball is no
-- longer that kick is forgotten (and so is round 1's window, stage 1, in an
-- older snapshot).
local function chip_tidy(state)
	local b = state.ball
	local p = player_of(state, b.chip_by)
	if p == nil or (b.chip_s ~= chip.READ and b.chip_s ~= chip.FOOLED and b.chip_s ~= chip.WIDE) or not still_his(state, p) then
		chip.clear(b)
	end
end

--- World step 5 for one outfield player, before dribble.step. Runs the
-- cooldowns, the button (which of the two kicks, and when) and the swing.
-- Returns two booleans: struck (he kicked the ball this tick: skip
-- dribble.step) and swinging (a swing is open: pass it to dribble.step so he
-- gathers no ball).
function M.step(state, p)
	if p.touch_cooldown > 0 then
		p.touch_cooldown = p.touch_cooldown - 1
	end
	if p.kick_cooldown > 0 then
		p.kick_cooldown = p.kick_cooldown - 1
	end
	if p.head ~= nil then
		head.step(state, p, M) -- in the middle of a header (plan 68): no foot, no gathering
		return true, false
	end
	if p.slide ~= nil then
		slide.step(state, p, M) -- in the middle of a sliding tackle (plan 77): no foot, no gathering
		return true, false
	end
	if p.chip_wait ~= nil and p.chip_wait ~= 0 then
		-- THE CHIP (see the header): his finish is waiting for a second tap
		local struck = wait_turn(state, p)
		if struck ~= nil then
			return struck, false
		end
	end
	local hp = state.pads[p.slot]
	if hp ~= nil and hp.kick_pressed and heads(state, p) then
		local began, refused = head.begin(state, p, M)
		if began then
			-- A HEADER OR A VOLLEY (head.lua, plan 68): this press is it, and nothing else
			local c = M.person_ctl(state, p)
			if c ~= nil then
				c.ps = M.PS_NONE
			end
			return true, false
		end
		if refused then
			-- MY MEN WAIT FOR ME (M.waits): a header or volley he may not
			-- play is nothing (not a slide, no swing)
			p.swing_ticks = 0
			p.kick_spent = 0
			return false, false
		end
	end
	local waits = M.waits(state, p) -- MY MEN WAIT FOR ME (M.waits)
	if not waits and state.cfg.through ~= nil and through.step(state, p, M) then
		return true, false -- team match: Triangle with the ball, the through ball (through.lua)
	end
	if hp ~= nil and hp.kick_pressed and state.cfg.slide ~= nil and slide.begin(state, p, M) then
		-- A SLIDING TACKLE (slide.lua, plan 77): the press without the ball
		-- is it, and nothing else (no swing opens)
		local c = M.person_ctl(state, p)
		if c ~= nil then
			c.ps = M.PS_NONE
		end
		return true, false
	end
	if waits then
		-- MY MEN WAIT FOR ME: the computer's man of a person's side plays no
		-- ball with his button (no swing opens, none still open strikes)
		p.swing_ticks = 0
		p.kick_spent = 0
		return false, false
	end
	local pad = state.pads[p.slot]
	local ctl = nil -- a person's press under the press strike (see the header)
	if pad ~= nil and state.cfg.kick.press_strike == 1 then
		ctl = press_ctl(state, p, pad)
		if ctl ~= nil and pad.kick_pressed and from_feet(state, p) then
			-- THE SHOT IS STRUCK FROM HIS FEET: this press is the kick-about's
			-- button from here to its end (ctl.ps stays PS_NONE, so press_ctl
			-- hands every later tick of it to the code below). A ball still
			-- open from his last press is settled first, as a new press does.
			if ctl.ps == M.PS_SHOT and still_his(state, p) then
				settle(state, p, ctl)
			end
			ctl.ps = M.PS_NONE
			ctl = nil
		end
	end
	if ctl ~= nil then
		press_button(state, p, pad, ctl)
	elseif pad ~= nil then
		if pad.kick then
			if pad.kick_pressed then
				p.swing_ticks = 0 -- a new press abandons an open swing
				p.kick_spent = 0
			end
			-- Held long enough: the power kick goes now, not on the release.
			-- ">=" with the spent flag (not "==") keeps it to exactly one
			-- swing per press when hold_ticks is tuned in the middle of one.
			if p.kick_spent == 0 and pad.kick_ticks >= M.hold_ticks(state.cfg) then
				p.kick_spent = 1
				swing(state, p, M.POWER)
			end
		else
			-- Let go before the power kick went: a pass, however short the press.
			if pad.kick_released and p.kick_spent == 0 then
				if chip_waits(state, p) then
					-- THE CHIP (see the header): the finish waits for a second tap
					p.chip_wait = state.tick + chip.window(state.cfg)
				else
					swing(state, p, M.PASS)
				end
			end
			p.kick_spent = 0
		end
	end

	if p.swing_ticks > 0 then
		-- The ball he has just struck is still on its way out: the swing waits
		-- (it cannot hit the same ball twice).
		local b = state.ball
		local own = p.kick_cooldown > 0 and b.last_touch == p.id and b.rebound == 0 and b.owner ~= p.id
		-- (team match, fixture.no_cut_out: the other side's pass on its way is
		-- not there for his foot: dribble.lua A PASS IS NEVER CUT OUT)
		if not own and M.can_reach(state, p) and not dribble.cut_off(state, p) then
			p.swing_ticks = 0
			if ctl ~= nil and ctl.ps == M.PS_SWING then
				local feet = hold_feet(state, p)
				if feet == true then
					-- THE HELD KICK IS ALWAYS STRUCK FROM HIS FEET: nobody he is
					-- facing to pass to, so nothing leaves; from the next tick
					-- this press is the kick-about's button (ctl.ps PS_NONE:
					-- press_ctl hands it to the code above; kick_spent is 0)
					ctl.ps = M.PS_NONE
					return false, false
				end
				press_strike(state, p, ctl, feet == false) -- the ball leaves on the press (see the header)
			elseif p.swing_kind == M.PASS and state.cfg.pass ~= nil then
				seek.strike(state, p, M) -- team match: the tap finds a man (seek.lua)
			else
				M.strike(state, p, p.swing_kind)
			end
			return true, false
		end
		if ctl ~= nil and ctl.ps == M.PS_SWING then
			return false, true -- the press's swing waits for the ball while the button is down
		end
		p.swing_ticks = p.swing_ticks - 1
		if p.swing_ticks == 0 then
			local e = events.emit(state, "miss")
			e.player = p.id
			e.kind = p.swing_kind
		end
		return false, true
	end
	return false, false
end

--- The most curl aftertouch can give a kick of the given kind ("pass" |
-- "power"), in rad/s of spin, either way. A power kick has
-- aftertouch.curl_max, a tap (a pass or a finish) aftertouch.tap_scale of it.
-- The same for every player: curl is not a rating (the owner, 28 Nov 2026:
-- "fixed behind the scenes for all players"). p is not read. `dir` is the
-- way the kick was struck (1..8; nil = straight): a kick struck along a
-- diagonal (2, 4, 6, 8), whatever kind it is, has only
-- aftertouch.diagonal_kick_curl of that (the owner, 28 Nov 2026: "diagonal
-- passes, shots and punts ... 30% less curl").
function M.aftertouch_limits(cfg, kind, p, dir)
	local ac = cfg.aftertouch
	local share = 1
	if kind ~= M.POWER then
		share = vec.clamp(ac.tap_scale, 0, 1)
	end
	if dir == 2 or dir == 4 or dir == 6 or dir == 8 then
		share = share * vec.clamp(ac.diagonal_kick_curl, 0, 1)
	end
	local curl = ac.curl_max * share
	if not (curl > 0) then
		curl = 0
	end
	return curl
end

-- The player whose kick the ball's aftertouch belongs to, or nil.
local function kicker(state)
	local id = state.ball.at_player
	local players = state.players
	for i = 1, #players do
		if players[i].id == id then
			return players[i]
		end
	end
	return nil
end

-- One tick of the kicker's stick on a free kick (plan 69; the owner, 29 Nov
-- 2026: the curl "needs to apply to the shot angle of the line", and not steer
-- it or bend it too soon). Not the 8 ways: the line is at any angle.
-- Any left or right bends it left or right
-- OF ITS LINE, the same from everywhere; straight up and down do nothing. It
-- builds as any curl does, a whole window the limit, and the ball's line is
-- not touched here: free_kick.turn (what the whole of it turns the ball by) is
-- spread along the flight by ball.step (ball.bend).
local function bend(state, dir, window)
	local b = state.ball
	if dir < 1 or dir > 8 then
		return
	end
	local across = trig.DIR_Y[dir]
	if across == 0 then
		return
	end
	local sign = (across > 0) and 1 or -1
	if b.vx < 0 then
		sign = -sign
	end
	local curl_max = M.aftertouch_limits(state.cfg, b.at_kind)
	if not (curl_max > 0) then
		return
	end
	b.at_curl = vec.clamp(b.at_curl + sign * curl_max / window, -curl_max, curl_max)
	b.bend = M.full_turn(state.cfg) * b.at_curl / curl_max
end

--- What the whole of a kick's curl turns its line by in the end, in radians:
-- the nudge, and all its spin does before it has died. A free kick has
-- free_kick.curl of it.
function M.full_turn(cfg)
	local bc, ac = cfg.ball, cfg.aftertouch
	local decay = bc.spin_decay
	if not (decay > 0.1) then
		decay = 0.1
	end
	return (ac.curl_turn + bc.curl_strength * ac.curl_max / decay) * cfg.free_kick.curl
end

-- ANY WAY (see the header): the share of the curl rate a stick that is not
-- snapped gives, + = left of the kick, by its angle off the line the kicker
-- faced as he kicked.
local function any_side(state, b, pad)
	local lx, ly = b.at_ux, b.at_uy
	if lx == nil then
		lx, ly = trig.dir_vec(b.at_dir)
	end
	local off = lx * pad.uy - ly * pad.ux -- the sine of the stick's angle off that line, + = to its left
	local s = off
	if s < 0 then
		s = -s
	end
	local fc = state.cfg.fixture or state.cfg.sandbox -- (the team match's, or the kick-about's own two)
	local from = trig.sin_deg(vec.clamp(fc and fc.any_curl_from or 0, 0, 89))
	local full = trig.sin_deg(vec.clamp(fc and fc.any_curl_full or 0, 0, 90))
	local side
	if full > from then
		side = vec.clamp((s - from) / (full - from), 0, 1)
	else
		side = (s > from) and 1 or 0
	end
	if off < 0 then
		side = -side
	end
	return side
end

-- One tick of the kicker's stick bending the ball he has struck: curl from
-- any sideways part, building steadily up to its limit (see the header).
local function curl(state)
	local b = state.ball
	if not (b.at_ticks > 0) then
		return
	end
	if b.held_by ~= 0 or b.in_goal ~= 0 then
		b.at_ticks = 0
		return
	end
	local ac = state.cfg.aftertouch
	local full = b.at_full or whole(ac.window_ticks, 0) -- ticks of a side that give the whole limit
	local window = b.at_long or full
	if window < 1 or full < 1 then
		b.at_ticks = 0
		return
	end
	if b.at_ticks > window then
		b.at_ticks = window -- the window was tuned shorter mid-flight
	end

	local dir = 0
	local p = kicker(state)
	local pad = p and state.pads[p.slot]
	local kp = false -- THE KEEPER'S PUNT (below): a person's stick bends his keeper's kick out of his hands
	if p ~= nil and p.role == "keeper" and state.control ~= nil then
		for c = 1, #state.control do
			local ctl = state.control[c]
			kp = kp or (ctl.team == p.team and ctl.kp == 2)
		end
	end
	if p ~= nil and ((p.floored or 0) > 0 or p.slide ~= nil) then
		-- floored by the keeper (plan 65), or in a sliding tackle (plan 77):
		-- his stick does nothing, as if let go
	elseif pad ~= nil and not kp then
		dir = pad.dir -- (a keeper's pad too: his kick with his feet, plan 82 B)
	elseif kp then
		-- THE KEEPER'S PUNT: the stick of the person whose keeper he is
		-- (match/sim/control.lua, THE KEEPER'S BALL IS YOURS)
		local control = state.control
		for c = 1, #control do
			local ctl = control[c]
			if ctl.team == p.team and ctl.kp == 2 then
				dir = ctl.kp_dir
				break
			end
		end
	end

	if b.bend ~= nil then
		bend(state, dir, window)
	elseif dir >= 1 and dir <= 8 and b.at_dir >= 1 and b.at_dir <= 8 then
		-- stick relative to the kick: 0 = along it, +-2 = square, 4 = straight back
		local turn = trig.turn_signed(b.at_dir, dir)
		local diag = vec.clamp(ac.diagonal_factor, 0, 1)
		-- side: share of the curl rate, + = left of the kick. Straight
		-- forward (turn 0) and straight back (turn 4) have none.
		local side = 0
		if turn == 2 then
			side = 1
		elseif turn == -2 then
			side = -1
		elseif turn == 1 or turn == 3 then
			side = diag
		elseif turn == -1 or turn == -3 then
			side = -diag
		end
		-- a whole window of one side gives exactly the limit
		local limit_dir = b.at_dir
		if pad ~= nil and not kp and pad.ux ~= nil then
			-- ANY WAY: by the stick's angle off the kick's own line
			side = any_side(state, b, pad)
			if b.at_ux ~= nil then
				limit_dir = nil -- (no kick on such a line is a diagonal)
			end
		end
		local curl_max = M.aftertouch_limits(state.cfg, b.at_kind, p, limit_dir)

		if side ~= 0 then
			local sign = 1
			if side < 0 then
				sign, side = -1, -side
			end
			-- room left on that side: curl the other way has to come back
			-- through zero first, so the size never passes the limit
			local given = sign * b.at_curl
			if curl_max - given > 0 then
				-- a steady rate: a whole window of one side is the limit
				local add = side * curl_max / full
				if add > curl_max - given then
					add = curl_max - given
				end
				b.at_curl = b.at_curl + sign * add
				b.spin = b.spin + sign * add -- + = left of the kick
				-- The spin alone takes a while to pull the ball off its line,
				-- so the same stick also turns the ball's line directly, in
				-- step with the spin: curl_turn of its speed, sideways, for
				-- the whole limit.
				local nudge = ac.curl_turn
				if nudge > 0 and ac.curl_max > 0 then
					local k = sign * nudge * add / ac.curl_max
					local vx, vy = b.vx, b.vy
					b.vx = vx - vy * k
					b.vy = vy + vx * k
				end
			end
		end
	end
	b.at_ticks = b.at_ticks - 1
end

--- World step 5, before any player plays the ball: the kicker's stick curls
-- the ball he has struck (see the header).
function M.aftertouch(state)
	-- the lift and the flight plan a kick gave the ball (ball.lift,
	-- ball.fly_*) last only while it flies untouched from that kick
	local b = state.ball
	if (b.lift ~= 0 or b.fly_n ~= 0) and (b.held_by ~= 0 or b.in_goal ~= 0 or b.owner ~= 0 or b.rebound ~= 0 or b.last_touch ~= b.at_player) then
		ball.end_flight(b)
	end
	if b.chip_by ~= nil then
		chip_tidy(state) -- (THE CHIP)
	end
	curl(state)
	if b.bar_wait ~= nil and not (b.at_ticks > 0) then
		bar_raise(state) -- (in off the bar, now and then: plan 99)
	end
end

--- World step 7, right after ball.step: hitting anything ends aftertouch
-- (a post, the bar, a net, a wall, a goal, a keeper's save or catch).
function M.after_ball(state)
	local b = state.ball
	if not (b.at_ticks > 0) and b.bend == nil then
		return
	end
	local ev = state.events
	for i = 1, #ev do
		local t = ev[i].type
		if t == "post" or t == "pole" or t == "net" or t == "wall" or t == "goal" or t == "save" or t == "catch" then
			b.at_ticks = 0
			ball.end_bend(b)
			return
		end
	end
end

return M
