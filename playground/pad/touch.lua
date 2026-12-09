-- playground/pad/touch.lua
-- football-game's match/input/touch.lua: the same floating stick, FIRE and THRU, sized
-- and placed as the game's are. One thing is added: t.second, which says whether the
-- second button (THRU) is there. It is in the 11 v 11 match, and not in kicking, which
-- has no through ball.
--
-- Touch-control logic: a floating stick and two buttons (kick, Triangle),
-- each owned by its own touch id, so one thumb can steer while the other
-- presses. Plain Lua with no engine calls. Drawing
-- is pad/touch_view.lua; engine events are fed in by main/hud.gui_script.
--
-- Coordinates are GUI units: window pixels, origin bottom-left, y up.
--
--   local t = touch.new(input_config.touch)
--   t.on_button = function(name, down) ... end   -- "kick" | "through"
--   t:layout(w, h, safe, display_scale)  -- on start and every resize; keeps held touches
--   t:press(id, x, y)     a finger (or the mouse, id "mouse") went down
--   t:move(id, x, y)      it moved (unknown ids are ignored)
--   t:release(id)         it went up, or was cancelled
--   t:multi(list)         one Defold touch_multi action.touch array, already in
--                         GUI units: { id, x, y, pressed, released } per finger;
--                         a tracked finger missing from the list is released
--   t:release_all()       focus loss, input mode change
--   t:stick_vector()      screen vector (right, up), length 0..1; 0, 0 when idle
--                         or inside the deadzone (radial hysteresis: it starts
--                         past cfg.deadzone and stops at cfg.deadzone_release)
--   t.stick               { active, id, bx, by, tx, ty, r, ring_r, knob_r } (base
--                         and thumb; r is full deflection, ring_r and knob_r
--                         the drawn ring's outside and the knob)
--   t.buttons.kick / .through   { x, y, r, hit_r, held, id } (r: outside of the ring)
--   t.zone                stick zone { x0, y0, x1, y1 }
--   t.rest_x, t.rest_y    where the stick is drawn while no thumb is on it
--   t.line                the rings' line thickness, px
--   t.second              true: the second button (THRU) is there to be pressed and drawn
--
-- Rules: a touch that begins on a button (inside its hit area) holds that
-- button and never becomes the stick; one that begins in the stick zone
-- anchors the stick base where it lands; any other touch is ignored. A finger
-- sliding off its button releases it (and holds nothing until it lifts).
-- Ending, cancelling and losing focus always release what was held. A
-- re-layout (resize, rotation, live touch tuning) does not: a held button
-- stays held until its finger lifts (it cannot slide off a button that moved
-- under it), and the stick keeps its deflection, its base following the
-- thumb to wherever the new layout reports it.

local M = {}

local Touch = {}
Touch.__index = Touch

local sqrt = math.sqrt
local min = math.min
local max = math.max

local BUTTONS = { "kick", "through" }
M.BUTTONS = BUTTONS

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

function M.new(cfg)
	cfg = cfg or require("pad.config").touch
	local self = setmetatable({}, Touch)
	self.cfg = cfg
	self.on_button = nil
	self.second = false
	self.owner = {} -- [id] = "stick" | "kick" | "through" | "dead"
	-- on: outside the deadzone (radial hysteresis); carried: held through a
	-- re-layout, so the next move re-bases the stick instead of jumping it
	self.stick = { active = false, id = nil, bx = 0, by = 0, tx = 0, ty = 0, r = 1, follow_r = 1, on = false, carried = false }
	self.buttons = {
		kick = { name = "kick", x = 0, y = 0, r = 1, hit_r = 1, held = false, id = nil, carried = false },
		through = { name = "through", x = 0, y = 0, r = 1, hit_r = 1, held = false, id = nil, carried = false },
	}
	self.zone = { x0 = 0, y0 = 0, x1 = 0, y1 = 0 }
	self.rest_x, self.rest_y = 0, 0
	self.w, self.h = 1, 1
	self.portrait = false
	self:layout(960, 540, nil, 1)
	return self
end

local function size(short, frac, lo_pt, hi_pt, ds)
	return clamp(short * frac, lo_pt * ds, hi_pt * ds)
end

--- Place everything for a w x h window. safe is window.get_safe_area() (or
-- nil), ds the display scale. Touches that are held stay held (see the header).
function Touch:layout(w, h, safe, ds)
	local cfg = self.cfg
	w, h = max(w or 1, 1), max(h or 1, 1)
	ds = (type(ds) == "number" and ds > 0) and ds or 1
	safe = safe or {}
	local il, ir = safe.inset_left or 0, safe.inset_right or 0
	local ib, it = safe.inset_bottom or 0, safe.inset_top or 0
	self.w, self.h = w, h
	local short = min(w, h)
	local portrait = h > w
	self.portrait = portrait
	local edge = short * cfg.edge_frac

	local kr = size(short, cfg.kick_frac, cfg.kick_min_pt, cfg.kick_max_pt, ds)
	local tr = size(short, cfg.through_frac, cfg.through_min_pt, cfg.through_max_pt, ds)
	local sr = size(short, cfg.stick_frac, cfg.stick_min_pt, cfg.stick_max_pt, ds)
	-- each control's clamp (1 unless a cap or floor applied): its distance
	-- from the corner scales with it, so the arrangement keeps its shape
	local kk = kr / (short * cfg.kick_frac)
	local tk = tr / (short * cfg.through_frac)
	local sk = sr / (short * cfg.stick_frac)
	self.line = max(short * cfg.line_frac * kk, cfg.line_min_px or 1.5)

	-- a centre frac x short (x k) from the near edge, never nearer an inset
	-- than the edge gap plus the drawn radius
	local function from(frac, k, inset, r)
		return max(frac * short * k, inset + edge + r)
	end
	local kick, thr = self.buttons.kick, self.buttons.through
	kick.r, kick.hit_r = kr, kr * cfg.hit_k
	kick.x = w - from(cfg.kick_x_frac, kk, ir, kr)
	kick.y = from(cfg.kick_y_frac, kk, ib, kr)
	thr.r, thr.hit_r = tr, tr * cfg.hit_k
	thr.x = w - from(cfg.through_x_frac, tk, ir, tr)
	thr.y = from(cfg.through_y_frac, tk, ib, tr)
	-- keep the Triangle on screen in very short windows
	thr.y = min(thr.y, h - it - edge - tr)

	local st = self.stick
	if st.active then
		-- keep the deflection (as a fraction of the stick radius) at the new size
		local k = sr / st.r
		st.bx, st.by = st.tx - (st.tx - st.bx) * k, st.ty - (st.ty - st.by) * k
		st.carried = true
	end
	kick.carried = kick.held
	thr.carried = thr.held
	st.r, st.follow_r = sr, sr * cfg.follow_k
	-- the drawn ring and knob (touch_view); the logic uses st.r only
	st.ring_r, st.knob_r = sr * cfg.ring_k, sr * cfg.knob_k
	self.rest_x = from(cfg.stick_x_frac, sk, il, st.ring_r)
	self.rest_y = from(cfg.stick_y_frac, sk, ib, st.ring_r)

	local z = self.zone
	if portrait then
		z.x1, z.y1 = w * cfg.portrait_zone_w, h * cfg.portrait_zone_h
	else
		z.x1, z.y1 = w * cfg.landscape_zone_w, h * cfg.landscape_zone_h
	end
	z.x0, z.y0 = 0, 0
end

local function notify(self, name, down)
	local f = self.on_button
	if f then
		f(name, down)
	end
end

local function hit_button(self, x, y)
	local best, best_k
	for i = 1, #BUTTONS do
		local b = self.buttons[BUTTONS[i]]
		local dx, dy = x - b.x, y - b.y
		local k = sqrt(dx * dx + dy * dy) / b.hit_r
		if k <= 1 and (best_k == nil or k < best_k) and (b.name ~= "through" or self.second) then
			best, best_k = b, k
		end
	end
	return best
end

function Touch:in_zone(x, y)
	local z = self.zone
	return x >= z.x0 and x <= z.x1 and y >= z.y0 and y <= z.y1
end

function Touch:press(id, x, y)
	if id == nil or x == nil or y == nil then
		return
	end
	if self.owner[id] then
		self:release(id) -- a second "down" for a finger we hold: start over
	end
	local b = hit_button(self, x, y)
	if b then
		if b.held then
			self.owner[id] = "dead" -- another finger already holds it
			return "dead"
		end
		b.held, b.id, b.carried = true, id, false
		self.owner[id] = b.name
		notify(self, b.name, true)
		return b.name
	end
	local st = self.stick
	if not st.active and self:in_zone(x, y) then
		st.active, st.id, st.on, st.carried = true, id, false, false
		st.bx, st.by, st.tx, st.ty = x, y, x, y
		self.owner[id] = "stick"
		return "stick"
	end
	return nil
end

function Touch:move(id, x, y)
	local o = id ~= nil and self.owner[id]
	if not o or x == nil or y == nil then
		return
	end
	if o == "stick" then
		local st = self.stick
		if st.carried then
			-- first report after a re-layout: the thumb may now be reported
			-- somewhere else entirely (rotation); move the base with it
			st.carried = false
			st.bx, st.by = st.bx + (x - st.tx), st.by + (y - st.ty)
		end
		st.tx, st.ty = x, y
		local dx, dy = x - st.bx, y - st.by
		local len = sqrt(dx * dx + dy * dy)
		if len > st.follow_r then
			local k = (len - st.follow_r) / len
			st.bx, st.by = st.bx + dx * k, st.by + dy * k
		end
	elseif o ~= "dead" then
		local b = self.buttons[o]
		if b.carried then
			return -- the button moved under the finger: held until it lifts
		end
		local dx, dy = x - b.x, y - b.y
		local lim = b.r * self.cfg.slide_off_k
		if dx * dx + dy * dy > lim * lim then
			b.held, b.id = false, nil
			self.owner[id] = "dead"
			notify(self, b.name, false)
		end
	end
end

function Touch:release(id)
	local o = id ~= nil and self.owner[id]
	if not o then
		return
	end
	self.owner[id] = nil
	if o == "stick" then
		local st = self.stick
		st.active, st.id, st.on, st.carried = false, nil, false, false
	elseif o ~= "dead" then
		local b = self.buttons[o]
		b.held, b.id, b.carried = false, nil, false
		notify(self, b.name, false)
	end
end

function Touch:release_all()
	local ids = {}
	for id in pairs(self.owner) do
		ids[#ids + 1] = id
	end
	for i = 1, #ids do
		self:release(ids[i])
	end
end

--- True while any touch is held by a control (stick or button).
function Touch:busy()
	return next(self.owner) ~= nil
end

local seen = {}

--- One touch_multi array (GUI units). Returns true if any finger in it is
-- (or was, this call) held by a control.
function Touch:multi(list)
	for k in pairs(seen) do
		seen[k] = nil
	end
	local used = false
	for i = 1, #(list or {}) do
		local p = list[i]
		local id = p.id
		if id ~= nil then
			seen[id] = true
			if p.pressed then
				if self:press(id, p.x, p.y) then
					used = true
				end
			elseif self.owner[id] then
				self:move(id, p.x, p.y)
			end
			if self.owner[id] then
				used = true
			end
			if p.released then
				self:release(id)
			end
		end
	end
	-- fingers we track that the engine no longer lists have ended
	local gone
	for id in pairs(self.owner) do
		if id ~= "mouse" and not seen[id] then
			gone = gone or {}
			gone[#gone + 1] = id
		end
	end
	if gone then
		for i = 1, #gone do
			self:release(gone[i])
		end
	end
	return used
end

--- Stick deflection as a screen vector (right, up), length 0..1. Radial
-- hysteresis: it turns on past cfg.deadzone and, once on, stays on until the
-- deflection is at or below cfg.deadzone_release, so a thumb resting at the
-- edge does not flip between run and stop.
function Touch:stick_vector()
	local st = self.stick
	if not st.active then
		st.on = false
		return 0, 0
	end
	local dx, dy = (st.tx - st.bx) / st.r, (st.ty - st.by) / st.r
	local len2 = dx * dx + dy * dy
	local cfg = self.cfg
	local dz = cfg.deadzone
	if st.on then
		dz = cfg.deadzone_release or dz
		if dz > cfg.deadzone then
			dz = cfg.deadzone
		end
	end
	if len2 <= dz * dz then
		st.on = false
		return 0, 0
	end
	st.on = true
	if len2 > 1 then
		local k = 1 / sqrt(len2)
		dx, dy = dx * k, dy * k
	end
	return dx, dy
end

--- Engine pointer coordinates to GUI units. Defold scales action.x / .y to
-- the project's display size (game.project display.width / height) across
-- the whole window, so the fraction of the window is x / ref_w; GUI units are
-- window pixels (ctx.width x ctx.height). mode "screen" takes screen_x /
-- screen_y as GUI units instead (a fallback if a platform differs).
function M.to_gui(mode, ax, ay, sx, sy, w, h, ref_w, ref_h)
	if mode == "screen" and sx ~= nil and sy ~= nil then
		return sx, sy
	end
	return (ax or 0) * w / ref_w, (ay or 0) * h / ref_h
end

return M
