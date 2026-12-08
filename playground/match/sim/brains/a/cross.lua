-- match/sim/brains/a/cross.lua
-- THE CROSS, JUDGED IN THE AIR (brain a, plan 81; rules.md rule 21b). In the
-- final third the held Triangle to a man in their box is THE CROSS (plan 79,
-- match/sim/through.lua): whipped in to meet him at head height ahead of his
-- run. Until plan 81 the brain judged it as any high ball, by who gets to it
-- once it is down at his feet and how long he then has on the ball before one
-- of theirs is on him, so it was nearly never on (1 of 125 high balls in 6 b v
-- b matches): a cross is not for his feet. Now, with fixture.cpu_heads 1 (our
-- men head and volley: brains/a/head.lua) and brain_a.cross_ready above 0,
-- the cross from out wide (the ball at least brain_a.cross_wide from the
-- middle of the pitch, across) is judged by whether its man MEETS IT IN THE
-- AIR first (M.ok):
--   * perception has judged it on the cross's own tables (perceive.lua THE
--     CARRIER'S HIGH BALLS, THE CROSS'S TABLES): ht[d] the man it is for (the
--     one in their box nearest the way he faces, so the facing picks him, as
--     a person's), hpx, hpy where it meets him with its bottom at head
--     height, hmt the tick the first of us can play it (in the air, up to his
--     height), hm who: one of us must be first to it (the man it is for, or
--     another of ours arriving in the box: either meets it first time; then
--     where he does, hmx, hmy, is the place judged below), and it must not
--     be out of play before then;
--   * HE IS FREE THERE: no outfield man of theirs can get within
--     brain_a.cross_reach of where it meets him, nor of the point
--     brain_a.cross_short short of it along its flight (where it comes down
--     through the height of a jumping header), more than
--     brain_a.cross_ready x brain_a.cross_step_ticks ticks before the ball
--     gets there: at cross_ready 1 (32 ticks, about half a second) a man of
--     theirs in the box who has to come to it does not stop the cross, one
--     already standing on the spot does: our man's run against his, a
--     contested cross, as most are; 2 lets one be there twice as long
--     before; below 1 our man must be clearer. Once he is turning to it
--     (brain.lua TURN FIRST) a quarter of a step more is allowed, so he
--     does not drop it for a tick's change;
--     Their keeper is left to the cross's own rule (never met in the goal
--     area: through.cross_off_line).
-- On, it is worth a ball forward (worth.lua FORWARD) like any other, its part
-- what it brings the ball nearer the middle of their goal (THE BALL ACROSS,
-- pass.lua: a cross gains nothing up the pitch) and its prize where it is
-- met (pass.prize), and the bonus of a ball that puts a man in on their goal
-- (brain_a.through_behind, as a runner put in behind: a free man meeting it
-- in their box has a header or a volley at goal): so a clear shot (SHOT) is
-- always taken first, and of the balls forward the better one is played. The facing tests (face.lua FACE IT
-- FIRST: he turns to the way that picks his man first), NEVER STRAIGHT BACK
-- and the rest of the high ball's tests are the same. Nothing is rolled and
-- nothing counts how many he has played: "occasional" is how often a man is
-- free in their box when the ball is out wide.
-- cross_ready 0 (or cpu_heads 0): the cross is judged as any high ball, as
-- before.

local worth_of = require("match.sim.brains.a.worth")
local perceive = require("match.sim.perceive")
local sim_through = require("match.sim.through")
local hide = require("match.sim.hide")
local kick = require("match.sim.kick")

local M = {}

local NONE = perceive.NONE
local sqrt = math.sqrt

local function num(v, d)
	if type(v) == "number" and v == v then
		return v
	end
	return d
end

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

--- Is the computer's cross on at all (brain_a.cross_ready above 0 and
-- fixture.cpu_heads 1)?
function M.is_on(c)
	local cfg = c.cfg
	if not (num(cfg.cross_ready, 0) > 0) then
		return false
	end
	local fc = c.state.cfg.fixture
	return fc ~= nil and type(fc.cpu_heads) == "number" and fc.cpu_heads >= 1
end

--- Is the high ball along facing d (perception's, for the man on the ball
-- c.p) THE CROSS this file judges (see the header)?
function M.is(c, d)
	local state, cfg = c.state, c.cfg
	if not M.is_on(c) then
		return false
	end
	local by = c.b.y
	if (by < 0 and -by or by) < num(cfg.cross_wide, 8) then
		return false
	end
	local q = state.players[c.P.ht[d]]
	return q ~= nil and sim_through.high_kind(state, c.p, q) == sim_through.CROSS
end

-- The soonest any outfield man of theirs can be within `reach` of (x, y),
-- ticks from now.
local function theirs_to(c, x, y, reach)
	local state, P = c.state, c.P
	local squad = hide.squad(state, 3 - c.team)
	local players = state.players
	local best = NONE
	for i = 1, #squad do
		local o = players[squad[i]]
		if not o.out then
			local t = perceive.time_to(P, o, x, y, reach)
			if t < best then
				best = t
			end
		end
	end
	return best
end

--- Is the cross along facing d on (see the header: its man first to it, and
-- free where he meets it)?
function M.ok(c, d)
	local P, cfg = c.P, c.cfg
	local mt = P.hmt[d]
	if mt >= NONE or P.hw[d] <= mt then
		return false
	end
	local mx, my = P.hpx[d], P.hpy[d]
	if P.hm[d] ~= P.ht[d] then
		mx, my = P.hmx[d], P.hmy[d] -- (another of ours meets it first: there)
	end
	local reach = num(cfg.cross_reach, 1.5)
	local step = num(cfg.cross_step_ticks, 32)
	local allow = num(cfg.cross_ready, 1) * step
	local mind, i = c.mind, c.i
	if mind.kw[i] == 1 and mind.kh[i] == 1 and mind.dir[i] == d then
		allow = allow + 0.25 * step -- (he is turning to it already: kept unless it is clearly off)
	end
	if theirs_to(c, mx, my, reach) <= mt - allow then
		return false
	end
	-- short of it along its flight
	local ox, oy = P.hox[d], P.hoy[d]
	local fx, fy = mx - ox, my - oy
	local len = sqrt(fx * fx + fy * fy)
	local short = num(cfg.cross_short, 3)
	if len > short then
		local x, y = mx - fx / len * short, my - fy / len * short
		if theirs_to(c, x, y, reach) <= mt - allow then
			return false
		end
	end
	return true
end

--- TURN FIRST for the cross (brain.lua ready_of): he has faced d for
-- brain_a.face_ticks, as for any through ball (face.ready), and the ball is
-- his where his foot can strike it now (kick.can_reach: at his feet, low
-- enough), not only lying flat on the grass. The held Triangle strikes the
-- cross by itself at kick.hold_ticks from his feet; a ball bobbing as he
-- runs with it was holding him on the turn until the cross had gone (about
-- a third of the crosses he turned to, measured).
function M.ready(c, d)
	local p, mind, i = c.p, c.mind, c.i
	if not M.is(c, d) then
		return false
	end
	if not (p.dir == d and mind.fd[i] == d and c.state.tick - mind.fs[i] >= c.cfg.face_ticks) then
		return false
	end
	return c.b.owner == p.id and kick.can_reach(c.state, p)
end

--- What the cross along facing d is worth (see the header), and false (it is
-- never taken beyond their back line: it is met in the air).
function M.worth(c, d, prize)
	local P, cfg, b = c.P, c.cfg, c.b
	local mx, my = P.hpx[d], P.hpy[d]
	local gx = c.gx
	local gain = sqrt((gx - b.x) * (gx - b.x) + b.y * b.y) - sqrt((gx - mx) * (gx - mx) + my * my)
	local part = cfg.pass_gain * clamp(gain / cfg.gain_scale, 0, 1) + cfg.prize_worth * prize(c, mx, my) + cfg.through_behind
	return worth_of.at(worth_of.FORWARD, part), false
end

return M
