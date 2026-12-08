-- The footballer's skeleton: a pose in, where every rigid piece is out.
--
-- The same maths as models/player_sculta/rig.py (solve, bones), on the body plan in
-- doll/rig_data.lua. Plain Lua with no engine calls, so test/rig_spec.lua can run it
-- under luajit against rig.py's own numbers.
--
-- A pose is a table of joint angles in degrees:
--   root   pitch (+ leans forward, -90 on his back), roll, yaw, lift (metres off the ground),
--          and optionally x, y (where he stands)
--   head   nod (+ chin down), turn (+ to his left), tilt
--   arm_l, arm_r   flex (+ forward), abd (+ out to the side), twist, bend (the elbow), hand
--   leg_l, leg_r   flex, abd, twist, bend (the knee), ankle (+ toes down)
-- Axes: x his left, -y his front, z up, metres.
local data = require("doll.rig_data")

local M = {}

local sin, cos, rad, sqrt = math.sin, math.cos, math.rad, math.sqrt

-- 3x3 matrices are nine numbers, row by row
local function rx(d)
	local c, s = cos(rad(d)), sin(rad(d))
	return { 1, 0, 0, 0, c, -s, 0, s, c }
end

local function ry(d)
	local c, s = cos(rad(d)), sin(rad(d))
	return { c, 0, s, 0, 1, 0, -s, 0, c }
end

local function rz(d)
	local c, s = cos(rad(d)), sin(rad(d))
	return { c, -s, 0, s, c, 0, 0, 0, 1 }
end

local function mul(a, b)
	return {
		a[1] * b[1] + a[2] * b[4] + a[3] * b[7], a[1] * b[2] + a[2] * b[5] + a[3] * b[8], a[1] * b[3] + a[2] * b[6] + a[3] * b[9],
		a[4] * b[1] + a[5] * b[4] + a[6] * b[7], a[4] * b[2] + a[5] * b[5] + a[6] * b[8], a[4] * b[3] + a[5] * b[6] + a[6] * b[9],
		a[7] * b[1] + a[8] * b[4] + a[9] * b[7], a[7] * b[2] + a[8] * b[5] + a[9] * b[8], a[7] * b[3] + a[8] * b[6] + a[9] * b[9],
	}
end

local function mulv(a, x, y, z)
	return a[1] * x + a[2] * y + a[3] * z, a[4] * x + a[5] * y + a[6] * z, a[7] * x + a[8] * y + a[9] * z
end

local function transpose(a)
	return { a[1], a[4], a[7], a[2], a[5], a[8], a[3], a[6], a[9] }
end

M.rx, M.ry, M.rz, M.mul, M.mulv, M.transpose = rx, ry, rz, mul, mulv, transpose
M.BONES = data.BONES

--- A full pose from partial overrides, as rig.pose: M.pose({ arm_l = { abd = 150 }, legs = { bend = 20 } })
function M.pose(over)
	local p = { root = {}, head = {}, arm_l = {}, arm_r = {}, leg_l = {}, leg_r = {} }
	for part, t in pairs(p) do
		for k, v in pairs(data.DEFAULT[part:match("^%a+")]) do
			t[k] = v
		end
	end
	for key, val in pairs(over or {}) do
		local parts = key == "arms" and { "arm_l", "arm_r" } or key == "legs" and { "leg_l", "leg_r" } or { key }
		for _, part in ipairs(parts) do
			for k, v in pairs(val) do
				p[part][k] = v
			end
		end
	end
	return p
end

--- Where a pose puts every bone, not dropped to the ground: a list in M.BONES order of
-- { R = its rotation, x, y, z = a point that rides on it }.
function M.bones(p)
	local r = p.root
	local R0 = mul(mul(rz(r.yaw), ry(r.roll)), rx(r.pitch))
	local O = data.ROOT
	local sx, sy, sz = O[1] + (r.x or 0), O[2] + (r.y or 0), O[3] + r.lift
	local function world(q, side)
		local x, y, z = mulv(R0, q[1] * side - O[1], q[2] - O[2], q[3] - O[3])
		return x + sx, y + sy, z + sz
	end
	local out = {}
	out[1] = { R = R0, x = sx, y = sy, z = sz }
	local h = p.head
	local nx, ny, nz = world(data.NECK, 1)
	out[2] = { R = mul(mul(mul(R0, rz(h.turn)), ry(h.tilt)), rx(h.nod)), x = nx, y = ny, z = nz }
	for i = 0, 1 do
		local s = i == 0 and 1 or -1
		local a = p[i == 0 and "arm_l" or "arm_r"]
		local Ra = mul(mul(mul(R0, rx(-a.flex)), ry(-a.abd * s)), rz(a.twist * s))
		local Rf = mul(Ra, rx(-a.bend))
		local x, y, z = world(data.SHOULDER, s)
		out[3 + i] = { R = Ra, x = x, y = y, z = z }
		x, y, z = x - Ra[3] * data.UPPER_ARM, y - Ra[6] * data.UPPER_ARM, z - Ra[9] * data.UPPER_ARM
		out[5 + i] = { R = Rf, x = x, y = y, z = z }
		x, y, z = x - Rf[3] * data.FOREARM, y - Rf[6] * data.FOREARM, z - Rf[9] * data.FOREARM
		out[7 + i] = { R = mul(Rf, rz(-(a.hand + a.twist) * s)), x = x, y = y, z = z }

		local g = p[i == 0 and "leg_l" or "leg_r"]
		local Rt = mul(mul(mul(R0, rx(-g.flex)), ry(-g.abd * s)), rz(g.twist * s))
		local Rs = mul(Rt, rx(g.bend))
		x, y, z = world(data.HIP, s)
		out[9 + i] = { R = Rt, x = x, y = y, z = z }
		x, y, z = x - Rt[3] * data.THIGH, y - Rt[6] * data.THIGH, z - Rt[9] * data.THIGH
		out[11 + i] = { R = Rs, x = x, y = y, z = z }
		x, y, z = x - Rs[3] * data.SHIN, y - Rs[6] * data.SHIN, z - Rs[9] * data.SHIN
		-- (the boot is flat on the ground when he stands)
		out[13 + i] = { R = mul(mul(mul(Rs, ry(data.REST_ABD_LEG * s)), rx(g.ankle)), rz(data.TOE_OUT * s)), x = x, y = y, z = z }
	end
	return out
end

-- v turned about the unit axis h by an angle (Rodrigues)
local function about(hx, hy, hz, ang, x, y, z)
	local c, s = cos(ang), sin(ang)
	local d = (hx * x + hy * y + hz * z) * (1 - c)
	return x * c + (hy * z - hz * y) * s + hx * d, y * c + (hz * x - hx * z) * s + hy * d, z * c + (hx * y - hy * x) * s + hz * d
end

--- Bend a leg of pose p ("leg_l" or "leg_r") so that its ankle is at x, y, z (the world's),
-- the knee pointing to his front: sets that leg's flex, abd, twist and bend, and its ankle
-- so that the boot is level with the ground, with toe degrees added (+ toes down).
-- turn (degrees) points the knee and the toes that far out to his side instead of to his
-- front: the side of the boot then leads, as for a side-foot pass.
-- The root of p must already be where it will be. A point out of reach is reached
-- towards; returns false then.
function M.reach(p, part, x, y, z, toe, turn)
	local s = part == "leg_l" and 1 or -1
	local r = p.root
	local R0 = mul(mul(rz(r.yaw), ry(r.roll)), rx(r.pitch))
	local O, H = data.ROOT, data.HIP
	local hx, hy, hz = mulv(R0, H[1] * s - O[1], H[2] - O[2], H[3] - O[3])
	-- the ankle from the hip, in the trunk's own axes
	local dx, dy, dz = mulv(transpose(R0), x - hx - O[1] - (r.x or 0), y - hy - O[2] - (r.y or 0), z - hz - O[3] - r.lift)
	local a, c = data.THIGH, data.SHIN
	local L = sqrt(dx * dx + dy * dy + dz * dz)
	local far, near, ok = (a + c) * 0.999, 0.04, true
	if L > far or L < near then
		local to = L > far and far or near
		L = L > 1e-9 and L or 1e-9
		dx, dy, dz, L, ok = dx * to / L, dy * to / L, dz * to / L, to, false
	end
	local cb = (L * L - a * a - c * c) / (2 * a * c)
	local bend = math.acos(cb < -1 and -1 or (cb > 1 and 1 or cb))
	local ca = (a * a + L * L - c * c) / (2 * a * L)
	local alpha = math.acos(ca < -1 and -1 or (ca > 1 and 1 or ca))
	-- the knee's hinge: square to the leg and to the way the knee points (that way x leg),
	-- so the knee folds that way: his front (0, -1, 0), or turned out from it
	local kx, ky = s * sin(rad(turn or 0)), -cos(rad(turn or 0))
	local ax, ay, az = ky * dz, -kx * dz, kx * dy - ky * dx
	local n = sqrt(ax * ax + ay * ay + az * az)
	if n < 1e-6 then
		ax, ay, az, n = 1, 0, 0, 1
	end
	ax, ay, az = ax / n, ay / n, az / n
	local tx, ty, tz = about(ax, ay, az, -alpha, dx / L, dy / L, dz / L) -- the thigh's direction
	-- the thigh's axes as columns: x the hinge, z up the thigh, y the third
	local zx, zy, zz = -tx, -ty, -tz
	local yx, yy, yz = zy * az - zz * ay, zz * ax - zx * az, zx * ay - zy * ax
	local beta = math.asin(zx < -1 and -1 or (zx > 1 and 1 or zx))
	local g = p[part]
	g.flex = -math.deg(math.atan2(-zy, zz))
	g.abd = -math.deg(beta) * s
	g.twist = math.deg(math.atan2(-yx, ax)) * s
	g.bend = math.deg(bend)
	-- the ankle that puts the toe level: the shin's axes are the thigh's turned by the knee
	local Rs = mul(mul(R0, { ax, yx, zx, ay, yy, zy, az, yz, zz }), rx(g.bend))
	g.ankle = math.deg(math.atan2(-Rs[8], Rs[9])) + (toe or 0)
	return ok
end

-- the standing figure: the mesh is in this pose, so every bone moves from here
local REST = M.bones(M.pose())
for _, b in ipairs(REST) do
	b.Rt = transpose(b.R)
end
local PROBES = {}
for i, name in ipairs(data.BONES) do
	PROBES[i] = data.probes[name]
end

-- Other bodies to try beside his own (rig.py PLANS, written out by tools/export_engine.py):
-- each has its own mesh, and its own of these
local BODIES = {
	ours = { NECK = data.NECK, SHOULDER = data.SHOULDER, probes = data.probes },
	golden = require("doll.body_golden"),
}
M.body_name = "ours"

--- Make another body the one that is posed: "ours" or "golden". (The mesh is the
-- caller's to change with it.) The legs are the same in each.
function M.body(name)
	local b = assert(BODIES[name], name)
	M.body_name = name
	data.NECK, data.SHOULDER, data.probes = b.NECK, b.SHOULDER, b.probes
	REST = M.bones(M.pose())
	for _, r in ipairs(REST) do
		r.Rt = transpose(r.R)
	end
	for i, bone in ipairs(data.BONES) do
		PROBES[i] = data.probes[bone]
	end
end

--- The height of the lowest point of the figure moved by T (a list as M.transforms gives)
function M.lowest(T)
	local low = math.huge
	for i = 1, #T do
		local t, pts = T[i], PROBES[i]
		local a, b, c, d = t.m[7], t.m[8], t.m[9], t.z
		for j = 1, #pts do
			local q = pts[j]
			local z = a * q[1] + b * q[2] + c * q[3] + d
			if z < low then
				low = z
			end
		end
	end
	return low
end

--- How a pose moves every bone from standing: a list in M.BONES order of { m = the turn
-- (a 3x3), x, y, z = the move }, a vertex going to m * v + (x, y, z). Unless ground is
-- false, the figure is then dropped (or raised) so that its lowest point rests on z = 0,
-- with root.lift on top of that: a pose never has to work out how high its hips are.
-- The list's drop is how far it was lowered.
function M.transforms(p, ground)
	local B, T = M.bones(p), {}
	for i = 1, #B do
		local b, r = B[i], REST[i]
		local m = mul(b.R, r.Rt)
		local x, y, z = mulv(m, r.x, r.y, r.z)
		T[i] = { m = m, x = b.x - x, y = b.y - y, z = b.z - z }
	end
	T.drop = 0
	if ground ~= false then
		local low = M.lowest(T) - p.root.lift
		for i = 1, #T do
			T[i].z = T[i].z - low
		end
		T.drop = low
	end
	return T
end

--- A rotation matrix as a quaternion x, y, z, w
function M.quat(m)
	local tr = m[1] + m[5] + m[9]
	if tr > 0 then
		local s = sqrt(tr + 1) * 2
		return (m[8] - m[6]) / s, (m[3] - m[7]) / s, (m[4] - m[2]) / s, s / 4
	elseif m[1] > m[5] and m[1] > m[9] then
		local s = sqrt(1 + m[1] - m[5] - m[9]) * 2
		return s / 4, (m[2] + m[4]) / s, (m[3] + m[7]) / s, (m[8] - m[6]) / s
	elseif m[5] > m[9] then
		local s = sqrt(1 + m[5] - m[1] - m[9]) * 2
		return (m[2] + m[4]) / s, s / 4, (m[6] + m[8]) / s, (m[3] - m[7]) / s
	end
	local s = sqrt(1 + m[9] - m[1] - m[5]) * 2
	return (m[3] + m[7]) / s, (m[6] + m[8]) / s, s / 4, (m[4] - m[2]) / s
end

return M
