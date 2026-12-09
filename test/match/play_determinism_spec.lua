-- Determinism of real play: running, dribbling, kicking and aftertouch driven
-- only by input frames must replay bit for bit.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local player = require("match.sim.player")
local rng = require("match.sim.rng")
local trig = require("match.sim.trig")

-- A fixed script of everything the pad can do, played across the pitch (along
-- y) in midfield: dribble, pass and chase, a power kick with aftertouch,
-- turns of every size, a swing at nothing, a debug reset. `variation` is how
-- many ticks the button is held for the second kick (default: just long
-- enough for the power kick).
local function play(seed, variation)
	local sc = Scenario.new({ seed = seed, hashes = true, player = { x = 0, y = -30, dir = 3 }, ball = { x = 0, y = -29.4 } })
	sc:run(3, 90)
	sc:pass() -- pass ahead and chase it
	sc:run(3, 170)
	sc:hold_kick(variation or sc.state.cfg.kick.hold_ticks) -- the power kick, on the run
	sc:release(1)
	sc:run(1, 20) -- aftertouch: curl
	sc:run(2, 40)
	sc:run(5, 60)
	sc:stop(20)
	sc:run(7, 45)
	sc:pass() -- a swing at thin air
	sc:run(4, 100)
	sc:reset(true):wait(2)
	sc:reset(false):run(6, 60)
	return sc
end

T.test("same seed and the same input script twice: identical hash on every tick", function()
	local a, b = play(77), play(77)
	T.eq(#a.trace, #b.trace)
	T.gt(#a.trace, 600)
	local seen, distinct = {}, 0
	for i = 1, #a.trace do
		T.eq(a.trace[i].hash, b.trace[i].hash, "tick " .. i)
		if not seen[a.trace[i].hash] then
			seen[a.trace[i].hash] = true
			distinct = distinct + 1
		end
	end
	T.eq(distinct, #a.trace, "and the state really changed every tick")
	-- the script exercised what it was meant to
	T.ge(a:count("touch"), 4)
	T.eq(a:count("kick"), 2)
	T.eq(a:all("kick")[1].kind, "pass")
	T.eq(a:all("kick")[2].kind, "power")
	T.eq(a:all("kick")[2].tick, 90 + 2 + 170 + a.state.cfg.kick.hold_ticks, "the power kick connected on the tick the hold ran out")
	T.eq(a:count("miss"), 1)
	T.eq(a:count("reset"), 1)
	T.ne(a.trace[320].spin, 0, "aftertouch put curl on the shot")
	T.eq(#a.log, #b.log)
	local ok, why = S.check_plain(a.state)
	T.ok(ok, why)
end)

T.test("a different seed changes the kick errors, and so the game", function()
	local a, c = play(77), play(78)
	-- close control uses no dice: up to the first kick the two games are the
	-- same in everything but the generator itself
	local ka, kc = a:find("kick"), c:find("kick")
	T.eq(ka.tick, kc.tick)
	T.eq(ka.x, kc.x)
	T.eq(ka.y, kc.y)
	for i = 1, ka.tick - 1 do
		T.eq(a.trace[i].bx, c.trace[i].bx, "tick " .. i)
		T.eq(a.trace[i].by, c.trace[i].by, "tick " .. i)
	end
	-- the kick's small error follows the seed
	T.ne(a.trace[ka.tick].bvx, c.trace[kc.tick].bvx, "kick errors follow the seed")
	T.ne(a:now().hash, c:now().hash)
	-- the legs do not use the PRNG: the player's own path is the same
	T.eq(a.trace[60].px, c.trace[60].px)
end)

T.test("a different input changes the outcome", function()
	local a, d = play(77), play(77, 5) -- let go early: a pass instead of the power kick
	T.eq(d:all("kick")[2].kind, "pass")
	T.ne(a:now().hash, d:now().hash)
	T.eq(a.trace[267].hash, d.trace[267].hash, "identical until the inputs differ")
	T.ne(a.trace[268].hash, d.trace[268].hash)
end)

T.test("snapshot and restore in the middle of play replays every hash", function()
	-- random pad mashing from a seeded script, so the frames can be replayed
	local dice = rng.new(7)
	local frames = {}
	local dir, kick_held = 1, false
	for i = 1, 900 do
		if rng.chance(dice, 0.06) then
			dir = rng.int(dice, 0, 8)
		end
		if rng.chance(dice, kick_held and 0.12 or 0.03) then
			kick_held = not kick_held
		end
		local mx, my = trig.dir_vec(dir)
		frames[i] = { { mx = mx, my = my, kick = kick_held, through = rng.chance(dice, 0.05) } }
	end
	local st = S.world(nil, 5)
	st.players[1].x, st.players[1].y = 0, 0
	st.ball.x, st.ball.y = 0.6, 0
	local hashes, snaps = {}, {}
	local kicks, touches = 0, 0
	for i = 1, 900 do
		if i % 150 == 1 then
			snaps[i] = world.snapshot(st)
		end
		world.step(st, frames[i])
		kicks = kicks + S.count(st.events, "kick")
		touches = touches + S.count(st.events, "touch")
		hashes[i] = world.hash(st)
	end
	T.gt(touches, 3, "the mashing did play the ball")
	for start = 1, 900, 150 do
		local re = world.restore(snaps[start])
		for i = start, math.min(start + 200, 900) do
			world.step(re, frames[i])
			T.eq(world.hash(re), hashes[i], "from " .. start .. " at " .. i)
		end
	end
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("interpreter and JIT compiler agree bit for bit on a played session", function()
	if not jit then
		return
	end
	local was_on = jit.status()
	jit.off()
	local interpreted = play(123)
	jit.on()
	jit.flush()
	local compiled = play(123)
	if not was_on then
		jit.off()
	end
	for i = 1, #interpreted.trace do
		T.eq(compiled.trace[i].hash, interpreted.trace[i].hash, "tick " .. i)
	end
end)

T.test("fuzz: long scrappy play never breaks the state", function()
	for seed = 1, 3 do
		local dice = rng.new(9000 + seed)
		local st = S.world(nil, seed)
		local p, b, g = st.players[1], st.ball, st.geom
		local r = st.cfg.player.body_radius
		local dir, kick_held = 1, false
		local kicks, touches, misses = 0, 0, 0
		local blocked = 0
		for i = 1, 12000 do
			-- mostly chase the ball, sometimes wander off
			if rng.chance(dice, 0.1) then
				dir = trig.snap8(b.x - p.x, b.y - p.y, 0)
			elseif rng.chance(dice, 0.02) then
				dir = rng.int(dice, 0, 8)
			end
			if rng.chance(dice, kick_held and 0.1 or 0.02) then
				kick_held = not kick_held
			end
			-- an analogue stick somewhere in the sector of `dir`, any length
			local mx, my = trig.dir_vec(dir)
			local len = rng.range(dice, 0.3, 1)
			local headed = p.head ~= nil
			world.step(st, { { mx = mx * len, my = my * len, kick = kick_held, through = rng.chance(dice, 0.1), reset = rng.chance(dice, 0.001) } })
			kicks = kicks + S.count(st.events, "kick")
			touches = touches + S.count(st.events, "touch")
			misses = misses + S.count(st.events, "miss")
			-- velocity is speed * facing, exactly, unless a wall or net is
			-- holding him up: then it is the (smaller) movement he really made
			local free_vx, free_vy = p.speed * trig.DIR_X[p.dir], p.speed * trig.DIR_Y[p.dir]
			-- (a header or a volley throws him at the ball, at any angle: the one
			-- movement that is not one of the 8 ways, plan 68)
			if p.head ~= nil or headed then
				local hc = st.cfg.head
				T.le(p.vx * p.vx + p.vy * p.vy, math.max(hc.dive_speed, hc.dive_follow, hc.jump_speed, hc.over_speed, hc.volley_speed, player.top_speed(st.cfg, p)) ^ 2 + 1e-9, "header, tick " .. i)
			elseif p.vx ~= free_vx or p.vy ~= free_vy then
				blocked = blocked + 1
				-- (a push off a post can add a little sideways)
				T.le(p.vx * p.vx + p.vy * p.vy, 2 * p.speed * p.speed + 1e-9, "tick " .. i)
			end
			T.le(p.speed, player.top_speed(st.cfg, p))
			T.ok(math.abs(p.x) <= g.wall_x - r + 1e-9 and math.abs(p.y) <= g.wall_y - r + 1e-9, "player inside the walls")
			T.ok(math.abs(b.x) <= g.wall_x and math.abs(b.y) <= g.wall_y and b.z >= 0, "ball inside the walls")
			T.ok(p.touch_cooldown >= 0 and p.swing_ticks >= 0 and b.at_ticks >= 0)
			if i % 1000 == 0 then
				local ok, why = S.check_plain(st)
				T.ok(ok, why)
			end
		end
		T.gt(touches, 20, "seed " .. seed .. ": the ball was played")
		T.gt(kicks, 3, "seed " .. seed .. ": and kicked")
		T.gt(misses, 3, "seed " .. seed .. ": and swung at and missed")
	end
end)
