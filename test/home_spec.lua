-- The way home from the world (playground/world/home.lua): the football over the ground, and
-- what is a press on it.   luajit test/home_spec.lua
package.path = "playground/?.lua;" .. package.path
local home = require("world.home")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

-- the picture: whole at any size, clear at its corners, black in the middle panel, the same
-- on the left as on the right but for its shade, and smooth (some of its edge part clear)
for _, n in ipairs({ 34, 68, 102 }) do
	local p = home.picture(n)
	check(#p == n * n * 4, "the ball's picture is whole at " .. n)
	local function at(x, y)
		return p:byte(((y - 1) * n + x - 1) * 4 + 1, ((y - 1) * n + x) * 4)
	end
	check(select(4, at(1, 1)) == 0 and select(4, at(n, n)) == 0, "clear at its corners")
	check((at(n / 2, n / 2)) < 60 and select(4, at(n / 2, n / 2)) == 255, "a black panel faces us")
	local soft, odd = 0, 0
	for y = 1, n do
		for x = 1, n do
			local a = select(4, at(x, y))
			soft = soft + ((a > 0 and a < 255) and 1 or 0)
			odd = odd + (a ~= select(4, at(n + 1 - x, y)) and 1 or 0)
		end
	end
	check(soft > n and odd == 0, "its edge is smooth and round")
end

for _, u in ipairs({ 1, 3 }) do
	-- it comes in as the stadium goes, with no jump
	local last = 0
	for w = 60 * u, 0, -0.25 do
		local a = home.shows(w, u)
		check(a >= last and a - last < 0.06, "it comes in evenly")
		last = a
	end
	check(home.shows(home.SIZE * u, u) == 0, "none of it over a stadium as wide as it is")
	check(home.shows(3, u) == 1, "all of it by the time the stadium goes")

	local far = { x = 400, y = 300, w = 120 * u, h = 100 * u, far = true }
	local tiny = { x = 400, y = 300, w = 2, h = 2, far = true }
	local near = { x = 400, y = 300, w = 400 * u, h = 300 * u, far = false }
	local function tap(at, x, y, o)
		o = o or {}
		local T = home.new()
		home.down(T, at, x, y, u, 10)
		if o.second then
			home.stop(T)
		end
		return home.up(T, at, x + (o.dx or 0), y, u, 10 + (o.s or 0.1))
	end
	check(tap(far, 400 + 55 * u, 300 + 45 * u), "a tap on the stadium's corner, past the streets")
	check(not tap(far, 400 + 65 * u, 300), "not beside it")
	check(tap(tiny, 400 + 20 * u, 300), "a tap near a stadium too small to hit: the ball's")
	check(not tap(tiny, 400 + 32 * u, 300), "not out of its reach")
	check(not tap(near, 400, 300), "in the streets the middle of the screen is the match's")
	check(not tap(nil, 400, 300), "nor is there one with no world")
	check(not tap(far, 400, 300, { second = true }), "a pinch that begins on it is no tap")
	check(not tap(far, 400, 300, { dx = 20 * u }), "nor a drag")
	check(not tap(far, 400, 300, { s = 1 }), "nor a finger held there")
	local T = home.new()
	check(not home.up(T, far, 400, 300, u, 1), "a finger that came down elsewhere is no tap")
end

print(("home: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
