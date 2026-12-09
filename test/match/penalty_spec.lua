-- The penalty's RULES (match/sim/penalty.lua, plan 66), in the kick-about: what
-- the taker's stick and button choose, the keeper's guess, and that it waits
-- for the person. Not the pace, the aim, the pause or the odds, which are the
-- owner's to tune. When one is given is the keeper's (keeper_spec.lua).
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local kick = require("match.sim.kick")
local penalty = require("match.sim.penalty")
local sandbox = require("match.sim.sandbox")
local trig = require("match.sim.trig")

local function event(st, ev_type)
	return S.find(st.events, ev_type)
end

-- A penalty set up for player 1 at the goal he attacks, nothing pressed yet
-- but the button seen up; `swapped`: at the other goal.
local function set_up(over, seed, swapped)
	local sc = Scenario.new({ overrides = over, seed = seed })
	local st = sc.state
	if swapped then
		sandbox.swap_ends(st)
	end
	T.ok(penalty.award(st, st.teams[1].attacks, 2, 1), "set-up: given")
	sc:wait_until(function()
		return st.penalty.stage == penalty.SET
	end)
	T.eq(st.penalty.stage, penalty.SET, "set-up: ready to be taken")
	sc:wait(1)
	return sc, st, st.players[2]
end

-- Take it with the stick at `dir` (0 = let go): the tap or the hold. Steps up
-- to and including the tick it is struck; returns its "kick" event.
local function take(sc, dir, hold)
	sc:stick(dir)
	if hold then
		sc:power()
	else
		sc:pass()
	end
	return event(sc.state, "kick")
end

T.test("it is never taken for the person: nothing happens until he presses, however long", function()
	local sc, st, k = set_up(nil, 1)
	local bx, by, kx, ky = st.ball.x, st.ball.y, k.x, k.y
	for dir = 0, 8 do
		sc:run(dir, 400) -- (a minute of the stick pushed every way)
	end
	T.eq(st.penalty and st.penalty.stage, penalty.SET, "still to be taken")
	T.eq(sc:count("kick") + sc:count("restart_taken") + sc:count("penalty_guess") + sc:count("reset"), 0)
	T.ok(st.ball.x == bx and st.ball.y == by and st.ball.owner == 1, "the ball on its spot, his")
	T.ok(k.x == kx and k.y == ky and k.k_state == "set", "the keeper where he was put")
	T.ok(take(sc, 0, false), "and then he takes it")
end)

T.test("a snapshot at any point of a penalty restores and plays on identically", function()
	for _, hold in ipairs({ false, true }) do
		local sc = Scenario.new({ seed = 8 })
		local st = sc.state
		T.ok(penalty.award(st, st.teams[1].attacks, 2, 1))
		local at, snaps, frames, hashes = {}, {}, {}, {}
		local ready
		for i = 1, 400 do
			local pen = st.penalty
			if pen and (at[pen.stage] or 0) < 3 and i % 4 == 0 then -- a few in each stage
				at[pen.stage] = (at[pen.stage] or 0) + 1
				snaps[i] = world.snapshot(st)
				T.ok(world.check(snaps[i]))
			end
			if pen and pen.stage == penalty.SET and not ready then
				ready = i
			end
			local mx, my = trig.dir_vec(3)
			local press = ready ~= nil and i >= ready + 14 and i < ready + 14 + (hold and kick.hold_ticks(st.cfg) or 1)
			frames[i] = { { mx = mx, my = my, kick = press } }
			world.step(st, frames[i])
			hashes[i] = world.hash(st)
		end
		T.ok(at[penalty.GIVEN] and at[penalty.SET] and at[penalty.TAKEN], "one in every stage")
		for from, snap in pairs(snaps) do
			local again = world.restore(snap)
			for i = from, 400 do
				world.step(again, frames[i])
				T.eq(world.hash(again), hashes[i], "restored before tick " .. from .. ", tick " .. i)
			end
		end
	end
end)
