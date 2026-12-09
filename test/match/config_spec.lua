local T = require("test.harness")
local S = require("test.support")
local defaults = require("match.config.defaults")
local attrs = require("match.sim.attrs")
local pitch = require("match.sim.pitch")
local player = require("match.sim.player")
local kick = require("match.sim.kick")

T.test("defaults: plain data with every section of the brief", function()
	local ok, why = S.check_plain(defaults)
	T.ok(ok, why)
	for _, section in ipairs({ "sim", "pitch", "ball", "player", "dribble", "kick", "aftertouch", "keeper", "sandbox", "penalty", "attrs" }) do
		T.eq(type(defaults[section]), "table", section)
		T.ok(next(defaults[section]) ~= nil, section .. " is empty")
	end
end)

T.test("defaults: one pace only, so there are no acceleration, turn-speed or turn-delay knobs", function()
	local p = defaults.player
	for _, key in ipairs({ "accel", "turn_keep_45", "turn_keep_90", "turn_keep_135", "turn_keep_180" }) do
		T.eq(p[key], nil, key)
	end
	T.eq(p.turn_rate, nil)
	T.eq(p.turn_ticks, nil)
end)

T.test("defaults: restitution and friction fractions are fractions", function()
	local b, w = defaults.ball, defaults.walls
	local list = { b.bounce_restitution, b.bounce_grip_max, b.bounce_spin_loss, b.post_restitution, b.post_friction, b.net_restitution, b.net_friction, b.curl_ground_factor, w.restitution, w.friction }
	T.eq(#list, 10, "every one of them exists")
	for _, v in ipairs(list) do
		T.ok(v >= 0 and v <= 1)
	end
	T.lt(b.net_restitution, b.post_restitution, "the net absorbs, the post rebounds")
	for _, v in pairs(defaults.attrs.default) do
		T.ok(v >= 0 and v <= 1)
	end
end)

T.test("attrs.get: the player's own value, else the default, clamped to 0..1", function()
	local cfg = S.config()
	local d = cfg.attrs.default.passing
	T.eq(type(d), "number")
	T.ne(d, 0.5, "set-up: not the value a name nobody knows gives")
	T.eq(attrs.get(cfg, { passing = 0.8 }, "passing"), 0.8)
	T.eq(attrs.get(cfg, { passing = 3 }, "passing"), 1, "clamped")
	T.eq(attrs.get(cfg, { passing = -3 }, "passing"), 0, "clamped")
	T.eq(attrs.get(cfg, {}, "passing"), d, "missing attribute uses the default")
	T.eq(attrs.get(cfg, nil, "passing"), d)
	T.eq(attrs.get(cfg, { passing = 0 / 0 }, "passing"), d, "NaN uses the default")
	T.eq(attrs.get(cfg, {}, "no_such_attr"), 0.5)
	-- shots kept before the rename hold the shooting rating as "power"
	T.eq(attrs.get(cfg, { power = 0.8 }, "shooting"), 0.8)
	T.eq(attrs.get(cfg, { power = 0.8, shooting = 0.2 }, "shooting"), 0.2)
end)

T.test("pitch.derive: lines, goals and walls", function()
	local cfg = S.config()
	local g = pitch.derive(cfg)
	local pc = cfg.pitch
	T.eq(g.half_length, 45)
	T.eq(g.half_width, 34)
	T.eq(g.wall_x, 45 + pc.margin)
	T.eq(g.wall_y, 34 + pc.margin)
	T.near(g.post_y, 5.68, 1e-12) -- 5.5 + post_radius 0.18
	T.near(g.net_y, 5.68, 1e-12) -- the side netting runs along the middle of the posts
	T.near(g.pole_y, 6.58, 1e-12) -- poles pole_out (0.9) outside each post
	T.near(g.top, 3.35, 1e-12)
	T.eq(g.goal_half_width, 5.5)
	T.eq(g.goal_depth, 0.9)
	T.eq(#g.goals, 2)
	T.eq(g.goals[1].side, -1)
	T.eq(g.goals[2].side, 1)
	T.eq(g.goals[1].line_x, -45)
	T.eq(g.goals[2].line_x, 45)
	T.near(g.goals[2].plane, 45.06, 1e-12)
	T.eq(g.goals[2].back, 45 + pc.goal_depth)
	T.eq(g.goals[2].back_x, 45 + pc.goal_depth)
	T.eq(g.goals[1].back_x, -(45 + pc.goal_depth))
	T.ne(g.goals[1], g.goals[2])
	-- markings (plan 10): every distance along the pitch is 0.75 of real
	-- football (box 16.5 m, spot 11 m, goal area 5.5 m), widths are real
	T.eq(g.penalty_area_x, 45 - 12.375)
	T.eq(g.penalty_spot_x, 45 - 8.25)
	T.eq(g.goal_area_x, 45 - 4.125)
	T.eq(g.penalty_area_half_width, 20.16)
	T.eq(g.goal_area_half_width, 9.16)
	-- the circle and the arcs are ovals: 0.75 as long along the pitch as across
	T.eq(pc.oval_along, 0.75)
	T.near(g.centre_circle_rx, 9.15 * 0.75, 1e-12)
	T.eq(g.centre_circle_ry, 9.15)
	T.near(g.penalty_arc_rx, 9.15 * 0.75, 1e-12)
	T.eq(g.penalty_arc_ry, 9.15)
	T.near(g.corner_arc_rx, 0.75, 1e-12)
	T.eq(g.corner_arc_ry, 1)
	-- the penalty arc meets the box line at the same share of its oval as a
	-- real one (5.5 m in front of the spot, radius 9.15) meets its circle
	T.near((g.penalty_spot_x - g.penalty_area_x) / g.penalty_arc_rx, 5.5 / 9.15, 1e-12)
	local ok, why = S.check_plain(g)
	T.ok(ok, why)
end)

T.test("pitch.derive: follows the config and never builds an inside-out pitch", function()
	local g = pitch.derive(S.config({ pitch = { length = 60, width = 40, goal_width = 5, bar_height = 2, goal_depth = 1.5, margin = 3 } }))
	T.eq(g.half_length, 30)
	T.eq(g.half_width, 20)
	T.eq(g.wall_x, 33)
	T.near(g.post_y, 2.68, 1e-12)
	T.near(g.top, 2.18, 1e-12)
	T.eq(g.goals[2].back, 31.5)
	-- the ovals follow their knobs, and are never flat or inside out
	g = pitch.derive(S.config({ pitch = { centre_circle_radius = 8, oval_along = 1 } }))
	T.eq(g.centre_circle_rx, 8)
	T.eq(g.centre_circle_ry, 8)
	g = pitch.derive(S.config({ pitch = { oval_along = -1 } }))
	T.gt(g.centre_circle_rx, 0)
	T.gt(g.corner_arc_rx, 0)
	-- a run-off smaller than the net is widened so the walls clear it
	g = pitch.derive(S.config({ pitch = { margin = 0 } }))
	T.gt(g.wall_x, g.goals[2].back + 2 * defaults.ball.radius)
	g = pitch.derive(S.config({ pitch = { length = 0, width = -5, goal_width = 0, post_radius = 0, bar_height = 0, goal_depth = 0 } }))
	local ok, why = S.check_plain(g)
	T.ok(ok, why)
	T.gt(g.half_length, 0)
	T.gt(g.half_width, 0)
	T.gt(g.goals[2].back, g.half_length)
	T.gt(g.top, 0)
end)

T.test("pitch helpers", function()
	local g = pitch.derive(S.config())
	T.eq(pitch.goal_index(-1), 1)
	T.eq(pitch.goal_index(1), 2)
	T.eq(pitch.in_play(g, 0, 0), true)
	T.eq(pitch.in_play(g, 45, 34), true)
	T.eq(pitch.in_play(g, 45.1, 0), false)
	T.eq(pitch.in_play(g, 0, -34.1), false)
	T.eq(pitch.in_goal_box(g, g.goals[2], 45.5, 0, 1), true)
	T.eq(pitch.in_goal_box(g, g.goals[2], 44.5, 0, 1), false, "in front of the line")
	T.eq(pitch.in_goal_box(g, g.goals[2], 45.5, 6, 1), false, "outside the post")
	T.eq(pitch.in_goal_box(g, g.goals[2], 45.5, 5.3, 3), true, "inside the bigger goal, under the bar")
	T.eq(pitch.in_goal_box(g, g.goals[2], 45.5, 0, 3.4), false, "above the bar")
	T.eq(pitch.in_goal_box(g, g.goals[2], 46.5, 0, 1), false, "behind the net (0.9 m deep)")
	T.eq(pitch.in_goal_box(g, g.goals[1], -45.5, 0, 1), true)
	T.eq(pitch.in_goal_box(g, g.goals[1], 45.5, 0, 1), false)
end)
