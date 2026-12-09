-- Wall ends (cfg.ends.kind_N = 1): a wall on the goal line with the goal
-- painted on it; railing ends (kind 2) further down. The ball comes straight back off it; a strike inside the
-- paint is a goal; nothing gets through it; a ball over it is out.
-- See _plans/15-playground-pitch.md.
local T = require("test.harness")
local S = require("test.support")
local util = require("match.sim.util")
local world = require("match.sim.world")
local pitch = require("match.sim.pitch")
local api = require("match.api")
local venues = require("match.config.venues")
local Session = require("test.support.session")

local EPS = 1e-9

-- Top end a wall, keeper off, no respawns: ball physics only.
local WALL = {
	ends = { kind_2 = 1 },
	keeper = { active = 0 },
	sandbox = { goal_reset_ticks = 1000000, dead_reset_ticks = 1000000 },
}
local STRAIGHT = util.deep_merge(WALL, { ball = { gravity = 0, air_drag = 0, curl_strength = 0 } })

local function wall_world(extra)
	return S.world(util.deep_merge(WALL, extra or {}))
end

local function shoot(st, x, y, z, vx, vy, vz, spin)
	S.shoot(st, x, y, z, vx, vy, vz, spin)
	st.sandbox.reset_timer = 0
	st.sandbox.dead_ticks = 0
end

-- Step until the ball has come back off the wall (or n ticks), checking every
-- tick that its centre never got closer to the wall than its radius.
local function into_wall(st, n)
	local r, hl = st.cfg.ball.radius, st.geom.half_length
	local worst = -math.huge
	local log = S.step(st, n or 120, {}, function(s)
		if s.ball.z + r < s.geom.end_wall_height and s.ball.x < hl then
			worst = math.max(worst, s.ball.x)
		end
		return s.ball.vx < 0
	end)
	T.le(worst, hl - r + EPS, "ball centre got inside the wall")
	return log
end

----------------------------------------------------------------------------
-- geometry
----------------------------------------------------------------------------

T.test("geometry: a wall end has no net and stops things on the goal line; the other end is unchanged", function()
	local st = wall_world()
	local g, hl = st.geom, st.geom.half_length
	local top, bottom = g.goals[2], g.goals[1]
	T.eq(top.kind, pitch.WALL)
	T.eq(top.plane, hl)
	T.eq(top.back, hl)
	T.eq(top.back_x, hl)
	T.eq(top.stop, hl)
	T.eq(bottom.kind, pitch.NET)
	T.eq(bottom.stop, g.wall_x)
	T.eq(bottom.back, hl + g.goal_depth)
	T.eq(g.end_wall_height, st.cfg.ends.wall_height)
	local lo, hi = pitch.x_range(g, 0.1, false)
	T.eq(lo, -math.huge, "a net end with walls off stops nothing")
	T.eq(hi, hl - 0.1)
end)

T.test("geometry: the wall counts as netting for the helpers, with no woodwork and no goal box", function()
	local st = wall_world()
	local g = st.geom
	local w, hl = g.goals[2], g.half_length
	T.ok(pitch.net_between(g, w, hl - 1, 0, 0.5, hl + 1, 0, 0.5), "through the wall")
	T.no(pitch.net_between(g, w, hl - 1, 0, 0.5, hl - 0.2, 0, 0.5), "short of it")
	T.no(pitch.net_between(g, w, hl - 1, 0, g.end_wall_height + 1, hl + 1, 0, g.end_wall_height + 1), "over the top")
	T.no(pitch.wood_between(g, w, hl - 1, g.post_y, 0.5, hl + 1, g.post_y, 0.5))
	T.no(pitch.touches_frame(g, w, hl, g.post_y, 0.5, 1))
	T.no(pitch.in_goal_box(g, w, hl + 0.5, 0, 0.5))
end)

----------------------------------------------------------------------------
-- the ball off the wall
----------------------------------------------------------------------------

T.test("ball: rolled into the painted goal it is a goal and drops dead against the wall", function()
	local st = wall_world()
	local hl, r = st.geom.half_length, st.cfg.ball.radius
	shoot(st, hl - 6, 1.0, 0, 12, 0, 0)
	local log = into_wall(st)
	local goal = S.find(log, "goal")
	T.ok(goal, "no goal")
	T.eq(goal.goal, 2)
	T.near(goal.y, 1.0, 1e-6)
	T.eq(st.ball.in_goal, 2)
	local wall = S.find(log, "wall")
	T.ok(wall, "no wall event")
	T.eq(wall.goal, 2)
	T.eq(st.ball.vx, 0, "it stays against the wall")
	T.eq(st.ball.vy, 0)
	T.near(st.ball.x, hl - r, 1e-9)
	T.near(st.ball.y, 1.0, 1e-6, "where it met the wall")
	-- the goal event comes before the thud
	local gi, wi
	for i, e in ipairs(log) do
		if e.type == "goal" and not gi then
			gi = i
		elseif e.type == "wall" and not wi then
			wi = i
		end
	end
	T.lt(gi, wi)
	T.le(st.ball.x, hl - r + EPS)
end)

T.test("ball: a goal in the air drops dead and falls to the ground at the foot of the paint", function()
	local st = wall_world({ ball = { curl_strength = 0 } })
	local hl, r, g = st.geom.half_length, st.cfg.ball.radius, st.geom
	-- struck hard and rising, across the goal, into the top half of the paint:
	-- its rise is sized to the gravity so it would top out a quarter of the
	-- way again beyond the wall (about 1.8 m up when it gets there)
	local t = 8 / 28
	shoot(st, hl - 8, -2, 0.3, 28, 1.5, 1.25 * st.cfg.ball.gravity * t, 20)
	local log = S.step(st, 30, {}, function(s)
		return s.ball.in_goal ~= 0
	end)
	local goal = S.find(log, "goal")
	T.ok(goal, "no goal")
	T.gt(goal.z, 0.5, "it scored in the air")
	T.eq(st.ball.vx, 0)
	T.eq(st.ball.vy, 0)
	T.le(st.ball.vz, 0, "no longer rising")
	T.eq(st.ball.spin, 0)
	local y = st.ball.y
	-- it falls (bouncing on the ground as any ball does) and settles at the foot of the wall
	S.step(st, 240, {})
	T.near(st.ball.x, hl - r, 1e-9, "against the wall")
	T.near(st.ball.y, y, 1e-9, "straight down")
	T.eq(st.ball.z, 0)
	T.eq(st.ball.in_goal, 2)
	T.ok(math.abs(y) < g.post_y)
end)

T.test("ball: ends.goal_keep 1 brings a goal back off the wall like any other ball", function()
	local st = wall_world({ ends = { goal_keep = 1, wall_restitution = 0.5, wall_friction = 0 } })
	local hl = st.geom.half_length
	shoot(st, hl - 6, 1.0, 0, 12, 0, 0)
	local log = into_wall(st)
	T.eq(S.count(log, "goal"), 1)
	T.lt(st.ball.vx, 0, "it came back")
	T.near(st.ball.y, 1.0, 1e-6, "straight back along its line")
end)

T.test("ball: the rebound keeps restitution of its speed into the wall and loses friction along it", function()
	local st = S.world(util.deep_merge(STRAIGHT, { ball = { spin_decay = 0 }, ends = { wall_restitution = 0.5, wall_friction = 0.2, wall_spin_loss = 0.25 } }))
	local hl = st.geom.half_length
	-- in the air (no gravity), well wide of the paint
	shoot(st, hl - 3, 8, 1.0, 20, 4, 1, 10)
	local log = into_wall(st)
	T.eq(S.count(log, "goal"), 0)
	T.near(st.ball.vx, -10, 1e-9)
	T.near(st.ball.vy, 3.2, 1e-9)
	T.near(st.ball.vz, 0.8, 1e-9)
	T.near(st.ball.spin, 7.5, 1e-9)
	T.eq(st.ball.rebound, 1)
	T.eq(st.ball.in_goal, 0)
end)

T.test("ball: the goal call follows the middle of the paint, exactly where the ball meets the wall", function()
	-- fast diagonal shots that meet the wall just inside and just outside a
	-- painted post, and just under and just over the painted bar
	local st0 = S.world(STRAIGHT)
	local g, r, hl = st0.geom, st0.cfg.ball.radius, st0.geom.half_length
	local cases = {
		{ y = g.post_y - 0.01, zc = 1.0, goal = true },
		{ y = g.post_y + 0.01, zc = 1.0, goal = false },
		{ y = -g.post_y + 0.01, zc = 1.0, goal = true },
		{ y = -g.post_y - 0.01, zc = 1.0, goal = false },
		{ y = 0, zc = g.top - 0.01, goal = true },
		{ y = 0, zc = g.top + 0.01, goal = false },
	}
	for _, c in ipairs(cases) do
		for _, speed in ipairs({ 5, 18, 34 }) do
			local st = S.world(STRAIGHT)
			-- come in at about 30 degrees, from 7 m out
			local vx, vy = speed * 0.866, speed * 0.5
			local t = 7 / vx
			shoot(st, hl - r - 7, c.y - vy * t, c.zc - r, vx, vy, 0)
			local log = into_wall(st)
			local name = ("y=%.3f zc=%.3f speed=%g"):format(c.y, c.zc, speed)
			T.eq(S.count(log, "goal") == 1, c.goal, name)
			local w = S.find(log, "wall")
			T.ok(w, name .. ": no wall event")
			T.near(w.y, c.y, 1e-6, name .. ": where it met the wall")
			T.near(w.z + r, c.zc, 1e-6, name)
		end
	end
end)

T.test("ball: nothing gets through the wall, at any speed, angle or height under its top", function()
	local st = S.world(util.deep_merge(WALL, { ball = { max_speed = 60 } }))
	local hl, r = st.geom.half_length, st.cfg.ball.radius
	local n = 0
	for speed = 2, 60, 4.5 do
		for a = -80, 80, 16 do
			for _, vz in ipairs({ 0, 3, 9 }) do
				local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
				shoot(st, hl - 3, 0, 0, speed * c, speed * s, vz)
				local over = false
				S.step(st, 90, {}, function(x)
					if x.ball.z + r >= x.geom.end_wall_height then
						over = true
					end
					if not over then
						T.le(x.ball.x, hl - r + EPS, ("speed %g angle %d vz %g"):format(speed, a, vz))
					end
					return x.ball.vx < 0
				end)
				n = n + 1
			end
		end
	end
	T.gt(n, 100)
end)

T.test("ball: over the top of the wall it is out, and the sandbox brings it straight back", function()
	local st = wall_world({ ends = { wall_height = 2.0 }, ball = { air_drag = 0, curl_strength = 0 } })
	local hl = st.geom.half_length
	-- at the top of its flight as it passes over the wall (5.6 m up with
	-- gravity 25: well clear of 2 m)
	shoot(st, hl - 8, 0, 0, 12, 0, st.cfg.ball.gravity * 8 / 12)
	local log = S.step(st, 240, {}, function(s)
		return S.find(s.events, "reset") ~= nil
	end)
	T.eq(S.count(log, "wall"), 0, "it hit the wall")
	T.eq(S.count(log, "goal"), 0)
	local reset = S.find(log, "reset")
	T.ok(reset, "no respawn")
	T.eq(reset.reason, "bounds")
end)

T.test("ball: a slow ball against the wall makes no event and comes to rest against it", function()
	local st = wall_world()
	local hl, r = st.geom.half_length, st.cfg.ball.radius
	shoot(st, hl - r - 0.05, 6, 0, 0.6, 0, 0)
	local log = S.step(st, 120)
	T.eq(S.count(log, "wall"), 0)
	T.le(st.ball.x, hl - r + EPS)
end)

----------------------------------------------------------------------------
-- players, dribbling, keeper
----------------------------------------------------------------------------

T.test("player: he cannot run through the wall, including straight at the painted goal", function()
	local st = wall_world()
	local p = st.players[1]
	local hl, body = st.geom.half_length, st.cfg.player.body_radius
	for _, y in ipairs({ 0, st.geom.post_y, 9 }) do
		p.x, p.y = hl - 3, y
		S.step(st, 60, { { mx = 1, my = 0 } })
		T.near(p.x, hl - body, 1e-9, "held at the wall")
		T.eq(p.vx, 0, "reports that he is pinned")
	end
end)

T.test("dribble: carried into the wall the ball is never pushed through; walked into the paint it is a goal, as into a net", function()
	for _, c in ipairs({ { y = 0, goal = true }, { y = 9, goal = false } }) do
		local st = wall_world()
		local p, b = st.players[1], st.ball
		local hl, r = st.geom.half_length, st.cfg.ball.radius
		p.x, p.y, p.dir, p.fx, p.fy = hl - 8, c.y, 1, 1, 0
		shoot(st, hl - 7.4, c.y, 0, 0, 0, 0)
		S.step(st, 180, { { mx = 1, my = 0 } }, function(s)
			T.le(s.ball.x, hl - r + EPS)
		end)
		T.eq(b.in_goal == 2, c.goal, "y = " .. c.y)
	end
end)

----------------------------------------------------------------------------
-- venues, determinism
----------------------------------------------------------------------------

T.test("venues: every venue is a set of overrides api.new accepts", function()
	for _, name in ipairs({ "stadium", "playground" }) do
		local m, err = api.new(util.deep_copy(venues[name]), { seed = 1 })
		T.ok(m, name .. ": " .. tostring(err))
	end
	local m = api.new(util.deep_copy(venues.playground), { seed = 1 })
	local g = m:state().geom
	T.eq(g.goals[1].kind, pitch.RAIL)
	T.eq(g.goals[2].kind, pitch.WALL)
end)

-- A venue is only a pitch and a backdrop (the owner's rule): every config
-- value outside the pitch size, the ends and the sandbox spawn points is the
-- stadium's, so the ball and the players behave the same in every venue.
local VENUE_MAY = {
	pitch = { length = true, width = true },
	ends = "all",
	sandbox = { ball_spawn_x = true, ball_spawn_y = true, player_spawn_x = true, player_spawn_y = true },
}

T.test("venues: a venue changes only the pitch size, the ends and the spawn points", function()
	local base = api.new(nil, { seed = 1 }):config()
	for _, name in ipairs(util.sorted_keys(venues)) do
		local cfg = api.new(util.deep_copy(venues[name]), { seed = 1 }):config()
		for _, sec in ipairs(util.sorted_keys(base)) do
			local may = VENUE_MAY[sec]
			if may ~= "all" then
				local a, b = base[sec], cfg[sec]
				if type(a) == "table" then
					for _, k in ipairs(util.sorted_keys(a)) do
						if not (may and may[k]) then
							T.eq(util.hash(b[k]), util.hash(a[k]), name .. ": " .. sec .. "." .. tostring(k) .. " differs from the stadium")
						end
					end
				else
					T.eq(b, a, name .. ": " .. sec)
				end
			end
		end
	end
end)

T.test("venues: away from the ends the playground plays exactly as a plain pitch of its size", function()
	-- the same pitch with net goals at both ends: identical ball and player
	-- every tick while play stays in the middle (the ends are the one difference)
	local nets = util.deep_merge(util.deep_copy(venues.playground), { ends = { kind_1 = 0, kind_2 = 0 } })
	local a = api.new(util.deep_copy(venues.playground), { seed = 3 })
	local b = api.new(nets, { seed = 3 })
	local frames = {}
	for t = 1, 240 do
		-- run about with the ball and pass it across the pitch (not toward an end)
		local mx = (t <= 30) and 1 or 0 -- (mx, my) are pitch axes: first run up onto the ball
		local my = (t <= 30) and 0 or ((t % 80 < 40) and 1 or -1) -- then across the pitch, side to side
		frames[t] = { { mx = mx, my = my, kick = (t % 70) >= 60 and (t % 70) < 63 } }
	end
	for t = 1, 240 do
		a:step(frames[t])
		b:step(frames[t])
		local sa, sb = a:state(), b:state()
		T.ok(math.abs(sa.ball.x) < sa.geom.half_length - 3, "the script reached an end; shorten it")
		T.eq(sa.ball.x, sb.ball.x, "ball x at tick " .. t)
		T.eq(sa.ball.y, sb.ball.y, "ball y at tick " .. t)
		T.eq(sa.ball.z, sb.ball.z, "ball z at tick " .. t)
		for i = 1, #sa.players do
			T.eq(sa.players[i].x, sb.players[i].x, "player " .. i .. " x at tick " .. t)
			T.eq(sa.players[i].y, sb.players[i].y, "player " .. i .. " y at tick " .. t)
		end
	end
end)

T.test("venues: a playground session is repeatable, and resumes the same from a snapshot", function()
	local opts = { seed = 11, ticks = 3000, every = 1000, overrides = venues.playground }
	local a = Session.run(opts)
	local b = Session.run(opts)
	T.eq(string.format("%.0f", a.final), string.format("%.0f", b.final))
	T.gt((a.counts.wall or 0) + (a.counts.goal or 0), 0, "the bot never reached a wall")
	-- snapshot half way, play on, restore, play on again
	local snap, bot
	local first = Session.run({
		seed = 11,
		ticks = 1500,
		overrides = venues.playground,
		on_tick = function(m, tick)
			if tick == 1500 then
				snap = m:snapshot()
			end
		end,
	})
	bot = util.deep_copy(first.bot)
	local m = first.match
	local rest1 = Session.run({ seed = 11, ticks = 1500, match = m, bot = util.deep_copy(bot) })
	T.ok(m:restore(snap))
	local rest2 = Session.run({ seed = 11, ticks = 1500, match = m, bot = util.deep_copy(bot) })
	T.eq(string.format("%.0f", rest1.final), string.format("%.0f", rest2.final))
end)

T.test("ends.kind changed live: the geometry follows and a ball behind the new wall is brought back", function()
	local st = S.world({ keeper = { active = 0 } })
	local hl = st.geom.half_length
	shoot(st, hl + 1.0, 0.5, 0, 0, 0, 0) -- in the net
	T.ok(world.tune(st, "ends", "kind_2", 1))
	T.eq(st.geom.goals[2].kind, pitch.WALL)
	T.le(st.ball.x, hl - st.cfg.ball.radius + EPS)
end)

----------------------------------------------------------------------------
-- railing ends (kind 2)
----------------------------------------------------------------------------

local RAIL = {
	ends = { kind_2 = 2 },
	keeper = { active = 0 },
	sandbox = { goal_reset_ticks = 1000000, dead_reset_ticks = 1000000 },
}
local RAIL_STRAIGHT = util.deep_merge(RAIL, { ball = { gravity = 0, air_drag = 0, curl_strength = 0, spin_decay = 0 } })

-- Step until the ball comes back off the railing (or n ticks), checking that
-- it never gets through the bars below the top rail.
local function into_rail(st, n)
	local r, hl = st.cfg.ball.radius, st.geom.half_length
	local log = S.step(st, n or 120, {}, function(s)
		if s.ball.z + r < s.geom.top then
			T.le(s.ball.x, hl - r + EPS, "through the railing")
		end
		return s.ball.vx < 0
	end)
	return log
end

local function parts(log, ev_type)
	local out = {}
	for _, e in ipairs(log) do
		if e.type == ev_type then
			out[#out + 1] = e.part or "?"
		end
	end
	return table.concat(out, " ")
end

T.test("railing: geometry and helpers: bars are netting, posts and the whole top rail are woodwork", function()
	local st = S.world(RAIL)
	local g, hl = st.geom, st.geom.half_length
	local w = g.goals[2]
	T.eq(w.kind, pitch.RAIL)
	T.eq(w.stop, hl)
	T.eq(pitch.end_height(g, w), g.top)
	T.ok(pitch.net_between(g, w, hl - 1, 0, 1, hl + 1, 0, 1), "through the bars")
	T.no(pitch.net_between(g, w, hl - 1, 0, g.top + 0.5, hl + 1, 0, g.top + 0.5), "over the top rail")
	T.ok(pitch.wood_between(g, w, hl - 1, g.post_y, 1, hl + 1, g.post_y, 1), "a post")
	T.ok(pitch.wood_between(g, w, hl - 1, 9, g.top, hl + 1, 9, g.top), "the top rail outside the goal")
	T.ok(pitch.touches_frame(g, w, hl - 0.1, 9, g.top, 0.17), "the top rail outside the goal")
	T.no(pitch.in_goal_box(g, w, hl + 0.5, 0, 0.5))
end)

T.test("railing: rolled at the bars between the posts it is a goal, and comes back off them deader than off the wall", function()
	local st = S.world(util.deep_merge(RAIL_STRAIGHT, { ends = { rail_restitution = 0.4, rail_friction = 0.3, rail_spin_loss = 0.5, goal_keep = 1 } }))
	local hl = st.geom.half_length
	shoot(st, hl - 5, 1.5, 0.5, 10, 1, 0, 8)
	local log = into_rail(st)
	T.eq(S.count(log, "goal"), 1)
	T.eq(st.ball.in_goal, 2)
	T.eq(parts(log, "wall"), "railing")
	T.near(st.ball.vx, -4, 1e-9)
	T.near(st.ball.vy, 0.7, 1e-9)
	T.near(st.ball.spin, 4, 1e-9)
end)

T.test("railing: a goal drops dead at the foot of the bars", function()
	local st = S.world(util.deep_merge(RAIL, { ball = { curl_strength = 0 } }))
	local hl, r = st.geom.half_length, st.cfg.ball.radius
	shoot(st, hl - 6, 1.5, 0.4, 20, 1, 2, 8)
	S.step(st, 20, {}, function(s)
		return s.ball.in_goal ~= 0
	end)
	T.eq(st.ball.in_goal, 2)
	T.eq(st.ball.vx, 0)
	T.eq(st.ball.vy, 0)
	local y = st.ball.y
	S.step(st, 240, {})
	T.near(st.ball.x, hl - r, 1e-9)
	T.near(st.ball.y, y, 1e-9)
	T.eq(st.ball.z, 0)
end)

T.test("railing: wide of the posts it is no goal; a post and the bar play like woodwork", function()
	local st0 = S.world(RAIL_STRAIGHT)
	local g, r, hl = st0.geom, st0.cfg.ball.radius, st0.geom.half_length
	-- wide
	local st = S.world(RAIL_STRAIGHT)
	shoot(st, hl - 5, g.post_y + 1, 0.5, 10, 0, 0)
	local log = into_rail(st)
	T.eq(S.count(log, "goal"), 0)
	T.eq(parts(log, "wall"), "railing")
	-- dead centre of a post: straight back, as off a post
	st = S.world(RAIL_STRAIGHT)
	shoot(st, hl - 5, g.post_y, 0.5, 10, 0, 0)
	log = into_rail(st)
	T.eq(S.count(log, "goal"), 0)
	T.eq(parts(log, "post"), "post")
	T.near(st.ball.vx, -10 * st.cfg.ball.post_restitution, 1e-9)
	-- the bar (top rail between the posts), struck dead centre
	st = S.world(RAIL_STRAIGHT)
	shoot(st, hl - 5, 0, g.top - r, 10, 0, 0)
	log = into_rail(st)
	T.eq(S.count(log, "goal"), 0)
	T.eq(parts(log, "post"), "bar")
	-- the top rail outside the goal
	st = S.world(RAIL_STRAIGHT)
	shoot(st, hl - 5, 9, g.top - r, 10, 0, 0)
	log = into_rail(st)
	T.eq(S.count(log, "post"), 0)
	T.eq(parts(log, "wall"), "railing")
	T.lt(st.ball.vx, 0)
end)

T.test("railing: nothing gets through the bars below the top rail, at any speed or angle", function()
	local st = S.world(RAIL)
	local hl, r = st.geom.half_length, st.cfg.ball.radius
	local n = 0
	for speed = 2, 60, 4.5 do
		for a = -80, 80, 16 do
			for _, vz in ipairs({ 0, 2, 4 }) do
				local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
				shoot(st, hl - 3, 0, 0, speed * c, speed * s, vz)
				local over = false
				S.step(st, 90, {}, function(x)
					if x.ball.z + r >= x.geom.top then
						over = true
					end
					if not over then
						T.le(x.ball.x, hl - r + EPS, ("speed %g angle %d vz %g"):format(speed, a, vz))
					end
					return x.ball.vx < 0
				end)
				n = n + 1
			end
		end
	end
	T.gt(n, 100)
end)

T.test("railing: over it the ball is out at once, into the street", function()
	local st = S.world(util.deep_merge(RAIL, { ball = { air_drag = 0, curl_strength = 0 } }))
	local hl = st.geom.half_length
	-- at the top of its flight as it passes over the top rail (5.6 m up with
	-- gravity 25: well clear of it)
	shoot(st, hl - 8, 0, 0, 12, 0, st.cfg.ball.gravity * 8 / 12)
	local log = S.step(st, 240, {}, function(s)
		return S.find(s.events, "reset") ~= nil
	end)
	T.eq(S.count(log, "goal"), 0)
	local reset = S.find(log, "reset")
	T.ok(reset, "no respawn")
	T.eq(reset.reason, "bounds")
end)

T.test("railing: players stop at it; walked into the goal it is a goal, carried into the bars wide it is not", function()
	for _, c in ipairs({ { y = 0, goal = true }, { y = 9, goal = false }, { y = nil, goal = false } }) do
		local st = S.world(RAIL)
		local p, b = st.players[1], st.ball
		local hl, r = st.geom.half_length, st.cfg.ball.radius
		local y = c.y or st.geom.post_y
		p.x, p.y, p.dir, p.fx, p.fy = hl - 8, y, 1, 1, 0
		shoot(st, hl - 7.4, y, 0, 0, 0, 0)
		S.step(st, 180, { { mx = 1, my = 0 } }, function(s)
			T.le(s.ball.x, hl - r + EPS)
			T.le(p.x, hl - st.cfg.player.body_radius + EPS)
		end)
		if c.y then
			T.eq(b.in_goal == 2, c.goal, "y = " .. tostring(c.y))
		end
	end
end)

