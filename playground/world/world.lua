-- THE WORLD BEYOND THE STADIUM, on the screen: the engine's side of world/zoom.lua (which has
-- every rule about it) and render/world.* (which paints it). Called from main/match_mode.lua:
-- start as a match with a stadium begins (or WORLD is turned on), frame once the match's
-- camera is set, stop when it ends (or WORLD is turned off).
--
-- WHERE IT COMES FROM. A place is a folder beside the page (world/places/NAME/: place.json,
-- palette.png, L1.png .. L8.png, life.json), never in the game's archive: world/loader.lua
-- fetches it in a browser and reads it from the disk on the desktop. The place in use is
-- the first of PLACES whose place.json is there. As a match begins, place.json and the
-- palette are fetched, and the first frame asks for L1 and L2 (the stadium is being built
-- then anyway). From then on a level is fetched when the zoom comes within two levels of it
-- and dropped when it is more than two and a half away, four at most (zoom.plan); one that
-- arrives is made a texture at most one a frame, so no frame waits for two. Nothing waits
-- for a level: until it is there the nearest one held is drawn in its place, or the colour
-- of land (zoom.slots).
--
-- WHAT IT COSTS IN PLAY. While the picture is all inside the grass's hole (the stands'
-- fronts) nothing is drawn and the frame's work is finding the ground in the picture and four
-- comparisons. Past them the world is drawn only if some of it can be seen: not while all
-- the picture is inside the hole and the stands, which stand on the rest (zoom.inside).
-- Nothing is made a frame: the tables here are kept and their numbers changed, and the
-- render script is told only when something has changed.
--
-- THE STADIUM STAYS 3D. The owner, after trying it (12 Dec 2026): "can we not just keep the
-- stadium in its normal 3d view and just have the rest be 2d around it?" So the camera
-- keeps its VIEW's angle at every zoom, the 3D stadium is drawn whole until it is under
-- zoom.STADIUM_PX pixels across, and the map round it is laid on the ground stretched along
-- the pitch by 1 / k so that it is true-shaped on the screen (zoom.lua, THE MAP'S STRETCH):
-- the render script is told k with the hole, and the moving things are given it.
--
-- THE MOVING THINGS (world/life.lua, world/life_draw.lua): M.life() is what they are given,
-- after the world's own frame (main/match_mode.lua calls their update). M.clock_at holds the
-- world's clock still, for stills (tools/shot.mjs wt = SECONDS).
local loader = require("world.loader")
local zoom = require("world.zoom")

local M = {}

local MESH = "/world#mesh"
-- The place in use: the first of these whose place.json is beside the page. (carrow_road
-- is made by tools/world/build_world.py; _test is made up, tools/world/make_test_level.py.)
-- M.asked: one asked for by name (tools/shot.mjs place=_test, for stills).
M.PLACES = { "carrow_road", "_test" }
M.asked = nil
M.clock_at = nil -- (for stills: the world's clock held at so many seconds; nil, it runs)

local W = nil -- the world while it is on in a match (nil: none)
-- (each place's palette, made once and kept: 1 kB, and the mesh holds it between matches)
local PALETTES = {}

-- (kept, and changed in place every frame)
local MAT, R, RM, V, SL, HAVE, WANT, HELD, WEIGHT = {}, {}, {}, {}, {}, {}, {}, {}, {}
local SEEN = { men = true, ball = true, fans = true, stadium = true }
local L = {}
local MSG = { on = false, hx = 0, hy = 0, k = 1, f1 = 0, f2 = 0, f3 = 1, f4 = 0, b1 = 0, b2 = 0, b3 = 1, b4 = 0, alpha = 0, past = -1, star = 1 }
local SENT = { on = false }
local OFF = { on = false }

--- WHAT THE MOVING THINGS ARE GIVEN (world/life.lua, life_draw.lua): kept up to date
-- every frame the world is on, and read, never changed, by them.
--   place     place.json, as a Lua table (nil until it has arrived)
--   life      its life.json, as a Lua table: fetched once L1 has arrived (nil until then,
--             or if the place has none)
--   to_world  function(u, v): a place's real metres on the pitch's axes as this world's x, y
--             (y stretched by 1 / k: zoom.lua, THE MAP'S STRETCH)
--   scale     this world's metres a real metre, across the pitch
--   k         the map's stretch: along the pitch a real metre is scale / k of this world's
--   rect      the ground in the picture now: x0, y0, x1, y1 (this world's metres, on the ground)
--   shows     how much each of L1, L2 and L3 shows now (0 to 1): shows[1] .. shows[3]
--   pixel     this world's metres a screen pixel across the pitch (map metres a pixel)
--   drawn     whether the world is drawn this frame at all (false in play, inside the ground)
--   clock     seconds since the world began, going on through replays and pauses (or
--             clock_at, held, for stills)
--   kits      the two sides' colours: home and away (main/match_mode.lua KITS: shirt,
--             shorts, ...), for fans walking to the ground
local LIFE = { rect = { x0 = 0, y0 = 0, x1 = 0, y1 = 0 }, shows = { 0, 0, 0 }, pixel = 1, drawn = false, clock = 0, scale = 1, k = 1 }

local said = {}
local function say_once(key, text)
	if not said[key] then
		said[key] = true
		loader.say(text)
	end
end

local function now()
	return socket and socket.gettime and socket.gettime() or os.clock()
end

--- Is the world there to be drawn: on, its place and palette in?
function M.active()
	return W ~= nil and W.state == "ready"
end

-- a level's texture's name (as world/loader.lua makes it)
local function level_name(w, i)
	return w.name .. "/L" .. i
end

-- texture slot (1: texture0, the finer level; 2: texture1, the base) to level i (nil: the palette, read by nothing)
local function bind(w, slot, i)
	if w.bound[slot] ~= i then
		w.bound[slot] = i
		go.set(MESH, slot == 1 and "texture0" or "texture1", i and w.levels[i].tex or w.palette)
	end
end

local function fail(w, why)
	if W == w then
		say_once("fail " .. tostring(w.name), "WORLD off: " .. tostring(why))
		w.state = "failed"
	end
end

local function fetch_level(w, i)
	local lv = w.levels[i]
	lv.fetching = true
	loader.fetch(w.name .. "/" .. w.P.levels[i].file, function(bytes, why)
		lv.fetching = false
		if W ~= w then
			return
		end
		if not bytes then
			lv.failed_at = now()
			say_once("L" .. i, ("WORLD %s: %s"):format(level_name(w, i), tostring(why)))
			return
		end
		lv.bytes = bytes -- (made a texture on a frame of its own: make_one)
	end)
end

-- life.json, once L1 has arrived
local function fetch_life(w)
	w.life_asked = true
	local file = w.place.life
	if type(file) ~= "string" then
		return
	end
	loader.fetch(w.name .. "/" .. file, function(bytes, why)
		if W ~= w then
			return
		end
		local ok, life = false, why
		if bytes then
			ok, life = pcall(json.decode, bytes)
		end
		if ok and type(life) == "table" then
			LIFE.life = life
		else
			say_once("life", ("WORLD %s/%s: %s"):format(w.name, file, tostring(life)))
		end
	end)
end

-- one level that has arrived made a texture (still wanted), at most one a frame
local function make_one(w)
	for i = 1, w.P.n do
		local lv = w.levels[i]
		if lv.bytes then
			local bytes = lv.bytes
			lv.bytes = nil
			if WANT[i] then
				local tex, why = loader.texture(level_name(w, i), bytes, true)
				if tex then
					lv.tex, lv.n = tex, resource.get_texture_info(tex).width
					if i == 1 and not w.life_asked then
						fetch_life(w)
					end
				else
					lv.failed_at = now()
					say_once("L" .. i .. " texture", ("WORLD %s: %s"):format(level_name(w, i), tostring(why)))
					if not graphics.TEXTURE_FORMAT_LUMINANCE then
						fail(w, why)
					end
				end
				return
			end
		end
	end
end

-- the palette, once place.json is in; then the world is ready
local function fetch_palette(w)
	local file = w.name .. "/" .. (w.place.palette or "palette.png")
	if PALETTES[w.name] then
		w.palette = PALETTES[w.name]
		w.bound[1], w.bound[2] = nil, nil
		go.set(MESH, "texture0", w.palette)
		go.set(MESH, "texture1", w.palette)
		w.state = "ready"
		return
	end
	loader.fetch(file, function(bytes, why)
		if W ~= w then
			return
		end
		local tex = nil
		if bytes then
			tex, why = loader.texture(w.name .. "/palette", bytes, false)
		end
		if not tex then
			fail(w, file .. ": " .. tostring(why))
			return
		end
		PALETTES[w.name] = tex
		w.palette = tex
		-- (texture2 is the palette: render/world.material's samplers in order; the levels' two
		-- slots hold it too until a level is put in them)
		go.set(MESH, "texture2", tex)
		go.set(MESH, "texture0", tex)
		go.set(MESH, "texture1", tex)
		w.state = "ready"
	end)
end

-- place.json: of the place asked for, or the first of PLACES that has one
local function fetch_place(w, at)
	local name = M.asked or M.PLACES[at]
	if not name then
		fail(w, "no place")
		return
	end
	loader.fetch(name .. "/place.json", function(bytes, why)
		if W ~= w then
			return
		end
		if not bytes then
			if not M.asked and at < #M.PLACES then
				fetch_place(w, at + 1)
			else
				fail(w, name .. "/place.json: " .. tostring(why))
			end
			return
		end
		local ok, place = pcall(json.decode, bytes)
		if not ok or type(place) ~= "table" or type(place.levels) ~= "table" or not place.pitch then
			fail(w, name .. "/place.json: " .. tostring(ok and "not a place" or place))
			return
		end
		if not graphics.TEXTURE_FORMAT_LUMINANCE then
			-- (a device with no one-byte textures: the world is not drawn, and nothing else changes)
			fail(w, "this device has no one-byte textures (graphics.TEXTURE_FORMAT_LUMINANCE)")
			return
		end
		w.name, w.place = name, place
		w.P = zoom.place(place, w.half_w)
		for i = 1, w.P.n do
			w.levels[i] = { fetching = false }
		end
		LIFE.place, LIFE.scale = place, w.P.s
		local P = w.P
		LIFE.to_world = function(u, v)
			return zoom.to_world(P, u, v, LIFE.k)
		end
		loader.say(("WORLD %s: %d levels, %.4f of this world's metres a real one"):format(name, P.n, P.s))
		fetch_palette(w)
	end)
end

--- The world on, for a match whose stadium is st (play/stadium.lua's build: its stands'
-- fronts, how far out it reaches, its blocks of stands), on a pitch half_w across (this
-- world's metres); man and ball: a man's height and the ball's width here; kits: the two
-- sides' colours. Again for each ground: the place and its levels are kept.
function M.start(opts)
	local st = opts.st
	if not W then
		W = { state = "place", levels = {}, bound = {}, began = now(), half_w = opts.half_w }
		LIFE.place, LIFE.life, LIFE.to_world = nil, nil, nil
		SENT.on = nil
		fetch_place(W, 1)
	elseif W.P and W.half_w ~= opts.half_w then
		W.half_w = opts.half_w
		W.P = zoom.place(W.place, opts.half_w)
		LIFE.scale = W.P.s
	end
	local w = W
	if not w then
		return
	end
	w.half_w, w.man, w.ball = opts.half_w, opts.man, opts.ball
	w.hx, w.hy = st.stands[1], st.stands[2]
	w.ox, w.oy = st.outer[1], st.outer[2]
	-- (where the world cannot be seen with the 3D stadium up: the hole, and every block of the stands)
	local rects = { { x0 = -w.hx, y0 = -w.hy, x1 = w.hx, y1 = w.hy } }
	for _, c in ipairs(st.chunks) do
		rects[#rects + 1] = { x0 = c.x0, y0 = c.y0, x1 = c.x1, y1 = c.y1 }
	end
	w.rects = rects
	LIFE.kits = opts.kits
end

--- The world off: its textures given back, nothing drawn
function M.stop()
	local w = W
	W = nil
	SEEN.men, SEEN.ball, SEEN.fans, SEEN.stadium = true, true, true, true
	LIFE.drawn = false
	if w then
		if w.state == "ready" then
			go.set(MESH, "texture0", w.palette)
			go.set(MESH, "texture1", w.palette)
		end
		for i, lv in pairs(w.levels) do
			if lv.tex then
				loader.release(level_name(w, i))
			end
		end
	end
	if SENT.on ~= false then
		SENT.on = false
		msg.post("@render:", "world", OFF)
	end
end

--- The match camera's ladder of zoom for a W x H window (zoom.ladder's; g as it has it):
-- with the world off, or its place not in, only the ground and today's limit
function M.ladder(Wpx, Hpx, g)
	return zoom.ladder(L, Wpx, Hpx, g, M.active() and W.P or nil)
end

--- What is drawn of the match this frame (zoom.leave's): men, ball, fans, stadium
function M.seen()
	return SEEN
end

--- What is on the screen, for the caption: its name and whether it is OpenStreetMap's
-- (nil while the world is not drawn)
function M.caption()
	if not (M.active() and LIFE.drawn) then
		return nil, false
	end
	return V.caption, V.osm == true
end

--- Is the picture past the streets (more of it a level after L1 than L1)?
function M.far()
	return M.active() and LIFE.drawn and (V.top or 1) > 1
end

--- The levels held now, as "1,2,3" (for play/perf.lua's report)
function M.held()
	if not M.active() then
		return ""
	end
	local s = ""
	for i = 1, W.P.n do
		if W.levels[i].tex then
			s = s == "" and tostring(i) or s .. "," .. i
		end
	end
	return s
end

--- The moving things' view of the world (LIFE above)
function M.life()
	return LIFE
end

M.ms = 0 -- the world's own Lua seconds, the last frame

local function tell()
	local changed = false
	for k, v in pairs(MSG) do
		if SENT[k] ~= v then
			SENT[k] = v
			changed = true
		end
	end
	if changed then
		msg.post("@render:", "world", MSG)
	end
end

local function off()
	if SENT.on ~= false then
		SENT.on = false
		msg.post("@render:", "world", OFF)
	end
end

--- Each frame, once the camera is set: view (its matrix), span, across, stretch as the
-- render script is told them, in a Wpx x Hpx window; k the map's stretch (zoom.k: the game's
-- view's, in a replay too)
function M.frame(view, span, across, stretch, Wpx, Hpx, k)
	local w = W
	LIFE.k = k or 1
	if not (w and w.state == "ready") then
		SEEN.men, SEEN.ball, SEEN.fans, SEEN.stadium = true, true, true, true
		LIFE.drawn = false
		if w then
			off()
		end
		M.ms = 0
		return
	end
	local began = now()
	local m = MAT
	m[1], m[2], m[3], m[4] = view.m00, view.m01, view.m02, view.m03
	m[5], m[6], m[7], m[8] = view.m10, view.m11, view.m12, view.m13
	m[9], m[10], m[11], m[12] = view.m20, view.m21, view.m22, view.m23
	local fw, fh = zoom.frustum(Wpx, Hpx, span, across, stretch)
	LIFE.clock = M.clock_at or (began - w.began)
	if not zoom.ground_rect(m, fw, fh, R) then
		SEEN.men, SEEN.ball, SEEN.fans, SEEN.stadium = true, true, true, true
		LIFE.drawn = false
		off()
		M.ms = now() - began
		return
	end
	local P, n = w.P, w.P.n
	-- (in play, all inside the grass's hole, with L1 and L2 held or on their way: no more to do)
	if R.x0 > -w.hx and R.x1 < w.hx and R.y0 > -w.hy and R.y1 < w.hy and SENT.on == false
		and (w.levels[1].tex or w.levels[1].fetching or w.levels[1].bytes) and (w.levels[2].tex or w.levels[2].fetching or w.levels[2].bytes) then
		SEEN.men, SEEN.ball, SEEN.fans, SEEN.stadium = true, true, true, true
		LIFE.drawn = false
		make_one(w)
		M.ms = now() - began
		return
	end
	zoom.view(V, P, zoom.to_map(R, LIFE.k, RM), Wpx, Hpx)
	zoom.leave(2 * fw / Wpx, w.man, w.ball, 2 * w.ox, SEEN)
	local drawn = not (SEEN.stadium and zoom.inside(R, w.rects, #w.rects))
	-- the levels: fetched, made, read and dropped
	local t = began
	for i = 1, n do
		local lv = w.levels[i]
		-- (one that failed is not asked for again for a while)
		HAVE[i] = lv.tex ~= nil or lv.fetching or lv.bytes ~= nil or (lv.failed_at ~= nil and t - lv.failed_at < 10)
	end
	zoom.plan(V, n, HAVE, WANT)
	for i = 1, n do
		local lv = w.levels[i]
		if WANT[i] and not HAVE[i] then
			fetch_level(w, i)
		end
	end
	make_one(w)
	for i = 1, n do
		HELD[i] = w.levels[i].tex ~= nil
	end
	zoom.slots(V, n, HELD, SL)
	bind(w, 2, SL.base)
	if SL.fine then
		bind(w, 1, SL.fine)
	end
	for i = 1, n do
		local lv = w.levels[i]
		if lv.tex and not WANT[i] and SL.base ~= i and SL.fine ~= i then
			-- (out of its slot first: a texture is freed only once nothing holds it)
			if w.bound[1] == i then
				bind(w, 1, nil)
			end
			if w.bound[2] == i then
				bind(w, 2, nil)
			end
			loader.release(level_name(w, i))
			lv.tex = nil
		end
	end
	-- what the render script is told (only when it changes)
	MSG.on = drawn
	MSG.hx, MSG.hy, MSG.k = SEEN.stadium and w.hx or 0, SEEN.stadium and w.hy or 0, LIFE.k
	local l = SL.fine and P.levels[SL.fine]
	if l then
		MSG.f1, MSG.f2, MSG.f3, MSG.f4 = l.x0, l.y0, l.texel, w.levels[SL.fine].n
	else
		MSG.f4 = 0
	end
	l = SL.base and P.levels[SL.base]
	if l then
		MSG.b1, MSG.b2, MSG.b3, MSG.b4 = l.x0, l.y0, l.texel, w.levels[SL.base].n
	else
		MSG.b4 = 0
	end
	MSG.alpha = SL.alpha
	MSG.past = SL.space and -1 or P.land
	MSG.star = math.max(1, math.floor(math.min(Wpx, Hpx) / 400 + 0.5))
	if drawn then
		tell()
	else
		off()
	end
	-- and the moving things' view of it
	local r = LIFE.rect
	r.x0, r.y0, r.x1, r.y1 = R.x0, R.y0, R.x1, R.y1
	zoom.weights(V, n, WEIGHT)
	LIFE.shows[1], LIFE.shows[2], LIFE.shows[3] = WEIGHT[1], WEIGHT[2] or 0, WEIGHT[3] or 0
	LIFE.pixel, LIFE.drawn = V.gm, drawn
	M.ms = now() - began
end

return M
