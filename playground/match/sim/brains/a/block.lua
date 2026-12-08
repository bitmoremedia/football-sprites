-- match/sim/brains/a/block.lua
-- Intent "block" (brain a, off the ball): they have the ball, and one of
-- their carrier's pass lines is ON (perception judges his 8 lines whichever
-- side he is on: percept.lm .. loy; on = a team-mate of his gets to it
-- brain_a.pass_margin_ticks before any of us, and wall_margin_ticks before
-- it is out), going forward for them. A man of ours near that line steps
-- into it, so the pass is not on any more.
--
-- WHO. Not our first man or the man covering. Of the lines that are on, he
-- takes the one whose line (from where it leaves the carrier's foot to
-- where his team-mate would take it) passes nearest him, within
-- block_reach, that no team-mate is already blocking (the team's memory,
-- mind.bl: one man a line). He keeps his line while it is still on.
--
-- WHERE. The point of the line nearest him, but no nearer the carrier than
-- keep_clear (he does not run into the man on the ball: that is the
-- presser's job), nor beyond where the receiver would take it.
--
-- Never with fixture.no_cut_out (plan 50, match/sim/fixture.lua A PASS IS
-- NEVER CUT OUT): a pass runs on through a man in its line, so stepping
-- into it stops nothing; he keeps his place or his man instead, and the
-- side reacts to where the ball ends up.

local trig = require("match.sim.trig")
local dribble = require("match.sim.dribble")

local M = {}

M.NAME = "block"

-- The worth of blocking a line (below covering, above marking a man).
M.WORTH = 0.88

local DIR_X = trig.DIR_X

-- Is their carrier's line d on, going forward for them?
local function on(c, d)
	local P, cfg = c.P, c.cfg
	if P.lm[d] == 0 or P.lot[d] - P.lmt[d] < cfg.pass_margin_ticks or P.lw[d] - P.lmt[d] < cfg.wall_margin_ticks then
		return false
	end
	-- forward for them is toward our goal
	return -c.s * (P.lmx[d] - P.lox[d]) > 0
end

-- The point of line d nearest (x, y), kept between keep_clear from where it
-- leaves the carrier and where the receiver takes it; and its distance.
local function nearest(c, d, x, y)
	local P = c.P
	local ax, ay = P.lox[d], P.loy[d]
	local ex, ey = P.lmx[d] - ax, P.lmy[d] - ay
	local len2 = ex * ex + ey * ey
	if not (len2 > 0) then
		return ax, ay, 1e18
	end
	local len = math.sqrt(len2)
	local t = ((x - ax) * ex + (y - ay) * ey) / len2
	local lo = c.cfg.keep_clear / len
	if t < lo then
		t = lo
	end
	if t > 1 then
		t = 1
	end
	local px, py = ax + ex * t, ay + ey * t
	local dx, dy = px - x, py - y
	return px, py, math.sqrt(dx * dx + dy * dy)
end

-- Is line d blocked by a team-mate of squad player i already?
local function claimed(c, d)
	local mind, i = c.mind, c.i
	for j = 1, #mind.bl do
		if j ~= i and mind.bl[j] == d and mind.intent[j] == M.NAME then
			return true
		end
	end
	return false
end

function M.score(c)
	local P, p, mind, i = c.P, c.p, c.mind, c.i
	mind.bl[i] = 0
	if P.owner_team ~= 3 - c.team or P.lc ~= P.owner or c.state.fixture.restart ~= nil or mind.first == p.id then
		return -1e9
	end
	if dribble.no_cut(c.state.cfg) then
		return -1e9 -- A PASS IS NEVER CUT OUT (see the header): a man in the line cannot stop it
	end
	local reach = c.cfg.block_reach
	local best, bd = reach, 0
	for r = 1, 8 do
		local d = c.world_dir[r]
		if on(c, d) and not claimed(c, d) then
			local _, _, dist = nearest(c, d, p.x, p.y)
			if dist <= best then
				best, bd = dist, d
			end
		end
	end
	if bd == 0 then
		return -1e9
	end
	mind.bl[i] = bd
	return M.WORTH
end

function M.act(c, f)
	local mind, i, p, P = c.mind, c.i, c.p, c.P
	local d = mind.bl[i]
	local tx, ty = mind.tx[i], mind.ty[i]
	if d ~= 0 and P.lc ~= 0 and P.lc == P.owner then
		tx, ty = nearest(c, d, p.x, p.y)
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, c.cfg.arrive_band)
end

return M
