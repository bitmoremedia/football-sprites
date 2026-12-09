-- Ball flight, bounce, roll, curl and the sandbox walls.
local T = require("test.harness")
local S = require("test.support")
-- Ball and goal-frame physics only: the keeper is switched off for this whole
-- spec (the keeper has no spec of his own while his feel is being found, plan 64).
S = setmetatable({
	world = function(overrides, seed)
		return require("test.support").world(require("match.sim.util").deep_merge({ keeper = { active = 0 } }, overrides), seed)
	end,
}, { __index = S })
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local util = require("match.sim.util")

local defaults = require("match.config.defaults")

-- read from the shipped config, so a retune does not fail these tests
local G = defaults.ball.gravity
local DT = 1 / defaults.sim.hz

T.test("a ball at rest stays exactly at rest", function()
	local st = S.world()
	-- he starts with the ball at his feet (plan 21): stand him well out of
	-- reach, so nothing but the ball's own physics could move it
	st.players[1].x = st.ball.x - 10
	local before = util.hash(st.ball)
	local log = S.step(st, 600)
	T.eq(util.hash(st.ball), before)
	T.eq(#log, 0)
	T.eq(ball.grounded(st.ball), true)
	T.eq(ball.speed(st.ball), 0)
end)

T.test("free flight without drag is an exact parabola: apex and range", function()
	local st = S.world(S.VACUUM)
	local vx, vy, vz = 12, -5, 9
	S.shoot(st, -20, 3, 0, vx, vy, vz)
	local apex, first
	apex = 0
	local log = S.step(st, 200, nil, function(s, i)
		local b = s.ball
		if S.count(s.events, "bounce") > 0 then
			return true
		end
		local t = i * DT
		T.near(b.z, vz * t - 0.5 * G * t * t, 1e-9, "height at tick " .. i)
		T.near(b.x, -20 + vx * t, 1e-9)
		T.near(b.y, 3 + vy * t, 1e-9)
		T.eq(b.vx, vx, "no drag: horizontal speed untouched")
		apex = math.max(apex, b.z)
	end)
	first = S.find(log, "bounce")
	T.ok(first, "it came down")
	local flight = 2 * vz / G
	T.near(apex, vz * vz / (2 * G), 1e-3, "apex height")
	T.near(first.x, -20 + vx * flight, 1e-9, "range along x")
	T.near(first.y, 3 + vy * flight, 1e-9, "range along y")
	T.near(first.speed, vz, 1e-9, "lands as fast as it left")
	T.eq(first.tick, math.ceil(flight / DT))
end)

T.test("air drag shortens the flight and only ever slows the ball", function()
	local vac, air = S.world(S.VACUUM), S.world({ ball = { curl_strength = 0 } })
	-- 1.6 s in the air without drag, whatever the gravity, so the drag has a
	-- flight long enough to show
	local vx, vz = 25, 0.8 * G
	local flight = 2 * vz / G
	S.shoot(vac, -30, 0, 0, vx, 0, vz)
	S.shoot(air, -30, 0, 0, vx, 0, vz)
	local apex_vac, apex_air, last_vx = 0, 0, vx
	local lv = S.step(vac, 200, nil, function(s)
		apex_vac = math.max(apex_vac, s.ball.z)
		return #s.events > 0
	end)
	local la = S.step(air, 200, nil, function(s)
		apex_air = math.max(apex_air, s.ball.z)
		if #s.events == 0 then
			T.lt(s.ball.vx, last_vx)
			T.gt(s.ball.vx, 0)
			last_vx = s.ball.vx
		end
		return #s.events > 0
	end)
	-- at least half of what the drag on its speed along the grass alone would
	-- take off (to first order, air_drag * vx^2 * flight^2 / 2)
	local shorter = 0.25 * defaults.ball.air_drag * vx * vx * flight * flight
	T.lt(S.find(la, "bounce").x, S.find(lv, "bounce").x - shorter)
	T.lt(apex_air, apex_vac)
	T.gt(apex_air, apex_vac * 0.7, "drag is a correction, not a wall")
end)

T.test("a dropped ball lands when and as fast as physics says", function()
	local st = S.world(S.VACUUM)
	local h = 5
	S.shoot(st, 0, 0, h, 0, 0, 0)
	local log = S.step(st, 120, nil, function(s)
		return #s.events > 0
	end)
	local e = S.find(log, "bounce")
	T.near(e.speed, math.sqrt(2 * G * h), 1e-9)
	T.eq(e.tick, math.ceil(math.sqrt(2 * h / G) / DT))
	T.eq(e.x, 0)
	T.eq(e.y, 0)
end)

T.test("bounces decay by the restitution and then stop for good", function()
	local st = S.world(S.VACUUM)
	local e = st.cfg.ball.bounce_restitution
	local stop = st.cfg.ball.bounce_stop_speed
	S.shoot(st, 0, 0, 5, 0, 0, 0)
	local apexes, cur = {}, 0
	local log = S.step(st, 1200, nil, function(s)
		if S.count(s.events, "bounce") > 0 then
			apexes[#apexes + 1] = cur
			cur = 0
		end
		cur = math.max(cur, s.ball.z)
	end)
	local bounces = S.all(log, "bounce")
	T.gt(#bounces, 3)
	T.lt(#bounces, 20, "no endless micro-bounces")
	for i = 2, #bounces do
		T.near(bounces[i].speed / bounces[i - 1].speed, e, 1e-9, "impact speed ratio " .. i)
		T.gt(bounces[i].tick, bounces[i - 1].tick)
	end
	for i = 3, #apexes do
		if apexes[i] > 0.05 then
			T.near(apexes[i] / apexes[i - 1], e * e, 0.03, "apex ratio " .. i)
		end
	end
	T.lt(bounces[#bounces].speed * e, stop, "the last rebound was too weak to leave the grass")
	T.ge(bounces[#bounces].speed, stop)
	T.eq(st.ball.z, 0)
	T.eq(st.ball.vz, 0)
	T.eq(ball.grounded(st.ball), true)
	-- and it stays down: no jitter, no events
	local h = util.hash(st.ball)
	local later = S.step(st, 300)
	T.eq(#later, 0)
	T.eq(util.hash(st.ball), h)
end)

T.test("a bounce takes horizontal speed by friction, limited by the grip cap", function()
	local st = S.world(S.VACUUM)
	local bc = st.cfg.ball
	-- shallow skip: friction impulse mu * (1 + e) * impact speed
	S.shoot(st, 0, 0, 0, 20, 0, 2)
	local log = S.step(st, 60, nil, function(s)
		return #s.events > 0
	end)
	local impact = S.find(log, "bounce").speed
	T.near(st.ball.vx, 20 - bc.bounce_friction * (1 + bc.bounce_restitution) * impact, 1e-9)
	T.near(st.ball.vz, impact * bc.bounce_restitution - G * (DT - (2 * 2 / G) % DT), 1e-9)
	-- steep drop: capped at bounce_grip_max of the horizontal speed
	st = S.world(S.VACUUM)
	S.shoot(st, 0, 0, 0, 0, 3, 15)
	S.step(st, 400, nil, function(s)
		return #s.events > 0
	end)
	T.near(st.ball.vy, 3 * (1 - bc.bounce_grip_max), 1e-9)
	T.eq(st.ball.vx, 0)
end)

T.test("a lofted ball bounces, rolls and comes to a dead stop", function()
	local st = S.world()
	S.shoot(st, -40, -10, 0, 16, 6, 9, 20)
	local log = S.step(st, 1500)
	local b = st.ball
	T.gt(S.count(log, "bounce"), 1)
	T.eq(b.vx, 0)
	T.eq(b.vy, 0)
	T.eq(b.vz, 0)
	T.eq(b.z, 0)
	T.gt(b.x, -40 + 10)
	local h = util.hash(b)
	S.step(st, 200)
	T.eq(util.hash(b), h)
end)

T.test("rolling: constant deceleration gives the textbook stopping distance", function()
	local st = S.world({ ball = { roll_drag = 0 } })
	local c = st.cfg.ball.roll_decel
	local v0 = 12
	S.shoot(st, -30, 0, 0, v0, 0, 0)
	local stop_tick
	local last_vx = v0
	S.step(st, 2000, nil, function(s, i)
		T.eq(s.ball.z, 0)
		T.eq(s.ball.vz, 0)
		T.le(s.ball.vx, last_vx)
		last_vx = s.ball.vx
		if s.ball.vx == 0 then
			stop_tick = i
			return true
		end
	end)
	T.near(st.ball.x + 30, v0 * v0 / (2 * c), 0.01)
	T.near(stop_tick * DT, v0 / c, 0.1)
	T.eq(st.ball.y, 0)
	local x = st.ball.x
	local log = S.step(st, 100)
	T.eq(st.ball.x, x, "stopped means stopped")
	T.eq(#log, 0)
end)

T.test("rolling: speed-proportional drag matches the closed form", function()
	local st = S.world()
	local c, k = st.cfg.ball.roll_decel, st.cfg.ball.roll_drag
	T.gt(k, 0)
	local v0 = 20
	S.shoot(st, -30, 0, 0, v0, 0, 0)
	local stop_tick
	S.step(st, 3000, nil, function(s, i)
		if s.ball.vx == 0 then
			stop_tick = i
			return true
		end
	end)
	local time = math.log(1 + k * v0 / c) / k
	local dist = (v0 - c * time) / k
	T.near(st.ball.x + 30, dist, dist * 0.01)
	T.near(stop_tick * DT, time, 0.1)
	-- the shipped pass travels a useful but finite distance: about 20 m in
	-- about 2 s with the grass friction of plan 05
	local vp = st.cfg.kick.pass_speed
	local tp = math.log(1 + k * vp / c) / k
	local dp = (vp - c * tp) / k
	T.ok(dp > 18 and dp < 22, vp .. " m/s pass rolls " .. dp .. " m")
	T.ok(tp > 1.8 and tp < 2.2, vp .. " m/s pass rolls for " .. tp .. " s")
end)

T.test("rolling keeps its line in every direction", function()
	for _, d in ipairs({ { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 0.6, 0.8 }, { -0.8, 0.6 }, { -0.6, -0.8 }, { 0.8, -0.6 } }) do
		local st = S.world()
		-- 15 m/s: with the plan 05 grass friction a 10 m/s roll stops under 5 m
		S.shoot(st, 0, 0, 0, 15 * d[1], 15 * d[2], 0)
		S.step(st, 600)
		local b = st.ball
		local dist = math.sqrt(b.x * b.x + b.y * b.y)
		T.gt(dist, 5)
		T.near(b.x / dist, d[1], 1e-9)
		T.near(b.y / dist, d[2], 1e-9)
		T.eq(b.vx, 0)
		T.eq(b.vy, 0)
	end
end)

T.test("curl: positive spin bends left of travel, negative right, mirrored exactly", function()
	local function fly(vx, vy, spin)
		local st = S.world()
		S.shoot(st, 0, 0, 0, vx, vy, 7, spin)
		-- 60 ticks, still in the air: plan 05 halved curl_strength, so the
		-- spin alone takes longer to bend the ball half a metre
		S.step(st, 60)
		T.gt(st.ball.z, 0, "still in the air")
		return st.ball
	end
	local straight = fly(20, 0, 0)
	T.eq(straight.y, 0)
	local left = fly(20, 0, 40)
	local right = fly(20, 0, -40)
	T.gt(left.y, 0.5, "travelling +x, left is +y")
	T.lt(right.y, -0.5)
	T.eq(left.y, -right.y)
	T.eq(left.x, right.x)
	-- travelling the other way, left is the other side
	T.lt(fly(-20, 0, 40).y, -0.5)
	-- travelling +y, left is -x
	T.lt(fly(0, 20, 40).x, -0.5)
	-- more spin, more bend
	T.gt(fly(20, 0, 80).y, left.y * 1.5)
end)

T.test("curl: spin decays in the air and on the grass, each at its own rate; grass curl is weaker", function()
	local bc = defaults.ball
	-- 1.2 s in the air without drag, whatever the gravity: every tick below
	-- is flight
	local up = 0.6 * G
	local st = S.world()
	S.shoot(st, -30, 0, 0, 20, 0, up, 50)
	local last = 50
	S.step(st, 60, nil, function(s)
		T.gt(s.ball.z, 0, "still in the air")
		T.lt(s.ball.spin, last)
		T.gt(s.ball.spin, 0)
		last = s.ball.spin
	end)
	T.near(last, 50 * (1 - bc.spin_decay * DT) ^ 60, 1e-9)

	local air, grass = S.world(), S.world()
	S.shoot(air, -30, 0, 0, 15, 0, up, 50)
	S.shoot(grass, -30, 0, 0, 15, 0, 0, 50)
	S.step(air, 30)
	S.step(grass, 30)
	T.gt(air.ball.z, 0, "still in the air")
	T.near(air.ball.spin, 50 * (1 - bc.spin_decay * DT) ^ 30, 1e-9)
	T.near(grass.ball.spin, 50 * (1 - bc.spin_decay_ground * DT) ^ 30, 1e-9)
	T.gt(grass.ball.y, 0, "a rolling ball still bends a little")
	T.lt(grass.ball.y, air.ball.y)

	local none = S.world({ ball = { curl_ground_factor = 0 } })
	S.shoot(none, -30, 0, 0, 15, 0, 0, 50)
	S.step(none, 30)
	T.eq(none.ball.y, 0)
end)

T.test("spin and speed are clamped to their limits", function()
	-- The clamp acts at the start of the tick, and the tick's own gravity,
	-- drag and curl then act on the clamped ball. With drag and curl off what
	-- is left after one step is exactly the clamped velocity along the grass,
	-- on the same line, plus one tick of gravity.
	local st = S.world(S.VACUUM)
	S.shoot(st, 0, 0, 1, 300, 400, 0, 1e6)
	world.step(st)
	T.near(ball.ground_speed(st.ball), st.cfg.ball.max_speed, 1e-9)
	T.near(st.ball.vx * 400, st.ball.vy * 300, 1e-9, "along the line it was struck")
	T.near(st.ball.vz, -G * DT, 1e-12)
	-- spin: clamped, then one tick of the air's decay
	local spin_tick = st.cfg.ball.max_spin * (1 - st.cfg.ball.spin_decay * DT)
	T.near(st.ball.spin, spin_tick, 1e-9)
	S.shoot(st, 0, 0, 1, 0, 0, 0, -1e6)
	world.step(st)
	T.near(st.ball.spin, -spin_tick, 1e-9)
end)

T.test("a ball driven into the grass bounces instead of sinking", function()
	local st = S.world(S.VACUUM)
	S.shoot(st, 0, 0, 0, 5, 0, -10)
	local log = S.step(st, 1)
	T.eq(S.count(log, "bounce"), 1)
	T.near(S.find(log, "bounce").speed, 10, 1e-12)
	T.gt(st.ball.vz, 0)
	T.ge(st.ball.z, 0)
	st.ball.z = -3 -- below the grass can never persist
	world.step(st)
	T.ge(st.ball.z, 0)
end)

T.test("helpers: place, launch, speeds, grounded, valid", function()
	local b = ball.new()
	T.eq(ball.valid(b), true)
	T.eq(ball.grounded(b), true)
	ball.launch(b, 3, 4, 12, 5, 7)
	T.eq(ball.ground_speed(b), 5)
	T.eq(ball.speed(b), 13)
	T.eq(b.spin, 5)
	T.eq(b.last_touch, 7)
	T.eq(ball.grounded(b), false)
	ball.launch(b, 1, 0, 0)
	T.eq(b.spin, 5, "nil spin leaves spin alone")
	T.eq(b.last_touch, 7, "nil id leaves last_touch alone")
	b.in_goal = 2
	ball.place(b, 9, 8)
	T.eq(b.x, 9)
	T.eq(b.y, 8)
	T.eq(b.z, 0)
	T.eq(ball.speed(b), 0)
	T.eq(b.spin, 0)
	T.eq(b.last_touch, 0)
	T.eq(b.in_goal, 0)
	T.eq(b.held_by, 0)
	b.vx = 0 / 0
	T.eq(ball.valid(b), false)
	b.vx = math.huge
	T.eq(ball.valid(b), false)
end)

T.test("helpers: roll_distance is what one step does to a rolling ball, roll_speed is its inverse", function()
	local bc = defaults.ball
	for _, speed in ipairs({ 0.05, 0.081, 0.1, 0.3, 1, 4.7, 9.5, 23, 40 }) do
		local st = S.world()
		ball.place(st.ball, 0, 0, 0)
		ball.launch(st.ball, speed * 0.6, speed * 0.8, 0, 0, 0)
		world.step(st)
		local moved = math.sqrt(st.ball.x ^ 2 + st.ball.y ^ 2)
		local d = ball.roll_distance(bc, speed, DT)
		T.near(d, moved, 1e-12, speed .. " m/s")
		if speed <= bc.rest_speed then
			T.eq(d, 0, "too slow to roll at all")
		else
			T.gt(d, 0)
			-- the speed that covers that distance is the speed we started with
			T.near(ball.roll_speed(bc, d, DT), speed, 1e-9, speed .. " m/s")
		end
	end
	-- any distance from a few millimetres up: launch at roll_speed, land exactly there
	for _, dist in ipairs({ 0.003, 0.01, 0.05, 0.133, 0.4, 0.9 }) do
		local v = ball.roll_speed(bc, dist, DT)
		T.gt(v, bc.rest_speed)
		local st = S.world()
		ball.place(st.ball, 0, 0, 0)
		ball.launch(st.ball, v, 0, 0, 0, 0)
		world.step(st)
		T.near(st.ball.x, dist, 1e-12, dist .. " m")
	end
	-- shorter than a rolling ball can go, nothing, and junk is harmless. The
	-- shortest roll is a ball just above rest_speed stopping inside one tick
	-- (about 0.3 mm with the plan 05 grass friction).
	local shortest = bc.rest_speed * bc.rest_speed / (2 * (bc.roll_decel + bc.roll_drag * bc.rest_speed))
	T.gt(ball.roll_speed(bc, shortest * 1.01, DT), bc.rest_speed)
	T.eq(ball.roll_speed(bc, shortest * 0.99, DT), 0)
	T.eq(ball.roll_speed(bc, 0.0001, DT), 0)
	T.eq(ball.roll_speed(bc, 0, DT), 0)
	T.eq(ball.roll_speed(bc, -1, DT), 0)
	T.eq(ball.roll_speed(bc, 0 / 0, DT), 0)
	T.eq(ball.roll_distance(bc, 0, DT), 0)
	T.eq(ball.roll_distance(bc, -3, DT), 0)
	T.eq(ball.roll_distance(bc, 0 / 0, DT), 0)
end)

T.test("a held ball is left alone until it is released", function()
	local st = S.world()
	S.shoot(st, st.geom.half_length - 10, 0, 1.5, 3, 2, 1, 9)
	st.ball.held_by = 2
	local before = util.hash(st.ball)
	local log = S.step(st, 120)
	T.eq(util.hash(st.ball), before, "no gravity, no movement, no dead-ball respawn")
	T.eq(#log, 0)
	st.ball.held_by = 0
	world.step(st)
	T.lt(st.ball.vz, 1, "released: gravity acts again")
	T.ne(util.hash(st.ball), before)
	ball.place(st.ball, 0, 0)
	T.eq(st.ball.held_by, 0)
end)

----------------------------------------------------------------------------
-- sandbox walls
----------------------------------------------------------------------------

T.test("walls: a rolling ball bounces back damped, with one wall event", function()
	local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	for _, d in ipairs(dirs) do
		local st = S.world()
		local g, r = st.geom, st.cfg.ball.radius
		-- start 3 m from the wall, well away from the goals
		local x = d[1] * (g.wall_x - 3) + math.abs(d[2]) * 10
		local y = d[2] * (g.wall_y - 3) + math.abs(d[1]) * 20
		S.shoot(st, x, y, 0, d[1] * 20, d[2] * 20, 0)
		local hit_speed, after
		local log = S.step(st, 60, nil, function(s)
			local e = S.find(s.events, "wall")
			if e then
				hit_speed = e.speed
				after = s.ball.vx * d[1] + s.ball.vy * d[2]
			end
			T.le(math.abs(s.ball.x), g.wall_x - r + 1e-9)
			T.le(math.abs(s.ball.y), g.wall_y - r + 1e-9)
		end)
		T.eq(S.count(log, "wall"), 1)
		T.gt(hit_speed, 10)
		T.near(after, -hit_speed * st.cfg.walls.restitution, 1e-9, "reflected and damped")
		T.eq(S.count(log, "goal"), 0)
	end
end)

T.test("walls: nothing gets out at any speed or angle, even into a corner", function()
	local st = S.world()
	local g, r = st.geom, st.cfg.ball.radius
	for speed = 10, 60, 10 do
		for a = 0, 350, 10 do
			local c, s = math.cos(math.rad(a + 3)), math.sin(math.rad(a + 3))
			S.shoot(st, 30 * c, 25 * s, 0.5, speed * c, speed * s, 3)
			st.sandbox.reset_timer = 0
			S.step(st, 150, nil, function(w)
				T.le(math.abs(w.ball.x), g.wall_x - r + 1e-9)
				T.le(math.abs(w.ball.y), g.wall_y - r + 1e-9)
				T.ge(w.ball.z, 0)
			end)
		end
	end
	-- straight into the corner
	S.shoot(st, g.wall_x - 2, g.wall_y - 2, 0, 40, 40, 0)
	local log = S.step(st, 30)
	T.eq(S.count(log, "wall"), 2)
	T.lt(st.ball.vx, 0)
	T.lt(st.ball.vy, 0)
end)

T.test("walls: a slow touch on the wall makes no event", function()
	local st = S.world()
	-- 0.19 m of rolling room between the ball's edge and the wall, so it arrives
	-- below contact_event_speed whatever the ball's size
	S.shoot(st, 0, st.geom.wall_y - st.cfg.ball.radius - 0.19, 0, 0, 0.9, 0)
	local log = S.step(st, 200)
	T.eq(S.count(log, "wall"), 0)
	T.le(st.ball.y, st.geom.wall_y - st.cfg.ball.radius + 1e-9)
end)

