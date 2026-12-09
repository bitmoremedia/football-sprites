-- The ball at his feet as the game ships it (plan 91): dribble.sticky 1, the
-- ball close in, and he steps round it when he turns from standing. The
-- other sim specs run the full model at the distance it was built with
-- (test/support.lua S.BASE); these run the shipped values, whatever they are.
-- No distance is pinned here: the owner tunes it.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local defaults = require("match.config.defaults")
local venues = require("match.config.venues")
local world = require("match.sim.world")
local rng = require("match.sim.rng")
local trig = require("match.sim.trig")
local util = require("match.sim.util")

local sqrt = math.sqrt

-- What S.BASE replaces, put back as shipped.
local function shipped(over)
	return util.deep_merge({
		dribble = { sticky = defaults.dribble.sticky, carry_distance = defaults.dribble.carry_distance },
		sandbox = { player_spawn_x = defaults.sandbox.player_spawn_x },
	}, over or {})
end

T.test("shipped: the kick-about's man spawns just behind the ball, in every venue", function()
	T.eq(defaults.dribble.sticky, 1, "set-up: these tests are about the sticky model")
	local carry = defaults.dribble.carry_distance
	T.near(defaults.sandbox.ball_spawn_x - defaults.sandbox.player_spawn_x, carry, 1e-9, "the stadium")
	for name, venue in pairs(venues) do
		local sb = type(venue) == "table" and venue.sandbox or nil
		if sb and sb.ball_spawn_x and sb.player_spawn_x then
			T.near(sb.ball_spawn_x - sb.player_spawn_x, carry, 1e-9, name)
		end
	end
	-- so a reset leaves the ball on its spawn point, at his feet
	local sc = Scenario.new({ overrides = shipped() })
	sc:wait(30)
	T.eq(sc.ball.owner, 1, "he has it at the start")
	T.near(sc.ball.x, defaults.sandbox.ball_spawn_x, 1e-6, "and it has not been moved to get there")
end)

T.test("shipped: when he turns from standing the ball stays where it lies and he steps round it", function()
	local ways = { 2, 3, 4, 5, 6, 7, 8, 1, 5, 1, 4, 8 } -- every eighth, two half turns, two more
	local function turns(pivot)
		local sc = Scenario.new({ overrides = shipped({ dribble = { pivot = pivot }, keeper = { active = 0 } }) })
		local p, b = sc.player, sc.ball
		local carry = sc.state.cfg.dribble.carry_distance
		sc:wait(30)
		T.eq(b.owner, 1, "set-up: he has it")
		local worst = 0
		for _, dir in ipairs(ways) do
			local label = ("pivot %d, facing %d to %d"):format(pivot, p.dir, dir)
			local bx, by = b.x, b.y
			sc:run(dir, 1) -- one tick of stick: he turns, and takes his first step
			T.eq(p.dir, dir, label)
			T.eq(b.owner, 1, label .. ": still his")
			local step = sqrt(p.vx * p.vx + p.vy * p.vy) * sc.state.dt
			local moved = sqrt((b.x - bx) ^ 2 + (b.y - by) ^ 2)
			if moved - step > worst then
				worst = moved - step
			end
			-- and it is in front of him the new way, as far as he carries it
			local rx, ry = b.x - p.x, b.y - p.y
			T.near(rx * p.fx + ry * p.fy, carry, 0.02, label .. ": ahead of him")
			T.near(p.fx * ry - p.fy * rx, 0, 0.02, label .. ": on his line")
			sc:stop(30) -- let go: he comes to a stop with it
			T.eq(b.owner, 1, label .. ": his when he has stopped")
		end
		return worst, carry
	end
	local worst, carry = turns(1)
	T.lt(worst, 0.01, "the ball went nowhere but on with his first step")
	local swung = turns(0)
	T.gt(swung, carry / 2, "set-up: without the rule it is swung round to his front")
end)

T.test("shipped: a ball run dead straight into a post, a wall or a railing never comes back through him", function()
	-- the full model's own test of this is in dribble_spec ("lose: jammed");
	-- the same runs with the ball held as close as the game ships it
	local MIRROR = { 5, 4, 3, 2, 1, 8, 7, 6 }
	local runs = 0
	for kind = 0, 2 do
		for gi = 1, 2 do
			local over = shipped({ keeper = { active = 0 }, ends = { kind_1 = kind, kind_2 = kind } })
			local geom = Scenario.new({ overrides = over }).state.geom
			local side = geom.goals[gi].side
			local hl, py = geom.half_length, geom.post_y
			local cases = { { 1, 3.0, 0 }, { 1, 2.2, 0 }, { 1, 4.1, 0 }, { 2, 2.5, -2.5 }, { 8, 2.5, 2.5 } }
			if kind == 1 then
				cases = { { 1, 3.0, 1.5 }, { 1, 2.2, 1.5 }, { 1, 4.1, 1.5 } }
			elseif kind == 2 then
				cases = { cases[1], cases[2], cases[3] }
			end
			for ci, c in ipairs(cases) do
				for _, post in ipairs({ 1, -1 }) do
					local dir = (side > 0) and c[1] or MIRROR[c[1]]
					local label = ("end kind %d, goal %d, post %+d, case %d"):format(kind, gi, post, ci)
					local sc = Scenario.new({ overrides = over })
					local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
					local x0, y0 = side * (hl - c[2]), post * (py + c[3] * (kind == 1 and 1 or 0)) + (kind == 1 and 0 or c[3])
					sc:place_player(x0, y0, dir)
					sc:place_ball(x0 + fx * 0.8, y0 + fy * 0.8)
					runs = runs + 1
					local behind = 0
					for t = 1, 60 do
						sc:run(t <= 25 and dir or 0, 1)
						local p, b = sc.player, sc.ball
						local ahead = (b.x - p.x) * p.fx + (b.y - p.y) * p.fy
						if -ahead > behind then
							behind = -ahead
						end
					end
					T.lt(behind, sc.state.cfg.player.body_radius, label .. ": the ball never came out behind him")
					T.eq(sc:count("goal"), 0, label)
				end
			end
		end
	end
	T.gt(runs, 30, "set-up: it ran them")
end)

T.test("shipped: junk input never breaks the state, in the open or between walls", function()
	local junk = { 0 / 0, math.huge, -math.huge, "x", true, false, {}, 1e308, -1e308, 0.5, -0.5, 1, -1, 0 }
	for _, venue in ipairs({ "stadium", "playground" }) do
		for pivot = 0, 2 do
			local cfg = util.deep_merge(util.deep_merge(defaults, venues[venue]), { dribble = { pivot = pivot } })
			local st = world.new(cfg, 7 + pivot)
			local dice = rng.new(91 + pivot)
			local function pick()
				return junk[rng.int(dice, 1, #junk)]
			end
			local frame = {}
			for tick = 1, 1500 do
				if tick % 3 == 1 then -- a new frame every few ticks, so he gets somewhere and turns a lot
					frame = { { mx = pick(), my = pick(), kick = rng.chance(dice, 0.05) and pick() or false, through = false, reset = rng.chance(dice, 0.002) } }
				end
				world.step(st, frame)
				local ok, why = world.check(st)
				T.ok(ok, ("%s, pivot %d, tick %d: %s"):format(venue, pivot, tick, tostring(why)))
			end
			local ok, why = S.check_plain(st)
			T.ok(ok, why)
		end
	end
end)
