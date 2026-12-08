-- Kicking, by football-game's rules: a test of how the footballer would act out a kick
-- that the game has already decided.
--
-- Plain Lua, no engine calls, and the same every time for the same seed and the same
-- button presses, so test/kick_spec.lua can run it under luajit.
--
-- Two halves, kept apart as they would be in the game:
--
-- THE GAME'S SIDE (M.tick). A small copy of what football-game's match/sim/kick.lua and
-- ball.lua do, at its 60 ticks a second and with its numbers (M.game below, taken from its
-- match/config/defaults.lua), every length scaled by this ball's size over that one's.
--   * One button. Let go before kick.hold_ticks and it is a PASS, struck as you let go.
--     Still down at hold_ticks and it is the POWER kick, struck on that tick: a shot, or a
--     punt when S.punt is set (the game picks by which half he is in).
--   * The ball is struck at once if it is in his kick zone, and leaves the way he faces.
--     If not, his swing stays open for swing_window_ticks and strikes the moment it
--     arrives; then it is a miss.
--   * For aftertouch.window_ticks after the strike the stick's sideways part curls the
--     ball: spin that bends it, and a nudge of its line. Nothing else steers it.
--   * A shot's height is a flight plan (up to kick.shot_top, level, then it drops); a punt
--     is lofted and carried by lift; a pass rolls. The ball drags, bounces and rolls to a
--     stop as that game's does.
--   * He cannot kick again for cooldown_ticks, or watch_ticks after a power kick.
-- Balls are served to him one after another, to stop at his feet: rolled in or dropped
-- in on the bounce, so it can be struck early, on the volley, or once it is still.
--
-- THE VIEW'S SIDE (M.pose). His pose at any moment, worked out from the game's state
-- alone: how long since the button went down, how long since the strike, where the ball
-- was struck, what kind of kick, how much curl the stick has put on. Nothing is carried
-- from one frame to the next, so a replay wound back to any tick draws the same thing.
--   * From the press the kicking leg draws back, further the longer the button is held:
--     a quick tap is a short jab, a full hold is a full swing, which comes down in time
--     to meet the ball on the tick the game strikes it.
--   * A tap's strike cannot be seen coming, so the boot gets to the ball over the two
--     ticks after it instead.
--   * Then the follow-through, by the kind of kick, and back to standing within the time
--     the game keeps him from kicking again.
--   * While the stick curls the ball he leans the way it bends.
-- The feet are placed and the legs bent to reach them (doll/rig.lua reach), as for the
-- keepie-uppies.
--
-- M.new(opts) makes a session; M.tick(S, pad) moves it on one tick (pad.kick = the button
-- is down, pad.side = the stick: 1 left of the kick, -1 right, 0); M.pose(S, part) is his
-- pose and M.ball(S, part) the ball a part (0 to 1) of the way through the latest tick.
local rig = require("doll.rig")
local data = require("doll.rig_data")

local M = {}

local sin, cos, sqrt, abs, atan2, pi = math.sin, math.cos, math.sqrt, math.abs, math.atan2, math.pi
local min, max, floor = math.min, math.max, math.floor

-- football-game's own numbers (match/config/defaults.lua): its metres, its ticks
M.game = {
	ticks = 60,
	kick = {
		hold_ticks = 10, swing_window_ticks = 10, watch_ticks = 24, cooldown_ticks = 14,
		reach = 1.85, reach_back = 0.55, max_contact_height = 0.8,
		pass_speed = 21.0, power_speed = 39.6, shooting_5 = 0.8333333333333333,
		punt_loft = 0.28, punt_lift = 0.8,
		shot_top = 2.7, shot_climb_ticks = 16, shot_jump = 0.5, shot_carry = 46.0, shot_carry_5 = 0.4,
	},
	aftertouch = { window_ticks = 8, curl_max = 64.5, curl_turn = 0.09 },
	ball = {
		radius = 0.27, gravity = 25.0, air_drag = 0.005,
		bounce_restitution = 0.65, bounce_friction = 1.0, bounce_grip_max = 0.4, bounce_stop_speed = 1.3,
		bounce_spin_loss = 0.3, roll_decel = 10.0, roll_drag = 0.05, rest_speed = 0.08,
		spin_decay = 8.0, spin_decay_ground = 8.0, curl_strength = 0.05, curl_ground_factor = 0.5,
		lift_decay = 1.5, max_spin = 120.0,
	},
}

M.tune = {
	shooting = 5,        -- his shooting, 5 to 10: how hard a power kick is and how far a shot carries
	-- where the balls are served to, in front of him and to one side or the other
	feet = { 0.27, 0.07 },
	-- how he stands
	ankle_z = 0.10,      -- the ankle's height when the boot is flat on the ground
	stance = 0.095,      -- each foot this far to its side of the hips' middle
	crouch = 0.012,
	-- how he sets up for a ball
	laces_back = 0.045,  -- the ankle is this far behind the ball's back when the laces meet it
	side_back = 0.04,    -- and this far when the side of the boot does
	hip_behind = 0.10,   -- the hips come to this far behind the ankle
	lunge = 0.16,        -- but no further forward than this
	side_share = 0.6,    -- how much of the way the kicking hip moves in behind the ball
	side_most = 0.09,
	cock = { -0.19, 0.012, 0.30 }, -- the ankle at the top of the back-swing: from the hip back, out, and its height
	-- when, as shares of the time a full hold takes
	cock_by = 0.58,      -- the leg is drawn back by now, and comes down from here
	snap_ticks = 2,      -- a boot that could not see the strike coming gets to the ball in this long
	settle_ticks = 4,    -- and the rest of him
	hop = 0.02,          -- he leaves the ground this much after a power kick
	lean = 15,           -- degrees he leans into a full curl
}

local R = data.ball.radius
local HIP_X, HIP_Z = data.HIP[1], data.HIP[3]
local LEG = (data.THIGH + data.SHIN) * 0.985

local function clamp(v, lo, hi)
	return v < lo and lo or (v > hi and hi or v)
end

local function ease(u)
	u = clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

-- his front and his left on the ground, for a yaw in radians
local function axes(yaw)
	local s, c = sin(yaw), cos(yaw)
	return s, -c, c, s
end

local function rnd(S)
	S.seed = (S.seed * 1103515245 + 12345) % 2147483648
	return S.seed / 2147483648
end

-- ------------------------------------------------------------ the game's numbers, scaled
local function scaled()
	local g, k = M.game, R / M.game.ball.radius
	local up = clamp((M.tune.shooting - 5) / 5, 0, 1)
	local share = g.kick.shooting_5 + (1 - g.kick.shooting_5) * up
	local carry = g.kick.shot_carry_5 + (1 - g.kick.shot_carry_5) * up
	return {
		k = k, dt = 1 / g.ticks,
		hold_ticks = g.kick.hold_ticks, swing_ticks = g.kick.swing_window_ticks + 1,
		watch_ticks = g.kick.watch_ticks, cooldown_ticks = g.kick.cooldown_ticks,
		reach = g.kick.reach * k, reach_back = g.kick.reach_back * k, contact_height = g.kick.max_contact_height * k,
		pass_speed = g.kick.pass_speed * k, power_speed = g.kick.power_speed * share * k,
		punt_loft = g.kick.punt_loft, punt_lift = g.kick.punt_lift,
		shot_top = g.kick.shot_top * k, shot_climb = g.kick.shot_climb_ticks, shot_jump = g.kick.shot_jump,
		shot_carry = g.kick.shot_carry * carry * k,
		window = g.aftertouch.window_ticks, curl_max = g.aftertouch.curl_max, curl_turn = g.aftertouch.curl_turn,
		gravity = g.ball.gravity * k, air_drag = g.ball.air_drag / k,
		restitution = g.ball.bounce_restitution, bounce_friction = g.ball.bounce_friction,
		grip_max = g.ball.bounce_grip_max, stop_speed = g.ball.bounce_stop_speed * k,
		spin_loss = g.ball.bounce_spin_loss, roll_decel = g.ball.roll_decel * k, roll_drag = g.ball.roll_drag,
		rest_speed = g.ball.rest_speed * k, spin_decay = g.ball.spin_decay, spin_decay_ground = g.ball.spin_decay_ground,
		curl_strength = g.ball.curl_strength, curl_ground = g.ball.curl_ground_factor,
		lift_decay = g.ball.lift_decay, max_spin = g.ball.max_spin,
	}
end

-- ------------------------------------------------------------------------- the ball
-- (b.z is the height of its middle; the game's is of its underside)
local function new_ball()
	return { x = 0, y = 0, z = R, vx = 0, vy = 0, vz = 0, spin = 0, lift = 0,
		fly_n = 0, fly_h = 0, fly_up = 0, fly_jump = 0, fly_hang = 0,
		at_ticks = 0, at_curl = 0, at_before = 0, px = 0, py = 0, pz = R,
		q = { 0, 0, 0, 1 }, pq = { 0, 0, 0, 1 }, wx = 0, wy = 0, struck = nil } -- (struck: the tick he kicked it)
end

-- what a bounce does to it (ball.lua ground_bounce)
local function bounce(c, b)
	local vin = max(0, -b.vz)
	local vout = vin * c.restitution
	local sh = sqrt(b.vx * b.vx + b.vy * b.vy)
	if sh > 0 then
		local dv = min(c.bounce_friction * (vin + vout), c.grip_max * sh)
		local k = clamp((sh - dv) / sh, 0, 1)
		b.vx, b.vy = b.vx * k, b.vy * k
	end
	b.spin = b.spin * clamp(1 - c.spin_loss, 0, 1)
	b.fly_n, b.lift = 0, 0 -- (whatever was carrying it is gone once it has landed)
	b.vz = vout >= c.stop_speed and vout or 0
end

-- move it for time h under a fixed acceleration, the grass met at its exact moment
local function advance(c, b, z, ax, ay, az, h)
	for _ = 1, 4 do
		if z <= 0 and b.vz == 0 and not (az > 0) then
			b.x, b.y = b.x + b.vx * h + 0.5 * ax * h * h, b.y + b.vy * h + 0.5 * ay * h * h
			b.vx, b.vy = b.vx + ax * h, b.vy + ay * h
			return 0
		end
		local z1 = z + b.vz * h + 0.5 * az * h * h
		if z1 >= 0 then
			b.x, b.y = b.x + b.vx * h + 0.5 * ax * h * h, b.y + b.vy * h + 0.5 * ay * h * h
			b.vx, b.vy, b.vz = b.vx + ax * h, b.vy + ay * h, b.vz + az * h
			return z1
		end
		local t, vc
		if az ~= 0 then
			vc = -sqrt(max(0, b.vz * b.vz - 2 * az * z))
			t = (vc - b.vz) / az
		elseif b.vz < 0 then
			vc, t = b.vz, -z / b.vz
		else
			vc, t = 0, 0
		end
		t = clamp(t, 0, h)
		b.x, b.y = b.x + b.vx * t + 0.5 * ax * t * t, b.y + b.vy * t + 0.5 * ay * t * t
		b.vx, b.vy, b.vz = b.vx + ax * t, b.vy + ay * t, vc
		z = 0
		bounce(c, b)
		h = h - t
	end
	return z
end

-- one tick of the ball (ball.lua step, away from goals and walls)
local function ball_step(c, b)
	local dt = c.dt
	b.spin = clamp(b.spin, -c.max_spin, c.max_spin)
	local z = max(0, b.z - R)
	if z == 0 and b.vz < 0 then
		bounce(c, b)
	end
	local ax, ay, az = 0, 0, 0
	local vx, vy, vz = b.vx, b.vy, b.vz
	local curl = c.curl_strength * b.spin
	local lift = max(0, b.lift)
	local plan = b.fly_n > 0
	local decay
	if z == 0 and vz == 0 and not plan and not (lift > c.gravity) then
		-- rolling
		b.lift = 0
		decay = c.spin_decay_ground
		local sh = sqrt(vx * vx + vy * vy)
		if sh <= c.rest_speed then
			b.vx, b.vy, b.spin = 0, 0, 0
		else
			local decel = c.roll_decel + c.roll_drag * sh
			if decel * dt >= sh then
				local ts = sh / decel
				b.x, b.y = b.x + vx * ts * 0.5, b.y + vy * ts * 0.5
				b.vx, b.vy, b.spin = 0, 0, 0
			else
				local k = curl * c.curl_ground
				ax, ay = -decel * vx / sh - k * vy, -decel * vy / sh + k * vx
			end
		end
	else
		-- flying
		decay = c.spin_decay
		local k = c.air_drag * sqrt(vx * vx + vy * vy + vz * vz)
		local drag = k / (1 + k * dt)
		ax, ay = -drag * vx - curl * vy, -drag * vy + curl * vx
		if plan then
			-- its height follows the plan: up fly_h in fly_up ticks, level for fly_hang, then it drops
			local i = b.fly_n - 1
			local up, hang = b.fly_up, b.fly_hang
			if i < up then
				local T, j = up * dt, b.fly_jump
				local x0, xm, rate = i / up, (i + 0.5) / up, b.fly_h / (up * dt)
				vz = rate * (2 * j * (1 - x0) + 6 * (1 - j) * x0 * (1 - x0))
				az = rate / T * (6 * (1 - j) * (1 - 2 * xm) - 2 * j)
				b.fly_n = b.fly_n + 1
			elseif i < up + hang then
				vz, az = 0, 0
				b.fly_n = b.fly_n + 1
			else
				b.fly_n = 0
				az = -c.gravity - drag * vz
			end
			b.vz, b.lift = vz, 0
		else
			az = lift - c.gravity - drag * vz
			b.lift = lift * clamp(1 - c.lift_decay * dt, 0, 1)
		end
	end
	b.spin = b.spin * clamp(1 - decay * dt, 0, 1)
	z = advance(c, b, z, ax, ay, az, dt)
	b.z = z + R
end

-- how it turns as it goes, for the eye: rolling the way it travels, and spun by the curl
local function ball_turn(c, b)
	if b.z <= R + 1e-9 and b.vz == 0 then
		b.wx, b.wy = -b.vy / R, b.vx / R
	end
	local wx, wy, wz = b.wx, b.wy, b.spin
	local w = sqrt(wx * wx + wy * wy + wz * wz)
	local q, pq = b.q, b.pq
	pq[1], pq[2], pq[3], pq[4] = q[1], q[2], q[3], q[4]
	if w > 1e-6 then
		local h = w * c.dt / 2
		local s = sin(h) / w
		local ax, ay, az, aw = wx * s, wy * s, wz * s, cos(h)
		local x, y, z, qw = q[1], q[2], q[3], q[4]
		q[1] = aw * x + ax * qw + ay * z - az * y
		q[2] = aw * y - ax * z + ay * qw + az * x
		q[3] = aw * z + ax * y - ay * x + az * qw
		q[4] = aw * qw - ax * x - ay * y - az * z
		local n = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
		q[1], q[2], q[3], q[4] = q[1] / n, q[2] / n, q[3] / n, q[4] / n
	end
end

local function at_rest(b)
	return b.z <= R + 1e-9 and b.vx == 0 and b.vy == 0 and b.vz == 0
end

-- ticks a ball leaving at `speed` takes to cover dist along the grass (kick.lua ticks_to)
local function ticks_to(c, dist, speed, most)
	local x, v = 0, speed
	for n = 1, most do
		local k = c.air_drag * v
		local a = -k / (1 + k * c.dt) * v
		x = x + v * c.dt + 0.5 * a * c.dt * c.dt
		v = v + a * c.dt
		if x >= dist then
			return n
		end
	end
	return most
end

-- ------------------------------------------------------------------------ the serves
-- A ball served to stop at his feet: flown first on a scratch ball from nowhere in
-- particular, then started from where that says it must be to end up there.
local function serve(S, kind)
	local c, T = S.c, M.tune
	local fx, fy, lx, ly = axes(S.yaw)
	S.serves = S.serves + 1
	local side = (S.serves % 2 == 1) and -1 or 1 -- (to his right foot, then his left, turn about)
	local tx = S.x + fx * T.feet[1] + lx * side * T.feet[2]
	local ty = S.y + fy * T.feet[1] + ly * side * T.feet[2]
	local b = new_ball()
	b.q = S.ball and S.ball.q or b.q
	if kind == nil then
		local r = rnd(S)
		kind = r < 0.45 and "roll" or (r < 0.8 and "lob" or "cross")
	end
	if kind == "none" then -- no ball at all: it lies far away (for a swing at nothing)
		b.x, b.y = tx + fx * 40, ty + fy * 40
	elseif kind ~= "feet" then
		-- where it comes from: somewhere in front of him
		local ang = (kind == "cross" and (0.9 + 0.3 * rnd(S)) or 0.7 * rnd(S)) * (rnd(S) < 0.5 and -1 or 1)
		local dx, dy = -(fx * cos(ang) + lx * sin(ang)), -(fy * cos(ang) + ly * sin(ang))
		local speed = kind == "lob" and (2.1 + 0.5 * rnd(S)) or (3.4 + 1.2 * rnd(S))
		b.vx, b.vy = dx * speed, dy * speed
		if kind == "lob" then
			b.vz = 3.0 + 0.8 * rnd(S)
		end
		local vx, vy, vz = b.vx, b.vy, b.vz
		for _ = 1, 900 do
			ball_step(c, b)
			if at_rest(b) then
				break
			end
		end
		b.x, b.y, b.z = -b.x, -b.y, R
		b.vx, b.vy, b.vz, b.spin = vx, vy, vz, 0
		b.wx, b.wy = -vy / R, vx / R
	end
	b.x, b.y = b.x + tx, b.y + ty
	b.px, b.py, b.pz = b.x, b.y, b.z
	b.rest = kind == "feet" and S.tick - 100 or nil -- (a ball put at his feet has been his for a while)
	S.ball, S.served = b, S.tick
	S.served_kind = kind
end

-- ------------------------------------------------------------------ the game's kick
-- the ball in his own axes: ahead of him, to his left, and its middle's height
local function ball_local(S, x, y)
	local fx, fy, lx, ly = axes(S.yaw)
	local rx, ry = x - S.x, y - S.y
	return rx * fx + ry * fy, rx * lx + ry * ly
end

-- kick.lua in_reach: a circle from reach ahead of his middle to reach_back behind it
local function in_zone(c, a, l, z)
	if z - R > c.contact_height then
		return false
	end
	local mid, rho = (c.reach - c.reach_back) * 0.5, (c.reach + c.reach_back) * 0.5
	return (a - mid) * (a - mid) + l * l <= rho * rho
end

local function emit(S, name)
	local e = { name = name, tick = S.tick }
	S.events[#S.events + 1] = e
	return e
end

local BUSY = { pass = 0, power = 0 } -- (filled from the game's numbers in M.new)
local MISS_SWING = 3 -- ticks a swing at nothing takes to come down

local function strike(S, kind)
	local c, b = S.c, S.ball
	local fx, fy = axes(S.yaw)
	local style = kind == "power" and (S.punt and "punt" or "shot") or "pass"
	local volley = b.z > R + 1e-9 or b.vz ~= 0
	local speed = kind == "power" and c.power_speed or c.pass_speed
	local vh, vz, lift = speed, 0, 0
	b.fly_n = 0
	if style == "punt" then
		lift = c.punt_lift * c.gravity
		vz, vh = speed * c.punt_loft, speed * sqrt(1 - c.punt_loft * c.punt_loft)
	elseif style == "shot" then
		-- the plan: up to shot_top from wherever it is struck, level for as far as he can carry it
		local h = c.shot_top - 2 * R - (b.z - R)
		if h > 0 then
			local held = ticks_to(c, c.shot_carry, speed, c.shot_climb + 80)
			local up = min(c.shot_climb, held)
			b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = 1, h, up, c.shot_jump, held - up
			vz = 2 * c.shot_jump * h / (up * c.dt)
		end
	end
	local a, l = ball_local(S, b.x, b.y)
	local va, vl = ball_local(S, S.x + b.vx, S.y + b.vy) -- (how it was moving, for the view)
	b.vx, b.vy, b.vz, b.spin, b.lift = fx * vh, fy * vh, vz, 0, lift
	b.at_ticks, b.at_curl, b.at_before = c.window, 0, 0
	b.struck = S.tick
	S.busy = BUSY[kind]
	S.kicks = S.kicks + 1
	local act = S.act
	act.kind = kind
	act.kick = { t = S.tick, a = a, l = l, z = b.z, va = va, vl = vl, style = style, volley = volley, speed = speed }
	act.done = S.tick + BUSY[kind]
	S.last = act.kick
	local e = emit(S, "kick")
	e.kind, e.style, e.volley, e.speed, e.x, e.y, e.z = kind, style, volley, speed, b.x, b.y, b.z
end

-- kick.lua curl: one tick of the stick on the ball he has struck
local function aftertouch(S, side)
	local c, b = S.c, S.ball
	b.at_before = b.at_curl
	if not (b.at_ticks > 0) then
		return
	end
	if side ~= 0 then
		local sign = side > 0 and 1 or -1
		local room = c.curl_max - sign * b.at_curl
		if room > 0 then
			local add = min(c.curl_max / c.window, room) -- (a whole window of one side is the limit)
			b.at_curl = b.at_curl + sign * add
			b.spin = b.spin + sign * add -- + = left of the kick
			local k = sign * c.curl_turn * add / c.curl_max -- (and the line itself is turned, in step)
			local vx, vy = b.vx, b.vy
			b.vx, b.vy = vx - vy * k, vy + vx * k
		end
	end
	b.at_ticks = b.at_ticks - 1
end

-- which foot: the one the ball is in front of, his right when it is neither's
local function foot(S)
	local b = S.ball
	local n = S.c.hold_ticks - 1
	local a, l = ball_local(S, b.x + b.vx * n * S.c.dt, b.y + b.vy * n * S.c.dt)
	if in_zone(S.c, a, l, R) and l > 0.015 then
		return 1
	end
	return -1
end

function M.new(opts)
	opts = opts or {}
	local c = scaled()
	BUSY.pass, BUSY.power = c.cooldown_ticks, c.watch_ticks
	local S = {
		c = c, seed = (opts.seed or 1) % 2147483648, tick = 0,
		x = 0, y = 0, yaw = 0, punt = opts.punt and true or false,
		down = false, hold = nil, spent = false, swing = nil, busy = 0, act = nil,
		kicks = 0, misses = 0, serves = 0, last = nil, events = {},
	}
	serve(S, opts.serve or "feet")
	return S
end

--- One tick of the game: pad.kick (the button is down) and pad.side (the stick across the
-- kick: 1 to its left, -1 to its right, 0). S.events lists what happened in it.
function M.tick(S, pad)
	local c, b = S.c, S.ball
	S.events = {}
	b.px, b.py, b.pz = b.x, b.y, b.z
	if S.act and S.act.done and S.tick >= S.act.done then
		S.act = nil
	end
	aftertouch(S, pad.side or 0)
	-- the button
	local down = pad.kick and true or false
	if down and not S.down and S.busy == 0 and not S.act then
		S.hold, S.spent = 0, false
		S.act = { press = S.tick, s = foot(S) }
	end
	if S.hold then
		if down then
			S.hold = S.hold + 1
			if S.hold >= c.hold_ticks and not S.spent then
				S.spent = true
				S.swing = { kind = "power", ticks = c.swing_ticks }
				S.act.kind, S.act.swung = "power", S.tick
			end
		else
			if not S.spent then
				S.swing = { kind = "pass", ticks = c.swing_ticks }
				S.act.kind, S.act.swung = "pass", S.tick
			end
			S.hold = nil
		end
	end
	S.down = down
	-- the swing: it strikes the moment the ball is in his kick zone
	local w = S.swing
	if w then
		local a, l = ball_local(S, b.x, b.y)
		if in_zone(c, a, l, b.z) then
			strike(S, w.kind)
			S.swing = nil
		else
			w.ticks = w.ticks - 1
			if w.ticks <= 0 then
				S.swing = nil
				S.misses = S.misses + 1
				S.busy = MISS_SWING + BUSY[w.kind]
				local va, vl = ball_local(S, S.x + b.vx, S.y + b.vy)
				S.act.miss, S.act.done = S.tick, S.tick + S.busy
				S.act.missed = { a = a, l = l, z = b.z, va = va, vl = vl } -- (where the ball was, for the view)
				S.last = { t = S.tick, style = "miss" }
				emit(S, "miss").kind = w.kind
			end
		end
	end
	if S.busy > 0 then
		S.busy = S.busy - 1
	end
	ball_step(c, b)
	ball_turn(c, b)
	S.tick = S.tick + 1
	if not b.rest and at_rest(b) then
		b.rest = S.tick -- (the tick it stopped: from then he has it)
	end
	-- the next ball: when the one he kicked has stopped or gone, or one he never got to lies out of reach
	if b.struck then
		local since = S.tick - b.struck
		if (at_rest(b) and since >= 70) or since >= 150 then
			serve(S)
		end
	elseif at_rest(b) and not S.act and S.served_kind ~= "none" then
		local a, l = ball_local(S, b.x, b.y)
		if not in_zone(c, a, l, b.z) then
			serve(S)
		end
	end
end

-- ----------------------------------------------------------------------- the view
-- a point a share u of the way along the curve from p by way of m to q
local function bez(p, m, q, u)
	local a, b, c = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
	return { a * p[1] + b * m[1] + c * q[1], a * p[2] + b * m[2] + c * q[2], a * p[3] + b * m[3] + c * q[3] }
end

-- How he meets a ball at a ahead, l to his left, its middle z high, with foot s (1 left, -1
-- right): where the ankle is then (his own axes), and how far the hips have come to it.
local function meet(s, a, l, z, side_foot)
	local T = M.tune
	-- (a ball he could never get a boot to is met where his leg runs out)
	a, l = clamp(a, 0.12, 0.5), clamp(l, -0.3, 0.3)
	local back = R + (side_foot and T.side_back or T.laces_back)
	local m = {}
	m.c = { a - back, l, max(T.ankle_z + 0.015, z - 0.03) }
	m.A = clamp(m.c[1] - T.hip_behind, -0.03, T.lunge)
	m.L = clamp(T.side_share * (l - s * HIP_X), -T.side_most, T.side_most)
	m.step = max(0, m.A - 0.05) -- (a long way: the standing foot steps in first)
	-- how low the hips must be for that leg to get there
	local dx, dy = m.c[1] - m.A, m.c[2] - (m.L + s * HIP_X)
	local need = HIP_Z - m.c[3] - sqrt(max(0, LEG * LEG - dx * dx - dy * dy))
	m.crouch = clamp(need, 0.03, 0.075)
	return m
end

-- What a kick looks like at the strike (X) and at the top of its follow-through (F), and
-- when. F's foot is the ankle then: ahead of the hips, across, and its height. Degrees; twist (+ = the trunk turned to the kicking side) and roll (- = leaning away
-- from the kicking leg) are for a left foot, and turned over for a right. o is the arm
-- across from the kicking leg, k the one on its side: f forward, a out to the side.
local LOOK = {
	pass = { reach = 3.5, hold = 4.5, down = 11, carry = 0.015, turn = 65,
		X = { pitch = 4, twist = -3, roll = -4, toe = 0, of = 22, oa = 44, kf = -20, ka = 34 },
		F = { pitch = 3, twist = -9, roll = -3, toe = 0, of = 26, oa = 36, kf = -22, ka = 38, foot = { 0.20, 0.0, 0.16 } } },
	shot = { reach = 5, hold = 7, down = 17.5, carry = 0.035, turn = 0,
		X = { pitch = 9, twist = -4, roll = -8, toe = 38, of = 30, oa = 62, kf = -32, ka = 44 },
		F = { pitch = 4, twist = -22, roll = -4, toe = 30, of = 44, oa = 40, kf = -40, ka = 56, foot = { 0.27, -0.04, 0.29 } } },
	punt = { reach = 5, hold = 7, down = 17.5, carry = 0.03, turn = 0,
		X = { pitch = -6, twist = -4, roll = -8, toe = 30, of = 26, oa = 66, kf = -30, ka = 48 },
		F = { pitch = -13, twist = -18, roll = -4, toe = 24, of = 36, oa = 52, kf = -38, ka = 60, foot = { 0.26, -0.03, 0.44 } } },
}
-- the top of the back-swing, and standing
local COCK = { pitch = -4, twist = 14, roll = -3, toe = 25, of = -12, oa = 48, kf = 14, ka = 32 }
local STAND = { pitch = 3, twist = 0, roll = 0, toe = 0, of = -3, oa = 24, kf = -3, ka = 24 }
local ANGLES = { "pitch", "twist", "roll", "toe", "of", "oa", "kf", "ka" }

-- everything about him that a kick moves, standing
local function standing(s)
	local T = M.tune
	local v = { A = 0, L = 0, crouch = T.crouch, hop = 0, turn = 0, sa = 0, sz = 0,
		foot = { 0, s * T.stance, T.ankle_z } }
	for _, k in ipairs(ANGLES) do
		v[k] = STAND[k]
	end
	return v
end

-- Before the strike: w ticks after the press, setting up to meet the ball as m says, the
-- leg a share d of the way down from the top of its back-swing to the ball. C is how he
-- looks at the top of the back-swing, X at the strike.
local function before(S, s, w, m, d, C, X)
	local T = M.tune
	local W = S.c.hold_ticks - 1
	local g = ease(min(w, W) / W)
	local c = clamp(w / (T.cock_by * W), 0, 1)
	c = 1 - (1 - c) * (1 - c) -- (off at once from the press, so that even a short tap shows some)
	local v = standing(s)
	v.A, v.L = m.A * g, m.L * g
	local u = clamp(w / (0.55 * W), 0, 1)
	v.sa, v.sz = m.step * ease(u), 0.035 * sin(pi * u) * min(1, m.step / 0.03)
	v.crouch = T.crouch + 0.018 * c + (m.crouch - T.crouch - 0.018) * d
	-- the ankle: off the ground and back, then down and through
	local top = { v.A + T.cock[1], v.L + s * (HIP_X + T.cock[2]), T.cock[3] }
	local f = v.foot
	for i = 1, 3 do
		f[i] = f[i] + (top[i] - f[i]) * c
	end
	if d > 0 then
		v.foot = bez(f, { m.c[1] - 0.11, m.c[2], m.c[3] + 0.02 }, m.c, d)
	end
	for _, k in ipairs(ANGLES) do
		v[k] = STAND[k] + (C[k] - STAND[k]) * c + (X[k] - C[k]) * d
	end
	return v
end

-- how far out of his kick zone a ball is: 1 at its edge, less inside
local function out_by(c, a, l)
	local mid, rho = (c.reach - c.reach_back) * 0.5, (c.reach + c.reach_back) * 0.5
	return sqrt((a - mid) * (a - mid) + l * l) / rho
end

-- Before the strike, with the ball at a, l, z and moving at va, vl (his axes): what he sets
-- up to meet, and how far down the leg has come. The leg comes down in the last part of a
-- full hold, and only as far as the ball looks like being there to be met: all the way
-- for one that will be in his zone when the hold strikes (or is, once his swing is open),
-- not at all for one well outside it or too high. So a ball arriving late pulls the leg
-- down as it comes.
local function setup(S, s, w, a, l, z, va, vl, C, X)
	local T, c = M.tune, S.c
	local W = c.hold_ticks - 1
	local left = max(0, W - w) * c.dt
	local there = (1 - ease((out_by(c, a + va * left, l + vl * left) - 1) / 0.25)) * (1 - ease((z - R - c.contact_height) / 0.06))
	local d = clamp((w - T.cock_by * W) / ((1 - T.cock_by) * W), 0, 1)
	d = d * sqrt(d) * there -- (quickest into the ball)
	-- a ball a long way off is not set up for: he stands as for one at his feet
	local near = 1 - ease((out_by(c, a, l) - 1.05) / 1.2)
	local ta, tl = T.feet[1] + (a - T.feet[1]) * near, s * T.feet[2] + (l - s * T.feet[2]) * near
	local m = meet(s, ta, tl, R + (z - R) * near, false)
	return before(S, s, w, m, d, C, X), m, d
end

-- After the strike: tc ticks on, having met the ball as m says, for a kick that looks as K says
local function after(S, s, tc, m, K, done)
	local T = M.tune
	local v = standing(s)
	local back = ease((tc - K.hold) / (done - 2 - K.hold)) -- (0 until the follow-through is over, 1 standing again)
	local x = clamp(tc / K.reach, 0, 1)
	local u = 1 - (1 - x) * (1 - x)
	v.A, v.L = (m.A + K.carry * u) * (1 - back), m.L * (1 - back)
	local us = clamp((tc - (done - 10)) / 7, 0, 1)
	v.sa, v.sz = m.step * (1 - ease(us)), 0.03 * sin(pi * us) * min(1, m.step / 0.03)
	v.hop = K.carry > 0.02 and T.hop * sin(pi * clamp((tc - 1) / 7, 0, 1)) or 0
	v.crouch = m.crouch + (0.008 - m.crouch) * u + (T.crouch - 0.008) * back
	-- the ankle: through the ball and up, then down to where it stands
	local top = { m.A + K.carry + K.F.foot[1], m.c[2] + s * K.F.foot[2], max(K.F.foot[3], m.c[3] + 0.05) }
	local land = v.foot
	if tc <= K.hold then
		v.foot = bez(m.c, { m.c[1] + 0.09, m.c[2], m.c[3] }, top, u)
	else
		local d = ease((tc - K.hold) / (K.down - K.hold))
		v.foot = bez(top, { (top[1] + land[1]) / 2 + 0.02, (top[2] + land[2]) / 2, max(top[3] * 0.55, 0.14) }, land, d)
	end
	local down = ease((tc - K.hold) / (K.down - K.hold))
	for _, k in ipairs(ANGLES) do
		v[k] = K.X[k] + (K.F[k] - K.X[k]) * u
		v[k] = v[k] + (STAND[k] - v[k]) * ((k == "toe") and down or back)
	end
	v.turn = K.turn * (1 - down)
	return v
end

local function blend(a, b, u, uf)
	local v = {}
	for k, x in pairs(a) do
		if k == "foot" then
			v.foot = { x[1] + (b.foot[1] - x[1]) * uf, x[2] + (b.foot[2] - x[2]) * uf, x[3] + (b.foot[3] - x[3]) * uf }
		elseif k == "toe" or k == "turn" then
			v[k] = x + (b[k] - x) * uf
		else
			v[k] = x + (b[k] - x) * u
		end
	end
	return v
end

-- a look for foot s: a right-footed kick twists and leans the other way from a left-footed one
local function sided(K, s)
	local out = {}
	for k, x in pairs(K) do
		out[k] = (k == "twist" or k == "roll") and s * x or x
	end
	return out
end

local function look_of(style, s)
	local K = LOOK[style]
	local out = { reach = K.reach, hold = K.hold, down = K.down, carry = K.carry, turn = K.turn,
		X = sided(K.X, s), F = sided(K.F, s) }
	out.F.foot = K.F.foot
	return out
end

-- everything a kick moves, at time t (in ticks, not a whole number)
local function moves(S, t, bx, by, bz, bvx, bvy)
	local act, T, c = S.act, M.tune, S.c
	if not act then
		return standing(-1), -1
	end
	local s = act.s
	local cock = sided(COCK, s)
	local held = S.punt and "punt" or "shot" -- what a full hold will be
	local k = act.kick
	if k then
		local K = look_of(k.style, s)
		local m = meet(s, k.a, k.l, k.z, k.style == "pass")
		local tc = t - k.t
		local now = after(S, s, tc, m, K, c[k.style == "pass" and "cooldown_ticks" or "watch_ticks"])
		-- from where he had got to when it was struck
		local was = setup(S, s, k.t - act.press, k.a, k.l, k.z, k.va, k.vl, cock, K.X)
		return blend(was, now, ease(tc / T.settle_ticks), ease(tc / T.snap_ticks)), s
	end
	local style = act.kind == "pass" and "pass" or held
	local K = look_of(style, s)
	if act.miss then
		-- a swing at nothing: down through where he had set up for a ball, and on
		local b = act.missed
		local ta = t - act.miss
		local _, m, d = setup(S, s, act.miss - act.press, b.a, b.l, b.z, b.va, b.vl, cock, K.X)
		K.turn = 0
		K.F.twist = K.F.twist * 1.6 -- (with nothing to stop it he swings round further)
		if ta < MISS_SWING then
			local x = ta / MISS_SWING
			return before(S, s, act.miss - act.press, m, d + (1 - d) * x * sqrt(x), cock, K.X), s
		end
		return after(S, s, ta - MISS_SWING, m, K, c[style == "pass" and "cooldown_ticks" or "watch_ticks"]), s
	end
	-- still to come
	local a, l = ball_local(S, bx, by)
	local va, vl = ball_local(S, S.x + bvx, S.y + bvy)
	return (setup(S, s, t - act.press, a, l, bz, va, vl, cock, look_of(held, s).X)), s
end

--- The ball a part (0 to 1) of the way through the latest tick: x, y, z and its turn
function M.ball(S, part)
	local b = S.ball
	local u = clamp(part or 1, 0, 1)
	return b.px + (b.x - b.px) * u, b.py + (b.y - b.py) * u, b.pz + (b.z - b.pz) * u, u < 0.5 and b.pq or b.q
end

--- His pose a part (0 to 1) of the way through the latest tick, for doll/rig.lua (root x,
-- y and lift are set: show it with ground = false). Reads S and changes nothing. Also
-- returns how many of his legs could not quite reach where their foot should be.
function M.pose(S, part)
	local T, c, b = M.tune, S.c, S.ball
	local u = clamp(part or 1, 0, 1)
	local t = S.tick - 1 + u
	local bx, by, bz = M.ball(S, u)
	local v, s = moves(S, t, bx, by, bz, b.vx, b.vy)
	local fx, fy, lx, ly = axes(S.yaw)

	-- the stick's curl: he leans the way he is bending it, for as long as he watches it go
	local lean = 0
	local k = S.act and S.act.kick
	if k and b.struck then
		local tc = t - k.t
		local done = c[k.style == "pass" and "cooldown_ticks" or "watch_ticks"]
		local curl = b.at_before + (b.at_curl - b.at_before) * u
		lean = curl / c.curl_max * (1 - ease((tc - (done - 9)) / 7))
	end

	-- the arms: the one across from the kicking leg (o) and the one on its side (k)
	local sway = sin(t * 0.055) * 1.5
	local function arm(side)
		local mine = side == s
		return {
			flex = (mine and v.kf or v.of) + sway * side,
			abd = (mine and v.ka or v.oa) - side * lean * 22,
			twist = -40, bend = 24 + abs(lean) * 8, hand = 30,
		}
	end
	local p = rig.pose({ arm_l = arm(1), arm_r = arm(-1) })
	local r = p.root
	local L = v.L + lean * 0.02 -- (and his hips go that way with him)
	r.x, r.y = S.x + fx * v.A + lx * L, S.y + fy * v.A + ly * L
	r.yaw = math.deg(S.yaw) + v.twist + lean * 7
	r.pitch, r.roll = v.pitch, v.roll + lean * T.lean
	r.lift = -v.crouch + v.hop + 0.002 * sin(t * 0.07)

	-- The head. He watches a ball on its way to him (from straight ahead when it has just
	-- been served) and one he has kicked. A ball that has stopped at his feet is his: he
	-- looks up, level, and only down at it again as he goes to kick it.
	local a, l = ball_local(S, bx, by)
	local dz = bz - (data.NECK[3] - v.crouch)
	local function watching(at, struck)
		local up = (b.rest and not struck) and ease((at - b.rest - 6) / 18) or 0
		return ease((at - S.served) / 12) * (1 - up)
	end
	local see = watching(t, b.struck)
	local act = S.act
	if act then
		local hit = k and k.t or act.miss
		local down = ease((min(t, hit or t) - act.press) / 4) -- (his eyes go down to it from the press)
		if k then
			see = max(watching(k.t, false), down)
			see = see + (1 - see) * ease((t - k.t) / 4) -- (and then after it)
		elseif act.miss then
			see = max(see, down * (1 - ease((t - act.miss) / 10)))
		else
			see = max(see, down)
		end
	end
	local turn = clamp(math.deg(atan2(l, max(0.05, a))), -70, 70) * see
	local nod = clamp(-math.deg(atan2(dz, sqrt(a * a + l * l) + 0.12)) * 0.85, -30, 40) * see
	p.head.turn, p.head.nod, p.head.tilt = turn - v.twist - lean * 7, nod - v.pitch * 0.6, -lean * 8

	-- the feet, on the ground or where the kick has them; the hips as low as the standing leg needs
	local feet = {
		[s] = { v.foot[1], v.foot[2], v.foot[3], v.toe, v.turn },
		[-s] = { v.sa, -s * T.stance, T.ankle_z + v.sz + v.hop * 0.8, 0, 0 },
	}
	local B = rig.bones(p)
	for _, side in ipairs({ 1, -1 }) do
		local f = feet[side]
		f.x, f.y = S.x + fx * f[1] + lx * f[2], S.y + fy * f[1] + ly * f[2]
		if side ~= s or not S.act then
			local hip = B[side == 1 and 9 or 10]
			local flat = (f.x - hip.x) ^ 2 + (f.y - hip.y) ^ 2
			local over = (hip.z - f[3]) - sqrt(max(0, LEG * LEG - flat))
			if over > 0 then
				r.lift = r.lift - min(over, 0.1)
				B = rig.bones(p)
			end
		end
	end
	local short = 0 -- (legs that could not get all the way to their foot: counted for the tests)
	for _, side in ipairs({ 1, -1 }) do
		local f = feet[side]
		if not rig.reach(p, side == 1 and "leg_l" or "leg_r", f.x, f.y, f[3], f[4], f[5]) then
			short = short + 1
		end
	end
	return p, short
end

--- A few words on the latest kick, for the viewer's name bar
function M.label(S)
	local k = S.last
	if not k then
		return S.punt and "hold: punt" or "hold: shot"
	end
	if k.style == "miss" then
		return "miss"
	end
	local text = (k.volley and "volley " or "") .. k.style
	local curl = S.ball.struck and floor(abs(S.ball.at_curl) / S.c.curl_max * 100 + 0.5) or 0
	if curl > 0 then
		text = ("%s  curl %d%%"):format(text, curl)
	end
	return text
end

--- A pad that plays by itself, for pictures and tests: demo(name, curl) gives a function
-- of the session that says what the pad is doing this tick.
--   pass, shot (a full hold), volley (a hold timed to meet a dropping ball), miss
function M.demo(name, curl)
	local at = 24 -- the tick the button goes down
	return function(S)
		local pad = { kick = false, side = 0 }
		if name == "pass" then
			pad.kick = S.tick >= at and S.tick < at + 3
		elseif name == "volley" then
			-- down from when a full hold would strike it off the ground and in his zone
			if not S.demo_at and not S.ball.struck then
				local b, n = S.ball, S.c.hold_ticks - 1
				local t = n * S.c.dt
				local a, l = ball_local(S, b.x + b.vx * t, b.y + b.vy * t)
				local z = b.z + b.vz * t - 0.5 * S.c.gravity * t * t
				if z > R + 0.06 and in_zone(S.c, a, l, z) and a < 0.62 then
					S.demo_at = S.tick
				end
			end
			pad.kick = S.demo_at ~= nil and S.tick < S.demo_at + S.c.hold_ticks + 2
		else
			pad.kick = S.tick >= at and S.tick < at + S.c.hold_ticks + 2
		end
		if S.ball.struck then
			pad.side = curl or 0
		end
		return pad
	end
end

return M
