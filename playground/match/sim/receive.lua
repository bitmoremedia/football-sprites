-- match/sim/receive.lua
-- THE MAN IT IS FOR IS THE GAME'S UNTIL HE HAS IT (plan 47; the owner, 25
-- Nov 2026: the short pass "needs to go directly towards a player ... and
-- that player needs to be AI controlled to move towards it if needed and
-- control the ball, and then become actionable by the computer player once
-- the ball is under control"). Team match only, with fixture.receive 1:
-- control.lua fills this man's pad from here, in place of whatever his
-- side's brain or a person's stick would have done. 0 (or the key absent,
-- as in the kick-about, which never comes here): nobody is driven, as
-- before.
--
--   * WHO. The man a ball to his feet is on its way to (state.fixture
--     pass_to with pass_recv = 1: a sought tap, the kick-off's tap, the
--     throw-in's tap throw, the keeper's throw to a man; fixture.lua THE
--     PASS ON ITS WAY), on either side, from the tick after it is struck
--     until the pass is over: he has it at his feet (then he is his
--     side's again: a person's control moves to him, fixture.lua SWITCHING
--     rule 4, or his brain has him), anybody else touches it, it goes out
--     or in, it all but stops, or fixture.pass_wait_ticks. Never a through
--     ball's man (he runs onto it: brains/a/go.lua) nor a man running back
--     after his goal. His own keeper, when the ball was kicked to him (plan
--     82 B, back_pass.lua): the same, and his pad is filled from here by
--     match/sim/keeper_feet.lua.
--   * WHERE (M.target), from the ball's own path (perception's free ball
--     track, match/sim/perceive.lua, the real ball model):
--       - it comes within his reach (dribble.gather_radius) of where he
--         stands, low enough to take (dribble.gather_height), and no
--         opponent gets to it first: HE COMES TO MEET IT (plan 86; the
--         owner, 1 Dec 2026: "the waiting for the ball that happens at the
--         moment in a lot of the short passes just doesn't seem
--         realistic"): while it is more than fixture.receive_meet_ticks
--         from getting within his reach of where he is, he runs along its
--         line toward it, to the earliest point of its path he can get to;
--         when it is that near he lets it come (the point of its path
--         nearest him, below), so he takes it on the move, slowing, the
--         stick let go: a turn from there is never judged (dribble.lua
--         TURN), so the first push of whoever has him next keeps it. He
--         does not come when that would put him on the ball with one of
--         theirs on him sooner after he has it than staying would, and
--         sooner than fixture.receive_safe_ticks (their first outfield man
--         to that point, perception's pace and wait for every man, as
--         perceive.pressure). receive_meet_ticks absent or below 0: as
--         before plan 86, he waits from the strike. Otherwise he WAITS
--         for it at the point of its path nearest him (on its line);
--       - it would stop short of him, or an opponent gets to it no later
--         than it gets to him: he COMES TO MEET IT at the earliest point
--         of its path he can get to;
--       - it passes wide of him: he steps ONTO ITS LINE, at the point of
--         its path he can get to in time that is nearest him (and before
--         any opponent could be there); none, the earliest he can get to.
--       He never goes anywhere else: not to his shape, to space or onside.
--   * HOW (M.frame): the pad's 8-way stick toward that point, or nothing.
--     He pushes only while the place his running would carry him to if he
--     let go now (his stop: player.decel) is further than
--     fixture.receive_line from the point, so he drops his run at once,
--     turns straight back to it if he is going the wrong way, and does not
--     overrun it. Standing, he faces the ball (match/sim/watch.lua). No
--     button is pressed for him. Then he gathers it as anybody does (a
--     loose ball within dribble.gather_radius, low enough, is his).
-- Nothing is drawn at random; only the man and the ball's path count.

local trig = require("match.sim.trig")
local race = require("match.sim.race")
local pad = require("match.sim.brains.pad")
local back_pass = require("match.sim.back_pass")
local hide = require("match.sim.hide")

local M = {}

local huge = math.huge
local NONE = race.NONE -- (perceive.NONE: never / not known)
local d8 = race.d8

--- Is the receiver brought to the ball (fixture.receive)?
function M.on(state)
	local fc = state.cfg.fixture
	local r = fc and fc.receive
	return type(r) == "number" and r >= 1
end

--- The id of the man the game brings to the ball this tick (see WHO), or 0.
function M.receiver(state)
	local fx = state.fixture
	if fx == nil or fx.pass_by == 0 or fx.pass_to == 0 or fx.pass_recv ~= 1 or not M.on(state) then
		return 0
	end
	local b = state.ball
	if b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 or fx.restart ~= nil or (fx.out_wait ~= nil and fx.out_wait > 0) then
		return 0
	end
	local q = state.players[fx.pass_to]
	if q == nil or (q.role ~= "outfield" and not back_pass.on(state, q)) or q.out or q.run_back ~= 0 or (q.floored or 0) > 0 or q.slide ~= nil then -- (floored by the keeper: nobody to bring, plan 65; nor a man in a sliding tackle, plan 77; his keeper with a ball kicked to him is brought too, plan 82 B)
		return 0
	end
	return q.id
end

-- Ticks player q needs to be within `reach` of (x, y) and allowed to have
-- the ball there, from the percept P (perceive.take_time's rule: the 8-way
-- path, his pace and wait, his touch cooldown).
local function take_time(P, q, x, y, reach)
	local d = d8(x - q.x, y - q.y) - reach
	local t = P.wait[q.id]
	if d > 0 then
		local v = P.v[q.id]
		if not (v > 0) then
			return NONE
		end
		t = t + d / v
	end
	local cool = P.cool[q.id]
	if t < cool then
		return cool
	end
	return t
end

-- Ticks until the first outfield man of the other side of team `team` can
-- be within `reach` of (x, y) and allowed to have the ball there
-- (perceive.pressure's rule, from the percept P).
local function theirs(state, P, team, x, y, reach)
	local squad = hide.squad(state, 3 - team)
	local players = state.players
	local best = NONE
	for i = 1, #squad do
		local t = take_time(P, players[squad[i]], x, y, reach)
		if t < best then
			best = t
		end
	end
	return best
end

-- The earliest index k (now .. last) of the ball's track, low enough to
-- take, that receiver q can get to in time (-1: none).
local function earliest(P, q, now, last, low, reach)
	local tx, ty, tz = P.tx, P.ty, P.tz
	for k = now, last do
		if tz[k] <= low and take_time(P, q, tx[k], ty[k], reach) <= k - now then
			return k
		end
	end
	return -1
end

--- Where the game takes receiver q (see WHERE): a point (x, y).
function M.target(state, q)
	local P = state.percept
	local b = state.ball
	if P == nil or P.loose ~= 1 or not (P.tn > 0) then
		return b.x, b.y
	end
	local dc = state.cfg.dribble
	local reach, low = dc.gather_radius, dc.gather_height
	local now = P.tick - P.t0
	if now < 0 then
		now = 0
	end
	local last = P.tn
	if now > last then
		return b.x, b.y
	end
	local tx, ty, tz = P.tx, P.ty, P.tz
	local opp = P.first_t[3 - q.team]
	if opp == nil then
		opp = NONE
	end
	-- the point of its path (low enough) nearest where he stands
	local nk, nd2 = -1, huge
	for k = now, last do
		if tz[k] <= low then
			local dx, dy = tx[k] - q.x, ty[k] - q.y
			local d2 = dx * dx + dy * dy
			if d2 < nd2 then
				nk, nd2 = k, d2
			end
		end
	end
	if nk < 0 then
		return b.x, b.y -- (never low enough within the track: toward it)
	end
	local stops_short = nk == last and nd2 > reach * reach
	local beaten = opp <= nk - now
	if not stops_short and not beaten and nd2 <= reach * reach then
		-- it comes to him: HE COMES TO MEET IT while it is not yet near
		local fc = state.cfg.fixture
		local soon = fc.receive_meet_ticks
		if type(soon) == "number" and soon >= 0 then
			-- the first point of its path within his reach of where he is
			local rk = nk
			for k = now, nk do
				if tz[k] <= low then
					local dx, dy = tx[k] - q.x, ty[k] - q.y
					if dx * dx + dy * dy <= reach * reach then
						rk = k
						break
					end
				end
			end
			if rk - now > soon then
				local ek = earliest(P, q, now, rk, low, reach)
				if ek >= 0 and ek < rk then
					-- not into a challenge that staying would have avoided
					local safe = fc.receive_safe_ticks
					if not (type(safe) == "number" and safe > 0) then
						safe = 0
					end
					local on_meet = theirs(state, P, q.team, tx[ek], ty[ek], reach) - (ek - now)
					local on_wait = theirs(state, P, q.team, tx[nk], ty[nk], reach) - (nk - now)
					if not (on_meet < on_wait and on_meet < safe) then
						return tx[ek], ty[ek] -- he goes to meet it
					end
				end
			end
		end
		return tx[nk], ty[nk] -- it is nearly there: he lets it come, on its line
	end
	-- the earliest point he can get to, and (passing wide) the nearest
	-- one he can get to in time before any opponent could be there
	local ek, wk, wd2 = -1, -1, huge
	for k = now, last do
		if tz[k] <= low then
			local rel = k - now
			if take_time(P, q, tx[k], ty[k], reach) <= rel then
				if ek < 0 then
					ek = k
				end
				if rel < opp then
					local dx, dy = tx[k] - q.x, ty[k] - q.y
					local d2 = dx * dx + dy * dy
					if d2 < wd2 then
						wk, wd2 = k, d2
					end
				end
			end
		end
	end
	if not stops_short and not beaten and wk >= 0 then
		return tx[wk], ty[wk] -- onto its line
	end
	if ek >= 0 then
		return tx[ek], ty[ek] -- to meet it
	end
	local m = P.meet[q.id]
	if m ~= nil and m < NONE then
		return P.mx[q.id], P.my[q.id]
	end
	return tx[last], ty[last]
end

--- Fill frame f for receiver q (see HOW): the stick toward his point, or
-- nothing; no buttons.
function M.frame(state, q, f)
	f.mx, f.my = 0, 0
	f.kick, f.through, f.reset = false, false, false
	local x, y = M.target(state, q)
	local line = state.cfg.fixture.receive_line
	if not (line >= 0) then
		line = 0
	end
	-- where he ends up if he lets go now
	local ex, ey = q.x, q.y
	local v = q.speed
	local dec = state.cfg.player.decel
	if v > 0 and dec > 0 then
		local stop = v * v / (2 * dec)
		ex, ey = ex + q.fx * stop, ey + q.fy * stop
	end
	local dx, dy = x - ex, y - ey
	if dx * dx + dy * dy <= line * line then
		return f -- he gets there letting go (or is there): no push
	end
	-- (plan 58; the owner, 27 Nov 2026, of the man about to receive: "keeps
	-- flipping between two directions really really quickly ... he should
	-- stay facing the ball") Running, with his stop already past the point,
	-- or on the point already: he lets go. Pushing on at it, as this did, kept him at full pace, so
	-- he ran through it, turned straight round and ran through it again,
	-- tick after tick. fixture.steady 0 = as before.
	local k = state.cfg.fixture.steady
	local steady = type(k) == "number" and k > 0
	local px, py = x - q.x, y - q.y
	if steady and v > 0 and (dx * px + dy * py <= 0 or px * px + py * py <= line * line) then
		return f -- (or he is on his point already, running: one more push is a metre and more)
	end
	local d = trig.snap8(px, py, 0)
	if steady and d ~= q.move_dir and pad.keeps(q.move_dir, px, py, k) then
		d = q.move_dir -- HE KEEPS HIS DIRECTION (brains/pad.lua)
	end
	if d ~= 0 then
		f.mx, f.my = trig.dir_vec(d)
	end
	return f
end

return M
