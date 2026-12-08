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
local floor, ceil = math.floor, math.ceil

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
	if P.loose == 1 and fx.pass_aim == 1 and fx.pass_to == p.id and fx.pass_team == c.team then
		local b = c.b
		if (fx.pass_x - b.x) * b.vx + (fx.pass_y - b.y) * b.vy > 0 then
			tx, ty = fx.pass_x, fx.pass_y
		end
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, c.cfg.arrive_band)
end

return M
