-- The world beyond the stadium's zoom (playground/world/zoom.lua): every rule about it, run
-- through the whole range of zoom in small steps, for windows of a phone's and an iPad's
-- sizes on their sides and upright, and a square one, in both VIEWs:
--   - the camera never tips: its angle and stretch are its VIEW's at every zoom (the owner:
--     "keep the stadium in its normal 3d view and just have the rest be 2d around it");
--   - a square of the map is a square on the screen, through the camera's own sums;
--   - no jump in the aim, nor in how much any level shows; the aim only closes on the
--     pitch's middle as it goes out;
--   - the level under the whole picture covers all of it, and only two are read;
--   - the ground found in the picture (rect) holds all that the camera sees;
--   - the limit of zoom shows the whole globe;
--   - the stadium is drawn wherever it is STADIUM_PX across or more, men and the ball while a
--     pixel or more; each goes once, far out, and does not come back;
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

-- (place.json read by test/json.lua)
local json_decode = dofile("test/json.lua").decode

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
local M12, R, RM = {}, {}, {}
local function shoot(L, W, H, z, one, cx, cy, active)
	local t = active and zoom.glide(L, z) or 0
	local ax, ay = cx, cy
	if t > 0 then
		ax, ay = cx * (1 - t), cy * (1 - t)
	end
	local pitch = one and gameview.figure or gameview.pitch
	local stretch = one and 1 or gameview.stretch
	view_matrix(M12, 180, -pitch, ax, ay)
	local span, across
	if H > W then
		span, across = 1, v.portrait_span_m * z * S.k
	else
		span = v.landscape_span_m * z * S.k
	end
	local fw, fh = zoom.frustum(W, H, span, across, stretch)
	local ok = zoom.ground_rect(M12, fw, fh, R)
	zoom.to_map(R, L.k, RM)
	return ok, t, pitch, stretch, ax, ay, fw, fh
end

-- where a point of the ground (x, y) is on the screen, in pixels from its middle, as the
-- render script draws it: the camera's view matrix (M12), then its frustum (fw, fh)
local function on_screen(x, y, fw, fh, W, H)
	local m = M12
	-- (the twelve numbers are the view matrix's first three rows, as ground_rect reads them)
	local cx = m[1] * x + m[2] * y + m[4]
	local cy = m[5] * x + m[6] * y + m[8]
	return cx / fw * W / 2, cy / fh * H / 2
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
			-- (this world's x, y to the place's u, v: u = -x / s, v = -y k / s, for each VIEW's k:
			-- MAP's, 1, is the most; ONE CAMERA's forecourt reaches half as far again past the stands)
			for _, kv in ipairs({ { "ONE CAMERA", zoom.k(gameview.figure, 1) }, { "MAP", zoom.k(gameview.pitch, gameview.stretch) } }) do
				local k = kv[2]
				local u0, u1, v0, v1 = -x1 / P.s, -x0 / P.s, -y1 * k / P.s, -y0 * k / P.s
				check(u0 >= fp.u[1] and u1 <= fp.u[2] and v0 >= fp.v[1] and v1 <= fp.v[2],
					("%s: the footprint u %s..%s v %s..%s holds %s (%s ground, %s): u %.1f..%.1f v %.1f..%.1f"):format(name, fp.u[1], fp.u[2], fp.v[1], fp.v[2], g[1], view, kv[1], u0, u1, v0, v1))
			end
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
					zoom.view(V, P, RM, W, H)
					zoom.weights(V, P.n, w1)
					-- the camera never tips
					check(pitch == (one and gameview.figure or gameview.pitch) and stretch == (one and 1 or gameview.stretch), tag .. ": the camera's angle and stretch are its VIEW's")
					-- a square of the map is a square on the screen: 100 real metres each way about
					-- a point, through to_world, the camera and its frustum
					if steps % 25 == 0 then
						local u0, v0 = 37, -52
						local d = 100 * math.max(1, z / 30)
						local ax0, ay0 = zoom.to_world(P, u0, v0, L.k)
						local ax1, ay1 = zoom.to_world(P, u0 + d, v0, L.k)
						local ax2, ay2 = zoom.to_world(P, u0, v0 + d, L.k)
						local sx0, sy0 = on_screen(ax0, ay0, fw, fh, W, H)
						local sx1, sy1 = on_screen(ax1, ay1, fw, fh, W, H)
						local sx2, sy2 = on_screen(ax2, ay2, fw, fh, W, H)
						local across, along = math.sqrt((sx1 - sx0) ^ 2 + (sy1 - sy0) ^ 2), math.sqrt((sx2 - sx0) ^ 2 + (sy2 - sy0) ^ 2)
						local dot = (sx1 - sx0) * (sx2 - sx0) + (sy1 - sy0) * (sy2 - sy0)
						check(math.abs(across / along - 1) < 1e-9 and math.abs(dot) < 1e-9 * across * along,
							("%s: a square of the map is square on the screen (%.6f, at zoom %.2f)"):format(tag, across / along, z))
						-- (and a map metre is as many screen pixels as view says: gm)
						check(math.abs(across / (d * P.s) * V.gm - 1) < 1e-6, ("%s: the map's metres a pixel are view's (zoom %.2f)"):format(tag, z))
						-- rect holds all that the camera sees: every point of a grid on the screen is on the ground inside it
						local a11, a12 = on_screen(1, 0, fw, fh, W, H)
						local b0x, b0y = on_screen(0, 0, fw, fh, W, H)
						local a21, a22 = on_screen(0, 1, fw, fh, W, H)
						a11, a12, a21, a22 = a11 - b0x, a12 - b0y, a21 - b0x, a22 - b0y
						local det = a11 * a22 - a21 * a12
						local inside = true
						for gx = -1, 1, 0.25 do
							for gy = -1, 1, 0.25 do
								local px, py = gx * W / 2 - b0x, gy * H / 2 - b0y
								local x = (px * a22 - py * a21) / det
								local y = (a11 * py - a12 * px) / det
								local e = 1e-6 * (R.x1 - R.x0 + R.y1 - R.y0)
								if x < R.x0 - e or x > R.x1 + e or y < R.y0 - e or y > R.y1 + e then
									inside = false
								end
							end
						end
						check(inside, ("%s: rect holds everything the camera sees (zoom %.2f)"):format(tag, z))
						-- the stadium drawn wherever it is STADIUM_PX across or more
						local s0 = on_screen(-st.outer[1], 0, fw, fh, W, H)
						local s1 = on_screen(st.outer[1], 0, fw, fh, W, H)
						zoom.leave(2 * fw / W, man, ball, ground, o)
						check(o.stadium == (math.abs(s1 - s0) >= zoom.STADIUM_PX - 1e-9) and o.fans == o.stadium,
							("%s: the stadium, %.1f pixels across, drawn %s, with its fans (zoom %.2f)"):format(tag, math.abs(s1 - s0), tostring(o.stadium), z))
					end
					-- the base covers the picture (but past the last level's square, which is space)
					local half = P.levels[V.b].across / 2
					local covered = RM.x0 >= -half and RM.x1 <= half and RM.y0 >= -half and RM.y1 <= half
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
						check(dp == 0 and ds == 0, ("%s: the angle and stretch do not change with zoom (%.3f deg at zoom %.2f)"):format(tag, dp, z))
						check(da < 0.5 and math.sqrt(ax * ax + ay * ay) <= math.sqrt(was.ax ^ 2 + was.ay ^ 2) + 1e-9, ("%s: the aim closes on the middle, smoothly (%.3f m at zoom %.2f)"):format(tag, da, z))
						for i = 1, P.n do
							local d = math.abs(w1[i] - prev_w[i])
							worst.weight = math.max(worst.weight, d)
							check(d < 0.05, ("%s: L%d's share does not jump (%.3f at zoom %.2f)"):format(tag, i, d, z))
						end
					end
					if t == 0 then
						check(ax == ball_at[1] and ay == ball_at[2], tag .. ": aimed as it was, inside the ground")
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
				-- at the limit: on the middle, the whole globe on the screen (on the map, as shown)
				local globe = zoom.GLOBE_M * P.s
				check(was.ax == 0 and was.ay == 0, tag .. ": aimed at the middle at the limit")
				check(RM.x1 - RM.x0 >= globe and RM.y1 - RM.y0 >= globe and RM.x0 < -globe / 2 and RM.y0 < -globe / 2 and RM.x1 > globe / 2 and RM.y1 > globe / 2, tag .. ": the whole globe is in the picture at the limit")
				check(math.min(RM.x1 - RM.x0, RM.y1 - RM.y0) < globe * 1.2, tag .. ": with only a little to spare")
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
	check(worst.pitch == 0 and worst.stretch == 0, name .. ": the camera never tipped")

	-- WHERE THINGS ARE LEFT OUT, in screen pixels
	local o = {}
	zoom.leave(man / 1.01, man, ball, ground, o)
	check(o.men and o.fans, "a man of 1.01 pixels is drawn, and the fans")
	zoom.leave(man / 0.99, man, ball, ground, o)
	check(not o.men and o.fans and o.stadium, "a man of 0.99 pixels is not, but the fans and the stadium are")
	zoom.leave(ground / (zoom.STADIUM_PX + 0.01), man, ball, ground, o)
	check(o.stadium and o.fans, "the stadium and its fans just over STADIUM_PX across")
	zoom.leave(ground / (zoom.STADIUM_PX - 0.01), man, ball, ground, o)
	check(not o.stadium and not o.fans, "not just under")

	-- NEVER MORE THAN FOUR HELD: the zoom swept out and in, and jumped about, levels arriving at once or never
	local L = zoom.ladder({}, 2532, 1170, { k = S.k, span_l = v.landscape_span_m, span_p = v.portrait_span_m, one = true,
		pitch0 = gameview.figure, stretch0 = 1, today = TODAY, ox = st.outer[1], oy = st.outer[2] }, P)
	local have = {}
	local most_held = 0
	local function step(z, arrive)
		shoot(L, 2532, 1170, z, true, 3, -5, true)
		zoom.view(V, P, RM, 2532, 1170)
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
	zoom.view(V, P, zoom.to_map(R, L.k, RM), 2532, 1170)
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
