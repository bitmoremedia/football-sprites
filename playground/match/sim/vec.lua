-- match/sim/vec.lua
-- Tiny 2D vector helpers working on plain numbers (multiple returns, no tables,
-- no allocation). Pure and deterministic: only + - * / and math.sqrt.
-- Convention: a "left perpendicular" of (x, y) is (-y, x), i.e. a quarter turn
-- from +x toward +y. Signed quantities (cross, spin, turn direction) follow it.

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local huge = math.huge

--- True when v is a number that is neither NaN nor infinite.
function M.finite(v)
	return type(v) == "number" and v == v and v ~= huge and v ~= -huge
end

function M.dot(ax, ay, bx, by)
	return ax * bx + ay * by
end

--- z component of the 3D cross product. Positive when b is to the left of a.
function M.cross(ax, ay, bx, by)
	return ax * by - ay * bx
end

--- Left perpendicular (quarter turn from +x toward +y).
function M.perp(x, y)
	return -y, x
end

function M.len2(x, y)
	return x * x + y * y
end

function M.len(x, y)
	return sqrt(x * x + y * y)
end

function M.dist2(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	return dx * dx + dy * dy
end

function M.dist(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	return sqrt(dx * dx + dy * dy)
end

--- Safe normalise. Returns nx, ny, length, ok.
-- A zero (or non-finite) vector returns 0, 0, 0, false. Never produces NaN.
function M.normalize(x, y)
	local l2 = x * x + y * y
	if not (l2 > 0) or l2 == huge then
		return 0, 0, 0, false
	end
	local l = sqrt(l2)
	if not (l > 0) then
		return 0, 0, 0, false
	end
	return x / l, y / l, l, true
end

--- Rotate (x, y) by an angle given as its sine s and cosine c.
-- Positive sine turns from +x toward +y.
function M.rotate(x, y, s, c)
	return x * c - y * s, x * s + y * c
end

--- Rotate (x, y) by the angle whose tangent is t, keeping its length.
-- Handy for small aiming errors expressed as a sideways fraction: no angle
-- and no trig needed. t = 0.1 turns about 5.7 degrees toward the left.
function M.rotate_tan(x, y, t)
	local c = 1 / sqrt(1 + t * t)
	local s = t * c
	return x * c - y * s, x * s + y * c
end

function M.clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

--- Limit the length of (x, y) to max_len. Returns x, y, length_after.
function M.clamp_len(x, y, max_len)
	local l2 = x * x + y * y
	if max_len <= 0 then
		return 0, 0, 0
	end
	if l2 <= max_len * max_len then
		return x, y, sqrt(l2)
	end
	local l = sqrt(l2)
	local k = max_len / l
	return x * k, y * k, max_len
end

--- A whole count (ticks, steps) from a config number: floor(v), or lo when v
-- is below lo, NaN or infinite. The one rule every module uses for tick counts.
function M.whole(v, lo)
	if not (v >= lo) or v == huge then
		return lo
	end
	return floor(v)
end

function M.lerp(a, b, t)
	return a + (b - a) * t
end

--- Move value v toward target by at most step (step >= 0).
function M.approach(v, target, step)
	if v < target then
		v = v + step
		if v > target then
			v = target
		end
	elseif v > target then
		v = v - step
		if v < target then
			v = target
		end
	end
	return v
end

return M
