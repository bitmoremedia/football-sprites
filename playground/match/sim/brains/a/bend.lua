-- match/sim/brains/a/bend.lua
-- Brain a: where a power shot goes when its striker holds the stick left or
-- right of it for the first ticks after the strike, exactly as a person
-- bends a shot (kick.lua, Aftertouch: the stick read against the kick, a
-- sideways stick adds curl, a whole window of it the limit). The CPU's pad
-- does nothing a person's cannot (brains/pad.lua, k_curl): this only tells
-- strike.lua where each of a few holds would take the ball.
--
-- THE TABLE. Built from the sim's own functions, never a guess: a copy of
-- the ball is struck as kick.strike strikes a shot along +x at
-- the speed a player of the config's own shooting rating strikes it at (all of it along the grass, its height on the shot's
-- flight plan, ball.fly_*), flown tick by tick by ball.step, and from the
-- tick after the strike bent by kick.aftertouch reading a pad whose stick
-- is held square left for `hold` ticks (then straight: forward adds no
-- curl). Three holds: the whole window (aftertouch.window_ticks, the most
-- curl there is), half of it and a quarter, and the straight shot (no
-- hold, j = 0). A[j][k], C[j][k] are how far along and how far to the left
-- of its line the ball is k ticks after the strike (the strike's own tick
-- is k = 1, as the world flies it), Z[j][k] how high its bottom is. Bent right is
-- the same mirrored: the physics has no side. Built once and again only
-- when a number it is made from changes (the key), so it is the same for
-- the same config wherever and whenever it is built: deterministic, and
-- nothing of it lives in the state. It is up no further than the striker's
-- shooting carries it (kick.shot_carry, plan 72) and stops at the first
-- thing the copy meets (the grass it comes down on, a wall, a post, a net)
-- or after MOST ticks.
--
-- Not modelled, so the table is a little off from the real flight: the
-- shot plan's climb is the whole kick.shot_climb_ticks (from close in the
-- real one is shorter; only the air's drag on the climb differs, a few
-- hundredths of a metre), and a shot struck at an angle to the goal line
-- flies the same table turned (the physics has no direction: exact up to
-- rounding).

local ball = require("match.sim.ball")
local kick = require("match.sim.kick")

local M = {}

local floor = math.floor

local MOST = 120 -- ticks of flight kept (2 s: further than any shot from the shot zone)

-- The holds the table has, in ticks (1 = the whole window, 2 = half, 3 =
-- a quarter; 0 = none: that hold is not in the table).
M.HOLDS = { 0, 0, 0 }
-- (1..3 a shot struck straight up, down or across the pitch; 5..7 the same
-- holds on one struck along a diagonal, which can be given less curl:
-- aftertouch.diagonal_kick_curl. 0 is the straight flight of both.)
local DIAG = 4
local A = { [0] = {}, {}, {}, {}, {}, {}, {}, {} }
local C = { [0] = {}, {}, {}, {}, {}, {}, {}, {} }
local Z = { [0] = {}, {}, {}, {}, {}, {}, {}, {} }
local N = { [0] = 0, 0, 0, 0, 0, 0, 0, 0 }

-- The table for hold j of a shot struck along (ux, uy).
local function slot(j, ux, uy)
	if j > 0 and ux ~= 0 and uy ~= 0 then
		return j + DIAG
	end
	return j
end
local KEY = {}
local built = false

-- The copy flown: the ball, one kicker with one pad.
local fly = {
	tick = 0,
	dt = 0,
	events = {},
	ball = kick.init_ball(ball.new()),
	players = { { id = 1, slot = 1 } },
	pads = { { dir = 0 } },
}

local function whole(v, lo)
	v = floor(v)
	if not (v >= lo) then
		return lo
	end
	return v
end

-- The striker the table is for: an outfield player with the config's own
-- ratings (kick.power_speed is a 10's; he strikes it at his power's share).
local MAN = { role = "outfield" }

-- The numbers the table is made from, in a fixed order, into t.
local NOW = {}
local function key_of(state, t)
	local cfg = state.cfg
	local kc, bc, ac, geom = cfg.kick, cfg.ball, cfg.aftertouch, state.geom
	t[1], t[2], t[3], t[4], t[5] = kick.launch_speed(cfg, MAN, kick.POWER, kick.SHOT), kc.shot_top, kc.shot_climb_ticks, kc.shot_jump, kc.shot_hold_ticks
	t[6], t[7], t[8] = kc.bar_shot, kc.bar_in_top, kc.bar_out_top
	t[9], t[10], t[11], t[12], t[13], t[14], t[15] = bc.radius, bc.air_drag, bc.curl_strength, bc.spin_decay, bc.max_spin, bc.max_speed, bc.gravity
	t[16], t[17], t[18], t[19] = ac.window_ticks, ac.curl_max, ac.curl_turn, ac.diagonal_factor
	t[20], t[21], t[22] = geom.half_length, geom.half_width, state.dt
	t[23] = ac.diagonal_kick_curl
	t[24] = kick.shot_carry(cfg, MAN) or -1 -- (-1: no limit, a session saved before plan 72)
	return 24
end

-- Fly the copy for hold h (ticks of stick square left) into A[j], C[j].
-- diag: with the curl a kick struck along a diagonal can be given (the copy
-- still flies along +x: only what the stick may add differs).
local function fly_one(state, j, h, diag)
	local cfg = state.cfg
	local kc = cfg.kick
	local b = fly.ball
	local x0 = -state.geom.half_length + 2
	ball.place(b, x0, 0, 0)
	local speed = kick.launch_speed(cfg, MAN, kick.POWER, kick.SHOT)
	if not (speed >= 0) then
		speed = 0
	end
	-- the shot's flight plan, as kick.strike gives one struck at the goal
	local top = kc.shot_top
	if kc.bar_shot == 1 then
		top = kc.bar_in_top
	elseif kc.bar_shot == 2 then
		top = kc.bar_out_top
	end
	local fly_h = top - 2 * cfg.ball.radius
	if not (fly_h > 0) then
		fly_h = 0
	end
	local climb = whole(kc.shot_climb_ticks, 1)
	local jump = kc.shot_jump
	if not (jump >= 0) then
		jump = 0
	elseif jump > 1 then
		jump = 1
	end
	-- up no further than his shooting carries it (plan 72), as kick.lua's
	-- shot_plan: from there it falls
	local held = climb + whole(kc.shot_hold_ticks, 1)
	local carry = kick.shot_carry(cfg, MAN)
	if carry ~= nil then
		held = kick.ticks_to(state, carry, speed, held)
	end
	if climb > held then
		climb = whole(held, 1)
	end
	local vz = 0
	if fly_h > 0 then
		vz = 2 * jump * fly_h / (climb * state.dt)
	end
	ball.launch(b, speed, 0, vz, 0, 1)
	b.lift = 0
	if fly_h > 0 then
		b.fly_n = 1
		b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = fly_h, climb, jump, (held > climb) and held - climb or 0
	end
	b.at_ticks = whole(cfg.aftertouch.window_ticks, 0)
	b.at_player = 1
	b.at_dir = diag and 2 or 1 -- (which only says how much curl it may be given, and which way the stick is read)
	b.at_kind = kick.POWER
	b.at_curl = 0
	fly.cfg, fly.geom, fly.dt = cfg, state.geom, state.dt
	local a, cc, zz = A[j], C[j], Z[j]
	a[0], cc[0], zz[0] = 0, 0, 0
	local n = 0
	local evs = fly.events
	for k = 1, MOST do
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		fly.tick = k
		if k > 1 then
			-- the stick, as the pad holds it: square left (direction 3,
			-- +y) for the first h ticks of the window, then straight on
			fly.pads[1].dir = ((k - 1 <= h) and 3 or 1) + (diag and 1 or 0) -- (read against at_dir)
			kick.aftertouch(fly)
		end
		if not ball.step(fly) or #evs > 0 then
			break
		end
		a[k], cc[k], zz[k] = b.x - x0, b.y, b.z
		n = k
	end
	N[j] = n
end

--- Make sure the table is for this config (see the header).
function M.ready(state)
	local n = key_of(state, NOW)
	local same = built
	for i = 1, n do
		if KEY[i] ~= NOW[i] then
			same = false
		end
		KEY[i] = NOW[i]
	end
	if same then
		return
	end
	built = true
	local window = whole(state.cfg.aftertouch.window_ticks, 0)
	M.HOLDS[1] = window
	M.HOLDS[2] = floor(window / 2)
	M.HOLDS[3] = floor(window / 4)
	fly_one(state, 0, 0)
	for j = 1, 3 do
		if M.HOLDS[j] > 0 then
			fly_one(state, j, M.HOLDS[j])
			fly_one(state, j + DIAG, M.HOLDS[j], true)
		else
			N[j], N[j + DIAG] = 0, 0
		end
	end
end

--- Where a power shot struck from (sx, sy) along the unit way (ux, uy),
-- bent by hold j of the table (1 the whole window, 2 half, 3 a quarter) to side `side`
-- (+1 left of the kick, -1 right), crosses the goal line at x = line_x
-- (gs = which way that line is: +1 or -1), and nil when the table does not
-- reach it (it met something first, or left the pitch at |y| > lim).
function M.cross(j, side, sx, sy, ux, uy, line_x, gs, lim)
	j = slot(j, ux, uy)
	local a, cc, n = A[j], C[j], N[j]
	local lx, ly = -uy * side, ux * side -- the left (or right) of the kick
	local line = gs * line_x
	local px, py = sx, sy
	for k = 1, n do
		local x = sx + ux * a[k] + lx * cc[k]
		local y = sy + uy * a[k] + ly * cc[k]
		if gs * x >= line then
			local before = gs * px
			local t = 1
			if gs * x > before then
				t = (line - before) / (gs * x - before)
			end
			return py + (y - py) * t
		end
		if y > lim or y < -lim then
			return nil
		end
		px, py = x, y
	end
	return nil
end

--- Does a power shot struck from (sx, sy) along (ux, uy), bent by hold j
-- to `side` (j = 0: straight), meet one of the n bodies in the scratch
-- arrays bx, by (where each is now), bvx, bvy (his way, m a tick) while it
-- is low enough to (its bottom below `tall`): within `reach` of where he
-- will be by then, running on as he is? Only as far as the goal line
-- (gs * x up to `line`).
function M.meets(j, side, sx, sy, ux, uy, line, gs, n, bx, by, bvx, bvy, tall, reach)
	if n == 0 then
		return false
	end
	j = slot(j, ux, uy)
	local a, cc, zz, m = A[j], C[j], Z[j], N[j]
	local lx, ly = -uy * side, ux * side
	local r2 = reach * reach
	for k = 1, m do
		if zz[k] < tall then -- (else it is above their heads; a long one comes down again: plan 72)
			local x = sx + ux * a[k] + lx * cc[k]
			local y = sy + uy * a[k] + ly * cc[k]
			if gs * x >= line then
				return false
			end
			for i = 1, n do
				local dx, dy = bx[i] + bvx[i] * k - x, by[i] + bvy[i] * k - y
				if dx * dx + dy * dy <= r2 then
					return true
				end
			end
		end
	end
	return false
end

return M
