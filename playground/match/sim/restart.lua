-- match/sim/restart.lua
-- Throw-ins, corners and the kick-off in the team match (match/sim/
-- fixture.lua; plan 33, rules 14 to 20). fixture.rules starts a throw-in or
-- corner (M.begin) the moment the ball is out, fixture.kickoff every
-- kick-off (M.kickoff); control.read runs it every tick (M.step) between
-- the brains' frames and the pads; contact.lua keeps the taking side's
-- opponents out of the clear circle (at a kick-off everybody in his place:
-- M.kickoff_place) and holds the taker on his spot. Nothing here runs in
-- the sandbox.
--
--   * BEGIN (rule 14, 15). The ball is put at rest on the spot: on the
--     touchline where it crossed for a throw-in (never nearer a corner than
--     fixture.throw_in_inset), on the corner for a corner. It is DEAD: it is
--     held by the taker (ball.held_by = his id), so the ball model leaves it
--     alone and no foot, body or keeper can play it (they all leave a held
--     ball alone). The taker is the taking team's outfield player nearest the
--     spot (the lowest id on a tie), fixed until it is taken. Every open
--     swing is closed and every outfield pad is cleared (a button held as
--     the ball goes out is never let go onto it). A "reset" event
--     { reason = kind } tells the brains
--     that play has restarted (perceive's `reset`).
--   * RUN. A CPU taker is run to where he takes it by the brains' own pad
--     driver (brains/pad.lua `go`), whatever his brain wanted; a human taker
--     runs there himself (THE NEW THROW-IN: at a throw-in the pad driver
--     runs him too). Nobody's kick or Triangle counts while a restart is
--     pending (a brain's or a human's), except the taker's once he is there.
--   * THERE (rule 16). Within fixture.restart_reach of his place he is stood
--     on it, still, facing into the pitch: for a throw-in on the touchline at
--     the spot, the ball over his head in his hands (fixture.throw_height);
--     for a corner just behind the ball, which is at his feet and his
--     (ball.owner, as if he had gathered it). From then the stick turns him
--     among the 8 ways but does not move him (his pad gets no stick); at a
--     corner he steps round the ball as he turns, so it stays on the corner.
--     As with a kick, the stick turns him on the tick the button goes down
--     but not while it is held.
--   * TAKING IT (rule 18). The kick button, the same two presses as
--     everywhere: at a corner his pad gets the button and his ordinary kick
--     goes (kick.lua); for a throw-in the press is read here and the ball
--     leaves his hands as a ball under the ball model (ball.launch: a tap at
--     fixture.throw_tap_speed / throw_tap_loft, a hold of kick.hold_ticks at
--     throw_hold_speed / throw_hold_loft), along his facing.
--   * RULE 19. Not taken fixture.restart_wait_ticks after he got there (and
--     not mid-press): the match takes it for him with a tap the way he faces
--     (a short throw, or kick.strike's pass).
--   * TAKEN. A "restart_taken" event { kind, team, player, x, y, forced
--     (true when rule 19 took it), style ("tap" | "hold") }. Every controller
--     must let go of its buttons before they count again (a button held
--     through the restart is not a new press). Then RULE 20: the taker may
--     not play the ball again until someone else has touched it
--     (state.fixture.lock = his id while ball.last_touch is still his): his
--     kick and Triangle do not count and his touch_cooldown is kept up, so
--     his feet leave it alone.
--   * THE KICK-OFF (the owner, 24 Nov 2026: "when someone is taking
--     kickoff, the opposition can't just come and nick the ball off them.
--     They have to wait until the player has kicked it"). fixture.kickoff
--     makes every kick-off a restart of kind "kick_off" (M.kickoff): the
--     taker is stood just behind the ball on the centre spot, facing up the
--     pitch, with the ball at his feet and his (as at a corner, stage
--     "ready" at once), and no "reset" event of its own (the kick-off has
--     one). While fixture.kickoff_pause_ticks run nobody's pad moves
--     anybody (control.lua); then he is a corner taker on the centre spot:
--     the stick turns him among the 8 ways and he steps round the ball, so
--     it stays on the spot; his kick button is his ordinary kick (tap: the
--     sought pass; hold: as anywhere from there) and, at a kick-off only,
--     his Triangle is his ordinary through ball. Nobody else's kick or
--     Triangle counts. Until his kick has gone everybody is held to his
--     place (M.kickoff_place; contact.lua keeps them there, the CPU's
--     brains aim inside it): his team-mates in their own half, the other
--     side in theirs and outside the centre circle (the oval the pitch
--     draws: geom.centre_circle_rx along, centre_circle_ry across), so
--     nobody of theirs can get to the ball (take.lua does not let anybody
--     challenge for it meanwhile either, whatever the circle is tuned to).
--     Rule 19 has its own wait (fixture.kickoff_wait_ticks, counted from the
--     end of the pause), and when it runs out the match does not just tap
--     the way he faces: of his 8 facings, those whose tap the sought pass
--     (match/sim/seek.lua, its own aim) would play to a team-mate, the one
--     that finds the team-mate nearest the ball (ties: the lowest id, then
--     the lowest facing); he is turned that way, stepping round the ball,
--     and that tap is struck by seek.strike. Only if no facing finds anybody
--     is it the tap the way he faces. TAKEN is the same: the
--     "restart_taken" event (kind "kick_off", forced) and rule 20 (he may
--     not play it again until someone else has touched it, as football's
--     kick-off has it).
--   * THE PRESS STRIKE (kick.press_strike = 1, a taker a person drives
--     only; match/sim/kick.lua RESTARTS). At a corner or the kick-off his
--     press is kick.lua's press strike: the ball leaves on the press tick
--     and it is TAKEN then (style "tap"), once; the same press may still
--     grow the ball (or settle it) afterwards: while it lasts his buttons
--     go through the let-go and rule 20 (kick.press_carried). A throw-in is
--     thrown on the press tick as the tap throw, TAKEN then (style "tap");
--     still down at kick.hold_ticks with the ball still his throw
--     (kick.still_his), it becomes the hold throw from where it is, along
--     its line, at throw_hold_speed / throw_hold_loft (no second taking, no
--     event). That press is read here from his frame (ctl.ps = PS_THROW,
--     ctl.ps_n its ticks down) and never reaches his pad. A button already
--     down when the restart is set up is still not a press.
--   * THE NEW THROW-IN (fixture.throw_in_new = 1, plan 46 D; the owner,
--     25 Nov 2026: "the closest player should take the throw in (auto
--     control which player runs over to take it) and just let the player
--     control the throw itself once the player has arrived in position
--     (which should act like a pass really)"). 0 (or the key absent): every
--     throw-in rule above exactly as it was. With it, at a throw-in only:
--       - RUN: the taker is run to the spot by the brains' pad driver
--         whoever drives his side; a person's stick does not move him (his
--         controller is handed the taker at once: fixture.lua SWITCHING
--         rule 1, and while the restart is pending nothing else moves it).
--       - THERE the stick turns him as above, and each press is a throw
--         like a pass (M.throw_plan; out of his hands from over his head,
--         fixture.throw_height, played by the ball model):
--           TAP (the kick button let go before kick.hold_ticks): to the
--           feet of the team-mate the sought pass's funnel finds the way
--           he faces (seek.pick), where he is as it is thrown (plan 47,
--           pass.lead 0; with pass.lead 1 where his run takes him while
--           the throw is in the air), at fixture.throw_pass_loft and the pace
--           (throw_pass_speed_min .. throw_pass_speed_max) that brings it
--           down there, found by flying the real ball on a copy (a man
--           beyond the hardest throw's reach gets it on the bounce). Nobody
--           in the funnel: the old tap throw the way he faces.
--           THROUGH (Triangle pressed, the kick button up): to come down at
--           the point the low through ball would be played to (ahead of
--           the team-mate through.low_target finds the way he faces:
--           through.aim_for), at the same loft and paces; nobody (or every
--           way to him the finish): the TAP. A PERSON'S Triangle instead
--           (M.safe_through): of the runners in the through ball's arc,
--           the man and the point ahead of him (lead_max down to 0) that
--           he gets to before any opponent by the throw's real flight
--           (race.judge), the furthest up the pitch; none: the TAP. (The
--           CPU's Triangle throws are judged by its perception instead.)
--           LONG (the kick button down kick.hold_ticks): along his facing
--           at fixture.throw_long_speed / throw_long_loft.
--         A TAP or THROUGH throw is a pass on its way (fixture.lua: the man
--         it is for goes to it; for THROUGH, the point it comes down at is
--         where he runs), the LONG throw is not. The "restart_taken" event
--         gets style "tap" | "through" | "hold" and `to` (the team-mate it
--         is for, 0 = nobody).
--       - THE PRESS STRIKE: the throw leaves his hands on the press along
--         his facing at the old tap throw's pace and loft, aimed at nobody
--         (the restart taken then, to = 0). Let go before kick.hold_ticks
--         with the ball still his throw: it is SETTLED on that tick, sent
--         from where it is to the feet of the team-mate the funnel of his
--         facing at the press finds from where the ball was then, as the
--         TAP plans it (nobody: it flies on as it is). Still down at
--         kick.hold_ticks: it grows into the LONG throw along the same line
--         (his facing at the press: the line it is already on). So the
--         long throw never turns in the air; a tap to a man turns once, a
--         tick or so out of his hands (the less bad of the two: aimed at
--         the man on the press, a grown throw would have to turn by up to
--         about 32 degrees well out of his hands). Triangle is thrown on
--         its press, aimed.
--       - RULE 19: the TAP the way he faces if it finds a team-mate; else,
--         of his 8 facings, the one whose TAP finds the team-mate nearest
--         him (ties: the lowest id, then the lowest facing), turned that
--         way; nobody anywhere, the TAP the way he faces.
--       - A CPU taker presses the same buttons (brains/a/restart.lua): his
--         perception judges the throws as aimed here (perceive.lua RESTART
--         LINES).
--   * THE THROW-IN IS YOURS (fixture.restart_yours = 1, plan 61; the owner,
--     28 Nov 2026: "plauer shoukd be responsible for throw ins and fhey
--     should follow short and long pass and throighball presses (similair
--     to an on ffirle player pass - tho less powerfult)"). A taker a person
--     drives only; 0 or the key absent: as above.
--       - Rule 19 never takes his throw-in, corner or kick-off for him
--         (the owner, 28 Nov 2026: "there sgiukd be no timer on any player
--         controllee kick:throw. if i dont press a button it needs t wait
--         until i do. mever autonticallty do anuthing!"): the match waits
--         for his press, however long.
--       - A throw-in never leaves on the press (no PRESS STRIKE for it): the
--         ball stays in his hands until the throw is decided, so no throw
--         turns or grows in the air. Let go before kick.hold_ticks: the TAP
--         as the button comes up. Still down then: the LONG throw. Triangle:
--         the THROUGH throw on its press.
--   * THE PENALTY (plan 66, match/sim/penalty.lua). When a penalty given
--     has been set up (fixture.lua, at its rules) it is a restart of kind
--     "penalty" (M.penalty): the taker is the man fouled, stood just behind
--     the ball on the penalty spot facing the goal, the ball his at his
--     feet, stage "ready" at once, no event of its own (the "penalty" event
--     was its announcement). He stays facing the goal: his stick neither
--     turns nor moves him, and his pad gets no button (nothing of the
--     press strike): his kick button and stick are read by penalty.take,
--     which strikes the penalty's own tap or hold to the side his stick
--     gives (penalty.lua THE KICK). Nobody else's kick or Triangle counts;
--     contact.lua holds everybody else where penalty.place says (outside
--     the area and the arc, behind the ball). A person's penalty is never
--     taken for him, whatever fixture.restart_yours says: the match waits
--     for his press. A CPU taker's brain has no say in it (his frame is
--     the match's): rule 19 takes it for him after penalty.cpu_wait_ticks,
--     as the CPU's own choice (penalty.cpu_take). TAKEN is the same
--     "restart_taken" event (kind "penalty"; forced true for the CPU's;
--     style "tap" | "hold"; side, the way it was sent: -1, 0, +1 in y)
--     and rule 20.
--
--   * THE FREE KICK (plan 69, match/sim/free_kick.lua has all of it). When
--     one given has been set up it is a restart of kind "free_kick"
--     (M.free_kick), stage "ready" at once: the ball held dead on the spot,
--     the taker behind it. Everybody else stands where he was put until it
--     is struck (his frame is neutral), and the men in the wall for
--     free_kick.wall_ticks after. The taker's kick button is
--     free_kick.take's; his stick does nothing until the tick it is struck
--     (his aftertouch). A person's is never taken for him; a CPU's after
--     free_kick.cpu_wait_ticks. Then "restart_taken" (kind "free_kick") and
--     rule 20.
--
--   * THE PLAIN FREE KICK (plan 77: a sliding tackle's foul anywhere but
--     the box and the attacking final third, given by fixture.lua). A
--     restart of kind "free" (M.begin), which is a CORNER ON THE SPOT of
--     the foul: the ball dead there, the taker the nearest man of the
--     fouled side who is in the match and on his feet (not floored, not in
--     a slide or a header), run there, stood just behind it facing straight
--     up the pitch (toward the goal his side attacks), the ball his at his
--     feet; then everything a corner taker has (the stick turns him round
--     it, his ordinary two presses, rule 19 for a CPU's after
--     fixture.restart_wait_ticks, never a person's with
--     fixture.restart_yours, the clear circle, rule 20). A "reset" event
--     with reason "free".
--
-- State: state.fixture.restart = { kind ("throw_in" | "corner" |
-- "kick_off" | "penalty" | "free_kick" | "free"), team (the side taking it), taker (id), x, y (the spot, where
-- the ball is), sx, sy (where the taker stands to take it), dir (the way he
-- faces when he gets there), stage ("run" | "ready"), ticks (ticks in this
-- stage), press (ticks the button has been down at a throw-in, 0 = not
-- pressed) } or nil when none is pending; state.fixture.lock (rule 20, 0 =
-- nobody).

local events = require("match.sim.events")
local vec = require("match.sim.vec")
local trig = require("match.sim.trig")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local dribble = require("match.sim.dribble")
local player = require("match.sim.player")
local input = require("match.sim.input")
local seek = require("match.sim.seek")
local through = require("match.sim.through")
local race = require("match.sim.race")
local pad = require("match.sim.brains.pad")
local penalty = require("match.sim.penalty")
local free_kick = require("match.sim.free_kick")

local M = {}

M.THROW_IN = "throw_in"
M.CORNER = "corner"
M.GOAL_KICK = "goal_kick" -- only ever the kind of an "out" event (fixture.lua gives it to the keeper)
M.KICK_OFF = "kick_off"
M.PENALTY = "penalty" -- (plan 66: THE PENALTY in the header)
M.FREE_KICK = "free_kick" -- (plan 69: match/sim/free_kick.lua)
M.FREE = "free" -- (plan 77: THE PLAIN FREE KICK in the header)

M.RUN = "run"
M.READY = "ready"

local sqrt = math.sqrt
local whole = vec.whole

-- Scratch, rewritten before every use and never carried between ticks: one
-- frame per pad slot that this module hands to the pads in place of the
-- frame chosen for it; the sought pass's pace table (the kick-off's forced
-- tap).
local scratch = {}
local pace_s, pace_v = { [0] = 0 }, { [0] = 0 }

local function frame_for(slot)
	local f = scratch[slot]
	if f == nil then
		f = { mx = 0, my = 0, kick = false, through = false, reset = false }
		scratch[slot] = f
	end
	f.mx, f.my = 0, 0
	f.kick, f.through, f.reset = false, false, false
	return f
end

-- A stick axis as input.apply reads it.
local function axis(v)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	if v < -1 then
		return -1
	end
	if v > 1 then
		return 1
	end
	return v
end

local function length(v)
	if not (v > 0) or v == math.huge then
		return 0
	end
	return v
end

--- Is a restart pending in this state?
function M.pending(state)
	return state.fixture ~= nil and state.fixture.restart ~= nil
end

----------------------------------------------------------------------------
-- THE NEW THROW-IN (fixture.throw_in_new = 1; see the header): the throws
-- and their aim.
----------------------------------------------------------------------------

--- The kinds of throw (THE NEW THROW-IN): the tap's throw to a man's feet,
-- Triangle's throw into space ahead of a runner, the hold's long throw.
M.TAP = "tap"
M.THROUGH = "through"
M.LONG = "hold"

--- Is the new throw-in on in this state's config?
function M.new_on(state)
	local v = state.cfg.fixture.throw_in_new
	return type(v) == "number" and v >= 1
end
local new_on = M.new_on

local FLY_MOST = 240 -- ticks: the longest a throw is flown on the copy before it comes down
local TRIES = 6 -- tries at a throw's pace (speed_for)
local CLOSE = 0.05 -- m: near enough to where a throw is meant to come down
local ROUNDS = 3 -- times a running man's point is worked out again from the throw's time in the air

-- Scratch, rewritten before every use and never carried between ticks: a
-- copy of the ball to fly throws on, the through ball's pace table and
-- bodies (through.aim_for), and the plan M.throw_plan hands back.
local fly = { tick = 0, dt = 0, events = {}, ball = ball.new() }
local thr_s, thr_v = { [0] = 0 }, { [0] = 0 }
local thr_body = { v = {}, wait = {}, cool = {} }
local plan = { q = 0, ux = 0, uy = 0, v = 0, loft = 0, px = 0, py = 0, air = 0, kind = "tap" }

local function clamp_loft(state, loft)
	if type(loft) ~= "number" then
		loft = 0
	end
	return vec.clamp(loft, 0, kick.loft_max(state.cfg))
end

--- The long throw's pace and loft (THE NEW THROW-IN: throw_long_speed /
-- throw_long_loft; the old throw-in's hold: throw_hold_speed /
-- throw_hold_loft).
function M.hold_speed_loft(state)
	local fc = state.cfg.fixture
	if new_on(state) and fc.throw_long_speed ~= nil then
		return length(fc.throw_long_speed), clamp_loft(state, fc.throw_long_loft)
	end
	return length(fc.throw_hold_speed), clamp_loft(state, fc.throw_hold_loft)
end

-- A throw from z0 (its bottom) at pace v with `loft` of it upward, flown on
-- the copy from near one end along the pitch until it first comes down: how
-- far along the grass and the tick it lands in (the throw's own tick the
-- first). If it meets anything first, as far as it had got.
local function landing(state, v, loft, z0)
	local sb = fly.ball
	local x0 = -state.geom.half_length + 2
	ball.place(sb, x0, 0, z0)
	ball.launch(sb, v * sqrt(1 - loft * loft), 0, v * loft, 0, nil)
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	local evs = fly.events
	local x = x0
	for k = 1, FLY_MOST do
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		fly.tick = state.tick + k
		if not ball.step(fly) then
			return x - x0, k
		end
		for e = 1, #evs do
			if evs[e].type == "bounce" then
				return evs[e].x - x0, k
			end
		end
		x = sb.x
		if #evs > 0 or (sb.z <= 0 and sb.vz == 0) then
			return x - x0, k
		end
	end
	return x - x0, FLY_MOST
end
M.landing = landing

-- The pace (m/s, lo to hi) at which a throw from z0 with `loft` first comes
-- down `dist` metres away, and its ticks in the air: tries on the copy,
-- each scaled by how far the last came up short or went long (a throw's
-- carry goes nearly with the square of its pace), until one lands within
-- CLOSE (or the pace is held at lo or hi, or after TRIES).
local function speed_for(state, dist, loft, z0, lo, hi)
	local g = state.cfg.ball.gravity
	local c = sqrt(1 - loft * loft)
	local v = dist
	if loft > 0.01 and g > 0 and dist > 0 then
		v = sqrt(dist * g / (2 * loft * c)) -- (no air, from the grass)
	end
	if v > hi then
		v = hi
	end
	if not (v >= lo) then
		v = lo
	end
	local air = 0
	for _ = 1, TRIES do
		local got
		got, air = landing(state, v, loft, z0)
		local miss = got - dist
		if not (got > 0) or (miss < CLOSE and miss > -CLOSE) then
			break
		end
		local nv = v * sqrt(dist / got)
		if nv > hi then
			nv = hi
		end
		if nv < lo then
			nv = lo
		end
		if nv == v then
			break
		end
		v = nv
	end
	return v, air
end

-- Where team-mate q will be `air` ticks from now if he runs on as he is
-- going (cut off through.edge inside the lines). With pass.lead 0 (plan
-- 47, seek.leads) a ball to a man does not lead him: where he is now.
local function ahead_of(state, q, air)
	local rv = sqrt(q.vx * q.vx + q.vy * q.vy)
	if not (rv > 0) or not (air > 0) or not seek.leads(state) then
		return q.x, q.y
	end
	local rx, ry = q.vx / rv, q.vy / rv
	local run = rv * state.dt * air
	local edge = state.cfg.through and state.cfg.through.edge or 0
	local room = through.room(state, q.x, q.y, rx, ry, edge)
	if run > room then
		run = room
	end
	return q.x + rx * run, q.y + ry * run
end

-- The plan's throw to come down at the point (px, py) from (bx, by, z0):
-- its way, and its pace at fixture.throw_pass_loft
-- (fixture.throw_pass_speed_min .. throw_pass_speed_max).
local function to_point(state, bx, by, z0, px, py)
	local fc = state.cfg.fixture
	local dx, dy = px - bx, py - by
	local dist = sqrt(dx * dx + dy * dy)
	if dist > 0 then
		plan.ux, plan.uy = dx / dist, dy / dist
	end
	plan.px, plan.py = px, py
	local loft = clamp_loft(state, fc.throw_pass_loft)
	local hi = length(fc.throw_pass_speed_max)
	local lo = vec.clamp(length(fc.throw_pass_speed_min), 0, hi)
	plan.loft = loft
	plan.v, plan.air = speed_for(state, dist, loft, z0, lo, hi)
end

--- THE NEW THROW-IN's aim: the throw of `kind` (M.TAP, M.THROUGH, M.LONG)
-- by taker p facing the unit way (fx, fy), the ball leaving from (bx, by)
-- with its bottom at z0. `fixed` (nil: look for him) is the team-mate a
-- tap is for. Returns a scratch table (rewritten by the next call):
--   q        the team-mate it is for (id; 0 = nobody: along the facing)
--   ux, uy   the unit way it leaves on
--   v, loft  its pace (m/s) and the upward share of it
--   px, py   where it is meant to come down (a throw to nobody: (bx, by))
--   air      its ticks in the air to there (0 when not worked out)
--   kind     what it is (a Triangle throw with nobody to find is a tap)
-- TAP: the team-mate the sought pass's funnel finds for that facing
-- (seek.pick), to come down at his feet where he is (pass.lead 1: where
-- his run takes him while it is in the air); nobody: fixture.throw_tap_speed / throw_tap_loft along
-- the facing. THROUGH: the team-mate the through ball is for
-- (through.low_target), to come down at the point the low through ball would
-- be played to for him (through.aim_for: ahead of him, toward their goal,
-- not to an opponent); nobody (or every way to him the finish): the tap.
-- LONG: along the facing at the long throw's pace and loft.
function M.throw_plan(state, p, fx, fy, kind, bx, by, z0, fixed)
	local fc = state.cfg.fixture
	plan.q, plan.ux, plan.uy, plan.px, plan.py, plan.air, plan.kind = 0, fx, fy, bx, by, 0, kind
	if kind == M.LONG then
		plan.v, plan.loft = M.hold_speed_loft(state)
		return plan
	end
	if kind == M.THROUGH and state.cfg.through ~= nil then
		local q = through.low_target(state, p, fx, fy, true)
		if q ~= nil then
			local n = through.pace_table(state, thr_s, thr_v)
			race.bodies(state, thr_body)
			local ux, _, px, py = through.aim_for(state, kick, p, q, bx, by, -1, 0, thr_s, thr_v, n, thr_body)
			if ux ~= nil then
				plan.q = q.id
				to_point(state, bx, by, z0, px, py)
				return plan
			end
		end
	end
	plan.kind = M.TAP
	local q = fixed
	if q == nil and state.cfg.pass ~= nil then
		q = seek.pick(state, p, fx, fy, bx, by, 0)
	end
	if q == nil then
		plan.v, plan.loft = length(fc.throw_tap_speed), clamp_loft(state, fc.throw_tap_loft)
		return plan
	end
	plan.q = q.id
	local air = 0
	for _ = 1, ROUNDS do
		local px, py = ahead_of(state, q, air)
		to_point(state, bx, by, z0, px, py)
		if plan.air == air then
			break
		end
		air = plan.air
	end
	return plan
end

--- THE THROW-IN IS YOURS (see the header): is fixture.restart_yours on?
function M.yours_on(state)
	local v = state.cfg.fixture.restart_yours
	return type(v) == "number" and v >= 1
end
local yours_on = M.yours_on

-- Scratch for M.safe_through (rewritten by every call): the flight of the
-- throw being judged (how far along, how high, tick by tick).
local sf_s, sf_z = { [0] = 0 }, { [0] = 0 }
local DIAG = sqrt(0.5)

-- The throw of pace v and `loft` from z0 flown on the copy along +x until
-- it lies still, meets a wall, a post or a net, or perceive.horizon_ticks:
-- sf_s[k], sf_z[k] how far along and how high its bottom is k ticks after
-- it leaves his hands. Returns n, the last k.
local function flight(state, v, loft, z0)
	local sb = fly.ball
	local x0 = -state.geom.half_length + 2
	ball.place(sb, x0, 0, z0)
	ball.launch(sb, v * sqrt(1 - loft * loft), 0, v * loft, 0, nil)
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	sf_s[0], sf_z[0] = 0, z0
	local n = 0
	local most = vec.whole(state.cfg.perceive.horizon_ticks, 1)
	local evs = fly.events
	for k = 1, most do
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		fly.tick = state.tick + k
		if not ball.step(fly) then
			break
		end
		sf_s[k], sf_z[k] = sb.x - x0, sb.z
		n = k
		local hit = sb.in_goal ~= 0
		for e = 1, #evs do
			local et = evs[e].type
			if et == "wall" or et == "post" or et == "net" or et == "goal" then
				hit = true
			end
		end
		if hit or (sb.vx == 0 and sb.vy == 0 and sb.vz == 0 and sb.z <= 0) then
			break
		end
	end
	for k = #sf_s, n + 1, -1 do
		sf_s[k], sf_z[k] = nil, nil
	end
	return n
end

--- THE NEW THROW-IN, a person's Triangle (see the header): the throw into
-- space ahead of a runner that he gets to before any opponent, judged with
-- the throw's real flight (race.judge, as perception judges a line). The
-- runners: every outfield team-mate in the through ball's arc of his
-- facing (fx, fy) within through.range. The points for each: ahead of him
-- along the through ball's ways (straight up the pitch, the two forward
-- diagonals, the way to the middle of their goal), through.lead_max down
-- to 0 by through.lead_step (cut off through.edge inside the lines), no
-- further from the ball than the hardest throw to a man comes down. Each
-- is thrown as the plan throws to a point (to_point); it counts when the
-- runner can take it (named_slack_ticks late) through.safe_ticks before
-- any opponent (outfield or keeper) can get to it and before it would be
-- out. Of those, the one furthest up the pitch (ties: the first tried:
-- runners by id, ways in that order, the longest lead first). Returns the
-- plan (kind THROUGH), or nil when no runner wins any.
function M.safe_through(state, p, fx, fy, z0)
	local cfg = state.cfg
	local tc = cfg.through
	local fc = cfg.fixture
	if tc == nil or not (tc.arc > 0) then
		return nil
	end
	local geom = state.geom
	local side = geom.goals[state.teams[p.team].attacks].side
	local bx, by = p.x, p.y
	local loft = clamp_loft(state, fc.throw_pass_loft)
	local hi = length(fc.throw_pass_speed_max)
	local reach = landing(state, hi, loft, z0)
	race.bodies(state, thr_body)
	local nm, n = race.load_sides(state, thr_body, p)
	local step = vec.whole(cfg.perceive.sample_ticks, 1)
	local slack = vec.whole(cfg.perceive.named_slack_ticks, 0)
	local safe = tc.safe_ticks
	if not (safe >= 0) then
		safe = 0
	end
	local ly, lxn, lxp = race.limits(state)
	local lead_step = tc.lead_step
	if not (lead_step > 0) then
		lead_step = tc.lead_max + 1
	end
	local share = 1 - tc.arc
	local best_a, best_q, best_px, best_py = -1e18, 0, 0, 0
	for j = 1, nm do
		local q = state.players[race.sid[j]]
		local dx, dy = q.x - bx, q.y - by
		local d2 = dx * dx + dy * dy
		if d2 > 0 and d2 <= tc.range * tc.range and dx * fx + dy * fy >= share * sqrt(d2) then
			for w = 1, 4 do
				local rx, ry
				if w == 1 then
					rx, ry = side, 0
				elseif w == 2 then
					rx, ry = side * DIAG, DIAG
				elseif w == 3 then
					rx, ry = side * DIAG, -DIAG
				else
					local gx, gy = side * geom.half_length - q.x, -q.y
					local gl = sqrt(gx * gx + gy * gy)
					rx, ry = 0, 0
					if gl > 0 and side * gx > 0 then
						rx, ry = gx / gl, gy / gl
					end
				end
				if rx ~= 0 or ry ~= 0 then
					local room = through.room(state, q.x, q.y, rx, ry, tc.edge)
					local lead = tc.lead_max
					local prev = -1
					while lead >= 0 do
						local at = lead
						if at > room then
							at = room
						end
						if at ~= prev then
							prev = at
							local px, py = q.x + rx * at, q.y + ry * at
							local ex, ey = px - bx, py - by
							local dist = sqrt(ex * ex + ey * ey)
							if dist > 0 and dist <= reach and side * px > best_a then
								to_point(state, bx, by, z0, px, py)
								local tn = flight(state, plan.v, plan.loft, z0)
								local bm, bmk, _, bok, kw = race.judge(bx, by, plan.ux, plan.uy, sf_s, tn, 0, step, slack, nm, n, ly, lxn, lxp, sf_z, 0, j)
								if bm ~= 0 and bok - bmk >= safe and kw - bmk >= safe then
									best_a, best_q, best_px, best_py = side * px, q.id, px, py
								end
							end
						end
						lead = lead - lead_step
					end
				end
			end
		end
	end
	if best_q == 0 then
		return nil
	end
	plan.q, plan.kind = best_q, M.THROUGH
	to_point(state, bx, by, z0, best_px, best_py)
	return plan
end

-- The ball leaves on the plan from where it is (its pace along the plan's
-- way, the loft's share of it upward), played by p.
local function launch_plan(state, p, pl)
	local b = state.ball
	local vh = pl.v * sqrt(1 - pl.loft * pl.loft)
	ball.launch(b, pl.ux * vh, pl.uy * vh, pl.v * pl.loft, 0, p.id)
	kick.cancel_aftertouch(b)
end

-- THE NEW THROW-IN: a throw to a man (or into space along the facing) is a
-- pass on its way (match/sim/fixture.lua THE PASS ON ITS WAY: the man it is
-- for goes to it, a person's control waits for it); the long throw is not.
local function on_its_way(state, p, pl)
	local fx = state.fixture
	if pl.kind == M.LONG then
		if fx.pass_by ~= 0 then
			fx.pass_free = fx.pass_team
		end
		fx.pass_by, fx.pass_team, fx.pass_to, fx.pass_ticks = 0, 0, 0, 0
		fx.pass_aim, fx.pass_x, fx.pass_y = 0, 0, 0
		fx.pass_recv = 0
		return
	end
	fx.pass_by, fx.pass_team, fx.pass_to, fx.pass_ticks = p.id, p.team, pl.q, 0
	fx.pass_aim, fx.pass_x, fx.pass_y = 0, 0, 0
	fx.pass_recv = 0
	if pl.kind == M.THROUGH and pl.q ~= 0 then
		fx.pass_aim, fx.pass_x, fx.pass_y = 1, pl.px, pl.py -- the point its man runs for
	elseif pl.q ~= 0 then
		fx.pass_recv = 1 -- the tap's throw to his feet: he is brought to it (fixture.lua THE MAN IT IS FOR)
	end
	fx.pass_free = 0
end

-- Face player p along direction d (1..8).
local function face(p, d)
	p.dir = d
	p.fx, p.fy = trig.dir_vec(d)
end

-- Stand p still at (x, y) facing d (his feet's other state is kept).
local function stand(p, x, y, d)
	p.x, p.y = x, y
	p.vx, p.vy, p.speed = 0, 0, 0
	p.move_dir = 0
	face(p, d)
end

-- Where the corner taker stands to face d: just behind the ball, so that his
-- carry spot (dribble.carry_distance ahead of him) is the corner.
local function corner_stand(state, r, d)
	local cd = length(state.cfg.dribble.carry_distance)
	local fx, fy = trig.dir_vec(d)
	return r.x - fx * cd, r.y - fy * cd
end

-- The corner ball at his feet: his, at rest on the corner (as a gather that
-- has settled).
local function own_corner(state, r, p)
	local b = state.ball
	b.held_by = 0
	b.x, b.y, b.z = r.x, r.y, 0
	b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
	b.owner = p.id
	ball.played(b, p.id)
	kick.cancel_aftertouch(b)
	p.ctl_dir = p.dir
	p.ctl_ax, p.ctl_ay = nil, nil -- (ANY WAY, dribble.lua: he faces one of the 8 ways here)
	p.ctl_ticks = 1
	p.ctl_roll = 0
	p.ctl_run = 0
	p.ctl_idle = 0
	p.turn_from, p.turn_ticks, p.turn_lead = 0, 0, 0
end

-- The throw-in ball in his hands, over his head.
local function hold_throw(state, p)
	local b = state.ball
	b.held_by = p.id
	b.owner = 0
	b.x, b.y = p.x, p.y
	b.z = length(state.cfg.fixture.throw_height)
	b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
end

-- Every controller lets go of its buttons before they count again
-- (control.lua's wait_up).
local function let_go(state)
	local ctl = state.control
	for c = 1, #ctl do
		ctl[c].wait_up = 1
	end
end

--- The ball is out (fixture.rules): a throw-in or a corner for `team` from
-- the spot (x, y). Puts the ball dead on the spot, picks the taker and
-- starts the restart (see the header). Emits the "reset" event.
function M.begin(state, kind, team, x, y)
	local fx = state.fixture
	local players = state.players
	local b = state.ball
	dribble.release(state, nil)
	ball.place(b, x, y, 0)
	kick.cancel_aftertouch(b)
	-- the taker: the nearest of the taking side (the lowest id on a tie); at
	-- a plain free kick the nearest who is in the match and on his feet
	-- (THE PLAIN FREE KICK), anybody if nobody is
	local squad = fx.squads[team]
	local taker, best = 0, 0
	for round = 1, 2 do
		for i = 1, #squad do
			local p = players[squad[i]]
			local up = kind ~= M.FREE or round == 2 or (not p.out and (p.floored or 0) <= 0 and p.slide == nil and p.head == nil)
			if up then
				local dx, dy = p.x - x, p.y - y
				local d2 = dx * dx + dy * dy
				if taker == 0 or d2 < best then
					taker, best = p.id, d2
				end
			end
		end
		if taker ~= 0 then
			break
		end
	end
	-- facing into the pitch when he is there, and where he stands
	local geom = state.geom
	local sy = (y > 0) and 1 or -1
	local dir, sx_, sy_
	if kind == M.FREE then
		-- straight up the pitch, toward the goal his side attacks
		dir = (geom.goals[state.teams[team].attacks].side > 0) and 1 or 5
		sx_, sy_ = corner_stand(state, { x = x, y = y }, dir)
	elseif kind == M.CORNER then
		local sx = (x > 0) and 1 or -1
		dir = trig.snap8(-sx, -sy, 0)
		local r = { x = x, y = y }
		sx_, sy_ = corner_stand(state, r, dir)
	else
		dir = (sy > 0) and 7 or 3
		sx_, sy_ = x, sy * geom.half_width
	end
	b.held_by = taker -- dead: nobody can play it until he takes it
	-- every swing in the air is over and every pad starts again from
	-- nothing (a button held now is not let go of next tick: no pass swings
	-- at the dead ball): nobody's foot meets it
	local pads = state.pads
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" then
			p.swing_ticks = 0
			p.chip_wait = nil -- (plan 67: no finish waits for a second tap)
			if pads[p.slot] ~= nil then
				input.clear(pads[p.slot])
			end
		end
	end
	fx.restart = {
		kind = kind,
		team = team,
		taker = taker,
		x = x,
		y = y,
		sx = sx_,
		sy = sy_,
		dir = dir,
		stage = M.RUN,
		ticks = 0,
		press = 0,
	}
	fx.lock = 0
	local e = events.emit(state, "reset")
	e.reason = kind
	e.x, e.y = x, y
end

--- fixture.kickoff: the kick-off as a restart (THE KICK-OFF in the header).
-- `team` kicks off; `taker` (id) already stands just behind the ball on
-- the centre spot facing `dir`. The ball is his at his feet from now. No
-- event.
function M.kickoff(state, team, taker, dir)
	local fx = state.fixture
	local p = state.players[taker]
	local b = state.ball
	fx.restart = {
		kind = M.KICK_OFF,
		team = team,
		taker = taker,
		x = b.x,
		y = b.y,
		sx = p.x,
		sy = p.y,
		dir = dir,
		stage = M.READY,
		ticks = 0,
		press = 0,
	}
	fx.lock = 0
	own_corner(state, fx.restart, p)
end

--- Is a kick-off pending (its kick not yet gone)? Returns the restart, or
-- nil.
function M.kickoff_pending(state)
	local r = state.fixture and state.fixture.restart
	if r ~= nil and r.kind == M.KICK_OFF then
		return r
	end
	return nil
end

--- fixture.lua, the tick a penalty given is set up (penalty.lua has stood
-- everybody where he goes): the penalty as a restart (THE PENALTY in the
-- header). `team` takes it; `taker` (id) stands just behind the ball on
-- the spot facing `dir`, the ball his at his feet. No event.
function M.penalty(state, team, taker, dir)
	local fx = state.fixture
	local p = state.players[taker]
	local b = state.ball
	fx.restart = {
		kind = M.PENALTY,
		team = team,
		taker = taker,
		x = b.x,
		y = b.y,
		sx = p.x,
		sy = p.y,
		dir = dir,
		stage = M.READY,
		ticks = 0,
		press = 0,
	}
	fx.lock = 0
	own_corner(state, fx.restart, p)
	let_go(state)
end

--- Is a penalty pending as a restart (its kick not yet gone)? Returns the
-- restart, or nil.
function M.penalty_pending(state)
	local r = state.fixture and state.fixture.restart
	if r ~= nil and r.kind == M.PENALTY then
		return r
	end
	return nil
end

--- Where outfield player p may stand while the kick-off r is pending (THE
-- KICK-OFF in the header): the point (x, y) itself if he may stand there,
-- else the place on the edge of where he may that the match keeps him at.
-- The taker may stand anywhere (he does not move). His team-mates: in
-- their own half (the halfway line counts as either). The other side: in
-- its own half and outside the centre circle, an oval (a point inside it is
-- moved straight out from the centre spot; one on the spot itself, straight
-- back into their half), kept inside the walls (where the oval is wider
-- than the pitch, round its edge to the wall).
function M.kickoff_place(state, r, p, x, y)
	if p.id == r.taker then
		return x, y
	end
	local geom = state.geom
	local s = geom.goals[state.teams[r.team].attacks].side -- the kicking side's half is s * x < 0
	if p.team == r.team then
		if s * x > 0 then
			x = 0
		end
		return x, y
	end
	if s * x < 0 then
		x = 0
	end
	local rx, ry = geom.centre_circle_rx, geom.centre_circle_ry
	if not (rx > 0) or not (ry > 0) then
		return x, y
	end
	local ax, ay = x / rx, y / ry
	local q = ax * ax + ay * ay
	if not (q < 1) then
		return x, y
	end
	if q > 1e-12 then
		local k = 1 / sqrt(q)
		x, y = x * k, y * k
	else
		x, y = s * rx, 0
	end
	local body = length(state.cfg.player.body_radius)
	local ly = geom.wall_y - body
	if y > ly or y < -ly then
		y = vec.clamp(y, -ly, ly)
		local u = y / ry
		u = 1 - u * u
		x = s * rx * sqrt(length(u))
	end
	return x, y
end

--- fixture.lua, the tick a free kick given is set up (free_kick.lua has
-- stood everybody where he goes): the free kick as a restart.
function M.free_kick(state, team, taker, dir)
	local fx = state.fixture
	local p = state.players[taker]
	local b = state.ball
	fx.restart = {
		kind = M.FREE_KICK,
		team = team,
		taker = taker,
		x = b.x,
		y = b.y,
		sx = p.x,
		sy = p.y,
		dir = dir,
		stage = M.READY,
		ticks = 0,
		press = 0,
	}
	fx.lock = 0
	let_go(state)
end

-- The controller driving player id, or nil.
local function ctl_of(state, id)
	local control = state.control
	for c = 1, #control do
		if control[c].player == id then
			return control[c]
		end
	end
	return nil
end

-- It has been taken (see the header).
local function taken(state, p, forced, style)
	local fx = state.fixture
	local r = fx.restart
	fx.restart = nil
	fx.lock = p.id
	if p.touch_cooldown < 2 then
		p.touch_cooldown = 2 -- rule 20 from this very tick (kick.step counts it down once before his feet look)
	end
	let_go(state)
	local e = events.emit(state, "restart_taken")
	e.kind = r.kind
	e.team = r.team
	e.player = p.id
	e.x, e.y = r.x, r.y
	e.forced = forced
	e.style = style
	return e
end

--- fixture.rules: the corner taker's own kick has gone (a "kick" event by
-- him this tick).
function M.kicked(state, p, kind)
	local style = (kind == kick.POWER) and "hold" or "tap"
	taken(state, p, false, style)
end

-- The throw: out of his hands along his facing.
local function throw(state, p, hold, forced)
	local fc = state.cfg.fixture
	local b = state.ball
	local speed, loft
	if hold then
		speed, loft = fc.throw_hold_speed, fc.throw_hold_loft
	else
		speed, loft = fc.throw_tap_speed, fc.throw_tap_loft
	end
	speed = length(speed)
	loft = vec.clamp(loft, 0, kick.loft_max(state.cfg))
	local vh = speed * sqrt(1 - loft * loft)
	b.held_by = 0
	b.owner = 0
	b.x, b.y = p.x, p.y
	b.z = length(fc.throw_height)
	ball.launch(b, p.fx * vh, p.fy * vh, speed * loft, 0, p.id)
	kick.cancel_aftertouch(b)
	taken(state, p, forced, hold and "hold" or "tap")
end

-- THE NEW THROW-IN's throw on the plan pl, out of his hands (see the
-- header). The "restart_taken" event gets `to` (the team-mate it is for, 0
-- = nobody) and the style of the plan ("tap" | "through" | "hold").
local function throw_new(state, p, pl, forced)
	local fc = state.cfg.fixture
	local b = state.ball
	b.held_by = 0
	b.owner = 0
	b.x, b.y = p.x, p.y
	b.z = length(fc.throw_height)
	launch_plan(state, p, pl)
	on_its_way(state, p, pl)
	local to, kind = pl.q, pl.kind
	local e = taken(state, p, forced, kind)
	e.to = to
end

-- THE NEW THROW-IN under THE PRESS STRIKE: the ball out of his hands on
-- the press along his facing at the tapped throw's pace, aimed at nobody
-- yet (settled or grown later: throw_presses).
local function throw_on_press(state, p)
	local fc = state.cfg.fixture
	plan.q, plan.ux, plan.uy, plan.px, plan.py, plan.air, plan.kind = 0, p.fx, p.fy, p.x, p.y, 0, M.TAP
	plan.v, plan.loft = length(fc.throw_tap_speed), clamp_loft(state, fc.throw_tap_loft)
	throw_new(state, p, plan, false)
end

-- THE NEW THROW-IN under THE PRESS STRIKE, let go before the hold: the
-- throw is SETTLED from where it is now: to the feet of the team-mate the
-- funnel of his facing at the press finds from where the ball was then
-- (seek.pick), as the tap's throw to him is planned; nobody, it stays the
-- throw along his facing.
local function settle_throw(state, p, ctl)
	if state.cfg.pass == nil then
		return
	end
	local b = state.ball
	local q = seek.pick(state, p, ctl.ps_fx, ctl.ps_fy, ctl.ps_bx, ctl.ps_by, 0)
	if q == nil then
		return
	end
	local pl = M.throw_plan(state, p, ctl.ps_fx, ctl.ps_fy, M.TAP, b.x, b.y, b.z, q)
	launch_plan(state, p, pl)
	on_its_way(state, p, pl)
end

-- THE PRESS STRIKE's throw, grown: the ball already thrown on the press
-- becomes the hold throw from where it is, along the line it is on (THE
-- NEW THROW-IN: along his facing at the press, the line it was thrown on;
-- the long throw's pace and loft).
local function grow_throw(state, p, ctl)
	local fc = state.cfg.fixture
	local b = state.ball
	if new_on(state) then
		plan.q, plan.ux, plan.uy, plan.px, plan.py, plan.air, plan.kind = 0, ctl.ps_fx, ctl.ps_fy, b.x, b.y, 0, M.LONG
		plan.v, plan.loft = M.hold_speed_loft(state)
		launch_plan(state, p, plan)
		on_its_way(state, p, plan)
		return
	end
	local speed = length(fc.throw_hold_speed)
	local loft = vec.clamp(fc.throw_hold_loft, 0, kick.loft_max(state.cfg))
	local vh = speed * sqrt(1 - loft * loft)
	local ux, uy = p.fx, p.fy
	local h = sqrt(b.vx * b.vx + b.vy * b.vy)
	if h > 0 then
		ux, uy = b.vx / h, b.vy / h
	end
	ball.launch(b, ux * vh, uy * vh, speed * loft, 0, p.id)
	kick.cancel_aftertouch(b)
end

-- THE PRESS STRIKE's throws (see the header), before anything else this
-- tick: each controller whose throw was thrown on the press, its button
-- read from its frame (chosen[slot]). Still down at kick.hold_ticks and the
-- ball still his: the hold throw. Let go, or the ball no longer his: it
-- stays the tap throw. The press never reaches his pad.
local function throw_presses(state, chosen)
	local control = state.control
	for c = 1, #control do
		local ctl = control[c]
		if ctl.ps == kick.PS_THROW then
			local p = state.players[ctl.player]
			local f = chosen[p.slot]
			local down = f and f.kick == true
			if not down or not kick.still_his(state, p) then
				if not down and new_on(state) and kick.still_his(state, p) then
					settle_throw(state, p, ctl) -- (THE NEW THROW-IN: let go, it is aimed at the man)
				end
				ctl.ps = kick.PS_NONE
			else
				ctl.ps_n = ctl.ps_n + 1
				if ctl.ps_n >= kick.hold_ticks(state.cfg) then
					grow_throw(state, p, ctl)
					ctl.ps = kick.PS_NONE
				end
			end
			if f and (f.kick == true or f.through == true) then
				local out = frame_for(p.slot)
				out.mx, out.my = f.mx, f.my
				chosen[p.slot] = out
			end
		end
	end
end

-- Does player id's press go on over the restart it took (THE PRESS STRIKE;
-- kick.press_carried)?
local function carried(state, id)
	if state.cfg.kick.press_strike ~= 1 then
		return false
	end
	local ctl = ctl_of(state, id)
	return ctl ~= nil and kick.press_carried(ctl)
end

-- Rule 20 for this tick: the taker who may not play the ball again.
local function hold_lock(state)
	local fx = state.fixture
	if fx.lock == 0 then
		return 0
	end
	local b = state.ball
	local p = state.players[fx.lock]
	if p == nil or b.last_touch ~= fx.lock then
		fx.lock = 0 -- someone else has touched it (or it was put back in play)
		return 0
	end
	if p.touch_cooldown < 2 then
		p.touch_cooldown = 2 -- kick.step counts it down once before his feet look
	end
	return p.id
end

-- The taker's frame while he runs to his place, and his arrival.
local function run(state, r, p, f, human)
	local fc = state.cfg.fixture
	local dx, dy = r.sx - p.x, r.sy - p.y
	local reach = length(fc.restart_reach)
	if dx * dx + dy * dy <= reach * reach then
		-- there: stood on his place, facing into the pitch, the ball his
		stand(p, r.sx, r.sy, r.dir)
		player.init(p) -- nothing left over from before (a swing, a turn, a cooldown)
		r.stage = M.READY
		r.ticks = 0
		r.press = 0
		if r.kind == M.CORNER or r.kind == M.FREE then
			own_corner(state, r, p) -- (a plain free kick is a corner on the spot)
		else
			hold_throw(state, p)
		end
		let_go(state)
		return frame_for(p.slot)
	end
	r.ticks = r.ticks + 1
	local out = frame_for(p.slot)
	if human and not (r.kind == M.THROW_IN and new_on(state)) and r.kind ~= M.FREE then -- (THE PLAIN FREE KICK, plan 77: his taker is run to the spot for him, as at the new throw-in)
		if f ~= nil then
			out.mx, out.my = f.mx, f.my
		end
	else
		pad.go(out, p, r.sx, r.sy, 0, 0) -- (THE NEW THROW-IN: a person's taker too)
	end
	out.kick, out.through = false, false
	return out
end

--- Rule 19's wait for restart r: ticks the taker may stand with the ball
-- (fixture.kickoff_wait_ticks at a kick-off, penalty.cpu_wait_ticks at a
-- penalty, restart_wait_ticks at a throw-in or corner).
function M.wait_ticks(state, r)
	local fc = state.cfg.fixture
	if r.kind == M.PENALTY then
		return whole(state.cfg.penalty.cpu_wait_ticks, 0)
	end
	if r.kind == M.KICK_OFF and fc.kickoff_wait_ticks ~= nil then
		return whole(fc.kickoff_wait_ticks, 0)
	end
	return whole(fc.restart_wait_ticks, 0)
end

-- Rule 19 at a kick-off (THE KICK-OFF in the header): turn the taker p to
-- the facing whose sought tap finds the team-mate nearest the ball, and
-- tap it; nobody found, the tap the way he faces.
local function kickoff_forced(state, r, p)
	local b = state.ball
	if state.cfg.pass ~= nil then
		local n = seek.pace_table(state, pace_s, pace_v)
		local best_d, best_q, best_far = 0, 0, 0
		for d = 1, 8 do
			local fx, fy = trig.dir_vec(d)
			local hx, hy = corner_stand(state, r, d)
			local q = seek.aim(state, kick, p, hx, hy, fx, fy, b.x, b.y, pace_s, pace_v, n)
			if q ~= nil then
				local dx, dy = q.x - b.x, q.y - b.y
				local far = dx * dx + dy * dy
				if best_d == 0 or far < best_far or (far == best_far and q.id < best_q) then
					best_d, best_q, best_far = d, q.id, far
				end
			end
		end
		if best_d ~= 0 then
			face(p, best_d)
			p.x, p.y = corner_stand(state, r, best_d)
			p.ctl_dir = best_d
			seek.strike(state, p, kick)
			return
		end
	end
	kick.strike(state, p, kick.PASS)
end

-- Rule 19 at THE NEW THROW-IN: the tap's throw the way he faces if it
-- finds a team-mate; else, of his 8 facings, the one whose tap finds the
-- team-mate nearest the ball (ties: the lowest id, then the lowest facing),
-- turned that way; nobody anywhere, the tap's throw the way he faces.
local function forced_new(state, p)
	local z0 = length(state.cfg.fixture.throw_height)
	local pl = M.throw_plan(state, p, p.fx, p.fy, M.TAP, p.x, p.y, z0)
	if pl.q == 0 and state.cfg.pass ~= nil then
		local best_d, best_q, best_far = 0, 0, 0
		for d = 1, 8 do
			local fx, fy = trig.dir_vec(d)
			local q = seek.pick(state, p, fx, fy, p.x, p.y, 0)
			if q ~= nil then
				local dx, dy = q.x - p.x, q.y - p.y
				local far = dx * dx + dy * dy
				if best_d == 0 or far < best_far or (far == best_far and q.id < best_q) then
					best_d, best_q, best_far = d, q.id, far
				end
			end
		end
		if best_d ~= 0 then
			face(p, best_d)
			pl = M.throw_plan(state, p, p.fx, p.fy, M.TAP, p.x, p.y, z0)
		end
	end
	throw_new(state, p, pl, true)
end

-- THE NEW THROW-IN, the taker on his place with the ball over his head (see
-- the header): his kick button's two presses and Triangle, and rule 19.
local function ready_new(state, r, p, f, human, down, wait)
	local z0 = length(state.cfg.fixture.throw_height)
	local tri = f ~= nil and f.through == true
	if down then
		local first = r.press == 0
		r.press = r.press + 1
		local ctl = (first and human and not yours_on(state)) and kick.person_ctl(state, p) or nil
		if r.press >= kick.hold_ticks(state.cfg) then
			throw_new(state, p, M.throw_plan(state, p, p.fx, p.fy, M.LONG, p.x, p.y, z0), false)
		elseif ctl ~= nil then
			-- THE PRESS STRIKE: out of his hands on the press along his
			-- facing; let go, it is aimed at the man; held, it grows
			ctl.ps = kick.PS_THROW
			ctl.ps_n = r.press
			ctl.ps_rs = 1
			ctl.ps_dir, ctl.ps_fx, ctl.ps_fy = p.dir, p.fx, p.fy
			ctl.ps_hx, ctl.ps_hy, ctl.ps_bx, ctl.ps_by = p.x, p.y, p.x, p.y
			throw_on_press(state, p)
		end
	elseif r.press > 0 then
		throw_new(state, p, M.throw_plan(state, p, p.fx, p.fy, M.TAP, p.x, p.y, z0), false)
	elseif tri then
		local pl = nil
		if human then
			-- a person's: only a throw his runner wins, else the tap's
			pl = M.safe_through(state, p, p.fx, p.fy, z0) or M.throw_plan(state, p, p.fx, p.fy, M.TAP, p.x, p.y, z0)
		else
			pl = M.throw_plan(state, p, p.fx, p.fy, M.THROUGH, p.x, p.y, z0)
		end
		throw_new(state, p, pl, false)
	elseif r.ticks >= wait then
		forced_new(state, p)
	end
end

-- The taker's frame while he stands on his place with it (see the header).
-- human: a controller drives him.
local function ready(state, r, p, f, human)
	local fc = state.cfg.fixture
	local b = state.ball
	r.ticks = r.ticks + 1
	local d = 0
	local down = false
	if f ~= nil then
		d = trig.snap8(axis(f.mx), axis(f.my), state.cfg.player.stick_deadzone)
		down = f.kick == true
	end
	local out = frame_for(p.slot)
	local wait = M.wait_ticks(state, r)
	if human and yours_on(state) then
		wait = math.huge -- THE THROW-IN IS YOURS: rule 19 never takes a person's restart
	end
	if r.kind == M.FREE_KICK then
		-- THE FREE KICK: his button stops the dial and is the bar (free_kick.lua)
		local e = nil
		if human then
			e = free_kick.take(state, p, down)
		else
			e = free_kick.cpu_take(state, p)
		end
		if e ~= nil then
			local tk = taken(state, p, not human, "hold")
			tk.zone = e.zone
			if human and f ~= nil then
				out.mx, out.my = f.mx, f.my -- his aftertouch from the tick it is struck
			end
		end
		return out
	end
	if r.kind == M.PENALTY then
		-- THE PENALTY: he stands facing the goal; his button and stick are
		-- the penalty's (a CPU taker's brain has no say: rule 19 takes it)
		local e = nil
		if human then
			e = penalty.take(state, p, down, d) -- (never taken for him)
		elseif r.ticks >= M.wait_ticks(state, r) then
			e = penalty.cpu_take(state, p)
		end
		if e ~= nil then
			local tk = taken(state, p, not human, (e.kind == kick.POWER) and "hold" or "tap")
			tk.side = e.side
		elseif b.owner ~= p.id or b.held_by ~= 0 then
			own_corner(state, r, p) -- (cannot happen: nobody else can get to it)
		end
		return out
	end
	if r.kind == M.THROW_IN then
		if r.press == 0 and d ~= 0 and d ~= p.dir then
			face(p, d)
		end
		hold_throw(state, p) -- (he does not move: the ball stays over his head)
		if new_on(state) then
			ready_new(state, r, p, f, human, down, wait)
			return out
		end
		if down then
			local first = r.press == 0
			r.press = r.press + 1
			local ctl = (first and human and not yours_on(state)) and kick.person_ctl(state, p) or nil
			if r.press >= kick.hold_ticks(state.cfg) then
				throw(state, p, true, false)
			elseif ctl ~= nil then
				-- THE PRESS STRIKE: the tap throw on the press; it may grow
				ctl.ps = kick.PS_THROW
				ctl.ps_n = r.press
				ctl.ps_rs = 1
				throw(state, p, false, false)
			end
		elseif r.press > 0 then
			throw(state, p, false, false)
		elseif r.ticks >= wait then
			throw(state, p, false, true)
		end
		return out
	end
	-- a corner or the kick-off: his own kicks (at the kick-off his Triangle
	-- too: the through ball)
	local pd = state.pads[p.slot]
	local held = pd.kick -- the button was already down last tick
	local tri = false
	if r.kind == M.KICK_OFF then
		held = held or pd.through
		tri = f ~= nil and f.through == true
	end
	if not held and d ~= 0 and d ~= p.dir then
		face(p, d)
		p.x, p.y = corner_stand(state, r, d)
		p.ctl_dir = d
	end
	if b.owner ~= p.id or b.held_by ~= 0 then
		own_corner(state, r, p) -- (cannot happen: nobody else can get to it)
	end
	out.kick = down
	out.through = tri
	if not down and not tri and not held and r.ticks >= wait then
		if r.kind == M.KICK_OFF then
			kickoff_forced(state, r, p)
		else
			kick.strike(state, p, kick.PASS)
		end
		taken(state, p, true, "tap")
	end
	return out
end

--- control.read, between the brains' frames and the pads (not during a
-- pause). chosen[slot] is the frame chosen for each outfield player's pad
-- (his controller's or his brain's; false = neutral), human[slot] true when a
-- controller drives him. Returns nothing: it replaces chosen[slot] where the
-- restart decides the frame, and may take the restart.
function M.step(state, chosen, human)
	local fx = state.fixture
	local players = state.players
	if state.cfg.kick.press_strike == 1 then
		throw_presses(state, chosen) -- (THE PRESS STRIKE: a throw thrown on the press)
	end
	local r = fx.restart
	local locked = hold_lock(state)
	-- THE FREE KICK: who stands where he was put this tick (everybody but the
	-- taker until it is struck, then the wall for a moment)
	local fk = state.free_kick
	if fk ~= nil and (fk.hold > 0 or (r ~= nil and r.kind == M.FREE_KICK)) then
		if r ~= nil and r.kind == M.FREE_KICK then
			for t = 1, 2 do
				local squad = fx.squads[t]
				for i = 1, #squad do
					local p = players[squad[i]]
					if p.id ~= r.taker then
						chosen[p.slot] = frame_for(p.slot)
					end
				end
			end
		else
			for i = 1, #fk.wall do
				local slot = players[fk.wall[i]].slot
				chosen[slot] = frame_for(slot)
			end
		end
	end
	if r == nil and locked == 0 then
		return
	end
	local taker = r and players[r.taker]
	local tslot = taker and taker.slot or 0
	-- the taker first: he may take it this tick
	if taker ~= nil then
		local f = chosen[tslot] or nil
		if r.stage == M.RUN then
			chosen[tslot] = run(state, r, taker, f, human[tslot] == true)
		else
			chosen[tslot] = ready(state, r, taker, f, human[tslot] == true)
		end
	end
	-- nobody else's buttons count while a restart was pending this tick; the
	-- locked taker's never while he is locked
	for t = 1, 2 do
		local squad = fx.squads[t]
		for i = 1, #squad do
			local p = players[squad[i]]
			local slot = p.slot
			-- (THE PRESS STRIKE: a press that took the restart goes on over rule 20)
			if (r ~= nil and slot ~= tslot) or (p.id == locked and not carried(state, p.id)) then
				local f = chosen[slot]
				if f and (f.kick == true or f.through == true) then
					local out = frame_for(slot)
					out.mx, out.my = f.mx, f.my
					chosen[slot] = out
				end
			end
		end
	end
end

local function is_num(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local NUMBERS = { "team", "taker", "x", "y", "sx", "sy", "dir", "ticks", "press" }

--- True when state.fixture.restart of snapshot `s` is whole (or absent).
function M.check(s)
	local fx = s.fixture
	if not is_num(fx.lock) then
		return false
	end
	local r = fx.restart
	if r == nil then
		return true
	end
	if type(r) ~= "table" or (r.kind ~= M.THROW_IN and r.kind ~= M.CORNER and r.kind ~= M.KICK_OFF and r.kind ~= M.PENALTY and r.kind ~= M.FREE_KICK and r.kind ~= M.FREE) or (r.stage ~= M.RUN and r.stage ~= M.READY) then
		return false
	end
	for i = 1, #NUMBERS do
		if not is_num(r[NUMBERS[i]]) then
			return false
		end
	end
	local p = s.players[r.taker]
	return type(p) == "table" and p.role == "outfield" and p.team == r.team
end

return M
