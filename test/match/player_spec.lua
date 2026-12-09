-- Player movement: always running, 8-direction lock, instant turns.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local player = require("match.sim.player")
local trig = require("match.sim.trig")

local DT = 1 / 60
-- Keep the ball out of the way: these tests are about the legs only.
local FAR_BALL = { x = -40, y = -30 }

local function runner(overrides, dir)
	return Scenario.new({ overrides = overrides, player = { x = 0, y = 0, dir = dir or 1 }, ball = FAR_BALL })
end

-- Is (vx, vy) exactly speed times one of the 8 unit vectors?
local function locked(row)
	return row.pvx == row.pspeed * trig.DIR_X[row.pdir] and row.pvy == row.pspeed * trig.DIR_Y[row.pdir]
end

----------------------------------------------------------------------------

T.test("a pushed stick means flat out: full pace on the very first tick, never exceeded", function()
	for dir = 1, 8 do
		local sc = runner(nil, 1)
		local top = player.top_speed(sc.state.cfg, sc.player)
		sc:run(dir, 180)
		local reached
		for i, row in ipairs(sc.trace) do
			T.le(row.pspeed, top, "tick " .. i)
			T.near(math.sqrt(row.pvx * row.pvx + row.pvy * row.pvy), row.pspeed, 1e-12)
			T.ok(locked(row), "velocity is speed * facing")
			if not reached and row.pspeed == top then
				reached = i
			end
		end
		T.ok(reached, "top speed reached")
		T.eq(reached, 1, "one pace only: no run-up, not even one tick of it")
		T.eq(sc.player.speed, top)
		-- 180 ticks at top speed from the first: exactly 3 s of it, in a straight line
		-- (short of the walls of the 90 m pitch at 12.7 m/s)
		local travelled = math.sqrt(sc.player.x * sc.player.x + sc.player.y * sc.player.y)
		T.near(travelled, top * 3, 1e-9, "distance " .. travelled)
		T.near(sc.player.x * trig.DIR_Y[dir] - sc.player.y * trig.DIR_X[dir], 0, 1e-9, "no sideways drift")
	end
end)

T.test("analogue stick length does not change the speed", function()
	local light, full = runner(), runner()
	light:stick_xy(0.3, 0):wait(90)
	full:stick_xy(1, 0):wait(90)
	T.eq(light.player.x, full.player.x)
	T.eq(light.player.speed, full.player.speed)
	local dead = runner()
	dead:stick_xy(0.2, 0.1):wait(30)
	T.eq(dead.player.x, 0, "inside the deadzone nothing moves")
	T.eq(dead.player.speed, 0)
end)

T.test("top speed is his pace rating's share of player.top_speed: all of it at a 10, pace_5 at a 5, pace_1 at a 1", function()
	-- (the owner, 28 Nov 2026: "make 10 the base ... anything below 10 is a
	-- subset of that"; a rating n of 1..10 is the attribute (n - 1) / 9)
	local cfg = S.config()
	local pc = cfg.player
	local base = pc.top_speed
	local function rated(n)
		local sc = runner()
		sc.player.attrs.pace = (n - 1) / 9
		sc:run(1, 120)
		T.eq(sc.player.speed, player.top_speed(cfg, { role = "outfield", attrs = { pace = (n - 1) / 9 } }), "pace " .. n)
		return sc.player.speed
	end
	T.eq(rated(10), base, "a 10 has the whole of it")
	T.eq(rated(5), base * pc.pace_5, "a 5")
	T.eq(rated(1), base * pc.pace_1, "a 1")
	-- straight lines between, and always more for a higher rating
	T.near(rated(3), base * (pc.pace_1 + pc.pace_5) / 2, 1e-9, "a 3 is half way from a 1 to a 5")
	T.near(rated(7.5), base * (pc.pace_5 + 1) / 2, 1e-9, "half way from a 5 to a 10")
	for n = 2, 10 do
		T.gt(rated(n), rated(n - 1), "a " .. n .. " is quicker than a " .. (n - 1))
	end
	-- nothing else he is rated for changes it, and everybody ships as a 5
	local shipped = runner()
	shipped:run(1, 120)
	T.eq(shipped.player.speed, base * pc.pace_5, "the shipped player is a 5")
	for name in pairs(cfg.attrs.default) do
		if name ~= "pace" then
			for _, v in ipairs({ 0, 1 }) do
				local sc = runner()
				sc.player.attrs[name] = v
				sc:run(1, 120)
				T.eq(sc.player.speed, shipped.player.speed, name .. " " .. v)
			end
		end
	end
	T.eq(player.top_speed(cfg, nil), base * pc.pace_5, "nobody in particular has a 5's")
	T.eq(player.top_speed(cfg, { role = "keeper", attrs = { pace = 1 } }), base * pc.pace_5, "and so has a keeper")
	-- and through live tuning
	local sc = runner()
	sc:run(1, 60)
	world.tune(sc.state, "player", "top_speed", 6)
	sc:wait(1)
	T.eq(sc.player.speed, 6 * pc.pace_5, "a lower top speed applies at once")
end)

T.test("8-way snapping: every stick angle maps to the nearest of the 8 directions", function()
	local st = S.world()
	local p = st.players[1]
	for deg = 0, 359 do
		local rad = math.rad(deg)
		for _, len in ipairs({ 1, 0.5 }) do
			p.x, p.y = 0, 0 -- keep him clear of the walls
			world.step(st, { { mx = len * math.cos(rad), my = len * math.sin(rad) } })
			local want = math.floor(deg / 45 + 0.5) % 8 + 1
			T.eq(p.dir, want, deg .. " degrees")
			T.eq(p.move_dir, want)
			T.eq(p.fx, trig.DIR_X[want])
			T.eq(p.fy, trig.DIR_Y[want])
			T.gt(p.speed, 0)
			T.eq(p.vx, p.speed * trig.DIR_X[want], "velocity exactly along the snapped direction")
			T.eq(p.vy, p.speed * trig.DIR_Y[want])
		end
	end
end)

T.test("a new direction takes effect on the same tick, for every pair of directions", function()
	for from = 1, 8 do
		for to = 1, 8 do
			local sc = runner(nil, from)
			local top = player.top_speed(sc.state.cfg, sc.player)
			sc:run(from, 40)
			local x0, y0 = sc.player.x, sc.player.y
			T.eq(sc.player.speed, top)
			sc:run(to, 1) -- one single tick with the new direction
			local label = from .. " -> " .. to
			T.eq(sc.player.dir, to, label)
			T.eq(sc.player.fx, trig.DIR_X[to], label)
			T.eq(sc.player.fy, trig.DIR_Y[to], label)
			T.eq(sc.player.speed, top, label .. ": no speed is lost with the default retention")
			T.eq(sc.player.vx, top * trig.DIR_X[to], label)
			T.eq(sc.player.vy, top * trig.DIR_Y[to], label)
			-- the whole of this tick's movement is along the new direction
			T.near(sc.player.x - x0, top * DT * trig.DIR_X[to], 1e-12, label)
			T.near(sc.player.y - y0, top * DT * trig.DIR_Y[to], 1e-12, label)
		end
	end
end)

T.test("a full reversal at sprint is instant: no arc, no slowing, no delay", function()
	local sc = runner()
	sc:run(1, 60)
	local x0 = sc.player.x
	local top = player.top_speed(sc.state.cfg, sc.player)
	sc:run(5, 1)
	T.eq(sc.player.vx, -top)
	T.eq(sc.player.vy, 0)
	T.near(sc.player.x, x0 - top * DT, 1e-12)
	T.eq(sc.player.y, 0, "never left his line")
	sc:run(5, 59)
	T.near(sc.player.x, x0 - top, 1e-9, "one second later he is top_speed metres back the other way")
end)

T.test("every turn is made at full pace: no speed is lost and none has to be regained", function()
	for from = 1, 8 do
		for to = 1, 8 do
			local sc = runner(nil, from)
			local top = player.top_speed(sc.state.cfg, sc.player)
			sc:run(from, 40)
			sc:run(to, 1)
			local label = from .. " -> " .. to
			T.eq(sc.player.speed, top, label)
			T.eq(sc.player.dir, to, label .. ": the turn itself is instant")
			T.eq(sc.player.vx, top * trig.DIR_X[to], label)
			T.eq(sc.player.vy, top * trig.DIR_Y[to], label)
		end
	end
	-- and from a dead stop, in any direction, whichever way he was facing
	for facing = 1, 8 do
		for to = 1, 8 do
			local sc = runner(nil, facing)
			sc:run(to, 1)
			T.eq(sc.player.speed, player.top_speed(sc.state.cfg, sc.player), facing .. " -> " .. to)
			T.eq(sc.player.dir, to)
		end
	end
	local pc = runner().state.cfg.player
	T.eq(pc.accel, nil, "no acceleration knob")
	T.eq(player.turn_keep, nil)
end)

T.test("the velocity is never a blend of two directions, whatever the stick does", function()
	local sc = runner()
	local dirs = { 1, 2, 8, 4, 5, 5, 3, 7, 6, 1, 0, 0, 2, 6, 3, 8, 0, 5, 1, 4, 7, 2 }
	for round = 1, 12 do
		for _, dir in ipairs(dirs) do
			sc:run(dir, 1 + (round % 3))
			local row = sc:now()
			T.ok(locked(row))
			if dir ~= 0 then
				T.eq(row.pdir, dir)
			end
		end
	end
end)

T.test("stick neutral: a brisk stop with the facing kept", function()
	for dir = 1, 8 do
		local sc = runner()
		sc:run(dir, 60)
		local pc = sc.state.cfg.player
		local top = player.top_speed(sc.state.cfg, sc.player)
		local stop_ticks = math.ceil(top / (pc.decel * DT))
		sc:stop(1)
		T.near(sc.player.speed, top - pc.decel * DT, 1e-12, "slowing at decel")
		T.eq(sc.player.move_dir, 0)
		sc:stop(stop_ticks - 1)
		T.eq(sc.player.speed, 0, "stopped after " .. stop_ticks .. " ticks")
		T.le(stop_ticks * DT, 0.3, "that is brisk")
		T.eq(sc.player.dir, dir, "still facing the way he ran")
		T.eq(sc.player.fx, trig.DIR_X[dir])
		local x, y = sc.player.x, sc.player.y
		sc:stop(120)
		T.eq(sc.player.x, x)
		T.eq(sc.player.y, y)
		T.eq(sc.player.vx, 0)
		T.eq(sc.player.vy, 0)
	end
end)

T.test("no input at all: the player stands still; only slot 1 drives him", function()
	local st = S.world()
	local px = st.players[1].x
	S.step(st, 60)
	T.eq(st.players[1].x, px)
	T.eq(st.players[1].speed, 0)
	-- a second pad changes nothing: the keeper has no input slot
	local a, b = S.world(), S.world()
	S.step(a, 60, { { mx = 0, my = 1 } })
	S.step(b, 60, { { mx = 0, my = 1 }, { mx = 1, my = 0 } })
	T.gt(a.players[1].y, 5, "slot 1 drives player 1")
	T.eq(b.players[1].y, a.players[1].y)
	T.eq(a.players[2].slot, 0)
	T.eq(b.players[2].x, a.players[2].x, "nobody drives the keeper from a pad")
	T.eq(b.players[2].y, a.players[2].y)
end)

T.test("players are kept inside the sandbox walls", function()
	for dir = 1, 8 do
		local sc = runner(nil, dir)
		sc:place_player(0, 20, dir)
		sc:run(dir, 1200) -- 160 m of running
		local g, r = sc.state.geom, sc.state.cfg.player.body_radius
		for _, row in ipairs(sc.trace) do
			T.le(math.abs(row.px), g.wall_x - r + 1e-9)
			T.le(math.abs(row.py), g.wall_y - r + 1e-9)
		end
		T.ok(math.abs(math.abs(sc.player.x) - (g.wall_x - r)) < 1e-9 or math.abs(math.abs(sc.player.y) - (g.wall_y - r)) < 1e-9, "he is against a wall")
		local ok, why = S.check_plain(sc.state)
		T.ok(ok, why)
	end
end)

T.test("the netting stops a player; the goal mouth lets him in", function()
	local function inside_net(sc)
		local g = sc.state.geom
		return sc.player.x > g.half_length and sc.player.x < g.goals[2].back and math.abs(sc.player.y) < g.post_y
	end
	-- from the side, straight at the side netting (the poles behind the goal,
	-- plan 36, off: they stand in his way)
	local sc = runner({ pitch = { pole_radius = 0 } })
	local g = sc.state.geom
	local r = sc.state.cfg.player.body_radius
	sc:place_player(g.goals[2].back - 0.3, 12, 7)
	sc:run(7, 240)
	T.no(inside_net(sc), "side net")
	T.ge(sc.player.y, g.post_y + r - 1e-9)
	-- from behind the goal, straight at the back netting
	sc = runner()
	sc:place_player(g.wall_x - 1, 1, 5)
	sc:run(5, 240)
	T.no(inside_net(sc), "back net")
	T.ge(sc.player.x, g.goals[2].back + r - 1e-9)
	-- diagonally at the back corner of the net: he slides off it
	sc = runner()
	sc:place_player(g.goals[2].back + 3, g.post_y + 3, 6)
	sc:run(6, 240)
	T.no(inside_net(sc), "corner")
	-- at a post from the pitch side
	sc = runner()
	sc:place_player(g.half_length - 5, g.post_y, 1)
	sc:run(1, 240)
	T.no(inside_net(sc), "post")
	T.le(sc.player.x, g.half_length + 1e-9, "the post blocks him")
	-- through the mouth: in he goes, until the back net
	sc = runner()
	sc:place_player(g.half_length - 5, 0, 1)
	sc:run(1, 240)
	T.ok(inside_net(sc), "walked into the goal")
	T.near(sc.player.x, g.goals[2].back - r, 1e-9, "stopped by the back net")
	-- and the same frame stands at the other end
	sc = runner()
	sc:place_player(-g.wall_x + 1, -1, 1)
	sc:run(1, 240)
	T.le(sc.player.x, -g.goals[2].back - r + 1e-9, "back net of the -x goal")
end)

T.test("junk in the player state cannot poison the step", function()
	local st = S.world()
	st.players[1].speed = 0 / 0
	S.step(st, 5, { { mx = 1 } })
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
	st.players[1].speed = math.huge
	S.step(st, 5, { { mx = 1 } })
	ok, why = S.check_plain(st)
	T.ok(ok, why)
	T.le(st.players[1].speed, player.top_speed(st.cfg, st.players[1]))
end)

T.test("plan 10: one pace from the reference clip, the same in every direction", function()
	-- The owner's reference clip: its player runs about 12.6 m/s across and
	-- 12.9 m/s up the pitch in its even metres (9.0 and 9.2 px a tick at
	-- 35.7 px/m and 50 ticks/s). Ours is one pace, 12.7 m/s, for the player
	-- rated 5 for pace, as everybody is shipped.
	local cfg = S.config()
	local top = player.top_speed(cfg, { role = "outfield", attrs = {} })
	T.near(top, 12.7, 0.05)
	-- one second of running covers the same distance along every one of the 8
	-- directions, from the first tick: the world is even (no squash)
	for dir = 1, 8 do
		local sc = runner(nil, dir)
		sc:run(dir, 60)
		local d = math.sqrt(sc.player.x * sc.player.x + sc.player.y * sc.player.y)
		T.near(d, top, 1e-9, "direction " .. dir)
	end
	-- and letting go still stops him in about 0.2 s, as at plan 08's 8 m/s
	local sc = runner()
	sc:run(1, 30)
	local ticks = 0
	while sc.player.speed > 0 and ticks < 60 do
		sc:stop(1)
		ticks = ticks + 1
	end
	T.near(ticks * DT, 0.2, 1 / 60 + 1e-9, "to a stop in " .. ticks .. " ticks")
end)
