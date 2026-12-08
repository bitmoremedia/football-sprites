-- match/sim/segments.lua
-- A person's own formation, one phase at a time (plan 74; plan 76 A2;
-- match/config/formations.lua SEGMENTS). One side's anchors of one phase,
-- in metres, are moved by its moves: each man a share of the way from his
-- built-in anchor toward the edge of his segment, the patch of the block
-- that is nearer his anchor than any team-mate's (match/sim/cells.lua).
--
-- The match (fixture.move_anchors) and the formation editor (match/api.lua
-- api.tactic) both call this, so the editor draws exactly what the match
-- plays.
--
-- Pure and deterministic: only + - * / and math.sqrt, no pairs, nothing kept
-- between calls (the scratch polygon below is written by cells.cut before
-- cells.reach reads it, in every call).

local vec = require("match.sim.vec")
local cells = require("match.sim.cells")

local M = {}

local finite = vec.finite
local sqrt = math.sqrt
local min = math.min
local max = math.max

-- the segment being worked out, one man at a time
local ox, oy = {}, {}

--- Move one phase's anchors.
--   sx, sy   the n built-in anchors of the phase, in metres (read only)
--   n        how many
--   moves    one entry per man 1..n: false/nil, or a table whose [ph] is
--            nil or { along, across } (each -1..1)
--   ph       the phase key ("def", "mid" or "att")
--   s        the side's attacking direction along x (+1 or -1)
--   x1, y1   the pitch's half length and half width less the edge
--            (fixture.segment_edge); both > 0
--   room     fixture.segment_room (the block is the anchors' box and this
--            much more; not finite or < 0 = the whole pitch less the edge)
--   use      fixture.segment_use
--   nx, ny   written: where each man stands, 1..n
-- Every segment is cut round the built-in anchors, so one man's move never
-- changes another's segment.
function M.move(sx, sy, n, moves, ph, s, x1, y1, room, use, nx, ny)
	local bx0, by0, bx1, by1 = -x1, -y1, x1, y1
	local ax0, ay0, ax1, ay1 = 1e18, 1e18, -1e18, -1e18
	for i = 1, n do
		ax0, ax1 = min(ax0, sx[i]), max(ax1, sx[i])
		ay0, ay1 = min(ay0, sy[i]), max(ay1, sy[i])
	end
	if finite(room) and room >= 0 then
		-- the block: the box round the ten anchors and `room` more, inside
		-- the pitch (and never so far in that an anchor is left outside)
		bx0, bx1 = min(ax0, max(-x1, ax0 - room)), max(ax1, min(x1, ax1 + room))
		by0, by1 = min(ay0, max(-y1, ay0 - room)), max(ay1, min(y1, ay1 + room))
	end
	for i = 1, n do
		local e = moves[i]
		local v = e and e[ph]
		nx[i], ny[i] = sx[i], sy[i]
		if v then
			-- the move in metres' terms: along the pitch toward the goal
			-- he attacks, across it toward his own left
			local dx, dy = s * v[1], s * v[2]
			local len = sqrt(dx * dx + dy * dy)
			if len > 0 then
				local kk = cells.cut(sx[i], sy[i], sx, sy, n, i, bx0, by0, bx1, by1, ox, oy)
				local go = min(1, len) * use * cells.reach(ox, oy, kk, sx[i], sy[i], dx, dy) / len
				nx[i], ny[i] = sx[i] + dx * go, sy[i] + dy * go
			end
		end
	end
end

return M
