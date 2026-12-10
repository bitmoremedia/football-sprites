-- The two goals, as meshes, from the match's own numbers: what is drawn is what its ball
-- hits.   luajit tools/export_goal.lua     (from the repository's root; after a change to
--                                           the goal, to the pitch's size (PITCH in
--                                           play/match.lua), or here)
--
-- football-game's goal (its match/sim/pitch.lua): two posts on the goal line, up to the
-- bar's underside; a bar between their inner faces; a quarter turn of the same tube
-- joining each post to it, so the mouth keeps its square corner and the outside is round.
-- Behind it, the owner's goal (10 Dec 2026, from his drawing of an "integrated D-shaped
-- goal": "looks like you could pick it up and move it"): from the top of each post a tube
-- of the same thickness runs back level, turns down round a shoulder, slants to a heel on
-- the grass and comes back along the grass to the foot of the post, a D seen from the
-- side; a bar on the grass joins the two heels. The net is a side inside each D and one
-- piece from the bar back along the roof and down the slant to that bar. The D is ROOF,
-- SHOULDER and HEEL below; how deep it is the match's (goal_depth: GOAL_DEEP in
-- play/match.lua).
-- THE MATCH'S NET IS STILL A BOX that deep (its roof at the bar's middle, its back at the
-- heel): the D is inside it, so a ball high at the back is seen to go through the slant
-- before the match stops it. Making the match's net this shape is the next piece of work.
-- (The match can have poles behind a goal, pitch.pole_*; this one has none.)
--
-- Writes, at this world's scale and in its places (play/match.lua), both goals in each:
--   playground/render/goal_frame.glb   posts, bar, the Ds and the bar behind: on the
--                                      footballer's shaders (doll/doll.material: bone 0,
--                                      colour slot 0)
--   playground/render/goal_net.glb     the net's pieces, each corner with where it is on
--                                      its piece (TEXCOORD_0, in this world's lengths: the
--                                      cords are drawn along those, render/net.fp)
package.path = "playground/?.lua;" .. package.path
local ffi = require("ffi")
local match = require("play.match")

-- (luajit tools/export_goal.lua 1.5 1.33: for a pitch that many times football-game's and
-- that many times longer again, for pictures of one, tools/pitch_sizes.sh; and
-- luajit tools/export_goal.lua - - 1.5 1.2: for goals that many times football-game's and
-- that many times taller again, tools/goal_sizes.sh; without them, or with a -, the
-- match's own, PITCH, LONG, GOAL and GOAL_TALL in play/match.lua)
local S = match.new({ human = false, pitch = tonumber(arg[1]), long = tonumber(arg[2]), goal = tonumber(arg[3]), tall = tonumber(arg[4]) })
local g, k = S.st.geom, S.k
local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt

-- THE D, seen from the side (the owner's drawing: level for the first third, a round
-- shoulder, a straight slant, a small heel)
local ROOF = 0.35     -- of the goal's depth: how far back the roof runs level
local SHOULDER = 0.25 -- of the height of the bar's middle: the radius of the turn down from the roof. UP: rounder, the slant steeper
local HEEL = 0.08     -- of that height: the radius of the turn at the bottom of the slant
local STAY = 1        -- of a post's thickness: how thick the Ds are (the drawing: one thickness all round)
local SILL = 1        -- of a post's thickness: how thick the bar behind, on the grass, is. From the game's camera it shows across the far goal's mouth, six tenths of the way up: DOWN for a thinner one there

local function mesh()
	return { P = {}, N = {}, F = {}, T = {} }
end

local function vertex(m, x, y, z, nx, ny, nz)
	local n = #m.P / 3
	local P, N = m.P, m.N
	P[#P + 1], P[#P + 2], P[#P + 3] = x, y, z
	N[#N + 1], N[#N + 2], N[#N + 3] = nx, ny, nz
	return n
end

-- a triangle, wound so that its face is to the outside (the way its corners' normals point)
local function triangle(m, a, b, c)
	local P, N = m.P, m.N
	local ax, ay, az = P[a * 3 + 1], P[a * 3 + 2], P[a * 3 + 3]
	local ux, uy, uz = P[b * 3 + 1] - ax, P[b * 3 + 2] - ay, P[b * 3 + 3] - az
	local vx, vy, vz = P[c * 3 + 1] - ax, P[c * 3 + 2] - ay, P[c * 3 + 3] - az
	local fx, fy, fz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	if fx * fx + fy * fy + fz * fz < 1e-18 then
		return -- (no area: the inside of a bend, where the tube meets itself)
	end
	local nx, ny, nz = N[a * 3 + 1] + N[b * 3 + 1] + N[c * 3 + 1], N[a * 3 + 2] + N[b * 3 + 2] + N[c * 3 + 2], N[a * 3 + 3] + N[b * 3 + 3] + N[c * 3 + 3]
	local F = m.F
	if fx * nx + fy * ny + fz * nz < 0 then
		b, c = c, b
	end
	F[#F + 1], F[#F + 2], F[#F + 3] = a, b, c
end

-- A round tube of radius r along a path of points { x, y, z }, each with the two ways
-- (unit, square to the path there) its ring is drawn in; cap = a flat end on the last
local function tube(m, path, r, sides, cap)
	local rings = {}
	for i, q in ipairs(path) do
		local ring = {}
		for j = 0, sides - 1 do
			local a = j / sides * 2 * pi
			local nx, ny, nz = cos(a) * q.u[1] + sin(a) * q.v[1], cos(a) * q.u[2] + sin(a) * q.v[2], cos(a) * q.u[3] + sin(a) * q.v[3]
			ring[j] = vertex(m, q[1] + r * nx, q[2] + r * ny, q[3] + r * nz, nx, ny, nz)
		end
		rings[i] = ring
	end
	for i = 1, #rings - 1 do
		for j = 0, sides - 1 do
			local a, b, c, d = rings[i][j], rings[i][(j + 1) % sides], rings[i + 1][j], rings[i + 1][(j + 1) % sides]
			triangle(m, a, b, c)
			triangle(m, b, d, c)
		end
	end
	if cap then
		local q = path[#path]
		local t = { q.u[2] * q.v[3] - q.u[3] * q.v[2], q.u[3] * q.v[1] - q.u[1] * q.v[3], q.u[1] * q.v[2] - q.u[2] * q.v[1] }
		local p0 = path[#path - 1]
		if t[1] * (q[1] - p0[1]) + t[2] * (q[2] - p0[2]) + t[3] * (q[3] - p0[3]) < 0 then
			t = { -t[1], -t[2], -t[3] }
		end
		local centre = vertex(m, q[1], q[2], q[3], t[1], t[2], t[3])
		local rim = {}
		for j = 0, sides - 1 do
			local a = j / sides * 2 * pi
			rim[j] = vertex(m, q[1] + r * (cos(a) * q.u[1] + sin(a) * q.v[1]), q[2] + r * (cos(a) * q.u[2] + sin(a) * q.v[2]),
				q[3] + r * (cos(a) * q.u[3] + sin(a) * q.v[3]), t[1], t[2], t[3])
		end
		for j = 0, sides - 1 do
			triangle(m, centre, rim[j], rim[(j + 1) % sides])
		end
	end
end

-- a corner of a piece of net: where it is, the way the piece faces there, and where it is
-- on the piece (a, b: this world's lengths, the cords run along them)
local function knot(m, x, y, z, nx, ny, nz, a, b)
	local i = vertex(m, x, y, z, nx, ny, nz)
	m.T[i * 2 + 1], m.T[i * 2 + 2] = a, b
	return i
end

-- The D's middle line from the side: points { d = behind the goal line, z = up, s = along
-- it from the front, td, tz = the way it runs }, from the bar's middle back along the roof,
-- round the shoulder, down the slant and round the heel to the grass (a tube r thick lies
-- on it there). The slant is the line that touches both turns.
local function profile(top, deep, r)
	local a, rb, rs = ROOF * deep, SHOULDER * top, HEEL * top
	local c1d, c1z, c2d, c2z = a, top - rb, deep - rs, r + rs
	local dx, dz = c2d - c1d, c2z - c1z
	local len = sqrt(dx * dx + dz * dz)
	local lean = math.atan2(dz, dx) + math.acos((rb - rs) / len) -- the way the slant faces: up from level
	local pts, s = {}, 0
	local function add(d, z, td, tz)
		local last = pts[#pts]
		if last then
			s = s + sqrt((d - last.d) ^ 2 + (z - last.z) ^ 2)
		end
		pts[#pts + 1] = { d = d, z = z, s = s, td = td, tz = tz }
	end
	for i = 0, 4 do
		add(a * i / 4, top, 1, 0)
	end
	for i = 1, 12 do
		local t = pi / 2 + (lean - pi / 2) * i / 12
		add(c1d + rb * cos(t), c1z + rb * sin(t), sin(t), -cos(t))
	end
	for i = 0, 10 do
		local t = lean + (-pi / 2 - lean) * i / 10
		add(c2d + rs * cos(t), c2z + rs * sin(t), sin(t), -cos(t))
	end
	return pts
end

local frame, net = mesh(), mesh()
local R, P, W = k * g.post_radius, k * g.post_y, k * g.goal_half_width
local bar, top, deep = k * g.bar_height, k * g.top, k * g.goal_depth
for _, G in ipairs(g.goals) do
	local y = -k * G.line_x           -- the goal line here
	local away = -G.side              -- and the way out of the pitch along y
	-- the frame, one tube: up a post, round the bend, along the bar, round, down the other.
	-- It lies in the plane of the goal line: its ring is drawn along y and square to its path.
	local path = {}
	local function at(x, z, tx, tz)
		local n = sqrt(tx * tx + tz * tz)
		tx, tz = tx / n, tz / n
		path[#path + 1] = { x, y, z, u = { 0, 1, 0 }, v = { -tz, 0, tx } }
	end
	at(P, 0, 0, 1)
	for i = 0, 8 do
		local a = i / 8 * pi / 2
		at(W + R * cos(a), bar + R * sin(a), -sin(a), cos(a))
	end
	for i = 0, 8 do
		local a = pi / 2 + i / 8 * pi / 2
		at(-W + R * cos(a), bar + R * sin(a), -sin(a), cos(a))
	end
	at(-P, 0, 0, -1)
	tube(frame, path, R, 14)
	-- the poles behind it, if the match has them
	if g.pole_radius > 0 and (G.pole_h or 0) > 0 then
		for s = -1, 1, 2 do
			local px, py = s * k * g.pole_y, -k * G.pole_x
			tube(frame, {
				{ px, py, 0, u = { 1, 0, 0 }, v = { 0, 1, 0 } },
				{ px, py, k * G.pole_h, u = { 1, 0, 0 }, v = { 0, 1, 0 } },
			}, k * g.pole_radius, 8, true)
		end
	end
	-- the D behind each post, and its foot along the grass back to the post. It leaves the
	-- frame from the middle of the bend at the top corner (so the corner is as round from
	-- the front as it was) and is out in the net's planes by the end of the roof.
	local D = profile(top, deep, R * STAY)
	local tuck = math.max(0, R * (sqrt(2) + STAY - 2) / sqrt(2))
	for s = -1, 1, 2 do
		local side = {}
		for i, q in ipairs(D) do
			local in_by = tuck * math.max(0, 1 - q.d / (ROOF * deep))
			side[i] = { s * (P - in_by), y + away * q.d, q.z - in_by, u = { 1, 0, 0 }, v = { 0, away * q.tz, -q.td } }
		end
		side[#side + 1] = { s * P, y, R * STAY, u = { 1, 0, 0 }, v = { 0, 0, 1 } }
		tube(frame, side, R * STAY, 14)
	end
	-- the bar on the grass that joins the two heels
	local heel = D[#D]
	tube(frame, {
		{ -P, y + away * heel.d, R * SILL, u = { 0, 1, 0 }, v = { 0, 0, 1 } },
		{ P, y + away * heel.d, R * SILL, u = { 0, 1, 0 }, v = { 0, 0, 1 } },
	}, R * SILL, 14)
	-- the net: a side inside each D (from the foot of the post, out to the D's middle line)
	for s = -1, 1, 2 do
		local corner = knot(net, s * P, y, 0, s, 0, 0, 0, 0)
		local last
		for _, q in ipairs(D) do
			local at = knot(net, s * P, y + away * q.d, q.z, s, 0, 0, q.d, q.z)
			if last then
				triangle(net, corner, last, at)
			end
			last = at
		end
	end
	-- and one piece between them, from the bar back along the roof and down to the heels
	local last
	for _, q in ipairs(D) do
		local ny, nz = away * -q.tz, q.td
		local at = knot(net, -P, y + away * q.d, q.z, 0, ny, nz, -P, q.s)
		knot(net, P, y + away * q.d, q.z, 0, ny, nz, P, q.s)
		if last then
			triangle(net, last, last + 1, at)
			triangle(net, last + 1, at + 1, at)
		end
		last = at
	end
end

-- glTF is y up, facing +z: a place here (x his left, -y his front, z up) is its (x, z, -y)
local function write_glb(path, m, name)
	local n = #m.P / 3
	local pos, nor, col, tex = ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 4), ffi.new("float[?]", n * 2)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i = 0, n - 1 do
		local p = { m.P[i * 3 + 1], m.P[i * 3 + 3], -m.P[i * 3 + 2] }
		pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2] = p[1], p[2], p[3]
		nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2] = m.N[i * 3 + 1], m.N[i * 3 + 3], -m.N[i * 3 + 2]
		col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3] = 0, 0, 0, 1 -- (bone 0, colour slot 0)
		tex[i * 2], tex[i * 2 + 1] = m.T[i * 2 + 1] or 0, m.T[i * 2 + 2] or 0
		for a = 1, 3 do
			local v = tonumber(ffi.cast("float", p[a]))
			lo[a], hi[a] = math.min(lo[a], v), math.max(hi[a], v)
		end
	end
	local idx = ffi.new("uint32_t[?]", #m.F, m.F)
	local parts = {
		{ ffi.string(pos, n * 12), 5126, "VEC3", 34962, n },
		{ ffi.string(nor, n * 12), 5126, "VEC3", 34962, n },
		{ ffi.string(col, n * 16), 5126, "VEC4", 34962, n },
		{ ffi.string(tex, n * 8), 5126, "VEC2", 34962, n },
		{ ffi.string(idx, #m.F * 4), 5125, "SCALAR", 34963, #m.F },
	}
	local blob, views, accessors = "", {}, {}
	for i, part in ipairs(parts) do
		views[i] = ('{"buffer":0,"byteOffset":%d,"byteLength":%d,"target":%d}'):format(#blob, #part[1], part[4])
		local extra = i == 1 and (',"min":[%.9g,%.9g,%.9g],"max":[%.9g,%.9g,%.9g]'):format(lo[1], lo[2], lo[3], hi[1], hi[2], hi[3]) or ""
		accessors[i] = ('{"bufferView":%d,"componentType":%d,"count":%d,"type":"%s"%s}'):format(i - 1, part[2], part[5], part[3], extra)
		blob = blob .. part[1]
	end
	local text = ('{"asset":{"version":"2.0","generator":"football-sprites tools/export_goal.lua"},"scene":0,"scenes":[{"nodes":[0]}],'
		.. '"nodes":[{"name":"%s","mesh":0}],"meshes":[{"name":"%s","primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"COLOR_0":2,"TEXCOORD_0":3},'
		.. '"indices":4,"material":0,"mode":4}]}],"materials":[{"name":"doll"}],"buffers":[{"byteLength":%d}],"bufferViews":[%s],"accessors":[%s]}')
		:format(name, name, #blob, table.concat(views, ","), table.concat(accessors, ","))
	text = text .. (" "):rep(-#text % 4)
	local function u32(...)
		local t = { ... }
		return ffi.string(ffi.new("uint32_t[?]", #t, t), #t * 4)
	end
	local f = assert(io.open(path, "wb"))
	f:write(u32(0x46546C67, 2, 28 + #text + #blob), u32(#text, 0x4E4F534A), text, u32(#blob, 0x004E4942), blob)
	f:close()
	print(("%s: %d vertices, %d triangles"):format(path, n, #m.F / 3))
end

write_glb("playground/render/goal_frame.glb", frame, "goal_frame")
write_glb("playground/render/goal_net.glb", net, "goal_net")
