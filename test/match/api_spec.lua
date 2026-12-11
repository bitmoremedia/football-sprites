-- match/api.lua: the public boundary used by shells, views and tools.
local T = require("test.harness")
local S = require("test.support")
local api = require("match.api")
local defaults = require("match.config.defaults")
local tuning = require("match.config.tuning")
local util = require("match.sim.util")

local function read_file(path)
	local f = assert(io.open(T.root .. "/" .. path, "r"))
	local text = f:read("*a")
	f:close()
	return text
end

-- Every numeric leaf of a config table as path -> value.
local function numeric_leaves(t, prefix, out)
	out = out or {}
	for k, v in pairs(t) do
		local path = prefix and (prefix .. "." .. k) or k
		if type(v) == "table" then
			numeric_leaves(v, path, out)
		elseif type(v) == "number" then
			out[path] = v
		end
	end
	return out
end

T.test("api.new: defaults, overrides merged on top, seed from opts", function()
	local m = api.new()
	T.eq(m:state().tick, 0)
	T.eq(m:config().ball.gravity, defaults.ball.gravity)
	T.eq(m:config().sim.hz, 60)
	T.ne(m:config(), defaults, "the match has its own copy of the config")
	T.eq(m:hash(), api.new(nil, { seed = defaults.sim.seed }):hash(), "default seed")
	T.ne(m:hash(), api.new(nil, { seed = 5 }):hash())
	T.eq(api.new(nil, { seed = 5 }):hash(), api.new({}, { seed = 5 }):hash())

	local over = { ball = { gravity = 12 }, attrs = { default = { passing = 0.9 } } }
	m = api.new(over, { seed = 5 })
	T.eq(m:config().ball.gravity, 12)
	T.eq(m:config().ball.radius, defaults.ball.radius, "the rest of the section is kept")
	T.eq(m:config().attrs.default.passing, 0.9)
	T.eq(m:attr(1, "passing"), 0.9, "players without an override of their own get it")
	T.eq(m:attr(m:state().players[2], "passing"), 0.9)
	T.eq(api.new():attr(1, "passing"), defaults.attrs.default.passing)
	T.eq(m:attr(99, "passing"), nil)
	T.eq(over.ball.radius, nil, "the overrides table is not touched")
	T.eq(defaults.ball.gravity, api.defaults().ball.gravity, "nor are the defaults")
	T.ne(defaults.ball.gravity, 12)
	-- junk arguments fall back to the defaults
	T.eq(api.new("nope", "nope"):hash(), api.new():hash())
	T.eq(type(api.VERSION), "number")
	local d = api.defaults()
	T.eq(util.hash(d), util.hash(defaults))
	T.ne(d, defaults)
end)

T.test("step advances exactly one tick and returns that step's events", function()
	local m = api.new()
	for i = 1, 5 do
		local ev = m:step({ { mx = 1, my = 0 } })
		T.eq(m:state().tick, i)
		T.eq(ev, m:events())
		T.eq(ev, m:state().events)
	end
	T.gt(m:state().players[1].x, defaults.sandbox.player_spawn_x, "slot 1 drives the player")
	m:step(nil) -- no frame at all is a neutral frame
	m:step({})
	T.eq(m:state().tick, 7)
	-- events are those of the last step only
	local ev = m:step({ { reset = true } })
	T.eq(ev[1].type, "reset")
	for _, e in ipairs(ev) do
		T.eq(e.tick, 8)
	end
	-- the respawn stands him back on his start with the ball at his feet
	-- (sandbox.player_spawn_x), so on that same step it is his
	T.eq(#ev, 2)
	T.eq(ev[2].type, "touch")
	T.eq(ev[2].kind, "gather")
	T.eq(ev[2].player, 1)
	T.eq(#m:step({ { reset = true } }), 0)
end)

T.test("the 8-direction lock holds through the api: any stick angle, same tick", function()
	local m = api.new()
	local p = m:state().players[1]
	-- (the ball out of his way: within dribble.steer_radius of a loose one he is run at it,
	-- whatever his stick, dribble.lua HE IS RUN ONTO IT)
	m:state().ball.y = m:state().ball.y - 12
	m:step({ { mx = 0.3, my = 0.95 } }) -- roughly 72 degrees: snaps to +y
	T.eq(p.dir, 3)
	T.eq(p.fx, 0)
	T.eq(p.fy, 1)
	m:step({ { mx = -0.6, my = -0.7 } }) -- instantly the opposite diagonal
	T.eq(p.dir, 6)
	T.eq(p.vx, p.speed * p.fx)
	T.eq(p.vy, p.speed * p.fy)
	T.lt(p.vx, 0)
	m:step({ { mx = 0.1, my = 0.1 } }) -- inside the deadzone: slowing, facing kept
	T.eq(p.dir, 6)
	T.eq(p.move_dir, 0)
end)

T.test("result: the running counters", function()
	local m = api.new()
	local r = m:result()
	for _, key in ipairs({ "ticks", "seconds", "goals", "woodwork", "resets", "reset_in" }) do
		T.eq(r[key], 0, key)
	end
	m:step({ { reset = true } })
	for _ = 1, 59 do
		m:step()
	end
	local r2 = m:result()
	T.eq(r2.ticks, 60)
	T.near(r2.seconds, 1, 1e-12)
	T.eq(r2.resets, 1)
	T.eq(r.resets, 0, "each call returns a fresh table")
	T.ne(r, r2)
	r2.goals = 99
	T.eq(m:result().goals, 0, "and writing to it changes nothing")
end)

T.test("set_tuning: a valid write lands in the live config and what is derived from it", function()
	local m = api.new()
	T.eq(select("#", m:set_tuning("ball.gravity", 12.5)), 1, "just true on success")
	T.eq(m:set_tuning("ball.gravity", 12.5), true)
	T.eq(m:config().ball.gravity, 12.5)
	T.ne(defaults.ball.gravity, 12.5)
	-- geometry follows the pitch
	T.eq(m:state().geom.half_length, 45)
	T.ok(m:set_tuning("pitch.length", 120))
	T.eq(m:state().geom.half_length, 60)
	T.eq(m:state().geom.goals[2].line_x, 60)
	-- whole numbers
	T.ok(m:set_tuning("kick.hold_ticks", 5))
	T.eq(m:config().kick.hold_ticks, 5)
	T.ok(m:set_tuning("keeper.active", 0))
	-- nested paths; attributes reach the players
	T.ok(m:set_tuning("attrs.default.passing", 0.9))
	T.eq(m:config().attrs.default.passing, 0.9)
	T.eq(m:attr(2, "passing"), 0.9)
	T.eq(m:attr(1, "passing"), 0.9)
	-- a player's own override is not flattened by tuning the default
	m:state().players[2].attrs.passing = 0.3 -- (test scaffolding: a mode would set this)
	T.ok(m:set_tuning("attrs.default.passing", 0.7))
	T.eq(m:attr(2, "passing"), 0.3)
	T.eq(m:attr(1, "passing"), 0.7)
	-- and the sim carries on
	for _ = 1, 30 do
		m:step({ { mx = 1, my = 1, kick = true } })
	end
	local ok, why = S.check_plain(m:state())
	T.ok(ok, why)
end)

T.test("set_tuning: invalid writes are refused with a reason and change nothing", function()
	local m = api.new()
	local before = m:hash()
	local function refused(path, value, why)
		local ok, err = m:set_tuning(path, value)
		T.eq(ok, false, tostring(path))
		T.eq(type(err), "string")
		T.ok(err:find(why, 1, true), tostring(path) .. ": " .. err)
		T.eq(m:hash(), before, tostring(path) .. " changed something")
	end
	refused("ball.no_such_key", 1, "no such number")
	refused("no_section.gravity", 1, "no such number")
	refused("ball", 1, "bad path")
	refused("ball.gravity.deeper", 1, "no such number")
	refused("", 1, "bad path")
	refused(".ball.gravity", 1, "bad path")
	refused("ball..gravity", 1, "bad path")
	refused(nil, 1, "bad path")
	refused(42, 1, "bad path")
	refused("attrs.default", 1, "no such number")
	refused("ball.gravity", "9.81", "not a finite number")
	refused("ball.gravity", nil, "not a finite number")
	refused("ball.gravity", true, "not a finite number")
	refused("ball.gravity", 0 / 0, "not a finite number")
	refused("ball.gravity", math.huge, "not a finite number")
	refused("ball.gravity", -math.huge, "not a finite number")
	refused("ball.gravity", -1, "out of range")
	refused("ball.gravity", 1e9, "out of range")
	refused("ball.bounce_restitution", 1.01, "out of range")
	refused("attrs.default.passing", 1.5, "out of range")
	refused("attrs.default.control", 0.5, "no such number") -- gone 28 Nov 2026: turn reach is dribbling, pass stray is passing
	refused("attrs.default.curl", 0.5, "no such number") -- every player has the same curl (28 Nov 2026)
	refused("attrs.default.power", 0.5, "no such number") -- it is called shooting
	refused("attrs.spread.pace", 0.25, "no such number")
	refused("sandbox.player_spawn_dir", 9, "out of range")
	refused("sandbox.player_spawn_dir", 0, "out of range")
	refused("kick.hold_ticks", 4.5, "whole number")
	refused("kick.hold_ticks", 1, "out of range") -- at 1 no press could be a pass
	refused("kick.tap_ticks", 5, "no such number") -- the power-charge knobs are gone
	refused("kick.max_charge_ticks", 30, "no such number")
	refused("aftertouch.dip", 10, "no such number") -- there is no dip, and curl is a limit now
	refused("aftertouch.lift", 10, "no such number")
	refused("aftertouch.curl", 100, "no such number")
	refused("aftertouch.lift_max", 7, "no such number") -- no lift on the stick since plan 19
	refused("aftertouch.shot_aim", 1, "no such number")
	refused("kick.power_loft", 0.17, "no such number") -- how high a kick goes is where he stands
	refused("kick.shot_hold_ticks", 0, "out of range") -- the one fixed shape it switched to went in plan 31
	refused("kick.shot_hang_ticks", 10, "no such number")
	refused("aftertouch.curl_max", 121, "out of range") -- ball.max_spin would cut it off
	refused("aftertouch.curl_max", -1, "out of range")
	refused("aftertouch.window_ticks", 6.5, "whole number")
	refused("keeper.active", 0.5, "whole number")
	refused("sim.hz", 30, "locked")
	refused("sim.seed", 1, "locked")
	refused("sim.slots", 2, "locked")
	T.eq(m:config().ball.gravity, defaults.ball.gravity)
end)

T.test("tunables: every number in the config is listed (or locked), in a stable order", function()
	local m = api.new()
	local list = m:tunables()
	local leaves = numeric_leaves(m:config())
	local locked = {}
	for _, path in ipairs(tuning.locked) do
		locked[path] = true
		T.ok(leaves[path] ~= nil, path .. " is locked but does not exist")
	end
	local seen = {}
	local sections = {}
	for i, t in ipairs(list) do
		T.eq(type(t.path), "string")
		T.no(seen[t.path], t.path .. " listed twice")
		seen[t.path] = true
		T.no(locked[t.path], t.path .. " is locked")
		T.eq(t.value, leaves[t.path], t.path .. ": value is the live value")
		T.eq(t.default, leaves[t.path], t.path .. ": default")
		T.eq(t.section, t.path:match("^[^.]+"))
		T.lt(t.min, t.max, t.path)
		T.ok(t.default >= t.min and t.default <= t.max, t.path .. ": default inside its range")
		T.gt(t.step, 0, t.path)
		T.le(t.step, t.max - t.min, t.path)
		T.eq(type(t.whole), "boolean")
		if t.whole then
			T.eq(t.step, math.floor(t.step), t.path .. ": whole steps")
			T.eq(t.default, math.floor(t.default), t.path)
			T.eq(t.min, math.floor(t.min), t.path)
		end
		if t.path:match("_ticks$") then
			T.ok(t.whole, t.path .. ": tick counts are whole numbers")
		end
		if sections[#sections] ~= t.section then
			sections[#sections + 1] = t.section
		end
		if i > 1 and list[i - 1].section == t.section then
			T.lt(list[i - 1].path, t.path, "alphabetical inside a section")
		end
	end
	for path in pairs(leaves) do
		T.ok(seen[path] or locked[path], path .. " is neither tunable nor locked")
	end
	T.eq(table.concat(sections, " "), "pitch ball walls ends player dribble kick head aftertouch keeper penalty sandbox attrs")
	T.gt(#list, 150)
	-- declared in match/config/tuning.lua: everything named there exists
	-- (a share may also be a team match's own, as a range may: below)
	local team_leaves = numeric_leaves(require("match.config.fixture_defaults"))
	for _, name in ipairs({ "whole", "unit" }) do
		for _, path in ipairs(tuning[name]) do
			T.ok(leaves[path] ~= nil or team_leaves[path] ~= nil, name .. ": " .. path .. " does not exist")
		end
	end
	-- (a range may also name a team-match setting: match/config/fixture_defaults.lua)
	local team_match = require("match.config.fixture_defaults")
	for path in pairs(tuning.ranges) do
		local section, key = path:match("^([%w_]+)%.([%w_]+)$")
		local in_team_match = section ~= nil and type(team_match[section]) == "table" and team_match[section][key] ~= nil
		T.ok(leaves[path] ~= nil or in_team_match, "ranges: " .. path .. " does not exist")
	end
	-- the same list every time
	local again = m:tunables()
	T.eq(#again, #list)
	for i = 1, #list do
		T.eq(again[i].path, list[i].path)
	end
end)

T.test("tunables: value follows the live config, default stays the shipped default", function()
	local m = api.new({ ball = { gravity = 11 } })
	local function find(path)
		for _, t in ipairs(m:tunables()) do
			if t.path == path then
				return t
			end
		end
	end
	T.eq(find("ball.gravity").value, 11)
	T.eq(find("ball.gravity").default, defaults.ball.gravity)
	T.ok(m:set_tuning("ball.gravity", 7))
	T.eq(find("ball.gravity").value, 7)
	T.eq(find("ball.gravity").default, defaults.ball.gravity)
	T.eq(find("ball.bounce_restitution").max, 1)
	T.eq(find("ball.bounce_restitution").min, 0)
	T.eq(find("sandbox.ball_spawn_y").min, -65, "a declared signed range")
	T.eq(find("keeper.react_ticks_1").whole, true)
	T.eq(find("keeper.getup_ticks_10").whole, true)
	T.eq(find("keeper.spring_ticks").whole, true)
	T.eq(find("sim.hz"), nil)
end)

T.test("tunables: every one accepts its default, its min and its max, and the sim survives them", function()
	local list = api.new():tunables()
	for _, edge in ipairs({ "default", "min", "max" }) do
		local m = api.new(nil, { seed = 3 })
		for _, t in ipairs(list) do
			local ok, err = m:set_tuning(t.path, t[edge])
			T.ok(ok, t.path .. " = " .. edge .. ": " .. tostring(err))
		end
		if edge == "default" then
			T.eq(m:hash(), api.new(nil, { seed = 3 }):hash(), "writing the defaults changes nothing")
		end
		-- play through it: nothing may turn non-finite or throw
		for i = 1, 240 do
			m:step({ { mx = (i % 90 < 45) and 1 or -1, my = (i % 50 < 25) and 1 or 0, kick = i % 40 < 20, reset = i % 97 == 0 } })
		end
		local ok, why = S.check_plain(m:state())
		T.ok(ok, edge .. ": " .. tostring(why))
	end
	-- one at a time as well: each value alone at its extremes
	for _, t in ipairs(list) do
		for _, edge in ipairs({ "min", "max" }) do
			local m = api.new(nil, { seed = 4 })
			T.ok(m:set_tuning(t.path, t[edge]))
			for i = 1, 60 do
				m:step({ { mx = 1, my = 0, kick = i % 30 < 12 } })
			end
			local ok, why = S.check_plain(m:state())
			T.ok(ok, t.path .. " at " .. edge .. ": " .. tostring(why))
		end
	end
end)

T.test("snapshot, restore and hash", function()
	local m = api.new(nil, { seed = 9 })
	for i = 1, 100 do
		m:step({ { mx = 1, my = 0, kick = i > 60 and i < 90 } })
	end
	local snap = m:snapshot()
	local h = m:hash()
	local ok, why = S.check_plain(snap)
	T.ok(ok, why)
	T.ne(snap, m:state(), "a copy, not the live state")
	local future = {}
	for i = 1, 150 do
		m:step({ { mx = 1, my = (i % 30 < 15) and 1 or -1 } })
		future[i] = m:hash()
	end
	T.ne(m:hash(), h)
	local old_state = m:state()
	T.eq(m:restore(snap), true)
	T.eq(m:hash(), h)
	T.eq(m:state().tick, 100)
	T.ne(m:state(), old_state, "restore replaces the state table")
	T.ne(m:state(), snap, "and never adopts the snapshot itself")
	for i = 1, 150 do
		m:step({ { mx = 1, my = (i % 30 < 15) and 1 or -1 } })
		T.eq(m:hash(), future[i], "tick " .. i)
	end
	-- the snapshot can be used again, and tuning is part of it
	T.ok(m:set_tuning("ball.gravity", 20))
	T.ok(m:restore(snap))
	T.eq(m:config().ball.gravity, defaults.ball.gravity)
	T.eq(m:hash(), h)
	-- junk is refused
	local bad, err = m:restore("nope")
	T.eq(bad, false)
	T.eq(type(err), "string")
	T.eq((m:restore({})), false)
	T.eq(m:hash(), h)
end)

T.test("the boundary file is plain Lua that needs only match.config and match.sim", function()
	local src = read_file("match/api.lua")
	local code = src:gsub("%-%-[^\n]*", "") -- without the comments
	local n = 0
	for name in code:gmatch('require%("([^"]+)"%)') do
		n = n + 1
		T.ok(name:match("^match%.config%.") or name:match("^match%.sim%."), "requires " .. name)
	end
	T.gt(n, 2)
	T.eq(select(2, code:gsub("require", "")), n, "every require is a literal string")
	for _, ns in ipairs({ "go", "msg", "vmath", "sys", "gui", "render", "socket", "timer", "sound", "hash" }) do
		T.no(code:find("[^%w_.:]" .. ns .. "%s*[%.(]"), "engine call: " .. ns)
	end
	T.no(code:find("[^%w_.]os%."), "no os.*")
	T.no(code:find("[^%w_.]io%."), "no io.*")
	T.no(code:find("math%.random"), "no math.random")
	-- the contract is written down in it
	for _, word in ipairs({ "INPUT FRAME", "EVENTS", "COORDINATES", "DETERMINISM", '"kick"', '"save"', '"catch"', '"goal"', '"reset"', '"throw"', '"dive"', "mx, my", "8", "held_by" }) do
		T.ok(src:find(word, 1, true), "api.lua documents " .. word)
	end
end)

T.test("the tuning declarations are plain data", function()
	local ok, why = S.check_plain(tuning)
	T.ok(ok, why)
	for path, r in pairs(tuning.ranges) do
		T.eq(#r, 3, path)
		T.lt(r[1], r[2], path)
		T.gt(r[3], 0, path)
	end
end)

----------------------------------------------------------------------------
-- Overrides are validated before anything is created
----------------------------------------------------------------------------

-- api.new must refuse the overrides with a message naming `needle`.
local function rejected(overrides, needle)
	local m, message, errors = api.new(overrides, { seed = 1 })
	T.eq(m, nil, needle .. ": a match was created")
	T.eq(type(message), "string")
	T.eq(type(errors), "table")
	T.ok(message:find(needle, 1, true), "message '" .. message .. "' does not mention " .. needle)
	local ok, list = api.check_overrides(overrides)
	T.eq(ok, false)
	T.eq(#list, #errors)
	return errors
end

T.test("api.new: values that are not finite numbers never reach the state", function()
	rejected({ ball = { radius = "0.11" } }, "not a finite number: ball.radius")
	rejected({ ball = { gravity = "9.81" } }, "ball.gravity") -- no silent string arithmetic
	rejected({ kick = { power_speed = "32" } }, "kick.power_speed")
	rejected({ keeper = { hold_sure_1 = "16" } }, "keeper.hold_sure_1")
	rejected({ ball = { gravity = 0 / 0 } }, "not a finite number: ball.gravity")
	rejected({ player = { top_speed = math.huge } }, "player.top_speed")
	rejected({ pitch = { length = -math.huge } }, "pitch.length")
	rejected({ sandbox = { player_spawn_x = 0 / 0 } }, "sandbox.player_spawn_x")
	rejected({ attrs = { default = { passing = 0 / 0 } } }, "attrs.default.passing")
	rejected({ kick = { cooldown_ticks = math.huge } }, "kick.cooldown_ticks")
	rejected({ ball = { radius = true } }, "ball.radius")
	rejected({ ball = { radius = {} } }, "ball.radius")
	rejected({ ball = { radius = function() end } }, "ball.radius")
end)

T.test("api.new: wrong shapes, unknown keys and functions are refused", function()
	rejected({ ball = "round" }, "must be a table: ball")
	rejected({ attrs = { default = 3 } }, "must be a table: attrs.default")
	rejected({ junk = function() end }, "unknown key: junk")
	rejected({ player = { topspeed = 9 } }, "unknown key: player.topspeed") -- a typo
	rejected({ plyer = { top_speed = 9 } }, "unknown key: plyer")
	rejected({ [1] = 5 }, "keys must be strings")
	rejected(setmetatable({}, { __index = function() return 1 end }), "metatable")
	-- every problem is reported, not just the first
	local errors = rejected({ ball = { gravity = "x", radius = 0 / 0 }, nope = 1 }, "ball.gravity")
	T.eq(#errors, 3)
end)

T.test("api.new: the tunable contract applies to overrides too", function()
	rejected({ ball = { gravity = 100 } }, "out of range")
	rejected({ ball = { gravity = 0 } }, "out of range") -- the floor that keeps the ball playable
	rejected({ kick = { hold_ticks = 2.5 } }, "must be a whole number: kick.hold_ticks")
	rejected({ kick = { hold_ticks = 1 } }, "out of range") -- at 1 no press could be a pass
	for _, key in ipairs({ "tap_ticks", "max_charge_ticks", "power_curve", "speed_min", "speed_max", "loft_base", "loft_power" }) do
		rejected({ kick = { [key] = 1 } }, "unknown key: kick." .. key) -- the power-charge knobs are gone
	end
	for _, key in ipairs({ "lift", "dip", "curl" }) do
		rejected({ aftertouch = { [key] = 1 } }, "unknown key: aftertouch." .. key) -- the rate knobs are gone
	end
	for _, key in ipairs({ "lift_max", "shot_aim", "shot_top", "shot_aim_margin" }) do
		rejected({ aftertouch = { [key] = 1 } }, "unknown key: aftertouch." .. key) -- no lift on the stick since plan 19
	end
	rejected({ kick = { power_loft = 0.17 } }, "unknown key: kick.power_loft") -- how high a kick goes is where he stands
	rejected({ aftertouch = { tap_scale = 1.5 } }, "out of range")
	rejected({ keeper = { active = 0.5 } }, "whole number")
	rejected({ ball = { bounce_restitution = 1.5 } }, "out of range")
	-- the locked values: the rate is fixed, slots and seed have their own limits
	rejected({ sim = { hz = 120 } }, "locked: sim.hz")
	rejected({ sim = { slots = 1e12 } }, "out of range")
	rejected({ sim = { slots = 0 } }, "out of range")
	rejected({ sim = { slots = 1.5 } }, "whole number")
	rejected({ sim = { seed = -1 } }, "out of range")
	-- and what is inside the contract is accepted
	local m = assert(api.new({ sim = { hz = 60, slots = 2, seed = 77 }, ball = { gravity = 12 }, walls = { active = 0 }, keeper = { active = 0 } }))
	T.eq(#m:state().pads, 2)
	T.eq(m:config().walls.active, 0)
	local same = api.new(nil, { seed = 77 }):state().rng
	T.eq(m:state().rng.s1, same.s1, "sim.seed in the overrides seeds the generator like opts.seed")
	T.eq(m:state().rng.s2, same.s2)
	T.eq(api.check_overrides(nil), true)
	T.eq(api.check_overrides({}), true)
	T.eq((api.check_overrides("nope")), false)
	local none, why = api.new(nil, { mode = "league" })
	T.eq(none, nil)
	T.ok(why:find("unknown mode", 1, true))
	T.eq(api.new(nil, { mode = "sandbox" }):state().mode, "sandbox")
end)

T.test("api.new: every shipped default, alone and all together, is a valid override", function()
	T.ok(api.new(api.defaults()))
	for path, value in pairs(numeric_leaves(defaults)) do
		local over, t = {}, nil
		t = over
		local parts = {}
		for part in path:gmatch("[^.]+") do
			parts[#parts + 1] = part
		end
		for i = 1, #parts - 1 do
			t[parts[i]] = {}
			t = t[parts[i]]
		end
		t[parts[#parts]] = value
		local ok, errors = api.check_overrides(over)
		T.ok(ok, path .. ": " .. tostring(errors and errors[1]))
	end
	-- a created match holds plain finite data only
	local ok, why = S.check_plain(api.new({ ball = { gravity = 12 } }):state())
	T.ok(ok, why)
end)

----------------------------------------------------------------------------
-- Restore checks what it is given
----------------------------------------------------------------------------

T.test("restore: a hollow or damaged snapshot is refused and the match carries on", function()
	local m = api.new(nil, { seed = 9 })
	for i = 1, 80 do
		m:step({ { mx = 1, my = 0, kick = i > 50 and i < 70 } })
	end
	local before = m:hash()
	local state = m:state()
	local function refused(snap, label)
		local ok, why = m:restore(snap)
		T.eq(ok, false, label)
		T.eq(type(why), "string", label)
		T.eq(m:state(), state, label .. ": the live state was replaced")
		T.eq(m:hash(), before, label .. ": something changed")
	end
	refused(nil, "nil")
	refused("x", "a string")
	refused({}, "an empty table")
	refused({ tick = 1 }, "only a tick")
	refused({ tick = 1, cfg = {} }, "a tick and an empty config") -- used to be accepted, then crashed in step
	local function damaged(label, break_it)
		local snap = m:snapshot()
		break_it(snap)
		refused(snap, label)
	end
	damaged("no events", function(s) s.events = nil end)
	damaged("no ball", function(s) s.ball = nil end)
	damaged("ball without x", function(s) s.ball.x = nil end)
	damaged("NaN in the ball", function(s) s.ball.vx = 0 / 0 end)
	damaged("no players", function(s) s.players = {} end)
	damaged("a player without a facing", function(s) s.players[1].fx = nil end)
	damaged("a keeper without hands", function(s) s.players[2].hand_z = nil end)
	damaged("a player from before the two kicks", function(s) s.players[1].kick_spent = nil end)
	damaged("a player from before the stand after a shot", function(s) s.players[1].watch_ticks = nil end)
	damaged("a swing that is neither kick", function(s) s.players[1].swing_kind = 0.5 end)
	damaged("aftertouch for neither kick", function(s) s.ball.at_kind = "half" end)
	damaged("aftertouch with a power number", function(s) s.ball.at_kind = nil; s.ball.at_power = 1 end)
	damaged("a ball from before aftertouch kept count of its curl", function(s) s.ball.at_curl = nil end)
	damaged("a ball from before the punt's lift", function(s) s.ball.lift = nil end)
	damaged("a ball from before the shot's flight plan", function(s) s.ball.fly_n = nil end)
	damaged("a flight plan that is not a number", function(s) s.ball.fly_h = 0 / 0 end)
	damaged("aftertouch curl that is not a number", function(s) s.ball.at_curl = 0 / 0 end)
	damaged("no pads", function(s) s.pads = {} end)
	damaged("no rng", function(s) s.rng = { s1 = 1 } end)
	damaged("no dt", function(s) s.dt = nil end)
	damaged("no stats", function(s) s.stats = {} end)
	damaged("no geometry", function(s) s.geom = nil end)
	damaged("a config with a hole", function(s) s.cfg.ball.gravity = nil end)
	damaged("a config with a string", function(s) s.cfg.keeper.hold_sure_1 = "16" end)
	damaged("another build's layout", function(s) s.format = s.format + 1 end)
	damaged("an unknown mode", function(s) s.mode = "league" end)
	-- still alive, and a good snapshot still works
	for _ = 1, 30 do
		m:step({ { mx = 1, my = 0 } })
	end
	local snap = m:snapshot()
	local h = m:hash()
	m:step()
	T.eq(m:restore(snap), true)
	T.eq(m:hash(), h)
end)

T.test("restore: keep_tuning replays the same moment with the values tuned since", function()
	local m = api.new(nil, { seed = 9 })
	for _ = 1, 40 do
		m:step({ { mx = 1, my = 0 } })
	end
	local snap = m:snapshot()
	local px = m:state().players[1].x
	T.ok(m:set_tuning("ball.gravity", 20))
	T.ok(m:set_tuning("pitch.length", 120))
	for _ = 1, 10 do
		m:step({ { mx = 1, my = 0 } })
	end
	T.eq(m:restore(snap, { keep_tuning = true }), true)
	T.eq(m:state().tick, 40, "back at the snapshot")
	T.eq(m:state().players[1].x, px)
	T.eq(m:config().ball.gravity, 20, "with today's tuning")
	T.eq(m:state().geom.half_length, 60, "and what is derived from it")
	T.eq(snap.cfg.ball.gravity, defaults.ball.gravity, "the snapshot itself is untouched")
	-- a plain restore brings the snapshot's config back
	T.eq(m:restore(snap), true)
	T.eq(m:config().ball.gravity, defaults.ball.gravity)
	T.eq(m:state().geom.half_length, defaults.pitch.length / 2)
end)

----------------------------------------------------------------------------
-- Tuning cannot strand anything
----------------------------------------------------------------------------

T.test("set_tuning: shrinking the pitch never leaves the keeper, the player or the ball outside the walls", function()
	local m = api.new(nil, { seed = 3 })
	for _ = 1, 30 do
		m:step()
	end
	T.ok(m:set_tuning("pitch.length", 20))
	local st = m:state()
	local k, g = st.players[2], st.geom
	T.lt(math.abs(k.x), g.wall_x, "inside the new walls at once")
	T.lt(k.x, g.half_length, "on his set position in front of the new goal line")
	-- the player (spawned at x = 22.125) and the ball (at x = 28.125) too, before any step
	T.le(st.players[1].x, g.wall_x - st.cfg.player.body_radius)
	T.le(st.ball.x, g.wall_x - st.cfg.ball.radius)
	T.gt(st.ball.x, g.half_length, "brought to the wall, not respawned")
	for _ = 1, 120 do
		m:step({ { mx = 1, my = 0 } })
		T.le(math.abs(st.players[1].x), g.wall_x)
		T.le(math.abs(k.x), g.wall_x)
	end
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("set_tuning: gravity has a floor, so a lofted ball always comes down", function()
	local m = api.new()
	local ok, why = m:set_tuning("ball.gravity", 0)
	T.eq(ok, false)
	T.ok(why:find("out of range", 1, true))
	T.eq(m:set_tuning("ball.gravity", 0.5), false)
	T.eq(m:set_tuning("ball.gravity", 2), true)
end)

T.test("result: reset_in counts down the respawn after a goal", function()
	local m = api.new({ keeper = { active = 0 } }, { seed = 2 })
	T.eq(m:result().reset_in, 0)
	local st = m:state()
	-- (test scaffolding: roll the ball into the empty goal)
	st.ball.x, st.ball.y, st.ball.vx = st.geom.half_length - 1, 0, 12
	local scored
	for i = 1, 30 do
		for _, e in ipairs(m:step()) do
			if e.type == "goal" then
				scored = i
			end
		end
		if scored then
			break
		end
	end
	T.ok(scored, "it went in")
	local delay = m:config().sandbox.goal_reset_ticks
	T.eq(m:result().reset_in, delay)
	m:step()
	T.eq(m:result().reset_in, delay - 1)
	for _ = 1, delay - 1 do
		m:step()
	end
	T.eq(m:result().reset_in, 0)
	T.eq(m:result().resets, 1)
	T.eq(m:result().goals, 1)
end)
