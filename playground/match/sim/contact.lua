-- match/sim/contact.lua
-- Bodies cannot overlap (team mode only; world.step calls it after every
-- player has moved and before anybody plays the ball).
--
--   * Two outfield players whose centres are nearer than two body radii
--     (player.body_radius) are pushed apart along the line between their
--     centres, each by half of the overlap. Exactly coincident centres are
--     split along the y axis by a fixed rule: the lower id toward -y.
--   * PASSING THROUGH (config fixture.pass_through = 1, the team match's
--     default; the owner, 25 Nov 2026: "Maybe they need to just pass
--     through eacj other to keep thinge mocing slickly?"): two outfield
--     players are never pushed apart, team-mates or not, so two men at the
--     ball do not bounce off each other. Everything else below holds as
--     ever: keepers keep their bodies, a pending restart's clear circle and
--     the kick-off places still move men. Missing or 0 = the push above.
--     A challenge for an owned ball is unchanged: an opponent whose body
--     gets to the ball challenges for it with the one draw (take.lua).
--   * An outfield player against a keeper: only the outfield player moves,
--     by the whole overlap, out of the keeper's body seen from above (the
--     segment from his feet to his hands, keeper.body_radius thick: a
--     circle when he stands, his length when he lies after a dive).
--   * Every push of a pass is worked out from where everyone stood at the
--     start of it and only then applied, so the result does not depend on
--     which of two players comes first in the array. A cluster can need more
--     than one pass: fixture.contact_passes of them (0 = bodies pass through
--     each other); a pass that finds no overlap ends the work.
--   * A push never takes a body through a wall or the netting of a goal: he
--     is kept inside the walls as player.move keeps him, and a push whose
--     path would cross the netting is not made.
--   * A throw-in or a corner pending (state.fixture.restart, match/sim/
--     restart.lua; plan 33 rule 17): an outfield player of the other side
--     whose centre is within fixture.restart_clear of the spot is moved out
--     to that distance, straight away from the spot (into the pitch if he
--     stands on it), as part of every pass. Once the taker stands on his
--     place with the ball he is not pushed: a team-mate who overlaps him
--     moves by the whole overlap.
--   * A kick-off pending (the restart of kind "kick_off", restart.lua THE
--     KICK-OFF): instead of the clear circle, every outfield player but the
--     taker is held to where he may stand (restart.kickoff_place: his
--     team-mates in their own half, the other side in theirs and outside
--     the centre circle). Before the passes and after them he is put there
--     outright, and each pass pushes him back there as part of it, so the
--     tick ends with nobody out of his place.
--   * A penalty pending (the restart of kind "penalty", plan 66: restart.lua
--     THE PENALTY): the same, with penalty.place for where he may stand
--     (outside the penalty area and the arc, behind the ball), and no clear
--     circle.
--   * A man out of the match (p.out, match/sim/hide.lua) has no body: he
--     is never pushed and pushes nobody. Nor has a man lying floored by the
--     keeper (p.floored, plan 65: player.lua) between two men or against a
--     keeper; a restart's clear circle and the kick-off places still move
--     him.
-- Only positions change. Velocities, facings and the ball are left alone.

local vec = require("match.sim.vec")
local pitch = require("match.sim.pitch")
local restart = require("match.sim.restart")
local penalty = require("match.sim.penalty")
local back_pass = require("match.sim.back_pass")

local M = {}

local sqrt = math.sqrt
local clamp = vec.clamp

-- Scratch, rewritten before every read: the push on each player this pass.
local push_x, push_y = {}, {}

local BODY_Z = 0.5 -- m, height at which a push is tested against the netting
local SLOP = 0.001 -- m of overlap too small to push (lets a settled cluster end its passes)

-- The point of keeper k's body (seen from above) nearest to (px, py).
local function keeper_point(k, px, py)
	local ax, ay = k.x, k.y
	local dx, dy = k.hand_x - ax, k.hand_y - ay
	local l2 = dx * dx + dy * dy
	if l2 > 1e-12 then
		local f = ((px - ax) * dx + (py - ay) * dy) / l2
		if f < 0 then
			f = 0
		elseif f > 1 then
			f = 1
		end
		return ax + dx * f, ay + dy * f
	end
	return ax, ay
end

-- The clear circle of a pending restart: an opponent of the taking side
-- inside it is pushed out to its edge. Returns true if anybody was inside.
local function clear_circle(state, rs, radius)
	local players = state.players
	local near = radius - SLOP
	local any = false
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and p.team ~= rs.team and not p.out then
			local dx, dy = p.x - rs.x, p.y - rs.y
			local d2 = dx * dx + dy * dy
			if d2 < near * near then
				any = true
				local nx, ny, over
				if d2 > 1e-12 then
					local d = sqrt(d2)
					nx, ny = dx / d, dy / d
					over = radius - d
				else
					-- on the spot itself: into the pitch, toward its middle
					local cx, cy = -rs.x, -rs.y
					local c = sqrt(cx * cx + cy * cy)
					if c > 1e-12 then
						nx, ny = cx / c, cy / c
					else
						nx, ny = 0, 1
					end
					over = radius
				end
				push_x[i], push_y[i] = push_x[i] + nx * over, push_y[i] + ny * over
			end
		end
	end
	return any
end

-- Where outfield player p may stand while the kick-off or penalty ko is
-- pending (restart.kickoff_place, penalty.place).
local function place_of(state, ko, p, x, y)
	if ko.kind == restart.PENALTY then
		return penalty.place(state, p, x, y)
	end
	return restart.kickoff_place(state, ko, p, x, y)
end

-- A kick-off (or a penalty) pending (see the header): the push that puts each outfield
-- player but the taker back where he may stand, added to the pass's
-- pushes. Returns true if anybody was out of his place.
local function kickoff_held(state, ko)
	local players = state.players
	local any = false
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and not p.out then
			local x, y = place_of(state, ko, p, p.x, p.y)
			if x ~= p.x or y ~= p.y then
				any = true
				push_x[i], push_y[i] = push_x[i] + (x - p.x), push_y[i] + (y - p.y)
			end
		end
	end
	return any
end

-- A kick-off (or a penalty) pending: everybody put where he may stand, outright.
local function kickoff_place_all(state, ko)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and not p.out then
			p.x, p.y = place_of(state, ko, p, p.x, p.y)
		end
	end
end

-- One pass. Returns true if any two bodies overlapped (or anybody was
-- inside a restart's clear circle, or out of his place at a kick-off).
local function pass(state, r, kr, through)
	local players = state.players
	local n = #players
	for i = 1, n do
		push_x[i], push_y[i] = 0, 0
	end
	local any = false
	local two = 2 * r
	local reach = r + kr
	local near = two - SLOP
	local near_k = reach - SLOP
	-- a throw-in or a corner pending: the clear circle, and the taker who
	-- stands with it is not pushed
	local fixed = 0
	local fx = state.fixture
	local rs = fx and fx.restart
	if rs ~= nil then
		if rs.stage == "ready" then
			fixed = rs.taker
		end
		if rs.kind == restart.KICK_OFF or rs.kind == restart.PENALTY then
			if kickoff_held(state, rs) then
				any = true
			end
		elseif rs.kind ~= restart.FREE_KICK then -- (a free kick: everybody stands where he was put, plan 69)
			local radius = state.cfg.fixture.restart_clear
			if radius > 0 and clear_circle(state, rs, radius) then
				any = true
			end
		end
	end
	for i = 1, n - 1 do
		local a = players[i]
		local a_out = a.role == "outfield" or back_pass.on(state, a) -- (a keeper playing the ball with his feet is an outfield body: plan 82 B)
		local a_gone = a.out or (a.floored or 0) > 0 or a.slide ~= nil
		for j = i + 1, n do
			local b = players[j]
			local b_out = b.role == "outfield" or back_pass.on(state, b)
			if a_gone or b.out or (b.floored or 0) > 0 or b.slide ~= nil then -- (a man out of the match has no body: match/sim/hide.lua; nor one floored, plan 65, or in a sliding tackle, plan 77)
				-- nothing between them
			elseif a_out and b_out and not through then -- (passing through: nothing between them)
				local dx, dy = b.x - a.x, b.y - a.y
				local d2 = dx * dx + dy * dy
				if d2 < near * near then
					any = true
					local nx, ny, over
					if d2 > 1e-12 then
						local d = sqrt(d2)
						nx, ny = dx / d, dy / d
						over = two - d
					else
						nx, ny = 0, 1 -- coincident: a (lower id) to -y, b to +y
						if a.id > b.id then
							ny = -1
						end
						over = two
					end
					local ha, hb = over * 0.5, over * 0.5
					if a.id == fixed then
						ha, hb = 0, over
					elseif b.id == fixed then
						ha, hb = over, 0
					end
					push_x[i], push_y[i] = push_x[i] - nx * ha, push_y[i] - ny * ha
					push_x[j], push_y[j] = push_x[j] + nx * hb, push_y[j] + ny * hb
				end
			elseif a_out ~= b_out and kr > 0 then
				local o, k, oi = a, b, i
				if b_out then
					o, k, oi = b, a, j
				end
				if k.role == "keeper" then
					local qx, qy = keeper_point(k, o.x, o.y)
					local dx, dy = o.x - qx, o.y - qy
					local d2 = dx * dx + dy * dy
					if d2 < near_k * near_k then
						any = true
						local nx, ny, over
						if d2 > 1e-12 then
							local d = sqrt(d2)
							nx, ny = dx / d, dy / d
							over = reach - d
						else
							-- on his very middle: out of his goal, the way the pitch runs
							local g = state.geom.goals[k.k_goal]
							nx, ny = -(g and g.side or 1), 0
							over = reach
						end
						push_x[oi], push_y[oi] = push_x[oi] + nx * over, push_y[oi] + ny * over
					end
				end
			end
		end
	end
	if not any then
		return false
	end
	local geom = state.geom
	local lo, hi = pitch.x_range(geom, r, true)
	local ly = geom.wall_y - r
	for i = 1, n do
		local px, py = push_x[i], push_y[i]
		if px ~= 0 or py ~= 0 then
			local p = players[i]
			local x0, y0 = p.x, p.y
			local x1 = clamp(x0 + px, lo, hi)
			local y1 = clamp(y0 + py, -ly, ly)
			local g = geom.goals[pitch.goal_index(x1)]
			if not pitch.net_between(geom, g, x0, y0, BODY_Z, x1, y1, BODY_Z) then
				p.x, p.y = x1, y1
			end
		end
	end
	return true
end

--- PASSING THROUGH (see the header): outfield bodies are not pushed apart.
function M.passing_through(state)
	local v = state.cfg.fixture.pass_through
	return type(v) == "number" and v >= 1
end

--- Push apart every two bodies that overlap (see the header).
function M.step(state)
	local ko = restart.kickoff_pending(state) or restart.penalty_pending(state)
	if ko ~= nil then
		kickoff_place_all(state, ko)
	end
	local cfg = state.cfg
	local r = cfg.player.body_radius
	if r > 0 then
		local kr = cfg.keeper.body_radius
		if not (kr > 0) then
			kr = 0
		end
		local passes = vec.whole(cfg.fixture.contact_passes, 0)
		local through = M.passing_through(state)
		for _ = 1, passes do
			if not pass(state, r, kr, through) then
				break
			end
		end
	end
	if ko ~= nil then
		kickoff_place_all(state, ko) -- (the last pass may have pushed a body back over a line)
	end
end

--- How far apart (m) the two nearest outfield players are short of touching:
-- the largest overlap left, 0 when nobody overlaps (always 0 while they
-- pass through each other: then an overlap is no fault). For tools and checks.
function M.worst_overlap(state)
	if M.passing_through(state) then
		return 0
	end
	local players = state.players
	local two = 2 * state.cfg.player.body_radius
	local worst = 0
	for i = 1, #players - 1 do
		local a = players[i]
		if a.role == "outfield" and not a.out then
			for j = i + 1, #players do
				local b = players[j]
				if b.role == "outfield" and not b.out then
					local dx, dy = b.x - a.x, b.y - a.y
					local over = two - sqrt(dx * dx + dy * dy)
					if over > worst then
						worst = over
					end
				end
			end
		end
	end
	return worst
end

return M
