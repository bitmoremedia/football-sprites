-- THE MOVING THINGS ON THE SCREEN: the engine's side of world/life.lua (which has every rule
-- about who moves where) and render/world_life.* (which draws them). Called each frame from
-- main/match_mode.lua after the world's own (world/world.lua), with what the world gives them
-- (world.life(): the place, its life.json, the ground in the picture, how much L1 to L3 show,
-- the clock, the kits).
--
-- Two meshes on /world: #life, the things on the ground (boats, trains, traffic, fans),
-- drawn by the render script just after the map and so under the 3D stadium; and #sky (cloud
-- shadows, the airship's shadow, birds, the airship), drawn over everything but the buttons.
-- A mover is one triangle of three vertices at its own place in its mesh's buffer, always the
-- same place; each frame only those whose numbers have changed are written into the
-- buffer's streams (a car moves a pixel every few frames), and the buffer is given to its
-- mesh only if something has. Nothing is made a frame.
--
-- WHAT IT COSTS IN PLAY: nothing. While the world is not drawn (world.life().drawn false: in
-- play, inside the ground), or none of levels 1 to 3 shows (the county out to the globe), the
-- meshes are off, the render script is told so once, and a frame here is three tests.
-- M.ms is this module's own seconds the last frame (main/match_mode.lua adds them to the
-- world's own, play/perf.lua's world and COST's).
--
-- THE GROUND'S SCALE, in one place (grid, below): a level's pixel is (its metres) x (the
-- world's metres a real metre) across the pitch, and that over k along it (k: world.life().k,
-- the game's view's own: about 0.66 in ONE CAMERA, 1 in MAP; how much a metre along the pitch
-- is drawn shorter on the screen than one across it: world/zoom.lua, THE MAP'S STRETCH). Everything about where a mover is and how it moves is
-- world/life.lua's, in the map's real metres; only here and in render/world_life.vp is it put
-- on the ground.
local life = require("world.life")
local sheet = require("world.life_sheet")
local loader = require("world.loader")

local M = {}

M.SEED = 1
local LIFE, SKY = "/world#life", "/world#sky"
local CLOUD_DARK = 0.2 -- how dark a cloud's shadow is (the share of the light it takes)

local S = nil -- the movers and their buffers, once there is a life.json (kept between matches of one place)
local on = false
M.ms = 0
M.shown = 0 -- movers drawn the last frame (for the smoke run)

local V4 = vmath.vector4()
local STREAMS = {
	{ name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 },
	{ name = hash("corner"), type = buffer.VALUE_TYPE_FLOAT32, count = 1 },
	{ name = hash("look"), type = buffer.VALUE_TYPE_FLOAT32, count = 2 },
}

-- a buffer of n triangles, every one hidden
local function mesh(url, n)
	local buf = buffer.create(3 * math.max(n, 1), STREAMS)
	local C = buffer.get_stream(buf, hash("corner"))
	for j = 0, math.max(n, 1) - 1 do
		C[3 * j + 1], C[3 * j + 2], C[3 * j + 3] = 0, 1, 2
	end
	local res = go.get(url, "vertices")
	resource.set_buffer(res, buf)
	return { url = url, buf = buf, res = res, P = buffer.get_stream(buf, hash("position")), Q = buffer.get_stream(buf, hash("look")), dirty = false }
end

local function tint(url, j, c)
	V4.x, V4.y, V4.z, V4.w = c[1], c[2], c[3], 1
	go.set(url, "tints", V4, { index = j })
end

local function build(hook)
	local began = loader.now()
	local L = life.new(hook.life, hook.place, M.SEED)
	local s = { L = L, place = hook.place, lj = hook.life }
	s.ground = mesh(LIFE, L.ground)
	s.sky = mesh(SKY, L.n - L.ground)
	-- what was last written of each mover: its corner, its place on the sheet, its look
	s.WA, s.WB, s.WC, s.WX, s.WY = {}, {}, {}, {}, {}
	for i = 1, L.n do
		s.WA[i], s.WB[i], s.WC[i], s.WX[i], s.WY[i] = 0, 0, 0, 0, 0
	end
	for j, t in ipairs(sheet.TINTS) do
		tint(LIFE, j, { t[2], t[3], t[4] })
		tint(SKY, j, { t[2], t[3], t[4] })
	end
	s.told = {}
	loader.say(("WORLD life: %d movers (%d on the ground), made in %.1f ms"):format(L.n, L.ground, (loader.now() - began) * 1000))
	return s
end

-- the two sides' shirts, as the kits are now
local function kits(s, k)
	if s.kits == k or not k then
		return
	end
	s.kits = k
	for j, side in ipairs({ k.home, k.away }) do
		local c = side and side.shirt
		if c then
			tint(LIFE, j, c)
			tint(SKY, j, c)
		end
	end
end

-- (a constant on both meshes, only when it changes)
local function tell(s, name, x, y, z, w, fragment)
	local t = s.told[name]
	if not t then
		t = {}
		s.told[name] = t
	end
	if t[1] == x and t[2] == y and t[3] == z and t[4] == w then
		return
	end
	t[1], t[2], t[3], t[4] = x, y, z, w
	V4.x, V4.y, V4.z, V4.w = x, y, z, w
	go.set(LIFE, name, V4)
	go.set(SKY, name, V4)
end

local ACROSS, ALONG = {}, {}

--- THE GROUND'S SCALE: this world's metres a pixel of levels 1 to 3 across the pitch and
-- along it (across over k), into ACROSS and ALONG; and the shader told. The one place k enters.
local function grid(s, hook)
	local k = hook.k or 1
	local lv = s.place.levels
	for j = 1, 3 do
		ACROSS[j] = (lv[j] and lv[j].mpp or 0.6 * 4 ^ (j - 1)) * hook.scale
		ALONG[j] = ACROSS[j] / k
	end
	tell(s, "across", ACROSS[1], ACROSS[2], ACROSS[3], s.L.half)
	tell(s, "along", ALONG[1], ALONG[2], ALONG[3], 0)
	return k
end
M.ACROSS, M.ALONG = ACROSS, ALONG

-- the meshes on or off, and the render script told
local function turn(want)
	if on == want then
		return
	end
	on = want
	msg.post(LIFE, want and "enable" or "disable")
	msg.post(SKY, want and "enable" or "disable")
	msg.post("@render:", "world_life", { on = want })
end

-- mover i's numbers into slot j of mesh m, where they have changed
local function write(s, m, i, j)
	local L = s.L
	local WX = s.WX
	local b = 9 * (j - 1)
	local q = 6 * (j - 1)
	if not L.ON[i] then
		if WX[i] ~= 0 then
			WX[i] = 0
			local Q = m.Q
			Q[q + 1], Q[q + 3], Q[q + 5] = 0, 0, 0
			m.dirty = true
		end
		return 0
	end
	local fr = L.FR[i]
	local f = (fr - 1) * 6
	local F = sheet.F
	local a, c = L.COL[i], L.ROW[i]
	local at = F[f + 1] + 1024 * F[f + 2]
	if s.WA[i] ~= a or s.WB[i] ~= c or s.WC[i] ~= at then
		s.WA[i], s.WB[i], s.WC[i] = a, c, at
		local P = m.P
		P[b + 1], P[b + 2], P[b + 3] = a, c, at
		P[b + 4], P[b + 5], P[b + 6] = a, c, at
		P[b + 7], P[b + 8], P[b + 9] = a, c, at
		m.dirty = true
	end
	local x = F[f + 3] + 128 * F[f + 4] + 16384 * L.TN[i]
	local y = L.AL[i] + 16 * L.MD[i] + 64 * L.GL[i]
	if WX[i] ~= x or s.WY[i] ~= y then
		WX[i], s.WY[i] = x, y
		local Q = m.Q
		Q[q + 1], Q[q + 2], Q[q + 3], Q[q + 4], Q[q + 5], Q[q + 6] = x, y, x, y, x, y
		m.dirty = true
	end
	return 1
end

--- The moving things, given hook (world.life()), once the world has had its frame
function M.frame(hook)
	local began = loader.now()
	local shows = hook.shows
	if not (hook.drawn and hook.life and hook.place and shows[1] + shows[2] + shows[3] > 0) then
		turn(false)
		M.shown = 0
		M.ms = loader.now() - began
		return
	end
	local s = S
	if not s or s.lj ~= hook.life or s.place ~= hook.place then
		s = build(hook)
		S = s
	end
	kits(s, hook.kits)
	local k = grid(s, hook)
	tell(s, "fade", shows[1], shows[2], shows[3], 0)
	-- (a cloud's dither: on the pixels of the level that shows most, but never finer than the screen's)
	local cell = shows[1] >= 0.5 and 1 or 4
	while cell * ACROSS[1] < hook.pixel and cell < 64 do
		cell = cell * 2
	end
	local kc = sheet.CLOUD_M / s.L.mpp[1]
	tell(s, "cloud", kc, cell, CLOUD_DARK, 0)
	tell(s, "cloud_look", kc, cell, CLOUD_DARK, sheet.SHADOW_A)
	-- the ground in the picture, in the map's real metres (to_world's other way: x = -u scale,
	-- y = -v scale / k)
	local r, sc = hook.rect, hook.scale
	local L = s.L
	life.update(L, hook.clock, -r.x1 / sc, -r.y1 * k / sc, -r.x0 / sc, -r.y0 * k / sc, shows[1], shows[2], shows[3])
	local shown = 0
	local g, sky = s.ground, s.sky
	for i = 1, L.ground do
		shown = shown + write(s, g, i, i)
	end
	for i = L.ground + 1, L.n do
		shown = shown + write(s, sky, i, i - L.ground)
	end
	if g.dirty then
		g.dirty = false
		resource.set_buffer(g.res, g.buf)
	end
	if sky.dirty then
		sky.dirty = false
		resource.set_buffer(sky.res, sky.buf)
	end
	M.shown = shown
	turn(true)
	M.ms = loader.now() - began
end

--- Off (the world turned off, or the match over): the meshes off; the movers are kept
function M.stop()
	turn(false)
	M.shown = 0
	M.ms = 0
end

--- Whether they are drawn, and how many (the smoke run)
function M.state()
	return on, M.shown, S and S.L.n or 0
end

return M
