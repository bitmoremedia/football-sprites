-- match/sim/brains/none/brain.lua
-- The brain that does nothing: every pad of its team stays neutral, so its
-- players stand where they are (a kick-off puts them on their homes). Useful
-- as an opponent that is only bodies, and as the smallest example of the
-- brain contract (match/sim/brains/registry.lua).

local M = {}

M.VERSION = 1

--- Its memory is an empty table.
function M.setup(state, team)
	state.minds[team] = {}
end

--- Leaves every frame of `out` neutral.
function M.pads(state, team, out, probe)
	return
end

return M
