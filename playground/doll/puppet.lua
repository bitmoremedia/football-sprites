-- The engine's side of the footballer: a pose onto the model.
--
-- doll/rig.lua says how a pose moves each bone; this hands those moves to the shaders
-- (doll/doll.vp, doll/shadow.vp) as their bone_q and bone_t arrays, and gives the figure
-- its colours.
local rig = require("doll.rig")
local data = require("doll.rig_data")

local M = {}

local V4 = vmath.vector4

-- A footballer's shadow is thrown by a low sun: this far along the ground (x, y here: in
-- the game's view, to the screen's right and down it) for each metre a point of him is up.
-- The ball's shadow is not thrown: it is straight under the ball.
M.CAST = { -0.62, 0.5 }

--- A puppet of the model component at `model`, with its shadow's at `shadow` (or nil)
function M.new(model, shadow)
	local c = { model = model, urls = { model, shadow }, q = V4(), t = V4() }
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
	local shape = x and V4(deep, tall, tilt[1], tilt[2]) or V4(1, 1, 1, 0)
	for j = 1, #c.urls do
		go.set(c.urls[j], "stand", stand)
		go.set(c.urls[j], "shape", shape)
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

--- Put the ball at x, y, z turned by the quaternion q (x, y, z, w), or hide it (x = nil)
function M.ball_at(c, x, y, z, q)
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
end

--- Put the figure in a pose (doll/rig.lua). ground = false leaves it where the pose's root
-- says instead of resting its lowest point on the ground. Returns the bones' moves.
function M.pose(c, p, ground)
	local T = rig.transforms(p, ground)
	local q, t = c.q, c.t
	for i = 1, #T do
		local b = T[i]
		q.x, q.y, q.z, q.w = rig.quat(b.m)
		t.x, t.y, t.z = b.x, b.y, b.z
		for j = 1, #c.urls do
			go.set(c.urls[j], "bone_q", q, { index = i })
			go.set(c.urls[j], "bone_t", t, { index = i })
		end
	end
	return T
end

return M
