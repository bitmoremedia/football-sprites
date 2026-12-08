-- match/sim/brains/a/cover.lua
-- Intent "cover" (brain a, off the ball): they have the ball and our first
-- man is going at it (press.lua); the SECOND man (the next of us who could
-- get to the ball, perception's second) does not go at it too, nor stand
-- level with the presser: he gets goal side of him, brain_a.cover_depth
-- behind the ball on the line from the ball to the middle of our goal, so a
-- carrier who beats the presser runs into him. Only when that point is no
-- more than cover_reach from him (a forward far up the pitch does not run
-- back to do it), only while the ball is within cover_zone of half the
-- pitch of our goal line (where a man beaten is a chance; further up, in a
-- 3-minute game, the side stays on the front foot), and never at their
-- throw-in or corner. Only while one man presses (brain_a.pressers 1):
-- with two, the second is the second presser (press.lua THE PAIR) and
-- nobody covers.

local perceive = require("match.sim.perceive")

local M = {}

M.NAME = "cover"

-- The worth of covering (below pressing and going for a loose ball, above
-- every other job off the ball).
M.WORTH = 0.95

local sqrt = math.sqrt

--- The cover point (world x, y), or nil when there is none.
function M.point(c)
	local P, b, state = c.P, c.b, c.state
	local own = state.geom.goals[state.teams[c.team].defends]
	local dx, dy = own.line_x - b.x, -b.y
	local len = sqrt(dx * dx + dy * dy)
	if not (len > 0) then
		return nil
	end
	local depth = c.cfg.cover_depth
	if depth > len then
		depth = len
	end
	return b.x + dx / len * depth, b.y + dy / len * depth
end

function M.score(c)
	local P, p = c.P, c.p
	local team = c.team
	if P.owner_team ~= 3 - team or c.state.fixture.restart ~= nil then
		return -1e9
	end
	-- two press (press.lua THE PAIR): the second goes at the ball, nobody
	-- covers (the gap left is the price)
	if c.cfg.pressers >= 2 then
		return -1e9
	end
	-- only where it is dangerous: the ball no further from our goal line
	-- than cover_zone of half the pitch (1 = halfway)
	if c.s * c.b.x > (c.cfg.cover_zone - 1) * c.hl then
		return -1e9
	end
	-- the next of us after the man the team has sent
	local second = P.second[team]
	if c.mind.first ~= P.first[team] then
		second = P.first[team]
	end
	if c.mind.first == p.id or c.mind.first == 0 or second ~= p.id then
		return -1e9
	end
	local x, y = M.point(c)
	if x == nil or perceive.d8(x - p.x, y - p.y) > c.cfg.cover_reach then
		return -1e9
	end
	return M.WORTH
end

function M.act(c, f)
	local mind, i, p = c.mind, c.i, c.p
	local x, y = M.point(c)
	if x == nil then
		x, y = mind.tx[i], mind.ty[i]
	end
	mind.tx[i], mind.ty[i] = x, y
	c.pad.go(f, p, x, y, c.cfg.arrive_band, c.cfg.arrive_band)
end

return M
