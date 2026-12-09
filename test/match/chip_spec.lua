-- The chip's RULES (match/sim/chip.lua, kick.lua THE CHIP, keeper.lua THE CHIP;
-- plan 67): when there is a roll and when there is none, which way the odds
-- lean, and what each answer makes the keeper do. Not its height, pace, zone,
-- window or odds, which are the owner's to tune.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local chip = require("match.sim.chip")
local sandbox = require("match.sim.sandbox")
local util = require("match.sim.util")

-- The shipped ball at feet, and a keeper who stays at home unless asked.
local BASE = { dribble = { sticky = 1 }, keeper = { rush_zone = 0 } }
local FOOLED = { kick = { chip_least = 1, chip_most = 1 } } -- the roll always fools him
local READ = { kick = { chip_least = 0, chip_most = 0 } } -- and never does

local function with(...)
	local out = {}
	for _, o in ipairs({ ... }) do
		out = util.deep_merge(out, o)
	end
	return out
end

-- Player 1 standing with the ball at his feet, `gap` metres from the line he
-- attacks and y across, facing straight up the pitch; `swapped`: at the other
-- goal.
local function stand(gap, y, over, seed, swapped)
	local sc = Scenario.new({ overrides = with(BASE, over), seed = seed })
	local st = sc.state
	if swapped then
		sandbox.swap_ends(st)
	end
	local side = st.geom.goals[st.teams[1].attacks].side
	local x = side * (st.geom.half_length - gap)
	sc:place_player(x, y, side > 0 and 1 or 5)
	sc:place_ball(x + side * st.cfg.dribble.carry_distance, y)
	sc:wait(2)
	T.eq(st.ball.owner, 1, "set-up: the ball is at his feet")
	return sc, st, st.players[2]
end

local GAP = 6 -- m: well inside the zone, and far enough out for a chip

-- How far across a chip straight up the pitch has the whole ball outside the
-- post: the goal as it is built, not a knob.
local function wide_edge()
	local st = S.world()
	return st.geom.goal_half_width + 2 * st.geom.post_radius + st.cfg.ball.radius
end

T.test("a snapshot taken in the wait or with the chip in the air restores and plays on identically", function()
	for _, case in ipairs({ { "fooled", FOOLED, 1 }, { "read", READ, 1 }, { "wide", FOOLED, wide_edge() + 0.5 } }) do
		local sc, st = stand(GAP, case[3], case[2], 4)
		sc:pass()
		local snaps, hashes = {}, {}
		for i = 1, 140 do
			if i == 1 or i == 2 or i == 6 or i == 20 then
				snaps[i] = world.snapshot(st)
				T.ok(world.check(snaps[i]))
			end
			sc.input.kick = i == 1 -- the second tap
			sc:wait(1)
			hashes[i] = world.hash(st)
		end
		T.eq(sc:count("chip"), 1, case[1])
		for from, snap in pairs(snaps) do
			local again = world.restore(snap)
			for i = from, 140 do
				world.step(again, { { mx = 0, my = 0, kick = i == 1 } })
				T.eq(world.hash(again), hashes[i], case[1] .. ", restored before tick " .. from .. ", tick " .. i)
			end
		end
	end
end)
