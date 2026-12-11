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
-- fall on the stand).
--
-- THE FANS IN TWO PARTS. In play the match's camera always looks along -y from above,
-- so of a fan it only ever sees his top and the side of him turned to +y. Those are the
-- "seen" part, made as the match starts and drawn all through it. The rest of him (his
-- other sides, his shins) is the "unseen" part: the same fans, made by the same build
-- (its random numbers come out the same every time), drawn only while a replay's free
-- camera, which goes round them, is on. So play costs only what it can see, and a
-- replay sees whole people. Each is P (x, y, z for every corner of every triangle, three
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
M.RUN = 1.1             -- how deep a row is: a sat fan, from his knees to his back, with nothing between
-- The stands' rows: how many, and how much higher each is than the one in front. The
-- match's camera looks at the far stand (-y) as its rows climb away, so they open out up
-- the screen; it looks down the near stand's (+y) as they climb towards it, so they close
-- up. The near stand is shallower and has more rows: on the screen it is as deep as the
-- far one (each row 0.66 x 1.1 - 0.75 x 0.2 up the screen, where the far's are 0.66 x 1.1
-- + 0.75 x 0.78: 24 of these are about as deep as 11 of those).
-- The near stand's rows are deeper as well (room for his legs in front of each fan): its
-- camera looks at the fans' backs, over each one's head to the row in front, and a row as
-- deep as a fan would show only the backs of their heads. In a deeper row it shows their
-- shirts too, as in the far stand.
M.SIDE = { rows = 11, rise = 0.78, run = M.RUN }
M.FAR = { rows = 11, rise = 0.78, run = M.RUN }
M.NEAR = { rows = 13, rise = 0.2, run = 1.8 }
M.PARAPET = 1.1         -- the front wall stands this much above the first row (to his hands)
M.BACK = 2.4            -- the wall above the back row
M.SEAT = 1.35           -- one place in a row to the next (a fan is built as a footballer is: as wide across his arms)
M.SPLIT = 8             -- each stand's fans are in this many blocks along it (only those in the picture are drawn)
M.CHUNKS = 4 * M.SPLIT
M.PYLON = 80            -- a floodlight pylon: how tall,
M.MAST = 1.6            -- how thick its mast,
M.LAMPS = { 13, 1.5, 7 } -- and its bank of lamps: wide, deep, tall
M.PYLON_OUT = 3         -- how far out past the stands' corner it stands

-- The colour slots (render/stadium.fp's colours[]; main/match_mode.lua fills the first four
-- from the two sides' kits, so the fans wear the colours of whoever is playing)
-- Some slots are RAMPS, one colour to the next in order (skin, hair, trousers): a fan's is
-- a random place between two neighbours, so no two need be the same. Such a slot's
-- number has that place as its fraction (render/stadium.fp mixes the two).
M.SLOTS = {
	"home", "home2", "away", "away2",          -- the home side's shirt and shorts, the away side's
	"skin1", "skin2", "skin3", "skin4", "skin5", -- skin, lightest to darkest
	"hair1", "hair2", "hair3", "hair4", "hair5", "hair6", "hair7", -- black, browns, blonde, ginger; grey, white
	"legs1", "legs2", "legs3", "legs4", "legs5", -- trousers: neutral, black to stone
	"navy", "olive", "brown", "wine", "denim",  -- and a few in muted colours
	"coat",                                    -- a fan in a coat, not a shirt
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
	skin1 = { 0.97, 0.80, 0.66 }, skin2 = { 0.92, 0.66, 0.46 }, skin3 = { 0.74, 0.50, 0.32 }, skin4 = { 0.50, 0.32, 0.20 }, skin5 = { 0.30, 0.19, 0.12 },
	hair1 = { 0.10, 0.08, 0.08 }, hair2 = { 0.24, 0.15, 0.10 }, hair3 = { 0.46, 0.30, 0.16 }, hair4 = { 0.86, 0.70, 0.40 }, hair5 = { 0.72, 0.34, 0.14 },
	hair6 = { 0.62, 0.62, 0.62 }, hair7 = { 0.92, 0.92, 0.90 },
	legs1 = { 0.11, 0.11, 0.12 }, legs2 = { 0.24, 0.25, 0.27 }, legs3 = { 0.42, 0.43, 0.44 }, legs4 = { 0.60, 0.57, 0.50 }, legs5 = { 0.68, 0.62, 0.48 },
	navy = { 0.20, 0.24, 0.34 }, olive = { 0.36, 0.38, 0.25 }, brown = { 0.40, 0.29, 0.20 }, wine = { 0.38, 0.19, 0.21 }, denim = { 0.30, 0.38, 0.50 },
	coat = { 0.22, 0.24, 0.28 },
	tread = { 0.30, 0.31, 0.33 }, nose = { 0.30, 0.31, 0.33 }, riser = { 0.26, 0.27, 0.29 }, seat = { 0.30, 0.33, 0.40 }, wall = { 0.62, 0.62, 0.60 }, clad = { 0.36, 0.40, 0.46 },
	steel = { 0.30, 0.32, 0.34 }, lamp = { 1.0, 0.96, 0.78 },
	ad1 = { 0.98, 0.80, 0.18 }, ad2 = { 0.12, 0.14, 0.16 }, ad3 = { 0.15, 0.62, 0.42 },
}

-- An advert: its board's colour, and the band across its middle
local ADS = {
	{ "home", "home2" }, { "ad2", "ad1" }, { "home2", "away" }, { "ad3", "home2" }, { "away", "home2" }, { "home2", "home" }, { "ad1", "ad2" },
}

-- (The same fans every time, each from his own seat's numbers: stand n, row, place j. So
-- any block of them can be made by itself, in any order, and comes out the same.)
local seed = 1
-- (a hash of the three, not a sum: a sum would leave each column of seats, or each row,
-- too alike, empty all the way up)
local function seat_seed(n, row, j)
	local h = math.sin(n * 12.9898 + row * 78.233 + j * 37.719) * 43758.5453
	seed = math.floor((h - math.floor(h)) * 2147483645) + 1
	for _ = 1, 2 do
		seed = (seed * 16807) % 2147483647
	end
end
local function rnd()
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end

-- (keep: "seen" or "unseen", for the fans' two parts; "none" to make nothing. P and C are
-- where its corners go: new tables, or what is given (a mesh's own streams); with
-- P = false, nothing is written and only n, how many corners, is counted)
local function mesh(keep, P, C)
	if P == nil then
		P, C = {}, {}
	end
	return { P = P, C = C, n = 0, keep = keep }
end

-- Whether the match's camera ever sees a face turned that way (ny, nz of its outward
-- normal): it looks along -y, from 41 degrees down (ONE CAMERA) to 53 (MAP)
local function seen_way(ny, nz)
	return ny * 0.75 + nz * 0.66 > 1e-3 or ny * 0.6 + nz * 0.8 > 1e-3
end

-- A triangle a b c of a solid that (px, py, pz) is inside: turned to face out
local function tri(m, slot, ax, ay, az, bx, by, bz, cx, cy, cz, px, py, pz)
	local ux, uy, uz = bx - ax, by - ay, bz - az
	local vx, vy, vz = cx - ax, cy - ay, cz - az
	local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
	local len = math.sqrt(nx * nx + ny * ny + nz * nz)
	if len < 1e-12 then
		return
	end
	if nx * (ax - px) + ny * (ay - py) + nz * (az - pz) < 0 then
		ny, nz = -ny, -nz
		bx, by, bz, cx, cy, cz = cx, cy, cz, bx, by, bz
	end
	if m.keep and (m.keep == "none" or (m.keep == "seen") ~= seen_way(ny / len, nz / len)) then
		return
	end
	local n = m.n
	m.n = n + 3
	local P, C = m.P, m.C
	if not P then
		return
	end
	local i = n * 3
	P[i + 1], P[i + 2], P[i + 3] = ax, ay, az
	P[i + 4], P[i + 5], P[i + 6] = bx, by, bz
	P[i + 7], P[i + 8], P[i + 9] = cx, cy, cz
	C[n + 1], C[n + 2], C[n + 3] = slot, slot, slot
end

-- A flat four-cornered face, a b c d round its edge, whose outside is the way (nx, ny, nz).
-- (Corners are passed as plain numbers, not tables: tens of thousands of fans are made
-- while the match is played, and that makes no garbage.)
local function quad(m, slot, ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, nx, ny, nz)
	if m.keep and (m.keep == "none" or (m.keep == "seen") ~= seen_way(ny, nz)) then
		return
	end
	local n = m.n
	m.n = n + 6
	local P, C = m.P, m.C
	if not P then
		return
	end
	local ux, uy, uz = bx - ax, by - ay, bz - az
	local vx, vy, vz = cx - ax, cy - ay, cz - az
	if (uy * vz - uz * vy) * nx + (uz * vx - ux * vz) * ny + (ux * vy - uy * vx) * nz < 0 then
		bx, by, bz, dx, dy, dz = dx, dy, dz, bx, by, bz
	end
	local i = n * 3
	P[i + 1], P[i + 2], P[i + 3] = ax, ay, az
	P[i + 4], P[i + 5], P[i + 6] = bx, by, bz
	P[i + 7], P[i + 8], P[i + 9] = cx, cy, cz
	P[i + 10], P[i + 11], P[i + 12] = ax, ay, az
	P[i + 13], P[i + 14], P[i + 15] = cx, cy, cz
	P[i + 16], P[i + 17], P[i + 18] = dx, dy, dz
	for j = n + 1, n + 6 do
		C[j] = slot
	end
end

-- A frame of reference for one side of the stadium: u along it, o out of the pitch. A
-- point (a, d, z) of it is a along that side, d further out than its `front`, z up.
local function side(front, ux, uy, ox, oy)
	return { front = front, ux = ux, uy = uy, ox = ox, oy = oy }
end

-- A box on a side: a0..a1 along it, d0..d1 out, z0..z1 up; `faces` says which to make and
-- in what slot (top; in, out: towards the pitch and away; a0, a1: its two ends), or is one
-- slot for all five
local ALL = {}
local function box(m, f, a0, a1, d0, d1, z0, z1, faces)
	if type(faces) == "number" then
		ALL.top, ALL.inside, ALL.out, ALL.a0, ALL.a1 = faces, faces, faces, faces, faces
		faces = ALL
	end
	local ux, uy, ox, oy = f.ux, f.uy, f.ox, f.oy
	local o0, o1 = f.front + d0, f.front + d1
	-- (its four corners on the ground: at a0 or a1 along, d0 or d1 out)
	local x00, y00 = a0 * ux + o0 * ox, a0 * uy + o0 * oy
	local x10, y10 = a1 * ux + o0 * ox, a1 * uy + o0 * oy
	local x11, y11 = a1 * ux + o1 * ox, a1 * uy + o1 * oy
	local x01, y01 = a0 * ux + o1 * ox, a0 * uy + o1 * oy
	if faces.top then
		quad(m, faces.top, x00, y00, z1, x10, y10, z1, x11, y11, z1, x01, y01, z1, 0, 0, 1)
	end
	if faces.inside then
		quad(m, faces.inside, x00, y00, z0, x10, y10, z0, x10, y10, z1, x00, y00, z1, -ox, -oy, 0)
	end
	if faces.out then
		quad(m, faces.out, x01, y01, z0, x11, y11, z0, x11, y11, z1, x01, y01, z1, ox, oy, 0)
	end
	if faces.a0 then
		quad(m, faces.a0, x00, y00, z0, x01, y01, z0, x01, y01, z1, x00, y00, z1, -ux, -uy, 0)
	end
	if faces.a1 then
		quad(m, faces.a1, x10, y10, z0, x11, y11, z0, x11, y11, z1, x10, y10, z1, ux, uy, 0)
	end
end

-- A ROUNDED PIECE of a fan, as the footballer's are round: an upright prism of n sides on a
-- side, ra across (along the side) and rd deep about (ca, cd), from z0 up to z1, then
-- sloping in to `shrink` as wide over `bevel` more, and flat on top. One of its sides
-- faces the pitch. Its sides are `side`'s slot, or front's where they face the pitch or
-- either way along the row (a face, and hair behind it); the slope and the top are top's.
-- (Its corners are kept in these, used again for every fan: no garbage.)
local RX, RY, TX, TY = {}, {}, {}, {}
local function prism(m, f, ca, cd, ra, rd, z0, z1, n, bevel, shrink, side, top, front)
	local ux, uy, ox, oy, fr = f.ux, f.uy, f.ox, f.oy, f.front
	local zt = z1 + bevel
	local px, py, pz = ca * ux + (fr + cd) * ox, ca * uy + (fr + cd) * oy, (z0 + zt) * 0.5
	local step = 2 * math.pi / n
	for i = 1, n do
		local ang = -math.pi / 2 + step / 2 + (i - 1) * step
		local c, s_ = math.cos(ang), math.sin(ang)
		local a, d = ca + ra * c, fr + cd + rd * s_
		RX[i], RY[i] = a * ux + d * ox, a * uy + d * oy
		a, d = ca + ra * shrink * c, fr + cd + rd * shrink * s_
		TX[i], TY[i] = a * ux + d * ox, a * uy + d * oy
	end
	for i = 1, n do
		local j = i % n + 1
		local slot = side
		if front and math.sin(-math.pi / 2 + i * step) < 0.3 then
			slot = front
		end
		tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z0, RX[j], RY[j], z1, px, py, pz)
		tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z1, RX[i], RY[i], z1, px, py, pz)
		tri(m, top, RX[i], RY[i], z1, RX[j], RY[j], z1, TX[j], TY[j], zt, px, py, pz)
		tri(m, top, RX[i], RY[i], z1, TX[j], TY[j], zt, TX[i], TY[i], zt, px, py, pz)
	end
	for i = 2, n - 1 do
		tri(m, top, TX[1], TY[1], zt, TX[i], TY[i], zt, TX[i + 1], TY[i + 1], zt, px, py, pz)
	end
end

-- A place between two neighbouring colours of a ramp (see SLOTS): from slot `first`, one
-- of the next `steps` steps, at random
local function ramp(rnd, first, steps)
	return first + math.min(steps - 1, math.floor(rnd() * steps)) + rnd() * 0.999
end

-- ONE FAN, built as the footballer is (doll/doll.glb at the match's size: 2.69 m tall) but
-- sat: a round head as big as his, on a body with sloping shoulders, his arms by his
-- sides, his thighs out on the seat and his shins down to the step. In the row a0 along,
-- whose front is d0 out and whose step is z up; in his side's colours (`team`).
-- (Sizes in the match's metres. All fans sit; to stand, for a goal, comes later.)
local MUTED = { S.navy, S.olive, S.brown, S.wine, S.denim }
local function fan(crowd, f, a, d0, z, k, rnd, team, run)
	-- (his shirt: mostly his side's colour, so that a stand is plainly theirs)
	local r = rnd()
	local shirt = r < 0.82 and S[team] or r < 0.95 and S[team .. "2"] or S.coat
	local skin = ramp(rnd, S.skin1, 4)
	r = rnd()
	local hair
	if r < 0.08 then
		hair = skin -- (bald)
	elseif r < 0.18 then
		hair = ramp(rnd, S.hair6, 1) -- (grey to white)
	elseif r < 0.25 then
		hair = ramp(rnd, S.hair4, 1) -- (blonde to ginger)
	else
		hair = S.hair1 + math.floor(rnd() ^ 1.6 * 3) + rnd() * 0.999 -- (black to blonde, mostly dark)
	end
	-- (his trousers: mostly black to stone, a few in a muted colour)
	r = rnd()
	local legs = r < 0.7 and ramp(rnd, S.legs1, 4) or MUTED[math.min(#MUTED, math.floor(rnd() * #MUTED) + 1)]
	a = a + (rnd() - 0.5) * 0.12 * k
	local seat = z + 0.70 * k                     -- (as high as his shins and boots are long)
	local tra, trd = 0.47 * k, 0.27 * k            -- his body: half as wide, half as deep
	local cd = d0 + run - 0.06 * k - trd + (rnd() - 0.5) * 0.04 * k
	local front = cd - trd
	local knee = front - 0.52 * k
	-- his body, from the seat up to his sloping shoulders
	prism(crowd, f, a, cd, tra, trd, seat - 0.05 * k, seat + 0.62 * k, 6, 0.18 * k, 0.62, shirt, shirt)
	-- his head: his face to the pitch, his hair over the top and behind
	local hb = seat + 0.72 * k
	prism(crowd, f, a, cd - 0.03 * k, 0.33 * k, 0.34 * k, hb, hb + 0.48 * k, 8, 0.24 * k, 0.55, hair, hair, skin)
	for side = -1, 1, 2 do
		-- a leg: his thigh out on the seat to his knee, and his shin down to the step
		local lx = a + side * 0.2 * k
		box(crowd, f, lx - 0.17 * k, lx + 0.17 * k, knee, front + 0.05 * k, seat - 0.04 * k, seat + 0.24 * k, legs)
		box(crowd, f, lx - 0.15 * k, lx + 0.15 * k, knee, knee + 0.28 * k, z, seat - 0.04 * k, legs)
		-- an arm: down his side to the elbow, his forearm along his thigh, his hand on his knee
		local ax = a + side * (tra + 0.04 * k)
		box(crowd, f, ax - 0.1 * k, ax + 0.1 * k, cd - 0.12 * k, cd + 0.12 * k, seat + 0.22 * k, seat + 0.62 * k, shirt)
		local fx = a + side * 0.36 * k
		box(crowd, f, fx - 0.11 * k, fx + 0.11 * k, knee + 0.12 * k, cd + 0.12 * k, seat + 0.24 * k, seat + 0.44 * k, shirt)
		box(crowd, f, fx - 0.1 * k, fx + 0.1 * k, knee - 0.02 * k, knee + 0.12 * k, seat + 0.22 * k, seat + 0.4 * k, skin)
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
-- (`who`: whose), the fans in `crowd` (its M.SPLIT blocks, first to last along it) and the
-- rest in `frame`
local function stand(frame, crowd, f, a0, a1, k, who, n, pause, shape)
	local run, rise, front = shape.run * k, shape.rise * k, M.FRONT * k
	local rows = shape.rows
	local top = front + (rows - 1) * rise
	-- the front wall, up past the first row to hide the front row's legs, with a band of
	-- its fans' colour along its top
	if frame then
		local h, t = front + M.PARAPET * k, 0.25 * k
		local band = S[whose(who, 0.5)]
		box(frame, f, a0, a1, -t, 0, 0, h - 0.3 * k, { inside = S.wall, out = S.wall, a0 = S.wall, a1 = S.wall })
		box(frame, f, a0, a1, -t, 0, h - 0.3 * k, h, { top = S.wall, inside = band, out = S.wall, a0 = band, a1 = band })
	end
	local seats = math.floor((a1 - a0) / (M.SEAT * k))
	local pitch = (a1 - a0) / seats
	for i = 0, rows - 1 do
		local d0, d1, z = i * run, (i + 1) * run, front + i * rise
		local z0 = i == 0 and 0 or z - rise
		if frame then
			-- a row's step: its riser and its tread, and its two ends
			box(frame, f, a0, a1, d0, d1, z0, z, { inside = S.riser, a0 = S.wall, a1 = S.wall })
			box(frame, f, a0, a1, d0, d1, z, z, { top = S.tread })
			-- (and the stand under it, down to the ground at its ends)
			box(frame, f, a0, a1, d0, d1, 0, z0, { a0 = S.wall, a1 = S.wall })
		end
		-- the places along it, a fan in every one (in his block)
		for j = 0, seats - 1 do
			local a = a0 + (j + 0.5) * pitch
			local t = (a - a0) / (a1 - a0)
			local block = crowd[math.min(M.SPLIT, math.floor(t * M.SPLIT) + 1)]
			if block then
				seat_seed(n, i, j)
				fan(block, f, a, d0, z, k, rnd, whose(who, t), run)
				if pause then
					pause()
				end
			end
		end
	end
	if not frame then
		return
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

--- The stadium for a match's pitch, or any part of it: geom is the match's (S.st.geom), k
-- makes its metres this world's. Returns { frame, crowd, chunks, grass = {x, y},
-- stands = {x, y}, outer = {x, y} }:
--   frame   the boards, the stands, the pylons (a mesh: {P, C, n}, n
--           how many corners it has), if opts.frame
--   crowd   the fans, in BLOCKS (each stand in M.SPLIT along its length, so that only
--           those in the picture need be drawn): crowd[i] is block i's mesh, for each
--           block asked for
--   chunks  where each block is: chunks[i] = { x0, x1, y0, y1, top }
--   grass   how far out the boards' inside is, to either side (x) and either end (y);
--           stands, where the stands' fronts are; outer, how far the stands reach
-- opts (all may be left out):
--   part    "seen" (the default: the fans as the match's camera sees them) or "unseen"
--           (the rest of the same fans)
--   frame   true: make the frame too
--   blocks  which blocks' fans to make: blocks[i] = true (nil: all of them)
--   pause   called after every fan (main/match_mode.lua makes them a little at a time,
--           between frames of play)
--   sinks   where each block's corners go: sinks[i] = { P, C } (a mesh's own streams,
--           written straight into, with no great tables for the garbage collector to go
--           through while the match is played); or false: only counted
function M.build(geom, k, opts)
	opts = opts or {}
	local part, sinks = opts.part or "seen", opts.sinks
	local frame = opts.frame and mesh() or nil
	local crowd = {}
	for i = 1, M.CHUNKS do
		if not opts.blocks or opts.blocks[i] then
			if sinks == false then
				crowd[i] = mesh(part, false)
			else
				local sink = sinks and sinks[i]
				crowd[i] = mesh(part, sink and sink.P, sink and sink.C)
			end
		end
	end
	local pause = opts.pause
	-- (the match's x is along its length: this world's y)
	local X, Y = geom.wall_y * k, geom.wall_x * k
	local gap = M.GAP * k
	local function depth(shape) -- (how far back a stand reaches from its front)
		return (shape.rows * shape.run + 0.3) * k
	end
	local deep, far, near = depth(M.SIDE), depth(M.FAR), depth(M.NEAR)
	-- the boards, on the walls
	if frame then
		boards(frame, side(X, 0, 1, 1, 0), -Y, Y, k, 0)
		boards(frame, side(X, 0, -1, -1, 0), -Y, Y, k, 3)
		boards(frame, side(Y, 1, 0, 0, 1), -X, X, k, 5)
		boards(frame, side(Y, -1, 0, 0, -1), -X, X, k, 1)
	end
	-- The stands: the two along the sides run the stadium's whole length, into its corners;
	-- the two at the ends fit between them. The home side's fans fill one end and both
	-- sides but for a corner of each by the other end, where the away side's are, and
	-- that end.
	local sx, sy = X + gap, Y + gap -- (where their fronts are)
	local away_end = function(t) -- (along a side stand: its last fifth, at the away end, is theirs)
		return t > 0.8 and "away" or "home"
	end
	local chunks = {}
	local function one(n, f, a0, a1, who, shape)
		local reach = depth(shape)
		local high = (M.FRONT + (shape.rows - 1) * shape.rise + 2.3) * k -- (as high as a fan's head in the back row)
		local blocks = {}
		for g = 1, M.SPLIT do
			local i = (n - 1) * M.SPLIT + g
			blocks[g] = crowd[i]
			-- (where the block is: its corners on the ground, from the stand's front to its back)
			local b0, b1 = a0 + (a1 - a0) * (g - 1) / M.SPLIT, a0 + (a1 - a0) * g / M.SPLIT
			local c = { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge, top = high }
			for _, ad in ipairs({ { b0, 0 }, { b1, 0 }, { b0, reach }, { b1, reach } }) do
				local x = ad[1] * f.ux + (f.front + ad[2]) * f.ox
				local y = ad[1] * f.uy + (f.front + ad[2]) * f.oy
				c.x0, c.x1, c.y0, c.y1 = math.min(c.x0, x), math.max(c.x1, x), math.min(c.y0, y), math.max(c.y1, y)
			end
			chunks[i] = c
		end
		if frame or next(blocks) then
			stand(frame, blocks, f, a0, a1, k, who, n, pause, shape)
		end
	end
	-- (the side stands run from the far stand's back, -y, to the near one's, +y)
	one(1, side(sx, 0, 1, 1, 0), -(sy + far), sy + near, away_end, M.SIDE)
	one(2, side(sx, 0, -1, -1, 0), -(sy + near), sy + far, function(t)
		return t < 0.2 and "away" or "home"
	end, M.SIDE)
	one(3, side(sy, 1, 0, 0, 1), -sx, sx, "away", M.NEAR)
	one(4, side(sy, -1, 0, 0, -1), -sx, sx, "home", M.FAR)
	-- a pylon behind each corner
	local px = sx + deep + M.PYLON_OUT * k
	for _, c in ipairs({ { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
		if frame then
			pylon(frame, c[1] * px, c[2] > 0 and sy + near + M.PYLON_OUT * k or -(sy + far + M.PYLON_OUT * k), k)
		end
	end
	return { frame = frame, crowd = crowd, chunks = chunks, grass = { X, Y }, stands = { sx, sy }, outer = { sx + deep, sy + math.max(far, near) } }
end

return M
