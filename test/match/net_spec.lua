-- test/match/net_spec.lua
-- THE BALL IN THE NET (this repo's; match/sim/ball.lua): a ball that goes in sinks into the
-- net, lies in its pocket and slides down it; one that arrives at an angle runs on across
-- the net and is rubbed to rest, with nothing swinging back; one that runs into the corner
-- has both nets. With the game's own net, 2.4 m deep, and nobody in goal.
local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")
local util = require("match.sim.util")
local defaults = require("match.config.defaults")

local B = defaults.ball
local NET = { keeper = { active = 0 }, pitch = { goal_depth = 2.4 }, sandbox = { goal_reset_ticks = 1000000, dead_reset_ticks = 1000000 } }
local IDLE = { { mx = 0, my = 0, kick = false, through = false, reset = false } }

local function new(x, y, z, vx, vy, vz)
	local st = S.world(NET)
	local g = st.geom
	S.shoot(st, g.half_length + x, y, z, vx, vy, vz, 0)
	st.sandbox.reset_timer, st.sandbox.dead_ticks = 0, 0
	return st, st.ball, g, g.half_length + g.goal_depth
end

local function still(b)
	return b.vx == 0 and b.vy == 0 and b.vz == 0
end

T.test("the numbers: the net as it was settled by playing", function()
	T.eq(B.net_give, 0.75)
	T.eq(B.net_return, 3)
	T.eq(B.net_sag, 0.3)
	T.eq(B.net_drag, 5)
	T.eq(B.net_pull, 7)
	T.eq(B.net_slip, 16)
	T.eq(B.net_recoil, 0.12)
end)

T.test("a shot goes on into the back net, lies in its pocket on the way down, and is eased back to where the net hangs", function()
	local st, b, g, back = new(-4, 0.5, 1.2, 33, 0, 2)
	local r = B.radius
	local goals, met, deep, grass, held_falling, back_pace = 0, nil, 0, nil, 0, 0
	for t = 1, 600 do
		world.step(st, IDLE)
		for _, e in ipairs(st.events) do
			goals = goals + (e.type == "goal" and 1 or 0)
		end
		if b.net_held ~= 0 then
			met = met or t
			T.eq(b.net_panel, 1, "the back net")
		end
		if met then
			deep = math.max(deep, b.x + r - back)
			back_pace = math.max(back_pace, -b.vx)
			if b.z == 0 then
				grass = grass or t
			elseif b.x + r - back > 0.05 then
				held_falling = held_falling + 1 -- (in the pocket, off the grass)
			end
		end
	end
	T.eq(goals, 1)
	T.ok(met, "it met the net")
	T.gt(deep, 0.5, "it sank well into it: " .. deep)
	T.le(deep, B.net_give_max + 1e-9, "and no further than a net can give")
	T.gt(grass - met, 6, "it slid down the net: no dead drop")
	T.gt(held_falling, 6, "in the pocket all the way down")
	T.lt(back_pace, 33 * 0.15, "never thrown back out")
	T.ok(still(b), "at rest")
	T.eq(b.z, 0)
	T.near(b.x + r, back, 0.01, "against the net, where it hangs")
	T.near(b.y, 0.5, 1e-6, "a straight shot stays on its line")
end)

T.test("an angled shot runs on across the net and is rubbed to rest: nothing swings back", function()
	local st, b, g, back = new(-4, -1, 0.8, 30, 11, 2)
	local met, y0, ymax, slow_back, across0 = nil, nil, -1e9, 0, nil
	local paces = {}
	for t = 1, 600 do
		world.step(st, IDLE)
		if b.net_held ~= 0 and not met then
			met, y0, across0 = t, b.y, b.vy
		end
		if met then
			ymax = math.max(ymax, b.y)
			slow_back = math.min(slow_back, b.vy)
			paces[#paces + 1] = b.vy
		end
	end
	T.ok(met)
	T.gt(across0, 5, "it came in at an angle: " .. across0)
	T.gt(ymax - y0, 0.8, "and ran on across the net: " .. (ymax - y0))
	T.lt(ymax, g.goal_half_width, "not as far as the side net")
	T.gt(slow_back, -0.3, "never sent back the way it came: " .. slow_back)
	T.near(b.y, ymax, 0.05, "it rests where it got to")
	-- (rubbed, not stopped: most of its pace across goes early, and it is still moving
	-- across, slowly, well after that)
	local drop = 0
	for i = 2, #paces do
		T.le(paces[i], paces[i - 1] + 0.05, "it never picks up pace across")
		drop = math.max(drop, paces[i - 1] - paces[i])
	end
	T.lt(drop, across0 * 0.3, "no wall: the most it loses in a tick is " .. drop)
	T.lt(paces[19], across0 * 0.3, "most of it goes early")
	T.gt(paces[28], 0.1, "and it eases to rest: still going across a quarter of a second on")
	T.ok(still(b), "at rest")
	T.eq(b.z, 0)
	T.near(b.x + B.radius, back, 0.01)
end)

T.test("into the corner: the side net bulges as well as the back, and both ease it back inside", function()
	local st, b, g, back = new(0.5, 0, 1.6, 12, 20, 1)
	b.y = g.net_y - 4.2
	local r = B.radius
	local both, out_side, out_back = 0, 0, 0
	for _ = 1, 600 do
		world.step(st, IDLE)
		if b.net_held ~= 0 and (b.net_p2 or 0) ~= 0 then
			both = both + 1
		end
		out_side = math.max(out_side, b.y + r - g.net_y)
		out_back = math.max(out_back, b.x + r - back)
	end
	T.gt(both, 5, "both nets had it")
	T.gt(out_side, 0.1, "the side net was pushed out: " .. out_side)
	T.gt(out_back, 0.1, "and the back: " .. out_back)
	T.le(out_side, B.net_give_max + 1e-9)
	T.ok(still(b), "at rest")
	T.eq(b.z, 0)
	T.le(b.y + r, g.net_y + 0.01, "inside the side net")
	T.le(b.x + r, back + 0.01, "and the back")
end)

T.test("the same goal twice is the same goal, and a copy taken in the pocket goes on the same", function()
	local function play(n)
		local st, b = new(-4, -1, 0.8, 30, 11, 2)
		for _ = 1, n do
			world.step(st, IDLE)
		end
		return st, b
	end
	local a, b = play(200), play(200)
	T.eq(world.hash(a), world.hash(b))
	local c, ball = play(1)
	local n = 0
	while ball.net_held == 0 do
		world.step(c, IDLE)
		n = n + 1
		T.lt(n, 100)
	end
	world.step(c, IDLE)
	world.step(c, IDLE)
	local copy = util.deep_copy(c)
	T.eq(world.hash(copy), world.hash(c))
	for _ = 1, 200 do
		world.step(c, IDLE)
		world.step(copy, IDLE)
	end
	T.eq(world.hash(copy), world.hash(c))
	T.eq(copy.ball.y, c.ball.y)
end)
