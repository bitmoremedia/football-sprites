-- World construction, step order, sandbox respawns, tuning, snapshots,
-- hashing and determinism.
local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local pitch = require("match.sim.pitch")
local rng = require("match.sim.rng")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local attrs = require("match.sim.attrs")
local defaults = require("match.config.defaults")

-- A scripted session: pad noise plus a hard "kick" of the ball every so
-- often (test scaffolding standing in for the kick module). Everything is
-- driven by its own seeded generator so two runs see identical inputs.
local function make_script(seed)
	local dice = rng.new(seed)
	local script = {}
	function script.inputs()
		return {
			{
				mx = rng.signed(dice),
				my = rng.signed(dice),
				kick = rng.chance(dice, 0.3),
				through = rng.chance(dice, 0.1),
				reset = rng.chance(dice, 0.002),
			},
		}
	end
	function script.maybe_kick(st)
		if st.tick % 45 == 0 then
			local dir = rng.int(dice, 1, 8)
			local speed = rng.range(dice, 5, 34)
			-- mostly toward the +x goal so posts, net and goals all happen
			local fx, fy = trig.dir_vec(dir)
			if rng.chance(dice, 0.6) then
				fx, fy = 1, rng.range(dice, -0.2, 0.2)
			end
			ball.launch(st.ball, speed * fx, speed * fy, rng.range(dice, 0, 9), rng.range(dice, -60, 60), 1)
		end
	end
	return script
end

local function run(st, script, ticks, hashes)
	for _ = 1, ticks do
		script.maybe_kick(st)
		world.step(st, script.inputs())
		if hashes then
			hashes[#hashes + 1] = world.hash(st)
		end
	end
end

----------------------------------------------------------------------------

T.test("world.new: sandbox state with the documented shape", function()
	local cfg = S.config()
	local st = world.new(cfg)
	T.eq(st.tick, 0)
	T.eq(st.dt, 1 / 60)
	T.eq(#st.events, 0)
	T.eq(st.ball.x, cfg.sandbox.ball_spawn_x)
	T.eq(st.ball.y, cfg.sandbox.ball_spawn_y)
	T.eq(st.ball.z, 0)
	T.eq(st.ball.last_touch, 0)
	T.eq(st.ball.spin, 0)
	for _, key in ipairs({ "goals", "woodwork", "resets" }) do
		T.eq(st.stats[key], 0, key)
	end
	T.eq(#st.players, 2)
	local p, k = st.players[1], st.players[2]
	T.eq(p.id, 1)
	T.eq(p.role, "outfield")
	T.eq(p.slot, 1)
	T.eq(p.x, cfg.sandbox.player_spawn_x)
	T.eq(p.y, cfg.sandbox.player_spawn_y)
	T.eq(p.vx, 0)
	T.eq(p.vy, 0)
	T.eq(p.dir, cfg.sandbox.player_spawn_dir)
	T.eq(p.fx, trig.DIR_X[p.dir])
	T.eq(p.fy, trig.DIR_Y[p.dir])
	T.eq(k.id, 2)
	T.eq(k.role, "keeper")
	T.eq(k.slot, 0, "AI")
	T.ne(k.team, p.team)
	T.eq(k.x, st.geom.half_length - cfg.sandbox.keeper_spawn_depth)
	T.eq(k.y, 0)
	T.eq(k.fx, -1, "the keeper faces up the pitch")
	-- players carry only attribute overrides: none in the sandbox, so everyone
	-- has the config's default set
	T.eq(next(p.attrs), nil)
	T.ok(cfg.attrs.default.passing, "set-up: a rating there is")
	T.eq(attrs.get(st.cfg, p.attrs, "passing"), cfg.attrs.default.passing)
	T.ne(p.attrs, k.attrs)
	T.ne(p.attrs, st.cfg.attrs.default)
	T.eq(st.mode, "sandbox")
	T.eq(st.format, world.FORMAT)
	T.eq(st.teams[p.team].attacks, 2)
	T.eq(st.teams[k.team].defends, 2)
	T.eq(k.k_goal, 2)
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("world.new: the config is copied, the seed defaults to cfg.sim.seed", function()
	local cfg = S.config()
	local st = world.new(cfg)
	T.ne(st.cfg, cfg)
	cfg.ball.gravity = 1
	cfg.pitch.length = 10
	T.eq(st.cfg.ball.gravity, defaults.ball.gravity)
	T.eq(st.cfg.pitch.length, 90)
	local a, b, c = S.world(), S.world(nil, S.config().sim.seed), S.world(nil, 99)
	T.eq(world.hash(a), world.hash(b))
	T.ne(world.hash(a), world.hash(c), "a different seed is a different state")
	T.eq(world.hash(S.world(nil, 99)), world.hash(c))
end)

T.test("world.step: returns the state, counts ticks, events last one step", function()
	local st = S.world(S.VACUUM)
	T.eq(world.step(st), st)
	T.eq(st.tick, 1)
	S.shoot(st, 0, 0, 0, 0, 0, -5)
	world.step(st)
	T.eq(st.tick, 2)
	T.eq(#st.events, 1)
	T.eq(st.events[1].type, "bounce")
	T.eq(st.events[1].tick, 2)
	world.step(st, {})
	T.eq(#st.events, 0, "cleared at the start of the next step")
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("debug reset: one respawn per press, even when held", function()
	local st = S.world()
	S.shoot(st, 0, 0, 0, 10, 3, 4, 30)
	S.step(st, 10)
	local log = S.step(st, 30, { { reset = true } })
	T.eq(S.count(log, "reset"), 1)
	T.eq(S.find(log, "reset").reason, "debug")
	T.eq(S.find(log, "reset").tick, 11)
	T.eq(st.ball.x, st.cfg.sandbox.ball_spawn_x)
	T.eq(ball.speed(st.ball), 0)
	T.eq(st.stats.resets, 1)
	S.step(st, 2, {})
	log = S.step(st, 3, { [2] = { reset = true } })
	T.eq(S.count(log, "reset"), 1, "any slot may ask")
	T.eq(st.stats.resets, 2)
end)

T.test("debug reset during a goal countdown cancels the countdown", function()
	local st = S.world({ keeper = { active = 0 } })
	S.shoot(st, st.geom.half_length, 0, 0, 25, 0, 1)
	local log = S.step(st, 40)
	T.eq(S.count(log, "goal"), 1)
	T.gt(st.sandbox.reset_timer, 0)
	log = S.step(st, 1, { { reset = true } })
	T.eq(S.find(log, "reset").reason, "debug")
	T.eq(st.sandbox.reset_timer, 0)
	log = S.step(st, 300, {})
	T.eq(S.count(log, "reset"), 0, "no second respawn")
	T.eq(st.stats.goals, 1)
end)

T.test("a ball that somehow leaves the walls or turns non-finite is respawned at once", function()
	local st = S.world()
	st.ball.x = st.geom.wall_x + 50
	st.ball.vx = 30
	local log = S.step(st, 1)
	-- the walls themselves pull it back inside, so no respawn is needed
	T.le(st.ball.x, st.geom.wall_x)
	T.eq(S.count(log, "reset"), 0)

	for _, bad in ipairs({ 0 / 0, math.huge, -math.huge }) do
		for _, field in ipairs({ "x", "y", "z", "vx", "vy", "vz", "spin" }) do
			st = S.world()
			S.shoot(st, 10, 5, 1, 8, 2, 3, 10)
			st.ball[field] = bad
			log = S.step(st, 1)
			T.eq(S.count(log, "reset"), 1, field)
			T.eq(S.find(log, "reset").reason, "bounds")
			local ok, why = S.check_plain(st)
			T.ok(ok, why)
			T.eq(st.ball.x, st.cfg.sandbox.ball_spawn_x)
		end
	end
end)

T.test("world.tune: live tuning takes effect on the next step and refreshes geometry", function()
	local st = S.world(S.VACUUM)
	T.eq(world.tune(st, "sandbox", "dead_reset_ticks", 1000000), true) -- a hanging ball is not "dead" here
	S.shoot(st, 0, 0, 2, 0, 0, 0)
	T.eq(world.tune(st, "ball", "gravity", 0), true)
	S.step(st, 60)
	T.eq(st.ball.z, 2, "no gravity: it hangs there")
	T.eq(world.tune(st, "ball", "gravity", 20), true)
	S.step(st, 6)
	T.near(st.ball.z, 2 - 0.5 * 20 * 0.1 * 0.1, 1e-9)

	T.eq(world.tune(st, "pitch", "length", 80), true)
	T.eq(st.geom.half_length, 40)
	T.eq(st.geom.goals[2].line_x, 40)
	T.eq(world.tune(st, "sim", "hz", 120), true)
	T.eq(st.dt, 1 / 120)

	-- rejected: unknown names, wrong types, non-finite numbers
	local before = world.hash(st)
	T.eq(world.tune(st, "ball", "no_such_key", 1), false)
	T.eq(world.tune(st, "no_such_section", "gravity", 1), false)
	T.eq(world.tune(st, "ball", "gravity", "9.81"), false)
	T.eq(world.tune(st, "ball", "gravity", 0 / 0), false)
	T.eq(world.tune(st, "ball", "gravity", math.huge), false)
	T.eq(world.tune(st, "attrs", "default", 1), false)
	T.eq(world.hash(st), before)
end)

T.test("goals at the moved goal line after tuning the pitch", function()
	local st = S.world({ keeper = { active = 0 } }) -- (no keeper: the goal itself is the point)
	world.tune(st, "pitch", "length", 60)
	S.shoot(st, 20, 3, 0, 20, 0, 0) -- off centre: the player stands on y = 0
	local log = S.step(st, 60)
	T.eq(S.count(log, "goal"), 1)
	T.gt(S.find(log, "goal").x, 30)
	T.lt(S.find(log, "goal").x, 32)
end)

----------------------------------------------------------------------------
-- hashing, snapshots, determinism
----------------------------------------------------------------------------

T.test("hash: an exact integer that moves with every part of the state", function()
	local st = S.world()
	S.shoot(st, 0, 0, 1, 5, 4, 3, 2)
	local h = world.hash(st)
	T.eq(h, math.floor(h))
	T.ok(h >= 0 and h < 2 ^ 53)
	T.eq(world.hash(st), h)
	local seen = { [h] = true }
	local function changed(label)
		local now = world.hash(st)
		T.ok(not seen[now], label .. " did not change the hash")
		seen[now] = true
	end
	st.ball.x = st.ball.x + 1e-15
	changed("a tiny ball move")
	st.tick = st.tick + 1
	changed("tick")
	rng.float(st.rng)
	changed("the PRNG")
	st.cfg.ball.gravity = 9.80
	changed("config")
	st.players[1].y = 0.5
	changed("a player")
	st.pads[1].kick = true
	changed("pad state")
	st.stats.goals = 1
	changed("stats")
	st.sandbox.reset_timer = 3
	changed("sandbox bookkeeping")
	st.events[1] = { type = "bounce", tick = 1 }
	changed("events")
end)

T.test("determinism: same seed and inputs give the same hash every tick", function()
	local a, b = S.world(nil, 7), S.world(nil, 7)
	local ha, hb = {}, {}
	run(a, make_script(31), 900, ha)
	run(b, make_script(31), 900, hb)
	T.eq(#ha, 900)
	local distinct, seen = 0, {}
	for i = 1, #ha do
		T.eq(ha[i], hb[i], "tick " .. i)
		if not seen[ha[i]] then
			seen[ha[i]] = true
			distinct = distinct + 1
		end
	end
	T.eq(distinct, 900, "the state really changed every tick")
	T.gt(a.stats.goals + a.stats.woodwork + a.stats.resets, 0, "the script exercised goals, woodwork or respawns")
	-- different inputs diverge
	local c, hc = S.world(nil, 7), {}
	run(c, make_script(32), 900, hc)
	T.ne(hc[900], ha[900])
end)

T.test("determinism: interpreter and JIT compiler agree bit for bit", function()
	if not jit then
		return -- plain Lua: nothing to compare
	end
	local was_on = jit.status()
	local function session()
		local st, h = S.world(nil, 11), {}
		run(st, make_script(5), 1500, h)
		return h
	end
	jit.off()
	local interpreted = session()
	jit.on()
	jit.flush()
	local compiled = session()
	if not was_on then
		jit.off()
	end
	for i = 1, #interpreted do
		T.eq(compiled[i], interpreted[i], "tick " .. i)
	end
end)

T.test("snapshot/restore: replaying from a snapshot reproduces every hash", function()
	local st = S.world(nil, 3)
	local script = make_script(8)
	run(st, script, 240)
	local snap = world.snapshot(st)
	local snap_hash = world.hash(snap)
	T.eq(snap_hash, world.hash(st))
	T.ne(snap, st)
	T.ne(snap.ball, st.ball)
	T.ne(snap.cfg, st.cfg)

	-- remember the inputs so the replay can feed the very same ones
	local frames, kicks = {}, {}
	local first = {}
	for i = 1, 300 do
		local before = { st.ball.vx, st.ball.vy, st.ball.vz, st.ball.spin, st.ball.last_touch }
		script.maybe_kick(st)
		kicks[i] = { st.ball.vx, st.ball.vy, st.ball.vz, st.ball.spin, st.ball.last_touch, changed = st.ball.vx ~= before[1] or st.ball.vz ~= before[3] }
		frames[i] = script.inputs()
		world.step(st, frames[i])
		first[i] = world.hash(st)
	end
	T.eq(world.hash(snap), snap_hash, "stepping the live state leaves the snapshot alone")

	for round = 1, 2 do -- a snapshot can be restored more than once
		local re = world.restore(snap)
		T.ne(re, snap)
		T.eq(world.hash(re), snap_hash)
		for i = 1, 300 do
			if kicks[i].changed then
				ball.launch(re.ball, kicks[i][1], kicks[i][2], kicks[i][3], kicks[i][4], kicks[i][5])
			end
			world.step(re, frames[i])
			T.eq(world.hash(re), first[i], "round " .. round .. " tick " .. i)
		end
	end
	local ok, why = S.check_plain(snap)
	T.ok(ok, why)
end)

T.test("snapshot/restore mid-flight, mid-countdown and with a ball in the net", function()
	local st = S.world({ keeper = { active = 0 } })
	S.shoot(st, st.geom.half_length - 12.5, 1, 0, 30, 0.5, 4, 25)
	for tick = 1, 200 do
		world.step(st)
		if tick % 7 == 0 then
			local a, b = world.restore(world.snapshot(st)), world.restore(world.snapshot(st))
			for _ = 1, 20 do
				world.step(a)
			end
			local c = world.restore(world.snapshot(a))
			for _ = 1, 20 do
				world.step(b)
			end
			T.eq(world.hash(a), world.hash(b), "tick " .. tick)
			T.eq(world.hash(c), world.hash(a))
		end
	end
	T.eq(st.stats.goals, 1)
end)

----------------------------------------------------------------------------
-- fuzz
----------------------------------------------------------------------------

-- Was the ball allowed to get from `prev` into the net within one tick?
-- Only through the mouth: either it was already between the posts beyond the
-- line, or it was at the frame within its outline, or its straight path from
-- in front crossed the goal-line plane inside the outline of the frame.
local function legit_entry(st, goal, prev, now)
	local g, r = st.geom, st.cfg.ball.radius
	local R = r + g.post_radius
	local d_prev, d_now = goal.side * prev.x, goal.side * now.x
	local zc_prev, zc_now = prev.z + r, now.z + r
	if math.abs(prev.y) < g.post_y and zc_prev < g.top and d_prev > g.half_length and d_prev < goal.back then
		return true
	end
	if d_prev > g.half_length + R then
		return false
	end
	if d_prev >= g.half_length - R then
		return math.abs(prev.y) < g.post_y + R and zc_prev < g.top + R
	end
	local t = (g.half_length - d_prev) / (d_now - d_prev)
	local y_cross = prev.y + t * (now.y - prev.y)
	local z_cross = zc_prev + t * (zc_now - zc_prev)
	return math.abs(y_cross) < g.post_y + R and z_cross < g.top + R
end

-- The fastest a ball can be at the end of a step. ball.step clamps it to
-- ball.max_speed at the START of the tick, and the tick's own accelerations
-- then act on the clamped ball: drag only ever slows it, gravity can add one
-- tick's worth (G * dt) to a falling ball, and curl, a sideways push held
-- fixed for the tick, turns the velocity and lengthens it by the factor
-- sqrt(1 + (curl * dt)^2), at most curl_strength * max_spin of curl. Two
-- contacts can add pace inside the tick too: the net turns up to net_lift of
-- the pace into it into rise (plan 38), and in off the bar the ball is sent
-- down at bar_in_pace times its speed (plan 37).
local function speed_bound(st)
	local bc = st.cfg.ball
	local turn = bc.curl_strength * bc.max_spin * st.dt
	local contact = math.max(1, 1 + (bc.net_lift or 0), bc.bar_in_pace or 0)
	return bc.max_speed * math.sqrt(1 + turn * turn) * contact + bc.gravity * st.dt
end

T.test("fuzz: long random kicks never break the state or tunnel into a net", function()
	local st = S.world(nil, 123)
	local g, r = st.geom, st.cfg.ball.radius
	local fastest = speed_bound(st)
	local dice = rng.new(987)
	local entries, placed_inside = 0, 0
	for kick = 1, 700 do
		local x, y, z
		if rng.chance(dice, 0.6) then
			-- around a goal: in front, beside, behind and above it
			local side = rng.chance(dice, 0.5) and 1 or -1
			x = side * (g.half_length + rng.range(dice, -7, 4.5))
			y = rng.range(dice, -9, 9)
			z = rng.chance(dice, 0.5) and 0 or rng.range(dice, 0, 5)
		else
			x = rng.range(dice, -g.wall_x + 1, g.wall_x - 1)
			y = rng.range(dice, -g.wall_y + 1, g.wall_y - 1)
			z = rng.chance(dice, 0.5) and 0 or rng.range(dice, 0, 12)
		end
		-- speeds beyond the clamp on purpose
		local speed = rng.range(dice, 0, 75)
		local vx, vy, vz = rng.signed(dice), rng.signed(dice), rng.range(dice, -0.6, 0.8)
		if rng.chance(dice, 0.5) then
			-- aim somewhere at the nearer goal
			local side = (x < 0) and -1 or 1
			vx, vy = side * (g.half_length + 1) - x, rng.range(dice, -5, 5) - y
			vz = rng.range(dice, 0, 0.3) * math.sqrt(vx * vx + vy * vy)
		end
		local len = math.sqrt(vx * vx + vy * vy + vz * vz)
		if len < 1e-6 then
			vx, vy, vz, len = 1, 0, 0, 1
		end
		S.shoot(st, x, y, z, speed * vx / len, speed * vy / len, speed * vz / len, rng.range(dice, -200, 200))
		st.sandbox.reset_timer = 0
		st.sandbox.dead_ticks = 0

		local prev = { x = st.ball.x, y = st.ball.y, z = st.ball.z }
		local was_inside = false
		for tick = 1, 100 do
			world.step(st)
			local b = st.ball
			T.ok(ball.valid(b), "kick " .. kick .. " tick " .. tick .. ": non-finite ball")
			T.le(math.abs(b.x), g.wall_x - r + 1e-9)
			T.le(math.abs(b.y), g.wall_y - r + 1e-9)
			T.ge(b.z, 0)
			do
				local evs = {}
				for _, e in ipairs(st.events) do
					evs[#evs + 1] = e.type .. (e.part and ("/" .. e.part) or "")
				end
				T.le(ball.speed(b), fastest, "kick " .. kick .. " tick " .. tick .. ": too fast after " .. table.concat(evs, " "))
			end
			local respawned = S.count(st.events, "reset") > 0
			local goal = g.goals[pitch.goal_index(b.x)]
			-- inside the net: in the box where it hangs, or out in the bulge
			-- of a net that is holding it (plan 40; the net only takes hold
			-- of a ball from inside the goal)
			local inside = pitch.in_goal_box(g, goal, b.x, b.y, b.z + r) or b.net_held ~= 0
			if inside and goal.side * b.x - r > goal.plane then
				T.ne(b.in_goal, 0, "kick " .. kick .. ": deep in the net without a goal")
			end
			if inside and not was_inside and not respawned then
				if tick == 1 then
					placed_inside = placed_inside + 1 -- it was put there
				else
					entries = entries + 1
					T.ok(legit_entry(st, goal, prev, b), string.format("kick %d tick %d: entered the net from (%.3f, %.3f, %.3f) to (%.3f, %.3f, %.3f)", kick, tick, prev.x, prev.y, prev.z, b.x, b.y, b.z))
				end
			end
			if respawned then
				break
			end
			was_inside = inside
			prev.x, prev.y, prev.z = b.x, b.y, b.z
		end
	end
	T.gt(entries, 30, "plenty of real goals to check")
	T.gt(st.stats.goals, 30)
	T.gt(st.stats.woodwork, 10)
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("fuzz: junk input frames never break the state", function()
	local st = S.world()
	local dice = rng.new(55)
	local junk = { 0 / 0, math.huge, -math.huge, "x", true, false, {}, 1e308, -1e308, 0.5, -0.5 }
	local function pick()
		return junk[rng.int(dice, 1, #junk)]
	end
	S.shoot(st, 0, 0, 0, 12, 5, 6)
	for _ = 1, 600 do
		local frame = {}
		for slot = 1, 5 do
			if rng.chance(dice, 0.7) then
				frame[slot] = { mx = pick(), my = pick(), kick = pick(), through = pick(), reset = (rng.chance(dice, 0.01)) and true or pick() }
			elseif rng.chance(dice, 0.3) then
				frame[slot] = pick()
			end
		end
		world.step(st, frame)
	end
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
	for _, pad in ipairs(st.pads) do
		T.ok(pad.mx >= -1 and pad.mx <= 1)
		T.ok(pad.my >= -1 and pad.my <= 1)
		T.ok(pad.dir >= 0 and pad.dir <= 8)
	end
end)
