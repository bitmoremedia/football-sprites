-- The game's view (playground/play/gameview.lua): the grass as football-game's map, and
-- the footballer stood on it as a camera sees him.   luajit test/view_spec.lua
package.path = "playground/?.lua;" .. package.path
local rig = require("doll.rig")
local view = require("play.gameview")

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

-- a camera that far down, behind him (as main/main.script's view_turn): rows are the screen's right, its up, and out of it
local function camera(down)
	return rig.mul(rig.mul(rig.rx(down), rig.ry(-180)), { 1, 0, 0, 0, 0, 1, 0, -1, 0 })
end
local G, F = camera(view.pitch), camera(view.figure)
-- where the grass's view draws a point: its camera, with the picture made taller
local function map(x, y, z)
	local sx, sy, sz = rig.mulv(G, x, y, z)
	return sx, sy * view.stretch, sz
end

-- the grass is football-game's map: a metre is a metre whichever way, and a height is 0.75 of its length
for way = 0, 7 do
	local a = way * math.pi / 4
	local sx, sy = map(math.sin(a), -math.cos(a), 0)
	check(near(math.sqrt(sx * sx + sy * sy), 1), "a metre of grass is a metre of screen, way " .. way)
end
do
	local sx, sy = map(0, 0, 1)
	check(near(sx, 0) and near(sy, 0.75), "a metre of height is 0.75 up the screen")
	sx, sy = map(0, -1, 0)
	check(near(sx, 0) and near(sy, 1), "up the pitch is up the screen")
end

-- he is as a camera at view.figure sees him: unstretched, a height 0.75 of its length
do
	local _, sy = rig.mulv(F, 0, 0, 1)
	check(near(sy, 0.75), "his camera has a height at 0.75 too")
	local seed = 7
	local function rnd()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647 * 2 - 1
	end
	local hx, hy = 3.1, -7.4
	local ax, ay = map(hx, hy, 0)
	local worst, order = 0, true
	local last
	for i = 1, 400 do
		local dx, dy, dz = rnd() * 0.5, rnd() * 0.5, (rnd() + 1) * 0.5
		-- as the shaders draw it: that deep and that tall about where he stands, in the grass's view
		local sx, sy, sd = map(hx + dx, hy + dy * view.depth, dz * view.tall)
		-- as his camera sees it, about the same place
		local fx, fy, fd = rig.mulv(F, dx, dy, dz)
		worst = math.max(worst, math.abs(sx - ax - fx), math.abs(sy - ay - fy))
		-- (and what is in front of what is the same: two points on one spot of the screen)
		if last then
			local t = (fy - last.fy)
			local dy2 = dy - t / F[5] -- slid along the ground to the same spot on the screen as the last
			local _, gy, gd = rig.mulv(F, last.dx, dy2, dz)
			local _, _, md = map(hx + last.dx, hy + dy2 * view.depth, dz * view.tall)
			local _, _, ld = map(hx + last.dx, hy + last.dy * view.depth, last.dz * view.tall)
			if math.abs(gy - last.fy) < 1e-9 and math.abs(gd - last.fd) > 1e-6 then
				order = order and ((gd > last.fd) == (md > ld))
			end
		end
		last = { dx = dx, dy = dy, dz = dz, fy = fy, fd = fd }
	end
	check(worst < 1e-9, ("he is drawn as his camera sees him (worst %.2e)"):format(worst))
	check(order, "and what hides what is as that camera has it")
	-- lit as from there
	local T = rig.mul({ 1, 0, 0, 0, view.tilt[1], -view.tilt[2], 0, view.tilt[2], view.tilt[1] }, G)
	local d = 0
	for i = 1, 9 do
		d = math.max(d, math.abs(T[i] - F[i]))
	end
	check(d < 1e-9, "his surfaces are turned to his camera's")
end

-- the ball: at his feet it is in his picture, far off it is on the map
do
	local hx, hy = 1, 2
	for way = 0, 7 do
		local a = way * math.pi / 4
		local ux, uy = math.sin(a), -math.cos(a)
		local x, y, z = view.ball(hx + ux * 0.38, hy + uy * 0.38, 0.1, hx, hy)
		check(near(x - hx, ux * 0.38) and near(y - hy, uy * 0.38 * view.depth), "a ball at his feet is drawn where he is drawn to have it, way " .. way)
		check(near(z, 0.1 * view.tall), "and as high")
		x, y, z = view.ball(hx + ux * 2, hy + uy * 2, 0.6, hx, hy)
		check(near(x - hx, ux * 2) and near(y - hy, uy * 2) and near(z, 0.6), "a ball well away is where the game has it, way " .. way)
		-- leaving him it never stops or comes back, and is never drawn far from its place
		local was, off = 0, 0
		local ok = true
		for i = 1, 300 do
			local d = i * 0.01
			local bx, by = hx + ux * d, hy + uy * d
			x, y = view.ball(bx, by, 0.1, hx, hy)
			local out = (x - hx) * ux + (y - hy) * uy
			ok = ok and out > was + 0.005
			was = out
			off = math.max(off, math.sqrt((x - bx) ^ 2 + (y - by) ^ 2))
		end
		check(ok, "a ball leaving him is drawn leaving him all the way, way " .. way)
		check(off < 0.2, ("a ball is never drawn far from where it is (%.3f m), way %d"):format(off, way))
		if way == 2 or way == 6 then
			check(off < 1e-9, "and to either side of him, not off it at all")
		end
	end
end

print(("%d checks, %d failed"):format(checks, failed))
print(failed == 0 and "view: all good" or "view: FAILED")
os.exit(failed == 0 and 0 or 1)
