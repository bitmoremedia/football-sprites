-- A CONTROLLER (a Bluetooth pad paired with the phone or the iPad), read from the page.
--
-- The browser hands a page its controllers (navigator.getGamepads), and one it knows it
-- lays out the same way whoever made it (the "standard" mapping: an Xbox, a PlayStation,
-- a Switch Pro or an MFi pad on an iPhone or an iPad). That is read here once a frame,
-- by name of button, and nothing else is: the engine's own gamepad bindings go by each
-- controller's name, which every browser spells its own way.
--
--   local G = gamepad.new()
--   gamepad.poll(G)            once a frame (poll(G, text): a test's, in place of the page's)
--   G.state                    "off" (no page: the desktop), "noapi", "none", "error", "on"
--   G.x, G.y                   the left stick, the screen's right and up, 0 to 1 long
--   G.held.a, G.pressed.a      a button down now, and down this frame for the first time
--   G.used                     it was touched this frame (a button down, or the stick over)
--   gamepad.label(G)           MENU's word for it; gamepad.detail(G): all that is known
--
-- A controller is not there for a page until one of its buttons has been pressed: every
-- browser keeps it back until then.

local M = {}

-- (the page's side: one line back, "on|buttons down|lx|ly|rx|ry|mapping|buttons|axes|name")
local SETUP = [[(function () {
	window.playground_pad = function () {
		try {
			if (!navigator.getGamepads) return 'noapi';
			var all = navigator.getGamepads(), g = null, i, p;
			for (i = 0; i < all.length; i++) {
				p = all[i];
				if (p && p.connected !== false && (!g || (p.mapping === 'standard' && g.mapping !== 'standard'))) g = p;
			}
			if (!g) return 'none';
			var m = 0, b, a = g.axes || [];
			for (i = 0; i < g.buttons.length && i < 20; i++) {
				b = g.buttons[i];
				if (b && (b.pressed || b.value > 0.5)) m += Math.pow(2, i);
			}
			var f = function (v) { return (typeof v === 'number' && isFinite(v) ? v : 0).toFixed(3); };
			return ['on', m, f(a[0]), f(a[1]), f(a[2]), f(a[3]), g.mapping || 'unknown', g.buttons.length, a.length,
				String(g.id).replace(/[|]/g, ' ').slice(0, 70)].join('|');
		} catch (e) {
			return 'error|' + String((e && e.message) || e).replace(/[|]/g, ' ').slice(0, 70);
		}
	};
	return 'ok';
})()]]
local POLL = "window.playground_pad()"

-- the standard mapping's buttons, by the place each has on the pad (A is the bottom of
-- the four: a PlayStation's cross; B the right, X the left, Y the top)
M.BUTTONS = { a = 0, b = 1, x = 2, y = 3, lb = 4, rb = 5, lt = 6, rt = 7, select = 8, start = 9,
	up = 12, down = 13, left = 14, right = 15 }

M.DEAD = 0.2  -- the stick is at rest inside this much of its travel (a worn one never quite centres)
M.FULL = 0.92 -- and all the way over from here (few reach 1 on a diagonal)

function M.new()
	return { state = "off", name = "", mapping = "", said = "", x = 0, y = 0, held = {}, pressed = {}, used = false, set = false }
end

local function rest(G)
	G.x, G.y, G.used = 0, 0, false
	for name in pairs(M.BUTTONS) do
		G.pressed[name] = false
		G.held[name] = false
	end
end

-- This frame's controller: text is what the page said (or a test says)
function M.poll(G, text)
	if text == nil then
		if not html5 then
			G.state = "off"
			rest(G)
			return
		end
		if not G.set then
			G.set = pcall(html5.run, SETUP)
		end
		local ok, out = pcall(html5.run, POLL)
		text = ok and out or "error|the page would not say"
	end
	local part = {}
	for s in (tostring(text) .. "|"):gmatch("([^|]*)|") do
		part[#part + 1] = s
	end
	G.said = tostring(text)
	if part[1] ~= "on" then
		G.state = (part[1] == "noapi" or part[1] == "none") and part[1] or "error"
		G.name = part[2] or ""
		rest(G)
		return
	end
	G.state, G.mapping, G.name = "on", part[7] or "", part[10] or ""
	G.buttons, G.axes = tonumber(part[8]) or 0, tonumber(part[9]) or 0
	local mask = tonumber(part[2]) or 0
	G.used = false
	for name, bit in pairs(M.BUTTONS) do
		local down = math.floor(mask / 2 ^ bit) % 2 == 1
		G.pressed[name] = down and not G.held[name]
		G.held[name] = down
		G.used = G.used or down
	end
	-- the left stick: at rest in the middle, all the way over a little short of its edge
	-- (the page's is right and DOWN; the pad's is the screen's right and up)
	local ax, ay = tonumber(part[3]) or 0, -(tonumber(part[4]) or 0)
	local len = math.sqrt(ax * ax + ay * ay)
	if len <= M.DEAD then
		G.x, G.y = 0, 0
	else
		local k = math.min(1, (len - M.DEAD) / (M.FULL - M.DEAD)) / len
		G.x, G.y = ax * k, ay * k
		G.used = true
	end
end

-- MENU's word for it
function M.label(G)
	local words = { off = "PAD: NOT HERE", noapi = "PAD: NO SUPPORT", none = "PAD: NONE SEEN", error = "PAD: ERROR", on = "PAD: ON" }
	return words[G.state] or "PAD: ?"
end

-- All that is known of it, for the name bar (PAD under MENU says it)
function M.detail(G)
	-- (one short line: the name bar is a phone's width)
	if G.state == "on" then
		local name = G.name:upper():gsub("%s+$", "")
		return ("%s: %s %d/%d"):format(name:sub(1, 24), G.mapping == "standard" and "OK" or "ODD LAYOUT", G.buttons or 0, G.axes or 0)
	elseif G.state == "none" then
		return "NO CONTROLLER: PRESS A BUTTON ON IT"
	elseif G.state == "noapi" then
		return "NO CONTROLLERS IN THIS BROWSER"
	elseif G.state == "error" then
		return "PAD ERROR: " .. G.name:upper():sub(1, 26)
	end
	return "CONTROLLERS: IN THE BROWSER ONLY"
end

return M
