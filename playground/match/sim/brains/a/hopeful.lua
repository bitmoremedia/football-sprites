-- match/sim/brains/a/hopeful.lua
-- Intent "hopeful" (brain a, on the ball; plan 52, brain_a.hopeful): the
-- hopeful ball. At a dead end (brain.lua: nothing better than running with
-- it the best way he can, and an opponent on him within pressure_ticks)
-- he does not turn back on himself: he hits it forward along a way he may
-- face (face.hopeful_way), with a kick that already exists:
--   * the high through ball (Triangle held), as brain_a.face_through holds
--     a through ball (through.lua M.mode): he has faced that way for
--     face_ticks and the ball would leave the way he faces (to a team-mate
--     in its arc, or straight along it into space when nobody is there);
--   * else, in his own half, the hold of the kick button, which the
--     pitch makes a punt up the field there (kick.lua). In the other half
--     the hold is a drive (a shot along a way that is not on goal): he does
--     not hit that, and carries on the best way he can.
-- Nothing is drawn at random: the same pitch gives the same ball. Carried
-- out as a strike is (pad.lua: the press, then the follow-through along d,
-- no curl).

local kick = require("match.sim.kick")
local face = require("match.sim.brains.a.face")
local through = require("match.sim.brains.a.through")

local M = {}

M.NAME = "hopeful"

--- Is the high ball along d one he may hit as his hopeful ball?
local function high_ok(c, d)
	local P, p = c.P, c.p
	if c.state.cfg.through == nil or P.hk ~= 2 or P.hc ~= p.id then
		return false
	end
	local q = P.ht[d]
	if q ~= 0 and q == c.giver then
		return false -- (never straight back to him)
	end
	local mode = through.mode(c)
	if mode == 0 then
		return true -- (no facing check on through balls: brain_a.face_through 0)
	end
	if not face.ready(c, d) then
		return false
	end
	if mode == 1 then
		return through.confirm(c, d, true)
	end
	return through.high_sector_ok(c, d)
end

--- How he would hit the hopeful ball along d: "high" (the high through
-- ball), "punt" (the hold, in his own half), or nil (in the other
-- half, where the hold is a drive at nothing: he does not hit one there).
function M.how(c, d)
	if high_ok(c, d) then
		return "high"
	end
	local state = c.state
	if state.geom.half_length - c.goal.side * c.p.x <= state.geom.shot_zone then
		return nil
	end
	return "punt"
end

--- Starts the hopeful ball along d, hit as M.how says (not nil).
function M.start(c, d, how)
	local hold = kick.hold_ticks(c.state.cfg)
	local tri = how == "high"
	c.pad.kick_start(c.mind, c.i, d, hold, 0, tri)
	local P = c.P
	if tri then
		c.mind.tx[c.i], c.mind.ty[c.i] = P.hpx[d], P.hpy[d]
	else
		c.mind.tx[c.i], c.mind.ty[c.i] = c.b.x, c.b.y
	end
end

function M.act(c, f)
	if not c.pad.kick_step(c.state, c.mind, c.i, c.p, f) then
		c.pad.stand(f)
		return false
	end
	return true
end

return M
