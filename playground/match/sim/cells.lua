-- match/sim/cells.lua
-- Patches of a pitch (plan 74). Put a set of points (seeds) in a box and give
-- every spot of the box to the seed nearest it: each seed gets one patch,
-- a convex polygon, and the patches together fill the box exactly. A
-- formation's anchors cut the pitch this way into each man's SEGMENT, his
-- own part of it, and a tweak moves a man inside his segment.
--
-- Worked out here from plane geometry alone. A spot q is nearer to the point
-- p than to a seed s exactly when it is on p's side of the line half way
-- between them, square to the line from p to s (the perpendicular
-- bisector): (q - m) . (s - p) <= 0, with m the middle of p and s. So p's
-- patch is the box with every other seed's far side cut off, one seed at a
-- time, and cutting a convex polygon by a straight line leaves a convex
-- polygon (walk its edges, keep the corners on the near side, and add the
-- point where an edge crosses the line).
--
-- Pure and deterministic: only + - * / and math.sqrt, no pairs, nothing kept
-- between calls (the one scratch pair below is written before it is read in
-- every call, and nothing past what a call wrote is ever read). A polygon is
-- two arrays, xs[1..k] and ys[1..k], its corners in order round it; a patch
-- made by cut goes round anticlockwise (x right, y up), as its box does.
-- Mirroring the whole layout through the centre of a box centred on the
-- origin (every x and y negated, as the other team sees the pitch) gives
-- exactly the negated corners, in the same order round, from another
-- starting corner: cut and reach are then exactly mirrored, centre to within
-- rounding.

local M = {}

local sqrt = math.sqrt
local abs = math.abs

-- the polygon being cut, between one seed's cut and the next
local tx, ty = {}, {}

-- Cut polygon (ox, oy, k) by the line through (mx, my) square to (dx, dy),
-- keeping the side the direction points away from (where
-- (q - m) . d <= 0). Writes the result back into ox, oy; returns its count.
local function clip(ox, oy, k, mx, my, dx, dy)
	local n = 0
	local ax, ay = ox[k], oy[k]
	local fa = (ax - mx) * dx + (ay - my) * dy
	for i = 1, k do
		local bx, by = ox[i], oy[i]
		local fb = (bx - mx) * dx + (by - my) * dy
		-- the edge from a (the corner before) to b: a point where it crosses
		-- the line strictly (a corner on the line is kept as a corner)
		if (fa < 0 and fb > 0) or (fa > 0 and fb < 0) then
			local t = fa / (fa - fb)
			n = n + 1
			tx[n] = ax + (bx - ax) * t
			ty[n] = ay + (by - ay) * t
		end
		if fb <= 0 then
			n = n + 1
			tx[n] = bx
			ty[n] = by
		end
		ax, ay, fa = bx, by, fb
	end
	for i = 1, n do
		ox[i] = tx[i]
		oy[i] = ty[i]
	end
	return n
end

--- The patch of point (px, py): every spot of the box x0..x1, y0..y1 (x0 <
-- x1, y0 < y1) nearer to it than to any seed (sx[j], sy[j]), j = 1..n,
-- except seed number `skip` (0 = none; usually the point's own index when
-- the point is one of the seeds). A seed exactly on the point is ignored.
-- The seeds cut the box in index order. The patch's corners are written to
-- ox[1..k], oy[1..k], anticlockwise; entries past k are left as they were.
-- Returns k: 0 when nothing of the box is left (a point outside the box may
-- have an empty patch, or one that does not contain it), and a count below
-- 3 when only a corner or an edge is left (no area).
function M.cut(px, py, sx, sy, n, skip, x0, y0, x1, y1, ox, oy)
	ox[1], oy[1] = x0, y0
	ox[2], oy[2] = x1, y0
	ox[3], oy[3] = x1, y1
	ox[4], oy[4] = x0, y1
	local k = 4
	for j = 1, n do
		if j ~= skip then
			local dx, dy = sx[j] - px, sy[j] - py
			if dx ~= 0 or dy ~= 0 then
				k = clip(ox, oy, k, (px + sx[j]) / 2, (py + sy[j]) / 2, dx, dy)
				if k == 0 then
					return 0
				end
			end
		end
	end
	return k
end

-- Twice the signed area of polygon (ox, oy, k), measured from its first
-- corner (positive anticlockwise), and the sums for its centroid.
local function shoelace(ox, oy, k)
	local x0, y0 = ox[1], oy[1]
	local a2, cx, cy = 0, 0, 0
	for i = 2, k - 1 do
		local ax, ay = ox[i] - x0, oy[i] - y0
		local bx, by = ox[i + 1] - x0, oy[i + 1] - y0
		local w = ax * by - bx * ay
		a2 = a2 + w
		cx = cx + (ax + bx) * w
		cy = cy + (ay + by) * w
	end
	return a2, cx, cy
end

-- Below this area (m2) a polygon has no middle worth the name.
local TINY = 1e-9

--- The middle (centroid) and area of polygon (ox, oy, k), either way round.
-- Returns cx, cy, area; or nil when it has fewer than 3 corners or no area
-- to speak of (below 1e-9 m2), so the caller falls back to the point itself.
function M.centre(ox, oy, k)
	if k < 3 then
		return nil
	end
	local a2, sx, sy = shoelace(ox, oy, k)
	if abs(a2) < 2 * TINY then
		return nil
	end
	return ox[1] + sx / (3 * a2), oy[1] + sy / (3 * a2), abs(a2) / 2
end

--- How far point (px, py) is from the edge of the convex polygon (ox, oy, k)
-- going the way (ux, uy) (any length; it is made a unit inside). Returns the
-- distance in the polygon's units; 0 when the direction is zero, the polygon
-- has no area, or the point is not inside it (on an edge counts as inside).
function M.reach(ox, oy, k, px, py, ux, uy)
	if k < 3 then
		return 0
	end
	local l2 = ux * ux + uy * uy
	if not (l2 > 0) then
		return 0
	end
	local l = sqrt(l2)
	ux, uy = ux / l, uy / l
	-- the outward side of each edge depends on which way round it goes
	local a2 = shoelace(ox, oy, k)
	if abs(a2) < 2 * TINY then
		return 0
	end
	local turn = (a2 > 0) and 1 or -1
	local best = -1
	local ax, ay = ox[k], oy[k]
	for i = 1, k do
		local bx, by = ox[i], oy[i]
		-- outward normal of the edge a -> b (not a unit: the ratio below
		-- does not need one)
		local nx, ny = turn * (by - ay), -turn * (bx - ax)
		local out = (px - ax) * nx + (py - ay) * ny
		if out > 0 then
			return 0 -- outside this edge
		end
		local go = ux * nx + uy * ny
		if go > 0 then
			local t = (0 - out) / go -- (never -0)
			if best < 0 or t < best then
				best = t
			end
		end
		ax, ay = bx, by
	end
	if best < 0 then
		return 0
	end
	return best
end

return M
