-- match/sim/brains/a/carry.lua
-- Intent "carry" (brain a, on the ball): run with it one of the 8 ways.
--
-- Each way is judged at the point brain_a.carry_look ahead (kept
-- brain_a.edge_room inside the lines):
--   forward  how much nearer the middle of the goal he attacks it takes him,
--            as a share of carry_look (-1..1), times carry_forward. Measured
--            to the middle of the goal, not just up the pitch, so he drifts
--            in toward the place a shot is on.
--   room     how much sooner he is there than any opponent can take the
--            ball off him there (body on the ball, match/sim/take.lua; one
--            still locked out after losing it counts from when he may take
--            again), as a share of room_ticks (-1..1), times carry_room
--   less     turn_cost for each 45 degree step of turn from where he faces,
--            and the share of carry_look by which that point lies beyond
--            the lines (a way off the pitch or into the wall is worth
--            little; from out by the wall, the way back in is worth more)
-- Band (worth.lua): a way that takes him toward goal (forward at least
-- brain_a.carry_ahead of carry_look nearer the middle of the goal) and into
-- room (there before any opponent) is a run AHEAD, chosen whenever no ball
-- forward is on, worth all three parts above. Any other way is the lowest
-- band, below a safe ball square or back, so he does not run sideways for
-- the sake of it; there he keeps the ball: room counts, and the ground he
-- would lose toward goal costs, but ground gained earns nothing (no run
-- ahead is on).
-- TAKE THE MAN ON (plan 44 step 2: a carrier who runs at the last
-- defender). When no more than brain_a.takeon_men of their outfield players
-- stand between him and their goal (goal side of the ball, within
-- takeon_lane of his line to the middle of their goal), or the ball is in
-- their final third (within a third of the pitch's length of their goal
-- line), a way toward goal counts as a run AHEAD even without room: he goes
-- at the man and the challenge (match/sim/take.lua, its one roll) decides.
-- Only while the nearest of them is there before him at the point he runs
-- for by no more than risk x takeon_ticks (at risk 0, never: then only a
-- way with room is a run ahead), and never for a point within
-- takeon_keeper of their keeper (he would take it). It is still worth its
-- room, so of two runs ahead the one with more room is preferred, and a
-- ball forward or a shot that is on still comes first (worth.lua). The
-- lines rule below still holds: he never runs it out of play doing it.
-- c.tko[d] = true for a way that is a take-on. c.croom[d]: the room part
-- of each way (-1..1; above 0: he is there before any of theirs).
-- A way he may not face (face.lua NEVER TURN BACK) is not open either:
-- c.turn_ok folds it in.
-- THE ODDS (brain_a.takeon_odds 1): he goes at a man only as far as the
-- challenge can fail: risk x takeon_ticks is scaled by 1 - take.win_chance
-- (the chance a challenge wins the ball between two equal men). So while a
-- challenge always wins (win_chance 1, the owner's rule since 25 Nov 2026:
-- a take-on is only the ball given away) he never takes a man on, and keeps
-- it or moves it instead; if challenges can be beaten again, take-ons come
-- back in step. 0 = as before (the odds not counted).
-- With the lines live (fixture.lines) a way that would have the ball out of
-- play before his look after next (two of his looks, carrier_think_ticks,
-- of running) is below every other: he never runs it out while he has
-- anything else.
-- A way he cannot turn to without losing the ball (dribble.sticky 0: too
-- sharp a turn for where the ball is, perceive.turn_kept) is not open.
-- Ties go to the first way in attack-relative order (straight at goal
-- first, then turning left), so both teams carry as mirror images.

local perceive = require("match.sim.perceive")
local trig = require("match.sim.trig")
local hide = require("match.sim.hide")
local worth_of = require("match.sim.brains.a.worth")

local M = {}

M.NAME = "carry"

local sqrt = math.sqrt
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local turn_steps = trig.turn_steps

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- May he take the man on from here (TAKE THE MAN ON)? Returns how many
-- ticks an opponent may be at the point before him (0 = no take-on).
local function takeon_allow(c)
	local cfg, b = c.cfg, c.b
	local risk = cfg.risk
	if not (risk > 0) or not (cfg.takeon_ticks > 0) then
		return 0
	end
	if risk > 1 then
		risk = 1
	end
	local allow = risk * cfg.takeon_ticks
	if cfg.takeon_odds == 1 then
		-- THE ODDS: only as far as a challenge can fail
		local tc = c.state.cfg.take
		local win = tc and tc.win_chance or 1
		if not (win < 1) then
			return 0
		end
		if win > 0 then
			allow = allow * (1 - win)
		end
	end
	local gs = c.goal.side
	local gap = c.hl - gs * b.x -- to their goal line
	if gap <= 2 * c.hl / 3 then
		return allow -- their final third
	end
	-- the men between him and their goal
	local state = c.state
	local players = state.players
	local squad = hide.squad(state, 3 - c.team)
	local ex, ey = c.gx - b.x, -b.y -- his line to the middle of their goal
	local len2 = ex * ex + ey * ey
	local lane = cfg.takeon_lane
	local men = 0
	for i = 1, #squad do
		local o = players[squad[i]]
		local qx, qy = o.x - b.x, o.y - b.y
		if gs * qx > 0 and len2 > 0 then
			local t = (qx * ex + qy * ey) / len2
			if t > 1 then
				t = 1
			elseif t < 0 then
				t = 0
			end
			local dx, dy = qx - ex * t, qy - ey * t
			if dx * dx + dy * dy <= lane * lane then
				men = men + 1
				if men > cfg.takeon_men then
					return 0
				end
			end
		end
	end
	return allow
end

--- Scores of all 8 ways into c.cs[d]; returns the best score and way.
function M.score(c)
	local cfg, P, p, b = c.cfg, c.P, c.p, c.b
	local cs = c.cs
	local look = cfg.carry_look
	local edge = cfg.edge_room
	local lim_x, lim_y = c.hl - edge, c.hw - edge
	local gx = c.gx
	local d0 = sqrt((gx - b.x) * (gx - b.x) + b.y * b.y)
	local v = P.v[p.id]
	local mine = 0
	if v > 0 then
		mine = look / v
	end
	local reach = perceive.contact_reach(c.state)
	local room_ticks = cfg.room_ticks
	-- the lines live: where the ball is out of play (perceive.edges), and
	-- where it will be by his look after next
	local lines_on, ey, xn, xp = perceive.edges(c.state)
	local soon = v * (2 * c.state.cfg.brain_a.carrier_think_ticks)
	local allow = takeon_allow(c)
	local kx, ky, kr = 0, 0, -1 -- their keeper, and how near a take-on may go to him
	if allow > 0 then
		local kid = c.state.fixture.keepers[3 - c.team]
		local kp = kid and c.state.players[kid]
		if kp then
			kx, ky, kr = kp.x, kp.y, cfg.takeon_keeper
		end
	end
	local tko = c.tko
	local best, best_d = -1e9, 0
	for r = 1, 8 do
		local d = c.world_dir[r]
		local ux, uy = b.x + DIR_X[d] * look, b.y + DIR_Y[d] * look
		local cx = clamp(ux, -lim_x, lim_x)
		local cy = clamp(uy, -lim_y, lim_y)
		local cut = sqrt((ux - cx) * (ux - cx) + (uy - cy) * (uy - cy)) -- what the lines cut off
		if cut > look then
			cut = look
		end
		local fwd = (d0 - sqrt((gx - cx) * (gx - cx) + cy * cy)) / look
		local theirs = perceive.pressure(c.state, c.team, cx, cy, reach)
		local room = 0
		if room_ticks > 0 then
			room = clamp((theirs - mine) / room_ticks, -1, 1)
		end
		-- toward goal and into room: a run AHEAD, the best thing he can do
		-- when no ball forward is on. Any other way is the lowest band
		-- (worth.lua), chosen only when there is not even a safe ball to
		-- play: then he keeps the ball, running where the room is, and not
		-- away from goal for nothing
		local less = cfg.turn_cost * turn_steps(p.dir, d) + cut / look
		local band, part = worth_of.CARRY, cfg.carry_room * room - less
		if fwd < 0 then
			part = part + cfg.carry_forward * fwd
		end
		c.croom[d] = room
		tko[d] = false
		if fwd >= cfg.carry_ahead and room > 0 then
			band, part = worth_of.AHEAD, cfg.carry_forward * fwd + cfg.carry_room * room - less
		elseif fwd >= cfg.carry_ahead and allow > 0 and theirs - mine >= -allow and (kr < 0 or (cx - kx) * (cx - kx) + (cy - ky) * (cy - ky) > kr * kr) then
			-- no room, but he takes the man on (see the header)
			band, part = worth_of.AHEAD, cfg.carry_forward * fwd + cfg.carry_room * room - less
			tko[d] = true
		end
		local sc = worth_of.at(band, part)
		if lines_on then
			-- he never runs the ball out of play: a way that has it over a
			-- line before he can look again and turn is the very last resort
			local ox, oy = b.x + DIR_X[d] * soon, b.y + DIR_Y[d] * soon
			if oy > ey or oy < -ey or ox > xp or ox < -xn then
				sc = worth_of.CARRY - worth_of.INNER - 1
				tko[d] = false
			end
		end
		if not c.turn_ok[d] then
			sc = -1e9 -- he would lose it on the turn
			tko[d] = false
		end
		cs[d] = sc
		if sc > best then
			best, best_d = sc, d
		end
	end
	return best, best_d
end

function M.act(c, f)
	local d = c.mind.dir[c.i]
	if d == 0 then
		-- no way he may turn (a person has just turned him every way: the
		-- brain thinks for his man too, and rule F1 remembers): he stands
		return false
	end
	local b = c.b
	c.mind.tx[c.i] = b.x + DIR_X[d] * c.cfg.carry_look
	c.mind.ty[c.i] = b.y + DIR_Y[d] * c.cfg.carry_look
	c.pad.stick(f, d)
end

return M
