-- A pinch (playground/play/pinch.lua): what two fingers ask of the zoom.   luajit test/pinch_spec.lua
package.path = "playground/?.lua;" .. package.path
local pinch = require("play.pinch")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end
local function near(a, b, tol)
	return math.abs(a - b) <= (tol or 1e-9)
end
-- two fingers d apart about (500, 400)
local function fingers(d, o)
	o = o or {}
	local a = { id = o.a or 0, screen_x = 500 - d / 2 + (o.x or 0), screen_y = 400, pressed = o.pressed, released = o.a_up }
	local b = { id = o.b or 1, screen_x = 500 + d / 2 + (o.x or 0), screen_y = 400, pressed = o.pressed, released = o.b_up }
	return a, b
end
local SHORT = 1000
local slop = pinch.SLOP * SHORT

-- 1. fingers put down and held still, or settling by less than the slop: nothing zooms
do
	local P, t, all = pinch.new(), 0, 1
	local a, b = fingers(300, { pressed = true })
	all = all * pinch.step(P, a, b, SHORT, t)
	for i = 1, 60 do
		t = t + 1 / 60
		a, b = fingers(300 + (slop - 1) * math.sin(i)) -- (in and out, never as much as the slop)
		all = all * pinch.step(P, a, b, SHORT, t)
	end
	check(all == 1, "fingers settling on the glass zoom nothing (" .. all .. ")")
end

-- 2. a steady pinch: no jump as it begins, and all told the fingers' ratio but for the slop
do
	local P, t, all, most = pinch.new(), 0, 1, 1
	local a, b = fingers(400, { pressed = true })
	pinch.step(P, a, b, SHORT, t)
	for d = 398, 200, -2 do
		t = t + 1 / 60
		a, b = fingers(d)
		local k = pinch.step(P, a, b, SHORT, t)
		all, most = all * k, math.max(most, k)
	end
	check(most < 1.02, "a steady pinch never steps by more than its own movement (" .. most .. ")")
	check(all > 1.85 and all <= 2, "fingers brought from 400 to 200 zoom out by nearly two (" .. all .. ")")
end

-- 3. THE OWNER'S JUMP: a pinch ended with the fingers together and both lifted at once; two
-- fingers then put down far apart together zoom nothing
do
	local P, t = pinch.new(), 0
	local a, b = fingers(400, { pressed = true })
	pinch.step(P, a, b, SHORT, t)
	for d = 390, 80, -10 do
		t = t + 1 / 60
		a, b = fingers(d)
		pinch.step(P, a, b, SHORT, t)
	end
	-- (a) both lift in one event, told
	a, b = fingers(80, { a_up = true, b_up = true })
	check(pinch.step(P, a, b, SHORT, t + 1 / 60) == 1 and not pinch.on(P), "the fingers lifting ends the pinch")
	a, b = fingers(500, { pressed = true })
	check(pinch.step(P, a, b, SHORT, t + 2) == 1, "two fingers put down apart after a pinch that ended closed zoom nothing")
	a, b = fingers(499)
	check(pinch.step(P, a, b, SHORT, t + 2 + 1 / 60) == 1, "nor does their next small move")
end
do
	-- (b) the lift never told, and the new fingers not said to be pressed: the gap begins it afresh
	local P, t = pinch.new(), 0
	local a, b = fingers(400, { pressed = true })
	pinch.step(P, a, b, SHORT, t)
	for d = 390, 80, -10 do
		t = t + 1 / 60
		a, b = fingers(d)
		pinch.step(P, a, b, SHORT, t)
	end
	a, b = fingers(500)
	check(pinch.step(P, a, b, SHORT, t + 1) == 1, "after a gap, fingers far from where the last pinch ended zoom nothing")
	-- (c) other fingers, at once
	a, b = fingers(120, { a = 4, b = 5 })
	check(pinch.step(P, a, b, SHORT, t + 1 + 1 / 60) == 1, "other fingers begin a pinch of their own")
end

-- 4. one event never zooms by more than MOST, however the fingers are said to have moved
do
	local P, t = pinch.new(), 0
	local a, b = fingers(400, { pressed = true })
	pinch.step(P, a, b, SHORT, t)
	a, b = fingers(400 - slop - 1)
	pinch.step(P, a, b, SHORT, t + 0.01) -- (through the slop)
	a, b = fingers(20)
	local k = pinch.step(P, a, b, SHORT, t + 0.02)
	check(near(k, pinch.MOST), "a leap together is held to MOST (" .. k .. ")")
	a, b = fingers(900)
	k = pinch.step(P, a, b, SHORT, t + 0.03)
	check(near(k, 1 / pinch.MOST), "and a leap apart to 1 / MOST (" .. k .. ")")
	a, b = fingers(900) -- (the same place twice: the engine may say so)
	check(pinch.step(P, a, b, SHORT, t + 0.04) == 1, "fingers that have not moved zoom nothing")
end

-- 5. two fingers moved together slide and do not zoom
do
	local P, t, all, sx = pinch.new(), 0, 1, 0
	local a, b = fingers(300, { pressed = true })
	pinch.step(P, a, b, SHORT, t)
	for x = 5, 200, 5 do
		t = t + 1 / 60
		a, b = fingers(300, { x = x })
		local k, dx = pinch.step(P, a, b, SHORT, t)
		all, sx = all * k, sx + dx
	end
	check(all == 1 and near(sx, 200), "two fingers moved together slide by as much, and zoom nothing")
end

print(("%d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
