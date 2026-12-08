-- Keepie-uppies: the footballer keeping a ball up, foot to foot.
--
-- Plain Lua, no engine calls, and the same every time for the same seed (its own random
-- numbers), so test/keepy_spec.lua can run minutes of it under luajit.
--
-- How it works. The ball is a real ball: it flies under gravity, bounces and rolls. He is
-- not physical; he is a planner with a body.
--   * Every touch is decided when the one before it is made: which foot, when and where
--     the ball will come down to foot height. The ball is sent there, with an error: a
--     small one most times, now and then a loose one he has to shuffle for, a high one he
--     waits under, and once in a while one he cannot get to.
--   * The hips glide to where that touch needs them, weight over the standing leg. The
--     feet are placed on the ground and the legs bent to reach them (doll/rig.lua reach),
--     so the standing foot never slides; a foot left behind takes a small step.
--   * The kicking foot leaves the ground a moment before, drops back, comes up through
--     the ball exactly when it arrives, follows through and comes down where it should
--     now stand.
--   * The head watches the ball, the knees dip before a touch, the trunk leans away from
--     the lifted leg and the arms swing against it.
--   * Now and then a touch sends it up to be met higher: on a knee (he leans back, out of
--     its way, and the knee comes up under it) or on his head (he gets under it, dips, and comes up through it,
--     off the ground for a moment, his head tipped back). Sometimes a few of those
--     running, knee to knee or header after header, then back down to a foot.
--   * A ball that gets away drops and rolls. He slumps, walks to it and flicks it up again.
--
-- M.new(seed) makes a session; M.update(S, dt) moves it on; M.pose(S) is his pose for
-- doll/rig.lua (to be shown with ground = false: the feet are already on the ground);
-- S.ball has x, y, z and its turn q (x, y, z, w). S.count is the touches of this spell,
-- S.best the most so far; S.headers and S.kneed how many of all his touches were with
-- his head and with a knee.
local rig = require("doll.rig")
local data = require("doll.rig_data")

local M = {}

local sin, cos, sqrt, exp, abs, atan2, pi = math.sin, math.cos, math.sqrt, math.exp, math.abs, math.atan2, math.pi

M.tune = {
	gravity = 8.5,
	ankle_z = 0.10,       -- the ankle's height when the boot is flat on the ground
	stance = 0.095,       -- each foot this far to its side of the hips' middle
	kick_fwd = 0.27,      -- the ball is met this far in front of the hips (clear of his head on its way up)
	kick_z = 0.19,        -- the ankle's height when it meets the ball
	instep = 0.085,       -- from the ankle forward to where the ball sits on the boot
	lean_away = 0.03,     -- the hips move this far towards the standing leg
	lift_s = 0.24,        -- the foot leaves the ground this long before the touch
	land_s = 0.22,        -- and is down again this long after
	apex = { 0.30, 0.50 }, -- how high above the foot a touch sends the ball
	high = { 0.80, 1.05, chance = 0.14 },
	aim = 0.03,           -- a good touch lands this near where he wants it (metres, typical)
	loose = { 0.11, chance = 0.14 },
	away = { 0.50, 0.75, chance = 0.045 }, -- a touch that gets away from him
	same_foot = 0.2,      -- the chance the next touch is the same foot again
	head = {
		chance = 0.10,      -- the chance a touch sends it up to be headed
		again = 0.55,       -- and that a header is followed by another
		most = 4,           -- but no more than this many running
		rise = { 0.20, 0.64 }, -- how far over his head it goes: a cushioned one, or one sent well up
		dip = { 0.025, 0.055 }, -- his knees bend this much before he comes up to it
		hop = { 0.0, 0.06 }, -- and he meets it this far above where he stands tall (the more, the more the dip)
	},
	knee = {
		chance = 0.15,      -- the chance a touch sends it to a knee
		again = 0.6,        -- and that a knee is followed by a knee
		most = 5,
		rise = { 0.16, 0.30 }, -- how far over the knee it goes
		lean = 11,          -- he leans back this far (degrees), so that it goes up past his face and not through it
		lift_s = 0.2,       -- the foot leaves the ground this long before, and is down this long after
		land_s = 0.17,
	},
	reach = { 0.10, 0.45 }, -- he gets to a ball this far away plus this far a second
	spring = 60,          -- how hard the hips are pulled to where they should be
	bounce = 0.55,
	roll_drag = 1.1,
	slump_s = 0.9,
}

local R = data.ball.radius
local HIP_X, HIP_Z = data.HIP[1], data.HIP[3]
local LEG = (data.THIGH + data.SHIN) * 0.985

-- the top of a piece of him in pose p: its highest point, however it is turned (x, y, z).
-- i is the piece's place in rig.BONES: 2 his head, 9 and 10 his left and right thighs.
function M.top(p, i)
	local t, pts = rig.transforms(p, false)[i], data.probes[data.BONES[i]]
	local m, hx, hy, hz = t.m, 0, 0, -math.huge
	for j = 1, #pts do
		local q = pts[j]
		local x, y, z = rig.mulv(m, q[1], q[2], q[3])
		if z + t.z > hz then
			hx, hy, hz = x + t.x, y + t.y, z + t.z
		end
	end
	return hx, hy, hz
end

-- Where a ball sits on a knee: on the knee itself and the hem of his shorts behind it (his
-- thigh is as thick as it is long, so further up would be in his lap). This is the ball's
-- middle as he stands, for his left leg; it goes round with the thigh.
local ON_KNEE = { 0.106, -0.15, 0.211 }

--- The middle of a ball sitting on the knee of leg s (1 left, -1 right) in pose p
function M.on_knee(p, s)
	local t = rig.transforms(p, false)[s == 1 and 9 or 10]
	local x, y, z = rig.mulv(t.m, ON_KNEE[1] * s, ON_KNEE[2], ON_KNEE[3])
	return x + t.x, y + t.y, z + t.z
end

-- Where the top of his head is as he stands to head a ball, looking up at it: how high,
-- and how far in front of his hips. And where a ball sits on a knee brought up under it
-- as he leans back out of its way (his left: the right is its mirror), with where the
-- ankle then hangs from there.
local HEAD_Z, HEAD_FWD
local KNEE = {}
do
	local p = rig.pose({})
	p.root.pitch, p.root.lift, p.head.nod = -7, -0.014, -34
	local _, y, z = M.top(p, 2)
	HEAD_Z, HEAD_FWD = z, -y
	p = rig.pose({})
	p.root.pitch, p.root.lift = -2 - M.tune.knee.lean, -0.02
	local hip = rig.bones(p)[9]
	local ax, ay, az = hip.x, hip.y - 0.15, hip.z - 0.14 -- (the thigh level, the shin hanging from the knee)
	rig.reach(p, "leg_l", ax, ay, az, 24)
	local x
	x, y, z = M.on_knee(p, 1)
	KNEE.fwd, KNEE.side, KNEE.z = -y, x, z -- the ball's middle from the hips' middle, and its height
	KNEE.ankle = { y - ay, ax - x, az - z } -- the ankle from there: forward, to his left, up
end
M.spots = { head_z = HEAD_Z, head_fwd = HEAD_FWD, knee = KNEE } -- (for the tests)

local function clamp(v, lo, hi)
	return v < lo and lo or (v > hi and hi or v)
end

-- a bump: 0 away from 0, 1 at 0, width w
local function bump(x, w)
	return exp(-(x / w) * (x / w))
end

-- random numbers of the session's own: 0 to 1, and one near 0 (about -1 to 1, mostly small)
local function rnd(S)
	S.seed = (S.seed * 1103515245 + 12345) % 2147483648
	return S.seed / 2147483648
end

local function spread(S)
	return (rnd(S) + rnd(S) + rnd(S) - 1.5) / 0.75
end

local function between(S, t)
	return t[1] + (t[2] - t[1]) * rnd(S)
end

-- his front and his left on the ground, for a yaw in radians
local function axes(yaw)
	local s, c = sin(yaw), cos(yaw)
	return s, -c, c, s
end

local function ideal(S, s)
	local _, _, lx, ly = axes(S.yaw)
	return S.x + lx * s * M.tune.stance, S.y + ly * s * M.tune.stance
end

function M.new(seed)
	local S = {
		seed = (seed or 1) % 2147483648, t = 0,
		x = 0, y = 0, vx = 0, vy = 0, yaw = 0, crouch = 0.014,
		feet = {}, kick = nil, next = nil, foot = -1, mode = "loose", slump_until = 0, slump = 0,
		count = 0, best = 0, touches = 0, drops = 0, heads = 0, knees = 0, headers = 0, kneed = 0,
		head = { nod = 0, turn = 0 }, swing = 0, swing_side = 1, high = 0, lean = 0,
		ball = { x = 0, y = -0.34, z = R, vx = 0, vy = 0, vz = 0, flying = false, q = { 0, 0, 0, 1 }, wx = 0, wy = 0, wz = 0 },
	}
	for _, s in ipairs({ 1, -1 }) do
		local x, y = ideal(S, s)
		S.feet[s] = { x = x, y = y, z = M.tune.ankle_z, step = nil }
	end
	return S
end

-- ------------------------------------------------------------------ the ball
local function launch(S, vx, vy, vz)
	local b = S.ball
	b.flying = true
	b.x0, b.y0, b.z0, b.t0 = b.x, b.y, b.z, S.t
	b.vx, b.vy, b.vz0 = vx, vy, vz
end

local function ball_update(S, dt)
	local b, g = S.ball, M.tune.gravity
	if b.flying then
		local t = S.t - b.t0
		b.x, b.y = b.x0 + b.vx * t, b.y0 + b.vy * t
		b.z = b.z0 + b.vz0 * t - 0.5 * g * t * t
		b.vz = b.vz0 - g * t
		if b.z < R and b.vz < 0 then -- the ground
			b.z = R
			if S.mode ~= "loose" then
				S.mode, S.next = "loose", nil
				S.slump_until = S.t + M.tune.slump_s
				S.drops = S.drops + 1
				S.count = 0
			end
			local up = -b.vz * M.tune.bounce
			b.vx, b.vy = b.vx * 0.72, b.vy * 0.72
			if up > 0.5 then
				launch(S, b.vx, b.vy, up)
			else
				b.flying, b.vz = false, 0
			end
			b.wx, b.wy, b.wz = -b.vy / R, b.vx / R, 0 -- it rolls the way it goes
		end
	else
		local v = sqrt(b.vx * b.vx + b.vy * b.vy)
		if v > 0 then
			local k = math.max(0, v - M.tune.roll_drag * dt) / v
			b.vx, b.vy = b.vx * k, b.vy * k
			b.x, b.y = b.x + b.vx * dt, b.y + b.vy * dt
			b.wx, b.wy, b.wz = -b.vy / R, b.vx / R, 0
		end
	end
	-- its turn
	local w = sqrt(b.wx * b.wx + b.wy * b.wy + b.wz * b.wz)
	if w > 1e-6 then
		local h = w * dt / 2
		local s = sin(h) / w
		local ax, ay, az, aw = b.wx * s, b.wy * s, b.wz * s, cos(h)
		local q = b.q
		local x, y, z, qw = q[1], q[2], q[3], q[4]
		q[1] = aw * x + ax * qw + ay * z - az * y
		q[2] = aw * y - ax * z + ay * qw + az * x
		q[3] = aw * z + ax * y - ay * x + az * qw
		q[4] = aw * qw - ax * x - ay * y - az * z
		local n = sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
		q[1], q[2], q[3], q[4] = q[1] / n, q[2] / n, q[3] / n, q[4] / n
	end
end

-- --------------------------------------------------------------- the touches
-- where his hips should be for a touch k
local function hips_for(S, k)
	local T = M.tune
	local fx, fy, lx, ly = axes(S.yaw)
	if k.head then -- (straight under it)
		return k.bx - fx * HEAD_FWD, k.by - fy * HEAD_FWD
	elseif k.knee then
		return k.bx - fx * KNEE.fwd - lx * k.s * KNEE.side, k.by - fy * KNEE.fwd - ly * k.s * KNEE.side
	end
	local fwd = k.flick and 0.29 or T.kick_fwd
	local side = k.s * (HIP_X + T.lean_away)
	return k.bx - fx * fwd - lx * side, k.by - fy * fwd - ly * side
end

-- the touch: the ball leaves the boot, and where it will come down is the next touch
local function strike(S, k)
	local T, b, g = M.tune, S.ball, M.tune.gravity
	k.struck = true
	b.x, b.y, b.z = k.bx, k.by, k.bz
	S.touches = S.touches + 1
	S.count = k.flick and 0 or S.count + 1
	S.best = math.max(S.best, S.count)
	S.mode = "juggle"
	if S.on_touch then
		S.on_touch(S, k)
	end
	local from = k.head and S.foot or k.s
	local s2 = rnd(S) < T.same_foot and from or -from
	-- What next? A foot, mostly. A knee or his head now and then, and from one of those the
	-- same again a few times running.
	local with, r = "foot", rnd(S)
	if k.head then
		S.heads, S.knees, S.headers = S.heads + 1, 0, S.headers + 1
		with = (S.heads < T.head.most and r < T.head.again) and "head" or (r > 0.85 and "knee" or "foot")
	elseif k.knee then
		S.knees, S.heads, S.kneed = S.knees + 1, 0, S.kneed + 1
		with = (S.knees < T.knee.most and r < T.knee.again) and "knee" or "foot" -- (not his head: it would go up through his face)
	else
		S.heads, S.knees = 0, 0
		if not k.flick and S.count >= 2 then
			with = r < T.head.chance and "head" or (r < T.head.chance + T.knee.chance and "knee" or "foot")
		end
	end
	-- how high it goes, and when it is back down to where it will be met
	local zc, rise = T.kick_z + R, nil
	local hop
	if with == "head" then
		hop = rnd(S)
		zc, rise = HEAD_Z + T.head.hop[1] + (T.head.hop[2] - T.head.hop[1]) * hop + R, between(S, T.head.rise)
	elseif with == "knee" then
		zc, rise = KNEE.z, between(S, T.knee.rise)
	elseif k.head or k.knee then
		rise = between(S, T.head.rise) * 0.6
	else
		rise = rnd(S) < T.high.chance and between(S, T.high) or between(S, T.apex)
	end
	local peak = math.max(b.z, zc) + rise
	local vz = sqrt(2 * g * (peak - b.z))
	local time = (vz + sqrt(2 * g * (peak - zc))) / g
	-- he aims at where that foot would like it (or that knee, or his head), from where he is now
	local fx, fy, lx, ly = axes(S.yaw)
	local tx = S.x + fx * T.kick_fwd + lx * s2 * (HIP_X + T.lean_away)
	local ty = S.y + fy * T.kick_fwd + ly * s2 * (HIP_X + T.lean_away)
	if with == "head" then
		tx, ty = S.x + fx * HEAD_FWD, S.y + fy * HEAD_FWD
	elseif with == "knee" then
		tx, ty = S.x + fx * KNEE.fwd + lx * s2 * KNEE.side, S.y + fy * KNEE.fwd + ly * s2 * KNEE.side
	end
	local chance, err, ang = rnd(S), T.aim, rnd(S) * 2 * pi
	if chance < T.away.chance and S.count > 2 then
		err = between(S, T.away)
		ang = atan2(fy, fx) + spread(S) * 0.9 -- (mostly out in front of him)
	elseif chance < T.away.chance + T.loose.chance then
		err = T.loose[1] * (0.7 + 0.6 * rnd(S))
	else
		err = err * abs(spread(S)) * 1.6
	end
	tx, ty = tx + cos(ang) * err, ty + sin(ang) * err
	launch(S, (tx - b.x) / time, (ty - b.y) / time, vz)
	-- backspin (a boot's: a head or a thigh gives it little), and a little of whatever the touch gave it
	local spin = (k.head or k.knee) and 2 or 7
	b.wx, b.wy, b.wz = -lx * spin + spread(S) * 2, -ly * spin + spread(S) * 2, spread(S) * 2
	-- can he get there? (if not, there is no next touch and the ball drops)
	local n = { s = with == "head" and 0 or s2, head = with == "head", knee = with == "knee", tc = S.t + time, bx = tx, by = ty, bz = zc }
	if hop then
		n.dip = T.head.dip[1] + (T.head.dip[2] - T.head.dip[1]) * hop
	end
	local hx, hy = hips_for(S, n)
	local far = sqrt((hx - S.x) ^ 2 + (hy - S.y) ^ 2)
	if far <= T.reach[1] + T.reach[2] * time then
		n.t0, n.t1 = n.tc - (n.knee and T.knee.lift_s or T.lift_s), n.tc + (n.knee and T.knee.land_s or T.land_s)
		S.next = n
	else
		S.next = nil
	end
	S.foot = s2
end

-- the ankle of the kicking foot at time t of touch k
local function kick_path(S, k, t)
	local T = M.tune
	local fx, fy, lx, ly = axes(S.yaw)
	-- the ankle when the boot meets the ball
	local cx, cy, cz
	if k.knee then -- the thigh comes up level under it, and the ankle hangs below the knee
		local a = KNEE.ankle
		cx, cy, cz = k.bx + fx * a[1] + lx * k.s * a[2], k.by + fy * a[1] + ly * k.s * a[2], k.bz + a[3]
	elseif k.flick then -- the toe goes under a ball on the ground
		cx, cy, cz = k.bx - fx * (R + 0.045), k.by - fy * (R + 0.045), T.ankle_z + 0.012
	else
		cx, cy, cz = k.bx - fx * T.instep, k.by - fy * T.instep, k.bz - R
	end
	if t <= k.tc then
		local u = clamp((t - k.t0) / (k.tc - k.t0), 0, 1)
		u = u * u * (3 - 2 * u)
		u = u * (0.55 + 0.45 * u) -- (slow away from the ground, quick into the ball)
		-- back and low first, then up through the ball
		local back, low = k.flick and 0.10 or 0.07, k.flick and 0.0 or 0.085
		if k.knee then
			back, low = 0.05, 0.11
		end
		local mx, my, mz = cx - fx * back, cy - fy * back, math.max(T.ankle_z + 0.02, cz - low)
		local a, b, c = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
		return a * k.from.x + b * mx + c * cx, a * k.from.y + b * my + c * cy, a * k.from.z + b * mz + c * cz
	end
	local u = clamp((t - k.tc) / (k.t1 - k.tc), 0, 1)
	u = 1 - (1 - u) * (1 - u)
	local ex, ey = ideal(S, k.s)
	local up, on = k.flick and 0.07 or 0.05, k.flick and 0.07 or 0.025
	if k.knee then
		up, on = 0.02, 0
	end
	local mx, my, mz = cx + fx * on, cy + fy * on, cz + up
	local a, b, c = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
	return a * cx + b * mx + c * ex, a * cy + b * my + c * ey, a * cz + b * mz + c * T.ankle_z
end

-- ------------------------------------------------------------------ the body
local function body_update(S, dt)
	local T, b = M.tune, S.ball
	-- the next touch takes over when its foot should leave the ground
	if S.next and not S.kick and S.t >= S.next.t0 then
		S.kick, S.next = S.next, nil
		if not S.kick.head then
			local f = S.feet[S.kick.s]
			S.kick.from = { x = f.x, y = f.y, z = f.z }
			f.step = nil
		end
	end
	local k = S.kick
	if k and not k.struck and S.t >= k.tc then
		strike(S, k)
	end
	if k and k.head and S.t >= k.t1 then -- (a header is over: no foot to wait for)
		S.kick, k = nil, nil
	end
	local pending = (k and not k.struck) and k or S.next

	-- which way he faces: towards the ball, slowly while he has it, quicker when it is loose
	-- (not square on: the ball in front of the foot that will play it, or he would circle it)
	local dx, dy = b.x - S.x, b.y - S.y
	if pending and not pending.flick then
		dx, dy = pending.bx - S.x, pending.by - S.y
	end
	local away = sqrt(dx * dx + dy * dy)
	if away > 0.16 and S.t >= S.slump_until and not (k and k.flick) then
		local side = (pending and pending.s or S.foot) * (HIP_X + T.lean_away)
		local want = atan2(dx, -dy) - math.asin(clamp(side / away, -1, 1))
		local d = (want - S.yaw + pi) % (2 * pi) - pi
		local rate = S.mode == "loose" and 4 or 0.9
		if abs(d) > (S.mode == "loose" and 0.03 or 0.12) then
			S.yaw = S.yaw + clamp(d, -rate * dt, rate * dt)
			S.yaw = (S.yaw + pi) % (2 * pi) - pi
		end
	end
	local fx, fy, lx, ly = axes(S.yaw)

	-- where the hips should be
	local hx, hy = S.x, S.y
	if pending then
		hx, hy = hips_for(S, pending)
	elseif S.mode == "loose" and S.t >= S.slump_until then
		hx, hy = hips_for(S, { s = S.foot, bx = b.x, by = b.y, flick = true })
		-- the ball has stopped and he is over it: flick it up
		local still = not b.flying and b.vx * b.vx + b.vy * b.vy < 0.0009
		local there = (hx - S.x) ^ 2 + (hy - S.y) ^ 2 < 0.0009 and S.vx * S.vx + S.vy * S.vy < 0.004
		if still and there and not S.kick and not S.feet[1].step and not S.feet[-1].step then
			local tc = S.t + 0.42
			S.next = { s = S.foot, flick = true, tc = tc, t0 = tc - 0.22, t1 = tc + 0.24, bx = b.x, by = b.y, bz = b.z }
		end
	elseif S.mode == "juggle" then -- a ball he cannot reach: he goes after it anyway
		hx, hy = b.x - fx * 0.3, b.y - fy * 0.3
	end
	local ax = T.spring * (hx - S.x) - 2 * sqrt(T.spring) * S.vx
	local ay = T.spring * (hy - S.y) - 2 * sqrt(T.spring) * S.vy
	S.vx, S.vy = S.vx + ax * dt, S.vy + ay * dt
	local v = sqrt(S.vx * S.vx + S.vy * S.vy)
	if v > 1.0 then
		S.vx, S.vy = S.vx / v, S.vy / v
	end
	S.x, S.y = S.x + S.vx * dt, S.y + S.vy * dt

	-- the feet
	for _, s in ipairs({ 1, -1 }) do
		local f = S.feet[s]
		if k and k.s == s then
			f.x, f.y, f.z = kick_path(S, k, S.t)
			if S.t >= k.t1 then
				S.kick, k = nil, nil
				f.z = T.ankle_z
			end
		elseif f.step then
			local st = f.step
			local u = clamp((S.t - st.t0) / st.dur, 0, 1)
			local e = u * u * (3 - 2 * u)
			local ex, ey = ideal(S, s)
			ex, ey = ex + S.vx * 0.08, ey + S.vy * 0.08
			f.x, f.y = st.x + (ex - st.x) * e, st.y + (ey - st.y) * e
			f.z = T.ankle_z + 0.04 * sin(pi * u)
			if u >= 1 then
				f.step, f.z = nil, T.ankle_z
			end
		else
			-- a foot left behind steps, when the other is down and it is not about to kick
			local ex, ey = ideal(S, s)
			local off = sqrt((ex - f.x) ^ 2 + (ey - f.y) ^ 2)
			local other = S.feet[-s]
			local other_down = not other.step and not (k and k.s == -s)
			local soon = S.next and S.next.s == s and S.next.t0 - S.t < 0.2
			if off > 0.06 and other_down and not soon then
				f.step = { t0 = S.t, dur = 0.15, x = f.x, y = f.y }
			end
		end
	end

	-- how the touch shows in the body: 1 at the touch, 0 well before and after
	local swing, side = 0, S.swing_side
	if k then
		swing, side = bump(S.t - k.tc, 0.16), k.s
	end
	S.swing = S.swing + (swing - S.swing) * math.min(1, 18 * dt)
	S.swing_side = side
	-- the knees dip before a touch and straighten through it
	local dip = 0.014
	if pending then
		dip = dip + (pending.dip or 0.02) * bump(S.t - (pending.tc - 0.15), 0.11)
	end
	if S.t < S.slump_until then
		dip = dip + 0.012
	end
	S.crouch = S.crouch + (dip - S.crouch) * math.min(1, 16 * dt)
	S.slump = S.slump + ((S.t < S.slump_until and 1 or 0) - S.slump) * math.min(1, 7 * dt)

	-- he leans back while it is a knee's ball
	local back = ((k and k.knee) or (pending and pending.knee)) and 1 or 0
	S.lean = S.lean + (back - S.lean) * math.min(1, 7 * dt)

	-- how high the ball is over him: 0 at his knees, 1 well over his head (his arms go out to it)
	S.high = S.high + (clamp((b.z - 0.4) / 0.7, 0, 1) - S.high) * math.min(1, 8 * dt)

	-- the head watches the ball
	local nz = data.NECK[3] - S.crouch
	local bx, by, bz = b.x - S.x, b.y - S.y, b.z - nz
	local fwd, sideways = bx * fx + by * fy, bx * lx + by * ly
	local turn = clamp(math.deg(atan2(sideways, math.max(0.05, fwd))), -55, 55)
	local nod = clamp(-math.deg(atan2(bz, sqrt(fwd * fwd + sideways * sideways) + 0.12)) * 0.85, -38, 42)
	nod = nod + 14 * S.slump
	local h = math.min(1, 13 * dt)
	S.head.nod, S.head.turn = S.head.nod + (nod - S.head.nod) * h, S.head.turn + (turn - S.head.turn) * h
end

function M.update(S, dt)
	dt = clamp(dt, 0, 1 / 20)
	local steps = math.max(1, math.ceil(dt * 120 - 1e-9))
	for _ = 1, steps do
		S.t = S.t + dt / steps
		ball_update(S, dt / steps)
		body_update(S, dt / steps)
	end
end

--- His pose now, for doll/rig.lua (root x, y and lift are set: show it with ground = false)
function M.pose(S)
	local T = M.tune
	local w, s, slump = S.swing, S.swing_side, S.slump
	local sway = sin(S.t * 2.1) * 2
	local function arm(side)
		-- (the arm on the kicking side goes back, the other forward; for a header both go back a little)
		local mine = s == 0 and 0.5 or (side == s and 1 or -1)
		return { -- (out from his sides for balance; hanging when he has lost it)
			flex = (-4 - 26 * w * mine) * (1 - slump) + sway * side,
			abd = (46 + 16 * w + 8 * S.high) * (1 - slump) + 20 * slump,
			twist = -22 * (1 - slump) - 70 * slump,
			bend = (30 + 12 * w) * (1 - slump) + 9 * slump,
			hand = 30,
		}
	end
	local p = rig.pose({ arm_l = arm(1), arm_r = arm(-1) })
	local r = p.root
	r.x, r.y, r.yaw = S.x, S.y, math.deg(S.yaw)
	r.pitch = -2 - 5 * w * (1 - S.lean) + 7 * slump + S.head.nod * 0.08 * (1 - S.lean) - T.knee.lean * S.lean
	r.roll = -s * 4.5 * w
	p.head.nod, p.head.turn = S.head.nod - r.pitch * 0.5, S.head.turn
	-- the hips as low as the knees want, and lower if a foot on the ground is far off
	local crouch = S.crouch
	local _, _, lx, ly = axes(S.yaw)
	for _, side in ipairs({ 1, -1 }) do
		local f = S.feet[side]
		local dx, dy = f.x - (S.x + lx * side * HIP_X), f.y - (S.y + ly * side * HIP_X)
		local flat = dx * dx + dy * dy
		local up = sqrt(math.max(0, LEG * LEG - flat))
		crouch = math.max(crouch, HIP_Z - f.z - up)
	end
	r.lift = -crouch
	local k = S.kick
	local feet = {}
	for _, side in ipairs({ 1, -1 }) do
		local f = S.feet[side]
		local toe = 0
		if k and k.s == side then
			toe = (k.flick and 16 or (k.knee and 24 or -14)) * bump(S.t - k.tc, k.knee and 0.2 or 0.12)
		end
		feet[side] = { x = f.x, y = f.y, z = f.z, toe = toe }
	end
	local function legs(count, at)
		for _, side in ipairs({ 1, -1 }) do
			local f = (at and k.s == side) and at or feet[side]
			local z, toe = f.z, f.toe
			if not (k and k.s == side) then
				-- (a foot his hips have risen away from leaves the ground with them, toes last)
				local dx, dy = f.x - (r.x + lx * side * HIP_X), f.y - (r.y + ly * side * HIP_X)
				local gap = HIP_Z + r.lift - z - sqrt(math.max(0, LEG * LEG - dx * dx - dy * dy))
				if gap > 0 then
					z, toe = z + gap, toe + math.min(28, gap * 900)
				end
			end
			if not rig.reach(p, side == 1 and "leg_l" or "leg_r", f.x, f.y, z, toe) and count then
				S.strained = (S.strained or 0) + 1 -- (a foot he could not quite reach: counted for the tests)
			end
		end
	end
	-- A header: he comes up so that the top of his head is right under the ball as it gets
	-- there. A knee: the little that his hips are out by, with the leg as it will be at
	-- the touch (measured with the leg where it is now, he would bob up to the ball and
	-- down again either side of every touch).
	if k and (k.head or k.knee) then
		local near = bump(S.t - k.tc, 0.075)
		if k.knee then -- (in from when the foot leaves the ground, and out by when it is down again)
			near = S.t < k.tc and (S.t - k.t0) / (k.tc - k.t0) or 1 - (S.t - k.tc) / (k.t1 - k.tc)
			near = clamp(near, 0, 1)
			near = near * near * (3 - 2 * near)
		end
		if near > 0.003 then
			local x, y, z
			if k.head then
				legs(false)
				x, y, z = M.top(p, 2)
				z = z + R
			else
				local cx, cy, cz = kick_path(S, k, k.tc)
				legs(false, { x = cx, y = cy, z = cz, toe = 24 })
				x, y, z = M.on_knee(p, k.s)
			end
			local dx, dy, dz = (k.bx - x) * near, (k.by - y) * near, (k.bz - z) * near
			r.x, r.y, r.lift = r.x + dx, r.y + dy, r.lift + dz
			if k.knee then -- (the lifted leg goes with him)
				local f = feet[k.s]
				f.x, f.y, f.z = f.x + dx, f.y + dy, f.z + dz
			end
		end
	end
	legs(true)
	return p
end

return M
