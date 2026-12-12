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
-- And of its player.lua and dribble.lua (as the game ships them: dribble.sticky and
-- dribble.pivot both 1):
--   * (A spike, opts.any: the stick not snapped, and he faces and runs any way at all.
--     All else is as below, a way being any number from 1 to under 9; but the stick
--     bends a kicked ball by its angle off the line of that kick, whatever line it is.)
--   * The stick is snapped to 8 ways. Pushed, he faces that way and runs at his one pace,
--     both on that tick: no speeding up, no turning circle, no speed lost in a turn
--     (that game's rule, and kept here). Let go, he slows to a stop.
--   * A free ball within gather_radius of him, low enough, is his: it comes to the spot in
--     front of his feet in settle_ticks and stays there, going where he goes. (Not while
--     the button is down for a kick: that is this test's own, so a dropping ball can be
--     volleyed. The game only holds off while a swing is open.) Turning on
--     the run it is in front of him the new way at once; when he turns from standing
--     the ball stays where it lies and he steps round behind it.
--   * Running, he prods it on. This is that game's full dribble (dribble.sticky 0:
--     each touch knocks the ball push_distance further ahead and he catches it up),
--     not the pinned ball it ships with; and the touch is timed by his stride, not by
--     the grass, so that a boot is there to make it. Once a stride, as his right foot
--     comes through (M.tune.touch_at), the ball is knocked M.tune.push further ahead of
--     the carry spot and he has caught it up by the next. It is still his all the
--     while: nothing takes it and no turn loses it. Not while the button is down. When
--     the stick is let go the ball slows quicker than he does, and has stopped in
--     front of his feet when he has.
--   * The button locks the run: from the tick after the press until that kick has gone
--     he carries on as he was, so the kick leaves the way he was facing. After a power
--     kick he stops dead and watches it for watch_ticks.
--   * Aftertouch is the stick against the kick's own direction: square to it or on a
--     diagonal bends it that way, along it or straight back does nothing. A kick struck
--     on a diagonal can be given aftertouch.diagonal_kick_curl of the curl.
-- One number is not the game's: the ball is carried M.tune.carry in front of him. The
-- game's carry_distance, scaled, would put it inside his boots.
-- Balls are served to him one after another: rolled in or dropped in on the bounce, so
-- one can be struck early, on the volley, or gathered and run with. One he has kicked a
-- long way is given up and another served; a near one is left for him to fetch.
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
--   * He is drawn where the game has him and facing as it has him, always: nothing
--     about his place or his facing is smoothed. Only his pose eases: his legs take a
--     few ticks to get from standing into the run (M.tune.run_in), and he leans forward
--     a little as they do, and back as he slows.
--   * He has a foot he kicks with (S.foot: his right, or his left). His own ball he
--     kicks with it, prods on with it and stops with it; a loose ball that is on the
--     other side of him he kicks with the other. A left-footed kick is a right-footed
--     one seen in a mirror.
--   * The kicking leg comes across him: drawn back a little out to its own side, down
--     through the ball, and up across the front of him on the other.
--   * The stick let go with the ball at his feet: as he stops his kicking foot goes up
--     onto the ball, rests there, and comes back down (M.tune.trap_*). It rests on the
--     ball's shoulder, on the foot's own side, toes up: the ball is half the height of
--     his leg, and a foot put on the top of it folds the leg up and brings it across
--     him. Pushing the stick or pressing the button takes it off at once.
--   * Running is the run cycle, as far through its stride as the ground he has covered,
--     his hips kept nearly level (M.tune.bob) and his feet on the grass. A kick on
--     the run is the same kick laid over the run: the kicking leg leaves the cycle at the
--     press; for a hold the standing foot comes down for the strike, where the game
--     stops him; a pass is struck in stride and the leg goes back to the cycle.
-- The feet are placed and the legs bent to reach them (doll/rig.lua reach), as for the
-- keepie-uppies.
--
-- M.new(opts) makes a session; M.tick(S, pad) moves it on one tick (pad.kick = the button
-- is down; pad.mx, pad.my = the stick, up the pitch and to its left, each -1 to 1);
-- M.pose(S, part) is his pose and M.ball(S, part) the ball a part (0 to 1) of the way
-- through the latest tick. The pitch's "up" is the way he faces at the start: -y here,
-- with its left +x (M.stick turns a direction on the ground into the stick's).
-- A pad with pad.side instead (1 = left of the kick, -1 = right, 0) only bends the ball:
-- he stands where he is.
local rig = require("doll.rig")
local data = require("doll.rig_data")
local anim = require("doll.anim")
local poses = require("doll.poses")

local M = {}

local sin, cos, sqrt, abs, atan2, pi = math.sin, math.cos, math.sqrt, math.abs, math.atan2, math.pi
local min, max, floor = math.min, math.max, math.floor

-- football-game's own numbers (match/config/defaults.lua): its metres, its ticks
M.game = {
	ticks = 60,
	-- (match/view/config.lua, camera and sizes: how its pitch is put on the screen)
	view = { portrait_span_m = 26.0, landscape_span_m = 19.5, zoom_min_m = 7.5, zoom_max_m = 90, height_k = 0.75 },
	-- (its pitch: lengths along it are 0.75 of real football's, so its circles are ovals.
	-- line_width is not that game's 0.12 but the match's here, play/match.lua LINE: it is
	-- only drawn in kicking, and the grass has one kind of line)
	pitch = {
		length = 90.0, width = 68.0, line_width = 0.24, goal_width = 11.0, goal_depth = 0.9,
		penalty_area_depth = 12.375, penalty_area_width = 40.32, goal_area_depth = 4.125, goal_area_width = 18.32,
		penalty_spot = 8.25, penalty_arc_radius = 9.15, centre_circle_radius = 9.15, corner_arc_radius = 1.0, oval_along = 0.75,
	},
	kick = {
		hold_ticks = 10, swing_window_ticks = 10, watch_ticks = 24, cooldown_ticks = 14,
		reach = 1.85, reach_back = 0.55, max_contact_height = 0.8,
		pass_speed = 21.0, power_speed = 39.6, shooting_5 = 0.8333333333333333,
		punt_loft = 0.28, punt_lift = 0.8,
		shot_top = 2.7, shot_climb_ticks = 16, shot_jump = 0.5, shot_carry = 46.0, shot_carry_5 = 0.4,
	},
	aftertouch = { window_ticks = 8, curl_max = 64.5, curl_turn = 0.09, diagonal_kick_curl = 0.7, diagonal_factor = 1.0 },
	player = { top_speed = 14.605, pace_5 = 0.8695652173913043, decel = 63.5, stick_deadzone = 0.25 },
	dribble = { gather_radius = 1.35, gather_height = 0.65, settle_ticks = 6, carry_distance = 0.3 },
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
	-- The ball is carried this far in front of his middle, and served to there. (The game's
	-- dribble.carry_distance, scaled as the rest is, would be 0.11: inside his boots.)
	carry = 0.27,
	fetch = 4.0,         -- a ball he has kicked further than this from him is given up, and another served
	push = 0.14,         -- running, each touch knocks the ball this much further ahead of the carry spot before he catches it up (the game's dribble.push_distance, scaled, is 0.12). 0 = pinned to his feet
	touch_at = 0.66,     -- how far through the run cycle his right boot comes to the ball: that is when it is touched (his left: half a cycle on)
	-- running
	stride = 2.1,        -- the ground he covers in one turn of the run cycle (both steps): the game's 5.7 m, scaled. DOWN: quicker legs
	bob = 0.15,          -- 0 to 1, how much of the run cycle's rise and fall his hips keep. 0 = dead level
	curl_from = 15,      -- degrees. The stick not snapped (the spike): this near the line of the kick, ahead or back, it does not bend the ball. UP: a steadier thumb is not needed to hit it straight
	curl_full = 45,      -- degrees. And from this far off the line it bends it all it can; between, by how far round it is
	run_in = 0.3,        -- 0 to 1, the share of the way from standing to the run cycle (and back) his pose goes each tick. 1 = at once. His place is never eased, only his pose
	lean_go = 16,        -- degrees he would lean forward if his legs were a whole run behind his pace; in play about a third of it, setting off, and less back, slowing
	-- the stick let go with the ball at his feet: his foot onto it (times in ticks from the stick's letting go)
	trap_from = 5,       -- the foot leaves the ground
	trap_on = 13,        -- it is on the ball (he has stopped by 12)
	trap_hold = 12,      -- it stays this long
	trap_down = 10,      -- and is back on the ground this long after
	trap_side = 0.10,    -- the boot is this far to its own side of the ball's middle: on the ball's shoulder, so that the leg goes straight out in front of its hip and not across him
	trap_back = 0.16,    -- the ankle is this far behind the ball's middle
	trap_up = 0.185,     -- and this high: as low as rests the boot on the ball (the lower, the straighter his leg)
	trap_toe = -30,      -- the boot's tilt, degrees (- = toes up)
	-- how he stands
	ankle_z = 0.10,      -- the ankle's height when the boot is flat on the ground
	stance = 0.095,      -- each foot this far to its side of the hips' middle
	crouch = 0.012,
	-- how he sets up for a ball
	laces_back = 0.045,  -- the ankle is this far behind the ball's back when the laces meet it
	side_back = 0.04,    -- and this far when the side of the boot does
	hip_behind = 0.10,   -- the hips come to this far behind the ankle
	lunge = 0.16,        -- but no further forward than this
	side_share = 0.5,    -- how much of the way the kicking hip moves in behind the ball. DOWN: the leg comes further across him to it
	side_most = 0.09,
	cock = { -0.19, 0.04, 0.30 }, -- the ankle at the top of the back-swing: from the hip back, out, and its height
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

-- ------------------------------------------------------------------- the 8 ways
-- Way 1 is up the pitch, the way he faces at the start; then round to his left in
-- eighths of a turn (the game's trig.lua). Its yaw is what axes() takes.
local function way_yaw(d)
	return (d - 1) * pi / 4
end

local TAN_22 = math.tan(pi / 8)

-- trig.snap8: the stick (mx up the pitch, my to its left) as one of the 8 ways, 0 in the deadzone
local function snap8(mx, my, deadzone)
	if not (mx == mx and my == my) then
		return 0
	end
	local ax, ay = abs(mx), abs(my)
	if ax * ax + ay * ay <= deadzone * deadzone then
		return 0
	end
	if ay <= ax * TAN_22 then
		return mx > 0 and 1 or 5
	elseif ax <= ay * TAN_22 then
		return my > 0 and 3 or 7
	elseif mx > 0 then
		return my > 0 and 2 or 8
	end
	return my > 0 and 4 or 6
end

-- A SPIKE, not football-game's: the stick as any way at all. The same numbering, 1 up the
-- pitch and round to his left in eighths of a turn, with everything between (1 to under 9).
local function any_way(mx, my, deadzone)
	if not (mx == mx and my == my) or mx * mx + my * my <= deadzone * deadzone then
		return 0
	end
	return 1 + (atan2(my, mx) / (pi / 4)) % 8
end

-- trig.turn_signed: eighths of a turn from way a to way b, + to the left, 4 for straight back
local function turn_signed(a, b)
	local d = (b - a + 4) % 8 - 4
	return d == -4 and 4 or d
end

--- A direction on the ground (x, y, as the figure's own axes go) as the stick's mx, my
function M.stick(x, y)
	return -y, x
end

-- the run cycle's keys
local RUN = {}
for i, n in ipairs(poses.RUN) do
	RUN[i] = poses.POSES[n]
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
		run_speed = g.player.top_speed * g.player.pace_5 * k, run_decel = g.player.decel * k,
		deadzone = g.player.stick_deadzone,
		gather_radius = g.dribble.gather_radius * k, gather_height = g.dribble.gather_height * k,
		settle_ticks = g.dribble.settle_ticks,
		diagonal_curl = g.aftertouch.diagonal_kick_curl, diagonal_stick = g.aftertouch.diagonal_factor,
	}
end

-- ------------------------------------------------------------------------- the ball
-- (b.z is the height of its middle; the game's is of its underside)
local function new_ball()
	return { x = 0, y = 0, z = R, vx = 0, vy = 0, vz = 0, spin = 0, lift = 0,
		fly_n = 0, fly_h = 0, fly_up = 0, fly_jump = 0, fly_hang = 0,
		at_ticks = 0, at_curl = 0, at_before = 0, at_dir = 1, at_max = 0, px = 0, py = 0, pz = R,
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
-- A ball served to stop in front of his feet as he stands now: flown first on a scratch
-- ball from nowhere in particular, then started from where that says it must be to end
-- up there.
local function serve(S, kind)
	local c, T = S.c, M.tune
	local fx, fy, lx, ly = axes(S.yaw)
	S.serves = S.serves + 1
	local tx, ty = S.x + fx * T.carry, S.y + fy * T.carry
	S.own, S.settle = kind == "feet", 0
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

-- --------------------------------------------------------------------- his legs
local function turn_short(from, to)
	return (to - from + pi) % (2 * pi) - pi
end

-- The view's, stepped with the game's tick and kept in S so that a copy of S draws the
-- same; no rule reads it. How much of his pose is the run cycle (S.runs: 0 standing, 1
-- flat out) goes after his pace over a few ticks, and how far it is behind (S.lean) is
-- what he leans by. His place and his facing are the game's, and are not eased.
local function legs(S)
	local T = M.tune
	local want = ease(S.speed / (0.85 * S.c.run_speed))
	S.runs = S.runs + (want - S.runs) * T.run_in
	S.lean = S.lean + ((want - S.runs) - S.lean) * 0.35
end

-- where he is and how he faces: what the view measures a kick from
local function seen_from(S)
	return { x = S.x, y = S.y, yaw = S.yaw }
end

-- ------------------------------------------------------------------ the game's kick
-- the ball in his own axes: ahead of him, to his left, and its middle's height
-- (F: another place and facing to measure from, the view's; or nil for his own)
local function ball_local(S, x, y, F)
	F = F or S
	local fx, fy, lx, ly = axes(F.yaw)
	local rx, ry = x - F.x, y - F.y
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
	-- for the view: where it was and how it was moving, from where he is drawn (part way through a turn, it may be)
	local F = seen_from(S)
	local a, l = ball_local(S, b.x, b.y, F)
	local va, vl = ball_local(S, F.x + b.vx - S.vx, F.y + b.vy - S.vy, F)
	S.act_own = S.own -- (was it his ball)
	b.vx, b.vy, b.vz, b.spin, b.lift = fx * vh, fy * vh, vz, 0, lift
	b.at_ticks, b.at_curl, b.at_before = c.window, 0, 0
	-- (kick.aftertouch_limits: a kick struck on a diagonal can be given less curl)
	b.at_dir, b.at_max = S.dir, c.curl_max * (not S.any and S.dir % 2 == 0 and c.diagonal_curl or 1) -- (any way: no way is a diagonal)
	b.struck, b.rest = S.tick, nil
	S.busy = BUSY[kind]
	S.kicks = S.kicks + 1
	-- it is no longer his, and he cannot gather it again at once
	S.own, S.settle, S.cool = false, 0, c.cooldown_ticks
	local run = min(1, sqrt(S.vx * S.vx + S.vy * S.vy) / c.run_speed)
	if kind == "power" then -- (kick.strike: he stops dead and watches it)
		S.speed, S.vx, S.vy, S.watch = 0, 0, 0, c.watch_ticks
	end
	local act = S.act
	act.kind = kind
	act.kick = { t = S.tick, a = a, l = l, z = b.z, va = va, vl = vl, style = style, volley = volley, speed = speed,
		run = run, way = S.dir, own = S.act_own }
	act.done = S.tick + BUSY[kind]
	S.last = act.kick
	local e = emit(S, "kick")
	e.kind, e.style, e.volley, e.speed, e.x, e.y, e.z = kind, style, volley, speed, b.x, b.y, b.z
end

-- kick.lua curl: one tick of the stick on the ball he has struck. way is the stick's (0 =
-- let go); side, if it is given, says outright which side of the kick the stick is on.
local function aftertouch(S, way, side)
	local c, b = S.c, S.ball
	b.at_before = b.at_curl
	if not (b.at_ticks > 0) then
		return
	end
	if side == nil then
		-- the stick against the kick: square to it or on a diagonal bends it, along it or back does not
		local turn = way ~= 0 and turn_signed(b.at_dir, way) or 0
		side = (turn == 2 and 1) or (turn == -2 and -1) or 0
		if turn == 1 or turn == 3 then
			side = c.diagonal_stick
		elseif turn == -1 or turn == -3 then
			side = -c.diagonal_stick
		end
		if S.any and way ~= 0 then
			-- Any way: by the angle of the stick off the line of the kick, whatever way the
			-- kick went. Near the line (ahead or straight back) it does nothing, so that a
			-- thumb still pointing where he ran does not bend it; from there it bends more
			-- the further round it is, and fully from curl_full on.
			local off = sin(turn * pi / 4)
			local deg = math.deg(math.asin(min(1, abs(off))))
			local T = M.tune
			side = (off > 0 and 1 or -1) * max(0, min(1, (deg - T.curl_from) / (T.curl_full - T.curl_from)))
		end
	end
	if side ~= 0 then
		local sign = side > 0 and 1 or -1
		local room = b.at_max - sign * b.at_curl
		if room > 0 then
			local add = min(abs(side) * b.at_max / c.window, room) -- (a whole window of one side is the limit)
			b.at_curl = b.at_curl + sign * add
			b.spin = b.spin + sign * add -- + = left of the kick
			local k = sign * c.curl_turn * add / c.curl_max -- (and the line itself is turned, in step)
			local vx, vy = b.vx, b.vy
			b.vx, b.vy = vx - vy * k, vy + vx * k
		end
	end
	b.at_ticks = b.at_ticks - 1
end

-- which foot (1 his left, -1 his right): his own ball, the one he kicks with. A loose
-- ball: running, the one that is behind him and coming through; standing, his other
-- foot if the ball is in front of that one, and the one he kicks with if not.
local function foot(S)
	local b = S.ball
	if S.own then
		return S.foot
	end
	if S.speed > 0 then
		local phase = (S.dist / M.tune.stride) % 1
		return (phase >= 0.55 or phase < 0.05) and 1 or -1
	end
	local n = S.c.hold_ticks - 1
	local a, l = ball_local(S, b.x + b.vx * n * S.c.dt, b.y + b.vy * n * S.c.dt)
	if in_zone(S.c, a, l, R) and l * S.foot < -0.015 then
		return -S.foot
	end
	return S.foot
end


-- The view's, stepped with the game's tick and kept in S (as legs is): the stick let go
-- with the ball at his feet, his right foot goes onto it as he stops. S.trap says since
-- when (t), and since when it has been called off (off): by the stick, a kick, or the
-- ball's going. S.from: the ground he had covered when the stick was last pushed.
local function trap(S)
	local T, tr = M.tune, S.trap
	if tr then
		if not tr.off and (S.move_dir ~= 0 or not S.own or S.act) then
			tr.off = S.tick
		end
		if S.tick - (tr.off or (tr.t + T.trap_on + T.trap_hold + T.trap_down)) > 6 then
			S.trap = nil
		end
	end
	-- (a run of a stride or so to stop from: not a nudge of the stick)
	if S.move_dir ~= 0 and not S.moved then
		S.from = S.dist
	end
	if S.own and S.settle == 0 and S.move_dir == 0 and S.moved and not S.act and S.dist - S.from > 0.4 * T.stride then
		S.trap = { t = S.tick, s = S.foot }
	end
	S.moved = S.move_dir ~= 0
end

--- How many of this playground's metres one of football-game's is (the ball's size here
-- over its size there): its pitch and its camera's spans, times this, are this world's.
function M.scale()
	return R / M.game.ball.radius
end

function M.new(opts)
	opts = opts or {}
	local c = scaled()
	BUSY.pass, BUSY.power = c.cooldown_ticks, c.watch_ticks
	local S = {
		c = c, seed = (opts.seed or 1) % 2147483648, tick = 0,
		punt = opts.punt and true or false,
		foot = opts.foot == 1 and 1 or -1,
		any = opts.any and true or false, -- (the spike: the stick is not snapped to 8 ways) -- the foot he kicks with: 1 his left, -1 his right (may be set at any time)
		-- his run: the way he faces (1 to 8; yaw, the same in radians) and is running (0 = not),
		-- his speed, where he is, the ground he has covered
		dir = 1, yaw = 0, move_dir = 0, speed = 0, pspeed = 0, watch = 0,
		x = 0, y = 0, vx = 0, vy = 0, dist = 0,
		-- the view's: how much of his pose is the run, and how far that is behind his pace (legs)
		runs = 0, lean = 0,
		-- and all that a tick ago, for drawing part way through a tick
		px = 0, py = 0, pvx = 0, pvy = 0, pyaw = 0, pdist = 0, pruns = 0, plean = 0,
		-- the ball at his feet: his or not, ticks left of its settling, ticks before he can gather one
		own = false, settle = 0, cool = 0,
		-- his touches on the run: how far the ball is ahead of the carry spot, and what it is
		-- doing: from L0 ahead at t0 (of the ground he has covered), knocked bump on
		lead = 0, t0 = 0, L0 = 0, bump = 0,
		-- the view's: was the stick pushed a tick ago, and the foot he puts on the ball as he stops (trap)
		moved = false, from = 0, trap = nil,
		down = false, hold = nil, spent = false, swing = nil, busy = 0, act = nil,
		kicks = 0, misses = 0, serves = 0, gathers = 0, last = nil, events = {},
	}
	serve(S, opts.serve or "feet")
	return S
end

-- ------------------------------------------------------------------ the game's run
-- player.move: one tick toward way (1 to 8; with S.any, anything from 1 to under 9), or slowing to a stop (0)
local function move(S, way)
	local c, T, b = S.c, M.tune, S.ball
	if S.watch > 0 then -- (standing on the spot, watching his shot: no step and no turn)
		S.watch = S.watch - 1
		way, S.speed = 0, 0
	end
	if way ~= 0 then
		if way ~= S.dir then
			-- an instant turn
			S.dir, S.yaw = way, way_yaw(way)
			local fx, fy = axes(S.yaw)
			if S.own and S.settle == 0 then
				if S.speed == 0 then
					-- dribble.pivot: from standing the ball stays where it lies and he steps round behind it
					S.x, S.y = b.x - fx * (T.carry + S.lead), b.y - fy * (T.carry + S.lead)
				else
					-- running, it is at the front of him at once (dribble.sticky)
					b.x, b.y = S.x + fx * (T.carry + S.lead), S.y + fy * (T.carry + S.lead)
				end
			end
		end
		if S.speed == 0 and S.runs < 0.05 then
			-- From standing he always sets off on the same foot: the one he kicks with is the
			-- first to come through, and to the ball if he has it. (S.dist is only ever his stride.)
			S.dist = (T.touch_at + (S.foot == 1 and 0.5 or 0) - 0.22) * T.stride
			S.pdist, S.t0, S.from = S.dist, S.dist, S.dist
		end
		S.move_dir, S.speed = way, c.run_speed -- one pace only, and at once
	else
		S.move_dir = 0
		S.speed = max(0, S.speed - c.run_decel * c.dt)
	end
	local fx, fy = axes(S.yaw)
	S.vx, S.vy = fx * S.speed, fy * S.speed
	S.x, S.y = S.x + S.vx * c.dt, S.y + S.vy * c.dt
	S.dist = S.dist + S.speed * c.dt
end

-- dribble.lua: a free ball near enough and low enough is his; his ball settles to the
-- spot in front of his feet. Standing it is kept there; running he prods it on (see the
-- top), and it is that far ahead of the spot.
local function dribble(S)
	local c, T, b = S.c, M.tune, S.ball
	if S.cool > 0 then
		S.cool = S.cool - 1
	end
	-- (Not while his foot is busy: a swing that is open, as in the game, and here a button
	-- that is down for a kick too, so that a ball dropping to him can be met on the volley.)
	if not S.own and S.cool == 0 and not S.swing and not (S.hold and not S.spent) and b.z - R <= c.gather_height then
		local dx, dy = b.x - S.x, b.y - S.y
		if dx * dx + dy * dy <= c.gather_radius * c.gather_radius then
			S.own, S.settle = true, c.settle_ticks
			b.fly_n, b.lift, b.spin, b.at_ticks = 0, 0, 0, 0
			b.struck, b.rest = nil, S.tick
			S.gathers = S.gathers + 1
			local e = emit(S, "gather")
			e.x, e.y, e.z = b.x, b.y, b.z
		end
	end
	if not S.own then
		S.lead, S.L0, S.bump = 0, 0, 0
		return false
	end
	local fx, fy = axes(S.yaw)
	local tx, ty = S.x + fx * T.carry, S.y + fy * T.carry
	if S.settle > 0 then
		S.lead, S.L0, S.bump, S.t0 = 0, 0, 0, S.dist
		-- each tick 1/n of what is left of the way, n the ticks left: there on the last, however he moves
		local n = S.settle
		b.vx, b.vy, b.vz = (tx - b.x) / (n * c.dt), (ty - b.y) / (n * c.dt), 0
		b.x, b.y, b.z = b.x + (tx - b.x) / n, b.y + (ty - b.y) / n, b.z + (R - b.z) / n
		S.settle = n - 1
	else
		local was = S.lead
		if S.move_dir ~= 0 then
			-- has his boot come to it in this tick's ground? (Not with a kick on its way.)
			local at = T.touch_at + (S.foot == 1 and 0.5 or 0)
			local now = (S.dist / T.stride - at) % 1
			if now < (S.pdist / T.stride - at) % 1 and S.dist > S.pdist and not (S.hold or S.swing or S.act) then
				S.t0, S.L0, S.bump = S.dist - now * T.stride, S.lead, T.push
				emit(S, "touch")
			end
			-- Knocked on and caught up within a stride: quickly away from him, slowly back.
			local u = clamp((S.dist - S.t0) / T.stride, 0, 1)
			S.lead = S.L0 * (1 - u) + S.bump * 6.75 * u * (1 - u) * (1 - u)
		else
			-- the stick let go: it slows quicker than he does, and stops where he does
			local k = S.pspeed > 0 and S.speed / S.pspeed or 0
			S.lead = S.lead * k * k
			S.t0, S.L0, S.bump = S.dist, S.lead, 0
		end
		local d = T.carry + S.lead
		b.x, b.y, b.z = S.x + fx * d, S.y + fy * d, R
		local dv = (S.lead - was) / c.dt
		b.vx, b.vy, b.vz = S.vx + fx * dv, S.vy + fy * dv, 0
	end
	return true
end

--- One tick of the game. pad.kick: the button is down. pad.mx, pad.my: the stick, up the
-- pitch and to its left. (Or pad.side and no stick: see the top.) S.events lists what
-- happened in it.
function M.tick(S, pad)
	local c, b = S.c, S.ball
	S.events = {}
	b.px, b.py, b.pz = b.x, b.y, b.z
	S.pspeed = S.speed
	S.px, S.py, S.pvx, S.pvy, S.pyaw, S.pdist = S.x, S.y, S.vx, S.vy, S.yaw, S.dist
	S.pruns, S.plean = S.runs, S.lean
	if S.act and S.act.done and S.tick >= S.act.done then
		S.act = nil
	end
	local way = pad.side == nil and (S.any and any_way or snap8)(pad.mx or 0, pad.my or 0, c.deadzone) or 0
	aftertouch(S, way, pad.side)
	-- The button locks the run (player.step): from the tick after the press until that
	-- press's kick has gone, or the button is let go, he carries on as he was.
	local down = pad.kick and true or false
	local pressed, let_go = down and not S.down, S.down and not down
	local run = way
	if down and not pressed and ((S.hold and not S.spent) or S.swing) then
		run = S.move_dir
	elseif let_go and S.hold and not S.spent then
		run = S.move_dir -- (the tick of the release: the pass leaves the way he was going)
	end
	move(S, run)
	legs(S)
	local carried = dribble(S) -- (his ball is in front of him, where he now is, before the kick looks for it)
	trap(S)
	-- the button
	if pressed and S.busy == 0 and not S.act then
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
	-- the swing: it strikes the moment the ball is in his kick zone (his own ball: anywhere in front of him)
	local w = S.swing
	if w then
		local a, l = ball_local(S, b.x, b.y)
		if in_zone(c, a, l, b.z) or (S.own and a >= 0) then
			strike(S, w.kind)
			S.swing = nil
		else
			w.ticks = w.ticks - 1
			if w.ticks <= 0 then
				S.swing = nil
				S.misses = S.misses + 1
				S.busy = MISS_SWING + BUSY[w.kind]
				local F = seen_from(S)
				a, l = ball_local(S, b.x, b.y, F)
				local va, vl = ball_local(S, F.x + b.vx - S.vx, F.y + b.vy - S.vy, F)
				S.act.miss, S.act.done = S.tick, S.tick + S.busy
				S.act.missed = { a = a, l = l, z = b.z, va = va, vl = vl, run = min(1, sqrt(S.vx * S.vx + S.vy * S.vy) / c.run_speed) } -- (where the ball was, for the view)
				S.last = { t = S.tick, style = "miss" }
				emit(S, "miss").kind = w.kind
			end
		end
	end
	if S.busy > 0 then
		S.busy = S.busy - 1
	end
	if not (carried and S.own) then
		ball_step(c, b) -- (a free ball, or the one he has just kicked)
	end
	ball_turn(c, b)
	S.tick = S.tick + 1
	if not b.rest and at_rest(b) then
		b.rest = S.tick -- (the tick it stopped)
	end
	-- The next ball. One he has kicked well away is given up once it has stopped or been
	-- gone a while; one lying near is left for him to fetch, for a time.
	if not S.own and not S.act and S.served_kind ~= "none" then
		local far = sqrt((b.x - S.x) ^ 2 + (b.y - S.y) ^ 2) > M.tune.fetch
		local lain = at_rest(b) and S.tick - b.rest or 0
		if b.struck then
			local since = S.tick - b.struck
			if (far and ((lain > 0 and since >= 70) or since >= 150)) or lain >= 480 then
				serve(S)
			end
		elseif lain >= 180 or (far and lain > 0) then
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
-- when. F's foot is the ankle then: ahead of the hips, across (- = over to the side of the
-- leg he stands on: the leg comes across him), and its height. Degrees; twist (+ = the trunk turned to the kicking side) and roll (- = leaning away
-- from the kicking leg) are for a left foot, and turned over for a right. o is the arm
-- across from the kicking leg, k the one on its side: f forward, a out to the side.
local LOOK = {
	pass = { reach = 3.5, hold = 4.5, down = 11, carry = 0.015, turn = 65,
		X = { pitch = 4, twist = -3, roll = -4, toe = 0, of = 22, oa = 44, kf = -20, ka = 34 },
		F = { pitch = 3, twist = -9, roll = -3, toe = 0, of = 26, oa = 36, kf = -22, ka = 38, foot = { 0.18, -0.05, 0.16 } } },
	shot = { reach = 5, hold = 7, down = 17.5, carry = 0.035, turn = 0,
		X = { pitch = 9, twist = -4, roll = -8, toe = 38, of = 30, oa = 62, kf = -32, ka = 44 },
		F = { pitch = 4, twist = -22, roll = -4, toe = 30, of = 44, oa = 40, kf = -40, ka = 56, foot = { 0.235, -0.10, 0.29 } } },
	punt = { reach = 5, hold = 7, down = 17.5, carry = 0.03, turn = 0,
		X = { pitch = -6, twist = -4, roll = -8, toe = 30, of = 26, oa = 66, kf = -30, ka = 48 },
		F = { pitch = -13, twist = -18, roll = -4, toe = 24, of = 36, oa = 52, kf = -38, ka = 60, foot = { 0.235, -0.09, 0.44 } } },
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
	local ta, tl = T.carry + (a - T.carry) * near, l * near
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

-- His foot on the ball as he stops (S.trap): everything it moves at time t, and how much
-- of the way onto the ball the foot is (0 to 1). a, l: the ball, ahead of him and to his left.
local function trapping(S, t, a, l)
	local T, tr = M.tune, S.trap
	local s = tr.s
	local x = t - tr.t
	local w = ease((x - T.trap_from) / (T.trap_on - T.trap_from)) * (1 - ease((x - T.trap_on - T.trap_hold) / T.trap_down))
	if tr.off then
		w = w * (1 - ease((t - tr.off) / 4))
	end
	local v = standing(s)
	-- up first and then over it, so that the boot goes over the ball and not through it
	local over, up = w * w, 1 - (1 - w) * (1 - w)
	v.foot = {
		(a - T.trap_back) * over,
		s * T.stance + (l + s * T.trap_side - s * T.stance) * over,
		T.ankle_z + (T.trap_up - T.ankle_z) * up + 0.03 * sin(pi * w),
	}
	v.toe = T.trap_toe * w
	v.L = -s * 0.03 * w -- (his hips over the foot he stands on)
	v.crouch = v.crouch + 0.012 * w
	v.pitch = v.pitch + 3 * w
	v.oa, v.ka = v.oa + 10 * w, v.ka + 6 * w
	return v, w
end

-- everything a kick moves, at time t (in ticks, not a whole number), as seen from F (where
-- and which way he is drawn). Also which foot, and how much of a foot-on-the-ball there is.
local function moves(S, t, bx, by, bz, bvx, bvy, F)
	local act, T, c = S.act, M.tune, S.c
	local tv, tw
	if S.trap and (not act or act.s == S.trap.s) then
		local a, l = ball_local(S, bx, by, F)
		tv, tw = trapping(S, t, a, l)
	end
	if not act then
		if tv then
			return tv, S.trap.s, tw
		end
		return standing(-1), -1, 0
	end
	if tv then
		-- a kick asked for with his foot on the ball: from there into the kick
		local kv, ks = M.kick_moves(S, t, bx, by, bz, bvx, bvy, F)
		local u = ease((t - act.press) / 4)
		return blend(tv, kv, u, u), ks, tw * (1 - u)
	end
	return M.kick_moves(S, t, bx, by, bz, bvx, bvy, F)
end

function M.kick_moves(S, t, bx, by, bz, bvx, bvy, F)
	local act, T, c = S.act, M.tune, S.c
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
	local a, l = ball_local(S, bx, by, F)
	local va, vl = ball_local(S, F.x + bvx - S.vx, F.y + bvy - S.vy, F)
	return (setup(S, s, t - act.press, a, l, bz, va, vl, cock, look_of(held, s).X)), s
end

--- The ball a part (0 to 1) of the way through the latest tick: x, y, z and its turn
function M.ball(S, part)
	local b = S.ball
	local u = clamp(part or 1, 0, 1)
	return b.px + (b.x - b.px) * u, b.py + (b.y - b.py) * u, b.pz + (b.z - b.pz) * u, u < 0.5 and b.pq or b.q
end

--- Where he is a part of the way through the latest tick, which way he faces (radians),
-- and how fast he is going: x, y, yaw, vx, vy. The game's own, between its last tick and
-- this one, and nothing else.
function M.place(S, part)
	local u = clamp(part or 1, 0, 1)
	return S.px + (S.x - S.px) * u, S.py + (S.y - S.py) * u, S.pyaw + turn_short(S.pyaw, S.yaw) * u,
		S.pvx + (S.vx - S.pvx) * u, S.pvy + (S.vy - S.pvy) * u
end

-- How much of his pose is the run cycle: 0 standing, 1 flat out (legs)
local function running(S, u)
	return S.pruns + (S.runs - S.pruns) * u
end

-- The run cycle's hips. Left to the cycle they rise and fall with every step, which at his
-- pace is a bounce. So: how high the cycle would have them, to stand on the grass, at
-- each point of its stride, and the lowest of those, which is the level they are kept at.
local GRASS = 0.005 -- his studs are this far into the grass, as they are when he stands
local RUN_UP, RUN_LOW = {}, math.huge
local RUN_N = 64
for i = 0, RUN_N - 1 do
	local q = anim.cycle(RUN, i / RUN_N)
	q.root.x, q.root.y, q.root.lift = 0, 0, 0
	RUN_UP[i] = -rig.lowest(rig.transforms(q, false)) - GRASS
	RUN_LOW = min(RUN_LOW, RUN_UP[i])
end
local function run_lift(phase)
	local x = phase * RUN_N
	local i = floor(x) % RUN_N
	local up = RUN_UP[i] + (RUN_UP[(i + 1) % RUN_N] - RUN_UP[i]) * (x - floor(x))
	return RUN_LOW + (up - RUN_LOW) * M.tune.bob
end

-- No boot under the grass: a leg whose boot would be is bent that much more, its foot
-- tilted as it was. (Not the leg a kick has, by as much as it has it: that boot is where
-- the ball is.)
-- (Every running man of a match is put through this every frame, so it makes nothing and
-- asks no more than it must: his legs' bones are written into FEET, and only his legs',
-- and the leg as it was into WAS; a boot is only asked whether it is under the grass
-- (rig.low_of's `below`); and the second time round, only a leg that was bent the first
-- is looked at: the other is as it was.)
local FEET, WAS = {}, {}
local function ground_feet(p, kicking, share)
	local look_l, look_r = true, true
	for _ = 1, 2 do -- (and again: raising the ankle does not raise the boot's lowest point by quite as much)
		local B = rig.bones(p, FEET, true)
		for i = 13, 14 do
			local part = i == 13 and "leg_l" or "leg_r"
			local bent = false
			if i == 13 and look_l or i == 14 and look_r then
				local under = (-GRASS - rig.low_of(B, i, -GRASS)) * (part == kicking and 1 - share or 1)
				if under > 1e-5 then
					bent = true
					local a, leg = B[i], p[part]
					for k, x in pairs(leg) do
						WAS[k] = x
					end
					rig.reach(p, part, a.x, a.y, a.z, 0, 0)
					local toe = WAS.ankle - leg.ankle
					rig.reach(p, part, a.x, a.y, a.z + under, toe, 0)
					local w = min(1, under / 0.006) -- (eased in: the two ways of bending a leg differ a little)
					for k, now in pairs(leg) do
						local x = WAS[k]
						leg[k] = x + ((now - x + 180) % 360 - 180) * w
					end
				end
			end
			if i == 13 then
				look_l = bent
			else
				look_r = bent
			end
		end
		if not (look_l or look_r) then
			break
		end
	end
end

-- (the match's footballers run the same way: play/match_pose.lua)
M.RUN, M.run_lift, M.ground_feet = RUN, run_lift, ground_feet

-- How much of him the kick has, against the run, at time t: his kicking leg, his standing
-- leg, the rest of him (each 0 = all the run's, 1 = all the kick's).
local function kick_share(S, t)
	local act, c = S.act, S.c
	if not act then
		return 0, 0, 0
	end
	local W = c.hold_ticks - 1
	local function pre(w, own) -- up to the strike, w ticks from the press
		local leg = ease(w / 3)
		-- (a hold with the ball at his feet: the standing foot comes down for the strike)
		local plant = own and ease((w - 2) / (W - 2)) or 0
		return leg, plant, max(0.4 * leg, plant)
	end
	local k = act.kick
	local hit = k and k.t or (act.miss and act.miss + MISS_SWING)
	if not hit or t < hit then
		return pre(t - act.press, S.own)
	end
	local tc = t - hit
	local leg, plant, body = pre(hit - act.press, k and k.own)
	if k and k.style ~= "pass" then
		-- (the game has stopped him: it is the standing kick from here)
		local all = ease(tc / 3)
		return leg + (1 - leg) * all, plant + (1 - plant) * all, body + (1 - body) * all
	end
	-- a pass in stride (or a swing at nothing): the leg through, then back to the run before he can kick again
	local out = 1 - ease((tc - (BUSY[act.kind] - 8)) / 7)
	local go = 1 - ease(tc / 4)
	return max(leg, ease(tc / 2)) * out, plant * go, (body + (0.5 - body) * ease(tc / 3)) * out
end

--- His pose a part (0 to 1) of the way through the latest tick, for doll/rig.lua (root x,
-- y and lift are set: show it with ground = false). Reads S and changes nothing. Also
-- returns how many of his legs could not quite reach where their foot should be.
function M.pose(S, part)
	local T, c, b = M.tune, S.c, S.ball
	local u = clamp(part or 1, 0, 1)
	local t = S.tick - 1 + u
	local bx, by, bz = M.ball(S, u)
	local F = {}
	F.x, F.y, F.yaw = M.place(S, u)
	local v, s, on_ball = moves(S, t, bx, by, bz, b.vx, b.vy, F)
	local fx, fy, lx, ly = axes(F.yaw)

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
	r.x, r.y = F.x + fx * v.A + lx * L, F.y + fy * v.A + ly * L
	r.yaw = math.deg(F.yaw) + v.twist + lean * 7
	r.pitch, r.roll = v.pitch, v.roll + lean * T.lean
	-- he leans forward as his legs get into the run, and back as he slows (less, the more of him a kick has)
	local leg_share, stand_share, body_share = kick_share(S, t)
	leg_share = max(leg_share, on_ball or 0) -- (the foot going onto the ball is not the run's)
	local free = 1 - body_share
	local lean_go = (S.plean + (S.lean - S.plean) * u) * T.lean_go * free
	r.pitch = r.pitch + lean_go
	r.lift = -v.crouch + v.hop + 0.002 * sin(t * 0.07)

	-- The head. He watches a ball on its way to him (from straight ahead when it has just
	-- been served) and one he has kicked. A ball that has stopped at his feet is his: he
	-- looks up, level, and only down at it again as he goes to kick it.
	local a, l = ball_local(S, bx, by, F)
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
	see = max(see, (on_ball or 0) * 0.85) -- (and down at it as his foot goes onto it)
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
		f.x, f.y = F.x + fx * f[1] + lx * f[2], F.y + fy * f[1] + ly * f[2]
		if side ~= s or not (S.act or (on_ball or 0) > 0) then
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

	-- Running: the run cycle, as far through its stride as the ground he has covered, with
	-- as much of the kick laid over each part of him as kick_share says.
	local g = running(S, u)
	if g > 0.002 then
		local phase = ((S.pdist + (S.dist - S.pdist) * u) / T.stride) % 1
		local run = anim.cycle(RUN, phase)
		local q = run.root
		q.x, q.y, q.yaw = F.x, F.y, math.deg(F.yaw) + q.yaw
		q.lift = run_lift(phase) -- (his hips kept level: ground_feet, below, sees to his boots)
		run.head.turn, run.head.nod, run.head.tilt = p.head.turn, p.head.nod + (v.pitch - q.pitch) * 0.6, p.head.tilt
		q.pitch = q.pitch + lean_go
		local leg, stand, body = leg_share, stand_share, body_share
		local kicking = s == 1 and "leg_l" or "leg_r"
		for part, tp in pairs(p) do
			local w = g * (1 - ((part == kicking and leg) or ((part == "leg_l" or part == "leg_r") and stand) or body))
			local tr = run[part]
			for k, x in pairs(tp) do
				local y = tr[k] or 0
				if part == "root" and k == "yaw" then
					tp[k] = x + ((y - x + 180) % 360 - 180) * w
				else
					tp[k] = x + (y - x) * w
				end
			end
		end
	end
	-- (the kicking boot is left to the kick up to the strike and just after: it is on the ball)
	local hit = act and (k and k.t or act.miss)
	ground_feet(p, (act or (on_ball or 0) > 0) and (s == 1 and "leg_l" or "leg_r"), leg_share * (hit and 1 - ease((t - hit - 1) / 3) or 1))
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
--   pass, shot (a full hold), volley (a hold timed to meet a dropping ball), miss:
--     standing, with curl the side of the kick the stick is then held to
--   run: up the pitch, a turn to the left, a pass in stride, on, and a shot on the run
--     bent with the stick
--   turns: round all 8 ways with the ball, standing between some
function M.demo(name, curl)
	local at = 24 -- the tick the button goes down
	if name == "run" or name == "turns" then
		local D = sqrt(0.5)
		local X = { 1, D, 0, -D, -1, -D, 0, D } -- the 8 ways as the stick
		local Y = { 0, D, 1, D, 0, -D, -1, -D }
		-- { from this tick, the stick's way (0 = let go), the button }
		local plan = name == "run" and {
			-- up the pitch and a stop, his foot on the ball; left, a pass in stride and after it; then
			-- up and left with it, a shot, bent
			{ 0, 0 }, { 20, 1 }, { 62, 0 }, { 110, 3 }, { 155, 3, true }, { 158, 3 }, { 285, 2 }, { 320, 2, true }, { 335, 4 },
			{ 355, 0 }, { 600, 0 }, -- (and he waits there for the next ball)
		} or {
			{ 0, 0 }, { 15, 3 }, { 16, 0 }, { 40, 5 }, { 41, 0 }, { 65, 7 }, { 66, 0 }, { 90, 1 }, { 120, 2 }, { 150, 3 },
			{ 180, 4 }, { 210, 5 }, { 240, 6 }, { 270, 7 }, { 300, 8 }, { 330, 1 }, { 360, 0 },
		}
		local last = plan[#plan][1]
		return function(S)
			local step = plan[1]
			for i = 1, #plan do
				if S.tick % (last + 60) >= plan[i][1] then
					step = plan[i]
				end
			end
			local d = step[2]
			return { kick = step[3] or false, mx = d ~= 0 and X[d] or 0, my = d ~= 0 and Y[d] or 0 }
		end
	end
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
