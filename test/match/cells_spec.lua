-- test/cells_spec.lua
-- The patches of match/sim/cells.lua (plan 74): every spot of a box given to
-- its nearest seed, the middle and area of a patch, and how far a point is
-- from its patch's edge along a direction.

local T = require("test.harness")
local cells = require("match.sim.cells")

-- The patch of seed i among all of them (itself skipped). Returns xs, ys, k.
local function patch(sx, sy, i, x0, y0, x1, y1)
	local ox, oy = {}, {}
	local k = cells.cut(sx[i], sy[i], sx, sy, #sx, i, x0, y0, x1, y1, ox, oy)
	return ox, oy, k
end

-- True when polygon (ox, oy, k) has exactly the corners `want` ({ x, y }
-- pairs, any order), each to within tol.
local function same_corners(ox, oy, k, want, tol)
	if k ~= #want then
		return false
	end
	for w = 1, #want do
		local found = false
		for i = 1, k do
			if math.abs(ox[i] - want[w][1]) <= tol and math.abs(oy[i] - want[w][2]) <= tol then
				found = true
			end
		end
		if not found then
			return false
		end
	end
	return true
end

-- The offset at which polygon b is polygon a with every corner turned by f
-- (f(x, y) -> x', y'), the same way round from another starting corner
-- (exactly, or to within tol); nil when it is not.
local function shifted(ax, ay, ka, bx, by, kb, f, tol)
	if ka ~= kb then
		return nil
	end
	for off = 0, ka - 1 do
		local ok = true
		for i = 1, ka do
			local j = (i - 1 + off) % ka + 1
			local mx, my = f(ax[i], ay[i])
			if math.abs(bx[j] - mx) > tol or math.abs(by[j] - my) > tol then
				ok = false
				break
			end
		end
		if ok then
			return off
		end
	end
	return nil
end

-- An uneven layout of ten seeds in the box -50..50 x -30..30 (like a
-- formation's anchors on a pitch).
local SX = { -38, -40, -36, -39, -12, -20, -18, -10, 14, 18 }
local SY = { -24, -8, 9, 25, -26, -7, 8, 27, 5, -6 }
local X0, Y0, X1, Y1 = -50, -30, 50, 30

T.test("two seeds split a box down the middle", function()
	local sx, sy = { 2, 8 }, { 2, 2 }
	local ox, oy, k = patch(sx, sy, 1, 0, 0, 10, 4)
	T.ok(same_corners(ox, oy, k, { { 0, 0 }, { 5, 0 }, { 5, 4 }, { 0, 4 } }, 0), "the left half")
	ox, oy, k = patch(sx, sy, 2, 0, 0, 10, 4)
	T.ok(same_corners(ox, oy, k, { { 5, 0 }, { 10, 0 }, { 10, 4 }, { 5, 4 } }, 0), "the right half")
	local _, _, area = cells.centre(ox, oy, k)
	T.eq(area, 20)
end)

T.test("four seeds on a square's quarters each get their quarter", function()
	local sx, sy = { 2.5, 7.5, 7.5, 2.5 }, { 2.5, 2.5, 7.5, 7.5 }
	local want = {
		{ { 0, 0 }, { 5, 0 }, { 5, 5 }, { 0, 5 } },
		{ { 5, 0 }, { 10, 0 }, { 10, 5 }, { 5, 5 } },
		{ { 5, 5 }, { 10, 5 }, { 10, 10 }, { 5, 10 } },
		{ { 0, 5 }, { 5, 5 }, { 5, 10 }, { 0, 10 } },
	}
	for i = 1, 4 do
		local ox, oy, k = patch(sx, sy, i, 0, 0, 10, 10)
		T.ok(same_corners(ox, oy, k, want[i], 0), "quarter " .. i)
		local cx, cy, area = cells.centre(ox, oy, k)
		T.eq(cx, sx[i], "its middle is its seed")
		T.eq(cy, sy[i])
		T.eq(area, 25)
	end
end)

T.test("the patches of every seed fill the box exactly", function()
	local total = 0
	for i = 1, #SX do
		local ox, oy, k = patch(SX, SY, i, X0, Y0, X1, Y1)
		T.ge(k, 3, "seed " .. i .. " has a patch")
		local _, _, area = cells.centre(ox, oy, k)
		T.gt(area, 0)
		T.ok(cells.reach(ox, oy, k, SX[i], SY[i], 1, 0) > 0, "seed " .. i .. " is inside its own patch")
		total = total + area
	end
	T.near(total, (X1 - X0) * (Y1 - Y0), 1e-9)
end)

T.test("the middle of a square, either way round; no middle without area", function()
	local cx, cy, area = cells.centre({ 1, 3, 3, 1 }, { 2, 2, 6, 6 }, 4)
	T.eq(cx, 2)
	T.eq(cy, 4)
	T.eq(area, 8)
	cx, cy, area = cells.centre({ 1, 1, 3, 3 }, { 2, 6, 6, 2 }, 4)
	T.eq(cx, 2, "clockwise")
	T.eq(cy, 4)
	T.eq(area, 8)
	T.eq(cells.centre({ 1, 3 }, { 2, 2 }, 2), nil, "an edge")
	T.eq(cells.centre({ 0, 1, 2 }, { 0, 1, 2 }, 3), nil, "corners in a line")
end)

T.test("reach on a square: along the axes and the diagonals", function()
	local xs, ys = { -1, 1, 1, -1 }, { -1, -1, 1, 1 }
	T.eq(cells.reach(xs, ys, 4, 0, 0, 1, 0), 1)
	T.eq(cells.reach(xs, ys, 4, 0, 0, 0, -3), 1, "any length of direction")
	T.near(cells.reach(xs, ys, 4, 0, 0, 1, 1), math.sqrt(2), 1e-15)
	T.near(cells.reach(xs, ys, 4, 0, 0, -2, 2), math.sqrt(2), 1e-15)
	T.eq(cells.reach(xs, ys, 4, 0.5, 0, 1, 0), 0.5)
	T.eq(cells.reach(xs, ys, 4, 0.5, 0, -1, 0), 1.5)
	T.near(cells.reach(xs, ys, 4, 0.5, 0, 1, 1), 0.5 * math.sqrt(2), 1e-15, "the nearer edge")
	T.eq(cells.reach(xs, ys, 4, 1, 0, 1, 0), 0, "on the edge, going out")
	T.eq(cells.reach(xs, ys, 4, 1, 0, -1, 0), 2, "on the edge, going in")
	T.eq(cells.reach(xs, ys, 4, 0, 0, 0, 0), 0, "no direction")
	T.eq(cells.reach(xs, ys, 4, 2, 0, -1, 0), 0, "a point outside")
	T.eq(cells.reach({ 1, 1, -1, -1 }, { -1, 1, 1, -1 }, 4, 0.5, 0, -1, 0), 1.5, "clockwise")
end)

T.test("the other team's view (every number negated) gives exactly the negated patches", function()
	local mx, my = {}, {}
	for i = 1, #SX do
		mx[i], my[i] = -SX[i], -SY[i]
	end
	local function neg(x, y)
		return -x, -y
	end
	for i = 1, #SX do
		local ax, ay, ka = patch(SX, SY, i, X0, Y0, X1, Y1)
		local bx, by, kb = patch(mx, my, i, X0, Y0, X1, Y1)
		T.ok(shifted(ax, ay, ka, bx, by, kb, neg, 0) ~= nil, "seed " .. i .. ": the corners, exactly")
		T.eq(cells.reach(bx, by, kb, mx[i], my[i], -3, -1), cells.reach(ax, ay, ka, SX[i], SY[i], 3, 1), "reach, exactly")
		local cx, cy, area = cells.centre(ax, ay, ka)
		local dx, dy, brea = cells.centre(bx, by, kb)
		T.near(dx, -cx, 1e-12, "the middle, to within rounding")
		T.near(dy, -cy, 1e-12)
		T.near(brea, area, 1e-9)
	end
end)

T.test("a left-right mirror gives the mirrored patches, to within rounding", function()
	local my = {}
	for i = 1, #SX do
		my[i] = -SY[i]
	end
	local function flip(x, y)
		return x, -y
	end
	for i = 1, #SX do
		local ax, ay, ka = patch(SX, SY, i, X0, Y0, X1, Y1)
		local bx, by, kb = patch(SX, my, i, X0, Y0, X1, Y1)
		T.ok(same_corners(bx, by, kb, (function()
			local w = {}
			for j = 1, ka do
				w[j] = { flip(ax[j], ay[j]) }
			end
			return w
		end)(), 1e-9), "seed " .. i)
		T.near(cells.reach(bx, by, kb, SX[i], my[i], 2, -1), cells.reach(ax, ay, ka, SX[i], SY[i], 2, 1), 1e-9)
	end
end)

T.test("a seed far outside the box changes nothing", function()
	local ax, ay, ka = patch(SX, SY, 3, X0, Y0, X1, Y1)
	local sx, sy = { 1000 }, { -900 }
	for i = 1, #SX do
		sx[i + 1], sy[i + 1] = SX[i], SY[i]
	end
	local bx, by = {}, {}
	local kb = cells.cut(SX[3], SY[3], sx, sy, #sx, 4, X0, Y0, X1, Y1, bx, by)
	T.eq(kb, ka)
	for i = 1, ka do
		T.eq(bx[i], ax[i])
		T.eq(by[i], ay[i])
	end
end)

T.test("a seed on the point itself is ignored, and skip leaves one out", function()
	local ax, ay, ka = patch(SX, SY, 5, X0, Y0, X1, Y1)
	local bx, by = {}, {}
	local kb = cells.cut(SX[5], SY[5], SX, SY, #SX, 0, X0, Y0, X1, Y1, bx, by)
	T.eq(kb, ka, "its own seed, not skipped")
	for i = 1, ka do
		T.eq(bx[i], ax[i])
		T.eq(by[i], ay[i])
	end
	-- leaving seed 6 out gives seed 5 more room
	local cx, cy = {}, {}
	local kc = cells.cut(SX[5], SY[5], { SX[6] }, { SY[6] }, 1, 1, X0, Y0, X1, Y1, cx, cy)
	T.eq(kc, 4, "the whole box")
	local _, _, area = cells.centre(cx, cy, kc)
	T.eq(area, (X1 - X0) * (Y1 - Y0))
end)

T.test("a point outside the box: an empty patch, or one that does not hold it", function()
	local ox, oy = {}, {}
	T.eq(cells.cut(20, 2, { 8 }, { 2 }, 1, 0, 0, 0, 10, 4, ox, oy), 0, "every spot is nearer the seed")
	local k = cells.cut(12, 2, { 2 }, { 2 }, 1, 0, 0, 0, 10, 4, ox, oy)
	T.ok(same_corners(ox, oy, k, { { 7, 0 }, { 10, 0 }, { 10, 4 }, { 7, 4 } }, 0), "the far side of x = 7")
	T.eq(cells.reach(ox, oy, k, 12, 2, -1, 0), 0, "and reach from outside is 0")
end)
