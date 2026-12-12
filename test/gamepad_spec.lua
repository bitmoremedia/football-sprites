-- A controller (playground/main/gamepad.lua): what the page says of one, read as the pad's
-- stick and buttons. The stick is at rest in its middle and all the way over short of its
-- edge, up is up (the page's own is down), a button is "pressed" for one frame only, and a
-- page with no controller, none allowed or an error leaves everything at rest.
--   luajit test/gamepad_spec.lua
package.path = "playground/?.lua;" .. package.path
local gamepad = require("main.gamepad")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end
local function near(a, b)
	return math.abs(a - b) < 1e-3
end
-- what the page says: these buttons down (by name), the left stick at lx, ly (the page's: y is down)
local function said(buttons, lx, ly, mapping)
	local mask = 0
	for _, name in ipairs(buttons) do
		mask = mask + 2 ^ gamepad.BUTTONS[name]
	end
	return ("on|%d|%.3f|%.3f|0.000|0.000|%s|17|4|Xbox Wireless Controller Extended Gamepad"):format(mask, lx, ly, mapping or "standard")
end

local G = gamepad.new()
gamepad.poll(G) -- (no page here: the desktop)
check(G.state == "off" and G.x == 0 and not G.held.a and not G.used, "with no page there is no controller, and nothing is held")
check(gamepad.label(G) == "PAD: NOT HERE", "and MENU says so")

gamepad.poll(G, "none")
check(G.state == "none" and gamepad.label(G) == "PAD: NONE SEEN", "a page with no controller yet says none is seen")
gamepad.poll(G, "noapi")
check(G.state == "noapi" and gamepad.label(G) == "PAD: NO SUPPORT", "a browser with none to give says so")
gamepad.poll(G, "error|The operation is insecure.")
check(G.state == "error" and gamepad.detail(G):find("INSECURE", 1, true) ~= nil, "an error is kept to be read")
gamepad.poll(G, "nonsense")
check(G.state == "error" and G.x == 0 and not G.used, "and anything else is an error, with everything at rest")

-- the stick
gamepad.poll(G, said({}, 0, 0))
check(G.state == "on" and G.x == 0 and G.y == 0 and not G.used, "a controller at rest is on, and not in use")
check(gamepad.label(G) == "PAD: ON" and gamepad.detail(G):find("XBOX WIRELESS CONTROLLER: OK 17/4", 1, true) ~= nil, "and its name and layout are told: " .. gamepad.detail(G))
gamepad.poll(G, said({}, 0.15, -0.1))
check(G.x == 0 and G.y == 0 and not G.used, "a stick a little off its middle is at rest")
gamepad.poll(G, said({}, 0, -1))
check(near(G.x, 0) and near(G.y, 1) and G.used, "the page's up (-1) is the pad's up, all the way")
gamepad.poll(G, said({}, 1, 0))
check(near(G.x, 1) and near(G.y, 0), "right is right")
gamepad.poll(G, said({}, 0.7, 0.7))
check(near(G.x, math.sqrt(0.5)) and near(G.y, -math.sqrt(0.5)), "a diagonal that stops short of the corner is still all the way over")
gamepad.poll(G, said({}, 0.56, 0))
check(near(G.x, 0.5) and G.y == 0, "half way between rest and full is half a stick")
local longest = 0
for a = 0, 359, 7 do
	for _, r in ipairs({ 0.3, 0.6, 0.9, 1, 1.3 }) do
		gamepad.poll(G, said({}, r * math.cos(math.rad(a)), r * math.sin(math.rad(a))))
		longest = math.max(longest, math.sqrt(G.x ^ 2 + G.y ^ 2))
	end
end
check(longest <= 1 + 1e-9, "and it is never longer than 1")

-- the buttons
gamepad.poll(G, said({}, 0, 0))
gamepad.poll(G, said({ "a" }, 0, 0))
check(G.held.a and G.pressed.a and G.used and not G.held.b, "A down is held, and pressed this frame")
gamepad.poll(G, said({ "a" }, 0, 0))
check(G.held.a and not G.pressed.a, "... and held, but not pressed, the next")
gamepad.poll(G, said({ "a", "x", "start", "left" }, 0, 0))
check(G.held.a and G.pressed.x and G.pressed.start and G.pressed.left and not G.pressed.a, "others come down beside it, each pressed once")
gamepad.poll(G, said({}, 0, 0))
check(not G.held.a and not G.held.x and not G.pressed.a and not G.used, "and all come up")
gamepad.poll(G, said({ "y" }, 0, 0))
gamepad.poll(G, "none")
check(not G.held.y and not G.used, "a controller that goes leaves nothing held")
gamepad.poll(G, said({ "y" }, 0, 0))
check(G.pressed.y, "and back, a button still down is pressed again")

-- one that is not laid out the standard way is still read, and said to be odd
gamepad.poll(G, said({ "a" }, 1, 0, "unknown"))
check(G.state == "on" and G.held.a and near(G.x, 1) and gamepad.detail(G):find("ODD LAYOUT", 1, true) ~= nil, "an odd layout is read as it comes, and named as odd")

print(("gamepad_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
