-- match/sim/hide.lua
-- HIDE OPPOSITION, a debug flag of the team match (config fixture.hide_side;
-- the rules are in match/sim/fixture.lua, HIDE OPPOSITION): while it is on,
-- one side's outfield players are out of the match. Each of them carries
-- `out = true` (the field is there only while he is out, so a match with the
-- flag off has the state it always had) and state.fixture.hide is that side
-- (0 = nobody is out). Their keeper plays on.
--
-- Everything that weighs the other side's outfield players reads them
-- through M.squad, which gives an empty list for the side that is out;
-- every loop over the whole roster skips a man with `out` itself.
-- No requires: anything in match/sim/ may use it.

local M = {}

local EMPTY = {} -- never written

--- The outfield squad of team t as the match counts it (ids in roster
-- order): state.fixture.squads[t], or an empty list while t is out. Read
-- only.
function M.squad(state, t)
	local fx = state.fixture
	if fx.hide == t then
		return EMPTY
	end
	return fx.squads[t]
end

return M
