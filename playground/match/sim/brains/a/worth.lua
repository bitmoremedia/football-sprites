-- match/sim/brains/a/worth.lua
-- Brain a: the order of what the man on the ball does (the owner, 23 Nov
-- 2026: "players are doing far too much running with the ball. they need to
-- act more decisively, play passes when they are on, be trying to push
-- forwards and create attacking opportunities").
--
-- This is a rule of football, not a balance of weights, so it is written as
-- BANDS. Every choice open to him falls in one band; the knobs only order
-- the choices inside a band (each intent keeps its part within +-INNER), so
-- no knob setting lets a choice from a lower band beat one from a higher:
--
--   SHOT      a clear shot (strike.lua)
--   FORWARD   a ball forward that is on: a pass that gains ground
--             (pass.lua), a through ball into a runner's path (through.lua)
--   AHEAD     no ball forward is on: run with it toward goal or into space
--             ahead (carry.lua)
--   SAFE      under pressure with nothing forward: any safe ball, square or
--             back (pass.lua)
--   CARRY     nothing else: run with it the best way he can (carry.lua)
--
-- A choice that is not open at all is NONE.

local M = {}

M.SHOT = 40
M.FORWARD = 30
M.AHEAD = 20
M.SAFE = 10
M.CARRY = 0

M.NONE = -1e9

--- The most a choice's own worth may move it within its band.
M.INNER = 4.9

--- A choice's worth: its band plus its own part, kept inside the band.
function M.at(band, part)
	if part > M.INNER then
		part = M.INNER
	elseif part < -M.INNER then
		part = -M.INNER
	elseif part ~= part then
		part = 0
	end
	return band + part
end

return M
