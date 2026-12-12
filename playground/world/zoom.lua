-- THE WORLD'S ZOOM: every rule about how far out the match is seen once there is a world
-- beyond the stadium (world/world.lua draws it, render/world.* paints it). Pure Lua, no
-- engine: test/world_spec.lua runs it through the whole range of zoom, and the render script
-- uses its two sums of the camera (frustum, ground_rect) so that both sides agree.
--
-- A PLACE (playground/world/places/NAME/place.json, made by tools/world/) is a ladder of
-- LEVELS: square pictures 2048 pixels across, all centred on the pitch, each four times as
-- far across as the one before (L1 the streets, 1.2 km; L8 the planet, 20,000 km). Its sizes
-- are real metres on the pitch's axes (u across, to the right of the picture; v along, to
-- its top, the far end); they become this world's by the pitch's width (place).
--
-- What is drawn, and the owner's words for it (12 Dec 2026):
--   - "to the planet": the limit of zoom is the globe (12,742 km) on the screen's short
--     side with a little to spare (GLOBE_SPARE). With no world, the limit is today's.
--   - "the camera straightens to look straight down as it zooms out": from the whole ground
--     filling the screen out to L1 filling it, the match camera's angle glides to straight
--     down, its stretch to 1 and its aim from the ball to the middle of the pitch (glide,
--     camera). Past that it only zooms. A replay's free cameras are not glided.
--   - "about half as chunky as the reference: 1 to 3 screen pixels": two levels are read
--     for a pixel, the one that covers the screen and the finer one inside it, which shows
--     whole while its pixels are a screen pixel or more (FULL) and fades out by GONE of one,
--     so nothing shimmers (view). Where a level has nothing (0), and beyond the last: space.
--   - "men, ball and fans are not drawn once smaller than a pixel; from the town level out
--     the 3D stadium gives way to a small flat picture" (leave): the match plays on.
-- Levels are fetched as the zoom comes near them and dropped as it leaves (plan); while one
-- has not arrived, the nearest held one is drawn in its place (slots).
local M = {}

M.FULL, M.GONE = 1.0, 0.6       -- screen pixels a texel: the finer level shows whole at FULL, none by GONE
M.SEAM = 0.15                   -- and none, besides, by the time the screen is as far across as the level after it (see view)
M.MAN_PX = 1.0                  -- a man (his height), the ball (across) and the fans: not drawn under this many screen pixels
M.FANS_PX = 2.0                 -- the fans go a pixel at a time from when a man is this many down to MAN_PX (they are a lot of colour: all at once shows)
M.STADIUM_PX = 24               -- the 3D stadium, its shadow, the goals and the grass: not drawn once the ground is under this many across
M.GLOBE_M, M.GLOBE_SPARE = 12742000, 1.1 -- the Earth across (real metres), and how much of the screen's short side it is at the limit (1/1.1)
M.GAIN = 3.0                    -- past L1 a pinch, the wheel or a ZOOM button goes this many times as far (gain)
M.BACK_S = 1.5                  -- RESET ZOOM: seconds to glide back to the default zoom
M.FETCH, M.DROP, M.MOST = 2, 2.5, 4 -- a level is fetched within FETCH levels of the zoom, dropped beyond DROP; at most MOST held
M.TEXEL_CAP = 4915              -- (no screen is this many pixels across: see view)

local LOG4 = math.log(4)

--- 0 at a, 1 at b, smoothly between (a may be more than b)
local function smooth(a, b, x)
	local u = (x - a) / (b - a)
	if u <= 0 then
		return 0
	elseif u >= 1 then
		return 1
	end
	return u * u * (3 - 2 * u)
end
M.smooth = smooth

--- A place (place.json, decoded) in this world's metres, for a pitch half_w wide (this
-- world's metres: play/match.lua's pitch). Each level: across, texel (metres a pixel), n
-- (pixels across), x0, y0 (its first pixel's corner: the game's view has the picture's top
-- at -y and its left at +x), caption, osm (its picture is from OpenStreetMap)
function M.place(place, half_w)
	local s = 2 * half_w / place.pitch.width
	local n = place.size or 2048
	local P = { s = s, n = #place.levels, place = place, levels = {}, land = place.land or 0 }
	for i, l in ipairs(place.levels) do
		local t = l.mpp * s
		local A = n * t
		P.levels[i] = { i = i, file = l.file, n = n, texel = t, across = A, x0 = A / 2, y0 = -A / 2, caption = l.caption or "", osm = l.credit == "osm" }
	end
	local function rect(r)
		return r and { x0 = -r.u[2] * s, x1 = -r.u[1] * s, y0 = -r.v[2] * s, y1 = -r.v[1] * s }
	end
	P.footprint, P.icon = rect(place.footprint), rect(place.icon)
	return P
end

--- A place's real u, v (metres) as this world's x, y
function M.to_world(P, u, v)
	return -u * P.s, -v * P.s
end

--- The camera's picture as render/playground.render_script fits it to a W x H window: half
-- as wide and half as high as it is, in the camera's own metres (span up the window, or
-- across it; stretch: drawn that many times taller)
function M.frustum(W, H, span, across, stretch)
	local h = span / 2
	local w = h * W / H
	if across then
		w = across / 2
		h = w * H / W
	elseif w < 0.8 * h then -- (an upright window: wide enough for him to lie down in)
		w, h = 0.8 * h, 0.8 * h * H / W
	end
	h = h / (stretch or 1)
	return w, h
end

--- Where the camera's picture meets the ground (z = 0): m is its view matrix as twelve
-- numbers (m00 m01 m02 m03 m10 ... m23), w, h as frustum has them. Into r: x0, y0, x1, y1
-- (this world's metres), and near, far (how deep in the picture its corners are). False
-- for a camera that does not look down at the ground (more than 3 degrees).
function M.ground_rect(m, w, h, r)
	local m00, m01, m02, m03, m10, m11, m12, m13, m20, m21, m22, m23 = m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11], m[12]
	if m22 < 0.05 then
		return false
	end
	local x0, y0, x1, y1, near, far = math.huge, math.huge, -math.huge, -math.huge, math.huge, -math.huge
	for c = 1, 4 do
		local dx = (c == 1 or c == 4) and -w - m03 or w - m03
		local dy = c <= 2 and -h - m13 or h - m13
		local dz = -(m02 * dx + m12 * dy) / m22
		local x = m00 * dx + m10 * dy + m20 * dz
		local y = m01 * dx + m11 * dy + m21 * dz
		local depth = -(dz + m23)
		x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
		near, far = math.min(near, depth), math.max(far, depth)
	end
	r.x0, r.y0, r.x1, r.y1, r.near, r.far = x0, y0, x1, y1, near, far
	return true
end

--- THE LADDER of the match camera's zoom (main/main.script's game_zoom: 1 as the match
-- opens) for a W x H window, into L. g: { k (the match's metres to this world's), span_l,
-- span_p (the game's view: its metres up a window on its side, across an upright one),
-- one (VIEW: ONE CAMERA, or MAP), pitch0 (how far down it looks, degrees), stretch0, today
-- (the limit with no world), ox, oy (half the ground across and along, this world's
-- metres) }; P the place, or nil.
--   z_ground  the whole ground fills the screen
--   z_l1      L1 fills it (the camera straight down): the glide is between the two
--   z_most    the limit of zoom: the globe, or today's with no place
function M.ladder(L, W, H, g, P)
	local portrait = H > W
	local sm = (portrait and g.span_p or g.span_l) * g.k -- (metres of the camera's own along the screen's short side, a zoom of 1)
	local deep0 = g.stretch0 * math.sin(math.rad(g.pitch0)) -- (a metre up the ground is this much up the screen)
	local hw, hh
	if portrait then
		hw = sm / 2
		hh = sm / 2 * H / W / deep0
	else
		hh = sm / 2 / deep0
		hw = sm / 2 * W / H
	end
	L.W, L.H, L.pitch0, L.stretch0, L.one = W, H, g.pitch0, g.stretch0, g.one == true
	L.z_ground = math.max(g.ox / hw, g.oy / hh)
	L.z_today = g.today
	if P then
		local long = portrait and H / W or W / H
		L.z_l1 = math.max(P.levels[1].across / (sm * long), 2 * L.z_ground)
		L.z_most = M.GLOBE_M * P.s * M.GLOBE_SPARE / sm
	else
		L.z_l1, L.z_most = nil, g.today
	end
	return L
end

-- how far from the whole ground to L1 a zoom is (0 to 1, on a log scale)
local function between(L, z)
	if not L.z_l1 or z <= L.z_ground then
		return 0
	end
	return math.min(1, math.log(z / L.z_ground) / math.log(L.z_l1 / L.z_ground))
end

--- How far through the camera's glide a zoom is: 0 up to the whole ground, 1 from L1 out
function M.glide(L, z)
	return smooth(0, 1, between(L, z))
end

--- The match camera t of the way through its glide: how far down it looks (degrees), its
-- stretch, and deep (how much of a step up the ground is drawn up the screen). VIEW: MAP
-- keeps the ground a map the whole way (stretch 1 / sine); ONE CAMERA keeps 1.
function M.camera(L, t)
	local pitch = L.pitch0 + (90 - L.pitch0) * t
	local s = math.sin(math.rad(pitch))
	local stretch = L.one and 1 or 1 / s
	return pitch, stretch, stretch * s
end

--- What a pinch, the wheel or a ZOOM button's factor is raised to at zoom z: 1 up to the
-- whole ground (play is as it was), GAIN from L1 out, so that the 60,000 times from the
-- ground to the globe take a few pinches, not twenty
function M.gain(L, z)
	return 1 + (M.GAIN - 1) * smooth(0, 1, between(L, z))
end

--- The furthest the match camera may be drawn back
function M.limit(L)
	return L.z_most
end

--- WHICH LEVELS: for the ground r (ground_rect's) seen in a W x H window, into V:
--   b, f     the level read under the whole picture (the base) and the finer one inside it
--   alpha    how much of the finer one shows (0 to 1), where it has something
--   c        the smallest level whose square holds everything the camera sees
--   p        where the zoom is on the ladder, as a level (b = ceil(p) but 2 to 8): the
--            levels held are counted from it (plan)
--   gm       this world's metres a screen pixel, on the ground (the coarser way)
--   caption, osm   what is on the screen, and whether it is OpenStreetMap's
-- The base is the coarser of (a) the one that covers the screen (c) and (b) the one after
-- the finest whose pixels are GONE of a screen pixel or more; so the finer is shown from
-- FULL down to GONE and the base's pixels are then 2.4 to 9.6 of the screen's. (The finer
-- is also faded out over the last SEAM of a level before the screen is as wide as the base,
-- for a screen over TEXEL_CAP pixels across, where the pixel size alone would not.)
function M.view(V, P, r, W, H)
	local n = P.n
	local ext = math.max(-r.x0, r.x1, -r.y0, r.y1)
	local gm = math.max((r.x1 - r.x0) / W, (r.y1 - r.y0) / H, 1e-9)
	local A1, t1 = P.levels[1].across, P.levels[1].texel
	local c_at = math.log(math.max(2 * ext, 1e-9) / A1) / LOG4 + 1
	local q = math.log(M.GONE * gm / t1) / LOG4 + 1
	local p = math.max(c_at, q + 1)
	local b = math.max(2, math.min(n, math.ceil(p)))
	local f = b - 1
	local alpha = smooth(M.GONE, M.FULL, P.levels[f].texel / gm) * smooth(b, b - M.SEAM, c_at)
	V.b, V.f, V.alpha, V.p, V.gm = b, f, alpha, p, gm
	V.c = math.max(1, math.min(n, math.ceil(c_at)))
	-- (how much of the picture the finer level's square holds)
	local half = P.levels[f].across / 2
	local ox = math.max(0, math.min(r.x1, half) - math.max(r.x0, -half))
	local oy = math.max(0, math.min(r.y1, half) - math.max(r.y0, -half))
	local cover = ox * oy / math.max(1e-9, (r.x1 - r.x0) * (r.y1 - r.y0))
	V.cover = cover
	local shown = alpha * cover
	local top = shown >= 0.5 and f or b
	V.caption = P.levels[top].caption
	V.osm = (shown > 0.01 and P.levels[f].osm) or (shown < 0.99 and P.levels[b].osm) or false
	return V
end

--- How much each level shows (0 to 1) of what view chose, into w[1 .. n]
function M.weights(V, n, w)
	for i = 1, n do
		w[i] = 0
	end
	w[V.f] = V.alpha
	w[V.b] = 1 - V.alpha
	return w
end

-- is level i wanted (fetched) or kept (not dropped) at p?
local function wanted(p, i)
	return (i >= p - M.FETCH and i < p + M.FETCH) or (i <= 2 and p <= 2)
end
local function kept(p, i)
	return (i >= p - M.DROP and i <= p + M.DROP) or (i <= 2 and p <= 2 + M.DROP - M.FETCH)
end
M.wanted = wanted

--- Which levels to have, into want[1 .. n] (true or false): have[i] is true for one held or
-- on its way. Those within FETCH of the zoom (four at most), and of the rest of those it
-- has, the ones within DROP; but never more than MOST: the furthest go first.
function M.plan(V, n, have, want)
	local p, count = V.p, 0
	for i = 1, n do
		want[i] = wanted(p, i) or (have[i] == true and kept(p, i))
		if want[i] then
			count = count + 1
		end
	end
	while count > M.MOST do
		local worst, far = nil, -1
		for i = 1, n do
			if want[i] and not wanted(p, i) and math.abs(i - p) > far then
				worst, far = i, math.abs(i - p)
			end
		end
		if not worst then
			break
		end
		want[worst], count = false, count - 1
	end
	return want
end

--- The two levels read, of those held (held[i] true): into s: base (nil: none, the colour
-- of land everywhere), fine (nil: none), alpha, and space (true: past the base's square and
-- where it has nothing is space; false: land, as when the base is only standing in for one
-- not yet arrived that would cover more). The base wanted, or the held one nearest it that
-- covers the screen, or the coarsest held one.
function M.slots(V, n, held, s)
	local base
	if held[V.b] then
		base = V.b
	else
		for i = V.c, n do
			if held[i] and (not base or math.abs(i - V.b) < math.abs(base - V.b)) then
				base = i
			end
		end
		if not base then
			for i = math.min(V.c - 1, n), 1, -1 do
				if held[i] then
					base = i
					break
				end
			end
		end
	end
	local fine = (held[V.f] and base and V.f < base) and V.f or nil
	s.base, s.fine, s.alpha = base, fine, fine and V.alpha or 0
	s.space = base == n
	return s
end

--- WHAT IS LEFT OUT (the owner agreed: a change to the drawing only, the match plays on).
-- pxm: this world's metres a screen pixel, in the camera's own plane; man, ball, ground:
-- a man's height, the ball's width, the ground's width (this world's metres). Into o: men,
-- ball, fans, stadium (true: drawn)
function M.leave(pxm, man, ball, ground, o)
	o.men = man / pxm >= M.MAN_PX
	o.ball = ball / pxm >= M.MAN_PX
	-- (the fans go a pixel at a time, between FANS_PX and MAN_PX: render/stadium.fp)
	o.fans_fade = smooth(M.MAN_PX, M.FANS_PX, man / pxm)
	o.fans = o.fans_fade > 0
	o.stadium = ground / pxm >= M.STADIUM_PX
	return o
end

-- is the rectangle x0, y0, x1, y1 all inside rects[i .. n] together? (each { x0, y0, x1, y1 })
local function within(rects, n, i, x0, y0, x1, y1)
	if x1 <= x0 or y1 <= y0 then
		return true
	end
	for j = i, n do
		local q = rects[j]
		if q.x0 < x1 and q.x1 > x0 and q.y0 < y1 and q.y1 > y0 then
			-- (what is left of it outside q, in four pieces: left, right, and below and above in q's columns)
			local a, b = math.max(x0, q.x0), math.min(x1, q.x1)
			return within(rects, n, j + 1, x0, y0, math.min(x1, q.x0), y1)
				and within(rects, n, j + 1, math.max(x0, q.x1), y0, x1, y1)
				and within(rects, n, j + 1, a, y0, b, math.min(y1, q.y0))
				and within(rects, n, j + 1, a, math.max(y0, q.y1), b, y1)
		end
	end
	return false
end

--- Is all of the ground r in the picture inside rects[1 .. n] (the hole, where the grass
-- is, and the stands, which stand on the rest): nothing of the world to be seen?
function M.inside(r, rects, n)
	return within(rects, n, 1, r.x0, r.y0, r.x1, r.y1)
end

return M
