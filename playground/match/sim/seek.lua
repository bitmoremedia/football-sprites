-- match/sim/seek.lua
-- The team match's sought pass: the tap pass finds a man (the owner, 23 Nov
-- 2026: "its supposed to seek out a player (so may need to vary in length
-- and power in order to get to him) if no pass is on (create a vision
-- funnel for that player) then it can just pass generically in to space but
-- if there is someone close enough to pass to it should make sure it gets
-- to them").
--
-- kick.step hands a tap swing that meets the ball to M.strike, but only
-- when the config has a `pass` section, which only the team match has
-- (match/config/fixture_defaults.lua). The sandbox never comes here and
-- strikes its taps exactly as it always has, as through.lua's Triangle.
--
--   * WHICH TAPS. Every tap whose swing meets the ball (the man on it, or a
--     ball he meets first time) that kick.style, with his real facing,
--     strikes as a pass. The finish (a tap facing the goal line close in)
--     is struck exactly as before and is never sought.
--   * EVERY MAN'S FUNNEL IS AS WIDE AS HIS PASSING SAYS (pass.aim 2;
--     match/sim/funnel.lua M.arc_of): in open play the arc of THE FUNNEL
--     below is not pass.arc but the man's own, from his passing. Not a
--     throw-in's (M.pick).
--   * A PERSON'S MAN aims by HIS AIM instead of the next two (pass.aim 1;
--     match/sim/funnel.lua; the owner, 11 Dec 2026: "prioritise the player
--     in that direction ... within a tolerance level, if multiple players
--     are within a view funnel then pick the best option"): his own funnel,
--     as wide as his passing says, the best man in it, and no wide look.
--   * THE FUNNEL (M.aim). His outfield team-mates whose unit way from the
--     ball, dotted with the way he faces, is at least 1 - pass.arc (0.15:
--     about 32 degrees either side, so the funnels of the 8 ways overlap and
--     every team-mate in range is in at least one), and who are within
--     pass.range of the ball. Of several, the one with the lowest
--     dist * (1 + off), off = (1 - dot) / arc (0 dead in line, 1 at the
--     funnel's edge): the nearest, but a man off to the side counts as
--     further. Ties: the lowest id. pass.arc 0: no funnel (and no wide
--     look).
--   * THE WIDE LOOK (plan 47; the owner, 25 Nov 2026: "can make it that
--     no passes are miss placed. maybe widen the passing funnel"). Nobody
--     in the funnel: of the team-mates within pass.range whose dot is at
--     least 1 - pass.arc_wide (1.0: anywhere in the half in front of him),
--     the one nearest his facing by angle; ties the nearer, then the lowest
--     id. pass.arc_wide 0 (or no wider than pass.arc): no wide look, as
--     before. Only when both are empty does the tap go into space.
--     (Team-mates out of the match, hide.lua, are never found, nor a man
--     lying floored by the keeper, plan 65.) THE KEEPER (plan 82 B,
--     funnel.lua, pass.keeper 1): with nobody of his outfield team-mates
--     in the funnel, his own keeper standing set in it, before the wide
--     look (not for the throw-in's aim, M.pick).
--   * WHERE (plan 47; the owner, 25 Nov 2026: "it needs to go directly
--     towards a player (not for them to run on to - we have the throughball
--     for that)"). With pass.lead 0 (the default): to his feet where he is
--     as it is struck, running or not; he is brought to it (THE MAN IT IS
--     FOR, below). With pass.lead 1, as before: to his feet where he will
--     be. Standing: at him. Running: the point on his run (the way he is
--     going, at his own pace) he reaches as the ball does, worked out again
--     from the ball's time to the last point ROUNDS times; his run is cut
--     off through.edge inside the touchlines and goal lines. (M.leads; the
--     throw-in's tap throw and the keeper's throw to a man read it too.)
--   * THE MAN IT IS FOR is the game's until he has it (fixture.receive,
--     match/sim/receive.lua): he drops his run, waits for it on its line
--     or comes to meet it, whoever drives his side.
--   * PACE (plan 86; the owner, 1 Dec 2026: "They need to be played as if
--     they are going beyond the player so that he can then control it as it
--     comes to him at pace"). Weighted as if it were for a point
--     pass.run_on metres beyond that point: struck so that the ball, rolling
--     as the ball model slows it (the pace table, M.pace_table:
--     ball.roll_distance tick by tick from pass.speed_max), would come to
--     rest that far past him; never firmer than pass.speed_max. On this
--     grass the pace left at a point depends only on how far the ball has
--     still to roll, so every pass gets to its man at the same pace, the
--     pace that rolls run_on metres (27 m: about 24 m/s; until plan 86 it
--     was set as pass.arrive_speed 22 m/s, which is about 22.6 m, with a
--     softest strike pass.speed_min 24). A 5 m pass is soft, a 28 m one
--     firm. Along the grass (the pass's own loft, kick.pass_loft).
--   * NOBODY IN THE FUNNEL (or arc 0), or the way to him would make the tap
--     the finish (kick.style with the facing turned to him): today's pass,
--     along his facing at kick.pass_speed, into space.
--   * THE STRIKE (M.strike) is kick.strike's own tap with his facing turned
--     to the man for that one call (the kick's error, the release of the
--     ball, his cooldowns and the "kick" event are kick.lua's), then the
--     ball's pace set (loft kept). It is a pass: it does not stop him. The
--     event gets to (the man's id), speed (the pace) and sought = true. His
--     real facing is put back at once. A sought pass has NO aftertouch: its
--     window is closed, so the stick cannot bend it away from the man (a
--     pass into space keeps its aftertouch).
--   * THE PRESS STRIKE (kick.lua): a person's ball struck along his facing
--     on the press and settled as a pass when he lets go is aimed by
--     M.reaim: the team-mate M.aim finds from where the ball was struck,
--     with his place and facing then; the way and the pace from where the
--     ball is now.
--   * Perception judges the carrier's taps with the same M.aim and the same
--     pace table (match/sim/perceive.lua), so the two cannot disagree on
--     who, where and how fast.

local through = require("match.sim.through")
local funnel = require("match.sim.funnel")
local back_pass = require("match.sim.back_pass")
local race = require("match.sim.race")

local M = {}

local sqrt = math.sqrt

local ROUNDS = 3 -- times the running man's point is worked out again from the ball's time to the last one
local MOST = 400 -- ticks: the longest the pace table runs

-- Scratch for the strike (rewritten before every read): the pace table.
local ts, tv = { [0] = 0 }, { [0] = 0 }
-- A stand-in for the striker with his facing turned (kick.style reads team,
-- x, y and fx only).
local proxy = { team = 0, x = 0, y = 0, fx = 0, fy = 0 }

--- The pace table: a ball rolling along the grass from pass.speed_max, as
-- ball.step slows it (ball.roll_distance tick by tick): s[k] how far it has
-- gone and v[k] its pace (m/s) k ticks after it was struck, k = 0..n, until
-- it lies still (v[n] is then 0) or MOST ticks. Clears what lies beyond.
-- Returns n. Any slower ball is the same ball from the tick it is that slow.
-- (match/sim/race.lua's pace table: the through ball reads the same one.)
function M.pace_table(state, s, v)
	return race.pace_table(state, state.cfg.pass.speed_max, MOST, s, v)
end

--- Where in the pace table the ball is going at `sp` m/s (race.lua).
M.index_of_speed = race.index_of_speed
local dist_at, speed_at, index_of_dist = race.dist_at, race.speed_at, race.index_of_dist

M.dist_at = dist_at
M.index_of_dist = index_of_dist

--- How far the pace table's ball (s, n: M.pace_table) has rolled when it
-- has pass.run_on metres left to roll: where it is going at the pace a
-- sought pass gets to its man at (PACE in the header). A run_on below 0
-- counts as 0.
function M.arrive_at(state, s, n)
	local r = state.cfg.pass.run_on
	if not (r > 0) then
		r = 0
	end
	return s[n] - r
end

--- The pace (m/s) a sought pass is struck at to go `dist` metres with
-- pass.run_on metres still to roll (PACE in the header), never above
-- pass.speed_max, and the ticks it takes to get there at that pace (from
-- the strike; if it stops short, the ticks until it lies still). s, v, n:
-- the pace table (M.pace_table); sa: M.arrive_at, if the caller has it.
function M.pace(state, dist, s, v, n, sa)
	local hi = state.cfg.pass.speed_max
	-- where the table's ball has that far left to roll, and so where it
	-- must be going from to cover dist by then
	if sa == nil then
		sa = M.arrive_at(state, s, n)
	end
	local from = sa - dist
	local sp
	if not (from > 0) then
		sp = v[0]
	else
		sp = speed_at(v, n, index_of_dist(s, n, from))
	end
	if sp > hi then
		sp = hi
	end
	-- its time to cover dist at that pace
	local x0 = M.index_of_speed(v, n, sp)
	local x1 = index_of_dist(s, n, dist_at(s, n, x0) + dist)
	return sp, x1 - x0
end

local pick, feet -- M.aim's two halves (below)

--- Does a ball played to a man lead him on his run (pass.lead 1: the point
-- on his run he reaches as the ball does), or go to where he is when it is
-- struck (pass.lead 0, plan 47)? Read by the throws to a man too
-- (match/sim/restart.lua, match/sim/keeper_throw.lua). A config without
-- the key leads, as before.
function M.leads(state)
	local pc = state.cfg.pass
	local lead = pc and pc.lead
	return lead == nil or lead >= 1
end

--- The sought pass by player p, struck from the ball at (bx, by) with p
-- facing (fx, fy) and standing at (hx, hy) (where kick.style sees him).
-- s, v, n: the pace table. `ahead` (ticks, nil = 0): the strike is that
-- many ticks away, so every team-mate is taken to be where his run has
-- taken him by then (perception's judgement of a tap chosen now; the strike
-- itself passes nothing). Returns the team-mate q it is for, the unit way
-- it leaves on (ux, uy), its pace (m/s), the point it is played to (px,
-- py) and the ticks it takes to get there; or nil when it is not sought
-- (nobody in the funnel, or the way to him would be the finish). `kick` is
-- kick.lua (it requires this module).
function M.aim(state, kick, p, hx, hy, fx, fy, bx, by, s, v, n, ahead)
	local adt = 0
	if ahead ~= nil and ahead > 0 then
		adt = ahead * state.dt
	end
	local q = pick(state, p, fx, fy, bx, by, adt)
	if q == nil then
		return nil
	end
	return feet(state, kick, p, q, hx, hy, fx, fy, bx, by, s, v, n, adt)
end

--- The press strike's tap (kick.lua, THE PRESS STRIKE: a ball struck along
-- his facing on the press, settled as a pass when the button comes up): the
-- team-mate is the one M.aim finds from the ball's place at the strike (b0x,
-- b0y) with p standing at (hx, hy) facing (fx, fy) as he was then; the ball
-- is pointed to his feet, and given its pace, from where it is now (bx, by).
-- Returns q, ux, uy, pace (as M.aim) or nil.
function M.reaim(state, kick, p, hx, hy, fx, fy, b0x, b0y)
	local b = state.ball
	local n = M.pace_table(state, ts, tv)
	local q = pick(state, p, fx, fy, b0x, b0y, 0)
	if q == nil then
		return nil
	end
	return feet(state, kick, p, q, hx, hy, fx, fy, b.x, b.y, ts, tv, n, 0)
end

-- M.aim's funnel: the team-mate (seen adt seconds ahead) a tap struck from
-- (bx, by) along (fx, fy) is for, or nil. `narrow`: the funnel only, never
-- the wide look (M.pick_funnel). THE FUNNEL and THE WIDE LOOK with the
-- pass's keys (match/sim/funnel.lua, shared with the low through ball).
-- His own keeper may be found (funnel.lua THE KEEPER, plan 82 B) with
-- pass.keeper 1, unless `no_keeper` (M.pick: the throw-in's aim).
function pick(state, p, fx, fy, bx, by, adt, narrow, no_keeper, as_was)
	local pc = state.cfg.pass
	local keeper = not no_keeper and back_pass.enabled(state.cfg)
	if not as_was and funnel.aimed(state, p) then
		-- HIS AIM (funnel.lua): a person's man. His own funnel, the best man in
		-- it, and no wide look. (`as_was`: not the throw-in's aim, M.pick.)
		return (funnel.aim_pick(state, p, fx, fy, bx, by, adt, keeper))
	end
	local arc = pc.arc
	if not as_was then
		arc = funnel.arc_of(state, p, arc) -- (pass.aim 2: as wide as his passing says)
	end
	return funnel.pick(state, p, fx, fy, bx, by, adt, arc, pc.arc_wide, pc.range, narrow, keeper)
end

--- The team-mate in the funnel itself (never the wide look) of a tap by p
-- struck from (bx, by) along the unit way (fx, fy), or nil: the man he is
-- facing (kick.lua, THE HELD KICK IS ALWAYS STRUCK FROM HIS FEET).
function M.pick_funnel(state, p, fx, fy, bx, by)
	return pick(state, p, fx, fy, bx, by, 0, true)
end

--- The funnel alone (THE FUNNEL in the header): the team-mate a tap by p
-- struck from (bx, by) along the unit way (fx, fy) is for, every team-mate
-- seen adt seconds ahead (0 = where he is), or nil. (The team match's new
-- throw-in aims its throws at him: match/sim/restart.lua.)
-- (Never HIS AIM: a throw is always for somebody, as it was.)
function M.pick(state, p, fx, fy, bx, by, adt)
	return pick(state, p, fx, fy, bx, by, adt or 0, false, true, true)
end

--- The outfield team-mate a tap by p in open play, struck from (bx, by)
-- along the unit way (fx, fy), is for, or nil (never his keeper): the
-- funnel and the wide look, or for a person's man HIS AIM (kick.lua THE
-- OPEN BALL GOES TO ITS MAN AT ONCE).
function M.pick_open(state, p, fx, fy, bx, by)
	return pick(state, p, fx, fy, bx, by, 0, false, true)
end

--- HIS AIM as it stands, for whoever shows it (match/api.lua pass_look):
-- is p's ball aimed by it, how wide his funnel is (degrees either side),
-- how far it reaches (m), and the man a tap along (fx, fy) from (bx, by)
-- would be for now (or nil).
-- One of the computer's men with pass.aim 2 (funnel.lua EVERY MAN'S
-- FUNNEL): his funnel is as wide, reaches pass.range, and the man is the
-- one in the funnel itself (never the wide look's).
function M.look(state, p, fx, fy, bx, by)
	local pc = state.cfg.pass
	if pc == nil then
		return false
	end
	if funnel.aimed(state, p) then
		return true, funnel.aim_half(state.cfg, p), pc.aim_range or pc.range, pick(state, p, fx, fy, bx, by, 0)
	end
	if (pc.aim or 0) >= 2 and pc.arc > 0 then
		return true, funnel.aim_half(state.cfg, p), pc.range, pick(state, p, fx, fy, bx, by, 0, true)
	end
	return false
end

-- M.aim to team-mate q from the ball at (bx, by): see M.aim.
function feet(state, kick, p, q, hx, hy, fx, fy, bx, by, s, v, n, adt)
	-- to his feet: where he is, or where his run takes him as the ball gets
	-- there
	local qx, qy = q.x + q.vx * adt, q.y + q.vy * adt
	local px, py = qx, qy
	local dx, dy = px - bx, py - by
	local dist = sqrt(dx * dx + dy * dy)
	local sa = M.arrive_at(state, s, n)
	local sp, ticks = M.pace(state, dist, s, v, n, sa)
	local rv = 0
	if M.leads(state) then
		rv = sqrt(q.vx * q.vx + q.vy * q.vy)
	end
	if rv > 0 then
		local rx, ry = q.vx / rv, q.vy / rv
		local pace = rv * state.dt
		local edge = state.cfg.through and state.cfg.through.edge or 0
		local room = through.room(state, qx, qy, rx, ry, edge)
		local t = 0
		for _ = 1, ROUNDS do
			if ticks == t then
				break
			end
			t = ticks
			local run = pace * t
			if run > room then
				run = room
			end
			px, py = qx + rx * run, qy + ry * run
			dx, dy = px - bx, py - by
			dist = sqrt(dx * dx + dy * dy)
			sp, ticks = M.pace(state, dist, s, v, n, sa)
		end
	end
	local ux, uy = fx, fy
	if dist > 0 then
		ux, uy = dx / dist, dy / dist
	end
	-- the way to him must still be a pass, not the finish
	proxy.team, proxy.x, proxy.y, proxy.fx, proxy.fy = p.team, hx, hy, ux, uy
	if kick.style(state, proxy, kick.PASS) ~= kick.PASS then
		return nil
	end
	return q, ux, uy, sp, px, py, ticks
end

--- THE GOAL KICK'S PASS (plan 62; match/sim/keeper.lua THE GOAL KICK IS OFF
-- THE GROUND): the tap pass of keeper p, the ball on the grass at his feet,
-- facing the unit way (fx, fy): to the team-mate the funnel (or the wide
-- look) finds from the ball, at the sought pass's own pace, the pass's
-- loft. Returns the man (nil: nobody, the pass into space along his facing
-- at kick.pass_speed), the unit way and the velocity (along the grass, up).
-- nil alone when the config has no `pass` section.
function M.from_spot(state, kick, p, fx, fy)
	local cfg = state.cfg
	if cfg.pass == nil then
		return nil
	end
	local b = state.ball
	local n = M.pace_table(state, ts, tv)
	local q, ux, uy, sp = M.aim(state, kick, p, p.x, p.y, fx, fy, b.x, b.y, ts, tv, n)
	if q == nil then
		ux, uy = fx, fy
		sp = kick.launch_speed(cfg, p, kick.PASS, kick.PASS)
	end
	local loft = kick.launch_loft(cfg, kick.PASS, kick.PASS)
	return q, ux, uy, sp * sqrt(1 - loft * loft), sp * loft
end

--- A tap swing by outfield player p meets the ball (kick.step, team match
-- only; see the header). Strikes it and returns the "kick" event.
function M.strike(state, p, kick)
	if kick.style(state, p, kick.PASS) ~= kick.PASS then
		return kick.strike(state, p, kick.PASS) -- the finish, as ever
	end
	local b = state.ball
	local n = M.pace_table(state, ts, tv)
	local q, ux, uy, sp = M.aim(state, kick, p, p.x, p.y, p.fx, p.fy, b.x, b.y, ts, tv, n)
	if q == nil then
		return kick.strike(state, p, kick.PASS) -- into space
	end
	local fx, fy = p.fx, p.fy
	p.fx, p.fy = ux, uy
	local e = kick.strike(state, p, kick.PASS)
	p.fx, p.fy = fx, fy
	local base = kick.launch_speed(state.cfg, p, kick.PASS, kick.PASS)
	if base > 0 then
		local k = sp / base
		b.vx, b.vy, b.vz = b.vx * k, b.vy * k, b.vz * k
	end
	kick.cancel_aftertouch(b) -- no stick on a ball played to a man
	e.speed = sp
	e.to = q.id
	e.sought = true
	return e
end

return M
