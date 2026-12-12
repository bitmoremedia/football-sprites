-- The world beyond the stadium's zoom (playground/world/zoom.lua): every rule about it, run
-- through the whole range of zoom in small steps, for windows of a phone's and an iPad's
-- sizes on their sides and upright, and a square one, in both VIEWs:
--   - no jump in the camera's angle, stretch or aim, nor in how much any level shows;
--   - the angle only straightens and the aim only closes on the pitch's middle as it goes out;
--   - the level under the whole picture covers all of it, and only two are read;
--   - the limit of zoom shows the whole globe;
--   - what is left out (men, ball, fans, stadium) goes once, where it should, and comes back;
--   - never more than four levels held, however the zoom is moved;
--   - and the place's cleared forecourt (place.json's footprint) holds every ground of
--     play/grounds.lua, in both of play/stadium.lua's views, as main/match_mode.lua builds them.
--   luajit test/world_spec.lua
package.path = "playground/?.lua;" .. package.path
local zoom = require("world.zoom")
local match = require("play.match")
local stadium = require("play.stadium")
local grounds = require("play.grounds")
local gameview = require("play.gameview")
local rig = require("doll.rig")
local kick = require("play.kick")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		if failed <= 40 then
			print("FAILED: " .. what)
		end
	end
	return ok
end

-- A JSON reader, as much of one as a place.json needs (luajit has none; the engine's json.decode reads it in the game)
local function json_decode(text)
	local at = 1
	local function space()
		at = text:find("[^ \t\r\n]", at) or #text + 1
	end
	local value
	local function str()
		local out = {}
		at = at + 1
		while true do
			local c = text:sub(at, at)
			if c == '"' then
				at = at + 1
				return table.concat(out)
			elseif c == "\\" then
				local e = text:sub(at + 1, at + 1)
				local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
				if e == "u" then
					out[#out + 1] = string.char(math.min(255, tonumber(text:sub(at + 2, at + 5), 16)))
					at = at + 6
				else
					out[#out + 1] = map[e] or e
					at = at + 2
				end
			elseif c == "" then
				error("unfinished string")
			else
				out[#out + 1] = c
				at = at + 1
			end
		end
	end
	function value()
		space()
		local c = text:sub(at, at)
		if c == "{" then
			local t = {}
			at = at + 1
			space()
			if text:sub(at, at) == "}" then
				at = at + 1
				return t
			end
			while true do
				space()
				local k = str()
				space()
				assert(text:sub(at, at) == ":", "a ':' at " .. at)
				at = at + 1
				t[k] = value()
				space()
				local d = text:sub(at, at)
				at = at + 1
				if d == "}" then
					return t
				end
				assert(d == ",", "a ',' at " .. at)
			end
		elseif c == "[" then
			local t = {}
			at = at + 1
			space()
			if text:sub(at, at) == "]" then
				at = at + 1
				return t
			end
			while true do
				t[#t + 1] = value()
				space()
				local d = text:sub(at, at)
				at = at + 1
				if d == "]" then
					return t
				end
				assert(d == ",", "a ',' at " .. at)
			end
		elseif c == '"' then
			return str()
		elseif text:sub(at, at + 3) == "true" then
			at = at + 4
			return true
		elseif text:sub(at, at + 4) == "false" then
			at = at + 5
			return false
		elseif text:sub(at, at + 3) == "null" then
			at = at + 4
			return nil
		end
		local num = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", at)
		assert(num and #num > 0, "a value at " .. at)
		at = at + #num
		return tonumber(num)
	end
	return value()
end

local function read_place(name)
	local f = io.open("playground/world/places/" .. name .. "/place.json", "rb")
	if not f then
		return nil
	end
	local text = f:read("*a")
	f:close()
	return json_decode(text)
end

-- the match, its pitch and its scale, as main/match_mode.lua has them
local S = match.new({ seed = 1, human = false })
local PL, PW = match.pitch(S)
local v = kick.game.view
local TODAY = 480 / v.landscape_span_m -- (main/match_mode.lua ZOOM_OUT_M: the limit with no world)

-- the match camera's view matrix as main/main.script's view_matrix makes it, as twelve numbers
local CENTRE = { 0, 0, 0.5 }
local function view_matrix(m, yaw, pitch, cx, cy)
	local R = rig.mul(rig.mul(rig.rx(-pitch), rig.ry(-yaw)), { 1, 0, 0, 0, 0, 1, 0, -1, 0 })
	local x, y, z = rig.mulv(R, CENTRE[1] + cx, CENTRE[2] + cy, CENTRE[3])
	m[1], m[2], m[3], m[4] = R[1], R[2], R[3], -x
	m[5], m[6], m[7], m[8] = R[4], R[5], R[6], -y
	m[9], m[10], m[11], m[12] = R[7], R[8], R[9], -z
	return m
end

-- what main/match_mode.lua does with a game zoom z: the camera and the ground in the picture
local M12, R = {}, {}
local function shoot(L, W, H, z, one, cx, cy, active)
	local t = active and zoom.glide(L, z) or 0
	local pitch, stretch, deep
	local ax, ay = cx, cy
	if t > 0 then
		pitch, stretch, deep = zoom.camera(L, t)
		ax, ay = cx * (1 - t), cy * (1 - t)
	else
		pitch = one and gameview.figure or gameview.pitch
		stretch, deep = one and 1 or gameview.stretch, one and gameview.depth or 1
	end
	view_matrix(M12, 180, -pitch, ax, ay)
	local span, across
	if H > W then
		span, across = 1, v.portrait_span_m * z * S.k
	else
		span = v.landscape_span_m * z * S.k
	end
	local fw, fh = zoom.frustum(W, H, span, across, stretch)
	local ok = zoom.ground_rect(M12, fw, fh, R)
	return ok, t, pitch, stretch, ax, ay, fw, fh
end

-- WINDOWS: a phone's and an iPad's (in their pixels), on their sides and upright; a square one; a desk's
local WINDOWS = {
	{ "phone on its side", 2532, 1170 }, { "phone upright", 1170, 2532 },
	{ "small phone upright", 750, 1334 }, { "iPad on its side", 2048, 1536 }, { "iPad upright", 1536, 2048 },
	{ "square", 1000, 1000 }, { "desk", 960, 540 },
}

local function each_place(f)
	for _, name in ipairs({ "_test", "carrow_road" }) do
		local place = read_place(name)
		if place then
			f(name, place)
		elseif name == "_test" then
			check(false, "playground/world/places/_test/place.json is there (tools/world/make_test_level.py)")
		end
	end
end

each_place(function(name, place)
	print(("place %s: %d levels"):format(name, #place.levels))
	local P = zoom.place(place, PW)
	check(P.n == 8, name .. ": eight levels")
	-- (each level four times as far across as the one before, all on the pitch's middle)
	for i = 2, P.n do
		check(math.abs(P.levels[i].across / P.levels[i - 1].across - 4) < 1e-9, ("%s: L%d is four times L%d"):format(name, i, i - 1))
	end
	-- a place's real metres become this world's by the pitch's width
	check(math.abs(P.s - 2 * PW / place.pitch.width) < 1e-12, name .. ": scaled by the pitch's width")
	local x, y = zoom.to_world(P, 10, 20)
	check(x < 0 and y < 0, name .. ": u is to the screen's right (-x), v to its top (-y)")
	-- (a point lands on the same spot of the ground in two levels: its texel in each, its middle within half a texel)
	for i = 1, P.n - 1 do
		local a, b = P.levels[i], P.levels[i + 1]
		for _, pt in ipairs({ { 3.3, -7.1 }, { 100, 250 }, { -a.across * 0.4, a.across * 0.3 } }) do
			local wx, wy = zoom.to_world(P, pt[1], pt[2])
			local ca, ra = (a.x0 - wx) / a.texel, (wy - a.y0) / a.texel
			local cb, rb = (b.x0 - wx) / b.texel, (wy - b.y0) / b.texel
			check(math.abs((ca - a.n / 2) / 4 - (cb - b.n / 2)) < 1e-6 and math.abs((ra - a.n / 2) / 4 - (rb - b.n / 2)) < 1e-6,
				("%s: L%d and L%d agree where (%.0f, %.0f) is"):format(name, i, i + 1, pt[1], pt[2]))
		end
	end

	-- THE FOOTPRINT holds every ground, both views, as built for a match
	local fp = place.footprint
	for _, g in ipairs(grounds.ORDER) do
		for _, view in ipairs({ "game", "free" }) do
			local st = stadium.build(S.st.geom, S.k, { ground = g[1], view = view, frame = true, blocks = {} })
			local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
			local Pm = st.frame.P
			for i = 1, st.frame.n do
				x0, x1, y0, y1 = math.min(x0, Pm[3 * i - 2]), math.max(x1, Pm[3 * i - 2]), math.min(y0, Pm[3 * i - 1]), math.max(y1, Pm[3 * i - 1])
			end
			-- (the frame is all of it that stands on the ground: the boards, the stands, the shell.
			-- Its `outer` is more, a box the same both ends, where the near end is deeper)
			-- (this world's x, y to the place's u, v: u = -x / s, v = -y / s)
			local u0, u1, v0, v1 = -x1 / P.s, -x0 / P.s, -y1 / P.s, -y0 / P.s
			check(u0 >= fp.u[1] and u1 <= fp.u[2] and v0 >= fp.v[1] and v1 <= fp.v[2],
				("%s: the footprint u %s..%s v %s..%s holds %s (%s view): u %.1f..%.1f v %.1f..%.1f"):format(name, fp.u[1], fp.u[2], fp.v[1], fp.v[2], g[1], view, u0, u1, v0, v1))
		end
	end

	-- THE WHOLE RANGE OF ZOOM, for every window, both views, the ball in the middle and off it
	local st = stadium.build(S.st.geom, S.k, { ground = "four_stands", frame = false, blocks = {} })
	local man, ball, ground = 2.69 * S.k, 2 * match.BALL * S.k, 2 * st.outer[1]
	local V, SL, w0, w1, held, want = {}, {}, {}, {}, {}, {}
	local worst = { pitch = 0, stretch = 0, aim = 0, weight = 0 }
	for _, win in ipairs(WINDOWS) do
		local W, H = win[2], win[3]
		for _, one in ipairs({ true, false }) do
			local L = zoom.ladder({}, W, H, { k = S.k, span_l = v.landscape_span_m, span_p = v.portrait_span_m, one = one,
				pitch0 = one and gameview.figure or gameview.pitch, stretch0 = one and 1 or gameview.stretch, today = TODAY, ox = st.outer[1], oy = st.outer[2] }, P)
			local tag = ("%s %s, %s %dx%d"):format(name, one and "ONE CAMERA" or "MAP", win[1], W, H)
			check(L.z_ground > 1 and L.z_ground < TODAY and L.z_l1 > L.z_ground and L.z_most > L.z_l1, tag .. ": the ground, then L1, then the globe")
			for _, ball_at in ipairs({ { 0, 0 }, { -PW * 0.8, PL * 0.9 } }) do
				local was, prev_w = nil, nil
				local gone = { men = false, ball = false, stadium = false }
				local back = { men = false, ball = false, stadium = false }
				local o = {}
				local z, steps = 1, 0
				local most = L.z_most
				while true do
					local ok, t, pitch, stretch, ax, ay, fw, fh = shoot(L, W, H, z, one, ball_at[1], ball_at[2], true)
					if not check(ok, tag .. ": the camera looks down at the ground at zoom " .. z) then
						break
					end
					zoom.view(V, P, R, W, H)
					zoom.weights(V, P.n, w1)
					-- the base covers the picture (but past the last level's square, which is space)
					local half = P.levels[V.b].across / 2
					local covered = R.x0 >= -half and R.x1 <= half and R.y0 >= -half and R.y1 <= half
					check(covered or V.b == P.n, ("%s: L%d covers the picture at zoom %.2f"):format(tag, V.b, z))
					check(V.b >= V.c and V.f == V.b - 1, tag .. ": the base is at least the covering level, and the finer one the one before")
					-- two levels, and no more, are read with them all held
					for i = 1, P.n do
						held[i] = true
					end
					zoom.slots(V, P.n, held, SL)
					check(SL.base == V.b and (SL.fine == nil or SL.fine == V.b - 1), tag .. ": two levels read")
					local nonzero = 0
					for i = 1, P.n do
						if w1[i] > 0 then
							nonzero = nonzero + 1
						end
					end
					check(nonzero <= 2, tag .. ": no more than two levels show")
					-- what is left out, and in only once
					zoom.leave(2 * fw / W, man, ball, ground, o)
					for k in pairs(gone) do
						if not o[k] then
							gone[k] = true
						elseif gone[k] then
							back[k] = true
						end
					end
					if was then
						local dp, ds = pitch - was.pitch, math.abs(stretch - was.stretch)
						local da = math.sqrt((ax - was.ax) ^ 2 + (ay - was.ay) ^ 2)
						worst.pitch, worst.stretch, worst.aim = math.max(worst.pitch, math.abs(dp)), math.max(worst.stretch, ds), math.max(worst.aim, da)
						check(dp >= -1e-9 and dp < 0.6, ("%s: the angle only straightens, smoothly (%.3f deg at zoom %.2f)"):format(tag, dp, z))
						check(ds < 0.01, ("%s: no jump in stretch (%.4f at zoom %.2f)"):format(tag, ds, z))
						check(da < 0.5 and math.sqrt(ax * ax + ay * ay) <= math.sqrt(was.ax ^ 2 + was.ay ^ 2) + 1e-9, ("%s: the aim closes on the middle, smoothly (%.3f m at zoom %.2f)"):format(tag, da, z))
						for i = 1, P.n do
							local d = math.abs(w1[i] - prev_w[i])
							worst.weight = math.max(worst.weight, d)
							check(d < 0.05, ("%s: L%d's share does not jump (%.3f at zoom %.2f)"):format(tag, i, d, z))
						end
					end
					if t == 0 then
						check(math.abs(pitch - (one and gameview.figure or gameview.pitch)) < 1e-12, tag .. ": as it was inside the ground")
					end
					was = { pitch = pitch, stretch = stretch, ax = ax, ay = ay }
					prev_w = prev_w or {}
					for i = 1, P.n do
						prev_w[i] = w1[i]
					end
					steps = steps + 1
					if z >= most then
						break
					end
					z = math.min(most, z * 1.003)
				end
				-- at the limit: straight down on the middle, the whole globe on the screen
				local globe = zoom.GLOBE_M * P.s
				check(math.abs(was.pitch - 90) < 1e-9 and was.ax == 0 and was.ay == 0, tag .. ": straight down on the middle at the limit")
				check(R.x1 - R.x0 >= globe and R.y1 - R.y0 >= globe and R.x0 < -globe / 2 and R.y0 < -globe / 2, tag .. ": the whole globe is in the picture at the limit")
				check(math.min(R.x1 - R.x0, R.y1 - R.y0) < globe * 1.2, tag .. ": with only a little to spare")
				for k in pairs(gone) do
					check(gone[k] and not back[k], ("%s: the %s are left out once, far out, and not drawn again"):format(tag, k))
				end
				if steps < 1000 then
					check(false, tag .. ": enough steps")
				end
			end
		end
	end
	print(("%s: the most a step of 0.3%% changed: angle %.3f deg, stretch %.4f, aim %.3f m, a level's share %.4f"):format(name, worst.pitch, worst.stretch, worst.aim, worst.weight))

	-- WHERE THINGS ARE LEFT OUT, in screen pixels
	local o = {}
	zoom.leave(man / 1.01, man, ball, ground, o)
	check(o.men and o.fans, "a man of 1.01 pixels is drawn, and the fans")
	zoom.leave(man / 0.99, man, ball, ground, o)
	check(not o.men and not o.fans, "a man of 0.99 pixels is not, nor the fans")
	zoom.leave(ground / 24.5, man, ball, ground, o)
	check(o.stadium, "the stadium at 24.5 pixels across")
	zoom.leave(ground / 23.5, man, ball, ground, o)
	check(not o.stadium, "not at 23.5")

	-- NEVER MORE THAN FOUR HELD: the zoom swept out and in, and jumped about, levels arriving at once or never
	local L = zoom.ladder({}, 2532, 1170, { k = S.k, span_l = v.landscape_span_m, span_p = v.portrait_span_m, one = true,
		pitch0 = gameview.figure, stretch0 = 1, today = TODAY, ox = st.outer[1], oy = st.outer[2] }, P)
	local have = {}
	local most_held = 0
	local function step(z, arrive)
		shoot(L, 2532, 1170, z, true, 3, -5, true)
		zoom.view(V, P, R, 2532, 1170)
		zoom.plan(V, P.n, have, want)
		local n = 0
		for i = 1, P.n do
			if want[i] and (arrive or have[i]) then
				have[i] = true
			elseif not want[i] then
				have[i] = nil
			end
			if have[i] then
				n = n + 1
			end
			check(not want[i] or math.abs(i - V.p) <= zoom.DROP + 1e-9 or (i <= 2 and V.p <= 2.5), "a level is wanted only near the zoom")
		end
		most_held = math.max(most_held, n)
		-- (wanted: the base and the finer one, and those either side)
		check(want[V.b] and want[V.f], ("the two read are wanted (L%d, L%d at %.2f)"):format(V.f, V.b, V.p))
		return n
	end
	local z = 1
	while z < L.z_most do
		step(z, true)
		z = z * 1.01
	end
	while z > 1 do
		step(z, true)
		z = z / 1.01
	end
	math.randomseed(7)
	for _ = 1, 3000 do
		step(math.exp(math.random() * math.log(L.z_most)), math.random() < 0.5)
	end
	check(most_held <= 4, "never more than four levels held: " .. most_held)
	-- at the ground: L1 and L2
	have = {}
	step(1, true)
	check(have[1] and have[2] and not have[3], "in play, L1 and L2")

	-- WHILE ONE HAS NOT ARRIVED: the nearest held is read in its place, never nothing while one is held
	shoot(L, 2532, 1170, L.z_l1 * 40, true, 0, 0, true)
	zoom.view(V, P, R, 2532, 1170)
	local function only(list)
		local h = {}
		for _, i in ipairs(list) do
			h[i] = true
		end
		return h
	end
	zoom.slots(V, P.n, only({ V.b + 1 }), SL)
	check(SL.base == V.b + 1 and SL.space == (V.b + 1 == P.n), "a coarser one stands in for the base")
	zoom.slots(V, P.n, only({ 1 }), SL)
	check(SL.base == 1 and not SL.space, "or a finer one, with land past it")
	zoom.slots(V, P.n, {}, SL)
	check(SL.base == nil and SL.fine == nil, "or none: land everywhere")
	zoom.slots(V, P.n, only({ V.f, V.b }), SL)
	check(SL.base == V.b and SL.fine == V.f, "both there: both read")

	-- WITH NO PLACE: today's limit, and no glide
	local L0 = zoom.ladder({}, 960, 540, { k = S.k, span_l = v.landscape_span_m, span_p = v.portrait_span_m, one = false,
		pitch0 = gameview.pitch, stretch0 = gameview.stretch, today = TODAY, ox = st.outer[1], oy = st.outer[2] }, nil)
	check(L0.z_most == TODAY and zoom.glide(L0, 1e5) == 0 and zoom.gain(L0, 1e5) == 1, "no place: today's limit, no glide, no gain")
	check(zoom.gain(L, 1) == 1 and zoom.gain(L, L.z_ground) == 1 and math.abs(zoom.gain(L, L.z_l1) - zoom.GAIN) < 1e-9, "the gain: 1 in the ground, GAIN from L1 out")
end)

-- THE COVERED TEST (the world not drawn while the picture is inside the hole and the stands)
do
	local rects = { { x0 = -10, y0 = -10, x1 = 10, y1 = 10 }, { x0 = 10, y0 = -10, x1 = 15, y1 = 10 }, { x0 = -10, y0 = 10, x1 = 10, y1 = 14 } }
	local function r(x0, y0, x1, y1)
		return { x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
	end
	check(zoom.inside(r(-5, -5, 5, 5), rects, 3), "inside the hole")
	check(zoom.inside(r(5, -5, 14, 5), rects, 3), "across the hole and a stand")
	check(not zoom.inside(r(5, 5, 14, 13), rects, 3), "not where the corner between two stands is open")
	check(not zoom.inside(r(5, -5, 16, 5), rects, 3), "not past a stand's back")
	check(zoom.inside(r(-9, 0, 9, 13.9), rects, 3), "inside the hole and the end's stand")
end

print(("world: %d checks, %d failed"):format(checks, failed))
print(failed == 0 and "world: all good" or "world: FAILED")
os.exit(failed == 0 and 0 or 1)
