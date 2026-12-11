-- match/sim/brains/a/face.lua
-- Brain a: the way the man on the ball faces (plan 52; the owner, 26 Nov
-- 2026: "the computer seems to be able to play a diagonal pass that isn't
-- the way they're facing, which is not fair. They should need to turn first
-- before playing their pass. Likewise, the computer should never turn
-- around 180 degrees and play it backwards ... So when in possession of the
-- ball, limit their directional change ... to forwards, left, right and
-- diagonal, like don't ever turn back on yourself ever. Be that running or
-- passing. If you feel like you're hitting a dead end, then you might just
-- have to try and hit a hopeful ball somewhere"). Only the computer's men:
-- a person's man is driven by his pad, never by this.
--
-- FACE IT FIRST (brain_a.face_first): a tap or a through ball is played
-- only along the way he faces, and only once he has faced that way for
-- brain_a.face_ticks (counted to the press), so the turn is seen before the
-- ball goes. A pass he chooses along another way is a turn first: he runs
-- that way (brain.lua TURN FIRST) and plays it when he has faced it long
-- enough, if it is still on. And the ball must leave within the 8-way
-- sector of that facing (22.5 degrees either side): pass.sector_ok,
-- through.sector_ok judge whether it surely does. With pass.aim 2 that
-- sector is his own funnel instead, as wide as his passing says (M.cos_of;
-- match/sim/funnel.lua EVERY MAN'S FUNNEL).
-- NEVER TURN BACK (brain_a.no_turn_back): with the ball at his feet his
-- facing may change by at most 90 degrees (forwards, the two diagonals,
-- left, right), and never so that he faces more than 90 degrees away from
-- any way he has faced with this ball in the last brain_a.turn_back_ticks
-- (the way he faced as he took it counts), so two quick quarter turns are
-- no U-turn either. Every on-ball choice is made from the ways he may
-- face (M.allow, folded into c.turn_ok), and M.backstop makes a forbidden
-- stick push impossible where his pad is written. With
-- brain_a.free_first_turn 1 his first turn after taking the ball is free
-- (any way), and the rule counts from the way it left him facing.
--
-- Memory (state.minds[team], by squad index i):
--   fd[i], fs[i]   the way he faces (p.dir) and the tick it began (the
--                  last tick he faced another way)
--   fh[(i-1)*8+d]  the last tick he faced way d with this ball (NEVER: not
--                  with this ball)
--   ff[i]          1 = his free first turn is still to come
--   ft[i]          the tick he took this ball (TIME ON THE BALL, M.rated_ticks)
--   f0[i]          the way he faced as he took this ball
--   kw[i]          1 = he is turning to the pass or through ball of his
--                  intent (mind.dir) before playing it (TURN FIRST)
--   kh[i]          1 = that through ball is the high one

local trig = require("match.sim.trig")
local kick = require("match.sim.kick")

local M = {}

-- cos 22.5 degrees, less a hair for rounding: the ball's unit way dotted
-- with his facing is at least this inside the facing's 8-way sector
M.COS = 0.9238795325112867 - 1e-9

M.NEVER = -1e9

local funnel = require("match.sim.funnel")
local attrs = require("match.sim.attrs")

--- TIME ON THE BALL (pass.face_1, pass.face_10, with pass.aim 2; the owner,
-- 11 Dec 2026, of what would make a side plainly better or worse to play
-- against: "lets definitely play with the 'time to pass' variable as I think
-- that will really help"): the ticks the man of c must have had this ball at
-- his feet, facing the way of his pass, before he presses it: pass.face_1
-- for a passing of 1 to pass.face_10 for a 10, in a straight line between,
-- to the nearest tick. Nil with the keys absent or both 0: brain_a.face_ticks
-- of facing it, whoever he is and however long he has had the ball, as it
-- was.
function M.rated_ticks(c)
	local pc = c.state.cfg.pass
	if pc == nil or not ((pc.aim or 0) >= 2) then
		return nil
	end
	local t1, t10 = pc.face_1, pc.face_10
	if type(t1) ~= "number" or type(t10) ~= "number" or not (t1 > 0 or t10 > 0) then
		return nil
	end
	local t = math.floor(t1 + (t10 - t1) * attrs.get(c.state.cfg, c.p.attrs, "passing") + 0.5)
	if t < 0 then
		t = 0
	end
	return t
end

--- The sector of FACE IT FIRST for player p, as the cosine a ball's unit
-- way dotted with his facing must be at least. The 8-way sector (M.COS),
-- or with pass.aim 2 his own funnel (funnel.lua EVERY MAN'S FUNNEL: as
-- wide as his passing says, so a good passer plays a ball further off the
-- way he faces and a poor one must turn nearer his man).
function M.cos_of(state, p)
	local pc = state.cfg.pass
	if pc == nil or not ((pc.aim or 0) >= 2) then
		return M.COS
	end
	return trig.cos_deg(funnel.aim_half(state.cfg, p)) - 1e-9
end

local turn_steps = trig.turn_steps
local DIR_X = trig.DIR_X

--- FACE IT FIRST is on.
function M.first_on(cfg)
	return cfg.face_first ~= nil and cfg.face_first >= 1
end

--- NEVER TURN BACK is on.
function M.back_on(cfg)
	return cfg.no_turn_back ~= nil and cfg.no_turn_back >= 1
end

--- His memory, written every tick before he looks (see the header). owns:
-- he has the ball at his feet now; was: he had it at his last tick.
function M.note(c, i, p, owns, was)
	local mind = c.mind
	local tick = c.state.tick
	local d = p.dir
	if mind.fd[i] ~= d then
		-- (he is seen facing d from the end of the last tick)
		mind.fd[i], mind.fs[i] = d, tick - 1
	end
	if not owns then
		return
	end
	local fh = mind.fh
	local base = (i - 1) * 8
	if not was and mind.ft ~= nil then
		mind.ft[i] = tick - 1 -- (TIME ON THE BALL: he has it from the end of the last tick)
	end
	if not was then
		-- he has just taken it: only the way he took it with counts
		for k = 1, 8 do
			fh[base + k] = M.NEVER
		end
		mind.f0[i] = d
		mind.ff[i] = (c.cfg.free_first_turn ~= nil and c.cfg.free_first_turn >= 1) and 1 or 0
	elseif mind.ff[i] == 1 and d ~= mind.f0[i] then
		-- his free first turn is made: the rule counts from where it left him
		for k = 1, 8 do
			fh[base + k] = M.NEVER
		end
		mind.ff[i] = 0
	end
	fh[base + d] = tick - 1
end

--- May the man on the ball (squad index i) face way d on this tick
-- (NEVER TURN BACK)? Always with the rule off.
function M.may(c, i, d)
	local cfg = c.cfg
	if d == 0 or not M.back_on(cfg) then
		return true
	end
	local mind = c.mind
	if mind.ff[i] == 1 then
		return true -- (his free first turn)
	end
	local lo = c.state.tick - cfg.turn_back_ticks
	local fh = mind.fh
	local base = (i - 1) * 8
	for k = 1, 8 do
		if fh[base + k] >= lo and turn_steps(k, d) > 2 then
			return false
		end
	end
	return true
end

--- The ways he may face, into ok[d] (true / false).
function M.allow(c, ok)
	for d = 1, 8 do
		ok[d] = M.may(c, c.i, d)
	end
end

--- Has he faced way d for brain_a.face_ticks, so a pass along it may be
-- pressed now (FACE IT FIRST), with the ball on the grass in front of his
-- foot? Always with the rule off.
function M.ready(c, d)
	if not M.first_on(c.cfg) then
		return true
	end
	local p, mind = c.p, c.mind
	local tick = c.state.tick
	local rated = M.rated_ticks(c)
	if rated ~= nil and mind.ft ~= nil then
		-- TIME ON THE BALL: facing it, with this ball at his feet, that long
		local since = mind.fs[c.i]
		if mind.ft[c.i] > since then
			since = mind.ft[c.i]
		end
		if not (p.dir == d and mind.fd[c.i] == d and tick - since >= rated) then
			return false
		end
	elseif not (p.dir == d and mind.fd[c.i] == d and tick - mind.fs[c.i] >= c.cfg.face_ticks) then
		return false
	end
	-- and the ball on the grass where his foot can strike it now, so it
	-- goes on the release as it was judged (a bouncing ball would keep the
	-- swing waiting while the men it was judged by move on)
	local b = c.b
	return b.z == 0 and b.vz == 0 and kick.can_reach(c.state, p)
end

--- The backstop (NEVER TURN BACK): the pad frame f of the man on the ball,
-- squad index i, as his intent wrote it. A stick on a way he may not face
-- is put back on the way he faces (always one he may). Returns true when it
-- had to.
function M.backstop(c, i, p, f)
	if not M.back_on(c.cfg) then
		return false
	end
	local mx, my = f.mx, f.my
	if mx == 0 and my == 0 then
		return false
	end
	local d = trig.snap8(mx, my, 0)
	if M.may(c, i, d) then
		return false
	end
	f.mx, f.my = trig.dir_vec(p.dir)
	return true
end

--- A DEAD END (THE HOPEFUL BALL): no way he may face and keep the ball
-- (c.turn_ok) has room (carry.lua's room part, c.croom: he is there before
-- any of theirs), but a way he may not face does: the only way out is back
-- the way he came, which he may not take.
function M.dead_end(c)
	local open_back = false
	for d = 1, 8 do
		if c.croom[d] > 0 then
			if c.turn_ok[d] then
				return false
			end
			if not c.face_ok[d] then
				open_back = true
			end
		end
	end
	return open_back
end

--- THE HOPEFUL BALL (brain_a.hopeful): the way he hits it when he is at a
-- dead end (brain.lua): of the ways he may face that go forward (toward the
-- goal he attacks) and that he can turn to and keep it, the way he faces
-- if it is one, else the first in attack-relative order (straight at goal
-- first). 0 = none.
function M.hopeful_way(c)
	local p = c.p
	local s = c.s
	local dir = p.dir
	if dir ~= 0 and s * DIR_X[dir] > 0 and c.turn_ok[dir] then
		return dir
	end
	for r = 1, 8 do
		local d = c.world_dir[r]
		if s * DIR_X[d] > 0 and c.turn_ok[d] then
			return d
		end
	end
	return 0
end

return M
