-- The stadium round the match's pitch (a spike, branch stadium-spike): advertising boards,
-- four stands of terraces full of fans in the two sides' colours, and a floodlight pylon at
-- each corner. Pure Lua, no engine: main/match_mode.lua puts what this makes into the
-- stadium's meshes (render/stadium.*), and luajit can run it for a count.
--
-- WHERE IT STANDS IS THE MATCH'S. The boards stand on the match's own walls (its
-- geom.wall_x and wall_y, cfg pitch.margin past the lines): the ball comes back off
-- them. Everything else is behind them, out of play.
--
-- Sizes are in the match's metres, in which a man is 2.69 tall (1.5 times a real one),
-- and are made this world's by k, as the goals are (tools/export_goal.lua). The world
-- has z up and the pitch running along y.
--
-- What it makes: two lists of triangles, `frame` (the boards, the stands, the pylons: its
-- shadow is thrown on the grass) and `crowd` (the fans, who throw none: theirs would
-- fall on the stand). Each is P (x, y, z for every corner of every triangle, three
-- corners a triangle, no corner shared) and C (the colour slot of each corner, an index
-- into M.SLOTS). A triangle's corners go round anticlockwise seen from outside, so the
-- render script's culling hides its back. No normals: render/stadium.fp works a flat
-- face's out of how its place changes across the screen.
local M = {}

-- (the match's metres)
M.GAP = 3.0             -- from the boards back to a stand's front wall
M.BOARD_H = 1.4         -- the boards: how high,
M.BOARD_D = 0.3         -- how thick,
M.PANEL = 7.0           -- and how long one advert is
M.FRONT = 2.0           -- a stand's front wall, up to its first row
M.ROWS = 11             -- rows of a stand
M.RUN = 1.25            -- how deep a row is
M.RISE = 0.72           -- and how much higher than the one in front
M.NOSE = 0.16           -- the painted edge of a row's step
M.BACK = 2.4            -- the wall above the back row
M.SEAT = 0.86           -- one place in a row to the next
M.FULL = 0.86           -- how many of the places have a fan in
M.PYLON = 80            -- a floodlight pylon: how tall,
M.MAST = 1.6            -- how thick its mast,
M.LAMPS = { 13, 1.5, 7 } -- and its bank of lamps: wide, deep, tall
M.PYLON_OUT = 3         -- how far out past the stands' corner it stands

-- The colour slots (render/stadium.fp's colours[]; main/match_mode.lua fills the first four
-- from the two sides' kits, so the fans wear the colours of whoever is playing)
M.SLOTS = {
	"home", "home2", "away", "away2",          -- the home side's shirt and shorts, the away side's
	"skin1", "skin2", "skin3", "hair1", "hair2", -- the fans' heads
	"coat", "legs1", "legs2",                  -- a fan in a coat, not a shirt; their trousers
	"tread", "nose", "riser", "seat", "wall", "clad", -- the terraces, and the cladding on their backs
	"steel", "lamp",                           -- the pylons, and the boards' tops and backs
	"ad1", "ad2", "ad3",                       -- the boards' adverts besides the sides' colours
}
local S = {}
for i, name in ipairs(M.SLOTS) do
	S[name] = i - 1
end
M.SLOT = S

-- The colours of the slots the kits do not set
M.COLOURS = {
	home = { 0.85, 0.15, 0.14 }, home2 = { 0.95, 0.95, 0.95 }, away = { 0.16, 0.36, 0.86 }, away2 = { 0.1, 0.14, 0.3 },
	skin1 = { 0.92, 0.70, 0.52 }, skin2 = { 0.80, 0.56, 0.38 }, skin3 = { 0.45, 0.30, 0.20 },
	hair1 = { 0.20, 0.16, 0.16 }, hair2 = { 0.55, 0.40, 0.22 },
	coat = { 0.22, 0.24, 0.28 }, legs1 = { 0.26, 0.32, 0.46 }, legs2 = { 0.17, 0.17, 0.19 },
	tread = { 0.50, 0.52, 0.52 }, nose = { 0.62, 0.64, 0.63 }, riser = { 0.42, 0.44, 0.45 }, seat = { 0.30, 0.33, 0.40 }, wall = { 0.62, 0.62, 0.60 }, clad = { 0.36, 0.40, 0.46 },
	steel = { 0.30, 0.32, 0.34 }, lamp = { 1.0, 0.96, 0.78 },
	ad1 = { 0.98, 0.80, 0.18 }, ad2 = { 0.12, 0.14, 0.16 }, ad3 = { 0.15, 0.62, 0.42 },
}

-- An advert: its board's colour, and the band across its middle
local ADS = {
	{ "home", "home2" }, { "ad2", "ad1" }, { "home2", "away" }, { "ad3", "home2" }, { "away", "home2" }, { "home2", "home" }, { "ad1", "ad2" },
}

-- (the same fans every time: a stand's crowd is not shuffled from one match to the next)
local function random(seed)
	local s = seed
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end

local function mesh(one_way)
	return { P = {}, C = {}, one_way = one_way }
end

-- a flat four-cornered face, a b c d round its edge, whose outside is the way (nx, ny, nz)
local function quad(m, slot, a, b, c, d, nx, ny, nz)
	if m.one_way and ny < -0.5 then
		return -- (the crowd: a face turned away from the match's camera, which looks along -y, is never seen)
	end
	local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local vx, vy, vz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
	local fx, fy, fz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	if fx * nx + fy * ny + fz * nz < 0 then
		b, d = d, b
	end
	local P, C = m.P, m.C
	local n = #P
	for _, q in ipairs({ a, b, c, a, c, d }) do
		P[n + 1], P[n + 2], P[n + 3] = q[1], q[2], q[3]
		n = n + 3
		C[#C + 1] = slot
	end
end

-- A frame of reference for one side of the stadium: u along it, o out of the pitch. A
-- point (a, d, z) of it is a along that side, d further out than its `front`, z up.
local function side(front, ux, uy, ox, oy)
	local f = {}
	function f.at(a, d, z)
		return { a * ux + (front + d) * ox, a * uy + (front + d) * oy, z }
	end
	f.ux, f.uy, f.ox, f.oy = ux, uy, ox, oy
	return f
end

-- A box on a side: a0..a1 along it, d0..d1 out, z0..z1 up; `faces` says which to make and
-- in what slot (top; in, out: towards the pitch and away; a0, a1: its two ends)
local function box(m, f, a0, a1, d0, d1, z0, z1, faces)
	local at = f.at
	local ux, uy, ox, oy = f.ux, f.uy, f.ox, f.oy
	if faces.top then
		quad(m, faces.top, at(a0, d0, z1), at(a1, d0, z1), at(a1, d1, z1), at(a0, d1, z1), 0, 0, 1)
	end
	if faces.inside then
		quad(m, faces.inside, at(a0, d0, z0), at(a1, d0, z0), at(a1, d0, z1), at(a0, d0, z1), -ox, -oy, 0)
	end
	if faces.out then
		quad(m, faces.out, at(a0, d1, z0), at(a1, d1, z0), at(a1, d1, z1), at(a0, d1, z1), ox, oy, 0)
	end
	if faces.a0 then
		quad(m, faces.a0, at(a0, d0, z0), at(a0, d1, z0), at(a0, d1, z1), at(a0, d0, z1), -ux, -uy, 0)
	end
	if faces.a1 then
		quad(m, faces.a1, at(a1, d0, z0), at(a1, d1, z0), at(a1, d1, z1), at(a1, d0, z1), ux, uy, 0)
	end
end

-- The boards along one wall, a0 to a1 along it
local function boards(m, f, a0, a1, k, first)
	local n = math.max(1, math.floor((a1 - a0) / (M.PANEL * k) + 0.5))
	local len = (a1 - a0) / n
	local h, d = M.BOARD_H * k, M.BOARD_D * k
	for i = 0, n - 1 do
		local ad = ADS[(first + i) % #ADS + 1]
		local b0, b1 = a0 + i * len, a0 + (i + 1) * len
		local gap = 0.04 * k -- (a dark seam between one advert and the next)
		box(m, f, b0 + gap, b1 - gap, 0, d, 0, h * 0.3, { inside = S[ad[1]] })
		box(m, f, b0 + gap, b1 - gap, 0, d, h * 0.3, h * 0.7, { inside = S[ad[2]] })
		box(m, f, b0 + gap, b1 - gap, 0, d, h * 0.7, h, { inside = S[ad[1]] })
		box(m, f, b0, b1, 0, d, 0, h, { top = S.steel, out = S.steel })
		box(m, f, b0, b0 + gap, 0, d * 0.5, 0, h, { inside = S.steel })
		box(m, f, b1 - gap, b1, 0, d * 0.5, 0, h, { inside = S.steel })
	end
	box(m, f, a0, a1, 0, d, 0, h, { a0 = S.steel, a1 = S.steel })
end

-- Whose fans are at a place along a stand, by its `who`: a side's name, or a function of
-- how far along it is (0 to 1)
local function whose(who, t)
	if type(who) == "function" then
		return who(t)
	end
	return who
end

-- One stand: a0 to a1 along its side, its rows rising away from the pitch, full of fans
-- (`who`: whose), the crowd in `crowd` and the rest in `frame`
local function stand(frame, crowd, f, a0, a1, k, who, rnd, standing)
	local run, rise, front = M.RUN * k, M.RISE * k, M.FRONT * k
	local rows = M.ROWS
	local top = front + (rows - 1) * rise
	-- the front wall, up to the first row
	box(frame, f, a0, a1, 0, run * 0.2, 0, front, { inside = S.wall, a0 = S.wall, a1 = S.wall })
	for i = 0, rows - 1 do
		local d0, d1, z = i * run, (i + 1) * run, front + i * rise
		local z0 = i == 0 and 0 or z - rise
		-- a row's step: its riser, its painted edge and its tread, and its two ends
		box(frame, f, a0, a1, d0, d1, z0, z, { inside = S.riser, a0 = S.wall, a1 = S.wall })
		box(frame, f, a0, a1, d0, d0 + M.NOSE * k, z, z, { top = S.nose })
		box(frame, f, a0, a1, d0 + M.NOSE * k, d1, z, z, { top = S.tread })
		-- (and the stand under it, down to the ground at its ends)
		box(frame, f, a0, a1, d0, d1, 0, z0, { a0 = S.wall, a1 = S.wall })
		-- the places along it, each with a fan in or an empty seat
		local n = math.floor((a1 - a0) / (M.SEAT * k))
		local pitch = (a1 - a0) / n
		for j = 0, n - 1 do
			local a = a0 + (j + 0.5) * pitch
			local t = (a - a0) / (a1 - a0)
			local team = whose(who, t)
			local r = rnd()
			if r < M.FULL then
				-- a fan: his shirt, his head, sat (or stood, on a terrace without seats)
				local shirt = rnd()
				shirt = shirt < 0.68 and S[team] or shirt < 0.88 and S[team .. "2"] or S.coat
				local skin = rnd()
				skin = skin < 0.55 and S.skin1 or skin < 0.85 and S.skin2 or S.skin3
				local hair = rnd()
				hair = hair < 0.6 and S.hair1 or hair < 0.85 and S.hair2 or skin
				local up = standing and 1.05 or 0.62
				local tall = (standing and 0.95 or 0.82) + rnd() * 0.12
				local wide = 0.6 + rnd() * 0.1
				local da = (rnd() - 0.5) * 0.12 * k
				local dd = d0 + run * (standing and 0.55 or 0.68) + (rnd() - 0.5) * 0.1 * k
				local w, dep = wide / 2 * k, 0.25 * k
				local zt = z + (up + tall) * k
				-- (his sides and fronts: only those not seen edge on from the match's camera, which
				-- looks along y; the other two are left out, they would cost as much and show nothing)
				local along = math.abs(f.uy) > 0.5
				local faces = along and { top = shirt, a0 = shirt, a1 = shirt } or { top = shirt, inside = shirt, out = shirt }
				box(crowd, f, a + da - w, a + da + w, dd - dep, dd + dep, z, zt, faces)
				-- (sat, his legs: his thighs out in front of him on the seat; his shins are hidden)
				if not standing then
					local legs = rnd()
					legs = legs < 0.45 and S.legs2 or legs < 0.75 and S.legs1 or S[team .. "2"]
					local lf = along and { top = legs, a0 = legs, a1 = legs } or { top = legs, inside = legs, out = legs }
					local knee = dd - dep - 0.48 * k
					box(crowd, f, a + da - w * 0.8, a + da + w * 0.8, knee, dd - dep, z + 0.5 * k, z + 0.66 * k, lf)
				end
				local hw, hh = 0.17 * k, 0.34 * k
				local hd = dd - 0.03 * k
				local head = along and { top = hair, a0 = skin, a1 = skin } or { top = hair, inside = skin, out = hair }
				box(crowd, f, a + da - hw, a + da + hw, hd - hw, hd + hw, zt, zt + hh, head)
			elseif not standing then
				-- an empty seat
				local along = math.abs(f.uy) > 0.5
				local w = 0.27 * k
				local dd = d0 + run * 0.62
				local faces = along and { top = S.seat, a0 = S.seat, a1 = S.seat } or { top = S.seat, inside = S.seat, out = S.seat }
				box(frame, f, a - w, a + w, dd - 0.2 * k, dd + 0.2 * k, z, z + 0.55 * k, faces)
			end
		end
	end
	-- the back wall, above the back row and down behind the stand
	local d = rows * run
	-- (clad outside, with a band of its fans' colour along the top)
	local h = top + M.BACK * k
	local band = S[whose(who, 0.5)]
	box(frame, f, a0, a1, d, d + 0.3 * k, 0, h, { top = S.wall, inside = S.wall, a0 = S.wall, a1 = S.wall })
	box(frame, f, a0, a1, d, d + 0.3 * k, 0, h - 1.6 * k, { out = S.clad })
	box(frame, f, a0, a1, d, d + 0.3 * k, h - 1.6 * k, h - 0.4 * k, { out = band })
	box(frame, f, a0, a1, d, d + 0.3 * k, h - 0.4 * k, h, { out = S.home2 })
	return d + 0.3 * k, top + M.BACK * k
end

-- A floodlight pylon at x, y, its lamps turned to face the way (fx, fy)
local function pylon(m, x, y, k)
	local f = side(0, 1, 0, 0, 1)
	local w = M.MAST * k / 2
	local h = M.PYLON * k
	local L = M.LAMPS
	box(m, f, x - w, x + w, y - w, y + w, 0, h - L[3] * k * 0.5, { top = S.steel, inside = S.steel, out = S.steel, a0 = S.steel, a1 = S.steel })
	-- the bank of lamps, square to the pitch's length (the match's camera looks along it)
	local lw, ld, lh = L[1] * k / 2, L[2] * k / 2, L[3] * k
	local sy = y > 0 and -1 or 1 -- (its lamps face the pitch)
	box(m, f, x - lw, x + lw, y - ld, y + ld, h - lh, h, { top = S.steel, a0 = S.steel, a1 = S.steel,
		inside = sy < 0 and S.lamp or S.steel, out = sy > 0 and S.lamp or S.steel })
end

--- The stadium for a match's pitch: geom is the match's (S.st.geom), k makes its metres
-- this world's. Returns { frame = {P, C}, crowd = {P, C}, grass = {x, y}, outer = {x, y} }:
-- grass is how far out the boards' inside is (to either side, x, and to either end, y),
-- outer how far the stands reach.
function M.build(geom, k)
	local frame, crowd = mesh(), mesh(true)
	local rnd = random(20261210)
	-- (the match's x is along its length: this world's y)
	local X, Y = geom.wall_y * k, geom.wall_x * k
	local gap, deep = M.GAP * k, (M.ROWS * M.RUN + 0.3) * k
	-- the boards, on the walls
	boards(frame, side(X, 0, 1, 1, 0), -Y, Y, k, 0)
	boards(frame, side(X, 0, -1, -1, 0), -Y, Y, k, 3)
	boards(frame, side(Y, 1, 0, 0, 1), -X, X, k, 5)
	boards(frame, side(Y, -1, 0, 0, -1), -X, X, k, 1)
	-- The stands: the two along the sides run the stadium's whole length, into its corners;
	-- the two at the ends fit between them. The home side's fans fill one end, standing on
	-- its terrace, and both sides but for a corner of each by the other end, where the away
	-- side's are, and that end.
	local sx, sy = X + gap, Y + gap -- (where their fronts are)
	local away_end = function(t) -- (along a side stand: its last fifth, at the away end, is theirs)
		return t > 0.8 and "away" or "home"
	end
	stand(frame, crowd, side(sx, 0, 1, 1, 0), -(sy + deep), sy + deep, k, away_end, rnd)
	stand(frame, crowd, side(sx, 0, -1, -1, 0), -(sy + deep), sy + deep, k, function(t)
		return t < 0.2 and "away" or "home"
	end, rnd)
	stand(frame, crowd, side(sy, 1, 0, 0, 1), -sx, sx, k, "away", rnd)
	stand(frame, crowd, side(sy, -1, 0, 0, -1), -sx, sx, k, "home", rnd, true)
	-- a pylon behind each corner
	local px, py = sx + deep + M.PYLON_OUT * k, sy + deep + M.PYLON_OUT * k
	for _, c in ipairs({ { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
		pylon(frame, c[1] * px, c[2] * py, k)
	end
	return { frame = frame, crowd = crowd, grass = { X, Y }, stands = { sx, sy }, outer = { sx + deep, sy + deep } }
end

return M
