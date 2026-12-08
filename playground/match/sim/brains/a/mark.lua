-- match/sim/brains/a/mark.lua
-- Intent "mark" (brain a, off the ball): pick up one of their men.
--
-- AT THEIR THROW-IN OR CORNER (state.fixture.restart, the other side's):
-- the men near the spot are the ones the ball can go to. Their outfield men
-- (not the taker) within brain_a.mark_range of the spot. Each of ours takes
-- the one nearest him (his 8-way run) within mark_reach of him.
--
-- IN OPEN PLAY, while they have the ball (their man on it, or their ball
-- rolling): a man of ours who is not our first man (pressing) nor the man
-- covering him (with two pressing, the second of the pair) picks up the
-- man of theirs nearest him IN HIS AREA: within
-- mark_area of his own place in the shape (shape.lua), not the man on the
-- ball. So the back line marks the forwards who come into it, and the
-- midfield the men who drop into theirs.
--
-- Never a man who stays up the pitch while they have the ball (shape.up:
-- the brain_a.stay_up furthest forward by their homes), at a restart or in
-- open play: he is the outlet, not a marker (he still goes for a loose
-- ball or presses when he is our first man).
--
-- Either way the team's memory (mind.mk) keeps two from taking the same
-- man; ties to the lower roster id. At a look he keeps his man while the
-- man is still one to mark.
--
-- WHERE. mark_gap from his man, between him and our goal and, less so, the
-- ball (open play: goal side first), or between him and both the ball and
-- our goal (a restart: a throw to his feet has to come past us). Never
-- inside the clear circle round a restart's spot (fixture.restart_clear,
-- and a little more: the match would only move him out of it), and kept
-- edge_room inside the lines.

local perceive = require("match.sim.perceive")
local shape = require("match.sim.brains.a.shape")
local hide = require("match.sim.hide")

local M = {}

M.NAME = "mark"

-- The worth of marking a man (above offering for a pass, below the run in
-- behind, going for a loose ball or pressing).
M.WORTH = 0.8

local sqrt = math.sqrt
local d8 = perceive.d8

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- The spot of their throw-in or corner, or nil. (Not their kick-off: we
-- are held in our own half outside the circle and hold our shape.)
local function their_restart(c)
	local r = c.state.fixture.restart
	if r == nil or r.team == c.team or r.kind == "kick_off" then
		return nil
	end
	return r
end

-- Is it open play and their ball (their man on it, or their pass rolling)?
local function their_ball(c)
	local P = c.P
	if c.state.fixture.restart ~= nil or P.held_team ~= 0 then
		return false
	end
	return P.owner_team == 3 - c.team or (P.loose == 1 and P.last_team == 3 - c.team)
end

-- The man covering for the team (cover.lua's rule): the next of us after
-- the man it has sent.
local function coverer(c)
	local P, team = c.P, c.team
	if c.cfg.pressers >= 2 then
		return c.pair -- (the second of the pair: press.lua)
	end
	if c.mind.first ~= P.first[team] then
		return P.first[team]
	end
	return P.second[team]
end

-- Is their man q already marked by a team-mate of squad player i?
local function claimed(c, id)
	local mind, i = c.mind, c.i
	for j = 1, #mind.mk do
		if j ~= i and mind.mk[j] == id and mind.intent[j] == M.NAME then
			return true
		end
	end
	return false
end

--- At a look: the man to mark (into mind.mk[i]) and the worth (-1e9 when
-- there is none).
function M.score(c)
	local mind, i, p = c.mind, c.i, c.p
	local r = their_restart(c)
	local cfg = c.cfg
	local state = c.state
	-- where the men to mark must be: near the spot, or in his area
	local ax, ay, range, skip = 0, 0, 0, 0
	if shape.up(c) then
		-- he stays up the pitch (shape.lua): an outlet, not a marker
		mind.mk[i] = 0
		return -1e9
	elseif r ~= nil then
		ax, ay, range, skip = r.x, r.y, cfg.mark_range, r.taker
	elseif their_ball(c) and mind.first ~= p.id and coverer(c) ~= p.id then
		ax, ay = shape.place(c)
		range, skip = cfg.mark_area, c.P.owner
	else
		mind.mk[i] = 0
		return -1e9
	end
	local squad = hide.squad(state, 3 - c.team) -- (none while they are out of the match)
	local players = state.players
	local range2 = range * range
	local best, who = 1e18, 0
	for j = 1, #squad do
		local q = players[squad[j]]
		if q.id ~= skip then
			local dx, dy = q.x - ax, q.y - ay
			if dx * dx + dy * dy <= range2 and not claimed(c, q.id) then
				local run = d8(q.x - p.x, q.y - p.y)
				if run <= cfg.mark_reach and (run < best or (run == best and q.id < who)) then
					best, who = run, q.id
				end
			end
		end
	end
	mind.mk[i] = who
	if who == 0 then
		return -1e9
	end
	return M.WORTH
end

--- Where he stands to mark his man (world x, y), or nil.
function M.target(c)
	local mind, i = c.mind, c.i
	local q = c.state.players[mind.mk[i]]
	local r = their_restart(c)
	if q == nil or (r == nil and not their_ball(c)) then
		return nil
	end
	local state = c.state
	local own = state.geom.goals[state.teams[c.team].defends]
	-- between him and the ball, and him and our goal (open play: the ball
	-- counts for half)
	local bx, by, share = c.b.x, c.b.y, 0.5
	if r ~= nil then
		bx, by, share = r.x, r.y, 1
	end
	local ax, ay = bx - q.x, by - q.y
	local la = sqrt(ax * ax + ay * ay)
	local gx, gy = own.line_x - q.x, -q.y
	local lg = sqrt(gx * gx + gy * gy)
	local ux, uy = 0, 0
	if la > 0 then
		ux, uy = ax / la * share, ay / la * share
	end
	if lg > 0 then
		ux, uy = ux + gx / lg, uy + gy / lg
	end
	local lu = sqrt(ux * ux + uy * uy)
	local gap = c.cfg.mark_gap
	local tx, ty = q.x, q.y
	if lu > 0 then
		tx, ty = q.x + ux / lu * gap, q.y + uy / lu * gap
	end
	-- outside the clear circle round the spot
	if r ~= nil then
		local clear = state.cfg.fixture.restart_clear + c.cfg.arrive_band
		local cx, cy = tx - r.x, ty - r.y
		local lc = sqrt(cx * cx + cy * cy)
		if lc < clear then
			if lc > 0 then
				tx, ty = r.x + cx / lc * clear, r.y + cy / lc * clear
			else
				tx, ty = q.x, q.y
			end
		end
	end
	local edge = c.cfg.edge_room
	tx = clamp(tx, -(c.hl - edge), c.hl - edge)
	ty = clamp(ty, -(c.hw - edge), c.hw - edge)
	return tx, ty
end

function M.act(c, f)
	local mind, i, p = c.mind, c.i, c.p
	local tx, ty = M.target(c)
	if tx == nil then
		tx, ty = mind.tx[i], mind.ty[i]
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, c.cfg.restart_band) -- (standing, he lets his man go restart_band before he steps: no shuffling on the spot)
end

return M
