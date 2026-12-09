local T = require("test.harness")
local trig = require("match.sim.trig")
local vec = require("match.sim.vec")

local NAN = 0 / 0
local TOL = 1e-12

T.test("known sines and cosines in degrees", function()
	local r2, r3 = math.sqrt(0.5), math.sqrt(3) / 2
	local known = {
		{ 0, 0, 1 },
		{ 30, 0.5, r3 },
		{ 45, r2, r2 },
		{ 60, r3, 0.5 },
		{ 90, 1, 0 },
		{ 120, r3, -0.5 },
		{ 135, r2, -r2 },
		{ 180, 0, -1 },
		{ 210, -0.5, -r3 },
		{ 270, -1, 0 },
		{ 315, -r2, r2 },
		{ 360, 0, 1 },
		{ -30, -0.5, r3 },
		{ -90, -1, 0 },
		{ 390, 0.5, r3 },
		{ 22.5, math.sqrt((1 - r2) / 2), math.sqrt((1 + r2) / 2) },
	}
	for _, k in ipairs(known) do
		local s, c = trig.sincos_deg(k[1])
		T.near(s, k[2], TOL, "sin " .. k[1])
		T.near(c, k[3], TOL, "cos " .. k[1])
		T.near(trig.sin_deg(k[1]), k[2], TOL)
		T.near(trig.cos_deg(k[1]), k[3], TOL)
	end
	T.eq(trig.sin_deg(0), 0)
	T.eq(trig.cos_deg(0), 1)
	T.eq(trig.sin_deg(90), 1)
end)

T.test("radian functions match the C library closely over several turns", function()
	local worst = 0
	for i = -4000, 4000 do
		local a = i * 0.004317
		local s, c = trig.sincos(a)
		worst = math.max(worst, math.abs(s - math.sin(a)), math.abs(c - math.cos(a)))
		T.near(s * s + c * c, 1, 1e-13)
	end
	T.lt(worst, 1e-12)
	T.near(trig.sin(trig.PI / 6), 0.5, TOL)
	T.near(trig.cos(trig.PI / 3), 0.5, TOL)
	T.near(trig.sin(trig.HALF_PI), 1, TOL)
	T.near(trig.cos(trig.TWO_PI), 1, TOL)
end)

T.test("junk angles give a finite answer", function()
	for _, a in ipairs({ NAN, math.huge, -math.huge }) do
		local s, c = trig.sincos(a)
		T.eq(s, 0)
		T.eq(c, 1)
	end
end)

T.test("the 8 direction vectors are unit length, 45 degrees apart, turning left", function()
	T.eq(#trig.DIR_X, 8)
	T.eq(#trig.DIR_Y, 8)
	for dir = 1, 8 do
		local x, y = trig.DIR_X[dir], trig.DIR_Y[dir]
		T.near(x * x + y * y, 1, 1e-15)
		local s, c = trig.sincos_deg(trig.DIR_DEG[dir])
		T.near(x, c, TOL)
		T.near(y, s, TOL)
		local nx, ny = trig.dir_vec(trig.turn(dir, 1))
		T.gt(vec.cross(x, y, nx, ny), 0, "next index is to the left")
		T.near(vec.dot(x, y, nx, ny), math.sqrt(0.5), TOL)
	end
	-- components are exactly 0, +-1 or +-sqrt(0.5)
	local d = math.sqrt(0.5)
	T.eq(trig.DIR_X[1], 1)
	T.eq(trig.DIR_Y[1], 0)
	T.eq(trig.DIR_X[2], d)
	T.eq(trig.DIR_Y[2], d)
	T.eq(trig.DIR_X[3], 0)
	T.eq(trig.DIR_Y[3], 1)
	T.eq(trig.DIR_X[6], -d)
	T.eq(trig.DIR_Y[6], -d)
	T.eq(trig.DIR_Y[7], -1)
	T.near(trig.TAN_22_5, math.tan(math.rad(22.5)), 1e-15)
end)

T.test("snap8: digital inputs map to the 8 directions", function()
	local cases = {
		{ 1, 0, 1 },
		{ 1, 1, 2 },
		{ 0, 1, 3 },
		{ -1, 1, 4 },
		{ -1, 0, 5 },
		{ -1, -1, 6 },
		{ 0, -1, 7 },
		{ 1, -1, 8 },
	}
	for _, k in ipairs(cases) do
		local dir, fx, fy = trig.snap8(k[1], k[2], 0.25)
		T.eq(dir, k[3])
		T.eq(fx, trig.DIR_X[k[3]])
		T.eq(fy, trig.DIR_Y[k[3]])
	end
end)

T.test("snap8: every analogue angle lands in its 45 degree sector", function()
	for tenth = 0, 3599 do
		local deg = tenth / 10
		local from_boundary = math.abs(((deg + 22.5) % 45))
		if from_boundary > 0.01 and from_boundary < 44.99 then
			local want = math.floor((deg + 22.5) / 45) % 8 + 1
			for _, mag in ipairs({ 0.26, 0.5, 1.0 }) do
				local mx, my = mag * math.cos(math.rad(deg)), mag * math.sin(math.rad(deg))
				local dir, fx, fy = trig.snap8(mx, my, 0.25)
				T.eq(dir, want, "angle " .. deg .. " magnitude " .. mag)
				T.eq(fx, trig.DIR_X[want])
				T.eq(fy, trig.DIR_Y[want])
			end
		end
	end
end)

T.test("snap8: deadzone and junk are neutral", function()
	local dir, fx, fy = trig.snap8(0, 0, 0.25)
	T.eq(dir, 0)
	T.eq(fx, 0)
	T.eq(fy, 0)
	T.eq((trig.snap8(0.2, 0.1, 0.25)), 0)
	T.eq((trig.snap8(0.25, 0, 0.25)), 0, "exactly on the deadzone is neutral")
	T.eq((trig.snap8(0.2500001, 0, 0.25)), 1)
	T.eq((trig.snap8(0, 0, 0)), 0)
	T.eq((trig.snap8(0, 0)), 0)
	T.eq((trig.snap8(1e-9, 0, 0)), 1)
	T.eq((trig.snap8(NAN, 1, 0.25)), 0)
	T.eq((trig.snap8(1, NAN, 0.25)), 0)
	-- sector boundaries always resolve to one of the two neighbours, never neutral
	local bx, by = math.cos(math.rad(22.5)), math.sin(math.rad(22.5))
	local b = trig.snap8(bx, by, 0.25)
	T.ok(b == 1 or b == 2)
end)

T.test("dir_index and dir_vec", function()
	for dir = 1, 8 do
		T.eq(trig.dir_index(trig.dir_vec(dir)), dir)
	end
	T.eq(trig.dir_index(0, 0), 0)
	local x, y = trig.dir_vec(0)
	T.eq(x, 0)
	T.eq(y, 0)
	x, y = trig.dir_vec(9)
	T.eq(x, 0)
	T.eq(y, 0)
end)

T.test("turn sizes in 45 degree steps", function()
	local want = { 0, 1, 2, 3, 4, 3, 2, 1 }
	for from = 1, 8 do
		for k = 0, 7 do
			local to = (from - 1 + k) % 8 + 1
			T.eq(trig.turn_steps(from, to), want[k + 1])
			T.eq(trig.turn_steps(to, from), want[k + 1], "symmetric")
		end
	end
	T.eq(trig.turn_steps(0, 3), 0)
	T.eq(trig.turn_steps(3, 0), 0)
end)

T.test("signed turns: positive is to the left, a half turn is +4", function()
	T.eq(trig.turn_signed(1, 2), 1)
	T.eq(trig.turn_signed(1, 3), 2)
	T.eq(trig.turn_signed(1, 4), 3)
	T.eq(trig.turn_signed(1, 5), 4)
	T.eq(trig.turn_signed(1, 6), -3)
	T.eq(trig.turn_signed(1, 7), -2)
	T.eq(trig.turn_signed(1, 8), -1)
	T.eq(trig.turn_signed(8, 1), 1)
	T.eq(trig.turn_signed(2, 1), -1)
	T.eq(trig.turn_signed(0, 1), 0)
	for from = 1, 8 do
		for to = 1, 8 do
			local s = trig.turn_signed(from, to)
			T.eq(trig.turn(from, s), to)
			T.eq(math.abs(s), trig.turn_steps(from, to))
		end
	end
end)

T.test("turn and opposite", function()
	T.eq(trig.turn(1, 1), 2)
	T.eq(trig.turn(1, -1), 8)
	T.eq(trig.turn(8, 1), 1)
	T.eq(trig.turn(3, 8), 3)
	T.eq(trig.turn(0, 2), 0)
	T.eq(trig.opposite(1), 5)
	T.eq(trig.opposite(6), 2)
	T.eq(trig.opposite(0), 0)
	for dir = 1, 8 do
		local x, y = trig.dir_vec(dir)
		local ox, oy = trig.dir_vec(trig.opposite(dir))
		T.eq(ox, -x)
		T.eq(oy, -y)
	end
end)
