-- The stadium round the match's pitch (playground/STADIUM.md: what has been decided about
-- it, what is known to be wrong, how to check a change): advertising boards,
-- stands full of fans in the two sides' colours, and round the backs of the stands the
-- ground's shell (see THE SHELL). (No floodlights: no ground has them.) Pure Lua, no
-- engine: main/match_mode.lua puts what this makes into the stadium's meshes
-- (render/stadium.*), and luajit can run it for a count.
--
-- WHICH STADIUM IS A GROUND'S (play/grounds.lua): what stands it has on which sides, each
-- stand's tiers, what is in its corners. This builds whichever it is given, in SECTIONS:
-- a section is one stretch of stand (a side's, or a corner's, round it), built from
-- its shape's tiers along its own path. Nothing here knows any one ground.
--
-- WHERE IT STANDS IS THE MATCH'S. The boards stand on the match's own walls (its
-- geom.wall_x and wall_y, cfg pitch.margin past the lines): the ball comes back off
-- them. Everything else is behind them, out of play.
--
-- Sizes are in the match's metres, in which a man is 2.69 tall (1.5 times a real one),
-- and are made this world's by k, as the goals are (tools/export_goal.lua). The world
-- has z up and the pitch running along y.
--
-- What it makes: two lists of triangles, `frame` (the boards and the stands: its
-- shadow is thrown on the grass) and `crowd` (the fans, who throw none: theirs would
-- fall on the stand).
--
-- THE TWO VIEWS (opts.view; the owner, 12 Dec 2026: "could we have one model each for the
-- two modes? a game view (like it is now) and a free camera view, that would show the
-- real layout ... we would need to keep the two in sync across every stadium we have").
-- A ground is built one of two ways, both from the one description of it
-- (play/grounds.lua), so the two cannot come apart:
--   "game"  for the match's camera, which is behind the near end's stand and above it.
--           That stand is the low one that shows its fans (play/grounds.lua A STAND SEEN
--           FROM BEHIND) and its shell stands back from it (THE SHELL, AT THE NEAR END).
--           True only from that one camera.
--   "free"  for a replay's free camera, which goes anywhere: the ground as it is. The
--           near end's stand is the same shape as that stand on any other side, and its
--           shell is at its back.
-- Only the near end's stand and the two corners that join it are another way (a block of
-- theirs has near = true); the rest of the ground is the same in both. A block is the
-- same stretch of the ground in both, so main/match_mode.lua changes one for the other.
--
-- THE FANS IN TWO PARTS. In play the match's camera always looks along -y from above,
-- so of a fan it only ever sees his top and the side of him turned to +y. Those are the
-- "seen" part, made as the match starts and drawn all through it. The rest of him (his
-- other sides, his shins) is the "unseen" part: the same fans, made by the same build
-- (its random numbers come out the same every time), drawn only while a replay's free
-- camera, which goes round them, is on. So play costs only what it can see, and a
-- replay sees whole people. Each is P (x, y, z for every corner of every triangle, three
-- corners a triangle, no corner shared), C (the colour slot of each corner, an index
-- into M.SLOTS) and Q (how each corner moves when its fan stands for a goal: THE FANS
-- STAND FOR A GOAL). A triangle's corners go round anticlockwise seen from outside, so the
-- render script's culling hides its back. No normals: render/stadium.fp works a flat
-- face's out of how its place changes across the screen.
local grounds = require("play.grounds")

local M = {}

-- (the match's metres)
M.GAP = 3.0             -- from the boards back to a stand's front wall
M.BOARD_H = 1.4         -- the boards: how high,
M.BOARD_D = 0.3         -- how thick,
M.PANEL = 7.0           -- and how long one advert is
M.FRONT = 2.0           -- a stand's front wall, up to its first row
-- A STAND'S ROWS ON THE SCREEN (why play/grounds.lua builds the near end's another way).
-- The match's camera looks at the far stand (-y) as its rows climb away, so they open out
-- up the screen: each row 0.66 of its run + 0.75 of its rise. It looks down the near
-- stand's (+y) as they climb towards it, so they close up: 0.66 of its run - 0.75 of its
-- rise. So the near stand's rows are shallower and there are more of them (13 of 0.2 up
-- and 1.8 deep are about as deep on the screen as 11 of 0.78 up and 1.1 deep), and deeper
-- (room for his legs in front of each fan): its camera looks at the fans' backs, over each
-- one's head to the row in front, and a row as deep as a fan would show only the backs of
-- their heads.
M.LIFT = 2.6            -- a tier behind another: its first row this much above that one's last, if its shape does not say
M.TIER_WALL = 0.25      -- how thick a tier's front wall is
M.PARAPET = 1.1         -- the front wall stands this much above the first row (to his hands)
M.BACK = 3.2            -- the wall above the back row: higher than a fan there reaches stood with his arms up (FAN_TOP; it was 2.4, and the owner, 12 Dec 2026:
                        -- "the fans in the top rows hands go in front of the roof! looks daft. they should be 'under' the roof")
M.CORNER = 5            -- a round corner: its front's radius, if the ground does not say (corner_radius),
M.CORNER_CUTS = 12      -- how many flat pieces its steps and walls are in round it,
M.RUN_MIN = 1.05        -- and how deep a row of it must be for a fan to sit there
-- THE SHELL (a ground's shell = "concourse": see shell, below), from a stand's back wall out
M.DECK = 14.0           -- the concourse's flat top: how wide (the owner, 12 Dec 2026: "twice the depth", of 7),
M.EDGE = 0.8            -- and how much of its outside edge is rounded off
M.VIEW_UP = 0.75        -- the match's view: a height is drawn this much of its length up the screen (play/gameview.lua's height_k)
M.SHELL_PANEL = 9.0     -- how long one panel of it is, seam to seam,
M.SEAM = 0.14           -- how wide a seam is,
M.SHELL_CUTS = 12       -- how many flat pieces it is in round a corner,
M.SHELL_SEAMS = 3       -- and a seam at every so many of them
M.SHADE_ROWS = 8        -- under the concourse: its shade reaches this many rows down from the back of a stand,
M.SHADE_PART = 0.6      -- but no more than this much of the stand's rows
M.SHADE_STEPS = 4       -- and is this many steps deep at the back row (render/stadium.fp UNDER: how dark a step is)
M.SEAT = 1.35           -- one place in a row to the next (a fan is built as a footballer is: as wide across his arms)
M.CHUNKS = 32           -- the fans are in this many blocks, shared among the sections by how many fans each has (only those in the picture are drawn)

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
	"steel",                                   -- the boards' tops and backs
	"ad1", "ad2", "ad3",                       -- the boards' adverts besides the sides' colours
	"deck", "face", "shell",                   -- the shell: its concourse's top, the ends of its panels, its outside wall
} -- (render/stadium.fp and stadium.material have room for 44)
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
	steel = { 0.30, 0.32, 0.34 },
	ad1 = { 0.98, 0.80, 0.18 }, ad2 = { 0.12, 0.14, 0.16 }, ad3 = { 0.15, 0.62, 0.42 },
	deck = { 0.74, 0.73, 0.71 }, face = { 0.60, 0.60, 0.59 }, shell = { 0.52, 0.52, 0.52 },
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

-- (keep: "seen" or "unseen", for the fans' two parts; "none" to make nothing. P, C and Q
-- are where its corners go: new tables, or what is given (a mesh's own streams); with
-- P = false, nothing is written and only n, how many corners, is counted. Q is how each
-- corner moves when its fan stands: THE FANS STAND FOR A GOAL)
local function mesh(keep, P, C, Q)
	if P == nil then
		P, C, Q = {}, {}, {}
	end
	return { P = P, C = C, Q = Q, n = 0, keep = keep, q = 0 }
end

-- THE FANS STAND FOR A GOAL (the owner, 12 Dec 2026: "Fans should celebrate with arms up,
-- and in a non uniform pattern (eventually all stand)"). Nothing is made again: every
-- corner of a fan carries where it goes when he is on his feet with his arms up, and when
-- he gets up, and render/stadium.vp moves it there (main/match_mode.lua tells it how long
-- ago the goal was, from the match's own ticks, so a replay shows it too). One number a
-- corner, a whole one under 2^24 so that a float holds it exactly:
--   6 bits  how far it moves along x, 6 along y: 32 is none, each step STAND_XY / 31 of a
--           match's metre
--   7 bits  how far up: each step STAND_Z / 127
--   4 bits  when he gets up: his place in the order, 0 to 15 (at random, his own)
--   1 bit   whose fan he is: 0 the home side's, 1 the away side's
-- A corner of the stands has 0: it is never moved (nobody tells its mesh of a goal).
-- HOW HE CELEBRATES is his own too (the owner, 12 Dec 2026, of the first of it, where all
-- of them put their arms up as they stood and all of them jumped: "they should stand
-- first, and then raise their arms - some can raise their arms as they stand, at different
-- timings, the bobbing up and down is awful, maybe only 10% can do that? if they can
-- slightly turn that could work too? some kind of general movement. and punching the
-- air"). Six bits more, in the thousands of a corner's colour slot (render/stadium.vp
-- takes them off before the colour is looked up): which of 32 kinds he is, at random
-- (when his arms go up after he is on his feet, whether he jumps, whether he punches the
-- air with one fist and leaves the other arm down, how he sways), and one bit that is set
-- on his right arm, the one that punches.
-- WHO SWAYS (the owner, 12 Dec 2026, of all of them swaying: "this is better, but i think
-- half of the fans should not move side to side at all and just pockets / random fans
-- do"): one bit more, above those six. About half of them have it: those in a pocket of
-- the stand (`pocket`: patches a few seats across and a few rows deep, about a third of
-- the seats), and one in five of the rest, at random. The others stand where they are.
M.STAND_XY = 1.2        -- a match's metres: the furthest a corner moves along the ground,
M.STAND_Z = 2.0         -- and up
M.FAN_TOP = 3.1         -- how far above his step a fan reaches: his hands, stood with his arms up, as he jumps (a block of fans is in the picture by this)
local floor = math.floor
local function stood(dx, dy, dz, k, tail)
	local qx = floor(dx / (M.STAND_XY * k) * 31 + 32.5)
	local qy = floor(dy / (M.STAND_XY * k) * 31 + 32.5)
	local qz = floor(dz / (M.STAND_Z * k) * 127 + 0.5)
	qx = qx < 1 and 1 or (qx > 63 and 63 or qx)
	qy = qy < 1 and 1 or (qy > 63 and 63 or qy)
	qz = qz < 0 and 0 or (qz > 127 and 127 or qz)
	return ((qx * 64 + qy) * 128 + qz) * 32 + tail
end

-- UNDER THE CONCOURSE (a ground with a shell): the back rows of a stand are in its shade,
-- the fans and the steps they sit on, deepest at the back row and less row by row down
-- the stand (the owner's picture has the crowd darker towards the back; the owner, 12 Dec
-- 2026: "add a shadow to the crowd to those in the upper tiers"). Rows are counted from
-- the back of the whole stand, through its tiers, so that round a corner where an upper
-- tier dwindles to nothing the shade goes on down into the tier in front (the owner, 12
-- Dec 2026: "The shadow needs to follow round the corner too"). A mesh's `dark` says so
-- for what is made into it: a hundred for each step of shade, which is added to the
-- colour slot of every corner (render/stadium.fp takes it off again and darkens by it).
-- back: how many rows are behind this one; rows: how many the stand has.
local function shade_of(back, rows)
	local reach = math.min(M.SHADE_ROWS, rows * M.SHADE_PART)
	return 100 * math.max(0, math.floor(M.SHADE_STEPS * (1 - back / reach) + 0.5))
end
local DEEP = 100 * M.SHADE_STEPS -- (the back wall's inside: all of it)

-- Whether the match's camera ever sees a face turned that way (ny, nz of its outward
-- normal): it looks along -y, from 41 degrees down (ONE CAMERA) to 53 (MAP)
local function seen_way(ny, nz)
	return ny * 0.75 + nz * 0.66 > 1e-3 or ny * 0.6 + nz * 0.8 > 1e-3
end

-- A triangle a b c of a solid that (px, py, pz) is inside: turned to face out
local function tri(m, slot, ax, ay, az, bx, by, bz, cx, cy, cz, px, py, pz, qa, qb, qc)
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
		qb, qc = qc, qb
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
	slot = slot + (m.dark or 0) + (m.kind or 0)
	C[n + 1], C[n + 2], C[n + 3] = slot, slot, slot
	local Q = m.Q
	if Q then
		if qa == nil then
			qa, qb, qc = m.q, m.q, m.q -- (a rounded piece of a fan moves all in one, unless it is deeper stood: prism)
		end
		Q[n + 1], Q[n + 2], Q[n + 3] = qa, qb, qc
	end
end

-- A flat four-cornered face, a b c d round its edge, whose outside is the way (nx, ny, nz).
-- (Corners are passed as plain numbers, not tables: tens of thousands of fans are made
-- while the match is played, and that makes no garbage.)
-- (qa to qd: how each corner moves when its fan stands, for a fan's limbs; none, m.q)
local function quad(m, slot, ax, ay, az, bx, by, bz, cx, cy, cz, dx, dy, dz, nx, ny, nz, qa, qb, qc, qd)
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
		qb, qd = qd, qb
	end
	local i = n * 3
	P[i + 1], P[i + 2], P[i + 3] = ax, ay, az
	P[i + 4], P[i + 5], P[i + 6] = bx, by, bz
	P[i + 7], P[i + 8], P[i + 9] = cx, cy, cz
	P[i + 10], P[i + 11], P[i + 12] = ax, ay, az
	P[i + 13], P[i + 14], P[i + 15] = cx, cy, cz
	P[i + 16], P[i + 17], P[i + 18] = dx, dy, dz
	slot = slot + (m.dark or 0) + (m.kind or 0)
	for j = n + 1, n + 6 do
		C[j] = slot
	end
	local Q = m.Q
	if Q then
		if qa == nil then
			qa, qb, qc, qd = m.q, m.q, m.q, m.q
		end
		Q[n + 1], Q[n + 2], Q[n + 3], Q[n + 4], Q[n + 5], Q[n + 6] = qa, qb, qc, qa, qc, qd
	end
end

-- A frame of reference for one side of the stadium: u along it, o out of the pitch. A
-- point (a, d, z) of it is a along that side, d further out than its `front`, z up.
-- (x, y: where it is measured from. A side's is the middle of the pitch; a place round a
-- corner has its own, from the middle of the corner's curve: see corner.)
local function side(front, ux, uy, ox, oy)
	return { front = front, ux = ux, uy = uy, ox = ox, oy = oy, x = 0, y = 0 }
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
	local ux, uy, ox, oy, fx, fy = f.ux, f.uy, f.ox, f.oy, f.x, f.y
	local o0, o1 = f.front + d0, f.front + d1
	-- (its four corners on the ground: at a0 or a1 along, d0 or d1 out)
	local x00, y00 = fx + a0 * ux + o0 * ox, fy + a0 * uy + o0 * oy
	local x10, y10 = fx + a1 * ux + o0 * ox, fy + a1 * uy + o0 * oy
	local x11, y11 = fx + a1 * ux + o1 * ox, fy + a1 * uy + o1 * oy
	local x01, y01 = fx + a0 * ux + o1 * ox, fy + a0 * uy + o1 * oy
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

-- A LIMB of a fan: the box a0..a1 along, d0..d1 out, z0..z1 up as he sits, which is the box
-- A0..A1, D0..D1, Z0..Z1 when he stands (THE FANS STAND FOR A GOAL): each corner goes to
-- the same corner of that one, so a face still faces the way it did (what the match's
-- camera sees of him sat is what it sees of him stood). All in slot `slot`; tail: when he
-- gets up and whose he is (stood's). No second box: it stays where it is (his shins).
-- (Its corners' moves are not held to stood's limits here: test/stadium_spec.lua looks at
-- every fan's.)
local STILL = (32 * 64 + 32) * 128 * 32 -- (stood's number for a corner that does not move)
local function limb(m, f, k, tail, slot, a0, a1, d0, d1, z0, z1, A0, A1, D0, D1, Z0, Z1)
	local ux, uy, ox, oy, fx, fy = f.ux, f.uy, f.ox, f.oy, f.x, f.y
	local o0, o1 = f.front + d0, f.front + d1
	local x00, y00 = fx + a0 * ux + o0 * ox, fy + a0 * uy + o0 * oy
	local x10, y10 = fx + a1 * ux + o0 * ox, fy + a1 * uy + o0 * oy
	local x11, y11 = fx + a1 * ux + o1 * ox, fy + a1 * uy + o1 * oy
	local x01, y01 = fx + a0 * ux + o1 * ox, fy + a0 * uy + o1 * oy
	-- (how each of its eight corners moves: 1 to 4 round the bottom as above, 5 to 8 the
	-- top. Worked out as stood does, but the four ways along the ground and the two up
	-- once each: tens of thousands of fans are made while the match is played)
	local q1, q2, q3, q4, q5, q6, q7, q8
	if not m.Q then
		q1 = nil
	elseif A0 == nil then
		q1 = STILL + tail
		q2, q3, q4, q5, q6, q7, q8 = q1, q1, q1, q1, q1, q1, q1
	else
		local sxy, sz = 31 / (M.STAND_XY * k), 127 / (M.STAND_Z * k)
		local da0, da1, dd0, dd1 = (A0 - a0) * sxy, (A1 - a1) * sxy, (D0 - d0) * sxy, (D1 - d1) * sxy
		local c00 = (floor(da0 * ux + dd0 * ox + 32.5) * 64 + floor(da0 * uy + dd0 * oy + 32.5)) * 128
		local c10 = (floor(da1 * ux + dd0 * ox + 32.5) * 64 + floor(da1 * uy + dd0 * oy + 32.5)) * 128
		local c11 = (floor(da1 * ux + dd1 * ox + 32.5) * 64 + floor(da1 * uy + dd1 * oy + 32.5)) * 128
		local c01 = (floor(da0 * ux + dd1 * ox + 32.5) * 64 + floor(da0 * uy + dd1 * oy + 32.5)) * 128
		local w0, w1 = floor((Z0 - z0) * sz + 0.5), floor((Z1 - z1) * sz + 0.5)
		q1, q2, q3, q4 = (c00 + w0) * 32 + tail, (c10 + w0) * 32 + tail, (c11 + w0) * 32 + tail, (c01 + w0) * 32 + tail
		q5, q6, q7, q8 = (c00 + w1) * 32 + tail, (c10 + w1) * 32 + tail, (c11 + w1) * 32 + tail, (c01 + w1) * 32 + tail
	end
	quad(m, slot, x00, y00, z1, x10, y10, z1, x11, y11, z1, x01, y01, z1, 0, 0, 1, q5, q6, q7, q8)
	quad(m, slot, x00, y00, z0, x10, y10, z0, x10, y10, z1, x00, y00, z1, -ox, -oy, 0, q1, q2, q6, q5)
	quad(m, slot, x01, y01, z0, x11, y11, z0, x11, y11, z1, x01, y01, z1, ox, oy, 0, q4, q3, q7, q8)
	quad(m, slot, x00, y00, z0, x01, y01, z0, x01, y01, z1, x00, y00, z1, -ux, -uy, 0, q1, q4, q8, q5)
	quad(m, slot, x10, y10, z0, x11, y11, z0, x11, y11, z1, x10, y10, z1, ux, uy, 0, q2, q3, q7, q6)
end

-- A ROUNDED PIECE of a fan, as the footballer's are round: an upright prism of n sides on a
-- side, ra across (along the side) and rd deep about (ca, cd), from z0 up to z1, then
-- sloping in to `shrink` as wide over `bevel` more, and flat on top. One of its sides
-- faces the pitch. Its sides are `side`'s slot, or front's where they face the pitch or
-- either way along the row (a face, and hair behind it); the slope and the top are top's.
-- (Its corners are kept in these, used again for every fan: no garbage.)
local RX, RY, TX, TY = {}, {}, {}, {}
local QR, QT = {}, {}
local function prism(m, f, ca, cd, ra, rd, z0, z1, n, bevel, shrink, side, top, front)
	local ux, uy, ox, oy, fr, fx, fy = f.ux, f.uy, f.ox, f.oy, f.front, f.x, f.y
	local zt = z1 + bevel
	local px, py, pz = fx + ca * ux + (fr + cd) * ox, fy + ca * uy + (fr + cd) * oy, (z0 + zt) * 0.5
	local step = 2 * math.pi / n
	-- (m.grow: a fan's body, which is this much deeper each way when he is stood. Each of its
	-- corners then has a number of its own: where his body goes, m.sa along the row and
	-- m.sd out from it, and further from its middle by its share of m.grow)
	local grow = m.Q and m.grow
	for i = 1, n do
		local ang = -math.pi / 2 + step / 2 + (i - 1) * step
		local c, s_ = math.cos(ang), math.sin(ang)
		local a, d = ca + ra * c, fr + cd + rd * s_
		RX[i], RY[i] = fx + a * ux + d * ox, fy + a * uy + d * oy
		a, d = ca + ra * shrink * c, fr + cd + rd * shrink * s_
		TX[i], TY[i] = fx + a * ux + d * ox, fy + a * uy + d * oy
		if grow then
			local sa, sd = m.sa, m.sd + grow * s_
			QR[i] = stood(sa * ux + sd * ox, sa * uy + sd * oy, m.sz, m.sk, m.stail)
			sd = m.sd + grow * shrink * s_
			QT[i] = stood(sa * ux + sd * ox, sa * uy + sd * oy, m.sz, m.sk, m.stail)
		end
	end
	for i = 1, n do
		local j = i % n + 1
		local slot = side
		if front and math.sin(-math.pi / 2 + i * step) < 0.3 then
			slot = front
		end
		if grow then
			local ri, rj, ti, tj = QR[i], QR[j], QT[i], QT[j]
			tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z0, RX[j], RY[j], z1, px, py, pz, ri, rj, rj)
			tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z1, RX[i], RY[i], z1, px, py, pz, ri, rj, ri)
			tri(m, top, RX[i], RY[i], z1, RX[j], RY[j], z1, TX[j], TY[j], zt, px, py, pz, ri, rj, tj)
			tri(m, top, RX[i], RY[i], z1, TX[j], TY[j], zt, TX[i], TY[i], zt, px, py, pz, ri, tj, ti)
		else
			tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z0, RX[j], RY[j], z1, px, py, pz)
			tri(m, slot, RX[i], RY[i], z0, RX[j], RY[j], z1, RX[i], RY[i], z1, px, py, pz)
			tri(m, top, RX[i], RY[i], z1, RX[j], RY[j], z1, TX[j], TY[j], zt, px, py, pz)
			tri(m, top, RX[i], RY[i], z1, TX[j], TY[j], zt, TX[i], TY[i], zt, px, py, pz)
		end
	end
	for i = 2, n - 1 do
		if grow then
			tri(m, top, TX[1], TY[1], zt, TX[i], TY[i], zt, TX[i + 1], TY[i + 1], zt, px, py, pz, QT[1], QT[i], QT[i + 1])
		else
			tri(m, top, TX[1], TY[1], zt, TX[i], TY[i], zt, TX[i + 1], TY[i + 1], zt, px, py, pz)
		end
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
-- And as he is when he stands for a goal (THE FANS STAND FOR A GOAL), which each corner
-- carries: on his feet where his shins are, so his body is up by the length of his thighs
-- and forward over them, and both arms straight up, a little apart, his hands above his
-- head.
-- (Sizes in the match's metres.)
local MUTED = { S.navy, S.olive, S.brown, S.wine, S.denim }
-- WHERE HE STANDS (the owner, 12 Dec 2026, of the stands along the touchlines, whose fans
-- are seen from the side: "the side on ones look weird tho. I think we need to stagger
-- where they are standing in their rows slightly as they get up, so there is not the long
-- grey lines between the rows. they also look very thin - could the models be made a bit
-- deeper maybe (from the side)"). They all stood over their feet, at the front of a row
-- 1.1 m deep, and a body 0.54 m deep left 0.65 m of step bare behind every row. Now each
-- stands his own distance back from there, up to STOOD_BACK (the furthest back is about
-- where he sat), a little to one side or the other, and stood he is deeper: his body by
-- STOOD_DEEP each way, his legs and arms with it. Sat, he is as he was.
-- (That left 28 in a hundred of a touchline stand bare step, in a picture of it, and the
-- owner, the same day: "the grey lines on the sides are still too much grey". So stood he
-- is as deep as he is wide, 0.8 m, and his arms lean, each fan's his own way, up to
-- STOOD_LEAN forward or back at his hands.)
local STOOD_BACK = 0.4   -- a fan's own metres: how far back from over his feet a fan stands, at the most
local STOOD_ALONG = 0.12 -- and how far along the row, from one side to the other
local STOOD_DEEP = 0.2   -- how much deeper his body is each way, stood
local STOOD_LEAN = 0.22  -- how far forward or back of his shoulders his hands are, at the most

-- Is the seat at x, y (a match's metres, over k) in a pocket of fans who sway (WHO SWAYS)?
-- Two waves across the ground, each bent by the other, so that the patches are of no one
-- shape or size: a few metres across, and about a third of the ground between them.
local SWAY_LONE = 0.2 -- of those in no pocket, how many sway
local function pocket(x, y)
	return math.sin(x * 0.55 + 1.2 * math.sin(y * 0.31)) * math.sin(y * 0.75 + 1.2 * math.sin(x * 0.37) + 1.0) > 0.2
end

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
	-- (when he gets up, of 16: his own, at random; the last of his random numbers, so that
	-- every fan is who he was before they stood)
	local tail = (team == "away" and 16 or 0) + math.min(15, math.floor(rnd() * 16))
	-- (and how he celebrates, of 32 kinds: HOW HE CELEBRATES)
	local kind = 2000 * math.min(31, math.floor(rnd() * 32))
	-- (and whether he sways: WHO SWAYS. His number is drawn whether he is in a pocket or not)
	local lone = rnd() < SWAY_LONE
	local o = (f.front or 0) + cd
	if pocket((f.x + a * f.ux + o * f.ox) / k, (f.y + a * f.uy + o * f.oy) / k) or lone then
		kind = kind + 64000
	end
	crowd.kind = kind
	-- (stood: WHERE HE STANDS. His number for it is drawn after the rest of his)
	local back, along = rnd() * STOOD_BACK * k, (rnd() - 0.5) * STOOD_ALONG * k
	local up = 0.52 * k                      -- his body up by his thighs' length
	local lean = (rnd() - 0.5) * 2 * STOOD_LEAN * k
	local sd, sz = knee + 0.36 * k + back, seat + up -- where his body's middle is, and his seat's height on him
	local fwd = cd - sd
	crowd.q = stood(along * f.ux - fwd * f.ox, along * f.uy - fwd * f.oy, up, k, tail)
	-- his body, from the seat up to his sloping shoulders (stood: STOOD_DEEP deeper each way)
	crowd.grow, crowd.sa, crowd.sd, crowd.sz, crowd.sk, crowd.stail = STOOD_DEEP * k, along, -fwd, up, k, tail
	prism(crowd, f, a, cd, tra, trd, seat - 0.05 * k, seat + 0.62 * k, 6, 0.18 * k, 0.62, shirt, shirt)
	crowd.grow = nil
	-- his head: his face to the pitch, his hair over the top and behind
	local hb = seat + 0.72 * k
	prism(crowd, f, a, cd - 0.03 * k, 0.33 * k, 0.34 * k, hb, hb + 0.48 * k, 8, 0.24 * k, 0.55, hair, hair, skin)
	for side = -1, 1, 2 do
		-- a leg: his thigh out on the seat to his knee (stood: straight up under his body),
		-- and his shin down to the step (stood: under his thigh, where he stands)
		local lx = a + side * 0.2 * k
		local LX = lx + along
		crowd.kind = kind
		limb(crowd, f, k, tail, legs, lx - 0.17 * k, lx + 0.17 * k, knee, front + 0.05 * k, seat - 0.04 * k, seat + 0.24 * k,
			LX - 0.17 * k, LX + 0.17 * k, sd - 0.26 * k, sd + 0.26 * k, seat - 0.04 * k, sz)
		limb(crowd, f, k, tail, legs, lx - 0.15 * k, lx + 0.15 * k, knee, knee + 0.28 * k, z, seat - 0.04 * k,
			LX - 0.15 * k, LX + 0.15 * k, sd - 0.23 * k, sd + 0.23 * k, z, seat - 0.04 * k)
		-- an arm: down his side to the elbow, his forearm along his thigh, his hand on his
		-- knee (stood: straight up from his shoulder, his forearm above it and a little
		-- out, his hand above his head)
		local ax = a + side * (tra + 0.04 * k)
		local AX = ax + along
		crowd.kind = kind + (side == 1 and 1000 or 0) -- (his right arm)
		limb(crowd, f, k, tail, shirt, ax - 0.1 * k, ax + 0.1 * k, cd - 0.12 * k, cd + 0.12 * k, seat + 0.22 * k, seat + 0.62 * k,
			AX - 0.1 * k, AX + 0.1 * k, sd + 0.25 * lean - 0.19 * k, sd + 0.25 * lean + 0.19 * k, sz + 0.5 * k, sz + 1.0 * k)
		local fx = a + side * 0.36 * k
		local ux = AX + side * 0.07 * k
		limb(crowd, f, k, tail, shirt, fx - 0.11 * k, fx + 0.11 * k, knee + 0.12 * k, cd + 0.12 * k, seat + 0.24 * k, seat + 0.44 * k,
			ux - 0.11 * k, ux + 0.11 * k, sd + 0.6 * lean - 0.18 * k, sd + 0.6 * lean + 0.18 * k, sz + 1.0 * k, sz + 1.48 * k)
		local hx = AX + side * 0.12 * k
		limb(crowd, f, k, tail, skin, fx - 0.1 * k, fx + 0.1 * k, knee - 0.02 * k, knee + 0.12 * k, seat + 0.22 * k, seat + 0.4 * k,
			hx - 0.1 * k, hx + 0.1 * k, sd + lean - 0.16 * k, sd + lean + 0.16 * k, sz + 1.48 * k, sz + 1.7 * k)
	end
	crowd.q, crowd.kind = 0, 0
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

-- A stand's tiers as they are built, from its shape (play/grounds.lua), in this world's
-- sizes. For each tier: d (how far back from the stand's front its rows begin), z (its
-- first row's step), base (what it stands on: the ground, or the back row of the tier in
-- front), walk (the walkway before it), rows, rise, run, row0 (how many rows are in front
-- of its first). And of the whole stand: depth (how far back it reaches, its back wall
-- with it), top (its back row's step) and rows (how many in all).
local function layout(shape, k)
	local tiers, d, z, rows = {}, 0, 0, 0
	for t, tier in ipairs(shape.tiers) do
		local T = { rows = tier.rows, rise = tier.rise * k, run = tier.run * k, base = z, row0 = rows, walk = 0 }
		if t == 1 then
			T.z = (shape.front or M.FRONT) * k
		else
			T.walk = (tier.walk or 0) * k
			d = d + T.walk + M.TIER_WALL * k
			T.z = z + (tier.lift or M.LIFT) * k
		end
		T.d = d
		d = d + T.rows * T.run
		z = T.z + (T.rows - 1) * T.rise
		rows = rows + T.rows
		tiers[t] = T
	end
	return { tiers = tiers, depth = d + 0.3 * k, top = z, rows = rows }
end

-- ONE SECTION OF STAND, straight: a0 to a1 along its side, its tiers (L: layout's) rising
-- away from the pitch one behind another, full of fans (`who`: whose). The fans go in
-- `crowd` (its nb blocks, first to last along it; a block not asked for is nil) and the
-- rest in `frame`. n is its number: its fans' seeds.
-- (shaded: its back rows are in the concourse's shade)
local function stand(frame, crowd, nb, f, a0, a1, k, who, n, pause, L, shaded)
	local wt = M.TIER_WALL * k
	local band = S[whose(who, 0.5)]
	local seats = math.floor((a1 - a0) / (M.SEAT * k))
	local pitch = (a1 - a0) / seats
	for ti, T in ipairs(L.tiers) do
		local run, rise = T.run, T.rise
		if frame then
			local w0 = T.d - wt
			-- the walkway in front of it, level with the back row of the tier in front
			if T.walk > 0 then
				box(frame, f, a0, a1, w0 - T.walk, w0, T.base, T.base, { top = S.tread })
				box(frame, f, a0, a1, w0 - T.walk, w0, 0, T.base, { a0 = S.wall, a1 = S.wall })
			end
			-- its front wall, up past its first row to hide the front row's legs, with a band
			-- of its fans' colour along its top
			local h = T.z + M.PARAPET * k
			local lo = h - 0.3 * k
			box(frame, f, a0, a1, w0, T.d, T.base, lo, { inside = S.wall, out = S.wall })
			box(frame, f, a0, a1, w0, T.d, 0, lo, { a0 = S.wall, a1 = S.wall })
			box(frame, f, a0, a1, w0, T.d, lo, h, { top = S.wall, inside = band, out = S.wall, a0 = band, a1 = band })
		end
		for i = 0, T.rows - 1 do
			local d0, d1, z = T.d + i * run, T.d + (i + 1) * run, T.z + i * rise
			local z0 = i == 0 and T.base or z - rise
			local dark = shaded and shade_of(L.rows - 1 - (T.row0 + i), L.rows) or 0
			if frame then
				-- a row's step: its riser and its tread, and its two ends
				box(frame, f, a0, a1, d0, d1, z0, z, { a0 = S.wall, a1 = S.wall })
				frame.dark = dark
				box(frame, f, a0, a1, d0, d1, z0, z, { inside = S.riser })
				box(frame, f, a0, a1, d0, d1, z, z, { top = S.tread })
				frame.dark = 0
				if pause then
					pause()
				end
				-- (and the stand under it, down to the ground at its ends)
				box(frame, f, a0, a1, d0, d1, 0, z0, { a0 = S.wall, a1 = S.wall })
			end
			-- the places along it, a fan in every one (in his block)
			for j = 0, seats - 1 do
				local a = a0 + (j + 0.5) * pitch
				local u = (a - a0) / (a1 - a0)
				local block = crowd[math.min(nb, math.floor(u * nb) + 1)]
				if block then
					seat_seed(n, T.row0 + i, j)
					block.dark = dark
					fan(block, f, a, d0, z, k, rnd, whose(who, u), run)
					if pause then
						pause()
					end
				end
			end
		end
	end
	if not frame then
		return
	end
	-- the back wall, above the back row and down behind the stand
	local d = L.depth - 0.3 * k
	-- (clad outside, with a band of its fans' colour along the top)
	local h = L.top + M.BACK * k
	box(frame, f, a0, a1, d, d + 0.3 * k, 0, h, { top = S.wall, a0 = S.wall, a1 = S.wall })
	frame.dark = shaded and DEEP or 0
	box(frame, f, a0, a1, d, d + 0.3 * k, 0, h, { inside = S.wall })
	frame.dark = 0
	box(frame, f, a0, a1, d, d + 0.3 * k, 0, h - 1.6 * k, { out = S.clad })
	box(frame, f, a0, a1, d, d + 0.3 * k, h - 1.6 * k, h - 0.4 * k, { out = band })
	box(frame, f, a0, a1, d, d + 0.3 * k, h - 0.4 * k, h, { out = S.home2 })
end

-- ROUND A CORNER: the stand that joins a side's stand to an end's, its rows curved. It
-- turns about a place a little inside the corner of the two stands' fronts (c.x, c.y),
-- so that its own front is a curve of radius c.r0 and not a point; a place in it is an
-- angle round (c.th0, where the side's stand ends, to c.th0 + c.dth, where the end's
-- does) and a depth out from that front.
--
-- The two stands it joins need not be the same shape, so it is ONE SHAPE TURNING INTO THE
-- OTHER as it goes round. Of each tier, how deep a row is, how much it rises, how deep
-- the whole tier is, its wall and its walkway are the side's at one end and the end's at
-- the other, and between them eased (smooth: not at all at either end, so that a row
-- leaves each stand along its own line). How many rows the tier has there is then how
-- many of that depth fit in it: so where one stand has more rows than the other, the
-- back rows END ONE AT A TIME on the way round, each whole until it does, and every row
-- but the one ending is deep enough to sit in. A tier that only one of the two has is the
-- same: of no depth at the other's end, its rows beginning one by one from there.
-- A fan sits in a row only where it is deep enough for him (M.RUN_MIN).
local function smooth(u)
	return u * u * (3 - 2 * u)
end

-- The two stands' tiers (layout's), each beside the other's: for corner
local function pair(A, B, k)
	local wt = M.TIER_WALL * k
	local function one(L, t, other)
		local T = L.tiers[t]
		if T then
			return { z = T.z, lift = T.z - T.base, walk = T.walk, wt = wt, n = T.rows, run = T.run, rise = T.rise }
		end
		-- (a tier it has not: none of it, with rows as the other's)
		local O = other.tiers[t]
		return { z = 0, lift = 0, walk = 0, wt = 0, n = 0, run = O.run, rise = O.rise }
	end
	local P = { tiers = {}, rows = 0 }
	for t = 1, math.max(#A.tiers, #B.tiers) do
		local a, b = one(A, t, B), one(B, t, A)
		P.tiers[t] = { a = a, b = b, n = math.max(a.n, b.n), row0 = P.rows }
		P.rows = P.rows + P.tiers[t].n
	end
	return P
end

-- The corner's shape at s of the way from the side's stand (0) to the end's (1), into E:
-- E.tiers[t] = { w0, d (where its front wall and its rows begin), base (what it stands
-- on), z (its first row's step), run, rise, deep (how deep all its rows are), n (how many
-- rows that is: not a whole number) }, E.D (how far back the rows reach) and E.top (the
-- back row's step)
local function shape_at(P, s, E)
	E = E or { tiers = {} }
	local back, top = 0, 0
	for t, T in ipairs(P.tiers) do
		local a, b = T.a, T.b
		local e = E.tiers[t] or {}
		E.tiers[t] = e
		local wt = a.wt + (b.wt - a.wt) * s
		if t == 1 then
			e.w0, e.d, e.base, e.z = -wt, 0, 0, a.z + (b.z - a.z) * s
		else
			e.w0 = back + a.walk + (b.walk - a.walk) * s
			e.d, e.base = e.w0 + wt, top
			e.z = top + a.lift + (b.lift - a.lift) * s
		end
		e.run, e.rise = a.run + (b.run - a.run) * s, a.rise + (b.rise - a.rise) * s
		e.deep = a.n * a.run + (b.n * b.run - a.n * a.run) * s
		e.n = e.deep / e.run
		back, top = e.d + e.deep, e.z + math.max(0, e.n - 1) * e.rise
	end
	E.D, E.top = back, top
	return E
end
-- (how far out row i of a tier begins there, i from 0, a row it has not there at its
-- back; and how high its step is)
local function front_of(e, i)
	return e.d + math.min(i * e.run, e.deep)
end
local function step_of(e, i)
	return e.z + math.min(i, math.max(0, e.n - 1)) * e.rise
end

-- The places in row i of a corner's tier t: how many fans sit along it, and (in CUM) how
-- far along the row each of STEPS equal turns of it has got, counting only where the row
-- is deep enough to sit in. (c.at: its shape in the middle of each of those turns.)
local STEPS = 24
local CUM = {}
local function row_seats(c, t, i, k)
	local len, turn = 0, math.abs(c.dth) / STEPS
	CUM[0] = 0
	for q = 1, STEPS do
		local e = c.at[q].tiers[t]
		local f0, f1 = front_of(e, i), front_of(e, i + 1)
		if f1 - f0 >= M.RUN_MIN * k then
			len = len + (c.r0 + f1 - 0.33 * k) * turn -- (along where they sit: at the row's back)
		end
		CUM[q] = len
	end
	return math.floor(len / (M.SEAT * k)), len
end

-- One corner (c: M.sections'), as stand is one stretch of a side: its steps and walls in
-- `frame`, in M.CORNER_CUTS flat pieces round it; its fans in `crowd` (its nb blocks,
-- first to last round it)
local F = { front = 0, ux = 0, uy = 0, ox = 0, oy = 0, x = 0, y = 0 }
local HERE = { tiers = {} }
-- (how deep in the concourse's shade row i of tier t is at a place in a corner, E its
-- shape there: by how many rows are behind it there, in its own tier and those behind)
local function shade_at(E, t, i)
	local rows, back = 0, 0
	for u, e in ipairs(E.tiers) do
		local n = e.n >= 0.5 and math.ceil(e.n - 1e-6) or 0
		rows = rows + n
		if u == t then
			back = math.max(0, n - 1 - i)
		elseif u > t then
			back = back + n
		end
	end
	return shade_of(back, math.max(1, rows))
end

local function corner(frame, crowd, nb, c, k, pause, shaded)
	local P, r0, cx, cy = c.P, c.r0, c.x, c.y
	local band = S[c.who]
	if frame then
		local N = M.CORNER_CUTS
		local par = M.PARAPET * k
		for j = 0, N - 1 do
			if pause then
				pause()
			end
			-- (the piece between two cuts across it, 1 and 2, and its shape at each)
			local E1, E2 = shape_at(P, smooth(j / N)), shape_at(P, smooth((j + 1) / N))
			local t1, t2 = c.th0 + c.dth * j / N, c.th0 + c.dth * (j + 1) / N
			local c1, n1, c2, n2 = math.cos(t1), math.sin(t1), math.cos(t2), math.sin(t2)
			local mx, my = math.cos((t1 + t2) / 2), math.sin((t1 + t2) / 2)
			-- a level piece from depth d to e (at each cut), z up
			local function flat(slot, d1, d2, e1, e2, z1, z2)
				if e1 - d1 < 1e-6 and e2 - d2 < 1e-6 then
					return
				end
				quad(frame, slot, cx + (r0 + d1) * c1, cy + (r0 + d1) * n1, z1, cx + (r0 + d2) * c2, cy + (r0 + d2) * n2, z2,
					cx + (r0 + e2) * c2, cy + (r0 + e2) * n2, z2, cx + (r0 + e1) * c1, cy + (r0 + e1) * n1, z1, 0, 0, 1)
			end
			-- an upright piece at depth d, from lo up to hi, facing the pitch (way -1) or out (1)
			local function wall(slot, d1, d2, lo1, lo2, hi1, hi2, way)
				if hi1 - lo1 < 1e-6 and hi2 - lo2 < 1e-6 then
					return
				end
				local x1, y1, x2, y2 = cx + (r0 + d1) * c1, cy + (r0 + d1) * n1, cx + (r0 + d2) * c2, cy + (r0 + d2) * n2
				quad(frame, slot, x1, y1, lo1, x2, y2, lo2, x2, y2, hi2, x1, y1, hi1, way * mx, way * my, 0)
			end
			for t, T in ipairs(P.tiers) do
				local e1, e2 = E1.tiers[t], E2.tiers[t]
				local z1, z2 = e1.z, e2.z
				-- the walkway in front of it, from the back of the tier in front
				if t > 1 then
					local p1, p2 = E1.tiers[t - 1], E2.tiers[t - 1]
					flat(S.tread, p1.d + p1.deep, p2.d + p2.deep, e1.w0, e2.w0, e1.base, e2.base)
				end
				-- its front wall, the band of its fans' colour along the top
				wall(S.wall, e1.w0, e2.w0, e1.base, e2.base, z1 + par - 0.3 * k, z2 + par - 0.3 * k, -1)
				wall(band, e1.w0, e2.w0, z1 + par - 0.3 * k, z2 + par - 0.3 * k, z1 + par, z2 + par, -1)
				flat(S.wall, e1.w0, e2.w0, e1.d, e2.d, z1 + par, z2 + par)
				wall(S.wall, e1.d, e2.d, z1, z2, z1 + par, z2 + par, 1)
				-- its rows: each one's riser and tread
				for i = 0, T.n - 1 do
					local p1, p2 = e1.base, e2.base
					if i > 0 then
						p1, p2 = step_of(e1, i - 1), step_of(e2, i - 1)
					end
					local y1, y2 = step_of(e1, i), step_of(e2, i)
					frame.dark = shaded and shade_at(E1, t, i) or 0
					wall(S.riser, front_of(e1, i), front_of(e2, i), p1, p2, y1, y2, -1)
					flat(S.tread, front_of(e1, i), front_of(e2, i), front_of(e1, i + 1), front_of(e2, i + 1), y1, y2)
					frame.dark = 0
				end
			end
			-- the back wall, clad outside as a stand's is
			local D1, D2 = E1.D, E2.D
			local h1, h2 = E1.top + M.BACK * k, E2.top + M.BACK * k
			local o1, o2 = D1 + 0.3 * k, D2 + 0.3 * k
			frame.dark = shaded and DEEP or 0
			wall(S.wall, D1, D2, E1.top, E2.top, h1, h2, -1)
			frame.dark = 0
			flat(S.wall, D1, D2, o1, o2, h1, h2)
			wall(S.clad, o1, o2, 0, 0, h1 - 1.6 * k, h2 - 1.6 * k, 1)
			wall(band, o1, o2, h1 - 1.6 * k, h2 - 1.6 * k, h1 - 0.4 * k, h2 - 0.4 * k, 1)
			wall(S.home2, o1, o2, h1 - 0.4 * k, h2 - 0.4 * k, h1, h2, 1)
		end
	end
	-- the fans: along each row, a place every M.SEAT of its length, each sat square to
	-- the curve there (his own frame, measured from the middle of the curve)
	F.x, F.y, F.front = cx, cy, r0
	for t, T in ipairs(P.tiers) do
		for i = 0, T.n - 1 do
			local seats, len = row_seats(c, t, i, k)
			local q = 1
			for j = 0, seats - 1 do
				local want = (j + 0.5) * len / seats
				while q < STEPS and CUM[q] < want do
					q = q + 1
				end
				local u = (q - 1 + (want - CUM[q - 1]) / math.max(CUM[q] - CUM[q - 1], 1e-9)) / STEPS
				local block = crowd[math.min(nb, math.floor(u * nb) + 1)]
				if block then
					local th = c.th0 + c.dth * u
					local co, si = math.cos(th), math.sin(th)
					F.ox, F.oy, F.ux, F.uy = co, si, -si, co
					local e = shape_at(P, smooth(u), HERE).tiers[t]
					local d0 = front_of(e, i)
					block.dark = shaded and shade_at(HERE, t, i) or 0
					seat_seed(c.n, T.row0 + i, j)
					fan(block, F, 0, d0, step_of(e, i), k, rnd, c.who, front_of(e, i + 1) - d0)
					if pause then
						pause()
					end
				end
			end
		end
	end
end

-- THE SHELL: what the ground looks like from outside, round the backs of its stands (the
-- owner's picture of 12 Dec 2026, "wrapped concourse"). From a stand's back wall out: the
-- concourse's wide flat top, level with the top of that wall, and at its outside edge one
-- wall straight down to the ground, the edge between them rounded off. Pale concrete, in
-- panels: a seam across it every so often. It is ONE SIMPLE SHAPE: it had a lower ledge
-- round its edge, a dark service ring under that and a base further out, and the owner (12
-- Dec 2026): "Lose the different height steps here please. Needs to be a simple shape.
-- Maybe rounded off if we don't want a sharp edge".
--
-- It is behind every stand. Round a ROUND corner it follows the corner stand's back, so a
-- ground whose corners are all round has one ring right round it. At an OPEN corner it is
-- CUT IN: each stand's shell ends where that stand does, in one upright face, and the
-- corner between the two is open ground right in to the corner of the two stands' fronts.
-- (It went round an open corner, a quarter of an oval about the open square, and the
-- owner, 12 Dec 2026: "can we have four 'cut in' stadium corners instead? rather than a
-- rounded stadium outer and empty space".)
--
-- IT IS LEVEL behind each stand, as high as that stand's back wall, and round a corner
-- as high as the higher of the two stands the corner joins, all the way round. So where two
-- stands of different heights meet it goes STRAIGHT DOWN from one height to the other at
-- the end of the lower stand, in one upright face: it neither slopes (a sloping top is
-- neither one flat face nor one tone of the light) nor goes down in steps round the corner
-- (the owner, 12 Dec 2026: "looks odd from the wide views, like a mistake. straight up
-- and down"). Where it stands higher than the corner stand's back wall, it is walled
-- above that wall on its inside.
--
-- AT THE NEAR END IT IS SET BACK, in the game's view (THE TWO VIEWS; the owner, 12 Dec
-- 2026, of the near stand built as it really is: "that does cut off too much of the
-- crowd ... adjust the outer stadium so there is no overhang BUT still keep a shadow ...
-- keep all dimensions the same in terms of thickness and depth of the physical structure
-- but be as if that area starts immediately after the crowd ... might look terrible so do
-- this as a spike"). The near stand is the low one that shows its fans (play/grounds.lua
-- A STAND SEEN FROM BEHIND), but its shell is as high as that stand would be built on any
-- other side, so the shell is one height right round. A shell that high at the low
-- stand's back would stand in front of its fans: the match's camera is behind it. So it
-- stands back from the stand, towards the camera, by M.VIEW_UP of how much higher it is
-- than the stand's back wall: just far enough that the camera sees its top begin where
-- that wall's top is, and none of the fans is behind it. Between the two is a floor, as
-- high as the stand's back wall, which that camera never sees. (It is a thing of the one
-- camera, and the owner: "tha looks perfect". The free camera has the ground the other
-- way, where nothing is set back.)
--
-- It is made of STATIONS: places along the inside edge of the concourse's top, each with
-- which way is out from there (nx, ny), how high the back wall is there (h) and whether a
-- seam is there: a panel is from one seam to the next. (set: how far it is set back there.)
local function shell_at(st, o)
	return st.x + o * st.nx, st.y + o * st.ny + (st.set or 0)
end
-- (corner: a corner's, all of it as high as the higher of the two stands it joins. Its
-- two ends are closed: a stand's so that an open corner is cut in, a corner's as it may
-- stand higher than the stands it joins. near: it is at the near end, at least that high
-- all along and set back so.)
local function shell(frame, sts, k, corner, near)
	local o1 = M.DECK * k
	local up = 0.03 * k -- (a seam lies this much proud of what it is on)
	-- its rounded edge: a quarter of a circle in two flat pieces, from (o0, the top) by
	-- (om, zm under the top) to (o1, r under the top)
	local r = M.EDGE * k
	local o0, om, zm = o1 - r, o1 - r * (1 - math.sin(math.pi / 4)), r * (1 - math.cos(math.pi / 4))
	-- the panels: which each piece (station i to i + 1) is in, and how high each is
	local of, high = {}, {}
	local n = 0
	for i = 1, #sts - 1 do
		if i == 1 or sts[i].seam then
			n = n + 1
			high[n] = 0
		end
		of[i] = n
		high[n] = math.max(high[n], sts[i].h, sts[i + 1].h)
	end
	if corner or near then
		local most = near or 0
		for p = 1, n do
			most = math.max(most, high[p])
		end
		for p = 1, n do
			high[p] = most
		end
		if near then
			for _, st in ipairs(sts) do
				st.set = M.VIEW_UP * math.max(0, most - st.h)
			end
		end
	end
	for i = 1, #sts - 1 do
		local A, B = sts[i], sts[i + 1]
		local nx, ny = A.nx + B.nx, A.ny + B.ny
		local len = math.sqrt(nx * nx + ny * ny)
		nx, ny = nx / len, ny / len
		local h = high[of[i]]
		local e = math.min(r, h) -- (a shell lower than its edge is round: all edge)
		-- a piece of it from (oa, za) to (ob, zb) of its cut; w: the way it faces
		local function piece(slot, oa, ob, za, zb, wx, wy, wz)
			local x1, y1 = shell_at(A, oa)
			local x2, y2 = shell_at(B, oa)
			local x3, y3 = shell_at(B, ob)
			local x4, y4 = shell_at(A, ob)
			quad(frame, slot, x1, y1, za, x2, y2, za, x3, y3, zb, x4, y4, zb, wx, wy, wz)
		end
		piece(S.deck, 0, o0, h, h, 0, 0, 1)                                       -- the concourse's top
		piece(S.deck, o0, om, h, h - zm * e / r, nx * 0.38, ny * 0.38, 0.92)      -- its edge, rounded off
		piece(S.shell, om, o1, h - zm * e / r, h - e, nx * 0.92, ny * 0.92, 0.38)
		piece(S.shell, o1, o1, h - e, 0, nx, ny, 0)                               -- and its wall, down to the ground
		if (A.set or 0) > 1e-6 or (B.set or 0) > 1e-6 then
			-- (set back: the floor from the stand's back wall to it, and its inside wall above that)
			local low = math.min(A.h, B.h)
			local x1, y1 = shell_at(A, 0)
			local x2, y2 = shell_at(B, 0)
			quad(frame, S.tread, A.x, A.y, low, B.x, B.y, low, x2, y2, low, x1, y1, low, 0, 0, 1)
			quad(frame, S.wall, x1, y1, low, x2, y2, low, x2, y2, h, x1, y1, h, -nx, -ny, 0)
		elseif h - A.h > 1e-6 or h - B.h > 1e-6 then
			-- (where the back wall is lower than the panel: the panel's inside, above the wall)
			quad(frame, S.wall, A.x, A.y, A.h, B.x, B.y, B.h, B.x, B.y, h, A.x, A.y, h, -nx, -ny, 0)
		end
	end
	-- an end of a panel h high, at a station, facing `way` along the ring (1: on, towards
	-- the next station; -1: back): the whole of its cut. What of it the next panel does
	-- not hide is the upright face from one height to the other.
	local function cap(st, h, way)
		local wx, wy = -st.ny * way, st.nx * way
		local e = math.min(r, h)
		local function at(o, z)
			local x, y = shell_at(st, o)
			return x, y, z
		end
		local function four(oa, za, ob, zb, oc, zc, od, zd)
			local x1, y1, z1 = at(oa, za)
			local x2, y2, z2 = at(ob, zb)
			local x3, y3, z3 = at(oc, zc)
			local x4, y4, z4 = at(od, zd)
			quad(frame, S.face, x1, y1, z1, x2, y2, z2, x3, y3, z3, x4, y4, z4, wx, wy, 0)
		end
		four(0, 0, o0, 0, o0, h, 0, h)
		if h - e > 1e-6 then
			four(o0, 0, o1, 0, o1, h - e, o0, h - e)
		end
		four(o0, h - e, o1, h - e, om, h - zm * e / r, o0, h) -- (under its rounded edge)
	end
	-- (which way is on along the ring at each station: the stations may go round either way)
	local function way_on(i)
		local A, B = sts[math.min(i, #sts - 1)], sts[math.min(i, #sts - 1) + 1]
		return ((B.x - A.x) * -A.ny + (B.y - A.y) * A.nx) >= 0 and 1 or -1
	end
	cap(sts[1], high[1], -way_on(1))
	cap(sts[#sts], high[n], way_on(#sts))
	local w = M.SEAM * k * 0.5
	for i, st in ipairs(sts) do
		local h, level = nil, true
		if i > 1 and i < #sts and of[i - 1] ~= of[i] then
			-- between two panels: the higher one's end, where they are not level
			local ha, hb = high[of[i - 1]], high[of[i]]
			level = math.abs(ha - hb) < 1e-6
			h = math.max(ha, hb)
			if not level then
				cap(st, h, (ha > hb and 1 or -1) * way_on(i))
			end
		elseif st.seam and i == 1 then
			h = high[1]
		elseif st.seam and i == #sts then
			h = high[n]
		end
		-- a seam, where it is level: a thin dark strip across the top and down the wall
		if h and level and h > r then
			local tx, ty = -st.ny * w, st.nx * w
			local function strip(oa, ob, za, zb, wx, wy, wz)
				local x1, y1 = shell_at(st, oa)
				local x2, y2 = shell_at(st, ob)
				quad(frame, S.riser, x1 - tx, y1 - ty, za, x1 + tx, y1 + ty, za, x2 + tx, y2 + ty, zb, x2 - tx, y2 - ty, zb, wx, wy, wz)
			end
			strip(0, o0, h + up, h + up, 0, 0, 1)
			strip(o1 + up, o1 + up, h - r, 0, st.nx, st.ny, 0)
		end
	end
end

-- The stations of a ground's shell behind one straight stand (s: M.sections')
local function shell_side(s, k)
	local f, L = s.f, s.L
	local n = math.max(1, math.floor((s.a1 - s.a0) / (M.SHELL_PANEL * k) + 0.5))
	local sts = {}
	for i = 0, n do
		local a = s.a0 + (s.a1 - s.a0) * i / n
		sts[#sts + 1] = { x = f.x + a * f.ux + (f.front + L.depth) * f.ox, y = f.y + a * f.uy + (f.front + L.depth) * f.oy,
			nx = f.ox, ny = f.oy, h = L.top + M.BACK * k, seam = true }
	end
	return sts
end

-- ... round a round corner (c: M.sections'): along the corner stand's back wall, cut where it is
local function shell_round(c, k)
	local sts, N = {}, M.CORNER_CUTS
	for j = 0, N do
		local E = shape_at(c.P, smooth(j / N))
		local th = c.th0 + c.dth * j / N
		local co, si, r = math.cos(th), math.sin(th), c.r0 + E.D + 0.3 * k
		sts[#sts + 1] = { x = c.x + r * co, y = c.y + r * si, nx = co, ny = si, h = E.top + M.BACK * k,
			seam = j > 0 and j < N and j % M.SHELL_SEAMS == 0 }
	end
	return sts
end

-- THE SECTIONS OF A GROUND (play/grounds.lua) round a pitch whose boards are X to either
-- side and Y to either end: every stretch of stand it has, in the order they are
-- numbered. Each is { n (its number: its fans' seeds), name, f (its frame: see side), a0,
-- a1 (along it), who (whose fans: see whose), L (its tiers: layout's), fans (how many),
-- first, blocks (which of the fans' blocks are its: `blocks` of them from `first`) }.
-- The four sides are numbered 1 to 4. Then the ROUND CORNERS the ground has, 5 to 8: each
-- is { n, name, kind = "corner", x, y (what it turns about), r0 (its front's radius), th0,
-- dth (the angle it begins at, where its side's stand ends, and how far round it goes, to
-- its end's), P (the two stands' tiers: pair's), at, back, high, who, fans, first, blocks }. A corner is
-- round only where the ground says so and both its stands are there and reach it; each of
-- those is then r0 shorter at that end, where the curve begins.
-- The match's camera looks along -y with +x to its left: far is -y, left +x.
local SIDES = { "left", "right", "near", "far" }
local CORNERS = { -- (its name, its side's stand and its end's, and which way it is from the middle: x, y)
	{ "far_left", "left", "far", 1, -1 }, { "far_right", "right", "far", -1, -1 },
	{ "near_left", "left", "near", 1, 1 }, { "near_right", "right", "near", -1, 1 },
}
local WHOLE = { 0, 1 }
function M.sections(ground, X, Y, k, view)
	local gap = M.GAP * k
	local sx, sy = X + gap, Y + gap -- (where the stands' fronts are)
	-- (each side's frame, how far it is to either end of it, and which way along it is
	-- down or across the screen: a span is said top to bottom, or left to right)
	local at = {
		left = { f = side(sx, 0, 1, 1, 0), half = sy, way = 1 },
		right = { f = side(sx, 0, -1, -1, 0), half = sy, way = -1 },
		near = { f = side(sy, 1, 0, 0, 1), half = sx, way = -1 },
		far = { f = side(sy, -1, 0, 0, -1), half = sx, way = 1 },
	}
	-- (the away fans' end, if they have one: near, +y, or far)
	local away_y = ground.near and ground.near.fans == "away" and 1 or ground.far and ground.far.fans == "away" and -1 or nil
	local secs = {}
	for n, name in ipairs(SIDES) do
		local g = ground[name]
		if g then
			local s = at[name]
			local span = g.span or WHOLE
			local a0, a1 = (2 * span[1] - 1) * s.half * s.way, (2 * span[2] - 1) * s.half * s.way
			if a0 > a1 then
				a0, a1 = a1, a0
			end
			-- (a side stand's away fans: that much of it, at their end)
			local fans, share, who = g.fans or "home", g.away, nil
			if share and away_y and s.f.uy ~= 0 then
				local last = s.f.uy * away_y > 0 -- (their end is where it ends, not where it begins)
				who = function(u)
					if last then
						return u > 1 - share and "away" or fans
					end
					return u < share and "away" or fans
				end
			end
			-- (the near end's: for the free camera, as it is on any other side: THE TWO VIEWS)
			local L = layout(grounds.shape(g.stand, view == "free" and "far" or name), k)
			secs[#secs + 1] = { n = n, name = name, f = s.f, a0 = a0, a1 = a1, who = who or fans, L = L, blocks = 1, whole = not g.span }
			if name == "near" then
				-- (how high its back row would be, built as on any other side: its shell is that high)
				secs[#secs].as_built = layout(grounds.shape(g.stand, "far"), k).top
				secs[#secs].near = true
			end
			secs[name] = secs[#secs]
		end
	end
	-- the round corners, each between its side's stand and its end's
	local r0 = (ground.corner_radius or M.CORNER) * k
	for n, c in ipairs(CORNERS) do
		local name, by, at_end, cx, cy = c[1], secs[c[2]], secs[c[3]], c[4], c[5]
		local how = type(ground.corners) == "table" and ground.corners[name] or ground.corners
		if how == "round" and by and at_end and by.whole and at_end.whole then
			-- (each stand ends r0 short of the corner: its end that way along it)
			for _, s in ipairs({ by, at_end }) do
				if s.f.ux * cx + s.f.uy * cy > 0 then
					s.a1 = s.a1 - r0
				else
					s.a0 = s.a0 + r0
				end
			end
			local P = pair(by.L, at_end.L, k)
			local corner_ = { n = 4 + n, name = name, kind = "corner", x = cx * (sx - r0), y = cy * (sy - r0), r0 = r0,
				th0 = cx > 0 and 0 or math.pi, dth = cx * cy * math.pi / 2, P = P,
				who = ground[c[3]].fans or "home", fans = 0, blocks = 1, near = c[3] == "near" }
			-- (its shape in the middle of each of STEPS turns of it, for where its fans sit;
			-- and how far back and how high it reaches at the most)
			corner_.at, corner_.back, corner_.high = {}, 0, 0
			for q = 0, STEPS + 1 do
				local E = shape_at(P, q == 0 and 0 or q > STEPS and 1 or smooth((q - 0.5) / STEPS))
				corner_.at[q] = E
				corner_.back, corner_.high = math.max(corner_.back, E.D + 0.3 * k), math.max(corner_.high, E.top)
			end
			for t, T in ipairs(P.tiers) do
				for i = 0, T.n - 1 do
					corner_.fans = corner_.fans + row_seats(corner_, t, i, k)
				end
			end
			secs[#secs + 1] = corner_
		end
	end
	for _, s in ipairs(secs) do
		if not s.kind then
			s.fans = math.floor((s.a1 - s.a0) / (M.SEAT * k)) * s.L.rows
		end
	end
	-- the fans' blocks shared among them: one each, then each of the rest to whichever
	-- has the most fans to a block. (The free camera's sections have the blocks the game's
	-- have, whatever their own fans: a block is the same stretch of the ground in both.)
	if view == "free" then
		local game = M.sections(ground, X, Y, k)
		for _, s in ipairs(secs) do
			s.blocks = game[s.name].blocks
		end
	else
		for _ = #secs + 1, M.CHUNKS do
			local most
			for _, s in ipairs(secs) do
				if not most or s.fans / s.blocks > most.fans / most.blocks then
					most = s
				end
			end
			if not most then
				break
			end
			most.blocks = most.blocks + 1
		end
	end
	local first = 1
	for _, s in ipairs(secs) do
		s.first = first
		first = first + s.blocks
		secs[s.name] = s
	end
	return secs, sx, sy
end

--- The stadium for a match's pitch, or any part of it: geom is the match's (S.st.geom), k
-- makes its metres this world's. Returns { frame, crowd, chunks, grass = {x, y},
-- stands = {x, y}, outer = {x, y} }:
--   frame   the boards and the stands (a mesh: {P, C, n}, n
--           how many corners it has), if opts.frame
--   crowd   the fans, in BLOCKS (each section in so many along its length, so that only
--           those in the picture need be drawn): crowd[i] is block i's mesh, for each
--           block asked for
--   chunks  where each block is: chunks[i] = { x0, x1, y0, y1, top } (as many as the
--           ground has blocks: M.CHUNKS, or none if it has no stand); near = true if it
--           is the near end's, which the free camera has another way (THE TWO VIEWS)
--   two     whether the ground is another way for the free camera at all
--   grass   how far out the boards' inside is, to either side (x) and either end (y);
--           stands, where the stands' fronts are; outer, how far the stands reach
-- opts (all may be left out):
--   ground  which ground (play/grounds.lua): its name, or the ground itself (left out:
--           the default one)
--   view    "game" (the default) or "free": which of THE TWO VIEWS
--   part    "seen" (the default: the fans as the match's camera sees them), "unseen"
--           (the rest of the same fans) or "whole" (both)
--   frame   true: make the frame too
--   blocks  which blocks' fans to make: blocks[i] = true (nil: all of them)
--   pause   called after every fan, and every row of a stand's steps (main/match_mode.lua
--           makes them a little at a time, between frames of play)
--   sinks   where each block's corners go: sinks[i] = { P, C } (a mesh's own streams,
--           written straight into, with no great tables for the garbage collector to go
--           through while the match is played); or false: only counted
function M.build(geom, k, opts)
	opts = opts or {}
	local ground = type(opts.ground) == "table" and opts.ground or grounds.at(opts.ground)
	local part, sinks = opts.part or "seen", opts.sinks
	local keep = part ~= "whole" and part or nil
	local frame = opts.frame and mesh() or nil
	local crowd = {}
	for i = 1, M.CHUNKS do
		if not opts.blocks or opts.blocks[i] then
			if sinks == false then
				crowd[i] = mesh(keep, false)
			else
				local sink = sinks and sinks[i]
				crowd[i] = mesh(keep, sink and sink.P, sink and sink.C, sink and sink.Q)
			end
		end
	end
	local pause = opts.pause
	-- (the match's x is along its length: this world's y)
	local X, Y = geom.wall_y * k, geom.wall_x * k
	-- the boards, on the walls
	if frame then
		boards(frame, side(X, 0, 1, 1, 0), -Y, Y, k, 0)
		boards(frame, side(X, 0, -1, -1, 0), -Y, Y, k, 3)
		boards(frame, side(Y, 1, 0, 0, 1), -X, X, k, 5)
		boards(frame, side(Y, -1, 0, 0, -1), -X, X, k, 1)
	end
	-- The stands: each side's is as long as the pitch and the ground round it, from one
	-- end stand's front to the other's (and an end's, from one side stand's front to the
	-- other's): so at each corner of the ground there is a square that neither is in,
	-- open, or with a stand round it (corner).
	local secs, sx, sy = M.sections(ground, X, Y, k, opts.view)
	local chunks = {}
	local out_x, out_y = 0, 0
	-- (has it a shell: round the backs of all four stands, on a ground that has them all,
	-- the whole of each side. A ring is not begun round less.)
	local ring = ground.shell == "concourse"
	for _, name in ipairs(SIDES) do
		ring = ring and secs[name] ~= nil and secs[name].whole
	end
	for _, s in ipairs(secs) do
		local blocks, any = {}, false
		for g = 1, s.blocks do
			blocks[g] = crowd[s.first + g - 1]
			any = any or blocks[g] ~= nil
		end
		if s.kind == "corner" then
			-- (where each of its blocks is: round its curve, from its front to its back)
			local back = s.back
			for g = 1, s.blocks do
				local c = { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge, top = s.high + M.FAN_TOP * k, near = s.near }
				for q = 0, 4 do
					local th = s.th0 + s.dth * (g - 1 + q / 4) / s.blocks
					for _, r in ipairs({ s.r0 - M.TIER_WALL * k, s.r0 + back }) do
						local x, y = s.x + r * math.cos(th), s.y + r * math.sin(th)
						c.x0, c.x1, c.y0, c.y1 = math.min(c.x0, x), math.max(c.x1, x), math.min(c.y0, y), math.max(c.y1, y)
					end
				end
				chunks[s.first + g - 1] = c
			end
			out_x, out_y = math.max(out_x, back), math.max(out_y, back)
			if frame or any then
				corner(frame, blocks, s.blocks, s, k, pause, ring)
			end
		end
	end
	for _, s in ipairs(secs) do
		local f, a0, a1, L = s.f, s.a0, s.a1, s.L
		if s.kind then
			break -- (the sides are before the corners)
		end
		local high = L.top + M.FAN_TOP * k -- (as high as a fan's hands in the back row, stood with his arms up)
		local blocks, any = {}, false
		for g = 1, s.blocks do
			local i = s.first + g - 1
			blocks[g] = crowd[i]
			any = any or crowd[i] ~= nil
			-- (where the block is: its corners on the ground, from the stand's front to its back)
			local b0, b1 = a0 + (a1 - a0) * (g - 1) / s.blocks, a0 + (a1 - a0) * g / s.blocks
			local c = { x0 = math.huge, x1 = -math.huge, y0 = math.huge, y1 = -math.huge, top = high, near = s.near }
			for _, ad in ipairs({ { b0, 0 }, { b1, 0 }, { b0, L.depth }, { b1, L.depth } }) do
				local x = ad[1] * f.ux + (f.front + ad[2]) * f.ox
				local y = ad[1] * f.uy + (f.front + ad[2]) * f.oy
				c.x0, c.x1, c.y0, c.y1 = math.min(c.x0, x), math.max(c.x1, x), math.min(c.y0, y), math.max(c.y1, y)
			end
			chunks[i] = c
		end
		if f.ox ~= 0 then
			out_x = math.max(out_x, L.depth)
		else
			out_y = math.max(out_y, L.depth)
		end
		if frame or any then
			stand(frame, blocks, s.blocks, f, a0, a1, k, s.who, s.n, pause, L, ring)
		end
	end
	-- the shell: behind each of the four stands, and round each round corner (an open
	-- corner has none: it is cut in)
	if ring then
		-- (how high it is at the near end: as that stand's back wall would be, built as on any other side)
		local near_high = math.max(secs.near.as_built, secs.near.L.top) + M.BACK * k
		if frame then
			for _, name in ipairs(SIDES) do
				shell(frame, shell_side(secs[name], k), k, false, name == "near" and near_high)
			end
			for _, c in ipairs(CORNERS) do
				if secs[c[1]] then
					shell(frame, shell_round(secs[c[1]], k), k, true, c[3] == "near" and near_high)
				end
			end
		end
		local wide = M.DECK * k
		out_x, out_y = out_x + wide, out_y + wide + M.VIEW_UP * (near_high - secs.near.L.top - M.BACK * k)
	end
	return { frame = frame, crowd = crowd, chunks = chunks, grass = { X, Y }, stands = { sx, sy }, outer = { sx + out_x, sy + out_y },
		two = secs.near ~= nil }
end

return M
