-- Regression tests for the round 1 review of the simulation. Each test fails
-- on the code as it stood before the fix it guards: bodies that stopped being
-- solid during a touch cooldown, a keeper who reached through the netting,
-- sweep steps wider than the radii they protect, and physics rules no test
-- exercised. Round 2 added: a parry that left the ball pressed into the side
-- netting and on its way through it, and a throw aimed at an onrushing
-- attacker.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local api = require("match.api")
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local keeper = require("match.sim.keeper")
local pitch = require("match.sim.pitch")
local util = require("match.sim.util")
local player = require("match.sim.player")

local NO_KICK_ERROR = { kick = { error_base = 0, error_control = 0 } }

-- A sandbox with the human parked out of the way and the ball lying at
-- (bx, by) long enough for the keeper to take up his position.
local function scene(bx, by, overrides, seed)
	local st = S.world(overrides, seed)
	st.players[1].x, st.players[1].y = -40, 30
	ball.place(st.ball, bx, by, 0)
	S.step(st, 140)
	return st, st.players[2], st.ball
end

-- True when the ball's centre is inside the net box of goal 2.
local function in_net(st)
	local b, g = st.ball, st.geom
	return pitch.in_goal_box(g, g.goals[2], b.x, b.y, b.z + st.cfg.ball.radius)
end

----------------------------------------------------------------------------
-- The keeper's body is solid on every tick
----------------------------------------------------------------------------

-- How deep the ball's centre is inside keeper k's body: 0 when it is clear
-- of him or just touching, 1 when it is on the line from his feet to his
-- hands (the capsule of keeper.lua's contact, radius body_radius + the
-- ball's).
local function depth_in(st, k)
	local b = st.ball
	local kr, r = st.cfg.keeper.body_radius, st.cfg.ball.radius
	local ax, ay, az = k.x, k.y, (k.feet_z or 0) + kr
	local sx, sy, sz = k.hand_x - ax, k.hand_y - ay, k.hand_z - az
	local cx, cy, cz = b.x - ax, b.y - ay, b.z + r - az
	local ss = sx * sx + sy * sy + sz * sz
	local t = 0
	if ss > 1e-12 then
		t = math.max(0, math.min(1, (cx * sx + cy * sy + cz * sz) / ss))
	end
	local dx, dy, dz = cx - sx * t, cy - sy * t, cz - sz * t
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	return math.max(0, 1 - d / (kr + r))
end

T.test("keeper: a throw blocked straight back at him never goes through him into the net", function()
	local blocks, bundled = 0, 0
	for seed = 1, 5 do
		-- real inputs only: tap a pass at the keeper, then run at him. (He is
		-- told to throw at his target whoever stands there, throw_clear_range
		-- = 0: this test is about his body, not about where he throws.)
		local m = api.new({ keeper = { throw_clear_range = 0 } }, { seed = seed })
		local st = m:state()
		local p, b, k = st.players[1], st.ball, st.players[2]
		p.x, p.y = st.geom.half_length - 22 + seed, 0
		ball.place(b, p.x + 0.8, 0, 0)
		local caught, thrown, blocked, after = false, false, false, nil
		local deepest, scored = 0, false
		for t = 1, 420 do
			local frame = { mx = 0, my = 0, kick = t <= 3 }
			if b.held_by ~= 0 then
				if p.x < k.x - 1.3 then
					frame.mx = 1 -- up to 1.3 m in front of him, then wait for the throw
				end
			elseif caught and not blocked then
				frame.mx = 1 -- and run into the throw. (Then he lets go of the
				-- stick: at plan 10's 12.7 m/s a runner who keeps charging on
				-- through the keeper bundles the ball past him off their two
				-- bodies, which is about the runner, not the keeper's body.)
			end
			m:step({ frame })
			-- his body is solid on every tick: once it has come back off the
			-- runner the ball is never deep inside him (it is put back on his
			-- surface the tick it meets him)
			if blocked and not scored and b.held_by == 0 then
				local d = depth_in(st, k)
				if d > deepest then
					deepest = d
				end
			end
			for _, e in ipairs(m:events()) do
				if blocked and after == nil and (e.type == "catch" or e.type == "save" or e.type == "goal") then
					after = e.type -- the first thing that happened to the blocked throw
				end
				if e.type == "catch" then
					caught = true
				elseif e.type == "throw" then
					thrown = true
				elseif e.type == "touch" and thrown then
					blocked = true
				elseif e.type == "goal" then
					scored = true
				end
			end
		end
		T.ok(thrown, "seed " .. seed .. ": he caught the pass and threw it out")
		if blocked then
			blocks = blocks + 1
			T.ok(after == "catch" or after == "save", "seed " .. seed .. ": he dealt with the ball coming back at him")
			T.lt(deepest, 0.5, "seed " .. seed .. ": the ball never went through him")
			-- With the 0.175 m ball (plan 18) a ball rattling between the two
			-- of them at arm's length can squirt out sideways past him and in
			-- (he parried it every time it came at him; with the 0.11 m ball
			-- these runs ended with it held or away up the pitch). That is the
			-- runner standing on him, which he does not let happen when he may
			-- choose where to throw (the next test), not his body letting it
			-- through.
			if scored then
				bundled = bundled + 1
			end
		end
	end
	T.ge(blocks, 3, "the scenario really did block his throw")
	T.lt(bundled, blocks, "and it is not bundled in every time")
end)

T.test("keeper: a ball played by someone else is stopped on every tick of his cooldown", function()
	for _, cooldown in ipairs({ 1, 8, 15, 29 }) do
		for _, speed in ipairs({ 12, 24 }) do
			local st, k, b = scene(40, 0)
			k.touch_cooldown = cooldown
			ball.place(b, k.x - 2.5, k.y, 0.9)
			ball.launch(b, speed, 0, 0, 0, 1) -- struck by player 1: a new ball to him
			local log = S.step(st, 25)
			local label = "cooldown " .. cooldown .. ", " .. speed .. " m/s"
			T.eq(S.count(log, "goal"), 0, label)
			T.no(in_net(st), label)
			-- standing: below his sure speed he always holds it, above his
			-- never speed it is always parried (plan 64)
			local sure, never = keeper.hold_speeds(st.cfg, k, 0)
			if speed <= sure then
				T.eq(S.count(log, "catch"), 1, label .. ": slow enough to hold")
			elseif speed >= never + 1 then
				T.ge(S.count(log, "save"), 1, label .. ": parried")
			else
				T.eq(S.count(log, "catch") + S.count(log, "save"), 1, label .. ": held or parried, by the odds")
			end
		end
	end
end)

T.test("keeper: the cooldown only stops him catching the ball he has just parried or thrown himself", function()
	local function run(last_touch, rebound, cooldown)
		local st, k, b = scene(40, 0)
		k.touch_cooldown = cooldown
		ball.place(b, k.x - 2.5, k.y, 0.9)
		ball.launch(b, 12, 0, 0, 0, last_touch)
		b.rebound = rebound
		local log = S.step(st, 25)
		T.eq(S.count(log, "goal"), 0)
		T.no(in_net(st), "never through him")
		return S.count(log, "catch"), S.count(log, "save")
	end
	local catches, saves = run(2, 0, 20) -- his own ball, straight back, inside the cooldown
	T.eq(catches, 0)
	T.ge(saves, 1, "it still bounces off him")
	catches = run(2, 1, 20) -- his own ball, but back off a post or wall: a new ball
	T.eq(catches, 1)
	catches = run(2, 0, 0) -- the cooldown has run out
	T.eq(catches, 1)
end)

T.test("keeper: a ball that drops back onto him while he is down rests there quietly", function()
	local st, k, b = scene(40, 0)
	local kr, r = st.cfg.keeper.body_radius, st.cfg.ball.radius
	-- lying at full stretch after a dive (test scaffolding: the pose is
	-- written directly; with no dive planned, k_phase 0, it stays as written)
	k.k_state, k.k_ticks = "down", 60
	k.k_ox, k.k_oy = k.x, k.y - 3
	k.hand_x, k.hand_y, k.hand_z, k.feet_z = k.x, k.y + 1.5, kr, 0
	-- the ball he has just parried himself, dropping back onto him (since plan
	-- 63 a soft ball someone else played that drops on him is held: his
	-- handling's odds are 1 at that pace)
	k.touch_cooldown = 60
	ball.place(b, k.x, k.y + 0.75, 2 * kr + 0.6)
	ball.launch(b, 0, 0, -2, 0, k.id)
	local log = S.step(st, 45)
	local x, y, z = b.x, b.y, b.z
	for _, e in ipairs(S.step(st, 10)) do
		log[#log + 1] = e
	end
	T.eq(S.count(log, "catch"), 0, "his own ball: not caught")
	local saves = S.count(log, "save")
	T.ok(saves <= 6, "it bounced on him a few times at most, not once a tick: " .. saves)
	T.gt(b.z, kr, "and came to rest on top of him")
	-- at rest: it has not moved for the last 10 ticks. What it is left with
	-- after a step is the one tick of gravity (ball.gravity * dt) that
	-- ball.step gives it after he has held it up, and nothing more.
	T.near(b.x, x, 1e-9)
	T.near(b.y, y, 1e-9)
	T.near(b.z, z, 1e-9)
	T.lt(b.vx * b.vx + b.vy * b.vy, 0.3 * 0.3)
	T.le(math.abs(b.vz), st.cfg.ball.gravity * st.dt + 1e-9)
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

----------------------------------------------------------------------------
-- An outfield player's body is solid to everything but the ball he has just
-- played
----------------------------------------------------------------------------

-- Player 2 m from the side wall, facing it, a power kick from a standstill.
local function wall_shot()
	local sc = Scenario.new({ overrides = NO_KICK_ERROR, seed = 3 })
	local g = sc.state.geom
	sc:place_player(0, g.wall_y - 2.0, 3)
	sc:place_ball(0, g.wall_y - 2.0 + 0.8)
	sc:power()
	return sc
end

T.test("player: the rebound of his own shot off a wall hits him, inside the kick cooldown", function()
	local sc = wall_shot()
	local k = sc:find("kick")
	T.ok(k, "he struck it")
	sc:wait(30)
	local w, t = sc:find("wall"), sc:touch("deflect")
	T.ok(w and t, "wall, then the ball came back onto him")
	T.gt(t.tick, w.tick)
	T.lt(t.tick - k.tick, sc.state.cfg.kick.cooldown_ticks, "well inside the old pass-through window")
	T.eq(t.kind, "deflect")
	for _, row in ipairs(sc.trace) do
		if row.tick > w.tick then
			T.gt(row.gap, 0.3, "tick " .. row.tick .. ": the ball is never deep inside his body")
			T.gt(row.by, row.py - 0.2, "tick " .. row.tick .. ": and never comes out behind him")
		end
	end
end)

T.test("player: a rebound off a post hits him too", function()
	local sc = Scenario.new({ overrides = util.deep_merge(NO_KICK_ERROR, { keeper = { active = 0 } }), seed = 3 })
	local g = sc.state.geom
	sc:place_player(g.half_length - 1.5, g.post_y, 1)
	sc:place_ball(g.half_length - 0.7, g.post_y)
	sc:finish() -- (this close, facing the goal line, the tap waits for a second tap: plan 67)
	local k = sc:find("kick")
	T.ok(k)
	sc:wait(20)
	local post, t = sc:find("post"), sc:touch("deflect")
	T.ok(post and t, "post, then back onto him")
	T.gt(t.tick, post.tick)
	T.lt(t.tick - k.tick, sc.state.cfg.kick.cooldown_ticks)
	for _, row in ipairs(sc.trace) do
		if row.tick > post.tick then
			T.gt(row.gap, 0.3, "tick " .. row.tick)
		end
	end
end)

T.test("player: the cooldown covers only the ball he has just played, while it leaves him", function()
	local function run(last_touch, rebound)
		local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 1.5, y = 0, z = 0.3, vx = -20 } })
		sc.player.touch_cooldown = 10
		sc.ball.last_touch = last_touch
		sc.ball.rebound = rebound
		sc:wait(4)
		return sc:find("touch")
	end
	local e = run(2, 0) -- someone else's ball
	T.ok(e, "another player's ball hits him")
	T.eq(e.kind, "deflect")
	e = run(1, 1) -- his own, back off the frame or a wall
	T.ok(e, "his own rebound hits him")
	T.eq(run(1, 0), nil, "the ball he has just played is left alone")
end)

T.test("player: his own kick from beside his body is not blocked by that body", function()
	-- the ball starts inside his body circle, behind his centre: it must leave
	-- through him exactly as before
	local sc = Scenario.new({ overrides = NO_KICK_ERROR, player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.25, y = 0.3 } })
	sc:kick(1)
	local k = sc:find("kick")
	T.ok(k)
	T.lt(k.x, 0, "struck while still beside his body")
	sc:wait(20)
	T.eq(#sc:touches("deflect"), 0)
	T.gt(sc.ball.x, 3, "it went forward")
	T.near(sc.ball.y, k.y, 1e-6)
end)

T.test("player: a ball squeezed between him and a wall never escapes through him", function()
	local sc = Scenario.new({ seed = 5 })
	local g = sc.state.geom
	sc:place_player(0, g.wall_y - 3, 3)
	sc:place_ball(0, g.wall_y - 3 + 0.8)
	sc:run(3, 240)
	local late = 0
	for _, e in ipairs(sc:all("touch")) do
		if e.tick > 120 then
			late = late + 1
		end
	end
	T.lt(late, 60, "far fewer than one touch a tick while he leans on it")
	for _, row in ipairs(sc.trace) do
		T.gt(row.by, row.py - 0.3, "tick " .. row.tick .. ": the ball never comes out behind him")
	end
end)

----------------------------------------------------------------------------
-- One kick, one strike
----------------------------------------------------------------------------

T.test("kick: a second press right after a kick cannot strike the same ball again", function()
	for gap = 0, 6, 2 do
		local sc = Scenario.new({ overrides = NO_KICK_ERROR, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.8, y = 0 } })
		sc:run(1, 30)
		sc:power()
		if not sc:find("kick") then
			T.ok(sc:wait_for("kick", 12), "the power kick connected")
		end
		local shot = sc:find("kick")
		T.eq(shot.kind, "power")
		sc:release(1) -- the button comes up after the kick: nothing
		sc:wait(gap)
		sc:pass() -- a bouncing switch, a double tap
		sc:wait(25)
		T.eq(sc:count("kick"), 1, "gap " .. gap .. ": still one kick")
		local vx = sc.trace[shot.tick + gap + 8].bvx
		T.gt(vx, 20, "gap " .. gap .. ": and still a shot, not a pass")
		T.eq(sc.player.kick_cooldown, 0, "the cooldown has run out by now")
	end
end)

T.test("kick: the rebound of his own shot can be struck first time", function()
	local sc = wall_shot()
	local first = sc:find("kick")
	T.ok(first)
	sc:release(1):pass() -- let go and swing again at once: it must wait for the rebound
	sc:wait(25)
	local kicks = sc:all("kick")
	T.eq(#kicks, 2, "he hit the rebound")
	T.gt(kicks[2].tick, sc:find("wall").tick, "after it came back off the wall, not before")
	T.lt(kicks[2].tick - first.tick, sc.state.cfg.kick.cooldown_ticks, "without waiting out the cooldown")
end)

T.test("kick: no power meter: nothing in the state counts up or carries a strength", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.8, y = 0 } })
	local kc = sc.state.cfg.kick
	local p = sc.player
	for i = 1, 60 do
		sc:hold_kick(1)
		-- the only thing a press leaves on the player: it has gone, or it has not
		T.eq(p.kick_spent, (i >= kc.hold_ticks) and 1 or 0, "held tick " .. i)
		T.eq(p.kick_power, nil)
		T.eq(p.kick_charge, nil)
	end
	sc:release(1)
	T.eq(p.kick_spent, 0)
	T.eq(sc:count("kick"), 1)
	local e = sc:find("kick")
	T.eq(e.tick, kc.hold_ticks)
	T.eq(e.kind, "power")
	T.eq(e.power, nil)
	T.eq(e.charge, nil)
end)

----------------------------------------------------------------------------
-- The keeper never acts on the ball through the goal frame
----------------------------------------------------------------------------

T.test("keeper: shots from beside, behind and above the goal never enter the net off him", function()
	local shots, touched = 0, 0
	local function try(kx, ky, x, y, z, vx, vy, vz)
		local st = S.world(nil, 7)
		local k, b = st.players[2], st.ball
		st.players[1].x, st.players[1].y = -40, 30
		keeper.place(st, k, kx, ky)
		ball.place(b, x, y, z)
		ball.launch(b, vx, vy, vz, 0, 1)
		shots = shots + 1
		for _ = 1, 4 do
			world.step(st)
			touched = touched + S.count(st.events, "save") + S.count(st.events, "catch")
			-- (a ball he is holding is carried, not loose: only a free ball counts)
			if S.count(st.events, "goal") > 0 or b.in_goal ~= 0 or (b.held_by == 0 and in_net(st)) then
				T.fail(string.format("ball from (%.2f, %.2f, %.2f) v (%.0f, %.0f, %.0f) with the keeper at (%.2f, %.2f) ended in the net", x, y, z, vx, vy, vz, kx, ky))
			end
		end
	end
	local g = S.world().geom
	local line, py = g.half_length, g.post_y
	for _, depth in ipairs({ 0.05, 0.29, 0.6 }) do
		for _, speed in ipairs({ 14, 28, 34 }) do
			for _, z in ipairs({ 0.2, 1.2, 2.0 }) do
				for step = 0, 5 do
					local off = 0.14 + step * 0.07
					-- from outside the side netting, behind the line, heading in:
					-- the keeper stands at that post
					try(line - depth, -py, line + 0.38, -py - off, z, 0, speed, 0)
					try(line - depth, -py, line + 0.25 + step * 0.1, -py - 0.18, z, -speed * 0.5, speed, 0)
					try(line - depth, py, line + 0.38, py + off, z, 0, -speed, 0)
					-- the keeper just inside the post, the ball coming round the outside
					try(line - depth, -py + 0.3, line + 0.3, -py - off, z, -speed * 0.3, speed, 0)
				end
			end
			-- dropping onto the roof above a keeper who stands under the bar
			for step = 0, 5 do
				try(line - depth, 0, line + 0.2 + step * 0.08, 0.5, g.top + 0.3, 0, 0, -speed)
				try(line - depth, 0, line + 0.5, 0.2 * step, g.top + 0.25, -speed * 0.4, 0, -speed)
			end
		end
	end
	-- from behind the back net at a keeper standing deep in his goal
	for step = 0, 8 do
		try(g.goals[2].back_x - 0.3, 0, g.goals[2].back_x + 0.2 + step * 0.05, 0.1, 1.0, -30, 0, 0)
	end
	T.gt(shots, 400)
end)

-- Round 2. The contact itself was legal (the ball still outside the net when
-- it met him), but it left the ball pressed into the side netting and sent
-- it on toward the goal: its first sweep piece of the tick then carried the
-- centre through the panel. ball.step now puts a ball that starts a tick
-- overlapping the frame right before it moves.
T.test("keeper: a ball he parries into the outside of the side netting stays outside", function()
	local shots, touched = 0, 0
	local function try(kx, ky, x, y, z, vx, vy, vz)
		local st = S.world(nil, 7)
		local k, b = st.players[2], st.ball
		st.players[1].x, st.players[1].y = -40, 30
		keeper.place(st, k, kx, ky)
		ball.place(b, x, y, z)
		ball.launch(b, vx, vy, vz, 0, 1)
		shots = shots + 1
		for _ = 1, 12 do
			world.step(st)
			touched = touched + S.count(st.events, "save") + S.count(st.events, "catch")
			if S.count(st.events, "goal") > 0 or b.in_goal ~= 0 or (b.held_by == 0 and in_net(st)) then
				T.fail(string.format("ball from (%.3f, %.3f, %.2f) v (%.1f, %.1f, %.1f) with the keeper at (%.2f, %.2f) ended in the net", x, y, z, vx, vy, vz, kx, ky))
			end
		end
	end
	-- the case the verifier traced: the keeper beside the post, a diagonal
	-- shot from behind and beside the goal
	try(52.431, 4.226, 56.0842, 7.1463, 0.7429, -24.252, -24.827, 2.344)
	local g = S.world().geom
	local line, py = g.half_length, g.post_y
	for _, sgn in ipairs({ 1, -1 }) do
		for _, kdx in ipairs({ -0.2, -0.1, 0.0, 0.15, 0.3 }) do
			for _, kdy in ipairs({ 0.1, 0.2, 0.3 }) do
				for _, speed in ipairs({ 16, 24, 33 }) do
					for step = 0, 7 do
						local d = 0.3 + step * 0.06
						local kx, ky = line + kdx, sgn * (py + kdy)
						local z = (step % 2 == 0) and 0.3 or 0.95
						-- diagonally at the side netting next to him, from behind the line
						try(kx, ky, line + 0.25 + d, sgn * (py + 0.1 + d), z, -speed, -sgn * speed, 0.5)
						try(kx, ky, line + 0.45 + d, sgn * (py + 0.1 + d), z, -speed, -sgn * speed, 0.5)
						-- and steeper, from beside the goal
						try(kx, ky, line + 0.3 + 0.4 * d, sgn * (py + 0.1 + d), z, -0.4 * speed, -sgn * speed, 0.5)
					end
				end
			end
		end
	end
	T.gt(shots, 2000)
	T.gt(touched, 500, "the grid really does put the ball on him")
end)

T.test("ball: one left pressed into the netting or a post is pushed out on its own side before it moves", function()
	local st = S.world({ keeper = { active = 0 } })
	local g, b = st.geom, st.ball
	local r = st.cfg.ball.radius
	st.players[1].x, st.players[1].y = -40, 30
	local along = g.goals[2].back - 0.3 -- over the netting, clear of the post
	-- centre 2 cm outside the side panel, sent hard at the goal
	ball.place(b, along, g.post_y + 0.02, 0.5)
	ball.launch(b, 0, -30, 0, 0, 0)
	world.step(st)
	T.eq(S.count(st.events, "net"), 1)
	T.eq(S.count(st.events, "goal"), 0)
	T.ge(b.y, g.post_y + r - 1e-9, "outside, clear of the panel")
	T.gt(b.vy, 0, "coming back off the net")
	T.eq(b.rebound, 1)
	-- 1 cm above the roof, sent down
	ball.place(b, along, 0, g.top + 0.01 - r)
	ball.launch(b, 0, 0, -30, 0, 0)
	world.step(st)
	T.eq(S.count(st.events, "goal"), 0)
	T.ge(b.z, g.top - 1e-9, "on top of the roof")
	-- overlapping the outside of a post, sent at the goal mouth
	ball.place(b, g.half_length - 0.02, g.post_y + 0.1, 0.5)
	ball.launch(b, 20, -20, 0, 0, 0)
	world.step(st)
	T.eq(S.count(st.events, "post"), 1)
	T.eq(S.count(st.events, "goal"), 0)
	T.no(in_net(st))
end)

T.test("keeper: he never plays a ball that is on the other side of the netting from him", function()
	local function try(kx, ky, x, y, vx)
		local st = S.world(nil, 7)
		local k, b = st.players[2], st.ball
		st.players[1].x, st.players[1].y = -40, 30
		keeper.place(st, k, kx, ky)
		ball.place(b, x, y, 0.5)
		ball.launch(b, vx, 0, 0, 0, 1)
		local log = S.step(st, 3)
		T.eq(S.count(log, "save") + S.count(log, "catch"), 0, string.format("keeper (%.2f, %.2f), ball (%.2f, %.2f)", kx, ky, x, y))
		return log, st
	end
	local g = S.world().geom
	local line, py = g.half_length, g.post_y
	-- he stands outside the side netting; the shot goes in through the mouth
	-- just inside that post (clear of it by 1 and 5 cm), within reach of his
	-- body but for the net
	local r, wood = S.world().cfg.ball.radius, g.post_radius
	for _, inside in ipairs({ wood + r + 0.01, wood + r + 0.05 }) do
		for _, x0 in ipairs({ -0.1, 0 }) do
			-- (22.5 m/s: in the 3 ticks it is still short of the 1.425 m deep back net)
			local log, st = try(line + 0.6, py + 0.2, line + x0, py - inside, 22.5)
			T.eq(S.count(log, "goal"), 1)
			T.gt(st.ball.vx, 0, "untouched: still on its way to the back of the net")
		end
	end
	-- he stands inside the goal against the side netting; the ball flies past
	-- outside it (clear of it by 2 and 9 cm)
	for _, outside in ipairs({ r + 0.02, r + 0.09 }) do
		local _, st = try(line + 0.8, py - 0.2, line + 1.9, py + outside, -30)
		T.lt(st.ball.vx, -25, "untouched")
	end
end)

T.test("keeper: the frame guard does not stop him taking a ball that lies against a post", function()
	local st = S.world()
	local g = st.geom
	local k, b = st.players[2], st.ball
	st.players[1].x, st.players[1].y = -40, 30
	-- at rest, touching the front of the post
	local bx, by = g.half_length - g.post_radius - st.cfg.ball.radius - 0.001, g.post_y
	ball.place(b, bx, by, 0)
	-- (until his first catch: with gravity 25 his throw now dies inside his
	-- claim area and, nobody being near, he collects it again)
	local log = S.step(st, 400, nil, function(s)
		return S.count(s.events, "catch") > 0
	end)
	T.eq(S.count(log, "catch"), 1, "he walked over and picked it up")
	T.eq(b.held_by, k.id)
	local c = S.find(log, "catch")
	T.lt(math.abs(c.x - bx) + math.abs(c.y - by), 0.5, "where it lay against the post")
end)

----------------------------------------------------------------------------
-- Sweep steps are clamped to the radii they protect
----------------------------------------------------------------------------

T.test("ball: the widest sweep step with the smallest ball still cannot pass through the netting", function()
	local shots = 0
	for _, speed in ipairs({ 25, 40, 60 }) do
		for phase = 0, 29 do
			local st = S.world({ ball = { sweep_step = 0.1, radius = 0.05, max_speed = 100 }, keeper = { active = 0 } })
			local g, b = st.geom, st.ball
			st.players[1].x, st.players[1].y = -40, 30
			-- at the outside of the side netting, from a different distance each time
			ball.place(b, g.half_length + 0.4 + (phase % 5) * 0.3, g.post_y + 0.6 + phase * 0.033, 0.3 + (phase % 4) * 0.5)
			ball.launch(b, 0, -speed, 0, 0, 0)
			shots = shots + 1
			for _ = 1, 8 do
				world.step(st)
				T.eq(b.in_goal, 0, "speed " .. speed .. " phase " .. phase)
				T.no(in_net(st), "speed " .. speed .. " phase " .. phase)
			end
		end
	end
	T.eq(shots, 90)
end)

T.test("keeper: the widest sweep step with the thinnest keeper still cannot be shot through", function()
	for _, speed in ipairs({ 30, 45, 60 }) do
		for phase = 0, 39 do
			local st, k, b = scene(40, 0, { keeper = { sweep_step = 0.3, body_radius = 0.1 } })
			ball.place(b, k.x - 2.5 - phase / 39, k.y + ((phase % 5) - 2) * 0.03, 0.9)
			ball.launch(b, speed, 0, 0, 0, 1)
			local log = S.step(st, 30)
			local label = "speed " .. speed .. " phase " .. phase
			T.eq(S.count(log, "goal"), 0, label)
			T.ge(S.count(log, "save") + S.count(log, "catch"), 1, label)
		end
	end
end)

----------------------------------------------------------------------------
-- Physics rules that had no test
----------------------------------------------------------------------------

T.test("walls: sliding speed lost on a hit is walls.friction", function()
	local function along(friction)
		local st = S.world({ walls = { friction = friction }, keeper = { active = 0 } })
		local b = st.ball
		st.players[1].x, st.players[1].y = -40, -30
		ball.place(b, 0, st.geom.wall_y - 1, 0)
		ball.launch(b, 10, 12, 0, 0, 0)
		for _ = 1, 30 do
			world.step(st)
			if S.count(st.events, "wall") > 0 then
				return b.vx
			end
		end
		T.fail("no wall hit")
	end
	local grippy, slick = along(0.6), along(0)
	T.gt(slick, 9)
	T.near(grippy / slick, 0.4, 1e-9, "(1 - 0.6) of what a frictionless wall leaves")
end)

T.test("walls: a ball off any of the four walls is a rebound, a new ball to the player who struck it", function()
	for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local st = S.world({ keeper = { active = 0 } })
		local g, b = st.geom, st.ball
		st.players[1].x, st.players[1].y = 0, 0
		ball.place(b, d[1] * (g.wall_x - 1), d[2] * (g.wall_y - 1), 0)
		ball.launch(b, d[1] * 12, d[2] * 12, 0, 0, 1) -- struck by player 1
		T.eq(b.rebound, 0)
		local log = S.step(st, 12)
		local label = "wall " .. d[1] .. ", " .. d[2]
		T.eq(S.count(log, "wall"), 1, label)
		T.eq(b.rebound, 1, label)
		T.eq(b.last_touch, 1, label)
	end
end)

T.test("bounce: spin lost on the grass is ball.bounce_spin_loss", function()
	local function spin_after(loss)
		-- no spin lost in the air, so the bounce is the only thing that takes any
		local st = S.world({ ball = { bounce_spin_loss = loss, spin_decay = 0 }, keeper = { active = 0 } })
		local b = st.ball
		st.players[1].x, st.players[1].y = -40, -30
		S.shoot(st, 0, 0, 1.0, 6, 0, 0, 40)
		for _ = 1, 60 do
			world.step(st)
			if S.count(st.events, "bounce") > 0 then
				return b.spin
			end
		end
		T.fail("no bounce")
	end
	local kept, halved = spin_after(0), spin_after(0.5)
	T.near(kept, 40, 1e-9)
	T.near(halved / kept, 0.5, 1e-9)
end)

T.test("contacts: below bounce_stop_speed a ball stops against the woodwork instead of rebounding", function()
	local function slowest_vx(stop_speed)
		local st = S.world({ ball = { bounce_stop_speed = stop_speed }, keeper = { active = 0 } })
		local g, b = st.geom, st.ball
		st.players[1].x, st.players[1].y = -40, -30
		-- rolling gently into the front of a post: launched at 0.6 m/s from a
		-- gap the grass friction turns into a 0.4 m/s contact (plan 05's
		-- friction stops a 0.6 m/s ball in under 2 cm, so the gap follows it)
		local bc = st.cfg.ball
		local v0, vc = 0.6, 0.4
		local gap = (v0 * v0 - vc * vc) / (2 * (bc.roll_decel + bc.roll_drag * (v0 + vc) / 2))
		ball.place(b, g.half_length - g.post_radius - bc.radius - gap, g.post_y, 0)
		ball.launch(b, v0, 0, 0, 0, 0)
		local min_vx = 0
		local hashes = {}
		for i = 1, 90 do
			world.step(st)
			if b.vx < min_vx then
				min_vx = b.vx
			end
			hashes[i] = util.hash(b)
		end
		return min_vx, hashes
	end
	local soft, hashes = slowest_vx(0.7)
	T.ge(soft, -1e-9, "no rebound at all")
	T.eq(hashes[60], hashes[90], "and it rests against the post without a twitch")
	local hard = slowest_vx(0)
	T.lt(hard, -0.05, "with the rule off the same ball bounces back")
end)

T.test("aftertouch ends on a wall, the net, a save, a catch and a goal", function()
	-- a whole window of aftertouch (aftertouch.window_ticks)
	local W = S.config().aftertouch.window_ticks
	local function arm(st)
		local b = st.ball
		b.at_ticks, b.at_player, b.at_dir, b.at_kind = W, 1, 1, "power"
	end
	-- Step until an event of the type arrives (it must come while the window
	-- would otherwise still be open); return the ticks left afterwards.
	local function after(st, ev_type)
		for i = 1, W - 1 do
			world.step(st)
			if S.count(st.events, ev_type) > 0 then
				return st.ball.at_ticks, i
			end
		end
		T.fail("no " .. ev_type .. " event in time")
	end
	-- wall
	local st = S.world({ keeper = { active = 0 } })
	st.players[1].x, st.players[1].y = -40, -30
	S.shoot(st, 0, st.geom.wall_y - 1.5, 0.5, 0, 25, 0)
	arm(st)
	T.eq(after(st, "wall"), 0, "wall")
	-- the outside of the side netting (the poles off: one stands in its way)
	st = S.world({ keeper = { active = 0 }, pitch = { pole_radius = 0 } })
	st.players[1].x, st.players[1].y = -40, -30
	S.shoot(st, st.geom.goals[2].back - 0.3, st.geom.post_y + 1.5, 0.5, 0, -25, 0)
	arm(st)
	T.eq(after(st, "net"), 0, "net")
	-- goal
	st = S.world({ keeper = { active = 0 } })
	st.players[1].x, st.players[1].y = -40, -30
	S.shoot(st, st.geom.half_length - 1.5, 0, 0.5, 25, 0, 0)
	arm(st)
	T.eq(after(st, "goal"), 0, "goal")
	-- save and catch
	for _, case in ipairs({ { "save", 26 }, { "catch", 12 } }) do
		-- hands that never hold (so the hard one is a parry) and hands that always hold
		local hands = case[1] == "save"
				and { keeper = { hold_sure_1 = 0, hold_sure_10 = 0, hold_never_1 = 0, hold_never_10 = 0 } }
			or { keeper = { hold_sure_1 = 100, hold_sure_10 = 100, hold_never_1 = 200, hold_never_10 = 200 } }
		local ks, k, b = scene(40, 0, hands)
		ball.place(b, k.x - 2, k.y, 0.9)
		ball.launch(b, case[2], 0, 0, 0, 1)
		arm(ks)
		T.eq(after(ks, case[1]), 0, case[1])
	end
	-- and without any of them the window simply runs down
	st = S.world({ keeper = { active = 0 } })
	st.players[1].x, st.players[1].y = -40, -30
	S.shoot(st, 0, 0, 0.5, 10, 0, 3)
	arm(st)
	local n = math.floor(W / 2)
	S.step(st, n)
	T.eq(st.ball.at_ticks, W - n)
end)

----------------------------------------------------------------------------
-- A player held up by a wall
----------------------------------------------------------------------------

T.test("player: pinned against a wall he reports the movement he really makes", function()
	local sc = Scenario.new({ seed = 2 })
	local g, p = sc.state.geom, sc.player
	local top = player.top_speed(sc.state.cfg, sc.player)
	sc:place_ball(-30, -20) -- out of the way
	sc:place_player(0, g.wall_y - 2, 3)
	sc:run(3, 60) -- straight into the side wall
	T.eq(p.speed, top, "his legs are still running")
	T.eq(p.vx, 0)
	T.eq(p.vy, 0, "but he is going nowhere")
	sc:run(2, 30) -- diagonally into it: he slides along
	T.eq(p.vy, 0)
	T.near(p.vx, top * math.sqrt(0.5), 1e-9)
	sc:run(1, 5) -- free again: velocity is exactly speed * facing
	T.eq(p.vx, p.speed * p.fx)
	T.eq(p.vy, p.speed * p.fy)
end)

T.test("dribble: a player pinned against a wall holds the ball at his feet, he does not knock it into the wall", function()
	local sc = Scenario.new({ seed = 2 })
	local g, p = sc.state.geom, sc.player
	sc:place_ball(-30, -20)
	sc:place_player(0, g.wall_y - 2, 3)
	sc:run(3, 60)
	T.eq(p.vy, 0)
	T.eq(p.speed, player.top_speed(sc.state.cfg, p), "his legs are running flat out")
	-- a ball lying at his feet, between him and the wall
	sc:place_ball(0.3, p.y + 0.1)
	local e = sc:wait_for("touch", 20)
	T.ok(e, "he takes it")
	T.eq(e.kind, "gather")
	sc:run(3, 120)
	T.eq(sc.ball.owner, 1)
	T.eq(#sc:touches("dribble"), 0, "no carry touches while he is going nowhere")
	T.eq(sc:count("wall"), 0, "and the ball never meets the wall")
	T.eq(sc.ball.vy, 0)
	-- it sits on his carry spot, held a ball's width off the wall but never
	-- behind him: when his body is narrower than two balls (he can stand
	-- nearer the wall than a ball's width), that is at his feet (plan 31)
	local r = sc.state.cfg.ball.radius
	local spot = math.max(p.y, math.min(p.y + sc.state.cfg.dribble.carry_distance, g.wall_y - 2 * r))
	T.near(sc.ball.y, spot, 0.003, "on his carry spot, clear of the wall")
	T.ge(sc.ball.y, p.y - 0.003, "never behind him")
	T.lt(sc.ball.y, g.wall_y - r, "not touching the wall")
	T.near(sc.ball.x, p.x, 0.003)
	-- turn along the wall and he runs off with it
	sc:run(1, 60)
	T.eq(sc.ball.owner, 1)
	T.gt(#sc:touches("dribble"), 0)
end)

----------------------------------------------------------------------------
-- Teams and modes: nothing generic is wired to the sandbox
----------------------------------------------------------------------------

T.test("teams: which goal a kick is a shot at comes from state.teams", function()
	local function style(dir, attacks)
		local x = (dir == 1) and 20 or -20 -- inside the shot zone of the goal he faces
		local sc = Scenario.new({ overrides = NO_KICK_ERROR, player = { x = x, y = 0, dir = dir }, ball = { x = x + ((dir == 1) and 0.8 or -0.8), y = 0 } })
		sc.state.teams[1].attacks = attacks
		sc:power()
		return sc:find("kick").style
	end
	T.eq(style(1, 2), "shot")
	T.eq(style(5, 2), "punt", "the goal he attacks is beyond the shot zone")
	T.eq(style(5, 1), "shot", "after a change of ends")
	T.eq(style(1, 1), "punt")
end)

T.test("keeper: a team-mate near a loose ball does not stop him collecting it", function()
	local function collects(team)
		local st = S.world(nil, 4)
		local g = st.geom
		st.players[1].x, st.players[1].y = -40, 30
		ball.place(st.ball, g.half_length - 6, 1, 0)
		-- a third player standing right by the ball (test scaffolding), but not
		-- so near that it becomes his: a ball at an opponent's feet is not a
		-- loose one, and since plan 65 the keeper comes out and dives for it
		local other = util.deep_copy(st.players[1])
		other.id, other.team, other.slot = 3, team, 0
		other.x, other.y = g.half_length - 6, 1 + st.cfg.dribble.gather_radius + 0.1
		st.players[3] = other
		local log = S.step(st, 300, nil, function(s)
			T.eq(s.ball.owner, 0, "set-up: a loose ball, nobody's")
		end)
		return S.count(log, "catch") > 0
	end
	T.eq(collects(2), true, "his own defender is no rival")
	T.eq(collects(1), false, "an attacker that close is")
end)

T.test("modes: the state names its mode and the generic modules read no sandbox config", function()
	local st = S.world()
	T.eq(st.mode, "sandbox")
	T.eq(world.has_mode("sandbox"), true)
	T.eq(world.has_mode("league"), false)
	T.eq(world.new(S.config(), 1, "no such mode").mode, "sandbox")
	for _, name in ipairs({ "ball", "player", "dribble", "kick", "keeper", "world", "input", "pitch" }) do
		local f = assert(io.open(T.root .. "/match/sim/" .. name .. ".lua", "r"))
		local src = f:read("*a"):gsub("%-%-[^\n]*", "")
		f:close()
		T.no(src:find("cfg%.sandbox") or src:find("%.sandbox%."), name .. ".lua reads the sandbox config")
	end
	-- the keeper's throw target is state the mode sets, and follows live tuning
	local k = st.players[2]
	T.eq(k.k_throw_x, st.cfg.sandbox.ball_spawn_x)
	world.tune(st, "sandbox", "ball_spawn_x", -10)
	T.eq(k.k_throw_x, -10)
end)

-- ANY WAY in the kick-about (this repo's; sandbox.any_way): its mode says whether the pad
-- is snapped to the 8 ways (state.pad_any, read by world.step for input.read), and a man
-- whose pad is not snapped faces and runs exactly where the stick points
T.test("modes: sandbox.any_way has the kick-about's stick any way at all, and follows live tuning", function()
	local a = math.rad(30)
	local frame = { mx = math.cos(a), my = math.sin(a), kick = false }
	local st = S.world()
	T.eq(st.pad_any, false)
	for _ = 1, 40 do
		world.step(st, { frame })
	end
	local p = st.players[1]
	T.near(math.deg(math.atan2(p.fy, p.fx)), 45, 1e-6, "snapped: the nearest of the 8 ways")
	world.tune(st, "sandbox", "any_way", 1)
	T.eq(st.pad_any, true)
	for _ = 1, 40 do
		world.step(st, { frame })
	end
	T.near(math.deg(math.atan2(p.fy, p.fx)), 30, 1e-6, "any way: where the stick points")
	T.near(math.deg(math.atan2(p.vy, p.vx)), 30, 1e-6, "and he runs that way")
	local any = S.world({ sandbox = { any_way = 1 } })
	T.eq(any.pad_any, true)
end)
