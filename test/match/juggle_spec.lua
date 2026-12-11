-- test/match/juggle_spec.lua
-- KEEPIE-UPPIES in open play (this repo's; match/sim/dribble.lua, head.lua): a person's man
-- left standing with a ball that was in play flicks it up and keeps it up, a push of his
-- stick ends it, and his button volleys it the way he faces. With the game's own numbers.
local T = require("test.harness")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local util = require("match.sim.util")
local defaults = require("match.config.defaults")

local D = defaults.dribble
local CARRY, AFTER = D.carry_distance, D.juggle_after
local OPEN = { pitch = { length = 1600, width = 1600 }, keeper = { active = 0 }, dribble = { sticky = 1, carry_distance = CARRY } }

-- He has run a little way with the ball and stopped dead with it.
local function stopped(seed)
	local sc = Scenario.new({ overrides = OPEN, seed = seed, player = { x = 0, y = 0, dir = 1 }, ball = { x = CARRY, y = 0 } })
	sc:run(1, 40)
	T.eq(sc.ball.owner, 1)
	local n = 0
	while sc.player.speed > 0 do
		sc:run(0, 1)
		n = n + 1
		T.lt(n, 60)
	end
	return sc
end

-- ... and has stood until he is keeping it up, `touches` touches in.
local function juggling(seed, touches)
	local sc = stopped(seed)
	local n = 0
	while (sc.player.jug or 0) < touches do
		sc:run(0, 1)
		n = n + 1
		T.lt(n, AFTER + 400, "he is keeping it up")
	end
	return sc
end

T.test("the numbers: two seconds of the match's ticks standing with it", function()
	T.eq(D.juggle, 1)
	T.eq(AFTER, 210)
end)

T.test("left standing with a ball that was in play he flicks it up after juggle_after ticks, and keeps it up", function()
	local sc = stopped(1)
	local p, b = sc.player, sc.ball
	local x, y = p.x, p.y
	local began, high, most = nil, 0, 0
	for t = 1, AFTER + 600 do
		sc:run(0, 1)
		T.eq(b.owner, 1, "it is his all the while")
		T.eq(p.x, x, "and he stands where he stood")
		T.eq(p.y, y)
		if not began and (p.jug or 0) > 0 then
			began = t
		end
		if not began then
			T.eq(b.z, 0, "on the grass until then")
		end
		high, most = math.max(high, b.z), math.max(most, p.jug or 0)
	end
	T.ok(began, "he began")
	T.near(began, AFTER, 3, "after juggle_after ticks of standing with it")
	T.gt(high, 0.5, "the ball goes up")
	T.lt(high, 5, "and not out of sight")
	T.gt(most, 5, "touch after touch")
end)

T.test("not with a ball put down for him: one he has not run with, or had come to him", function()
	local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = CARRY, y = 0 } })
	for _ = 1, AFTER + 300 do
		sc:run(0, 1)
		T.eq(sc.player.jug or 0, 0)
		T.eq(sc.ball.z, 0)
	end
	T.eq(sc.ball.owner, 1)
end)

T.test("a push of his stick ends it at once, and he is off with the ball", function()
	for _, dir in ipairs({ 1, 3, 6 }) do
		local sc = juggling(2, 3)
		local p, b = sc.player, sc.ball
		local x, y = p.x, p.y
		sc:run(dir, 1)
		T.eq(p.jug, 0, "stick " .. dir)
		T.gt(p.speed, 0)
		sc:run(dir, 30)
		T.eq(b.owner, 1)
		T.eq(b.z, 0, "it is down at his feet")
		T.gt((p.x - x) * (p.x - x) + (p.y - y) * (p.y - y), 9, "and he has gone")
		T.eq(p.jug, 0)
	end
end)

T.test("his button volleys it the way he faces, from where he stands, whatever his stick does after", function()
	for _, after in ipairs({ 0, 3, 7 }) do
		local sc = juggling(3, 4)
		local p, b = sc.player, sc.ball
		local x, y, fx, fy = p.x, p.y, p.fx, p.fy
		sc.input.kick = true
		sc:wait(3)
		sc.input.kick = false
		sc:stick(after) -- (a stick pushed after the press: it may bend the ball, and does not move him)
		local struck = nil
		for t = 1, 80 do
			sc:wait(1)
			if b.owner == 0 and not struck then
				struck = t
				local v = math.sqrt(b.vx * b.vx + b.vy * b.vy)
				T.gt(v, 20, "struck hard")
				T.near((b.vx * fx + b.vy * fy) / v, 1, 1e-9, "along the way he faced as he pressed, stick " .. after)
				T.eq(p.x, x, "from where he stood")
				T.eq(p.y, y)
			end
		end
		T.ok(struck, "he struck it")
		T.ok(sc:find("kick"), "a kick")
		T.eq(p.jug or 0, 0)
	end
end)

T.test("the same spell twice is the same spell, and a copy mid-spell goes on the same", function()
	local a, b = juggling(4, 6), juggling(4, 6)
	T.eq(world.hash(a.state), world.hash(b.state))
	T.gt(a.ball.z, 0)
	local copy = util.deep_copy(a.state)
	T.eq(world.hash(copy), world.hash(a.state))
	for _ = 1, 400 do
		a:run(0, 1)
		world.step(copy, { { mx = 0, my = 0, kick = false, through = false, reset = false } })
	end
	T.eq(world.hash(copy), world.hash(a.state))
	T.eq(copy.players[1].jug, a.player.jug)
	-- another seed, another spell (its touches are drawn from the match's own dice)
	local c = juggling(5, 6)
	for _ = 1, 400 do
		c:run(0, 1)
	end
	T.ok(world.hash(c.state) ~= world.hash(a.state))
end)
