-- THE MOVING THINGS IN THE WORLD BEYOND THE STADIUM: who moves, where each is at a time, and
-- which of our pictures it shows in what colour. Pure Lua, no engine: world/life_draw.lua puts
-- them on the screen, test/life_spec.lua runs them through time. Everything is worked out from
-- the place's life.json (tools/world/life.py: real polylines in metres on the pitch's axes, u
-- across to the picture's right, v along to its top), a seed and the clock, so the same seed
-- and clock give the same picture (stills, tests) and nothing is carried from frame to frame
-- but where in a polyline each mover was last (to find it again quickly).
--
-- The owner chose all four kinds (12 Dec 2026: "Cars and buses", "Fans walking to the
-- ground", "Trains and boats", "Clouds, birds, a blimp"), for "a fun and engaging world
-- around the stadium" in "simple pixel style art". So:
--   - CARS, VANS AND BUSES on level 1's roads, along the real lines at their class's pace,
--     keeping LEFT (this is England) by half a lane, spaced so none sits on another: each way
--     of a road is a LANE whose vehicles all go at its one speed, round a loop of its length
--     and a gap past its end (a vehicle that reaches the end leaves, faded, and comes back at
--     the start: there are no junctions). A bus (main roads only) stops a few seconds now and
--     then; the vehicle behind it is placed far enough back never to reach it. A one-way
--     road is driven down its middle (most are roundabouts and slip roads, too tightly
--     curved for a line off to one side), and no road is driven across the stadium's
--     cleared forecourt (place.json's footprint), which the pictures pave over.
--   - Level 2's main roads: the same, as dots of one pixel (a bus two), more of them near
--     the ground, and never a dark one (it would not be seen on the road).
--   - FANS in small groups walk each of life.json's walks at walking pace, in the two sides'
--     shirts, to the forecourt's edge (where the turnstile queues are painted), and start
--     again from the far end. Away fans walk the routes that start nearest the station.
--   - TRAINS: the lines end at the station (a terminus). Two trains, on the two longest lines
--     into it, run in from the edge, slow to a stop at the platform's end, wait, and go back
--     out; each carriage on the rails at both its ends, so a train bends round a curve.
--   - BOATS: a few slow cruisers on the river, keeping right, each with its wake.
--   - THE SKY: a flock of birds now and then, and an airship circling the ground with its
--     shadow. No clouds (M.SKY.clouds 0): there were twelve, dithered shadows drifting over
--     the ground, until the owner saw them, 12 Dec 2026: "I noticed some pixelated cloud
--     cover sometimes go over the pitch. not needed. please get rid of that".
-- What each looks like is tools/world/sprites.py's (world/life_sheet.lua): every picture is
-- upright in the pixel grid of the level it belongs to, a vehicle drawn at 16 headings, and
-- here each mover is put on whole pixels of that level (COL, ROW: its picture's top left).
--
-- WHAT IT COSTS. The movers are made once (life.new), at most CAP of them, and kept in flat
-- arrays of numbers; update writes over them and makes nothing. A lane whose box is outside
-- the ground in the picture, or whose level does not show, costs one test.
local sheet = require("world.life_sheet")

local M = {}

M.CAP = 400 -- movers at most, all kinds together
-- How many of each (the most; the lanes' share of them goes by their length and class)
M.BUDGET = { cars = 150, dots = 140, fans = 64, boats = 4, trains = 2, cars_a_train = 4 }
-- Speeds (m/s) and spacing (metres of lane a vehicle) by class; a lane's speed is its class's
-- give or take SPREAD
M.SPEED = { primary = 12, secondary = 10, residential = 7, service = 4.5 }
M.EVERY = { primary = 70, secondary = 110, residential = 420, service = 1100 }
M.SPREAD = 0.1
M.GAP = 22         -- metres at least between two vehicles' middles in a lane (a bus is 12 m long)
M.FADE = 6         -- metres over which a vehicle fades in at a lane's start and out at its end
M.BUS_SHARE = 0.55 -- of the main roads' lanes long enough, those with a bus
M.BUS_WAIT = { 4, 8 } -- seconds a bus stops, give or take
M.VAN_SHARE = 0.15
M.DOT2_SHARE = 0.12 -- of the town level's dots, a bus or a lorry (two pixels)
M.WALK = { 1.25, 1.6 } -- a group of fans' pace (m/s)
M.AWAY_ROUTES = 0.2   -- the share of the walks that the away fans take (those nearest the station)
M.TRAIN = { speed = 12, brake = 0.5, wait = 40, gone = 25, reach = 1100, stop = 10, car = 19.8, gap = 0.6 }
M.BOAT = { speed = { 2.0, 2.6 }, keep = 0.2, min_width = 12 }
M.SKY = {
	clouds = 0, -- (none: the owner, THE SKY above)
	box = 2400, wind_u = 3.9, wind_v = 2.9, edge = 200, -- metres a side of the box they drift round in, its fading edge
	airship = { radius = 170, speed = 6.5, shadow_u = 22, shadow_v = -22 },
	flocks = { { n = 7, period = 150, speed = 11, tint = "gull" }, { n = 5, period = 97, speed = 13, tint = "starling" } },
	bird_reach = 700, -- a flock flies this far either side of the ground
}

-- the kinds, as numbers
local CAR, VAN, BUS, DOT, DOT2, FANS, COACH, CAB, BOAT, BIRD, AIRSHIP, CLOUD = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
M.KIND = { car = CAR, van = VAN, bus = BUS, dot = DOT, dot2 = DOT2, fans = FANS, coach = COACH, cab = CAB, boat = BOAT, bird = BIRD, airship = AIRSHIP, cloud = CLOUD }
-- the most each kind may go (m/s), for the tests
M.TOP = { [CAR] = 13.2, [VAN] = 13.2, [BUS] = 13.2, [DOT] = 14.5, [DOT2] = 14.5, [FANS] = 1.6, [COACH] = 12, [CAB] = 12, [BOAT] = 2.6, [BIRD] = 13, [AIRSHIP] = 6.5, [CLOUD] = 4.9 }
-- what a mover's picture is drawn as (life_draw.lua, render/world_life.fp)
M.SPRITE, M.SHADOW, M.CLOUD = 0, 1, 2

local F = sheet.F
local floor, sqrt, atan2, min, max, abs = math.floor, math.sqrt, math.atan2 or math.atan, math.min, math.max, math.abs
local PI = math.pi

-- ------------------------------------------------------------------ chance, from the seed
-- (Park and Miller's: whole numbers kept exact in a double, the same in LuaJIT and the engine's Lua)
local function rng(seed)
	local x = floor(seed) % 2147483646 + 1
	return function(a, b)
		x = x * 16807 % 2147483647
		local r = (x - 1) / 2147483646
		if a then
			return a + (b - a) * r
		end
		return r
	end
end

-- a number from 0 to 1 for the whole numbers a, b and the seed (the flocks: one for each flight)
local function hash(a, b, seed)
	local x = (floor(a) * 7919 + floor(b) * 104729 + floor(seed) * 31) % 2147483646 + 1
	x = x * 16807 % 2147483647
	x = x * 16807 % 2147483647
	x = x * 16807 % 2147483647
	return (x - 1) / 2147483646
end

-- ------------------------------------------------------------------ polylines
-- A path: u, v (its points), s (how far along each is), du, dv (each segment's way, a unit),
-- hd (its heading, 0 to 15: k x 22.5 degrees clockwise from the picture's right, y down),
-- len, and its box (u0, v0, u1, v1)
local function heading(du, dv)
	-- (the picture's y is down: -v)
	local a = atan2(-dv, du)
	return floor(a / (PI / 8) + 0.5) % 16
end
M.heading = heading

local function path_of(us, vs)
	local p = { u = {}, v = {}, s = {}, du = {}, dv = {}, hd = {}, n = 0, len = 0 }
	local n = 0
	for i = 1, #us do
		if n == 0 or (us[i] - p.u[n]) ^ 2 + (vs[i] - p.v[n]) ^ 2 > 1e-4 then
			n = n + 1
			p.u[n], p.v[n] = us[i], vs[i]
		end
	end
	p.n = n
	local s = 0
	p.s[1] = 0
	local u0, v0, u1, v1 = math.huge, math.huge, -math.huge, -math.huge
	for i = 1, n do
		u0, v0, u1, v1 = min(u0, p.u[i]), min(v0, p.v[i]), max(u1, p.u[i]), max(v1, p.v[i])
		if i < n then
			local du, dv = p.u[i + 1] - p.u[i], p.v[i + 1] - p.v[i]
			local d = sqrt(du * du + dv * dv)
			p.du[i], p.dv[i] = du / d, dv / d
			p.hd[i] = heading(du, dv)
			s = s + d
			p.s[i + 1] = s
		end
	end
	p.len = s
	p.u0, p.v0, p.u1, p.v1 = u0, v0, u1, v1
	return p
end

-- a flat { u, v, u, v ... } as two lists, backwards if back
local function split(pts, back)
	local us, vs = {}, {}
	local n = #pts / 2
	for i = 1, n do
		local j = back and (n - i + 1) or i
		us[i], vs[i] = pts[2 * j - 1], pts[2 * j]
	end
	return us, vs
end

-- The line off to the left of the way it runs by off metres (to the right, for less than 0):
-- its corners mitred, so a mover along it never jumps, and no corner further out than twice off
local function offset(us, vs, off)
	local n = #us
	if off == 0 or n < 2 then
		return us, vs
	end
	local ou, ov = {}, {}
	local function normal(i) -- the left of segment i, a unit
		local du, dv = us[i + 1] - us[i], vs[i + 1] - vs[i]
		local d = sqrt(du * du + dv * dv)
		if d < 1e-9 then
			return 0, 0
		end
		return -dv / d, du / d
	end
	for i = 1, n do
		local au, av = normal(max(1, i - 1))
		local bu, bv = normal(min(n - 1, i))
		local dot = au * bu + av * bv
		local mu, mv
		if dot < -0.5 then
			mu, mv = bu, bv
		else
			local k = 1 / (1 + dot)
			mu, mv = (au + bu) * k, (av + bv) * k
			local m = sqrt(mu * mu + mv * mv)
			if m > 2 then
				mu, mv = mu * 2 / m, mv * 2 / m
			end
		end
		ou[i], ov[i] = us[i] + mu * off, vs[i] + mv * off
	end
	return ou, ov
end

-- the segment of p that d (metres along) is in, looked for from hint
local function find(p, d, hint)
	local s, i = p.s, hint
	if i < 1 or i >= p.n then
		i = 1
	end
	while i < p.n - 1 and d > s[i + 1] do
		i = i + 1
	end
	while i > 1 and d < s[i] do
		i = i - 1
	end
	return i
end
M.find = find

-- the point d along p, and its segment
local function at(p, d, hint)
	local i = find(p, d, hint)
	local t = d - p.s[i]
	return p.u[i] + p.du[i] * t, p.v[i] + p.dv[i] * t, i
end
M.at = at

-- ------------------------------------------------------------------ the movers
-- Flat arrays, one place a mover (index i): what it is, where it goes, and (update's) where
-- it is now. Ground movers first (1 .. L.ground), then the sky's (L.ground + 1 .. L.n).
--   K kind; GL the level whose pixels it is in (1, 2; 0 a cloud); LN its lane (L.lanes); PH,
--   SP, CY how far along its loop it was at 0 s, its speed, its loop's length; TN its tint
--   (the sheet's TINTS, from 0); VAR which of its kind's pictures (fans) or its car in a train
-- update's: ON shown; U, V where it is (real metres); HD its heading; FR its picture (F's,
-- from 1); COL, ROW the picture's top left (pixels of its level, which life_draw.lua turns
-- to the world's metres); AL how much of it shows (0 to 15); MD SPRITE, SHADOW or CLOUD
local FIELDS = { "K", "GL", "LN", "PH", "SP", "CY", "TN", "VAR", "ON", "U", "V", "HD", "FR", "COL", "ROW", "AL", "MD", "HI" }

local function add(L, kind, gl)
	local i = L.n + 1
	assert(i <= M.CAP, "more movers than CAP")
	L.n = i
	L.K[i], L.GL[i], L.LN[i], L.PH[i], L.SP[i], L.CY[i], L.TN[i], L.VAR[i] = kind, gl, 0, 0, 0, 1, 0, 0
	L.ON[i], L.U[i], L.V[i], L.HD[i], L.FR[i], L.COL[i], L.ROW[i], L.AL[i], L.MD[i], L.HI[i] = false, 0, 0, 0, 1, 0, 0, 0, M.SPRITE, 1
	return i
end

-- the tints' numbers (from 0) by kind: first and how many
local function tints()
	local T = {}
	for j, t in ipairs(sheet.TINTS) do
		local k = t[1]
		if not T[k] then
			T[k] = { j - 1, 0 }
		end
		T[k][2] = T[k][2] + 1
	end
	return T
end

-- A lane: a path, its speed, its loop (len and the gap after it), the movers on it, its
-- level and what it is (road, walk, river), and its bus's stops (each where and how long)
local function lane(L, p, kind_of, level, extra)
	local ln = { p = p, level = level, what = kind_of, first = L.n + 1, last = L.n }
	for k, v in pairs(extra or {}) do
		ln[k] = v
	end
	L.lanes[#L.lanes + 1] = ln
	return ln, #L.lanes
end

-- where a bus is along its lane when its loop is at ph (its stops hold it back)
local function bus_at(stops, ph, sp)
	local held = 0
	for j = 1, #stops, 2 do
		local s, w = stops[j], stops[j + 1] * sp
		if ph < s + held then
			return ph - held, false
		elseif ph < s + held + w then
			return s, true
		end
		held = held + w
	end
	return ph - held, false
end
M.bus_at = bus_at

-- The pieces of a line outside the box b (u0, v0, u1, v1; nil: the whole line), as lists of
-- { us, vs }: where a road crosses the stadium's cleared forecourt (place.json's footprint),
-- which is paving in the picture, no vehicle goes
local function outside(us, vs, b)
	if not b then
		return { { us, vs } }
	end
	local pieces, cu, cv = {}, { us[1] }, { vs[1] }
	local function close()
		if #cu >= 2 then
			pieces[#pieces + 1] = { cu, cv }
		end
		cu, cv = {}, {}
	end
	if us[1] > b[1] and us[1] < b[3] and vs[1] > b[2] and vs[1] < b[4] then
		cu, cv = {}, {}
	end
	for j = 2, #us do
		local au, av, du, dv = us[j - 1], vs[j - 1], us[j] - us[j - 1], vs[j] - vs[j - 1]
		-- (the part of the segment inside the box: t0 to t1, Liang and Barsky's way)
		local t0, t1 = 0, 1
		for _, e in ipairs({ { -du, au - b[1] }, { du, b[3] - au }, { -dv, av - b[2] }, { dv, b[4] - av } }) do
			local pp, q = e[1], e[2]
			if pp == 0 then
				if q < 0 then
					t0, t1 = 1, 0
				end
			else
				local t = q / pp
				if pp < 0 then
					t0 = max(t0, t)
				else
					t1 = min(t1, t)
				end
			end
		end
		if t0 >= t1 then
			cu[#cu + 1], cv[#cv + 1] = us[j], vs[j]
		else
			if t0 > 0 then
				cu[#cu + 1], cv[#cv + 1] = au + du * t0, av + dv * t0
			end
			close()
			if t1 < 1 then
				cu[1], cv[1] = au + du * t1, av + dv * t1
				cu[2], cv[2] = us[j], vs[j]
			end
		end
	end
	close()
	return pieces
end
M.outside = outside

-- roads: every lane of a level's roads (but across the forecourt, box), and how many vehicles each wants
local function roads(L, life, level, R, box)
	local lanes = {}
	for _, r in ipairs(life.roads or {}) do
		if r.level == level and #r.pts >= 4 and M.SPEED[r.class] then
			local ways = r.oneway and { false } or { false, true }
			for _, back in ipairs(ways) do
			local all_u, all_v = split(r.pts, back)
			for _, piece in ipairs(outside(all_u, all_v, box)) do
				local us, vs = piece[1], piece[2]
				-- (keep left: half a lane off the middle of a road both ways. A one-way road is
				-- driven down its middle: most are the tight curves of roundabouts and slip roads,
				-- where a line off to one side would fold over itself)
				local off = r.oneway and 0 or r.width / 4
				us, vs = offset(us, vs, off)
				local p = path_of(us, vs)
				if p.n >= 2 and p.len > 20 then
					local sp = M.SPEED[r.class] * (1 + M.SPREAD * (2 * R() - 1)) * (level == 2 and 1.1 or 1)
					local mid = sqrt(((p.u0 + p.u1) / 2) ^ 2 + ((p.v0 + p.v1) / 2) ^ 2)
					-- (the town's traffic thins out away from the ground)
					local want = (p.len + 30) / M.EVERY[r.class] * (level == 2 and math.exp(-mid / 1000) * 3 or 1)
					lanes[#lanes + 1] = { p = p, road = r, back = back, off = off, sp = sp, want = want }
				end
			end
			end
		end
	end
	return lanes
end

-- how many of want each of lanes gets, budget in all
local function share(lanes, budget, R)
	local total = 0
	for _, l in ipairs(lanes) do
		total = total + l.want
	end
	local k = total > 0 and min(1, budget / total) or 0
	local got = 0
	for _, l in ipairs(lanes) do
		l.count = floor(l.want * k + R())
		got = got + l.count
	end
	-- (the rounding's chance may come to a few over: the last ones lose them)
	for j = #lanes, 1, -1 do
		if got <= budget then
			break
		end
		local take = min(lanes[j].count, got - budget)
		lanes[j].count, got = lanes[j].count - take, got - take
	end
end

-- the vehicles of the lanes, spread round each lane's loop (a bus first, the rest after it)
local function vehicles(L, lanes, level, T, R)
	for _, l in ipairs(lanes) do
		local p, sp = l.p, l.sp
		local n = l.count
		if n > 0 then
			local main = l.road.class == "primary" or l.road.class == "secondary"
			local stops = {}
			local hold = 0
			local bus = level == 1 and main and p.len > 200 and R() < M.BUS_SHARE
			if bus then
				local k = p.len > 450 and 2 or 1
				for j = 1, k do
					local s = p.len * (j - 0.5) / k + R(-0.15, 0.15) * p.len / k
					stops[#stops + 1] = max(40, min(p.len - 40, s))
					local w = R(M.BUS_WAIT[1], M.BUS_WAIT[2])
					stops[#stops + 1] = w
					hold = hold + w * sp
				end
			end
			-- the loop: the lane, the bus's stops, and a gap after its end
			local gap = max(30, M.GAP * 2, (p.len + hold) * 0.15)
			local C = p.len + hold + gap
			n = min(n, floor((C - hold) / M.GAP))
			if n > 0 then
				local ln, li = lane(L, p, "road", level, { road = l.road, back = l.back, off = l.off, sp = sp, C = C, stops = bus and stops or nil })
				local base = (C - hold) / n
				for j = 0, n - 1 do
					local kind
					if level == 2 then
						kind = (main and R() < M.DOT2_SHARE) and DOT2 or DOT
					elseif j == 0 and bus then
						kind = BUS
					else
						kind = R() < M.VAN_SHARE and VAN or CAR
					end
					local i = add(L, kind, level)
					L.LN[i], L.SP[i], L.CY[i] = li, sp, C
					-- (in the loop: the bus at hold, the rest ahead of it, each base on, give or take)
					local jit = j == 0 and 0 or R(-0.3, 0.3) * (base - M.GAP)
					L.PH[i] = (hold + j * base + jit + R() * 0) % C
					local tk = (kind == BUS or kind == DOT2) and "bus" or kind == VAN and "van" or "car"
					L.TN[i] = T[tk][1] + floor(R() * T[tk][2])
					-- (a car a single pixel of the town is never a dark one: on the dark road it would not be seen)
					while kind == DOT and sheet.TINTS[L.TN[i] + 1][2] + sheet.TINTS[L.TN[i] + 1][3] + sheet.TINTS[L.TN[i] + 1][4] < 0.8 do
						L.TN[i] = T[tk][1] + floor(R() * T[tk][2])
					end
				end
				ln.last = L.n
				ln.bus = bus
			end
		end
	end
end

-- ------------------------------------------------------------------ the rail: a terminus
-- The rail's polylines meet end to end. A terminus is an end that meets no other, inside the
-- streets' level (not where a line was cut at a level's edge). From each, the line out is
-- followed, at every meeting by the polyline that bends least, up to reach metres.
local function rails(life, half1, reach)
	local ends, lines = {}, {}
	for _, r in ipairs(life.rail or {}) do
		local us, vs = split(r.pts)
		if #us >= 2 then
			lines[#lines + 1] = { us = us, vs = vs }
		end
	end
	-- (ends within 3 m are one)
	local nodes = {}
	local function node(u, v)
		for j, q in ipairs(nodes) do
			if (q[1] - u) ^ 2 + (q[2] - v) ^ 2 < 9 then
				q.deg = q.deg + 1
				return j
			end
		end
		nodes[#nodes + 1] = { u, v, deg = 1 }
		return #nodes
	end
	for _, l in ipairs(lines) do
		l.a = node(l.us[1], l.vs[1])
		l.b = node(l.us[#l.us], l.vs[#l.vs])
	end
	-- a line's points from node a outwards
	local function along(l, from)
		if l.a == from then
			return l.us, l.vs, l.b
		end
		local us, vs = {}, {}
		for j = #l.us, 1, -1 do
			us[#us + 1], vs[#vs + 1] = l.us[j], l.vs[j]
		end
		return us, vs, l.a
	end
	local routes = {}
	for t, q in ipairs(nodes) do
		if q.deg == 1 and abs(q[1]) < half1 and abs(q[2]) < half1 then
			local us, vs = {}, {}
			local at_node, used, len = t, {}, 0
			local wu, wv = nil, nil
			while len < reach do
				local best, bend = nil, 0.7 -- (no sharper than about 45 degrees)
				for j, l in ipairs(lines) do
					if not used[j] and (l.a == at_node or l.b == at_node) then
						local lu, lv = along(l, at_node)
						local du, dv = lu[2] - lu[1], lv[2] - lv[1]
						local d = sqrt(du * du + dv * dv)
						local c = wu and (du * wu + dv * wv) / d or 1
						if c > bend or (not wu and not best) then
							best, bend = j, c
						end
					end
				end
				if not best then
					break
				end
				used[best] = true
				local lu, lv, other = along(lines[best], at_node)
				for j = (#us == 0 and 1 or 2), #lu do
					if #us > 0 then
						len = len + sqrt((lu[j] - us[#us]) ^ 2 + (lv[j] - vs[#vs]) ^ 2)
					end
					us[#us + 1], vs[#vs + 1] = lu[j], lv[j]
				end
				local n = #lu
				local du, dv = lu[n] - lu[n - 1], lv[n] - lv[n - 1]
				local d = sqrt(du * du + dv * dv)
				wu, wv = du / d, dv / d
				at_node = other
			end
			-- (cut at reach)
			local cu, cv, run = { us[1] }, { vs[1] }, 0
			for j = 2, #us do
				local d = sqrt((us[j] - us[j - 1]) ^ 2 + (vs[j] - vs[j - 1]) ^ 2)
				if run + d >= reach then
					local f = (reach - run) / d
					cu[#cu + 1], cv[#cv + 1] = us[j - 1] + (us[j] - us[j - 1]) * f, vs[j - 1] + (vs[j] - vs[j - 1]) * f
					break
				end
				run = run + d
				cu[#cu + 1], cv[#cv + 1] = us[j], vs[j]
			end
			us, vs = cu, cv
			if #us >= 2 then
				routes[#routes + 1] = { p = path_of(us, vs), node = t }
			end
		end
	end
	table.sort(routes, function(a, b)
		if abs(a.p.len - b.p.len) > 1 then
			return a.p.len > b.p.len
		end
		return a.node < b.node
	end)
	return routes
end
M.rails = rails

-- ------------------------------------------------------------------ the river
-- the longest run of a navigable river's points inside the box of half side h
local function river_run(life, h, min_width)
	local best, best_len, width = nil, 0, 0
	for _, r in ipairs(life.river or {}) do
		if (r.width or 30) >= min_width then
			local us, vs = split(r.pts)
			local run_u, run_v = {}, {}
			local function close()
				if #run_u >= 2 then
					local p = path_of(run_u, run_v)
					if p.len > best_len then
						best, best_len, width = { u = run_u, v = run_v }, p.len, r.width or 30
					end
				end
				run_u, run_v = {}, {}
			end
			for j = 1, #us do
				if abs(us[j]) <= h and abs(vs[j]) <= h then
					run_u[#run_u + 1], run_v[#run_v + 1] = us[j], vs[j]
				else
					close()
				end
			end
			close()
		end
	end
	return best, width
end

-- ------------------------------------------------------------------ making them
--- The movers of a place: lj its life.json, place its place.json (for the levels' metres a
-- pixel and size), seed any whole number. Returns L, kept and handed to update.
function M.new(lj, place, seed)
	local R = rng(seed or 1)
	local T = tints()
	local L = { n = 0, lanes = {}, trains = {}, flocks = {}, T = T, seed = seed or 1 }
	for _, f in ipairs(FIELDS) do
		L[f] = {}
	end
	local size = place and place.size or 2048
	L.half = size / 2
	L.mpp = {}
	for j = 1, 3 do
		local l = place and place.levels and place.levels[j]
		L.mpp[j] = l and l.mpp or (0.6 * 4 ^ (j - 1))
	end
	local half1 = L.half * L.mpp[1]
	L.half1 = half1

	-- the river's boats (drawn under the rest)
	local run, width = river_run(lj, half1 + 40, M.BOAT.min_width)
	if run then
		for j = 1, M.BUDGET.boats do
			local back = j % 2 == 0
			local us, vs = run.u, run.v
			if back then
				us, vs = {}, {}
				for k = #run.u, 1, -1 do
					us[#us + 1], vs[#vs + 1] = run.u[k], run.v[k]
				end
			end
			-- (keep right)
			us, vs = offset(us, vs, -M.BOAT.keep * width)
			local p = path_of(us, vs)
			local _, li = lane(L, p, "river", 1, { width = width, centre = run, back = back })
			local i = add(L, BOAT, 1)
			L.LN[i], L.SP[i] = li, R(M.BOAT.speed[1], M.BOAT.speed[2])
			L.CY[i] = p.len + 60
			L.PH[i] = (floor((j - 1) / 2) / max(1, M.BUDGET.boats / 2) + R(0, 0.2)) * L.CY[i]
			L.TN[i] = T.boat[1] + (j - 1) % T.boat[2]
			L.lanes[li].last = L.n
		end
	end

	-- the trains
	local routes = rails(lj, half1, M.TRAIN.reach)
	local taken = {}
	for _, r in ipairs(routes) do
		if #L.trains >= M.BUDGET.trains then
			break
		end
		if not taken[r.node] then
			taken[r.node] = true
			local tr = { p = r.p, first = L.n + 1, cars = M.BUDGET.cars_a_train }
			local V, a = M.TRAIN.speed, M.TRAIN.brake
			tr.R = r.p.len
			tr.d_b = M.TRAIN.stop + V * V / (2 * a)
			tr.t1 = max(0, (tr.R - tr.d_b) / V)
			tr.T = 2 * tr.t1 + 2 * V / a + M.TRAIN.wait + M.TRAIN.gone
			tr.phase = #L.trains * tr.T / 2 + R() * 20
			for k = 1, tr.cars do
				local i = add(L, (k == 1 or k == tr.cars) and CAB or COACH, 1)
				L.VAR[i] = k - 1
				L.LN[i] = -(#L.trains + 1)
			end
			L.trains[#L.trains + 1] = tr
		end
	end

	-- the roads' vehicles
	-- (the cleared forecourt, and a few metres round it: no traffic)
	local fp = place and place.footprint
	local box = fp and { fp.u[1] - 4, fp.v[1] - 4, fp.u[2] + 4, fp.v[2] + 4 } or nil
	L.box = box
	local l1 = roads(L, lj, 1, R, box)
	share(l1, M.BUDGET.cars, R)
	vehicles(L, l1, 1, T, R)
	local l2 = roads(L, lj, 2, R, box)
	share(l2, M.BUDGET.dots, R)
	vehicles(L, l2, 2, T, R)

	-- the fans: the routes nearest the station are the away fans'
	local walks = lj.walks or {}
	local station = routes[1] and { routes[1].p.u[1], routes[1].p.v[1] } or { -half1, 0 }
	local order = {}
	for j, w in ipairs(walks) do
		order[j] = { j = j, d = (w.pts[1] - station[1]) ^ 2 + (w.pts[2] - station[2]) ^ 2 }
	end
	table.sort(order, function(a, b)
		return a.d < b.d or (a.d == b.d and a.j < b.j)
	end)
	local away = {}
	for k = 1, math.ceil(#walks * M.AWAY_ROUTES) do
		if order[k] then
			away[order[k].j] = true
		end
	end
	local paths, total = {}, 0
	for j, w in ipairs(walks) do
		local p = path_of(split(w.pts))
		paths[j] = p
		total = total + p.len
	end
	for j, w in ipairs(walks) do
		local p = paths[j]
		if p.n >= 2 then
			local _, li = lane(L, p, "walk", 1, { away = away[j] or false })
			local n = floor(M.BUDGET.fans * p.len / max(1, total) + R())
			for g = 1, n do
				local i = add(L, FANS, 1)
				L.LN[i] = li
				L.SP[i] = R(M.WALK[1], M.WALK[2])
				L.CY[i] = p.len + 25
				L.PH[i] = ((g - 1) / n + R(0, 0.6 / n)) * L.CY[i]
				L.VAR[i] = floor(R() * sheet.n.fans)
				L.TN[i] = (away[j] and R() < 0.85) and T.away[1] or T.home[1]
			end
			L.lanes[li].last = L.n
		end
	end
	L.ground = L.n

	-- the sky: clouds (their shadows first), the airship's shadows, birds, the airship
	local sky = M.SKY
	for j = 1, sky.clouds do
		local i = add(L, CLOUD, 0)
		L.VAR[i] = (j - 1) % sheet.n.cloud
		L.PH[i], L.SP[i] = R(-0.5, 0.5) * sky.box, R(-0.5, 0.5) * sky.box -- (where it is at 0 s: u, v)
	end
	L.air = {}
	for gl = 1, 2 do
		local i = add(L, AIRSHIP, gl)
		L.MD[i] = M.SHADOW
		L.air[#L.air + 1] = i
	end
	for f, fl in ipairs(sky.flocks) do
		local flock = { first = L.n + 1, n = fl.n, period = fl.period, speed = fl.speed, phase = R() * fl.period, f = f }
		for b = 1, fl.n do
			local i = add(L, BIRD, 1)
			L.VAR[i] = b
			L.TN[i] = T[fl.tint][1]
		end
		L.flocks[#L.flocks + 1] = flock
	end
	for gl = 1, 2 do
		local i = add(L, AIRSHIP, gl)
		L.TN[i] = T.home[1]
		L.air[#L.air + 1] = i
	end
	L.air_phase = R() * 2 * PI
	return L
end

-- ------------------------------------------------------------------ the picture on the ground
--- WHERE A PICTURE LIES ON THE GROUND (this world's metres), as render/world_life.vp puts it:
-- the one rule that turns a level's pixels into the ground's. across[gl], along[gl]: this
-- world's metres a pixel of level gl spans across the pitch (x) and along it (y)
-- (life_draw.lua's grid: along = across / k, k 1 today). A level's pixel column c is at
-- x = (half - c) across, its row r at y = (r - half) along (world/zoom.lua's place: the
-- picture's first column at +x, its first row at -y). Mover i's picture: x0, y0, x1, y1.
function M.ground_box(L, i, across, along)
	local fr = L.FR[i]
	local b = (fr - 1) * 6
	local w, h = F[b + 3], F[b + 4]
	local gl = L.GL[i]
	if gl == 0 then -- (a cloud: its pixels CLOUD_M metres, in level 1's)
		local k = sheet.CLOUD_M / L.mpp[1]
		w, h, gl = w * k, h * k, 1
	end
	local half = L.half
	local xa, xb = (half - L.COL[i]) * across[gl], (half - L.COL[i] - w) * across[gl]
	local ya, yb = (L.ROW[i] - half) * along[gl], (L.ROW[i] + h - half) * along[gl]
	return min(xa, xb), min(ya, yb), max(xa, xb), max(ya, yb)
end

-- ------------------------------------------------------------------ where they are
-- put mover i, at real u, v with heading hd, on picture fr of its level's pixels
local function place_on(L, i, u, v, fr, gl)
	local mpp = L.mpp[gl]
	local b = (fr - 1) * 6
	local pc, pr = u / mpp + L.half, L.half - v / mpp
	L.FR[i] = fr
	L.COL[i] = floor(pc - F[b + 5] + 0.5)
	L.ROW[i] = floor(pr - F[b + 6] + 0.5)
end

local function fade(d, len, by)
	local a = min(1, d / by, (len - d) / by)
	if a <= 0 then
		return 0
	end
	return floor(a * 15 + 0.5)
end

local FIRST = sheet.first
local DOT2_WAY = { [0] = 0, 1, 1, 2, 2, 3, 3, 0 } -- (a heading's way, of the dot2's four: by heading mod 8, rounded)

-- the movers of a lane (those in the rect u0, v0, u1, v1, grown by m: the rest are off)
local function run_lane(L, ln, t, u0, v0, u1, v1, m)
	local p, len = ln.p, ln.p.len
	local K, PH, SP, CY, ON, U, V, HD, AL, HI = L.K, L.PH, L.SP, L.CY, L.ON, L.U, L.V, L.HD, L.AL, L.HI
	local stops = ln.stops
	for i = ln.first, ln.last do
		local ph = (PH[i] + SP[i] * t) % CY[i]
		local d = ph
		local k = K[i]
		if k == BUS and stops then
			d = bus_at(stops, ph, SP[i])
		end
		if d > len then
			ON[i] = false
		else
			local u, v, seg = at(p, d, HI[i])
			HI[i], U[i], V[i] = seg, u, v
			if u < u0 - m or u > u1 + m or v < v0 - m or v > v1 + m then
				ON[i] = false
			else
				local hd = p.hd[seg]
				HD[i] = hd
				local fr
				if k == FANS then
					fr = FIRST.fans + L.VAR[i]
					AL[i] = fade(d, len, 5)
				elseif k == BOAT then
					fr = FIRST.boat + hd + 16 * (floor(t * 1.6 + i * 0.37) % 2)
					AL[i] = fade(d, len, 15)
				elseif k == DOT then
					fr = FIRST.dot
					AL[i] = fade(d, len, M.FADE * 2)
				elseif k == DOT2 then
					fr = FIRST.dot2 + DOT2_WAY[hd % 8]
					AL[i] = fade(d, len, M.FADE * 2)
				else
					fr = (k == BUS and FIRST.bus or k == VAN and FIRST.van or FIRST.car) + hd
					AL[i] = fade(d, len, M.FADE)
				end
				ON[i] = AL[i] > 0
				place_on(L, i, u, v, fr, L.GL[i])
			end
		end
	end
end

local function hide(L, a, b)
	local ON = L.ON
	for i = a, b do
		ON[i] = false
	end
end

--- How far the front of train tr is from its terminus at t (metres), and whether it is there
function M.train_at(tr, t)
	local V, a = M.TRAIN.speed, M.TRAIN.brake
	local tau = (t + tr.phase) % tr.T
	local tb = V / a
	if tau < tr.t1 then
		return tr.R - V * tau, "in"
	end
	tau = tau - tr.t1
	if tau < tb then
		return tr.d_b - (V * tau - a * tau * tau / 2), "in"
	end
	tau = tau - tb
	if tau < M.TRAIN.wait then
		return M.TRAIN.stop, "waiting"
	end
	tau = tau - M.TRAIN.wait
	if tau < tb then
		return M.TRAIN.stop + a * tau * tau / 2, "out"
	end
	tau = tau - tb
	if tau < tr.t1 then
		return tr.d_b + V * tau, "out"
	end
	return tr.R + 1e6, "gone"
end

local function run_train(L, tr, t)
	local p = tr.p
	local front = M.train_at(tr, t)
	local step = M.TRAIN.car + M.TRAIN.gap
	for k = 0, tr.cars - 1 do
		local i = tr.first + k
		local d1 = front + k * step
		local d2 = d1 + M.TRAIN.car
		if d2 > tr.R then
			L.ON[i] = false
		else
			local u1, v1, s1 = at(p, d1, L.HI[i])
			local u2, v2 = at(p, d2, s1)
			L.HI[i] = s1
			local u, v = (u1 + u2) / 2, (v1 + v2) / 2
			-- (pointing the way of the train's near end: to the terminus; the far cab the other way)
			local hd = heading(u1 - u2, v1 - v2)
			if k == tr.cars - 1 and k > 0 then
				hd = (hd + 8) % 16
			end
			L.U[i], L.V[i], L.HD[i] = u, v, hd
			local fr = L.K[i] == CAB and FIRST.cab + hd or FIRST.coach + hd % 8
			L.AL[i] = fade(tr.R - d2, 1e9, 30)
			L.ON[i] = L.AL[i] > 0
			place_on(L, i, u, v, fr, 1)
		end
	end
end

-- is the box of a path (grown by m) in the rect?
local function meets(p, m, u0, v0, u1, v1)
	return p.u1 + m >= u0 and p.u0 - m <= u1 and p.v1 + m >= v0 and p.v0 - m <= v1
end

local function wrap(x, box)
	return (x + box / 2) % box - box / 2
end

--- Where everything is at t (seconds), for the ground in the picture u0, v0, u1, v1 (real
-- metres) and how much each of levels 1 to 3 shows (s1, s2, s3): into L's arrays (ON, COL,
-- ROW, FR, TN, AL, MD; U, V, HD). Only what is in the picture and on a level that shows is
-- worked out; the rest is off. Returns how many are on.
function M.update(L, t, u0, v0, u1, v1, s1, s2, s3)
	local ON = L.ON
	local M1, M2 = 40, 40 -- (metres round the picture: a picture's size)
	for _, ln in ipairs(L.lanes) do
		if ln.last >= ln.first then
			local shows = ln.level == 1 and s1 or s2
			if shows > 0 and meets(ln.p, ln.level == 1 and M1 or M2, u0, v0, u1, v1) then
				run_lane(L, ln, t, u0, v0, u1, v1, ln.level == 1 and 20 or 50)
			else
				hide(L, ln.first, ln.last)
			end
		end
	end
	for _, tr in ipairs(L.trains) do
		if s1 > 0 and meets(tr.p, M1, u0, v0, u1, v1) then
			run_train(L, tr, t)
		else
			hide(L, tr.first, tr.first + tr.cars - 1)
		end
	end
	-- the sky
	local sky = M.SKY
	local sky_on = s1 + s2 > 0
	for i = L.ground + 1, L.n do
		ON[i] = false
	end
	if sky_on then
		-- clouds: drifting round a box about the ground, fading at its edge
		local box, edge = sky.box, sky.edge
		local mpp = L.mpp[1]
		for i = L.ground + 1, L.n do
			if L.K[i] == CLOUD then
				local u = wrap(L.PH[i] + sky.wind_u * t, box)
				local v = wrap(L.SP[i] + sky.wind_v * t, box)
				local fr = FIRST.cloud + L.VAR[i]
				local b = (fr - 1) * 6
				local hw, hh = F[b + 3] * sheet.CLOUD_M / 2, F[b + 4] * sheet.CLOUD_M / 2
				if u + hw >= u0 and u - hw <= u1 and v + hh >= v0 and v - hh <= v1 then
					local e = min(box / 2 - abs(u), box / 2 - abs(v)) / edge
					L.AL[i] = floor(min(1, max(0, e)) * 15 + 0.5)
					ON[i] = L.AL[i] > 0
					L.U[i], L.V[i], L.FR[i], L.MD[i] = u, v, fr, M.CLOUD
					-- (a cloud is not on the pixel grid: it is dithered on it where it is drawn)
					local k = sheet.CLOUD_M / mpp
					L.COL[i] = u / mpp + L.half - F[b + 5] * k
					L.ROW[i] = L.half - v / mpp - F[b + 6] * k
				end
			end
		end
		-- the airship: round the ground; its shadow down and to the right of it
		local a = sky.airship
		local th = L.air_phase - a.speed / a.radius * t
		local u, v = a.radius * math.cos(th), a.radius * math.sin(th)
		local hd = heading(math.sin(th), -math.cos(th))
		for j, i in ipairs(L.air) do
			local gl = L.GL[i]
			local shows = gl == 1 and s1 or s2
			if shows > 0 then
				local su, sv = u, v
				if j <= 2 then
					su, sv = u + a.shadow_u, v + a.shadow_v
				end
				L.U[i], L.V[i], L.HD[i] = su, sv, hd
				L.AL[i] = 15
				ON[i] = su + 40 >= u0 and su - 40 <= u1 and sv + 40 >= v0 and sv - 40 <= v1
				place_on(L, i, su, sv, (gl == 1 and FIRST.airship or FIRST.airship2) + hd, gl)
			end
		end
		-- the birds: a flock flies over now and then, in a V, its wings beating
		if s1 > 0 then
			for _, fl in ipairs(L.flocks) do
				local n = floor((t + fl.phase) / fl.period)
				local tau = (t + fl.phase) - n * fl.period
				local reach = sky.bird_reach
				local fly = 2 * reach / fl.speed
				if tau < fly then
					local th = hash(n, fl.f, L.seed) * 2 * PI
					local du, dv = math.cos(th), math.sin(th)
					local side = (hash(n, fl.f + 10, L.seed) - 0.5) * 300
					local cu, cv = -dv * side, du * side
					local along = -reach + fl.speed * tau
					local mid = (fl.n + 1) / 2
					for b = 1, fl.n do
						local i = fl.first + b - 1
						local off = b - mid
						local back = abs(off) * 4
						local bu = cu + du * (along - back) - dv * off * 3.5
						local bv = cv + dv * (along - back) + du * off * 3.5
						L.U[i], L.V[i], L.HD[i] = bu, bv, heading(du, dv)
						local fade_in = min(1, tau / 4, (fly - tau) / 4)
						L.AL[i] = floor(max(0, fade_in) * 15 + 0.5)
						ON[i] = L.AL[i] > 0 and bu >= u0 - 5 and bu <= u1 + 5 and bv >= v0 - 5 and bv <= v1 + 5
						place_on(L, i, bu, bv, FIRST.bird + (floor(t * 4 + b * 0.37) % 2), 1)
					end
				end
			end
		end
	end
	local count = 0
	for i = 1, L.n do
		if ON[i] then
			count = count + 1
		end
	end
	return count
end

return M
