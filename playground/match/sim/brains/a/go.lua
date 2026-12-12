-- match/sim/brains/a/go.lua
-- Intent "go" (brain a): the ball is loose and you are our first man (the
-- one of us who can get to it soonest, as perception sees it and the team
-- keeps it: brain.lua), so go and get it. Only one man a team goes.
--
-- WHERE HE TAKES IT (the owner's rule, 23 Nov 2026: "(1) hit at them with
-- pace, they can wait (2) hit towards them but contested, they can move to
-- the ball (3) hit slightly ahead of them for them to run on to"): at the
-- best point on the ball's path that is still safe, not the earliest.
--   * The SAFE WINDOW runs from the first moment he can meet the ball to
--     the last moment before any opponent could get to it (less
--     brain_a.pass_margin_ticks), before it meets a wall, the woodwork or a
--     net, goes in or goes dead (less brain_a.wall_margin_ticks), and no
--     later than where it stops: the same margins a pass is judged with.
--   * Within the window, a point is worth take_forward for each metre it is
--     up the pitch, less each metre he has to run to get within reach of it
--     (none if it comes to where he stands). He must be able to be there
--     take_early_ticks before the ball. He takes the best; ties to the
--     earliest. So a ball played at him that nobody can reach he waits for
--     (1); a contested one he comes to meet, because the window closes
--     early (2); one going past him into space he runs on to (3).
--   * He chooses at his looks (a pass struck to him makes him first man
--     and so a look). Every tick in between he checks his point is still in
--     the window and that he can still get there in time; the moment it is
--     not, he drops to the earliest point, until his next look.
--   * With no window (he cannot meet it safely at all) he goes to the
--     earliest point, as before.
-- THE RUN ONTO IT (the owner, 25 Nov 2026: "played in to the space in front
-- of the player so he can run on to it"): the man a low through ball was
-- played for (state.fixture.pass_aim: match/sim/through.lua) runs straight
-- for the point it was aimed at, from the tick he knows, whatever the
-- window says, and has it as it goes past him there in his stride (the
-- sim judged it on just that run: race.run_meet); once the ball has gone
-- past the point he goes for it as for any loose ball (the earliest point).
-- IN HIS STRIDE (the owner, 12 Dec 2026, of a replay note: "It felt weird
-- here that he had to turn to face the ball to control it and then straight
-- back again the way he was facing and running. I'd prefer it if he just
-- carried on running in same direction and takes the ball"): in that replay
-- the hardest ball there is still got to its point 10 ticks after its man,
-- who pulled up there, overran it as he stopped, was sent back at it and so
-- had turned to the ball as it came. With brain_a.run_stride 1 the man a
-- through ball is for never waits for it where the ball is the quicker of
-- the two: he runs for the point further along the ball's path that he gets
-- to just as it does, so it comes up
-- behind him and is his as he runs: at his feet, level with his carry spot
-- (dribble.lua IT CATCHES HIM UP), so "gets to" is to within
-- dribble.carry_distance of it, not the gather zone. That point is the first on the path,
-- from the point it was played to (once the ball is past that: from where
-- he can first meet it), that he would NOT be early at, after one he would
-- be; inside the safe window above, and low enough to take. No such point
-- (he is not early; the ball stops before it catches him; one of theirs
-- gets to the path first): as it was, but for two things.
--   * ON ITS PATH AHEAD OF IT: once the ball is past the point it was
--     played to, a man running ahead of it within reach of its path, the
--     way it is going, runs on to the far end of the safe window (where the
--     ball stops, at the latest) rather than turn back to meet it: the
--     point above may lie a tick beyond the window as the ball slows, and
--     he is not to turn round for that. He is ahead of it until it is level
--     with his carry spot: it is not his before then (dribble.lua IT
--     CATCHES HIM UP), and he is not to check his run as it passes his heels.
--   * HE WAITS WHERE HE PULLED UP: a man who does wait at the point (the
--     ball that cannot catch him, through.lua HE CANNOT BE CAUGHT) stays
--     put while he is within brain_a.wait_band of it. He overruns it by
--     most of a metre as he stops, which is outside arrive_band: he used
--     to be sent back at it, overran it again, and so shuffled to and fro
--     until the ball came. Within wait_band (less than the gather zone) the
--     ball still comes within his reach.
-- Otherwise this holds for every loose ball he goes for, a team-mate's pass or not: a
-- rebound or a robbed ball nobody else can reach is as well taken where it
-- suits him, and the window's safety tests are the same.
-- Every time is his own pace's (perception's), so players of different
-- speeds need nothing new.
-- A PASS RUNS ON PAST HIM (fixture.intercept_radius, dribble.lua): a ball
-- of theirs going at the intercept speed or more is his only within the
-- intercept radius of its path, so that is his reach at such a point (as
-- perception judges it); his own side's ball, or a slower one, the gather
-- zone as ever.

local perceive = require("match.sim.perceive")
local race = require("match.sim.race")

local M = {}

M.NAME = "go"

local NONE = perceive.NONE
local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt

function M.score(c)
	if c.P.loose == 1 and c.mind.first == c.p.id then
		return 1
	end
	return 0
end

--- The best place for player p to take a ball that is at(rel) = x, y, z
-- (its bottom) rel ticks from now, for rel from lo to hi, if he must be
-- there `early` ticks before it. Returns rel (-1 = nowhere), x, y.
function M.choose(c, p, lo, hi, early, at)
	local P = c.P
	local dc = c.state.cfg.dribble
	local reach, low = dc.gather_radius, dc.gather_height
	local fwd, s = c.cfg.take_forward, c.s
	local best, br, bx, by = -1e18, -1, 0, 0
	for rel = ceil(lo), floor(hi) do
		local x, y, z, r = at(rel)
		r = r or reach
		if z <= low and perceive.take_time(P, p, x, y, r) <= rel - early then
			local run = perceive.d8(x - p.x, y - p.y) - r
			if run < 0 then
				run = 0
			end
			local w = fwd * s * x - run
			if w > best then
				best, br, bx, by = w, rel, x, y
			end
		end
	end
	return br, bx, by
end

--- The safe window (ticks from now, lo and hi) on the loose ball's path for
-- player p, or nil when there is none.
function M.window(c, p)
	local P, cfg = c.P, c.cfg
	if P.loose ~= 1 or P.tn <= 0 then
		return nil
	end
	local now = P.tick - P.t0 -- the track index of now
	local lo = P.meet[p.id]
	local hi = P.tn - now
	local opp = P.first_t[3 - c.team]
	if opp < NONE and opp - cfg.pass_margin_ticks < hi then
		hi = opp - cfg.pass_margin_ticks
	end
	if P.tw < NONE and P.tw - now - cfg.wall_margin_ticks < hi then
		hi = P.tw - now - cfg.wall_margin_ticks
	end
	if not (lo < NONE) or hi < lo then
		return nil
	end
	return lo, hi
end

-- The loose ball's track point rel ticks from now (scratch, set before use).
local TP = {}
local function track_at(rel)
	local P = TP.P
	local k = TP.now + rel
	local r = nil
	if TP.cr ~= nil and P.tvx[k] * P.tvx[k] + P.tvy[k] * P.tvy[k] >= TP.cv2 then
		r = TP.cr -- their pass running on past him
	end
	return P.tx[k], P.ty[k], P.tz[k], r
end

-- His reach on the loose ball's track (A PASS RUNS ON PAST HIM): the
-- intercept radius and the speed squared it holds from, when the ball is
-- theirs and the rule is on; else nil.
local function cut_of(c)
	local cr, cv = race.cut(c.state)
	if cr == nil or c.P.last_team == 0 or c.P.last_team == c.team then
		return nil, 0
	end
	return cr, cv * cv
end

--- At a look that keeps or makes him the man who goes: choose his point.
function M.decide(c)
	local mind, i, p, P = c.mind, c.i, c.p, c.P
	mind.rt[i], mind.rlo[i], mind.rhi[i] = 0, 0, 0
	local lo, hi = M.window(c, p)
	if lo == nil then
		return
	end
	TP.P, TP.now = P, P.tick - P.t0
	TP.cr, TP.cv2 = cut_of(c)
	local rel, x, y = M.choose(c, p, lo, hi, c.cfg.take_early_ticks, track_at)
	mind.rlo[i], mind.rhi[i] = P.tick + lo, P.tick + hi
	if rel >= 0 then
		mind.rt[i] = P.tick + rel
		mind.rx[i], mind.ry[i] = x, y
	end
end

--- IN HIS STRIDE (see the header): the point on the loose ball's path that
-- player p, the man it was played for, runs on to so that it catches him as
-- he runs, looked for from `from` ticks on (the path's tick of the point it
-- was played to; 0 = from where he can first meet it). Returns x, y or nil
-- (as it was).
function M.stride(c, p, from)
	local P, cfg = c.P, c.cfg
	local on = cfg.run_stride
	if not (on ~= nil and on >= 1) then
		return nil
	end
	local lo, hi = M.window(c, p)
	if lo == nil then
		return nil
	end
	local dc = c.state.cfg.dribble
	local reach, low = dc.gather_radius, dc.gather_height
	-- (it is his at his feet, level with his carry spot, not from the edge of
	-- the gather zone behind him: dribble.lua IT CATCHES HIM UP)
	local feet = dc.carry_distance
	local now = P.tick - P.t0
	local first = ceil(lo)
	if from > first then
		first = from
	end
	local ahead = false
	local last = floor(hi)
	for rel = first, last do
		local k = now + rel
		if rel > perceive.take_time(P, p, P.tx[k], P.ty[k], feet) then
			ahead = true -- he would be there before it: he would stand and wait
		elseif ahead then
			if P.tz[k] <= low then
				return P.tx[k], P.ty[k]
			end
			return nil
		end
	end
	-- ON ITS PATH AHEAD OF IT (see the header)
	if from == 0 and last >= first then
		local b = c.b
		local sp2 = b.vx * b.vx + b.vy * b.vy
		local dx, dy = p.x - b.x, p.y - b.y
		local across = dx * b.vy - dy * b.vx
		-- (ahead of it until it is at his feet, level with his carry spot: it is
		-- not his before that. A ball already within his reach is on its way
		-- past his heels: he is not to stop for it)
		if (ahead or dx * dx + dy * dy <= reach * reach) and sp2 > 0 and dx * b.vx + dy * b.vy > -feet * sqrt(sp2)
			and across * across <= reach * reach * sp2 and p.vx * b.vx + p.vy * b.vy > 0 then
			local k = now + last
			if P.tz[k] <= low then
				return P.tx[k], P.ty[k]
			end
		end
	end
	return nil
end

-- The loose ball's path's tick (from now) at which it is at, or first past,
-- the point (x, y) it was played to.
local function path_tick(P, x, y)
	local now = P.tick - P.t0
	for rel = 0, P.tn - now do
		local k = now + rel
		if (x - P.tx[k]) * P.tvx[k] + (y - P.ty[k]) * P.tvy[k] <= 0 then
			return rel
		end
	end
	return P.tn - now
end

function M.act(c, f)
	local P, p, mind, i = c.P, c.p, c.mind, c.i
	local tx, ty = P.mx[p.id], P.my[p.id] -- the earliest point
	if P.loose == 0 then
		tx, ty = c.b.x, c.b.y
		mind.rt[i] = 0
	elseif mind.rt[i] > 0 then
		-- his chosen point: still in the window, and can he still be there?
		local rel = mind.rt[i] - P.tick
		local lo, hi = M.window(c, p)
		local ok = lo ~= nil and rel >= 0 and rel <= hi
		if ok then
			local k = P.tick - P.t0 + rel
			local x, y = P.tx[k], P.ty[k]
			local r = c.state.cfg.dribble.gather_radius
			local cr, cv2 = cut_of(c)
			if cr ~= nil and P.tvx[k] * P.tvx[k] + P.tvy[k] * P.tvy[k] >= cv2 then
				r = cr
			end
			if perceive.take_time(P, p, x, y, r) <= rel then
				tx, ty = x, y
			else
				ok = false
			end
		end
		if not ok then
			mind.rt[i] = 0 -- no longer safe: the earliest point until his next look
		end
	end
	-- THE RUN ONTO IT (see the header): the low through ball's man runs for
	-- the point it was aimed at until the ball has gone past it
	local fx = c.state.fixture
	local band_out = c.cfg.arrive_band
	if P.loose == 1 and fx.pass_aim == 1 and fx.pass_to == p.id and fx.pass_team == c.team then
		local b = c.b
		local from = 0
		if (fx.pass_x - b.x) * b.vx + (fx.pass_y - b.y) * b.vy > 0 then
			tx, ty = fx.pass_x, fx.pass_y
			from = path_tick(P, tx, ty)
			-- HE WAITS WHERE HE PULLED UP (see the header)
			local wait = c.cfg.wait_band
			if wait ~= nil and wait > band_out then
				band_out = wait
			end
		end
		-- IN HIS STRIDE: he is early for it, so he runs on and it catches him
		local sx, sy = M.stride(c, p, from)
		if sx ~= nil then
			tx, ty = sx, sy
			band_out = c.cfg.arrive_band
		end
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, band_out)
end

return M
