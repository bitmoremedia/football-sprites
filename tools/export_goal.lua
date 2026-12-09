-- The two goals, as meshes, from the match's own numbers: what is drawn is what its ball
-- hits.   luajit tools/export_goal.lua     (from the repository's root; after a change to
--                                           the goal, to the pitch's size (PITCH in
--                                           play/match.lua), or here)
--
-- football-game's goal (its match/sim/pitch.lua): two posts on the goal line, up to the
-- bar's underside; a bar between their inner faces; a quarter turn of the same tube
-- joining each post to it, so the mouth keeps its square corner and the outside is round.
-- Behind it the net is a box: a side in the plane of each post's middle, a roof at the
-- bar's middle, a back that far behind the line. Two thin poles stand behind each goal.
--
-- Writes, at this world's scale and in its places (play/match.lua), both goals in each:
--   playground/render/goal_frame.glb   posts, bar and poles: on the footballer's shaders
--                                      (doll/doll.material: bone 0, colour slot 0)
--   playground/render/goal_net.glb     the net's panels: flat pieces, their mesh drawn by
--                                      render/net.fp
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

local function mesh()
	return { P = {}, N = {}, F = {} }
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

-- a flat four-sided piece, a b c d round its edge, facing n
local function panel(m, a, b, c, d, n)
	local i = vertex(m, a[1], a[2], a[3], n[1], n[2], n[3])
	vertex(m, b[1], b[2], b[3], n[1], n[2], n[3])
	vertex(m, c[1], c[2], c[3], n[1], n[2], n[3])
	vertex(m, d[1], d[2], d[3], n[1], n[2], n[3])
	triangle(m, i, i + 1, i + 2)
	triangle(m, i, i + 2, i + 3)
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
	-- the poles behind it
	if g.pole_radius > 0 and (G.pole_h or 0) > 0 then
		for s = -1, 1, 2 do
			local px, py = s * k * g.pole_y, -k * G.pole_x
			tube(frame, {
				{ px, py, 0, u = { 1, 0, 0 }, v = { 0, 1, 0 } },
				{ px, py, k * G.pole_h, u = { 1, 0, 0 }, v = { 0, 1, 0 } },
			}, k * g.pole_radius, 8, true)
		end
	end
	-- the net: a side behind each post's middle, the roof, the back
	local yb = y + away * deep
	for s = -1, 1, 2 do
		panel(net, { s * P, y, 0 }, { s * P, yb, 0 }, { s * P, yb, top }, { s * P, y, top }, { s, 0, 0 })
	end
	panel(net, { -P, y, top }, { P, y, top }, { P, yb, top }, { -P, yb, top }, { 0, 0, 1 })
	panel(net, { -P, yb, 0 }, { P, yb, 0 }, { P, yb, top }, { -P, yb, top }, { 0, away, 0 })
end

-- glTF is y up, facing +z: a place here (x his left, -y his front, z up) is its (x, z, -y)
local function write_glb(path, m, name)
	local n = #m.P / 3
	local pos, nor, col = ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 3), ffi.new("float[?]", n * 4)
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for i = 0, n - 1 do
		local p = { m.P[i * 3 + 1], m.P[i * 3 + 3], -m.P[i * 3 + 2] }
		pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2] = p[1], p[2], p[3]
		nor[i * 3], nor[i * 3 + 1], nor[i * 3 + 2] = m.N[i * 3 + 1], m.N[i * 3 + 3], -m.N[i * 3 + 2]
		col[i * 4], col[i * 4 + 1], col[i * 4 + 2], col[i * 4 + 3] = 0, 0, 0, 1 -- (bone 0, colour slot 0)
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
		.. '"nodes":[{"name":"%s","mesh":0}],"meshes":[{"name":"%s","primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"COLOR_0":2},'
		.. '"indices":3,"material":0,"mode":4}]}],"materials":[{"name":"doll"}],"buffers":[{"byteLength":%d}],"bufferViews":[%s],"accessors":[%s]}')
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
