-- match/sim/brains/a/keep.lua
-- Where a man off the ball may be sent (brain a, plan 46): the one choke
-- point every off-ball intent's target goes through (brain.lua hands the
-- intents M.pad in place of the shared pad driver, whose `go` it wraps).
--
-- ON THE PITCH (plan 46 A; the owner, 25 Nov 2026: "they should stay on the
-- pitch when moving wthout the ball"). With the lines live (fixture.lines),
-- every point a man off the ball goes to is kept brain_a.edge inside the
-- touchlines and the goal lines: his place, a spot to offer at, a run, a
-- man he marks, blocks, covers or presses, a loose ball he goes for (a ball
-- on the line is still within his reach: dribble.gather_radius). Not the
-- man on the ball (the ball going out is the rule) nor the taker of our
-- restart. brain_a.edge below 0: not kept (as before). The sim keeps a
-- CPU man in as well (control.lua, fixture.keep_in).
--
-- ONSIDE (plan 46 B; the owner: "they shoul dtry and stay on side at all
-- times ... on the whole they need to drop deeper than the defensive
-- line"). There is no offside law; this is positioning only. Perception's
-- off[team] is our offside line (the further up of the ball and their
-- second-last man, never short of halfway). While our man has the ball at
-- his feet, or our keeper holds it in open play (no restart pending: there
-- is no offside from a throw-in or a corner), a man holding shape, offering
-- or running keeps the point he goes to brain_a.onside_gap behind that line
-- (M.cap), and a man who finds himself beyond it sets off back at once
-- (whatever his standing band). The men who stay up while they have the
-- ball keep behind it too (shape.lua). While our pass rolls to one of us
-- the line is where it will be when he has it (their second-last man,
-- perception's offm, or the point he takes it, whichever is further up):
-- the man it is for goes for it (go.lua, never held) and the others may
-- follow the ball up to there, never beyond it, so nobody is left offside
-- for the next ball. A runner given a run that strays (run.lua, mind.ro:
-- about one in brain_a.offside_stray) is not held: he goes past their back
-- line as before. brain_a.onside 0: nobody is held (as before).

local perceive = require("match.sim.perceive")
local pad = require("match.sim.brains.pad")

local M = {}

-- The intents held onside.
local HELD = { shape = true, support = true, run = true }

-- Scratch, set by M.tick and M.man before an intent acts (never carried
-- between ticks): the context, the limits, and the cap for this man.
local K = { on = false, lx = 0, ly = 0, cap = nil, s = 1 }

--- Is staying onside on (brain_a.onside)?
function M.onside_on(cfg)
	return cfg.onside ~= nil and cfg.onside >= 1
end

--- For the team, once a tick: are the lines live and is there an edge?
function M.tick(c)
	local e = c.cfg.edge
	K.on = e ~= nil and e >= 0 and perceive.edges(c.state) == true
	if K.on then
		K.lx, K.ly = c.hl - e, c.hw - e
		if K.lx < 0 then
			K.lx = 0
		end
		if K.ly < 0 then
			K.ly = 0
		end
	end
	K.s = c.s
end

--- The attack-relative depth player c.p must keep behind to be onside by
-- onside_gap (see the header), or nil (not held now, or onside is off).
-- pass_x: while our pass rolls to one of us, where he will take it
-- (support.from), else nil.
function M.cap(c, pass_x)
	local cfg = c.cfg
	if not M.onside_on(cfg) then
		return nil
	end
	local P, s = c.P, c.s
	if c.state.fixture.restart ~= nil then
		return nil -- no offside from a throw-in or a corner (a kick-off: everybody is in his half)
	end
	local line
	if P.owner_team == c.team or P.held_team == c.team then
		-- our man has it (or our keeper holds it)
		if P.owner == c.p.id then
			return nil
		end
		line = s * P.off[c.team]
	elseif pass_x ~= nil then
		-- our pass on its way to one of us: onside for when he has it
		line = s * P.offm[c.team]
		if s * pass_x > line then
			line = s * pass_x
		end
	else
		return nil
	end
	local gap = cfg.onside_gap
	if not (gap >= 0) then
		gap = 0
	end
	return line - gap
end

--- For squad player c.i, before his intent acts: the cap that holds for
-- him (c.cap, M.cap's for him this tick; none for an intent that is not
-- held, nor for a runner whose run strays).
function M.man(c, intent)
	K.cap = nil
	if HELD[intent] and not (intent == "run" and c.mind.ro[c.i] == 1) then
		K.cap = c.cap
	end
end

--- ATTACK THE BOX (run.lua, plan 81): the man M.man was told of, a runner
-- arriving in their box while our man has it out wide in their final third,
-- may stand level with our offside line (still onside), not onside_gap
-- behind it, so a man held on their line at the edge of their box is in it.
function M.level(cfg)
	if K.cap ~= nil then
		local gap = cfg.onside_gap
		if gap >= 0 then
			K.cap = K.cap + gap
		end
	end
end

--- (tx, ty) kept on the pitch and onside for the man M.man was told of.
function M.point(tx, ty)
	if K.on then
		local lx, ly = K.lx, K.ly
		if tx > lx then
			tx = lx
		elseif tx < -lx then
			tx = -lx
		end
		if ty > ly then
			ty = ly
		elseif ty < -ly then
			ty = -ly
		end
	end
	local cap = K.cap
	if cap ~= nil and K.s * tx > cap then
		tx = K.s * cap
	end
	return tx, ty
end

--- Is player p beyond the cap (he sets off back at once)?
local function beyond(p)
	return K.cap ~= nil and K.s * p.x > K.cap
end

-- The pad driver with `go` kept on the pitch and onside (everything else
-- as the shared driver).
M.pad = {
	go = function(f, p, tx, ty, band_in, band_out)
		tx, ty = M.point(tx, ty)
		if beyond(p) then
			band_out = band_in
		end
		return pad.go(f, p, tx, ty, band_in, band_out)
	end,
	stick = pad.stick,
	stand = pad.stand,
	kick_start = pad.kick_start,
	kick_clear = pad.kick_clear,
	kick_step = pad.kick_step,
}

--- Is a point (x, y) one a man held onside may offer at (support.lua)?
-- cap: M.cap's value for him (nil = any).
function M.onside(c, cap, x)
	return cap == nil or c.s * x <= cap
end

--- Whether a run given to squad player j now strays (see the header):
-- about one in brain_a.offside_stray, from the tick and the man (no dice:
-- brains draw no random numbers, registry.lua), 0 = never.
function M.strays(c, id)
	local n = math.floor(c.cfg.offside_stray)
	if not (n >= 1) then
		return false
	end
	local v = c.state.tick * 7919 + id * 104729
	return v - math.floor(v / n) * n < 1
end

return M
