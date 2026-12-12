-- The 11 v 11 match on the screen: main/main.script's engine side of play/match.lua.
--
-- 22 footballers (made once, from main.go's factory, and kept), the one ball, the two
-- goals (render/goal_*, net.*), and a ring on the grass under the man the pad drives. Each
-- frame: the match's ticks, as many as the frame's time holds at the match's speed
-- (play/match.lua SPEED); the camera after the ball
-- as football-game's goes after it; and every man in the picture posed where the match
-- has him, part of the way through the latest tick. (The men out of the picture cost
-- nothing: the name bar's COST says how many were drawn, the ticks' and the posing's ms,
-- and the frames a second.)
--
-- Past a stadium's stands, the world beyond it (THE WORLD BEYOND THE STADIUM, below): with
-- it on, the match camera zooms on out to the globe, keeping its own angle, the 3D stadium
-- drawn in it with the map flat round it, and what is too small to see there is not drawn
-- (the match plays on).
--
-- It is called from main.script's own functions, so "#dolls" and the messages are that
-- script's. self is that script's: the camera (yaw, pitch, game, game_zoom, cx, cy), the
-- pad, fixed_t.
local match = require("play.match")
local replay = require("play.replay")
local puppet = require("doll.puppet")
local gameview = require("play.gameview")
local kick = require("play.kick")
local data = require("doll.rig_data")
local stadium = require("play.stadium")
local grounds = require("play.grounds")
local world = require("world.world")
local zoom = require("world.zoom")
local life_draw = require("world.life_draw")

local M = {}

-- Where the match is played: one of play/grounds.lua's GROUNDS, by name (nil: its default).
-- (To come: the home side's own ground.)
M.ground = nil

local GROUND = "/ground#model"
-- A REPLAY (play/replay.lua: the match itself put back and played again) is run at one of
-- these speeds, the third as it opens; a goal's own replay, shown by itself, goes at the
-- match's speed and at half of it from so many ticks before the ball crosses the line
M.SPEEDS = { 0.25, 0.5, 1, 2 }
M.SPEED_NAMES = { "x1/4", "x1/2", "x1", "x2" }
local GOAL_SLOW_TICKS, GOAL_SLOW = 50, 0.5
local FRAME, NET = "/goals#frame", "/goals#net"
local END_M = 4 -- m of the match's in front of a goal line that a picture of that goal looks at (tools/goal_sizes.sh)
-- football-game's camera (its match/view/config.lua): it aims this many seconds of the
-- ball's travel ahead of the ball, no further than so many of its metres, closes on that
-- this quickly, and goes at once to a ball that has jumped further than snap
local LOOK_AHEAD_S, LOOK_AHEAD_M, FOLLOW_RATE, SNAP_M = 0.35, 4.5, 5.0, 20.0
-- The ring's inside edge and how far it reaches beyond, in the match's metres. (football-game's
-- is 0.47, its man's body, and 0.22 beyond: this footballer stands wider than that, and would hide it.)
local RING_M, RING_REACH_M = 0.66, 0.2
-- m here: a man this far outside the picture's edge is not drawn (he is 1 m long, lying down, and his shadow is thrown further)
local OFF_M = 1.5 + math.sqrt(puppet.CAST[1] ^ 2 + puppet.CAST[2] ^ 2)
local FREE_SPAN = 3 -- the free camera shows this many times what the viewer's span says: a match is bigger than a man
local LAID = 0.3 -- a man laid on the grass throws his shadow this much of the way a standing man does
-- The furthest the match is seen from, in its metres up a window on its side: the whole
-- ground small in the middle of the picture, whichever end the ball is at. (It was 160,
-- football-game's camera.zoom_max_team_m, set when the pitch was 90 m long and nothing
-- stood round it. At 180 m, with stands, an iPad's picture stopped short of the far goal:
-- the owner, 12 Dec 2026, "I want to be able to zoom quite far out still".)
local ZOOM_OUT_M = 480
-- CONTROL HIM's CROSSES (this repo's camera; football-game's goes after the ball there too,
-- on a pitch two thirds as wide): the ball is put down 41 to 47 m from him, far outside a
-- picture that follows it, and is on him two thirds of a second after it is struck. So with
-- crosses on the picture holds both: it is aimed half way between him and the ball, and
-- drawn back as far as keeps them both in it with this much of the match's to spare round
-- them (quickly out, at OUT a second, and in again at IN), by itself never further than MOST.
local CROSS_SPARE_M, CROSS_OUT, CROSS_IN, CROSS_MOST_M = 5, 6.0, 2.0, 160

local KITS = {
	data.colours, -- the home side: as he is
	{ shirt = { 0.16, 0.36, 0.86 }, collar = { 0.95, 0.95, 0.95 }, sock = { 0.16, 0.36, 0.86 }, shorts = { 0.1, 0.14, 0.3 }, trim = { 0.95, 0.95, 0.95 } },
}
local KEEPERS = {
	{ shirt = { 0.2, 0.62, 0.3 }, collar = { 0.1, 0.36, 0.16 }, sock = { 0.2, 0.62, 0.3 }, shorts = { 0.12, 0.13, 0.14 }, trim = { 0.95, 0.95, 0.95 } },
	{ shirt = { 0.96, 0.8, 0.2 }, collar = { 0.7, 0.5, 0.1 }, sock = { 0.96, 0.8, 0.2 }, shorts = { 0.12, 0.13, 0.14 }, trim = { 0.95, 0.95, 0.95 } },
}

local function now()
	return socket and socket.gettime and socket.gettime() or os.clock()
end

local function show(c, on)
	if c.on ~= on then
		c.on = on
		for j = 1, #c.urls do
			msg.post(c.urls[j], on and "enable" or "disable")
		end
	end
end

-- The goals: their frames are on the footballer's shaders, as the ball is (one piece that
-- does not move); their nets have their own (render/net.*).
local function goals(self, on)
	if not self.goal_frame then
		self.goal_frame = puppet.ball(msg.url(FRAME))
	end
	if on then
		puppet.ball_at(self.goal_frame, 0, 0, 0, { 0, 0, 0, 1 })
	else
		puppet.ball_at(self.goal_frame)
	end
	msg.post(NET, on and "enable" or "disable")
end

-- The nets, bent round the ball: what the match has of the dent in one, and the heave and
-- the ripple that are only drawn (play/net.lua), told to the net's shader (render/net.vp)
local NET_TOLD = { "dent", "dent_way", "drag", "dent2", "dent2_way", "hit", "hit_way", "wave", "soft" }
local net_v = vmath.vector4()
local function nets(S, u)
	local look = match.net(S, u)
	for _, name in ipairs(NET_TOLD) do
		local v = look[name]
		net_v.x, net_v.y, net_v.z, net_v.w = v[1], v[2], v[3], v[4]
		go.set(NET, name, net_v)
	end
end

-- THE STADIUM (play/stadium.lua): the ground the match is played at (M.ground: one of
-- play/grounds.lua's, by name), built once for a pitch's size and kept, its boards on
-- the match's walls; its fans in the two sides' colours (KITS: home and away). Off when
-- no match is on. The grass beyond the boards is the ground round a stadium's pitch
-- (render/ground.fp's stadium).
-- Its fans are in blocks (play/stadium.lua CHUNKS), and in play only the blocks in the
-- picture are drawn: as the match opens, at its middle, none. At the kick-off only the
-- stands themselves are made; the fans are made after it, BUDGET seconds of them a frame,
-- the blocks nearest the picture first, and a block the picture reaches before it is made
-- is finished there and then. Then the rest of each fan (the "unseen" part: what the
-- match's camera never sees of him), only for a replay's free camera, which draws every
-- block whole; sent to the screen when the free camera first wants it.
--
-- ITS TWO VIEWS (play/stadium.lua THE TWO VIEWS). The match's camera has the ground built
-- for it: the near end's stand low, its shell set back. A replay's free camera has the
-- ground as it is. Both are play/stadium.lua's, from the one ground, and they are the
-- same but at the near end. So for the free camera: the other frame (FREE) is drawn, not
-- the game's; and of a block at the near end, the game's fans are not drawn and the
-- ground-as-it-is's are, whole (made into that block's MORE, where another block has the
-- rest of its fans). They are made after the kick-off with the rest.
local STADIUM = { frame = "/stadium#frame", shadow = "/stadium#shadow" }
local FREE = { frame = "/stadium#free", shadow = "/stadium#free_shadow" }
local CROWD, MORE = {}, {}
for i = 1, stadium.CHUNKS do
	CROWD[i] = "/stadium#crowd" .. i
	MORE[i] = "/stadium#more" .. i
end
local BUDGET = 0.002
local HEIGHT_K = 0.75 -- (in the game's views a height is drawn up the screen at this much of it: play/gameview.lua)
local STREAMS = { { name = hash("position"), type = buffer.VALUE_TYPE_FLOAT32, count = 3 }, { name = hash("slot"), type = buffer.VALUE_TYPE_FLOAT32, count = 1 } }

local function fill(url, m)
	local n = m.n
	local buf = buffer.create(math.max(n, 3), STREAMS)
	local P, C = buffer.get_stream(buf, hash("position")), buffer.get_stream(buf, hash("slot"))
	local mp, mc = m.P, m.C
	for i = 1, n * 3 do
		P[i] = mp[i]
	end
	for i = 1, n do
		C[i] = mc[i]
	end
	resource.set_buffer(go.get(url, "vertices"), buf)
end

-- (while the fans are made between frames: they stop for the frame once they have had
-- BUDGET, unless they are wanted now)
local slice_from, rush = 0, false
local function pause()
	if not rush and now() - slice_from > BUDGET then
		coroutine.yield()
	end
end

-- One block of fans, part "seen", "unseen" or "whole", of the game's view or the free
-- camera's: counted, then made straight into a buffer of that size
local function block(g, k, i, part, ground, view)
	local blocks = { [i] = true }
	local n = stadium.build(g, k, { ground = ground, view = view, part = part, blocks = blocks, sinks = false, pause = pause }).crowd[i].n
	local buf = buffer.create(math.max(n, 3), STREAMS)
	stadium.build(g, k, { ground = ground, view = view, part = part, blocks = blocks, pause = pause,
		sinks = { [i] = { P = buffer.get_stream(buf, hash("position")), C = buffer.get_stream(buf, hash("slot")) } } })
	return buf, n
end

-- Is a block in the game camera's picture? view: { cx, cy, hw (half as wide as the
-- picture), A (how much of a step up the pitch is drawn up the screen), H (half as high
-- as the picture, in those) }; nil for the free camera, which sees them all.
local SPARE = 0.5
local function in_view(view, c)
	if not view then
		return true
	end
	if c.x1 < view.cx - view.hw - SPARE or c.x0 > view.cx + view.hw + SPARE then
		return false
	end
	-- (up the screen: the far end, -y, is up, and a height is drawn up it)
	local low = (view.cy - c.y1) * view.A
	local high = (view.cy - c.y0) * view.A + c.top * HEIGHT_K
	return high > -view.H - SPARE and low < view.H + SPARE
end

-- the stadium's colours and light on one of its meshes
local function paint(url)
	local L = data.look.light
	local len = math.sqrt(L[1] * L[1] + L[2] * L[2] + L[3] * L[3])
	-- (the light as the footballer's, doll/puppet.lua; its shade begins higher: render/stadium.fp)
	go.set(url, "light", vmath.vector4(L[1] / len, L[2] / len, L[3] / len, 0.4))
	local sh = data.look.shade
	go.set(url, "shade", vmath.vector4(sh[1], sh[2], sh[3], 1))
	local kit = { home = KITS[1].shirt, home2 = KITS[1].shorts, away = KITS[2].shirt, away2 = KITS[2].shorts }
	for i, name in ipairs(stadium.SLOTS) do
		local c = kit[name] or stadium.COLOURS[name]
		go.set(url, "colours", vmath.vector4(c[1], c[2], c[3], 1), { index = i })
	end
end

local function shown(self, url, on)
	local s = self.stadium_shown
	if s[url] ~= on then
		s[url] = on
		msg.post(url, on and "enable" or "disable")
	end
end

-- The fans, made between frames: every block as the match's camera sees them, the one
-- it most wants first each time; then the rest of each
local function make_fans(self, g, k, ground)
	local st, ready = self.stadium_at, self.stadium_ready
	local c = self.stadium_cost
	for _ = 1, #st.chunks do
		local view, best, far = self.stadium_view, nil, math.huge
		local vx, vy = view and view.cx or 0, view and view.cy or 0
		for i, b in ipairs(st.chunks) do
			if not ready[i] then
				local d = ((b.x0 + b.x1) / 2 - vx) ^ 2 + ((b.y0 + b.y1) / 2 - vy) ^ 2
				if in_view(view, b) then
					d = d - 1e9 -- (one in the picture before any other)
				end
				if d < far then
					best, far = i, d
				end
			end
		end
		local buf, n = block(g, k, best, "seen", ground)
		resource.set_buffer(go.get(CROWD[best], "vertices"), buf)
		ready[best] = true
		c.seen = c.seen + n
		if rush then
			coroutine.yield()
		end
	end
	c.seen_frames = c.frames
	-- for the free camera: the rest of each fan; at the near end, the fans of the ground as
	-- it is, whole; and that ground's frame
	for i = 1, #st.chunks do
		local other = st.two and st.chunks[i].near
		local buf, n = block(g, k, i, other and "whole" or "unseen", ground, other and "free" or nil)
		self.stadium_more_bufs[i] = buf
		c.unseen = c.unseen + n
		if rush then
			coroutine.yield()
		end
	end
	if st.two then
		self.stadium_free = stadium.build(g, k, { ground = ground, view = "free", frame = true, blocks = {}, pause = pause }).frame
	end
	print(("STADIUM fans: %d corners in play over %d frames, and %d more for replays by %d frames; at most %.1f ms in a frame"):format(
		c.seen, c.seen_frames, c.unseen, c.frames, c.most * 1000))
end

-- THE WORLD BEYOND THE STADIUM (world/world.lua: the place round the ground, a ladder of
-- pictures from its streets to the planet, render/world.* on the ground past the stands).
-- WORLD under MENU (self.world_on, main/main.script) has it on or off; off, everything is as
-- it was before there was one. On, and its place in: the match camera's zoom goes on out to
-- the globe (world/zoom.lua, and the camera in M.update). The owner, after trying it (12 Dec
-- 2026): "can we not just keep the stadium in its normal 3d view and just have the rest be
-- 2d around it?" So the camera never tips: only its aim glides to the pitch's middle; the 3D
-- stadium, its fans, goals and grass are drawn until the ground is under zoom.STADIUM_PX
-- pixels across; and the map is laid round it true-shaped on the screen (zoom.lua, THE MAP'S
-- STRETCH). Men and the ball are not drawn under a pixel (zoom.leave). The
-- moving things in it (world/life.lua, drawn by world/life_draw.lua) are given their frame
-- right after the world's, and only once it is drawn and the streets or the town show: in
-- play they cost nothing. What they cost is in the world's own figure (COST, play/perf.lua).
local MAN_M = 2.69 -- a man's height in the match's metres (play/stadium.lua): the fans are as big

local function world_on(self, S)
	if self.world_on == false or not self.stadium_at then
		world.stop()
		life_draw.stop()
		return
	end
	local _, half_w = match.pitch(S)
	world.start({ st = self.stadium_at, half_w = half_w, man = MAN_M * S.k, ball = 2 * match.BALL * S.k, kits = { home = KITS[1], away = KITS[2] } })
end

local function stadium_on(self, S)
	local g = S.st.geom
	local _, ground = grounds.at(M.ground)
	local key = ("%s %.4f %.4f %.4f"):format(ground, g.wall_x, g.wall_y, S.k)
	if self.stadium_key ~= key then
		local began = now()
		local st = stadium.build(g, S.k, { ground = ground, frame = true, blocks = {} })
		fill(STADIUM.frame, st.frame)
		print(("STADIUM %s: %d corners, made in %.0f ms"):format(ground, st.frame.n, (now() - began) * 1000))
		-- (no block of the last ground's fans is left on)
		for i = 1, stadium.CHUNKS do
			shown(self, CROWD[i], false)
			shown(self, MORE[i], false)
		end
		self.stadium_key, self.stadium_at = key, { grass = st.grass, stands = st.stands, outer = st.outer, chunks = st.chunks, two = st.two }
		self.stadium_ready, self.stadium_more_bufs, self.stadium_more_sent = {}, {}, {}
		self.stadium_free, self.stadium_free_sent = nil, false
		self.stadium_cost = { frames = 0, most = 0, seen = 0, unseen = 0 }
		self.stadium_view = nil
		local k = S.k
		self.stadium_job = coroutine.create(function()
			make_fans(self, g, k, ground)
		end)
	end
	local st = self.stadium_at
	paint(STADIUM.frame)
	paint(FREE.frame)
	for i = 1, stadium.CHUNKS do
		paint(CROWD[i])
		paint(MORE[i])
	end
	go.set(STADIUM.shadow, "thrown", vmath.vector4(puppet.CAST[1], puppet.CAST[2], 0, 0))
	go.set(FREE.shadow, "thrown", vmath.vector4(puppet.CAST[1], puppet.CAST[2], 0, 0))
	-- (the game's frame until a free camera is on: stadium_blocks)
	for _, url in pairs(STADIUM) do
		shown(self, url, true)
	end
	for _, url in pairs(FREE) do
		shown(self, url, false)
	end
	go.set(GROUND, "stadium", vmath.vector4(st.grass[1], st.grass[2], st.stands[1], st.stands[2]))
	msg.post("@render:", "backdrop", { outside = true }) -- (past the grass's model it is the ground beyond the stands, not green)
	world_on(self, S)
end

-- (the fans' making taken on: for BUDGET, or with `until_` given, until that is true)
local function make_more(self, until_)
	local co = self.stadium_job
	if not co or coroutine.status(co) == "dead" then
		return
	end
	local c = self.stadium_cost
	rush = until_ ~= nil
	slice_from = now()
	-- (rushed, it stops after each block, to see if it is done)
	while coroutine.status(co) ~= "dead" and not (until_ and until_()) do
		local ok, err = coroutine.resume(co)
		if not ok then
			print("STADIUM: " .. tostring(err))
			self.stadium_job = nil
			break
		end
		if not until_ then
			break
		end
	end
	rush = false
	c.most = math.max(c.most, now() - slice_from)
end

-- Each frame of a match, before it is played: the fans made a little further
local function stadium_frame(self)
	if self.stadium_cost then
		self.stadium_cost.frames = self.stadium_cost.frames + 1
	end
	make_more(self)
end

-- ... and once the camera is set, which blocks are drawn (view: as in_view's; seen:
-- world/world.lua's, whether the fans and the stadium are big enough to be drawn at all)
local function stadium_blocks(self, view, seen)
	local st = self.stadium_at
	if not st then
		return
	end
	self.stadium_view = view
	local ready = self.stadium_ready
	-- (a block in the picture that is not made yet is made now; for the free camera, all of
	-- them and the rest of every fan)
	make_more(self, function()
		if not view then
			return false
		end
		for i, c in ipairs(st.chunks) do
			if not ready[i] and in_view(view, c) then
				return false
			end
		end
		return true
	end)
	local whole = not view and self.stadium_job and coroutine.status(self.stadium_job) == "dead"
	-- (the free camera's ground, where it is another: its frame for the game's, and at the
	-- near end its fans for the game's)
	local other = whole == true and st.two and self.stadium_free ~= nil
	if other and not self.stadium_free_sent then
		fill(FREE.frame, self.stadium_free)
		self.stadium_free, self.stadium_free_sent = false, true
	end
	local up, fans = seen.stadium, seen.stadium and seen.fans
	for _, url in pairs(STADIUM) do
		shown(self, url, up and not other)
	end
	for _, url in pairs(FREE) do
		shown(self, url, up and other)
	end
	for i, c in ipairs(st.chunks) do
		if whole and not self.stadium_more_sent[i] then
			resource.set_buffer(go.get(MORE[i], "vertices"), self.stadium_more_bufs[i])
			self.stadium_more_bufs[i], self.stadium_more_sent[i] = nil, true
		end
		shown(self, CROWD[i], fans and ready[i] == true and in_view(view, c) and not (other and c.near))
		shown(self, MORE[i], fans and whole == true)
	end
end

local function stadium_off(self)
	for _, url in pairs(STADIUM) do
		msg.post(url, "disable")
	end
	for _, url in pairs(FREE) do
		msg.post(url, "disable")
	end
	if self then
		self.stadium_shown = {}
		for i = 1, stadium.CHUNKS do
			shown(self, CROWD[i], false)
			shown(self, MORE[i], false)
		end
	end
	go.set(GROUND, "stadium", vmath.vector4(0, 0, 0, 0))
	msg.post("@render:", "backdrop", { outside = false })
	world.stop()
	life_draw.stop()
	if self then
		self.world_left = nil
	end
end

-- the grass's lines (render/ground.fp): a pitch's, as four of four numbers each
local function lines(a, b, c, d)
	go.set(GROUND, "pitch_a", vmath.vector4(a[1], a[2], a[3], 1))
	go.set(GROUND, "pitch_b", vmath.vector4(b[1], b[2], b[3], b[4]))
	go.set(GROUND, "pitch_c", vmath.vector4(c[1], c[2], c[3], c[4]))
	go.set(GROUND, "pitch_d", vmath.vector4(d[1], d[2], d[3], 0))
end

-- kicking's pitch (football-game's own size), which the grass has when no match is on
local function kicking_lines()
	local P, k = kick.game.pitch, kick.scale()
	lines({ P.length / 2 * k, P.width / 2 * k, P.line_width / 2 * k },
		{ P.penalty_area_depth * k, P.penalty_area_width / 2 * k, P.goal_area_depth * k, P.goal_area_width / 2 * k },
		{ P.penalty_spot * k, P.penalty_arc_radius * k, P.centre_circle_radius * k, P.oval_along },
		{ P.goal_width / 2 * k, P.goal_depth * k, P.corner_arc_radius * k })
end

--- Before anything is seen: no goals yet, and kicking's pitch on the grass
function M.init(self)
	goals(self, false)
	stadium_off(self)
	kicking_lines()
end

--- How far out the game's view may be drawn back in a match (a share of how it opens): with
-- the world on and its place in, as far as the globe on the screen (world/zoom.lua); in a
-- replay, no further than it could before there was a world (or than it is)
function M.zoom_out(self)
	local today = ZOOM_OUT_M / kick.game.view.landscape_span_m
	local L = self and self.world_L
	if not (L and self.match and world.active()) then
		return today
	end
	if M.replaying(self) then
		return math.max(today, self.game_zoom or 1)
	end
	return L.z_most
end

--- What a zoom's factor (a pinch's, the wheel's, a ZOOM button's) is raised to at game
-- zoom z: world/zoom.lua's gain, 1 in play and with no world
function M.zoom_gain(self, z)
	local L = self.world_L
	if not (L and L.z_l1 and self.match and world.active()) then
		return 1
	end
	return zoom.gain(L, z)
end

--- The game zoom at which the whole ground fills the screen (with no world, never)
function M.ground_zoom(self)
	local L = self.world_L
	if not (L and self.match and world.active()) then
		return math.huge
	end
	return L.z_ground
end

--- Is the picture zoomed out past the whole ground, with the world drawn round it?
function M.beyond(self)
	return self.match ~= nil and self.game == true and not M.replaying(self) and (self.game_zoom or 1) > M.ground_zoom(self)
end

--- WORLD under MENU: the world on or off, now
function M.world_to(self, on)
	self.world_on = on
	if self.match then
		world_on(self, self.match)
	end
end

--- The caption: what is on the screen, and whether OpenStreetMap is to be credited; only
-- while the picture is past the ground (nil otherwise)
function M.world_caption(self)
	if not M.beyond(self) then
		return nil, false
	end
	return world.caption()
end

--- THE WAY HOME (world/home.lua: the football over the ground, and the press on it or on the
-- stadium): where the pitch's middle is on the screen and how big the stadium is there, in
-- window pixels, and whether the picture is past the streets; nil in the ground and before
-- the camera's aim has come to the pitch's middle (which is then the window's).
function M.world_home(self)
	local L, g = self.world_L, self.world_g
	if not (L and L.z_l1 and g and M.beyond(self) and world.life().drawn) or zoom.glide(L, self.game_zoom or 1) < 1 then
		return nil
	end
	local Wd, H = window.get_size()
	local z = (self.game_zoom or 1) * g.k
	local m = H > Wd and g.span_p * z / math.max(Wd, 1) or g.span_l * z / math.max(H, 1) -- (metres a window pixel, across)
	return Wd / 2, H / 2, 2 * g.ox / m, 2 * g.oy / m * L.k, world.far()
end

--- What the world is doing, for the smoke run and play/perf.lua: whether it is on with its
-- place in, whether it is drawn this frame, the levels held, its Lua seconds last frame
function M.world_state()
	return world.active(), world.life().drawn, world.held(), world.ms
end

--- The moving things (world/life_draw.lua), for the smoke run: drawn or not, how many drawn,
-- how many there are, and their Lua ms the last frame
function M.life_state()
	local on, shown, n = life_draw.state()
	return on, shown, n, life_draw.ms * 1000
end

--- ... and the free camera (a replay's too), as the viewer's span: as far as the game's view
function M.free_out()
	return ZOOM_OUT_M * kick.scale() / FREE_SPAN
end

--- Begin a match: opts as play/match.lua's new (seed, human, ratings, ...)
function M.start(self, opts)
	local S = match.new(opts)
	if opts.net then -- (for pictures: a net as if the match had this dent in it, play/net.lua's pretend)
		require("play.net").pretend(S, opts.net)
	end
	-- (as many footballers as it has men, made once and kept: 22, or the kick-about's 2)
	local D = self.match_dolls or {}
	self.match_dolls = D
	for i = #D + 1, #S.men do
		local id = factory.create("#dolls")
		D[i] = puppet.new(msg.url(nil, id, "model"), msg.url(nil, id, "shadow"))
		D[i].on = true
	end
	for i, c in ipairs(D) do
		show(c, i <= #S.men)
		if i <= #S.men then
			local side, keeper = match.side(S, i)
			puppet.colours(c, keeper and KEEPERS[side] or KITS[side])
		end
	end
	puppet.ball_size(self.ball, S.size)
	-- (the viewer's own footballer is not in it)
	self.puppet.on = self.puppet.on ~= false
	show(self.puppet, false)
	goals(self, true)
	stadium_on(self, S)
	self.world_left = true -- (the stadium, its goals and its grass are up)
	lines(match.lines(S)) -- (the match's pitch on the grass)
	self.match, self.match_part = S, 1
	self.match_cost = { tick = 0, pose = 0, frames = 0, drawn = 0, from = now() }
	self.cx, self.cy, self.cross_wide = nil, nil, nil
end

--- The match at another ground (M.ground: GROUND under MENU): the stadium changed now if a
-- match is on (stadium_on builds it again when the ground's name is not the one it was
-- built for, and leaves none of the last one's fans on), and otherwise the next match's
function M.ground_to(self, name)
	M.ground = name
	if self.match then
		stadium_on(self, self.match)
	end
end

--- Is a replay being shown?
function M.replaying(self)
	return self.match ~= nil and self.replay ~= nil and replay.on(self.match)
end

--- Show a replay: the latest goal (goal = true) or the last `seconds`. shown = true for one
-- shown by itself, which goes back to the match when it has run. False if there is
-- nothing to show.
function M.replay_begin(self, seconds, goal, shown)
	local S = self.match
	if not S or replay.on(S) then
		return false
	end
	local ok
	if goal then
		ok = replay.begin_goal(S)
	else
		ok = replay.begin(S, seconds * match.SPEED) -- (the viewer's seconds: the match is played faster than its own)
	end
	if not ok then
		return false
	end
	self.replay = { paused = false, speed = 3, shown = shown == true }
	self.match_part = 1
	return true
end

--- Back to the match as it was
function M.replay_end(self)
	if self.match then
		replay.finish(self.match)
	end
	self.replay = nil
	self.match_part = 1
end

--- The replay being shown as a NOTE (play/replay.lua: it can be opened again elsewhere, at
-- this tick): its text, and a few plain facts about it for whoever reads the note
function M.replay_note(self)
	local S = self.match
	local note = M.replaying(self) and replay.note(S)
	if not note then
		return nil
	end
	local at, first, last, goal = replay.where(S)
	local b = S.st.ball
	local facts = {
		mode = S.about and "CONTROL HIM" or "11 v 11",
		["at tick"] = tostring(at),
		["at"] = ("%.1f s before the replay's end"):format((last - at) / match.ticks / match.SPEED),
		["replay ticks"] = ("%d to %d"):format(first, last),
		["score"] = (match.label(S):gsub("%s+", " ")),
		["ball"] = ("%.1f, %.1f, %.1f m (along, across, up)"):format(b.x, b.y, b.z),
	}
	if goal then
		facts["goal at tick"] = tostring(goal)
	end
	return replay.text(note), facts
end

--- Open a note (as play/replay.lua reads it) in the match that is on, which must have
-- been begun as the note's was: its replay, stopped at the tick the note was made on.
-- True and whether the match there is exactly the note's, or false and why.
function M.replay_open(self, note)
	local ok, same = replay.open(self.match, note)
	if ok then
		self.replay = { paused = true, speed = 3, shown = false }
		self.match_part = 1
	end
	return ok, same
end

--- One of a replay's buttons: "play" (run it, or stop it where it is; from its start
-- again if it has run), "start", "back" and "fwd" (a tick, and it stops there), "speed"
-- (the next of SPEEDS)
function M.replay_cmd(self, id)
	local S, rp = self.match, self.replay
	if not (rp and S and replay.on(S)) then
		return
	end
	rp.shown = false -- (it is the viewer's now: it stays until LIVE)
	local at, first, last = replay.where(S)
	if id == "play" then
		rp.paused = not rp.paused
		if not rp.paused and at >= last then
			replay.seek(S, first)
		end
	elseif id == "start" then
		replay.seek(S, first)
	elseif id == "back" then
		rp.paused = true
		replay.back(S)
	elseif id == "fwd" then
		rp.paused = true
		replay.forward(S)
	elseif id == "speed" then
		rp.speed = rp.speed % #M.SPEEDS + 1
	end
	self.match_part = 1 -- (drawn at the tick itself)
end

--- Run it on n ticks with nobody at the pad (a picture of a moment of it)
function M.skip(self, n)
	for _ = 1, n do
		match.tick(self.match, self.match_demo and match.demo(self.match) or nil)
	end
end

--- Back to the viewer
function M.stop(self)
	for _, c in ipairs(self.match_dolls or {}) do
		show(c, false)
	end
	show(self.puppet, true)
	goals(self, false)
	stadium_off(self)
	go.set(GROUND, "marker", vmath.vector4(0, 0, 0, 0))
	go.set(GROUND, "zones", vmath.vector4(0, 0, 0, 0))
	go.set(GROUND, "funnel", vmath.vector4(0, 0, 0, 0))
	puppet.ball_size(self.ball, 1)
	kicking_lines()
	self.match, self.replay = nil, nil
end

--- What the name bar says: the score and the clock, or what a frame of it costs
function M.label(self)
	local c = self.match_cost
	if M.replaying(self) then
		local at, _, last = replay.where(self.match)
		return ("REPLAY  %.1f s"):format((at - last) / match.ticks / match.SPEED)
	end
	if self.cost and c.fps then
		if world.active() then -- (and the world's own, with it on)
			return ("%.0f: %.1f + %.1f + %.2f ms  %.0f"):format(c.men, c.tick_ms, c.pose_ms, c.world_ms or 0, c.fps)
		end
		return ("%.0f: %.1f + %.1f ms  %.0f"):format(c.men, c.tick_ms, c.pose_ms, c.fps)
	end
	return match.label(self.match)
end

--- A line for the smoke run's log: how far it got and what a frame cost
function M.report(self)
	local S, c = self.match, self.match_cost
	return ((S.about and "ABOUT" or "MATCH") .. " men=%d ticks=%d goals=%d score=%s drawn=%.1f tick_ms=%.2f posing_ms=%.2f frames_a_second=%.0f"):format(#S.men, S.st.tick, S.goals,
		(match.label(S):gsub("%s+", " ")), c.men or 0, c.tick_ms or 0, c.pose_ms or 0, c.fps or 0)
end

--- One frame. tools: main.script's own { view_matrix, pad }
function M.update(self, dt, tools)
	local S = self.match
	stadium_frame(self)
	local began = now()
	local took = 0 -- (the match's own seconds this frame shows: the ball's panels are smeared over the turn it makes in them)
	if M.replaying(self) then
		-- a replay: the tape's ticks, as many as the frame's time holds at its speed
		local rp = self.replay
		if not rp.paused and not self.fixed_t then
			local speed = M.SPEEDS[rp.speed]
			if rp.shown then
				local at, _, _, goal = replay.where(S)
				speed = (goal and at >= goal - GOAL_SLOW_TICKS) and GOAL_SLOW or 1
			end
			self.match_part = self.match_part + dt * match.ticks * match.SPEED * speed
			took = math.min(dt, 1 / 30) * match.SPEED * speed
			local n = 0
			while self.match_part > 1 and n < 8 do
				if not replay.forward(S) then
					-- (it has run: one shown by itself goes back to the match, the viewer's stops there)
					if rp.shown then
						local was = rp.smoke
						M.replay_end(self)
						if was then
							print(("GOAL REPLAY ran, live_again=%s"):format(tostring(S.st.tick == was.tick and S.goals == was.goals)))
						end
					else
						rp.paused = true
					end
					self.match_part = 1
					break
				end
				self.match_part, n = self.match_part - 1, n + 1
			end
			self.match_part = math.min(self.match_part, 1)
		end
	elseif not self.fixed_t and not self.paused then -- (II, beside MENU: it stops where it is)
		-- (the smoke run gets on with it: six ticks a frame)
		self.match_part = self.match_part + ((self.smoke or 0) > 0 and 6 or dt * match.ticks * match.SPEED)
		took = math.min(dt, 1 / 30) * match.SPEED
		local n = 0
		while self.match_part > 1 and n < 8 do
			local pad = S.human and tools.pad(self) or nil
			if pad then
				pad.through = self.pad.through == true or self.pad.gthrough == true -- (THRU, the C key, or a controller's B or X)
			end
			if self.match_demo then -- (for pictures: the pad plays by itself)
				pad = match.demo(S)
			end
			match.tick(S, pad)
			self.match_part, n = self.match_part - 1, n + 1
		end
		self.match_part = math.min(self.match_part, 1) -- (a long frame is not caught up on)
		-- (GOAL REPLAYS: a goal is shown again, by itself, just before the ball is set down)
		-- (not in a smoke run, which gets on with it; but one that has him shoot checks this too)
		if self.goal_replays and ((self.smoke or 0) == 0 or self.shot) and replay.due(S, match.goal_wait(S)) then
			local goals, tick = S.goals, S.st.tick
			if M.replay_begin(self, nil, true, true) and (self.smoke or 0) > 0 then
				self.replay.smoke = { goals = goals, tick = tick, hash = nil }
				print(("GOAL REPLAY began at tick %d, from tick %d"):format(tick, S.st.tick))
			end
		end
	end
	local ticked = now()
	local u, game = self.match_part, self.game
	local bx, by, bz, bq = match.ball(S, u) -- (where the match has it, and S.size makes it the match's size)
	if self.fixed_t then
		took = match.SPEED / 60 -- (a picture of a moment: as a frame of play has it)
	end
	took = took * puppet.SHUTTER
	local sx, sy, sz = match.ball_turning(S) -- (the match's own: play/match.lua)
	sx, sy, sz = sx * took, sy * took, sz * took

	-- the camera, after the ball: a little ahead of where it is going, and never off the pitch
	local vx, vy = match.ball_pace(S)
	local ax, ay = vx * LOOK_AHEAD_S, vy * LOOK_AHEAD_S
	local far, most = math.sqrt(ax * ax + ay * ay), LOOK_AHEAD_M * S.k
	if far > most then
		ax, ay = ax * most / far, ay * most / far
	end
	local L, W = match.pitch(S)
	local wx, wy = math.max(-W, math.min(W, bx + ax)), math.max(-L, math.min(L, by + ay))
	local both = match.crosses(S) and game -- (the kick-about's crosses: him and the ball, see CROSS_SPARE_M)
	local hx, hy
	if both then
		hx, hy = match.place(S, 1, u)
		wx, wy = (hx + bx) / 2, (hy + by) / 2
	end
	if self.look_at then -- (for pictures: a place of the match's, as shares of its half width and half length)
		wx, wy = self.look_at[1] * W, self.look_at[2] * L
	elseif self.match_end == 1 then -- (for pictures: the far end's penalty area, not the ball)
		local _, area = match.lines(S)
		wx, wy = 0, -(L - area[1] * 0.75)
	elseif self.match_end then -- (and a goal, the far one, 2, or the near one, 3: END_M in front of its line)
		wx, wy = 0, (self.match_end == 3 and 1 or -1) * (L - END_M * S.k)
	end
	local k = 1 - math.exp(-FOLLOW_RATE * dt)
	if self.fixed_t or not self.cx or (not both and (wx - self.cx) ^ 2 + (wy - self.cy) ^ 2 > (SNAP_M * S.k) ^ 2) then
		k = 1
	end
	self.cx = (self.cx or wx) + (wx - (self.cx or wx)) * k
	self.cy = (self.cy or wy) + (wy - (self.cy or wy)) * k
	-- (the game's view is football-game's own nearness: so much of the pitch up a window on
	-- its side, so much across an upright one; and what of the pitch that shows is known)
	-- VIEW: ONE CAMERA (self.one_camera, what the match starts in): the grass, the men and
	-- the ball all as one camera sees them, the camera the men are drawn from. Everything
	-- is drawn where the match has it, the ball too. The grass is 0.66 as long up the
	-- screen as across it.
	-- VIEW: MAP is football-game's: the grass flat, as long up the screen as across, and
	-- each man in his own picture on it (play/gameview.lua). There a ball within a man's
	-- reach is not drawn where the match has it but where he is drawn to have it, up to
	-- half a metre up or down the screen, and it shifts as he goes round it.
	local one = game and self.one_camera
	local half_w, half_h
	local Wd, H = window.get_size()
	-- (THE WORLD's ladder of zoom for this window, ground and view: world/zoom.lua)
	local g = self.world_g or {}
	self.world_g = g
	local v = kick.game.view
	local st = self.stadium_at
	g.k, g.span_l, g.span_p, g.today = S.k, v.landscape_span_m, v.portrait_span_m, ZOOM_OUT_M / v.landscape_span_m
	g.one = self.one_camera == true
	g.pitch0, g.stretch0 = g.one and gameview.figure or gameview.pitch, g.one and 1 or gameview.stretch
	g.ox, g.oy = st and st.outer[1] or W, st and st.outer[2] or L
	local ladder = world.ladder(Wd, H, g)
	self.world_L = ladder
	local ax, ay = self.cx, self.cy -- (where the camera is aimed: in the glide, on the way to the pitch's middle)
	local view, span, across, stretch
	if game then
		local z = (self.game_zoom or 1) * S.k
		-- (with crosses: drawn back as far as holds him and the ball)
		local wide = 1
		if both then
			local deep = self.one_camera and gameview.depth or 1
			local h0 = (H > Wd and v.portrait_span_m * z / 2 * H / math.max(Wd, 1) or v.landscape_span_m * z / 2) / deep
			local w0 = H > Wd and v.portrait_span_m * z / 2 or v.landscape_span_m * z / 2 * Wd / math.max(H, 1)
			local spare = CROSS_SPARE_M * S.k
			-- (a ball in the air is drawn up the picture by its height)
			wide = math.max(1, (math.abs(hx - bx) / 2 + spare) / w0, (math.abs(hy - by) / 2 + bz / deep + spare) / h0)
			wide = math.min(wide, math.max(1, CROSS_MOST_M / v.landscape_span_m / (self.game_zoom or 1)))
		end
		local was = self.cross_wide or wide
		local rate = self.fixed_t and 1 or 1 - math.exp(-(wide > was and CROSS_OUT or CROSS_IN) * dt)
		self.cross_wide = was + (wide - was) * rate
		z = z * self.cross_wide
		-- THE GLIDE (world/zoom.lua): with the world on, from the whole ground out to L1 the
		-- camera's aim goes from the ball to the pitch's middle. It never tips: the owner,
		-- "keep the stadium in its normal 3d view and just have the rest be 2d around it"
		local t = world.active() and zoom.glide(ladder, (self.game_zoom or 1) * self.cross_wide) or 0
		if t > 0 then
			ax, ay = self.cx * (1 - t), self.cy * (1 - t)
		end
		view = tools.view_matrix(self.yaw, one and -gameview.figure or self.pitch, 0, 0, ax, ay, 0)
		stretch = one and 1 or gameview.stretch
		local deep = one and gameview.depth or 1
		if H > Wd then
			half_w = v.portrait_span_m * z / 2
			half_h = half_w * H / math.max(Wd, 1) / deep
			span, across = 1, v.portrait_span_m * z
			msg.post("@render:", "camera", { view = view, span = span, across = across, stretch = stretch })
		else
			half_h = v.landscape_span_m * z / 2 / deep
			half_w = half_h * deep * Wd / math.max(H, 1)
			span = v.landscape_span_m * z
			msg.post("@render:", "camera", { view = view, span = span, stretch = stretch })
		end
		self.view_deep = deep
	else
		view, span = tools.view_matrix(self.yaw, self.pitch, self.pan_x, self.pan_y, self.cx, self.cy, 0), self.span * FREE_SPAN
		msg.post("@render:", "camera", { view = view, span = span })
	end
	-- the world, now the camera is set, and what it says is too small to draw
	-- (the map's stretch: the game's view's, in a replay's free cameras too, so that the map
	-- does not move as one starts)
	world.frame(view, span, across, stretch, Wd, H, ladder.k)
	-- THE MOVING THINGS (world/life.lua, world/life_draw.lua), after the world's own, given
	-- world.life(): the place, its life.json, the ground in the picture, how much L1 to L3
	-- show, a clock and the kits. Nothing is done in play, where the world is not drawn.
	life_draw.frame(world.life())
	local wseen = world.seen()
	local deep = self.view_deep or 1
	stadium_blocks(self, game and { cx = ax, cy = ay, hw = half_w, A = deep, H = half_h * deep } or nil, wseen)
	-- (what the world says is too small: the goals and the grass go with the stadium)
	local up = wseen.stadium
	if self.world_left ~= up then
		self.world_left = up
		if up then
			goals(self, true)
		else
			puppet.ball_at(self.goal_frame)
			msg.post(NET, "disable")
		end
		msg.post(GROUND, up and "enable" or "disable")
	end

	-- Every man where the match has him; in the game's view, as its camera sees him
	-- (play/gameview.lua). A man out of the picture is not posed and not drawn: in the
	-- game's view, as near as it opens, that is most of them.
	local drawn = 0
	for i = 1, #S.men do
		local c = self.match_dolls[i]
		local x, y = match.place(S, i, u)
		local seen = not half_w or (math.abs(x - ax) < half_w + OFF_M and math.abs(y - ay) < half_h + OFF_M)
		seen = seen and not match.stood_down(S, i) -- (KEEPER: OFF: the match's ball goes through him)
		seen = seen and wseen.men -- (THE WORLD: smaller than a pixel, far out)
		show(c, seen)
		if seen then
			drawn = drawn + 1
			puppet.pose(c, match.pose(S, i, u), false)
			puppet.thrown(c, LAID + (1 - LAID) * match.upright(S, i, u))
			if game and not one then
				puppet.shape(c, x, y, 0, gameview.depth, gameview.tall, gameview.tilt)
			else
				puppet.shape(c)
			end
		end
	end
	-- the ball: where the match has it; on the map, in the picture of the man who has it (or
	-- the nearest, while it is within his reach); none, far out in the world, under a pixel
	if not wseen.ball then
		puppet.ball_at(self.ball)
	elseif game and not one then
		local x, y, z = bx, by, bz
		local who = match.nearest(S, gameview.far)
		if who then
			local hx, hy = match.place(S, who, u)
			x, y, z = gameview.ball(bx, by, bz, hx, hy)
		end
		puppet.shape(self.ball, x, y, z, gameview.depth, gameview.tall, gameview.tilt)
		puppet.ball_at(self.ball, x, y, z, bq, sx, sy, sz)
	else
		puppet.shape(self.ball)
		puppet.ball_at(self.ball, bx, by, bz, bq, sx, sy, sz)
	end
	nets(S, u)
	-- the ring under the man the pad drives
	local mine = match.driven(S)
	if mine then
		local x, y = match.place(S, mine, u)
		go.set(GROUND, "marker", vmath.vector4(x, y, RING_M * S.k, (RING_M + RING_REACH_M) * S.k))
	else
		go.set(GROUND, "marker", vmath.vector4(0, 0, 0, 0))
	end
	-- (for testing, ZONES under MENU: two rings round your man. White: how near a loose ball
	-- he goes to by himself; blue: how near he is run at it while the stick is pushed. The
	-- match's dribble.gather_radius and steer_radius, match/sim/dribble.lua HE IS RUN ONTO IT)
	local who = mine or (S.about and 1)
	if self.zones and who then
		local x, y = match.place(S, who, u)
		local dc = S.st.cfg.dribble
		local far = (dc.steer_radius or 0) > dc.gather_radius and dc.steer_radius or 0
		go.set(GROUND, "zones", vmath.vector4(x, y, dc.gather_radius * S.k, far * S.k))
	else
		go.set(GROUND, "zones", vmath.vector4(0, 0, 0, 0))
	end
	-- (for testing, FUNNEL under MENU: the funnel your man's tap looks for a man in, as wide
	-- as his passing says, and a ring round the man it would go to now. The match's own:
	-- match/sim/funnel.lua HIS AIM, asked through match.funnel. From the ball when it is his.)
	local owned, ux, uy, half, reach, to
	if self.funnel and mine then
		owned, ux, uy, half, reach, to = match.funnel(S)
	end
	if ux then
		local x, y = match.place(S, mine, u)
		if owned then
			x, y = bx, by
		end
		local tx, ty = 1e6, 1e6
		if to then
			tx, ty = match.place(S, to, u)
		end
		-- (and an orange ring, outside the blue, round the man THRU would go to: looked for a
		-- few times a second and not every frame, as it is the strike's own search)
		if self.frame - (self.thru_at or -100) >= 10 then
			self.thru_at, self.thru_id = self.frame, match.thru_man(S)
		end
		local hx, hy = 1e6, 1e6
		if self.thru_id and owned then
			hx, hy = match.place(S, self.thru_id, u)
		end
		go.set(GROUND, "funnel", vmath.vector4(x, y, reach, math.cos(math.rad(half))))
		go.set(GROUND, "funnel_to", vmath.vector4(ux, uy, tx, ty))
		go.set(GROUND, "funnel_thru", vmath.vector4(hx, hy, 0, 0))
	else
		go.set(GROUND, "funnel", vmath.vector4(0, 0, 0, 0))
	end
	local posed = now()

	-- what that cost, twice a second
	local c = self.match_cost
	c.tick, c.pose, c.frames, c.drawn = c.tick + ticked - began, c.pose + posed - ticked, c.frames + 1, c.drawn + drawn
	-- (the world's own work: its frame and its moving things')
	local world_s = world.ms + life_draw.ms
	c.world = (c.world or 0) + world_s
	c.tick_1, c.pose_1, c.drawn_1, c.world_1 = ticked - began, posed - ticked, drawn, world_s -- (this frame's: play/perf.lua's)
	if posed - c.from >= 0.5 then
		c.tick_ms, c.pose_ms, c.fps, c.men = c.tick / c.frames * 1000, c.pose / c.frames * 1000, c.frames / (posed - c.from), c.drawn / c.frames
		c.world_ms = c.world / c.frames * 1000
		c.tick, c.pose, c.frames, c.drawn, c.from, c.world = 0, 0, 0, 0, posed, 0
	end
end

return M
