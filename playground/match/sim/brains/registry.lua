-- match/sim/brains/registry.lua
-- Brains by name, as world.lua keeps match modes by name: the state stores
-- only a brain's name and version (state.fixture.brains, brain_versions), the
-- module is looked up here.
--
-- THE BRAIN CONTRACT. A brain is match/sim/brains/<name>/brain.lua, pure Lua
-- under the sim rules (tools/check_sim_purity.sh), exposing:
--   VERSION                        a number; bump it when its memory changes
--                                  shape or meaning (a snapshot made with
--                                  another version is refused)
--   setup(state, team)             builds its memory as plain data in
--                                  state.minds[team] (snapshotted and hashed
--                                  with the rest of the state)
--   pads(state, team, out, probe)  once per tick, before anybody moves: reads
--                                  state and writes out[i] = { mx, my, kick,
--                                  through } for the i-th outfield player of
--                                  its team (state.players[state.fixture.
--                                  squads[team][i]]). out[i] arrives neutral.
-- Rules: it may write only its own memory (state.minds[team]) and `out`; it
-- never moves a player or touches the ball; it may not read the other team's
-- memory; it draws no random numbers; nothing is kept in module tables from
-- one tick to the next. `probe` is nil in normal play, or a table the caller
-- handed to m:step: the brain may drop what it weighed into it (literal tags
-- and numbers). It never enters the state, so it cannot change a hash.
-- Its knobs live in one config section of its own in
-- match/config/fixture_defaults.lua.
-- Brain b (plan 74) is brain a with its own place for a man holding shape:
-- it runs a's modules and hands a's pads its one difference.

local none = require("match.sim.brains.none.brain")
local chase = require("match.sim.brains.chase.brain")
local a = require("match.sim.brains.a.brain")
local b = require("match.sim.brains.b.brain")

local M = {}

local BRAINS = {
	a = a,
	b = b,
	none = none,
	chase = chase,
}

--- Names of every brain, in a fixed order (for menus and tools).
M.NAMES = { "a", "b", "chase", "none" }

--- True when `name` is a registered brain.
function M.has(name)
	return type(name) == "string" and BRAINS[name] ~= nil
end

--- The brain module called `name`, or nil.
function M.get(name)
	if type(name) ~= "string" then
		return nil
	end
	return BRAINS[name]
end

return M
