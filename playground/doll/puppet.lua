-- The engine's side of the footballer: a pose onto the model.
--
-- doll/rig.lua says how a pose moves each bone; this hands those moves to the shaders
-- (doll/doll.vp, doll/shadow.vp) as their bone_q and bone_t arrays, and gives the figure
-- its colours.
local rig = require("doll.rig")
local data = require("doll.rig_data")

local M = {}

local V4 = vmath.vector4

-- A FIGURE'S BONES GO TO ITS SHADERS ALL AT ONCE. bone_q and bone_t are arrays, one
-- vector4 a bone, and go.set takes a list of them: so a figure is posed with a call for
-- each array of each of its two models (4), not one for each bone of each (56). A match
-- poses 22 figures every frame, and in a browser every such call is dear. The lists and
-- their vector4s are the figure's own, made once (M.new).
local BONE_Q, BONE_T = hash("bone_q"), hash("bone_t")
local STAND, SHAPE = hash("stand"), hash("shape")

-- A footballer's shadow is thrown by a low sun: this far along the ground (x, y here: in
-- the game's view, to the screen's right and down it) for each metre a point of him is up.
-- The ball's shadow is not thrown: it is straight under the ball.
M.CAST = { -0.62, 0.5 }

-- The share of a frame's time the picture of the ball is taken over: its panels are smeared
-- over the turn it makes in that (doll/ball.fp), and no further than SMEAR_MOST radians.
M.SHUTTER = 0.5
M.SMEAR_MOST = 2.0

--- A puppet of the model component at `model`, with its shadow's at `shadow` (or nil)
function M.new(model, shadow)
	local c = { model = model, urls = { model, shadow }, q = V4(), t = V4(), qs = {}, ts = {} }
	for i = 1, #data.BONES do
		c.qs[i], c.ts[i] = V4(0, 0, 0, 1), V4()
	end
	local L, len = data.look.light, 0
	for i = 1, 3 do
		len = len + L[i] * L[i]
	end
	len = math.sqrt(len)
	go.set(model, "light", V4(L[1] / len, L[2] / len, L[3] / len, data.look.band))
	c.shadow, c.thrown = shadow, 1
	if shadow then
		go.set(shadow, "thrown", V4(M.CAST[1], M.CAST[2], 0, 0))
	end
	local pairs_ = {}
	for _, slot in ipairs(data.SLOTS) do
		pairs_[slot] = data.colours[slot]
	end
	M.colours(c, pairs_)
	return c
end

--- The figure's colours: colours[slot] = { r, g, b } (0 to 1), for any of rig_data.SLOTS.
-- A slot's shade tone is worked out from it, as tools/sprite.py does.
function M.colours(c, colours)
	local sh = data.look.shade
	for i, slot in ipairs(data.SLOTS) do
		local k = colours[slot]
		if k then
			go.set(c.model, "colours", V4(k[1], k[2], k[3], 1), { index = 2 * i - 1 })
			go.set(c.model, "colours", V4(k[1] * sh[1], k[2] * sh[2], k[3] * sh[3], 1), { index = 2 * i })
		end
	end
end

--- The ball (doll/ball.glb on the same shaders): its model and shadow components
function M.ball(model, shadow)
	local c = { model = model, urls = { model, shadow }, q = V4(), t = V4(), shown = true }
	local L, len = data.look.light, 0
	for i = 1, 3 do
		len = len + L[i] * L[i]
	end
	len = math.sqrt(len)
	go.set(model, "light", V4(L[1] / len, L[2] / len, L[3] / len, data.look.band))
	local sh = data.look.shade
	for i, k in ipairs(data.ball.colours) do
		go.set(model, "colours", V4(k[1], k[2], k[3], 1), { index = 2 * i - 1 })
		go.set(model, "colours", V4(k[1] * sh[1], k[2] * sh[2], k[3] * sh[3], 1), { index = 2 * i })
	end
	return c
end

--- The figure or the ball as the game's view has it (play/gameview.lua): stood at x, y, z,
-- and about there drawn that deep and that tall, of what it is, its surfaces turned by
-- tilt (cos, sin). With no place: as it is.
function M.shape(c, x, y, z, deep, tall, tilt)
	if not x and not c.shaped then
		return
	end
	c.shaped = x ~= nil
	local stand = V4(x or 0, y or 0, z or 0, 0)
	-- (how it is drawn is the same from frame to frame: it is only set when it is not)
	local s1, s2, s3, s4 = 1, 1, 1, 0
	if x then
		s1, s2, s3, s4 = deep, tall, tilt[1], tilt[2]
	end
	local shape = (c.s1 ~= s1 or c.s2 ~= s2 or c.s3 ~= s3 or c.s4 ~= s4) and V4(s1, s2, s3, s4)
	c.s1, c.s2, c.s3, c.s4 = s1, s2, s3, s4
	for j = 1, #c.urls do
		go.set(c.urls[j], STAND, stand)
		if shape then
			go.set(c.urls[j], SHAPE, shape)
		end
	end
end

--- A footballer's shadow thrown k of the way it is (1: as CAST has it; 0: straight under
-- him). A man laid on the grass is all but on his shadow.
function M.thrown(c, k)
	if c.shadow and math.abs(k - c.thrown) > 0.004 then
		c.thrown = k
		go.set(c.shadow, "thrown", V4(M.CAST[1] * k, M.CAST[2] * k, 0, 0))
	end
end

--- The ball drawn k times its mesh's size (its shadow with it)
function M.ball_size(c, k)
	for j = 1, #c.urls do
		go.set(c.urls[j], "size", V4(k, k, k, 1))
	end
end

--- Put the ball at x, y, z turned by the quaternion q (x, y, z, w), or hide it (x = nil).
-- (sx, sy, sz): the turn it makes while the picture is taken, its axis times the angle
-- in radians (this world's axes), for doll/ball.fp to smear its panels over; nil is none.
function M.ball_at(c, x, y, z, q, sx, sy, sz)
	local shown = x ~= nil
	if shown ~= c.shown then
		c.shown = shown
		for j = 1, #c.urls do
			msg.post(c.urls[j], shown and "enable" or "disable")
		end
	end
	if not shown then
		return
	end
	c.q.x, c.q.y, c.q.z, c.q.w = q[1], q[2], q[3], q[4]
	c.t.x, c.t.y, c.t.z = x, y, z
	for j = 1, #c.urls do
		go.set(c.urls[j], "bone_q", c.q, { index = 1 })
		go.set(c.urls[j], "bone_t", c.t, { index = 1 })
	end
	if c.spins then
		-- (into the ball's own axes: turned back by q; then the mesh's, which the shader's place is in)
		local s = c.spin
		sx, sy, sz = sx or 0, sy or 0, sz or 0
		local a = math.sqrt(sx * sx + sy * sy + sz * sz)
		if a > M.SMEAR_MOST then
			sx, sy, sz = sx * M.SMEAR_MOST / a, sy * M.SMEAR_MOST / a, sz * M.SMEAR_MOST / a
		end
		local qx, qy, qz, qw = -q[1], -q[2], -q[3], q[4]
		local tx, ty, tz = qy * sz - qz * sy + qw * sx, qz * sx - qx * sz + qw * sy, qx * sy - qy * sx + qw * sz
		local lx = sx + 2 * (qy * tz - qz * ty)
		local ly = sy + 2 * (qz * tx - qx * tz)
		local lz = sz + 2 * (qx * ty - qy * tx)
		s.x, s.y, s.z = lx, lz, -ly
		go.set(c.model, "spin", s)
	end
end

--- The ball's panels are painted by doll/ball.fp, which smears them as it turns (M.ball_at)
function M.ball_spins(c)
	c.spins, c.spin = true, V4()
	return c
end

--- Put the figure in a pose (doll/rig.lua). ground = false leaves it where the pose's root
-- says instead of resting its lowest point on the ground. Returns the bones' moves: they
-- are this puppet's own list, written over the next time it is posed.
-- man: he is drawn this many times the model's size (a try-out of sizes, MAN under MENU:
-- play/match.lua HOW BIG A MAN IS), and the pose's places are then in his own size, the
-- world's over it. His head is rig.HEAD times as big again (HEAD under MENU), joined at
-- the neck as it was: its move has the share of the neck's place that its size takes away.
function M.pose(c, p, ground, man)
	local T = rig.transforms(p, ground, c.moves)
	c.moves = T
	man = man or 1
	local head = rig.HEAD
	if (c.man or 1) ~= man or (c.head or 1) ~= head then
		c.man, c.head = man, head
		for j = 1, #c.urls do
			go.set(c.urls[j], "size", V4(man, head, 1, 1))
		end
	end
	local qs, ts, urls = c.qs, c.ts, c.urls
	for i = 1, #T do
		local b, q, t = T[i], qs[i], ts[i]
		q.x, q.y, q.z, q.w = rig.quat(b.m)
		local x, y, z = b.x, b.y, b.z
		if head ~= 1 and i == rig.HEAD_BONE then
			local n, m, u = data.NECK, b.m, 1 - head
			x = x + u * (m[1] * n[1] + m[2] * n[2] + m[3] * n[3])
			y = y + u * (m[4] * n[1] + m[5] * n[2] + m[6] * n[3])
			z = z + u * (m[7] * n[1] + m[8] * n[2] + m[9] * n[3])
		end
		t.x, t.y, t.z = x * man, y * man, z * man
	end
	for j = 1, #urls do
		go.set(urls[j], BONE_Q, qs)
		go.set(urls[j], BONE_T, ts)
	end
	return T
end

return M
