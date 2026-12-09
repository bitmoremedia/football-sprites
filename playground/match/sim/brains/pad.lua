-- match/sim/brains/pad.lua
-- The shared pad driver: turns what a brain wants a player to do this tick
-- ("go to this point", "stand", "run this way", "kick along this facing")
-- into a pad frame { mx, my, kick, through } under the real control rules
-- (AGENTS.md section 4, player.lua, kick.lua). A CPU player can only do what
-- a pad can do.
--
--   * 8-way stick: the frame always holds a unit vector of one of the 8
--     directions, or nothing.
--   * Arrival band: a player cannot shuffle (one tick of stick carries him
--     about 1.4 m before he stops), so `go` lets go of the stick inside a
--     band, and a standing player only sets off again once the point is
--     further than a wider one.
--   * KICK SEQUENCE (kick_start, then kick_step every tick until it says it
--     is done). Memory lives in the brain's own mind arrays (by squad index):
--     k_phase (0 none, 1 pressing, 2 following through), k_dir, k_len, k_t,
--     k_curl, and k_tri (1 = the button is Triangle, the through ball:
--     match/sim/through.lua; a brain whose memory has no k_tri never
--     presses it).
--       press   the stick on direction d and the button down on the same
--               tick (the press tick's stick still counts, so he turns to d
--               as he presses; from the next tick the press locks his run).
--               Held k_len ticks: 1 = a tap (the pass), kick.hold_ticks = the
--               power kick, which fires by itself when the hold is reached.
--      follow   the button up, and the stick held along d (no curl: forward
--               adds none) while the swing is open and the ball's aftertouch
--               window is his, so a pass goes straight. With k_curl = +n or
--               -n the stick is held square left (+) or right (-) of d for
--               the first n ticks of the ball's aftertouch window, counted
--               from the ball (aftertouch.window_ticks less the ticks the
--               window has left), then along d again: deliberate curl, a
--               little for a short hold, the most for the whole window,
--               exactly as a person's stick gives it (kick.lua). Until the
--               ball is struck the stick stays along d, so the swing still
--               leaves the way he pressed.
--     A sequence never lasts beyond FOLLOW_MAX ticks of follow-through.

local trig = require("match.sim.trig")

local M = {}

local dir_vec = trig.dir_vec
local floor = math.floor
local sqrt = math.sqrt
local snap8 = trig.snap8

local FOLLOW_MAX = 40 -- ticks: the longest follow-through (a swing window and an aftertouch window)

--- Stick along direction d (0 = let go), no buttons.
function M.stick(f, d)
	f.mx, f.my = dir_vec(d)
	f.kick = false
	f.through = false
end

--- Stand: nothing pushed.
function M.stand(f)
	M.stick(f, 0)
end

--- Go toward (tx, ty): the 8-way direction toward it, or nothing inside the
-- arrival band (band_in while he is running, band_out while he stands).
-- Returns the direction pushed (0 = none).
--
-- HE KEEPS HIS DIRECTION (M.steady, set by the brain every tick from config
-- fixture.steady; plan 58; the owner, 27 Nov 2026, of a rig flag: "keeps
-- flipping between two directions really really quickly and it looks
-- stupid!! this happens to a lot of players at various moments. They
-- should remain steady and never flip between poses so quickly"). A point
-- that is not along one of the 8 ways was run to by taking the nearest way
-- afresh every tick, so a man flicked between two neighbouring ways tick
-- after tick. With steady above 0 a running man keeps the way he is going
-- while his point is still within that angle of it (steady is the angle's
-- cosine: 0.74 = about 42 degrees), and only then takes the nearest way:
-- one long run and one turn, the same distance in all. 0 = as before.
M.steady = 0

--- Does a man running along direction `cur` keep it for a point (dx, dy)
-- away, under HE KEEPS HIS DIRECTION with cosine k?
function M.keeps(cur, dx, dy, k)
	if not (k > 0) or cur == 0 then
		return false
	end
	local ux, uy = dir_vec(cur)
	local dot = dx * ux + dy * uy
	if not (dot > 0) then
		return false
	end
	return dot * dot >= k * k * (dx * dx + dy * dy) * (ux * ux + uy * uy)
end

--- ANY WAY (this repo's spike: M.any, set by the brain every tick from
-- config fixture.any_way_cpu; match/sim/player.lua). With it `go` pushes the
-- stick straight at the point, any way at all, and the pad (which is then not
-- snapped: match/sim/control.lua) runs him along exactly that. Everything
-- else a brain does with the stick (M.stick: carrying the ball, a kick's
-- direction and its curl) is still one of the 8 ways.
--
-- HE TURNS HIS RUN (M.turn, degrees a tick, and M.dt, the tick's seconds,
-- both set by the brain every tick; config fixture.any_turn_cpu; the owner,
-- 9 Dec 2026: the computer's men "sometimes seem indecisive and jitter
-- between multiple directions in one moment that looks weird. we need them
-- to be smoother somehow"). A brain looks again every few ticks and its
-- point for a man jumps when it does, often back again a tick or two later;
-- on the 8 ways most of that fell inside one way (and M.steady kept the
-- rest), but a stick that points exactly at the point showed every jump as
-- a turn. So the stick of a man who is running turns from the way he faces
-- toward his point by M.turn at the most a tick: his run curves, and a jump
-- that is taken back is a degree or two of wobble. Two cases are as before,
-- straight at the point at once:
--   * he is standing (a man sets off the way he means to go);
--   * the point is inside the circle he would run turning as hard as he
--     can to that side (radius: his speed over the turn rate), which he
--     could only run round and round.
-- M.turn 0 = at once always.
M.any = false
M.turn = 0
M.dt = 0

local RAD = trig.DEG -- radians in a degree

--- HE TURNS HIS RUN: the unit way a running man p pushes for a point (dx,
-- dy) away along the unit way (ux, uy).
local function turned(p, ux, uy, dx, dy)
	local hx, hy = p.fx, p.fy
	local dot = hx * ux + hy * uy
	local sn, cs = trig.sincos_deg(M.turn)
	if dot >= cs then
		return ux, uy -- within a tick's turn of it
	end
	local side = 1 -- (+1 = the point is to his left; dead behind him he turns left)
	if hx * uy - hy * ux < 0 then
		side = -1
	end
	local r = p.speed * M.dt / (M.turn * RAD)
	local cx, cy = dx + side * hy * r, dy - side * hx * r -- from the circle's centre to the point
	if cx * cx + cy * cy < r * r then
		return ux, uy -- he could only run round it
	end
	local nx, ny = hx * cs - side * hy * sn, hy * cs + side * hx * sn
	local l = sqrt(nx * nx + ny * ny)
	return nx / l, ny / l
end

function M.go(f, p, tx, ty, band_in, band_out)
	local dx, dy = tx - p.x, ty - p.y
	local band = band_in
	if p.move_dir == 0 then
		band = band_out
	end
	local d = 0
	if M.any and dx * dx + dy * dy > band * band then
		d = snap8(dx, dy, 0)
		if d ~= 0 then
			local l = sqrt(dx * dx + dy * dy)
			local ux, uy = dx / l, dy / l
			if M.turn > 0 and p.move_dir ~= 0 and p.speed > 0 then
				ux, uy = turned(p, ux, uy, dx, dy)
				d = snap8(ux, uy, 0)
			end
			f.mx, f.my = ux, uy
			f.kick = false
			f.through = false
			return d
		end
	end
	if dx * dx + dy * dy > band * band then
		d = snap8(dx, dy, 0)
		if d ~= p.move_dir and M.keeps(p.move_dir, dx, dy, M.steady) then
			d = p.move_dir
		end
	end
	M.stick(f, d)
	return d
end

--- Start a kick for squad player i: along direction d, the button held `len`
-- ticks (1 = tap, kick.hold_ticks = power), curl 0 (or +n / -n ticks of
-- stick left / right after the strike, see the header); `tri` true = Triangle (the through ball) instead of the kick
-- button.
function M.kick_start(mind, i, d, len, curl, tri)
	mind.k_phase[i] = 1
	mind.k_dir[i] = d
	mind.k_len[i] = len
	mind.k_t[i] = 0
	mind.k_curl[i] = curl or 0
	if mind.k_tri ~= nil then
		mind.k_tri[i] = tri and 1 or 0
	end
end

--- Forget any kick sequence of squad player i (a kick-off cleared his pad).
function M.kick_clear(mind, i)
	mind.k_phase[i] = 0
	mind.k_t[i] = 0
end

--- True while squad player i (player p) has a kick sequence running; then
-- it has written his frame f for this tick.
function M.kick_step(state, mind, i, p, f)
	local phase = mind.k_phase[i]
	if phase == 0 then
		return false
	end
	local d = mind.k_dir[i]
	local b = state.ball
	if phase == 1 then
		local t = mind.k_t[i] + 1
		mind.k_t[i] = t
		M.stick(f, d)
		if mind.k_tri ~= nil and mind.k_tri[i] == 1 then
			f.through = true
		else
			f.kick = true
		end
		if t >= mind.k_len[i] then
			mind.k_phase[i] = 2
			mind.k_t[i] = 0
		end
		return true
	end
	-- follow through
	local t = mind.k_t[i] + 1
	mind.k_t[i] = t
	local mine = b.at_player == p.id and b.at_ticks > 0
	if t > 1 and not mine and p.swing_ticks == 0 or t > FOLLOW_MAX then
		mind.k_phase[i] = 0
		mind.k_t[i] = 0
		return false
	end
	local curl = mind.k_curl[i]
	if curl ~= 0 and mine and b.last_touch == p.id then
		local side = 1
		if curl < 0 then
			curl, side = -curl, -1
		end
		local window = floor(state.cfg.aftertouch.window_ticks)
		if window - b.at_ticks < curl then
			M.stick(f, trig.turn(d, 2 * side))
			return true
		end
	end
	M.stick(f, d)
	return true
end

return M
