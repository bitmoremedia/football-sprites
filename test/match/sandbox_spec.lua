-- Sandbox rules with the keeper in play: goals and respawns, the counters,
-- dead balls, the debug reset and the respawn point.
local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")

----------------------------------------------------------------------------
-- Swapping ends (the debug "ends" input, plan 39)
----------------------------------------------------------------------------

local function press_ends(st)
	local log = S.step(st, 1, { { ends = true } })
	S.step(st, 1, { { ends = false } })
	return log
end

T.test("ends: a snapshot carries the swapped ends, and a replay from it gives the same hashes", function()
	local st = S.world()
	press_ends(st)
	local snap = world.snapshot(st)
	local frames = { { mx = -1, my = 0, kick = true } }
	local want = {}
	for i = 1, 60 do
		world.step(st, frames)
		want[i] = world.hash(st)
	end
	local re = world.restore(snap)
	T.eq(re.teams[1].attacks, 1)
	T.eq(re.players[2].k_goal, 1)
	for i = 1, 60 do
		world.step(re, frames)
		T.eq(world.hash(re), want[i], "tick " .. i)
	end
end)
