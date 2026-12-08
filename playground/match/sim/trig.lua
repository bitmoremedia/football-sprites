-- match/sim/trig.lua
-- Deterministic trigonometry and the 8-direction helpers.
--
-- Sine/cosine come from a 1-degree table built at load time with nothing but
-- + - * / (a Taylor polynomial on [0, 45] degrees plus symmetry), then a short
-- polynomial correction for the fraction of a degree. No math.sin/cos anywhere,
-- so results are bit-identical on every platform. Accuracy is about 1e-15 for
-- angles within a few turns of zero.
--
-- Most sim code should not need angles at all: directions are unit vectors and
-- players are locked to the 8 directions below.
--
-- Direction indices (0 = neutral):
--   1 = +x   2 = +x+y   3 = +y   4 = -x+y   5 = -x   6 = -x-y   7 = -y   8 = +x-y
-- Going up the index turns from +x toward +y (the "left" of vec.perp).

local M = {}

local floor = math.floor
local sqrt = math.sqrt
local huge = math.huge

local PI = 3.141592653589793
local DEG = PI / 180 -- radians per degree

M.PI = PI
M.TWO_PI = PI * 2
M.HALF_PI = PI / 2
M.DEG = DEG

-- Taylor kernels, accurate to better than 1e-16 for |x| <= pi/4.
local function sin_poly(x)
	local x2 = x * x
	return x * (1 - x2 / 6 * (1 - x2 / 20 * (1 - x2 / 42 * (1 - x2 / 72 * (1 - x2 / 110 * (1 - x2 / 156 * (1 - x2 / 210)))))))
end

local function cos_poly(x)
	local x2 = x * x
	return 1 - x2 / 2 * (1 - x2 / 12 * (1 - x2 / 30 * (1 - x2 / 56 * (1 - x2 / 90 * (1 - x2 / 132 * (1 - x2 / 182 * (1 - x2 / 240)))))))
end

-- Tables indexed 0..360 (whole degrees).
local SIN, COS = {}, {}

do
	-- First quadrant from the kernels (always evaluated within 45 degrees).
	local qs, qc = {}, {}
	for d = 0, 90 do
		if d <= 45 then
			qs[d] = sin_poly(d * DEG)
			qc[d] = cos_poly(d * DEG)
		else
			qs[d] = cos_poly((90 - d) * DEG)
			qc[d] = sin_poly((90 - d) * DEG)
		end
	end
	qs[0], qc[0] = 0, 1
	qs[90], qc[90] = 1, 0
	for d = 0, 360 do
		local s, c
		if d <= 90 then
			s, c = qs[d], qc[d]
		elseif d <= 180 then
			s, c = qs[180 - d], -qc[180 - d]
		elseif d <= 270 then
			s, c = -qs[d - 180], -qc[d - 180]
		else
			s, c = -qs[360 - d], qc[360 - d]
		end
		-- avoid negative zero in the tables
		if s == 0 then
			s = 0
		end
		if c == 0 then
			c = 0
		end
		SIN[d], COS[d] = s, c
	end
end

--- Sine and cosine of an angle in degrees. Returns sin, cos.
function M.sincos_deg(deg)
	if not (deg == deg) or deg == huge or deg == -huge then
		return 0, 1
	end
	local t = deg - 360 * floor(deg / 360) -- [0, 360]
	local i = floor(t + 0.5)
	local d = (t - i) * DEG -- remainder in radians, |d| <= half a degree
	if i < 0 then
		i = 0
	elseif i > 360 then
		i = 360
	end
	local d2 = d * d
	local sd = d * (1 - d2 / 6 * (1 - d2 / 20))
	local cd = 1 - d2 / 2 * (1 - d2 / 12 * (1 - d2 / 30))
	local s, c = SIN[i], COS[i]
	return s * cd + c * sd, c * cd - s * sd
end

--- Sine and cosine of an angle in radians. Returns sin, cos.
function M.sincos(rad)
	return M.sincos_deg(rad / DEG)
end

function M.sin(rad)
	local s = M.sincos_deg(rad / DEG)
	return s
end

function M.cos(rad)
	local _, c = M.sincos_deg(rad / DEG)
	return c
end

function M.sin_deg(deg)
	local s = M.sincos_deg(deg)
	return s
end

function M.cos_deg(deg)
	local _, c = M.sincos_deg(deg)
	return c
end

----------------------------------------------------------------------------
-- 8-direction lock
----------------------------------------------------------------------------

local D = sqrt(0.5)

--- tan(22.5 degrees): the boundary between an axis sector and a diagonal one.
M.TAN_22_5 = sqrt(2) - 1
local T = M.TAN_22_5

--- Unit vectors of the 8 directions, indexed 1..8. Constant: never modify.
M.DIR_X = { 1, D, 0, -D, -1, -D, 0, D }
M.DIR_Y = { 0, D, 1, D, 0, -D, -1, -D }
--- Angle of each direction in degrees (for views; the sim does not use it).
M.DIR_DEG = { 0, 45, 90, 135, 180, 225, 270, 315 }

--- Snap a stick vector to the nearest of the 8 directions.
-- Returns dir, fx, fy where dir is 1..8, or 0, 0, 0 when the stick is inside
-- the deadzone (length <= deadzone). Uses comparisons only (45 degree sectors
-- split at tan 22.5), so keyboard, d-pad, analogue and touch sticks all give
-- exactly the same 8 results.
function M.snap8(mx, my, deadzone)
	if not (mx == mx) or not (my == my) then
		return 0, 0, 0
	end
	local ax, ay = mx, my
	if ax < 0 then
		ax = -ax
	end
	if ay < 0 then
		ay = -ay
	end
	local dz = deadzone or 0
	if ax * ax + ay * ay <= dz * dz then
		return 0, 0, 0
	end
	local dir
	if ay <= ax * T then
		dir = (mx > 0) and 1 or 5
	elseif ax <= ay * T then
		dir = (my > 0) and 3 or 7
	elseif mx > 0 then
		dir = (my > 0) and 2 or 8
	else
		dir = (my > 0) and 4 or 6
	end
	return dir, M.DIR_X[dir], M.DIR_Y[dir]
end

--- Unit vector of a direction index. Returns 0, 0 for neutral (or junk).
function M.dir_vec(dir)
	local x = M.DIR_X[dir]
	if x == nil then
		return 0, 0
	end
	return x, M.DIR_Y[dir]
end

--- Direction index of the nearest of the 8 directions to (fx, fy); 0 for zero.
function M.dir_index(fx, fy)
	local dir = M.snap8(fx, fy, 0)
	return dir
end

--- Size of the turn between two directions in 45 degree steps: 0..4.
-- Returns 0 if either is neutral.
function M.turn_steps(from, to)
	if from < 1 or from > 8 or to < 1 or to > 8 then
		return 0
	end
	local d = (to - from) % 8
	if d > 4 then
		d = 8 - d
	end
	return d
end

--- Signed turn from one direction to another in 45 degree steps: -3..4.
-- Positive = toward the left (from +x toward +y). A half turn is +4.
-- Returns 0 if either is neutral.
function M.turn_signed(from, to)
	if from < 1 or from > 8 or to < 1 or to > 8 then
		return 0
	end
	local d = (to - from) % 8
	if d > 4 then
		d = d - 8
	end
	return d
end

--- Direction reached by turning `steps` 45 degree steps to the left of `dir`
-- (negative steps turn right). Neutral stays neutral.
function M.turn(dir, steps)
	if dir < 1 or dir > 8 then
		return 0
	end
	return (dir - 1 + steps) % 8 + 1
end

--- The direction opposite to dir (0 stays 0).
function M.opposite(dir)
	return M.turn(dir, 4)
end

return M
