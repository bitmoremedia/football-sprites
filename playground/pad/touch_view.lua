-- playground/pad/touch_view.lua
-- football-game's match/input/touch_view.lua. One thing is added: THRU is drawn only
-- while the touch logic says it is there (t.second: pad/touch.lua).
--
-- Draws the touch controls of pad/touch.lua: thin rings with no
-- fill, the words FIRE (the kick button) and THRU (the Triangle button)
-- in them, and the stick's ring and knob (the owner's own overlay, 28 Nov
-- 2026). Each is a box node showing a picture made by
-- pad/touch_art.lua at the size it is shown, one texel to a window
-- pixel; the pictures are remade only when a size changes (layout) and
-- deleted in destroy. A held button shows a light fill inside its ring and
-- is drawn a little smaller. The stick shows at its resting place while no
-- thumb is on it; then its ring is at the stick's base and the knob shows
-- the deflection. Pixel coordinates (GUI units, origin bottom-left). Sizes
-- come from touch.lua, colours and words from pad/config.lua.
--
--   local v = touch_view.new(input_config, layer_name)
--   v:layout(t)                       -- after t:layout (window change)
--   v:draw(t, visible, glyph)         -- every frame; glyph (the Square /
--                                     -- Circle preference) no longer changes the drawing
--   v:destroy()

local art = require("pad.touch_art")

local M = {}

local V = {}
V.__index = V

local sqrt = math.sqrt
local floor = math.floor

local P = vmath.vector3()
local S = vmath.vector3()

local function colour(t)
	return vmath.vector4(t[1], t[2], t[3], t[4] or 1)
end

local function set_pos(n, x, y)
	P.x, P.y, P.z = x, y, 0
	gui.set_position(n, P)
end

-- whole pixels, so a picture's texels land on the window's pixels
local function set_pos_px(n, x, y)
	set_pos(n, floor(x + 0.5), floor(y + 0.5))
end

local function set_size(n, w, h)
	S.x, S.y, S.z = w, h, 0
	gui.set_size(n, S)
end

local function set_scale(n, k)
	S.x, S.y, S.z = k, k, 1
	gui.set_scale(n, S)
end

local function box(parent, col)
	local n = gui.new_box_node(vmath.vector3(0, 0, 0), vmath.vector3(0, 0, 0))
	gui.set_color(n, col)
	if parent then
		gui.set_parent(n, parent)
	end
	return n
end

-- texture ids, one per picture
local IDS = {
	"touch_stick_ring", "touch_stick_knob",
	"touch_kick_fill", "touch_kick_ring", "touch_kick_word",
	"touch_through_fill", "touch_through_ring", "touch_through_word",
}

-- One round button: a group at the button centre holding the pressed
-- fill, the ring and the word.
local function new_button(self, parent, name)
	local col = self.col
	local b = { name = name }
	b.root = box(parent, vmath.vector4(1, 1, 1, 1))
	b.fill = box(b.root, col.button_fill_pressed)
	b.ring = box(b.root, col.ring)
	b.word = box(b.root, col.word)
	gui.set_enabled(b.fill, false)
	return b
end

function M.new(icfg, layer)
	local self = setmetatable({}, V)
	self.cfg = icfg.draw
	self.col = {}
	for k, v in pairs(icfg.colours) do
		self.col[k] = colour(v)
	end
	self.made = {} -- [texture id] = key of the picture it holds
	self.size = {} -- [texture id] = { w, h }

	self.root = box(nil, vmath.vector4(1, 1, 1, 1))
	if layer then
		gui.set_layer(self.root, layer)
	end
	self.ring = box(self.root, self.col.ring)
	self.knob = box(self.root, self.col.knob)
	self.kick = new_button(self, self.root, "kick")
	self.through = new_button(self, self.root, "through")

	self.pressed = { kick = nil, through = nil }
	self.visible = nil
	gui.set_enabled(self.root, false)
	return self
end

-- Put on node n the picture that make() returns, as texture id, sized one
-- texel to a pixel. key names the picture: it is made again only when the
-- key changes, and then replaces the texture's data (a texture in use is
-- never deleted). Returns false when the engine refused it (the caller
-- then hides the node rather than show a white square).
function V:picture(n, id, key, make)
	if self.made[id] ~= key then
		local p = make()
		local ok, code
		if self.made[id] ~= nil then
			ok = gui.set_texture_data(id, p.w, p.h, "rgba", p.data, false)
		else
			ok, code = gui.new_texture(id, p.w, p.h, "rgba", p.data, false)
			if not ok and code ~= nil and code == gui.RESULT_TEXTURE_ALREADY_EXISTS then
				-- left over from an earlier view that was not deleted
				ok = gui.set_texture_data(id, p.w, p.h, "rgba", p.data, false)
			end
		end
		if not ok then
			if self.made[id] ~= nil then
				gui.delete_texture(id)
			end
			self.made[id], self.size[id] = nil, nil
			return false
		end
		self.made[id] = key
		self.size[id] = { p.w, p.h }
	end
	local wh = self.size[id]
	gui.set_texture(n, id)
	set_size(n, wh[1], wh[2])
	return true
end

local function key(...)
	local t = { ... }
	for i = 1, #t do
		t[i] = type(t[i]) == "number" and ("%.3f"):format(t[i]) or tostring(t[i])
	end
	return table.concat(t, "/")
end

--- Size and place every node for the layout of touch logic t.
function V:layout(t)
	local cfg = self.cfg
	local line = t.line
	for _, name in ipairs({ "kick", "through" }) do
		local b, tb = self[name], t.buttons[name]
		local r = tb.r
		set_pos_px(b.root, tb.x, tb.y)
		-- the fill reaches the middle of the ring's line
		local fr = r - line * 0.5
		b.fill_ok = self:picture(b.fill, "touch_" .. name .. "_fill", key(fr), function()
			return art.disc(fr)
		end)
		gui.set_enabled(b.ring, self:picture(b.ring, "touch_" .. name .. "_ring", key(r, line), function()
			return art.ring(r, line)
		end))
		local word, cap = cfg[name .. "_word"], r * cfg[name .. "_cap_k"]
		gui.set_enabled(b.word, self:picture(b.word, "touch_" .. name .. "_word", key(word, cap), function()
			return art.word(word, cap)
		end))
	end
	local st = t.stick
	gui.set_enabled(self.ring, self:picture(self.ring, "touch_stick_ring", key(st.ring_r, line), function()
		return art.ring(st.ring_r, line)
	end))
	gui.set_enabled(self.knob, self:picture(self.knob, "touch_stick_knob", key(st.knob_r), function()
		return art.disc(st.knob_r)
	end))
	self.pressed.kick, self.pressed.through = nil, nil
end

local function draw_button(self, b, held)
	if self.pressed[b.name] == held then
		return
	end
	self.pressed[b.name] = held
	gui.set_enabled(b.fill, held and b.fill_ok == true)
	set_scale(b.root, held and self.cfg.pressed_scale or 1)
end

--- Per frame. visible false hides everything (the logic keeps working).
-- glyph is accepted for the callers and not used: the buttons read FIRE
-- and THRU whatever the Square / Circle preference.
function V:draw(t, visible, glyph)
	if visible ~= self.visible then
		self.visible = visible
		gui.set_enabled(self.root, visible)
	end
	if not visible then
		return
	end
	draw_button(self, self.kick, t.buttons.kick.held)
	draw_button(self, self.through, t.buttons.through.held)
	if self.second ~= t.second then
		self.second = t.second
		gui.set_enabled(self.through.root, t.second == true)
	end

	local st = t.stick
	if st.active then
		set_pos_px(self.ring, st.bx, st.by)
		-- the knob shows the deflection, never further out than the full-deflection radius
		local dx, dy = st.tx - st.bx, st.ty - st.by
		local len = sqrt(dx * dx + dy * dy)
		if len > st.r then
			dx, dy = dx * st.r / len, dy * st.r / len
		end
		set_pos_px(self.knob, st.bx + dx, st.by + dy)
	else
		set_pos_px(self.ring, t.rest_x, t.rest_y)
		set_pos_px(self.knob, t.rest_x, t.rest_y)
	end
end

function V:destroy()
	gui.delete_node(self.root) -- the nodes first, then their textures
	for i = 1, #IDS do
		if self.made[IDS[i]] ~= nil then
			gui.delete_texture(IDS[i])
		end
	end
	self.made = {}
end

return M
