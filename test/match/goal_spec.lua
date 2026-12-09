-- Goal frame (posts, bar), net, goal detection and no-tunnelling sweeps.
local T = require("test.harness")
local S = require("test.support")
-- Ball and goal-frame physics only: the keeper is switched off for this whole
-- spec (the keeper has no spec of his own while his feel is being found, plan 64).
S = setmetatable({
	world = function(overrides, seed)
		return require("test.support").world(require("match.sim.util").deep_merge({ keeper = { active = 0 } }, overrides), seed)
	end,
}, { __index = S })
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local pitch = require("match.sim.pitch")
local rng = require("match.sim.rng")

local EPS = 1e-6

-- Straight-line shots: no gravity, drag or curl, and no automatic respawns.
local STRAIGHT = {
	ball = { gravity = 0, air_drag = 0, curl_strength = 0 },
	sandbox = { goal_reset_ticks = 1000000, dead_reset_ticks = 1000000 },
}
local NO_RESPAWN = { sandbox = { goal_reset_ticks = 1000000, dead_reset_ticks = 1000000 } }

local function names(log)
	local out = {}
	for _, e in ipairs(log) do
		out[#out + 1] = e.type .. (e.part and ("/" .. e.part) or "")
	end
	return table.concat(out, " ")
end

-- Put the ball somewhere fresh, as if the previous shot never happened.
local function shoot(st, x, y, z, vx, vy, vz, spin)
	S.shoot(st, x, y, z, vx, vy, vz, spin)
	st.sandbox.reset_timer = 0
	st.sandbox.dead_ticks = 0
end

-- How far off centre a ball meets a post or the bar for a glancing hit, the
-- same angle of contact for any ball size: 13/17 of the way from dead centre
-- to just missing it (0.13 m with the old 0.11 m ball).
local function glance(st)
	return (st.cfg.ball.radius + st.geom.post_radius) * 13 / 17
end

-- Is the ball centre inside the net volume of the goal at its end?
local function in_box(st)
	local b, g = st.ball, st.geom
	return pitch.in_goal_box(g, g.goals[pitch.goal_index(b.x)], b.x, b.y, b.z + st.cfg.ball.radius)
end

-- How far a ball inside the goal may push a panel of the net out past where
-- it hangs (plan 40, the net bulges): net_give_max, never less than
-- net_give; 0 when the net is a dead wall.
local function net_cap(st)
	local bc = st.cfg.ball
	local give = bc.net_give or 0
	if not (give > 0) then
		return 0
	end
	return math.max(bc.net_give_max or give, give)
end

-- After a goal the ball must stay inside the net: never further out past a
-- panel than the net can be pushed.
local function assert_netted(st, gi)
	local b, g, r = st.ball, st.geom, st.cfg.ball.radius
	local goal = g.goals[gi]
	local d = goal.side * b.x
	local cap = net_cap(st)
	T.ge(d, goal.plane + r - EPS, "came back out of the mouth")
	T.le(d, goal.back - r + cap + EPS, "through the back net")
	T.le(math.abs(b.y), g.net_y - r + cap + EPS, "through the side net")
	T.le(b.z + r, g.top - r + cap + EPS, "through the roof")
end

----------------------------------------------------------------------------
-- goal detection
----------------------------------------------------------------------------

-- A low, hard drive: the power kick's speed along the grass with a little
-- hop, so it skips and runs on into the net from 17.5 m.
local function drive(st)
	return kick.launch_speed(st.cfg, st.players[1], "power", "shot"), 2
end

T.test("a clean shot scores once, stays in the net, then the ball respawns", function()
	local st = S.world()
	local delay = st.cfg.sandbox.goal_reset_ticks
	local v, up = drive(st)
	S.shoot(st, st.geom.half_length - 17.5, 1, 0, v, 0, up)
	local goal_tick, reset_tick
	local log = S.step(st, 400, nil, function(s)
		if S.count(s.events, "goal") > 0 then
			goal_tick = s.tick
		elseif S.count(s.events, "reset") > 0 then
			reset_tick = s.tick
			return true
		elseif goal_tick then
			assert_netted(s, 2)
			T.eq(s.ball.in_goal, 2)
		end
	end)
	T.eq(S.count(log, "goal"), 1, names(log))
	local e = S.find(log, "goal")
	T.eq(e.goal, 2)
	T.gt(e.x - st.cfg.ball.radius, st.geom.goals[2].plane, "whole ball over the line")
	T.gt(e.speed, 10)
	T.eq(st.stats.goals, 1)
	T.eq(reset_tick - goal_tick, delay, "respawn delay is exact")
	T.eq(S.find(log, "reset").reason, "goal")
	T.eq(st.ball.x, st.cfg.sandbox.ball_spawn_x)
	T.eq(st.ball.y, st.cfg.sandbox.ball_spawn_y)
	T.eq(st.ball.in_goal, 0)
	T.eq(ball.speed(st.ball), 0)
	T.eq(st.stats.resets, 1)
	T.gt(S.count(log, "net"), 0, "it hit the netting")
end)

T.test("the goal at the other end works the same way", function()
	local st = S.world()
	local v, up = drive(st)
	S.shoot(st, -st.geom.half_length + 17.5, -1, 0, -v, 0, up)
	local log = S.step(st, 80, nil, function(s)
		if s.ball.in_goal ~= 0 then
			assert_netted(s, 1)
		end
	end)
	T.eq(S.count(log, "goal"), 1, names(log))
	T.eq(S.find(log, "goal").goal, 1)
	T.eq(st.ball.in_goal, 1)
	T.eq(st.stats.goals, 1)
end)

T.test("the whole ball must cross the whole line", function()
	local st = S.world(NO_RESPAWN)
	local plane, r = st.geom.goals[2].plane, st.cfg.ball.radius
	-- lying on the line, 1 cm short of being wholly over
	shoot(st, plane + r - 0.01, 0, 0, 0, 0, 0)
	local log = S.step(st, 120)
	T.eq(S.count(log, "goal"), 0)
	T.eq(st.ball.in_goal, 0)
	-- 1 cm further: goal
	shoot(st, plane + r + 0.01, 0, 0, 0, 0, 0)
	log = S.step(st, 2)
	T.eq(S.count(log, "goal"), 1)
	-- Rolls from 1.5 m out sized from the grass friction (closed form of
	-- decel = roll_decel + roll_drag * speed), so they stop where intended
	-- whatever the friction knobs are (plan 05 changed them).
	local c, k = st.cfg.ball.roll_decel, st.cfg.ball.roll_drag
	local function roll_dist(v)
		if k == 0 then
			return v * v / (2 * c)
		end
		return v / k - c / (k * k) * math.log(1 + k * v / c)
	end
	local function speed_for(dist)
		local lo, hi = 0, 60
		for _ = 1, 60 do
			local mid = (lo + hi) / 2
			if roll_dist(mid) < dist then
				lo = mid
			else
				hi = mid
			end
		end
		return lo
	end
	-- a slow roll that dies on the line (half a metre short of wholly over) is not a goal
	local x0 = st.geom.half_length - 1.5
	shoot(st, x0, 2, 0, speed_for(plane + r - 0.5 - x0), 0, 0)
	log = S.step(st, 400)
	T.eq(S.count(log, "goal"), 0)
	T.eq(ball.speed(st.ball), 0)
	T.gt(st.ball.x, x0 + 0.5)
	T.lt(st.ball.x, plane + r)
	-- a slightly firmer one creeps over (by about half a metre) and counts, exactly once
	shoot(st, x0, 2, 0, speed_for(plane + r + 0.5 - x0), 0, 0)
	log = S.step(st, 400)
	T.eq(S.count(log, "goal"), 1)
	T.gt(st.ball.x, plane + r)
end)

T.test("goals are counted once each, at any speed and any phase of the tick", function()
	local st = S.world(NO_RESPAWN)
	local goals = 0
	-- the run-up is measured to where the whole ball is over the line (it
	-- grows with the ball), and a slow ball starts no further out than three
	-- quarters of how far the grass lets it roll (closed form of decel =
	-- roll_decel + roll_drag * speed)
	local over = st.geom.goals[2].plane + st.cfg.ball.radius
	local c, k = st.cfg.ball.roll_decel, st.cfg.ball.roll_drag
	local function roll_dist(v)
		if k == 0 then
			return v * v / (2 * c)
		end
		return v / k - c / (k * k) * math.log(1 + k * v / c)
	end
	for _, speed in ipairs({ 6, 14, 22, 30, 34, 45, 60 }) do
		local run_up = math.min(0.25 * speed, 0.75 * roll_dist(speed))
		for phase = 0, 19 do
			-- shift the start so the ball meets the line at a different point of a tick
			local x = over - run_up - phase * speed / 60 / 20
			shoot(st, x, -2.5 + phase * 0.25, 0, speed, 0, 0.5)
			local log = S.step(st, 200, nil, function(s)
				if s.ball.in_goal ~= 0 then
					assert_netted(s, 2)
				end
			end)
			T.eq(S.count(log, "goal"), 1, "speed " .. speed .. " phase " .. phase .. ": " .. names(log))
			goals = goals + 1
			T.eq(st.stats.goals, goals)
		end
	end
end)

----------------------------------------------------------------------------
-- posts and bar
----------------------------------------------------------------------------

T.test("post: square on, the ball comes straight back out", function()
	local st = S.world()
	local py = st.geom.post_y
	for _, side in ipairs({ -1, 1 }) do
		shoot(st, st.geom.half_length - 12.5, side * py, 0, 30, 0, 0)
		local log = S.step(st, 60)
		T.eq(S.count(log, "post"), 1, names(log))
		local e = S.find(log, "post")
		T.eq(e.part, "post")
		T.eq(e.goal, 2)
		T.gt(e.speed, 20)
		T.eq(S.count(log, "goal"), 0)
		T.lt(st.ball.vx, 0)
		T.lt(st.ball.x, st.geom.half_length - 0.5)
		T.near(st.ball.y, side * py, 1e-6, "no sideways deflection")
	end
	T.eq(st.stats.woodwork, 2)
	T.eq(st.stats.goals, 0)
end)

T.test("post: in off the inside of the post", function()
	local st = S.world()
	local py = st.geom.post_y
	for _, side in ipairs({ -1, 1 }) do
		shoot(st, st.geom.half_length - 12.5, side * (py - glance(st)), 0, 30, 0, 0)
		local log = S.step(st, 80)
		T.eq(names(log):match("^post/post goal"), "post/post goal", names(log))
		T.eq(S.count(log, "goal"), 1)
		T.eq(st.ball.in_goal, 2)
		assert_netted(st, 2)
	end
end)

T.test("post: off the outside of the post and wide", function()
	local st = S.world()
	local py = st.geom.post_y
	for _, side in ipairs({ -1, 1 }) do
		shoot(st, st.geom.half_length - 12.5, side * (py + glance(st)), 0, 30, 0, 0)
		local log = S.step(st, 80, nil, function(s)
			T.no(in_box(s))
		end)
		T.eq(S.count(log, "post"), 1, names(log))
		T.eq(S.count(log, "goal"), 0)
		T.gt(side * st.ball.y, py + 1, "deflected away from goal")
	end
end)

T.test("just wide: no post, no net, no goal", function()
	local st = S.world()
	local g, r = st.geom, st.cfg.ball.radius
	local miss = g.post_y + g.post_radius + r + 0.02
	for _, speed in ipairs({ 12, 34, 60 }) do
		for _, side in ipairs({ -1, 1 }) do
			shoot(st, st.geom.half_length - 12.5, side * miss, 0, speed, 0, 0)
			local log = S.step(st, 120, nil, function(s)
				T.no(in_box(s))
			end)
			T.eq(S.count(log, "post"), 0, names(log))
			T.eq(S.count(log, "net"), 0, names(log))
			T.eq(S.count(log, "goal"), 0)
		end
	end
	T.eq(st.stats.goals, 0)
end)

T.test("just inside the post: a goal without touching it", function()
	local st = S.world()
	local g, r = st.geom, st.cfg.ball.radius
	local inside = g.post_y - g.post_radius - r - 0.02
	for _, side in ipairs({ -1, 1 }) do
		shoot(st, st.geom.half_length - 12.5, side * inside, 0, 34, 0, 0)
		local log = S.step(st, 30)
		T.eq(S.count(log, "post"), 0, names(log))
		T.eq(S.count(log, "goal"), 1)
	end
end)

-- A level drive at the bar from 1 m out; `offset` is the height of the ball
-- centre relative to the centre of the bar when it arrives.
local function drive_at_bar(st, offset, speed)
	local r = st.cfg.ball.radius
	local flight = 1 / speed
	local drop = 0.5 * st.cfg.ball.gravity * flight * flight
	shoot(st, st.geom.half_length - 1, 0.5, st.geom.top + offset - r + drop, speed, 0, 0)
end

T.test("bar: square on, it comes back out", function()
	local st = S.world(S.VACUUM)
	drive_at_bar(st, 0, 25)
	local log = S.step(st, 60)
	T.eq(S.find(log, "post").part, "bar", names(log))
	T.eq(S.count(log, "goal"), 0)
	T.lt(st.ball.x, st.geom.half_length - 0.5)
	T.eq(st.stats.woodwork, 1)
end)

T.test("bar: down off the underside and in", function()
	local st = S.world(S.VACUUM)
	drive_at_bar(st, -glance(st), 25)
	local log = S.step(st, 80)
	-- in off the bar (plan 37): driven down onto the grass just over the
	-- line (bar_in_land), it bounces up into the net and is wholly over then
	T.eq(names(log):match("^post/bar bounce goal"), "post/bar bounce goal", names(log))
	T.eq(S.count(log, "goal"), 1)
	T.eq(st.ball.in_goal, 2)
	assert_netted(st, 2)
end)

T.test("bar: clipping the top sends it over, not in", function()
	local st = S.world(S.VACUUM)
	drive_at_bar(st, glance(st), 25)
	local log = S.step(st, 300, nil, function(s)
		T.no(in_box(s))
	end)
	T.eq(S.find(log, "post").part, "bar", names(log))
	T.eq(S.count(log, "goal"), 0)
end)

T.test("over the bar: no goal, and a ball stuck on the roof net is respawned", function()
	local st = S.world(S.VACUUM)
	local g, r = st.geom, st.cfg.ball.radius
	drive_at_bar(st, g.post_radius + r + 0.03, 25)
	local log = S.step(st, 300, nil, function(s)
		T.no(in_box(s))
	end)
	T.eq(S.count(log, "post"), 0, names(log))
	T.eq(S.count(log, "goal"), 0)

	-- dropped gently onto the roof: it settles there, then counts as dead
	st = S.world()
	shoot(st, g.half_length + g.goal_depth * 0.5, 1, 5, 0.1, 0.2, 0)
	local settled_z
	log = S.step(st, 400, nil, function(s)
		T.no(in_box(s))
		if s.sandbox.dead_ticks > 5 then
			settled_z = s.ball.z
		end
		return S.count(s.events, "reset") > 0
	end)
	T.gt(S.count(log, "net"), 0, names(log))
	T.eq(S.count(log, "goal"), 0)
	T.near(settled_z, g.top, 1e-6, "its underside rests on the roof panel")
	T.eq(S.find(log, "reset").reason, "dead")
	T.eq(st.ball.x, st.cfg.sandbox.ball_spawn_x)
	T.eq(st.stats.goals, 0)
	T.eq(st.stats.resets, 1)
end)

----------------------------------------------------------------------------
-- net from the outside
----------------------------------------------------------------------------

T.test("side netting from outside: never through, never a goal", function()
	local st = S.world(NO_RESPAWN)
	local g, r = st.geom, st.cfg.ball.radius
	local hits = 0
	for _, speed in ipairs({ 5, 12, 25, 34, 50, 60 }) do
		for _, side in ipairs({ -1, 1 }) do
			for phase = 0, 9 do
				for _, angle in ipairs({ -60, -30, 0, 30, 60 }) do
					for _, height in ipairs({ 0, 1.2, 2.2 }) do
						-- aim at a point on the panel, approaching from outside at `angle` off square
						local tx = g.half_length + 0.3 + (phase * 0.37) % (g.goal_depth - 0.4)
						local a = math.rad(angle)
						local dx, dy = math.sin(a), -side * math.cos(a)
						local dist = 4 + phase * speed / 60 / 10
						shoot(st, tx - dx * dist, side * g.post_y - dy * dist, height, speed * dx, speed * dy, 0)
						local log = S.step(st, 70, nil, function(s)
							T.no(in_box(s), "inside the net")
							T.eq(s.ball.in_goal, 0)
						end)
						T.eq(S.count(log, "goal"), 0)
						hits = hits + S.count(log, "net")
						-- it ends outside the net, its own radius clear of it: beside
						-- the side panel, behind the back net (rolled on round the
						-- corner), or back out in front of the goal (off a pole or
						-- the outside of a post)
						local out = math.abs(st.ball.y) - g.net_y
						local past = st.ball.x - (g.half_length + g.goal_depth)
						if st.ball.x <= g.half_length then
							T.no(in_box(st), "ended inside the net")
						elseif past > 0 and out > 0 then
							T.ge(math.sqrt(past * past + out * out), r - EPS, "ended in the corner of the netting")
						elseif past > 0 then
							T.ge(past, r - EPS, "ended in the back netting")
						else
							T.ge(out, r - EPS, "ended on the wrong side of the panel")
						end
					end
				end
			end
		end
	end
	-- about half of the 1800 shots: the poles (plan 36) stand in front of the
	-- panel and turn the rest away first
	T.gt(hits, 800, "many of those shots really did hit the netting")
	T.eq(st.stats.goals, 0)
end)

T.test("back net from behind and roof from above: never through", function()
	local st = S.world(NO_RESPAWN)
	local g = st.geom
	for _, speed in ipairs({ 6, 20, 34, 60 }) do
		for phase = 0, 9 do
			-- from behind the goal, back toward the pitch
			shoot(st, g.half_length + 3.9 + phase * speed / 60 / 10, -3 + phase * 0.6, 0.2 + (phase % 4) * 0.5, -speed, 0.4 * speed * ((phase % 3) - 1), 0)
			local log = S.step(st, 60, nil, function(s)
				T.no(in_box(s), "through the back net")
			end)
			T.eq(S.count(log, "goal"), 0)
			-- straight down on to the roof
			shoot(st, g.half_length + 0.3 + (phase * 0.17) % (g.goal_depth - 0.4), -3.3 + phase * 0.7, 6 + phase * speed / 60 / 10, 0, 0, -speed)
			log = S.step(st, 60, nil, function(s)
				T.no(in_box(s), "through the roof")
			end)
			T.eq(S.count(log, "goal"), 0)
			T.gt(S.count(log, "net"), 0)
		end
	end
	T.eq(st.stats.goals, 0)
end)

T.test("the net kills the shot: it drops inside instead of bouncing out", function()
	local st = S.world(NO_RESPAWN)
	shoot(st, st.geom.half_length - 12.5, 0.5, 0, 34, 3, 3)
	-- the net gives (plan 40): it stops the ball and carries it back to
	-- where it hangs, but never sends it back toward the pitch with more
	-- than a little of the shot's pace
	local netted, back_pace = false, 0
	local log = S.step(st, 200, nil, function(s)
		if S.count(s.events, "net") > 0 then
			netted = true
		end
		if netted and -s.ball.vx > back_pace then
			back_pace = -s.ball.vx
		end
		if s.ball.in_goal ~= 0 then
			assert_netted(s, 2)
		end
	end)
	T.eq(S.count(log, "goal"), 1)
	T.ok(netted, names(log))
	T.lt(back_pace, 34 * 0.15, "it never comes back out at any real pace")
	T.lt(ball.speed(st.ball), 0.01)
	T.eq(st.ball.z, 0)
end)

----------------------------------------------------------------------------
-- the poles behind the goal (plan 36)
----------------------------------------------------------------------------

T.test("poles: the ball and a player meet the poles behind each goal where the sim has them; a ball over the top flies on", function()
	for gi = 1, 2 do
		local st = S.world(STRAIGHT)
		local g, r = st.geom, st.cfg.ball.radius
		local goal = g.goals[gi]
		T.gt(goal.pole_h, 0, "the shipped goals have poles")
		st.players[1].x, st.players[1].y = 0, 0
		for _, side in ipairs({ -1, 1 }) do
			-- square at the pole from outside the goal, at knee height
			shoot(st, goal.pole_x, side * (g.pole_y + 3), 0.5, 0, -side * 20, 0)
			local log = S.step(st, 40, nil, function(s)
				local dx, dy = s.ball.x - goal.pole_x, s.ball.y - side * g.pole_y
				T.ge(math.sqrt(dx * dx + dy * dy), r + g.pole_radius - EPS, "never into the pole")
			end)
			T.eq(S.count(log, "pole"), 1, names(log))
			T.gt(side * st.ball.vy, 0, "back off it")
			-- the same, just over its top: untouched
			shoot(st, goal.pole_x, side * (g.pole_y + 3), goal.pole_h + 0.05, 0, -side * 20, 0)
			log = S.step(st, 30)
			T.eq(S.count(log, "pole"), 0, names(log))
		end
		-- a player running square into a pole is held up against it
		st = S.world()
		local body = st.cfg.player.body_radius
		st.players[1].x, st.players[1].y = goal.pole_x, g.pole_y + 4
		S.step(st, 60, { { mx = 0, my = -1 } }, function(s)
			local p = s.players[1]
			local dx, dy = p.x - goal.pole_x, p.y - g.pole_y
			T.ge(math.sqrt(dx * dx + dy * dy), body + g.pole_radius - 1e-9, "never into the pole")
		end)
		T.near(st.players[1].y, g.pole_y + body + g.pole_radius, 1e-6, "held up against it")
	end
	-- pole_radius 0: no poles, the same ball runs on past where they stood
	local st = S.world({ ball = STRAIGHT.ball, sandbox = STRAIGHT.sandbox, pitch = { pole_radius = 0 } })
	local g = st.geom
	T.eq(g.goals[1].pole_h, 0)
	shoot(st, g.goals[1].pole_x, g.pole_y + 3, 0.5, 0, -20, 0)
	local log = S.step(st, 20)
	T.eq(S.count(log, "pole"), 0, names(log))
	T.lt(st.ball.y, g.pole_y - 1, "on past")
end)

----------------------------------------------------------------------------
-- randomised straight-line sweep against an independent geometric oracle
----------------------------------------------------------------------------

-- Smallest distance from a point to the middle line of the frame. Written
-- from the geometry (plan 33), not from pitch.lua: two posts from the grass
-- up to bar_height at y = +-post_y, the bar at z = top between the inner
-- faces (+-goal_half_width), and at each top corner a quarter circle of
-- radius post_radius around the mouth's corner (+-goal_half_width,
-- bar_height) joining them.
local function frame_distance(g, x, y, zc)
	local lx, py, top = g.half_length, g.post_y, g.top
	local hw, bh, pr = g.goal_half_width, g.bar_height, g.post_radius
	local dx = x - lx
	local best = math.huge
	local function at(qy, qz)
		local dy, dz = y - qy, zc - qz
		best = math.min(best, math.sqrt(dx * dx + dy * dy + dz * dz))
	end
	local qz = math.max(0, math.min(bh, zc))
	for side = -1, 1, 2 do
		at(side * py, qz) -- post
		-- the bend: the arc point in the same direction from the corner, or
		-- its nearer end
		local cy, cz = side * y - hw, zc - bh
		if cy > 0 and cz > 0 then
			local d = math.sqrt(cy * cy + cz * cz)
			at(side * (hw + cy / d * pr), bh + cz / d * pr)
		end
	end
	at(math.max(-hw, math.min(hw, y)), top) -- bar
	return best
end

T.test("sweep: thousands of straight shots at the frame agree with pure geometry", function()
	local st = S.world(STRAIGHT)
	local g, r = st.geom, st.cfg.ball.radius
	local R = r + g.post_radius
	local dice = rng.new(4242)
	-- the player stands in the other half, out of every shot's way
	st.players[1].x, st.players[1].y = -g.half_length * 0.5, 0
	local counts = { ["in"] = 0, out = 0, frame = 0, close = 0 }
	for _, speed in ipairs({ 8, 15, 25, 34, 45, 60 }) do
		for _ = 1, 350 do
			-- origin in front of the goal, target on the plane of the goal line
			local ox = rng.range(dice, g.half_length - 26.5, g.half_length - 3.5)
			local oy = rng.range(dice, -18, 18)
			local oz = rng.range(dice, r, 3) -- centre height
			local ty, tz
			local pick = rng.float(dice)
			if pick < 0.4 then -- around a post
				ty = (rng.float(dice) < 0.5 and -1 or 1) * (g.post_y + rng.range(dice, -0.45, 0.45))
				tz = rng.range(dice, r, g.top + 0.5)
			elseif pick < 0.7 then -- around the bar
				ty = rng.range(dice, -g.post_y - 0.5, g.post_y + 0.5)
				tz = g.top + rng.range(dice, -0.45, 0.45)
			else -- anywhere near the goal
				ty = rng.range(dice, -g.post_y - 2, g.post_y + 2)
				tz = rng.range(dice, r, g.top + 1.5)
			end
			local dx, dy, dz = g.half_length - ox, ty - oy, tz - oz
			local len = math.sqrt(dx * dx + dy * dy + dz * dz)
			dx, dy, dz = dx / len, dy / len, dz / len

			-- oracle: closest approach of the straight path to the frame
			local closest = math.huge
			for i = -200, 200 do
				local t = len + i * 0.002 / dx
				closest = math.min(closest, frame_distance(g, ox + dx * t, oy + dy * t, oz + dz * t))
			end
			local kind
			if closest < R - 0.02 then
				kind = "frame"
			elseif closest <= R + 0.02 then
				kind = "close" -- too near to call; only the invariants apply
			elseif math.abs(ty) < g.post_y and tz < g.top then
				kind = "in"
			else
				kind = "out"
			end
			counts[kind] = counts[kind] + 1

			shoot(st, ox, oy, oz - r, speed * dx, speed * dy, speed * dz)
			local ticks = math.ceil((len / speed + 0.5) * 60)
			local label = string.format("%s shot at %g m/s from (%.3f, %.3f, %.3f) to (%.3f, %.3f)", kind, speed, ox, oy, oz, ty, tz)
			local log = S.step(st, ticks, nil, function(s)
				local inside = in_box(s)
				if s.ball.in_goal ~= 0 then
					assert_netted(s, 2)
				elseif inside then
					-- between the line and "wholly over" is fine; deeper is not
					T.le(s.ball.x - r, g.goals[2].plane, label .. ": in the net without a goal")
				end
				if kind == "out" then
					T.no(inside, label .. ": got inside the net")
				end
				-- the oracle only describes the first pass: stop at the first
				-- wall or pole (the poles behind the goal, plan 36)
				return S.count(s.events, "wall") > 0 or S.count(s.events, "pole") > 0
			end)
			local goals = S.count(log, "goal")
			T.le(goals, 1, label)
			if kind == "out" then
				T.eq(goals, 0, label .. ": " .. names(log))
				T.eq(S.count(log, "post"), 0, label .. ": " .. names(log))
			elseif kind == "frame" then
				T.gt(S.count(log, "post"), 0, label .. ": passed through the frame: " .. names(log))
			elseif kind == "in" then
				T.eq(S.count(log, "post"), 0, label .. ": " .. names(log))
				if math.abs(ty) < g.post_y - 0.6 then
					T.eq(goals, 1, label .. ": " .. names(log))
				end
			end
		end
	end
	-- the sample really covered every case
	for kind, n in pairs(counts) do
		T.gt(n, 40, kind .. " shots")
	end
end)
