-- test/match/onto_spec.lua
-- HE IS RUN ONTO IT (this repo's; match/sim/dribble.lua, player.lua): a person's man is
-- run at a loose ball near him, the ball never comes to him, and his foot brings it round.
-- With the game's own numbers: sticky, the ball 0.86 m ahead of him.
local T = require("test.harness")
local Scenario = require("test.support.scenario")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local defaults = require("match.config.defaults")

local D = defaults.dribble
local CARRY, GATHER, FAR, TOUCH = D.carry_distance, D.gather_radius, D.steer_radius, D.steer_touch_ticks
-- (test/support.lua has the full dribble at 0.54 m: here, the game's own)
local OPEN = { pitch = { length = 1600, width = 1600 }, keeper = { active = 0 }, dribble = { sticky = 1, carry_distance = CARRY } }

local function new(ball, over)
	return Scenario.new({ overrides = over and util.deep_merge(OPEN, over) or OPEN, player = { x = 0, y = 0, dir = 1 }, ball = ball })
end

local function lead(sc)
	local p, b = sc.player, sc.ball
	local rx, ry = b.x - p.x, b.y - p.y
	return rx * p.fx + ry * p.fy, p.fx * ry - p.fy * rx
end

local function gap(sc)
	local p, b = sc.player, sc.ball
	return math.sqrt((b.x - p.x) * (b.x - p.x) + (b.y - p.y) * (b.y - p.y))
end

T.test("the numbers: a loose ball within 3 m, at his feet at 0.86 m, brought round in 6 ticks", function()
	T.eq(D.sticky, 1)
	T.eq(FAR, 3.0)
	T.eq(CARRY, 0.86)
	T.eq(GATHER, 1.35)
	T.eq(TOUCH, 6)
end)

T.test("running by a loose ball off his line he is run onto it, and it does not move until it is his", function()
	for _, off in ipairs({ 0, 1.0, 1.8, 2.6, -2.2 }) do
		local sc = new({ x = 6, y = off })
		local got, turned = nil, false
		for t = 1, 80 do
			sc:run(1, 1)
			local p, b = sc.player, sc.ball
			-- (a stick on the 8 ways: he is on one of them all the while)
			T.eq(p.fx, trig.DIR_X[p.dir], "on the 8 ways")
			T.eq(p.fy, trig.DIR_Y[p.dir], "on the 8 ways")
			if b.owner == 0 then
				T.eq(b.x, 6, "the ball has not moved, " .. off .. " m off his line")
				T.eq(b.y, off)
				turned = turned or p.dir ~= 1
			elseif not got then
				got = t
				-- at his feet: no further off than his carry spot and the ground he covered that tick
				T.le(gap(sc), CARRY + p.speed / 60 + 1e-9, "taken at his feet")
				T.eq(p.drag, TOUCH - 1, "and his foot begins to bring it round")
			end
		end
		T.ok(got, "he has it, " .. off .. " m off his line")
		T.eq(turned, math.abs(off) > CARRY, "he was turned to it only if it was off his feet's line")
		T.eq(sc.ball.owner, 1)
		T.eq(sc.player.drag, 0)
		local a, l = lead(sc)
		T.ge(a, CARRY - 1e-9, "and then it is ahead of him, on his line")
		T.le(a, CARRY + D.prod_distance + 1e-9)
		T.near(l, 0, 1e-9)
	end
end)

T.test("a ball further off than steer_radius he runs by, and one he is pushed away from he leaves", function()
	local sc = new({ x = 6, y = FAR + 0.5 })
	for _ = 1, 80 do
		sc:run(1, 1)
		T.eq(sc.player.y, 0, "not turned")
		T.eq(sc.ball.owner, 0)
	end
	T.eq(sc.ball.x, 6)
	T.eq(sc.ball.y, FAR + 0.5)
	-- within it, but his stick more than 90 degrees off it
	sc = new({ x = 2, y = 1 })
	for _ = 1, 30 do
		sc:run(5, 1)
		T.eq(sc.player.y, 0, "not turned")
		T.eq(sc.ball.owner, 0)
	end
	T.eq(sc.ball.x, 2)
end)

T.test("standing: a ball on his carry spot is his where he stands, and he does not move", function()
	local sc = new({ x = CARRY, y = 0 })
	sc:run(0, 1)
	T.eq(sc.ball.owner, 1)
	sc:run(0, 20)
	T.eq(sc.player.x, 0, "he has not moved")
	T.eq(sc.player.y, 0)
	T.eq(sc.player.speed, 0)
	local a, l = lead(sc)
	T.near(a, CARRY, 1e-9)
	T.near(l, 0, 1e-9)
end)

T.test("and it is his though his first step is across it or away from it", function()
	for _, dir in ipairs({ 3, 7, 4, 5, 6 }) do
		local sc = new({ x = CARRY, y = 0 })
		sc:run(dir, 1)
		T.eq(sc.ball.owner, 1, "stick " .. dir)
		sc:run(dir, 20)
		T.eq(sc.ball.owner, 1)
		local a, l = lead(sc)
		T.ge(a, CARRY - 1e-9, "and goes with him, stick " .. dir)
		T.near(l, 0, 1e-9)
	end
end)

T.test("his stick let go: he goes to a ball within gather_radius by himself, and not to one outside it", function()
	local sc = new({ x = 1.2, y = 0 })
	sc:run(0, 1)
	T.eq(sc.ball.owner, 1)
	T.gt(sc.player.x, 0, "he stepped to it")
	T.eq(sc.player.drag, TOUCH - 1, "and has it at his feet, his foot bringing it round")
	sc = new({ x = 0, y = -1.1 })
	sc:run(0, 1)
	T.eq(sc.ball.owner, 1)
	T.lt(sc.player.y, 0)
	sc = new({ x = GATHER + 0.25, y = 0 })
	sc:run(0, 30)
	T.eq(sc.ball.owner, 0)
	T.eq(sc.player.x, 0, "he stands")
	T.eq(sc.ball.x, GATHER + 0.25)
end)

T.test("steer_radius 0: the gather as it was, from gather_radius, the ball on his carry spot at once", function()
	local sc = new({ x = 1.2, y = 0 }, { dribble = { steer_radius = 0 } })
	sc:run(0, 1)
	T.eq(sc.ball.owner, 1)
	T.eq(sc.player.x, 0, "he has not moved")
	T.near(sc.ball.x, CARRY, 1e-9, "it came to him")
	T.eq(sc.player.drag or 0, 0)
end)

T.test("the same run twice is the same run, and a snapshot of it goes on the same", function()
	local world = require("match.sim.world")
	local function play(n)
		local sc = new({ x = 6, y = 1.8 })
		sc:run(1, n)
		return sc
	end
	local a, b = play(60), play(60)
	T.eq(world.hash(a.state), world.hash(b.state))
	-- (mid-touch: his foot is bringing it round)
	local c = play(28)
	local mid = 0
	while c.ball.owner == 0 do
		c:run(1, 1)
		mid = mid + 1
	end
	T.gt(c.player.drag, 0)
	local copy = util.deep_copy(c.state)
	T.eq(world.hash(copy), world.hash(c.state))
	for _ = 1, 30 do
		c:run(1, 1)
		world.step(copy, { { mx = 1, my = 0, kick = false, through = false, reset = false } })
	end
	T.eq(world.hash(copy), world.hash(c.state))
end)
