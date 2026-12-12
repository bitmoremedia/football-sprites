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

-- THE SAME, INTO A MATRIX THERE ALREADY. A footballer is posed every frame, and a match
-- has 22 of them: made the way above, a pose's bones are a hundred tables of nine numbers
-- that are thrown away at once. So the bones and the moves below are written into tables
-- kept from the last time (their `out`), with these. o may be a itself.
--
-- o = a turned on by a rotation about one axis: the product above with that axis's rows
-- and columns of noughts and ones left out, so the same numbers, to the last bit (but for
-- the sign a nought has).
local function rz_to(o, d)
	local c, s = cos(rad(d)), sin(rad(d))
	o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9] = c, -s, 0, s, c, 0, 0, 0, 1
end

local function mrx(o, a, d)
	local c, s = cos(rad(d)), sin(rad(d))
	local a2, a3, a5, a6, a8, a9 = a[2], a[3], a[5], a[6], a[8], a[9]
	o[1], o[2], o[3] = a[1], a2 * c + a3 * s, a3 * c - a2 * s
	o[4], o[5], o[6] = a[4], a5 * c + a6 * s, a6 * c - a5 * s
	o[7], o[8], o[9] = a[7], a8 * c + a9 * s, a9 * c - a8 * s
end

local function mry(o, a, d)
	local c, s = cos(rad(d)), sin(rad(d))
	local a1, a3, a4, a6, a7, a9 = a[1], a[3], a[4], a[6], a[7], a[9]
	o[1], o[2], o[3] = a1 * c - a3 * s, a[2], a1 * s + a3 * c
	o[4], o[5], o[6] = a4 * c - a6 * s, a[5], a4 * s + a6 * c
	o[7], o[8], o[9] = a7 * c - a9 * s, a[8], a7 * s + a9 * c
end

local function mrz(o, a, d)
	local c, s = cos(rad(d)), sin(rad(d))
	local a1, a2, a4, a5, a7, a8 = a[1], a[2], a[4], a[5], a[7], a[8]
	o[1], o[2], o[3] = a1 * c + a2 * s, a2 * c - a1 * s, a[3]
	o[4], o[5], o[6] = a4 * c + a5 * s, a5 * c - a4 * s, a[6]
	o[7], o[8], o[9] = a7 * c + a8 * s, a8 * c - a7 * s, a[9]
end

-- o = a b
local function mul_to(o, a, b)
	local a1, a2, a3, a4, a5, a6, a7, a8, a9 = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]
	local b1, b2, b3, b4, b5, b6, b7, b8, b9 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]
	o[1], o[2], o[3] = a1 * b1 + a2 * b4 + a3 * b7, a1 * b2 + a2 * b5 + a3 * b8, a1 * b3 + a2 * b6 + a3 * b9
	o[4], o[5], o[6] = a4 * b1 + a5 * b4 + a6 * b7, a4 * b2 + a5 * b5 + a6 * b8, a4 * b3 + a5 * b6 + a6 * b9
	o[7], o[8], o[9] = a7 * b1 + a8 * b4 + a9 * b7, a7 * b2 + a8 * b5 + a9 * b8, a7 * b3 + a8 * b6 + a9 * b9
end

-- the bone of a list that is there already, or a new one
local function bone(out, i)
	local b = out[i]
	if not b then
		b = { R = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, x = 0, y = 0, z = 0 }
		out[i] = b
	end
	return b
end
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
-- out: a list this gave before, to write it into (and so make nothing new); it is then the
-- caller's until its next call with it. legs: only his trunk (1) and his legs (9 to 14)
-- are worked out, for the callers that only ask where his feet are.
function M.bones(p, out, legs)
	out = out or {}
	local r = p.root
	local b = bone(out, 1)
	local R0 = b.R
	rz_to(R0, r.yaw)
	mry(R0, R0, r.roll)
	mrx(R0, R0, r.pitch)
	local O = data.ROOT
	local O1, O2, O3 = O[1], O[2], O[3]
	local sx, sy, sz = O1 + (r.x or 0), O2 + (r.y or 0), O3 + r.lift
	b.x, b.y, b.z = sx, sy, sz
	if not legs then
		local h, q = p.head, data.NECK
		b = bone(out, 2)
		local R = b.R
		mrz(R, R0, h.turn)
		mry(R, R, h.tilt)
		mrx(R, R, h.nod)
		local x, y, z = mulv(R0, q[1] - O1, q[2] - O2, q[3] - O3)
		b.x, b.y, b.z = x + sx, y + sy, z + sz
	end
	for i = 0, 1 do
		local s = i == 0 and 1 or -1
		local x, y, z, q, L
		if not legs then
			local a = p[i == 0 and "arm_l" or "arm_r"]
			b = bone(out, 3 + i)
			local Ra = b.R
			mrx(Ra, R0, -a.flex)
			mry(Ra, Ra, -a.abd * s)
			mrz(Ra, Ra, a.twist * s)
			q = data.SHOULDER
			x, y, z = mulv(R0, q[1] * s - O1, q[2] - O2, q[3] - O3)
			x, y, z = x + sx, y + sy, z + sz
			b.x, b.y, b.z = x, y, z
			L = data.UPPER_ARM
			x, y, z = x - Ra[3] * L, y - Ra[6] * L, z - Ra[9] * L
			b = bone(out, 5 + i)
			local Rf = b.R
			mrx(Rf, Ra, -a.bend)
			b.x, b.y, b.z = x, y, z
			L = data.FOREARM
			x, y, z = x - Rf[3] * L, y - Rf[6] * L, z - Rf[9] * L
			b = bone(out, 7 + i)
			mrz(b.R, Rf, -(a.hand + a.twist) * s)
			b.x, b.y, b.z = x, y, z
		end

		local g = p[i == 0 and "leg_l" or "leg_r"]
		b = bone(out, 9 + i)
		local Rt = b.R
		mrx(Rt, R0, -g.flex)
		mry(Rt, Rt, -g.abd * s)
		mrz(Rt, Rt, g.twist * s)
		q = data.HIP
		x, y, z = mulv(R0, q[1] * s - O1, q[2] - O2, q[3] - O3)
		x, y, z = x + sx, y + sy, z + sz
		b.x, b.y, b.z = x, y, z
		L = data.THIGH
		x, y, z = x - Rt[3] * L, y - Rt[6] * L, z - Rt[9] * L
		b = bone(out, 11 + i)
		local Rs = b.R
		mrx(Rs, Rt, g.bend)
		b.x, b.y, b.z = x, y, z
		L = data.SHIN
		x, y, z = x - Rs[3] * L, y - Rs[6] * L, z - Rs[9] * L
		-- (the boot is flat on the ground when he stands)
		b = bone(out, 13 + i)
		local Rb = b.R
		mry(Rb, Rs, data.REST_ABD_LEG * s)
		mrx(Rb, Rb, g.ankle)
		mrz(Rb, Rb, data.TOE_OUT * s)
		b.x, b.y, b.z = x, y, z
	end
	return out
end

-- (M.reach's own matrices: nothing of them is kept past a call)
local REACH_R, REACH_S, REACH_A = {}, {}, {}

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
	local R0 = REACH_R
	rz_to(R0, r.yaw)
	mry(R0, R0, r.roll)
	mrx(R0, R0, r.pitch)
	local O, H = data.ROOT, data.HIP
	local hx, hy, hz = mulv(R0, H[1] * s - O[1], H[2] - O[2], H[3] - O[3])
	-- the ankle from the hip, in the trunk's own axes (R0 the other way: its transpose)
	local ex, ey, ez = x - hx - O[1] - (r.x or 0), y - hy - O[2] - (r.y or 0), z - hz - O[3] - r.lift
	local dx, dy, dz = R0[1] * ex + R0[4] * ey + R0[7] * ez, R0[2] * ex + R0[5] * ey + R0[8] * ez, R0[3] * ex + R0[6] * ey + R0[9] * ez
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
	local Rs, A = REACH_S, REACH_A
	A[1], A[2], A[3], A[4], A[5], A[6], A[7], A[8], A[9] = ax, yx, zx, ay, yy, zy, az, yz, zz
	mul_to(Rs, R0, A)
	mrx(Rs, Rs, g.bend)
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

-- A BONE'S LOWEST POINT, WITHOUT ASKING EVERY POINT OF IT. A boot has 125 points, and
-- every running man of a match is asked where his boots' lowest are, twice over, every
-- frame: that was half of what posing him cost. So each bone's points are in groups, by
-- where they are (cells GROUP on a side), each with a ball round it; and the bone has a
-- ball round all of it. A ball's lowest point is known from its middle alone, and no
-- point in it is lower: so a group, or the whole bone, whose ball is above what is being
-- looked for is not asked. What is found is the same number as asking them all.
local GROUP = 0.05 -- m: a cell's side
local SLACK = 1e-7 -- (a ball is this much bigger than its points need, and a bound this much lower: the sums are not exact)
local function grouped(pts)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for j = 1, #pts do
		for k = 1, 3 do
			lo[k], hi[k] = math.min(lo[k], pts[j][k]), math.max(hi[k], pts[j][k])
		end
	end
	local function ball(list)
		local x, y, z, r = 0, 0, 0, 0
		for j = 1, #list do
			x, y, z = x + list[j][1] / #list, y + list[j][2] / #list, z + list[j][3] / #list
		end
		for j = 1, #list do
			local q = list[j]
			r = math.max(r, sqrt((q[1] - x) ^ 2 + (q[2] - y) ^ 2 + (q[3] - z) ^ 2))
		end
		return x, y, z, r + SLACK
	end
	local cells, order = {}, {}
	for j = 1, #pts do
		local q = pts[j]
		local key = math.floor((q[1] - lo[1]) / GROUP) + 64 * math.floor((q[2] - lo[2]) / GROUP) + 4096 * math.floor((q[3] - lo[3]) / GROUP)
		if not cells[key] then
			cells[key] = {}
			order[#order + 1] = key
		end
		cells[key][#cells[key] + 1] = q
	end
	table.sort(order)
	local G = {}
	G.x, G.y, G.z, G.r = ball(pts)
	for n = 1, #order do
		local list = cells[order[n]]
		-- a group: its ball (middle, radius), then its points' x, y, z one after another
		local g = { ball(list) }
		for j = 1, #list do
			g[#g + 1], g[#g + 2], g[#g + 3] = list[j][1], list[j][2], list[j][3]
		end
		G[n] = g
	end
	return G
end
local GROUPS = {}
for i = 1, #PROBES do
	GROUPS[i] = grouped(PROBES[i])
end

-- HOW BIG HIS HEAD IS (a try-out of sizes, HEAD under MENU): this many times the model's,
-- about his neck, the same for every figure. Here his head's points are that size, so that
-- a man laid on the grass rests on the head he has; doll/puppet.lua has the shaders draw it.
M.HEAD, M.HEAD_BONE = 1, 2
local HEAD_PTS = PROBES[M.HEAD_BONE]
function M.head_size(h)
	M.HEAD = h
	local q, pts = data.NECK, HEAD_PTS
	if h ~= 1 then
		pts = {}
		for j, p in ipairs(HEAD_PTS) do
			pts[j] = { q[1] + (p[1] - q[1]) * h, q[2] + (p[2] - q[2]) * h, q[3] + (p[3] - q[3]) * h }
		end
	end
	PROBES[M.HEAD_BONE], GROUPS[M.HEAD_BONE] = pts, grouped(pts)
end

--- The height of the lowest point of one bone (i, in M.BONES order) of the figure whose
-- bones are B (a list as M.bones gives): what M.lowest says of that bone of
-- M.transforms(p, false), without the rest of him being worked out.
-- below: only a point lower than this is looked for. With none that low, `below` itself
-- is what comes back.
function M.low_of(B, i, below)
	local R, r, G = B[i].R, REST[i], GROUPS[i]
	local t = r.Rt
	local a = R[7] * t[1] + R[8] * t[4] + R[9] * t[7]
	local b = R[7] * t[2] + R[8] * t[5] + R[9] * t[8]
	local c = R[7] * t[3] + R[8] * t[6] + R[9] * t[9]
	local d = B[i].z - (a * r.x + b * r.y + c * r.z)
	local low = below or math.huge
	if a * G.x + b * G.y + c * G.z + d - G.r - SLACK > low then
		return low
	end
	for n = 1, #G do
		local g = G[n]
		if a * g[1] + b * g[2] + c * g[3] + d - g[4] - SLACK <= low then
			for j = 5, #g, 3 do
				local z = a * g[j] + b * g[j + 1] + c * g[j + 2] + d
				if z < low then
					low = z
				end
			end
		end
	end
	return low
end

-- (the bones M.transforms works from, when it is given nowhere to keep them)
local BONES_OF = {}

--- How a pose moves every bone from standing: a list in M.BONES order of { m = the turn
-- (a 3x3), x, y, z = the move }, a vertex going to m * v + (x, y, z). Unless ground is
-- false, the figure is then dropped (or raised) so that its lowest point rests on z = 0,
-- with root.lift on top of that: a pose never has to work out how high its hips are.
-- The list's drop is how far it was lowered.
-- out: a list this gave before, to write it into (and so make nothing new); it is then the
-- caller's until its next call with it.
function M.transforms(p, ground, out)
	local T = out or {}
	local B = M.bones(p, BONES_OF)
	for i = 1, #B do
		local b, r, t = B[i], REST[i], T[i]
		if not t then
			t = { m = {} }
			T[i] = t
		end
		local m = t.m
		mul_to(m, b.R, r.Rt)
		local x, y, z = mulv(m, r.x, r.y, r.z)
		t.x, t.y, t.z = b.x - x, b.y - y, b.z - z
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
