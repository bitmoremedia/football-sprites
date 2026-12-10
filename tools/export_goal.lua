-- The two goals, as meshes, from the match's own numbers: what is drawn is what its ball
-- hits.   luajit tools/export_goal.lua     (from the repository's root; after a change to
--                                           the goal, to the pitch's size (PITCH in
--                                           play/match.lua), or here)
--
-- football-game's goal (its match/sim/pitch.lua): two posts on the goal line, up to the
-- bar's underside; a bar between their inner faces; a quarter turn of the same tube
-- joining each post to it, so the mouth keeps its square corner and the outside is round.
-- Behind it, a stadium's box net on poles (the owner, 10 Dec 2026: a goal is only ever seen
-- straight on or from straight behind, so "we need to move towards a look with poles
-- (similar to that in the football-game original)"; football-game's is its plan 36, from
-- his drawing). The net hangs free of the frame: a side behind each post's middle, a roof
-- from the bar's middle, a back that far behind the line (the match's own box: what is
-- drawn is what its ball meets). A white rope runs along the top of the back net and bows
-- down in the middle (BOW), hung by a string at each end from a thin dark pole that stands
-- outside the post and behind the net; another rope lies along the back net's foot, and a
-- string runs down each of its corners. The
-- poles are the match's (pitch.pole_*: its ball and its men meet them; GOAL_POLE in
-- play/match.lua); the ropes and strings are only drawn.
--
-- Writes, at this world's scale and in its places (play/match.lua), both goals in each:
--   playground/render/goal_frame.glb   posts and bar (colour slot 0, the ball's white)
--                                      and the poles (slot 1, its dark): on the
--                                      footballer's shaders (doll/doll.material)
--   playground/render/goal_net.glb     the net, its ropes and its strings, in small pieces
--                                      so that it bends (render/net.vp, play/net.lua). Each
--                                      knot has where it is on its sheet (TEXCOORD_0, this
--                                      world's lengths: the cords are drawn along those,
--                                      render/net.fp), how free it is to move and whether
--                                      it is rope (TEXCOORD_1)
package.path = "playground/?.lua;" .. package.path
local ffi = require("ffi")
local match = require("play.match")
local shape = require("play.net")

-- (luajit tools/export_goal.lua 1.5 1.33: for a pitch that many times football-game's and
-- that many times longer again, for pictures of one, tools/pitch_sizes.sh; and
-- luajit tools/export_goal.lua - - 1.5 1.2: for goals that many times football-game's and
-- that many times taller again, tools/goal_sizes.sh; without them, or with a -, the
-- match's own, PITCH, LONG, GOAL and GOAL_TALL in play/match.lua)
local S = match.new({ human = false, pitch = tonumber(arg[1]), long = tonumber(arg[2]), goal = tonumber(arg[3]), tall = tonumber(arg[4]) })
local g, k = S.st.geom, S.k
local sin, cos, pi, sqrt = math.sin, math.cos, math.pi, math.sqrt

-- THE NET'S ROPES (the match's metres; how far the top one bows is play/net.lua's BOW)
local ROPE = 0.035    -- how thick the rope along the top of the back net and the one along its foot are (their radius)
local STRING = 0.02   -- and the strings from its ends to the poles, and down its corners
local TIE = 0.12      -- how far below a pole's top its string is tied
local CELL = 0.22     -- the net's mesh is made of pieces no bigger than this, so that it bends smoothly round the ball (play/net.lua's POCKET)

local function mesh()
	return { P = {}, N = {}, F = {}, T = {}, C = {}, W = {}, R = {} }
end

local slot = 0 -- the colour slot of what is being made

local function vertex(m, x, y, z, nx, ny, nz)
	local n = #m.P / 3
	local P, N = m.P, m.N
	P[#P + 1], P[#P + 2], P[#P + 3] = x, y, z
	N[#N + 1], N[#N + 2], N[#N + 3] = nx, ny, nz
	m.C[n + 1] = slot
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

-- a straight round bar from a to b, r thick
local function bar_between(m, a, b, r, sides, cap)
	local tx, ty, tz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local len = sqrt(tx * tx + ty * ty + tz * tz)
	tx, ty, tz = tx / len, ty / len, tz / len
	-- two ways square to it
	local ux, uy, uz = 0, 0, 1
	if tz > 0.9 or tz < -0.9 then
		ux, uy, uz = 1, 0, 0
	end
	local d = ux * tx + uy * ty + uz * tz
	ux, uy, uz = ux - d * tx, uy - d * ty, uz - d * tz
	len = sqrt(ux * ux + uy * uy + uz * uz)
	ux, uy, uz = ux / len, uy / len, uz / len
	local v = { ty * uz - tz * uy, tz * ux - tx * uz, tx * uy - ty * ux }
	tube(m, { { a[1], a[2], a[3], u = { ux, uy, uz }, v = v }, { b[1], b[2], b[3], u = { ux, uy, uz }, v = v } }, r, sides, cap)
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
	local yb = y + away * deep        -- the back net
	local bow, rope, string = k * shape.BOW, k * ROPE, k * STRING
	local function hung(x) -- how high the top of the back net is, x across
		return top - bow * (1 - (x / P) ^ 2)
	end
	-- the poles: the match's, and the only thing here that does not move with the net
	local poles = {}
	if g.pole_radius > 0 and (G.pole_h or 0) > 0 then
		for s = -1, 1, 2 do
			local px, py, ph = s * k * g.pole_y, -k * G.pole_x, k * G.pole_h
			slot = 1
			bar_between(frame, { px, py, 0 }, { px, py, ph }, k * g.pole_radius, 10, true)
			slot = 0
			poles[#poles + 1] = { s = s, px, py, ph - k * TIE }
		end
	end

	-- THE NET, its ropes and its strings: one mesh, bent by render/net.vp
	local first = #net.P / 3
	-- a sheet of it, nu by nv pieces: at(u, v), each 0 to 1, gives a knot's place and where it is on the sheet
	local function sheet(nu, nv, at)
		local base = #net.P / 3
		for j = 0, nv do
			for i = 0, nu do
				local x, yy, z, a, b = at(i / nu, j / nv)
				knot(net, x, yy, z, 0, 0, 1, a, b)
			end
		end
		local F = net.F
		for j = 0, nv - 1 do
			for i = 0, nu - 1 do
				local v = base + j * (nu + 1) + i
				F[#F + 1], F[#F + 2], F[#F + 3] = v, v + 1, v + nu + 2
				F[#F + 1], F[#F + 2], F[#F + 3] = v, v + nu + 2, v + nu + 1
			end
		end
	end
	local cell = k * CELL
	local n_across, n_deep, n_up = math.ceil(2 * P / cell), math.ceil(deep / cell), math.ceil(top / cell)
	-- a side behind each post's middle
	for s = -1, 1, 2 do
		sheet(n_deep, n_up, function(u, v)
			return s * P, y + away * deep * u, top * v, deep * u, top * v
		end)
	end
	-- the roof, from the bar's middle back to the bowed rope
	sheet(n_across, n_deep, function(u, v)
		local x = -P + 2 * P * u
		return x, y + away * deep * v, top + (hung(x) - top) * v, x, deep * v
	end)
	-- the back, from that rope to the grass
	sheet(n_across, n_up, function(u, v)
		local x = -P + 2 * P * u
		return x, yb, hung(x) * v, x, hung(x) * v
	end)
	local knots = #net.P / 3
	-- the rope along the top of the back net, the one along its foot, a string down each corner
	local along = {}
	for i = 0, n_across do
		local x = -P + 2 * P * i / n_across
		local slope = 2 * bow * x / (P * P)
		local n = sqrt(1 + slope * slope)
		along[#along + 1] = { x, yb, hung(x), u = { 0, 1, 0 }, v = { -slope / n, 0, 1 / n } }
	end
	tube(net, along, rope, 6)
	local foot = {}
	for i = 0, n_across do
		foot[#foot + 1] = { -P + 2 * P * i / n_across, yb, rope, u = { 0, 1, 0 }, v = { 0, 0, 1 } }
	end
	tube(net, foot, rope, 6)
	for s = -1, 1, 2 do
		local down = {}
		for i = 0, n_up do
			down[#down + 1] = { s * P, yb, top * i / n_up, u = { 1, 0, 0 }, v = { 0, 1, 0 } }
		end
		tube(net, down, string, 5)
	end
	-- how free each of those is to move, where it is (play/net.lua)
	local function free_at(x, yy, z)
		return shape.free(g, away * (yy - y) / k, x / k, z / k)
	end
	for i = first, #net.P / 3 - 1 do
		net.W[i + 1] = free_at(net.P[i * 3 + 1], net.P[i * 3 + 2], net.P[i * 3 + 3])
		net.R[i + 1] = i >= knots and 1 or 0
	end
	-- and a string from each pole to its end of the rope: the pole's end is still, the
	-- rope's goes with the net's corner
	for _, pole in ipairs(poles) do
		local from = #net.P / 3
		local cx, cy, cz = pole.s * P, yb, top
		local parts = {}
		local tx, ty, tz = pole[1] - cx, pole[2] - cy, pole[3] - cz
		local len, flat = sqrt(tx * tx + ty * ty + tz * tz), sqrt(tx * tx + ty * ty)
		for i = 0, 6 do
			parts[#parts + 1] = { cx + tx * i / 6, cy + ty * i / 6, cz + tz * i / 6, u = { 0, 0, 1 }, v = { ty / flat, -tx / flat, 0 } }
		end
		tube(net, parts, string, 5)
		local corner = free_at(cx, cy, cz)
		for i = from, #net.P / 3 - 1 do
			local dx, dy, dz = net.P[i * 3 + 1] - cx, net.P[i * 3 + 2] - cy, net.P[i * 3 + 3] - cz
			net.W[i + 1] = corner * math.max(0, 1 - sqrt(dx * dx + dy * dy + dz * dz) / len)
			net.R[i + 1] = 1
		end
	end
end

-- glTF is y up, facing +z: a place here (x his left, -y his front, z up) is its (x, z, -y)
local function write_glb(path, m, name)
	local n = #m.P / 3
	local pos, nor, col, tex = ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 4), ffi.new("float[?]", n * 2)
	local hold = ffi.new("float[?]", n * 2)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i = 0, n - 1 do
		local p = { m.P[i * 3 + 1], m.P[i * 3 + 3], -m.P[i * 3 + 2] }
		pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2] = p[1], p[2], p[3]
		nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2] = m.N[i * 3 + 1], m.N[i * 3 + 3], -m.N[i * 3 + 2]
		col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3] = 0, (m.C[i + 1] or 0) / 16, 0, 1 -- (bone 0, and its colour slot)
		tex[i * 2], tex[i * 2 + 1] = m.T[i * 2 + 1] or 0, m.T[i * 2 + 2] or 0
		hold[i * 2], hold[i * 2 + 1] = m.W[i + 1] or 0, m.R[i + 1] or 0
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
		{ ffi.string(hold, n * 8), 5126, "VEC2", 34962, n },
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
		.. '"nodes":[{"name":"%s","mesh":0}],"meshes":[{"name":"%s","primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"COLOR_0":2,"TEXCOORD_0":3,"TEXCOORD_1":4},'
		.. '"indices":5,"material":0,"mode":4}]}],"materials":[{"name":"doll"}],"buffers":[{"byteLength":%d}],"bufferViews":[%s],"accessors":[%s]}')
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
