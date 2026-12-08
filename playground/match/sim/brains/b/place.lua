-- match/sim/brains/b/place.lua
-- Brain b's one idea (plan 74): where a man stands when he holds his place.
-- Handed to brain a's pads as its `place` (brains/a/brain.lua M.pads), so
-- shape.place, and with it support.lua and mark.lua, read it; everything
-- else is brain a's.
--
-- HIS SPOT. The formation's anchors rule: the three-phase blend of his
-- anchors for where the ball is (brains/a/shape.lua M.anchor, M.ball_up; a
-- keeper's ball = the midfield anchors), moved across toward the ball by
-- brain_a.slide_across and leaned up by brain_a.shape_lean of half the
-- pitch while his side has the ball, back by it while the other side has
-- it, kept inside where brain a lets a place be (no deeper than `deepest`,
-- edge_room inside the lines). None of brain a's own lines is drawn over it
-- (the level back line, compact, line_screen, the men who stay up): where
-- the formation puts the lines is where they are.
--
-- THE BALANCE. His place is his spot plus his kept shift (mind.vx, vy,
-- attack-relative m). The shift is cut again every brain_b.cut_ticks, man i
-- on the ticks where (tick + i) % cut_ticks == 0, so about one man a tick:
-- the BLOCK is the box round his side's spots grown by brain_b.block_room
-- each way and kept inside the pitch less edge_room; `home` is the middle
-- of his patch of it (match/sim/cells.lua) among the other men's spots,
-- `now` the middle of his patch among where the other men of his side
-- really are; shift = brain_b.balance x (now - home), never longer than
-- brain_b.shift_max. Everybody on his spot = no shift, the side stands in
-- its formation; a team-mate gone from his spot (pressing, running, on the
-- ball) leaves a hole, the middle of the patches round it moves into it,
-- and the men round it move toward it. A reset of play (perception's
-- reset) clears every shift.
--
-- A side whose formation has no three phases, or brain_a.phases off: brain
-- a's own place (at returns nil).
--
-- Everything is worked out in attack-relative terms (s = the side of the
-- goal the team attacks), in squad order, so both teams are mirror images.
-- The scratch arrays below are written before they are read in every call.

local shape = require("match.sim.brains.a.shape")
local perceive = require("match.sim.perceive")
local cells = require("match.sim.cells")

local M = {}

local sqrt = math.sqrt
local floor = math.floor

-- scratch: the side's spots, where its men are, a patch's corners
local sx, sy, qx, qy = {}, {}, {}, {}
local ox, oy = {}, {}

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- The ball as this side's shape reads it: live (not a keeper's ball, as
-- brain a has it), how far up the pitch, and the lean (attack-relative m).
local function situation(c)
	local P, cfg = c.P, c.cfg
	local live = P.held_team == 0 or c.state.fixture.restart ~= nil
	if not live then
		return false, 0.5, 0
	end
	local lean = 0
	if P.poss == c.team then
		lean = cfg.shape_lean * c.hl
	elseif P.poss ~= 0 then
		lean = -cfg.shape_lean * c.hl
	end
	return true, shape.ball_up(c), lean
end

-- Player id's spot (attack-relative along, across; see the header).
local function spot(c, id, live, f, lean)
	local cfg = c.cfg
	local ta, tc = shape.anchor(c, id, f)
	if live then
		tc = tc + cfg.slide_across * (c.s * c.b.y)
		ta = ta + lean
	end
	local edge = cfg.edge_room
	ta = clamp(ta, -cfg.deepest * c.hl, c.hl - edge)
	tc = clamp(tc, -(c.hw - edge), c.hw - edge)
	return ta, tc
end

-- Spot plus shift, kept where a place may be (attack-relative).
local function settle(c, ta, tc, vx, vy)
	local cfg = c.cfg
	local edge = cfg.edge_room
	ta = clamp(ta + vx, -cfg.deepest * c.hl, c.hl - edge)
	tc = clamp(tc + vy, -(c.hw - edge), c.hw - edge)
	return ta, tc
end

-- The four brain_b knobs, or nil when the config has none (then nobody
-- shifts: the anchors alone).
local function knobs(state)
	local kb = state.cfg.brain_b
	if type(kb) ~= "table" then
		return nil
	end
	return kb
end

--- Once a call, before anybody looks (brains/a/brain.lua M.pads): the
-- staggered cut of the shifts (see the header), into c.mind.vx, vy.
function M.tick(c)
	local mind = c.mind
	local vx, vy = mind.vx, mind.vy
	local squad = c.state.fixture.squads[c.team]
	local n = #squad
	local kb = knobs(c.state)
	if c.P.reset == 1 or kb == nil or not shape.phased(c) then
		for i = 1, n do
			vx[i], vy[i] = 0, 0
		end
		return
	end
	local every = floor(kb.cut_ticks)
	if not (every >= 1) then
		every = 1
	end
	local tick = c.state.tick
	local due = false
	for i = 1, n do
		if (tick + i) % every == 0 then
			due = true
		end
	end
	if not due then
		return
	end
	local cfg, s = c.cfg, c.s
	local players = c.state.players
	local live, f, lean = situation(c)
	-- every spot, and the box round them
	local x0, y0, x1, y1 = 1e18, 1e18, -1e18, -1e18
	for j = 1, n do
		local a, b = spot(c, squad[j], live, f, lean)
		sx[j], sy[j] = a, b
		local p = players[squad[j]]
		qx[j], qy[j] = s * p.x, s * p.y
		if a < x0 then
			x0 = a
		end
		if a > x1 then
			x1 = a
		end
		if b < y0 then
			y0 = b
		end
		if b > y1 then
			y1 = b
		end
	end
	-- the block: grown by block_room, kept inside the pitch less edge_room
	-- (never so far in that a spot is left outside it)
	local room, edge = kb.block_room, cfg.edge_room
	local la, lc = c.hl - edge, c.hw - edge
	local bx0 = clamp(x0 - room, -la, la)
	local bx1 = clamp(x1 + room, -la, la)
	local by0 = clamp(y0 - room, -lc, lc)
	local by1 = clamp(y1 + room, -lc, lc)
	if bx0 > x0 then
		bx0 = x0
	end
	if bx1 < x1 then
		bx1 = x1
	end
	if by0 > y0 then
		by0 = y0
	end
	if by1 < y1 then
		by1 = y1
	end
	local ok = bx1 > bx0 and by1 > by0
	local bal, most = kb.balance, kb.shift_max
	for i = 1, n do
		if (tick + i) % every == 0 then
			local dx, dy = 0, 0
			if ok then
				local px, py = sx[i], sy[i]
				local k = cells.cut(px, py, sx, sy, n, i, bx0, by0, bx1, by1, ox, oy)
				local hx, hy = cells.centre(ox, oy, k)
				if hx ~= nil then
					k = cells.cut(px, py, qx, qy, n, i, bx0, by0, bx1, by1, ox, oy)
					local nx, ny = cells.centre(ox, oy, k)
					if nx ~= nil then
						dx, dy = bal * (nx - hx), bal * (ny - hy)
						local l2 = dx * dx + dy * dy
						if most >= 0 and l2 > most * most then
							local r = most / sqrt(l2)
							dx, dy = dx * r, dy * r
						end
					end
				end
			end
			vx[i], vy[i] = dx, dy
		end
	end
end

--- His place (world x, y) for the man c.p, squad index c.i (shape.place
-- asks it first; support.lua and mark.lua ask through shape.place for the
-- man they are scoring, who is always c.p); nil = brain a's own place.
function M.at(c)
	if not shape.phased(c) then
		return nil
	end
	local live, f, lean = situation(c)
	local ta, tc = spot(c, c.p.id, live, f, lean)
	local i = c.i
	ta, tc = settle(c, ta, tc, c.mind.vx[i], c.mind.vy[i])
	return c.s * ta, c.s * tc
end

-- The context `note` fills in for itself (rewritten every call): the fields
-- shape.anchor, ball_up and phased read.
local nc = {}

--- Adds b's fields to the probe records brain a wrote for this team this
-- call, probe[n0 + i] for squad index i: b_sx, b_sy his spot, b_x, b_y his
-- place, b_vx, b_vy his shift (all world m). Nothing is added while b
-- falls back to brain a's place.
function M.note(state, team, probe, n0)
	nc.state, nc.team, nc.cfg, nc.P, nc.b = state, team, state.cfg.brain_a, state.percept, state.ball
	nc.s = perceive.side(state, team)
	nc.hl, nc.hw = state.geom.half_length, state.geom.half_width
	if not shape.phased(nc) then
		return
	end
	local mind = state.minds[team]
	local squad = state.fixture.squads[team]
	local s = nc.s
	local live, f, lean = situation(nc)
	for i = 1, #squad do
		local rec = probe[n0 + i]
		if type(rec) == "table" and rec.team == team and rec.i == i then
			local ta, tc = spot(nc, squad[i], live, f, lean)
			local vx, vy = mind.vx[i], mind.vy[i]
			local pa, pc = settle(nc, ta, tc, vx, vy)
			rec.b_sx, rec.b_sy = s * ta, s * tc
			rec.b_x, rec.b_y = s * pa, s * pc
			rec.b_vx, rec.b_vy = s * vx, s * vy
		end
	end
end

return M
