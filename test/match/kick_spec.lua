-- Kicking: one button, two kicks. Tap = pass, hold = power kick, each always
-- the same strength; contact has to be timed.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local kick = require("match.sim.kick")
local ball = require("match.sim.ball")
local world = require("match.sim.world")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local player = require("match.sim.player")

-- No random kick error: the ball leaves exactly along the facing.
local TRUE = { kick = { error_base = 0, error_control = 0 } }

-- A standing player at (x, y) facing dir with the ball 0.6 m in front of him.
local function set_piece(opts)
	opts = opts or {}
	local dir = opts.dir or 1
	local x, y = opts.x or -30, opts.y or 0
	return Scenario.new({
		overrides = opts.overrides or TRUE,
		seed = opts.seed,
		player = { x = x, y = y, dir = dir },
		ball = { x = x + 0.6 * trig.DIR_X[dir], y = y + 0.6 * trig.DIR_Y[dir] },
	})
end

-- Follow the ball until it stops (or max ticks). Returns distance from the
-- kick point, highest point, and seconds to cover `mark` metres.
local function follow(sc, mark, max_ticks)
	local k = sc:find("kick")
	local apex, t_mark = 0, nil
	for _ = 1, max_ticks or 900 do
		sc:wait(1)
		local row = sc:now()
		apex = math.max(apex, row.bz)
		local d = math.sqrt((row.bx - k.x) ^ 2 + (row.by - k.y) ^ 2)
		if mark and not t_mark and d >= mark then
			t_mark = (row.tick - k.tick) / 60
		end
		if row.bvx == 0 and row.bvy == 0 and row.bvz == 0 then
			return d, apex, t_mark
		end
	end
	local row = sc:now()
	return math.sqrt((row.bx - k.x) ^ 2 + (row.by - k.y) ^ 2), apex, t_mark
end

----------------------------------------------------------------------------

T.test("a press shorter than hold_ticks is a pass, on the release tick, always at pass speed", function()
	local hold_ticks = S.config().kick.hold_ticks
	T.eq(hold_ticks, 10)
	for hold = 1, hold_ticks - 1 do
		local sc = set_piece()
		sc:kick(hold)
		local k = sc:find("kick")
		T.ok(k, "hold " .. hold)
		T.eq(k.tick, hold + 1, "contact on the tick the button is released")
		T.eq(k.kind, "pass", "hold " .. hold)
		T.eq(k.speed, sc.state.cfg.kick.pass_speed, "every pass is the same, hold " .. hold)
		T.eq(k.power, nil, "no power number")
		T.eq(k.charge, nil, "no charge number")
		T.eq(k.player, 1)
		T.eq(k.dir, 1)
		T.eq(k.volley, false)
		T.eq(sc.ball.at_kind, "pass")
		local row = sc:now()
		T.near(row.bvx, sc.state.cfg.kick.pass_speed, 0.3, "leaving at pass speed, less one tick of grass")
		T.eq(row.bvy, 0)
		local dist, apex = follow(sc)
		T.eq(apex, 0, "never leaves the grass")
		T.ok(dist > 15 and dist < 30, "a firm pass travels about 20 m, went " .. dist)
		T.eq(sc.ball.last_touch, 1)
		T.eq(sc:count("kick"), 1)
	end
end)

T.test("a hold that reaches hold_ticks is the power kick, struck on that tick without a release", function()
	-- (from x -35 he is in his own half,
	-- so the power kick is the punt: plan 19)
	local sc = set_piece({ x = -35 })
	local kc = sc.state.cfg.kick
	T.gt(sc.state.geom.half_length + 35, sc.state.geom.shot_zone, "set-up: beyond the shot zone")
	sc:hold_kick(kc.hold_ticks - 1)
	T.eq(sc:count("kick"), 0, "nothing yet")
	T.eq(sc.player.swing_ticks, 0)
	T.eq(sc.player.kick_spent, 0)
	sc:hold_kick(1)
	local k = sc:find("kick")
	T.ok(k, "struck while the button is still down")
	T.eq(k.tick, kc.hold_ticks)
	T.eq(k.kind, "power")
	T.eq(k.style, "punt")
	local power = kick.launch_speed(sc.state.cfg, sc.player, "power", "punt")
	T.eq(k.speed, power)
	T.eq(k.power, nil)
	T.eq(k.charge, nil)
	T.eq(sc.ball.at_kind, "power")
	T.eq(sc.player.kick_spent, 1, "this press is used up")
	local row = sc:now()
	T.near(math.sqrt(row.bvx ^ 2 + row.bvy ^ 2 + row.bvz ^ 2), power, 0.6, "a hard kick, a little under full speed after one tick of drag")
	sc.input.kick = false
	local dist, apex, t15 = follow(sc, 15)
	-- a punt is sent well up (plans 19 to 21): higher than a shot ever flies
	T.gt(apex + 2 * sc.state.cfg.ball.radius, kc.shot_top, "the punt goes up: " .. apex)
	T.lt(t15, 0.6, "15 m in about half a second: " .. t15) -- about 0.46 s at the 33 m/s power kick
	T.eq(sc:count("kick"), 1, "letting go afterwards did not kick")
	T.eq(sc:count("miss"), 0)
	-- against the pass
	local pass = set_piece({ x = -35 })
	pass:pass()
	local pass_dist, _, pass_t15 = follow(pass, 15)
	T.gt(dist, 2 * pass_dist)
	T.gt(pass_t15, 1.6 * t15) -- about 1.7 times at 21 against 33 m/s
end)

T.test("two kicks and nothing in between: every hold length gives exactly one of them", function()
	local kc = S.config().kick
	local power = kick.launch_speed(S.config(), { role = "outfield", attrs = {} }, "power", "punt")
	-- the kick, and the ball as it is 40 ticks after it, for a press of `hold` ticks
	local function outcome(hold)
		local sc = set_piece({ x = -35 })
		sc:kick(hold)
		local k = sc:find("kick")
		sc:wait(math.max(0, k.tick + 40 - sc.state.tick))
		T.eq(sc:count("kick"), 1, "one kick for a hold of " .. hold)
		T.eq(sc:count("miss"), 0)
		local row = sc.trace[k.tick + 40]
		row.kx = k.x
		return k, row
	end
	local _, pass_row = outcome(1)
	local _, power_row = outcome(kc.hold_ticks)
	T.gt(power_row.bx, pass_row.bx + 6) -- the power kick is well ahead (about 7 m at 32 against 21 m/s, plan 10)
	for hold = 1, 3 * kc.hold_ticks do
		local k, row = outcome(hold)
		local pass = hold < kc.hold_ticks
		local want = pass and pass_row or power_row
		T.eq(k.kind, pass and "pass" or "power", "hold " .. hold)
		T.eq(k.speed, pass and kc.pass_speed or power, "hold " .. hold)
		T.eq(k.tick, pass and (hold + 1) or kc.hold_ticks, "hold " .. hold)
		for _, f in ipairs({ "by", "bz", "bvx", "bvy", "bvz", "spin" }) do
			T.eq(row[f], want[f], "hold " .. hold .. ": the ball's " .. f .. " is the same as every other " .. k.kind)
		end
		-- (he is still bringing the ball to his feet, so the kick point moves a little)
		T.near(row.bx - k.x, want.bx - want.kx, 1e-9, "hold " .. hold .. ": it has gone exactly as far as every other " .. k.kind)
	end
	local long = set_piece({ x = -35 })
	long:kick(300)
	T.eq(long:count("kick"), 1, "five seconds on the button is still one power kick")
	T.eq(long:find("kick").tick, kc.hold_ticks)
end)

T.test("a spent press does nothing more: holding on and letting go do not kick, a new press does", function()
	local sc = set_piece()
	local kc = sc.state.cfg.kick
	sc:hold_kick(kc.hold_ticks)
	T.eq(sc:count("kick"), 1)
	-- the ball is put back at his feet while the button is still down
	sc:hold_kick(20)
	sc:place_ball(sc.player.x + 0.6, sc.player.y)
	sc:hold_kick(40)
	T.eq(sc.player.kick_spent, 1)
	T.eq(sc.player.swing_ticks, 0)
	T.eq(sc:count("kick"), 1, "still held: nothing")
	sc:release(1)
	T.eq(sc.player.kick_spent, 0)
	sc:wait(30)
	T.eq(sc:count("kick"), 1, "letting go: nothing")
	T.eq(sc:count("miss"), 0, "and no swing either")
	sc:pass()
	T.eq(sc:count("kick"), 2, "a new press kicks")
	T.eq(sc:last("kick").kind, "pass")
	sc:place_ball(sc.player.x + 0.6, sc.player.y)
	sc:wait(kc.cooldown_ticks)
	sc:power()
	T.eq(sc:count("kick"), 3)
	T.eq(sc:last("kick").kind, "power")
end)

T.test("hold_ticks tuned in the middle of a press: exactly one kick, never two, never none", function()
	-- press for `before` ticks, set hold_ticks, hold `after` more, release, wait
	local function play(before, value, after)
		local sc = set_piece()
		sc:hold_kick(before)
		T.ok(world.tune(sc.state, "kick", "hold_ticks", value))
		if after > 0 then
			sc:hold_kick(after)
		end
		sc:release(1):wait(40)
		T.eq(sc:count("miss"), 0)
		return sc
	end
	-- shortened below the time already held: it goes on the very next tick
	local sc = play(5, 3, 30)
	T.eq(sc:count("kick"), 1, "shortened: no double kick")
	T.eq(sc:find("kick").tick, 6, "shortened: no lost kick")
	T.eq(sc:find("kick").kind, "power")
	-- shortened, and let go on that next tick: he never held through the new time
	sc = play(5, 3, 0)
	T.eq(sc:count("kick"), 1)
	T.eq(sc:find("kick").tick, 6)
	T.eq(sc:find("kick").kind, "pass")
	-- lengthened before it went: it goes at the new time, once
	sc = play(5, 20, 40)
	T.eq(sc:count("kick"), 1, "lengthened: one kick")
	T.eq(sc:find("kick").tick, 20)
	T.eq(sc:find("kick").kind, "power")
	-- lengthened, then let go before the new time: a pass
	sc = play(5, 20, 7)
	T.eq(sc:count("kick"), 1)
	T.eq(sc:find("kick").tick, 13)
	T.eq(sc:find("kick").kind, "pass")
	-- lengthened after it went: the press is spent, it does not go again
	sc = play(12, 20, 40)
	T.eq(sc:count("kick"), 1, "lengthened after the kick: no second kick")
	T.eq(sc:find("kick").tick, 10)
	-- shortened after it went: the same
	sc = play(12, 3, 40)
	T.eq(sc:count("kick"), 1, "shortened after the kick: no second kick")
	T.eq(sc:find("kick").tick, 10)
	-- tuned on every tick of a long press
	sc = set_piece()
	for i = 1, 60 do
		world.tune(sc.state, "kick", "hold_ticks", 2 + (i * 7) % 25)
		sc:hold_kick(1)
	end
	sc:release(1):wait(40)
	T.eq(sc:count("kick"), 1, "one kick whatever the knob does")
end)

T.test("hold_ticks is never taken as less than 2: a tap is always a pass", function()
	for _, value in ipairs({ -5, 0, 1, 1.9, 2 }) do
		T.eq(kick.hold_ticks(S.config({ kick = { hold_ticks = value } })), 2)
		local sc = set_piece({ overrides = { kick = { hold_ticks = value, error_base = 0, error_control = 0 } } })
		sc:pass()
		T.eq(sc:find("kick").kind, "pass", "hold_ticks " .. value)
		T.eq(sc:find("kick").tick, 2)
		sc = set_piece({ overrides = { kick = { hold_ticks = value, error_base = 0, error_control = 0 } } })
		sc:hold_kick(2)
		T.eq(sc:find("kick").kind, "power", "hold_ticks " .. value)
		T.eq(sc:find("kick").tick, 2)
	end
	T.eq(kick.hold_ticks(S.config({ kick = { hold_ticks = 0 / 0 } })), 2)
	T.eq(kick.hold_ticks(S.config({ kick = { hold_ticks = math.huge } })), 2)
	T.eq(kick.hold_ticks(S.config({ kick = { hold_ticks = 7.9 } })), 7)
end)

T.test("speed and loft of each kick come from its own config values", function()
	-- (plans 19 and 30: kick.power_loft and the low drive are gone. A hold
	-- kick beyond the shot zone is the punt, at kick.punt_loft; within it
	-- the shot, which spends none of its speed on height: that is its
	-- flight plan, see shot_spec)
	-- (the striker is a 10 for shooting, so that he has the whole of
	-- power_speed: the shares are the ratings test's, below)
	local over = {
		kick = { pass_speed = 11, pass_loft = 0.3, power_speed = 25, punt_loft = 0.5, punt_lift = 0, error_base = 0, error_control = 0 },
		attrs = { default = { shooting = 1 } },
	}
	local cfg = S.config(over)
	-- the loft a kick left the foot at, read off the ball after the one tick
	-- it has flown on the tick it was struck (gravity has had that tick; air
	-- drag acts along the ball's line and leaves the loft alone)
	local function loft_of(row)
		local vz = row.bvz + cfg.ball.gravity / cfg.sim.hz
		return vz / math.sqrt(row.bvx ^ 2 + row.bvy ^ 2 + vz ^ 2)
	end
	local sc = set_piece({ overrides = over })
	sc:pass()
	local k = sc:find("kick")
	T.eq(k.style, "pass")
	T.eq(k.speed, 11)
	T.near(loft_of(sc.trace[k.tick]), 0.3, 0.005, "the pass is chipped")
	sc = set_piece({ overrides = over }) -- x -30: beyond the shot zone
	sc:power()
	k = sc:find("kick")
	T.eq(k.style, "punt")
	T.eq(k.speed, 25)
	T.near(loft_of(sc.trace[k.tick]), 0.5, 0.005, "punt_loft is the punt's own loft, not added to pass_loft")
	sc = set_piece({ overrides = over, x = cfg.pitch.length / 2 - 15 }) -- 15 m out: a shot
	sc:power()
	k = sc:find("kick")
	T.eq(k.style, "shot")
	T.eq(k.speed, 25)
	local row = sc.trace[k.tick]
	T.near(math.sqrt(row.bvx ^ 2 + row.bvy ^ 2), 25, 0.1, "a shot: all of its speed along the grass")
	-- loft_max caps every loft; a shot has none of its own
	cfg = S.config({ kick = { pass_loft = 2, punt_loft = 2, finish_loft = 2, loft_max = 0.4 } })
	T.eq(kick.launch_loft(cfg, "pass"), 0.4)
	T.eq(kick.launch_loft(cfg, "pass", "finish"), 0.4)
	T.eq(kick.launch_loft(cfg, "power", "punt"), 0.4)
	T.eq(kick.launch_loft(cfg, "power", "shot"), 0)
	T.eq(kick.launch_loft(S.config({ kick = { punt_loft = -1 } }), "power", "punt"), 0)
	T.eq(kick.launch_speed(S.config({ kick = { pass_speed = -3 } }), { attrs = {} }, "pass"), 0)
end)

T.test("the removed power machinery is gone from the config, the state and the module", function()
	local kc = S.config().kick
	for _, key in ipairs({ "tap_ticks", "max_charge_ticks", "power_curve", "speed_min", "speed_max", "loft_base", "loft_power" }) do
		T.eq(kc[key], nil, "kick." .. key)
	end
	local sc = set_piece()
	sc:hold_kick(5)
	for _, field in ipairs({ "kick_charge", "kick_power", "swing_power", "swing_charge" }) do
		T.eq(sc.player[field], nil, "player." .. field)
	end
	T.eq(sc.ball.at_power, nil)
	T.eq(sc.state.pads[1].kick_last_ticks, nil)
	T.eq(kick.power, nil)
end)

T.test("the ball leaves along the facing, in each of the 8 directions", function()
	for dir = 1, 8 do
		for _, kind in ipairs({ "pass", "power" }) do
			local sc = set_piece({ dir = dir, x = 0, y = 0 })
			sc[kind](sc)
			local k = sc:find("kick")
			T.eq(k.kind, kind)
			T.eq(k.dir, dir)
			local row = sc:now()
			local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
			T.near(row.bvx * fy - row.bvy * fx, 0, 1e-9, "direction " .. dir .. ": nothing sideways")
			T.gt(row.bvx * fx + row.bvy * fy, 14)
		end
	end
end)

T.test("no aiming help: the stick does not steer the kick, only the facing does", function()
	-- facing +x, ball in front, stick pushed to +y on the very tick of
	-- release. Plan 13: the press has locked his run, release tick included,
	-- so he does not turn and the pass leaves the way he was facing
	local sc = set_piece({ x = 0 })
	sc:hold_kick(3)
	sc:stick(3):release(1)
	local k = sc:find("kick")
	T.ok(k)
	T.eq(k.kind, "pass")
	T.eq(k.dir, 1, "the kick follows the facing he had")
	T.gt(sc:now().bvx, 14)
	T.eq(sc:now().bvy, 0)
	-- the same for the power kick: the stick moves on the tick the hold runs out
	sc = set_piece({ x = 0 })
	sc:hold_kick(sc.state.cfg.kick.hold_ticks - 1)
	sc:stick(3):hold_kick(1)
	k = sc:find("kick")
	T.ok(k)
	T.eq(k.kind, "power")
	T.eq(k.dir, 1)
	T.gt(sc:now().bvx, 25)
	-- (the stick, held to the left of the kick, curls it from the next tick)
	sc:hold_kick(1)
	T.gt(sc.ball.at_curl, 0)
	-- the stick on the tick the button goes down still counts: he turns to
	-- it and that is the way the kick goes
	sc = set_piece({ x = 0 })
	sc:stick(3):hold_kick(1)
	T.eq(sc.player.dir, 3, "the press tick's stick is the direction he keeps")
end)

----------------------------------------------------------------------------
-- Plan 13: the kick button locks the run. From the tick after the press
-- until that press's kick has gone or the button is let go, the stick
-- neither moves nor turns him; it is left to aftertouch.
----------------------------------------------------------------------------

-- a player alone, far from the ball, running or standing
local function loose_player(dir)
	return Scenario.new({ overrides = TRUE, player = { x = 0, y = 0, dir = dir or 1 }, ball = { x = -30, y = 20 } })
end

T.test("plan 13: a held kick button keeps him running the way he was, whatever the stick does", function()
	local sc = loose_player(1)
	sc:run(1, 5)
	local top = sc.player.speed
	T.gt(top, 0)
	sc:hold_kick(1) -- the press, still running +x
	local y0 = sc.player.y
	for _, d in ipairs({ 3, 5, 7, 0, 4 }) do
		local x0 = sc.player.x
		sc:stick(d):hold_kick(1)
		T.eq(sc.player.dir, 1, "facing held with the stick at " .. d)
		T.eq(sc.player.move_dir, 1)
		T.eq(sc.player.speed, top, "still flat out")
		T.near(sc.player.x - x0, top * sc.state.dt, 1e-9)
		T.eq(sc.player.y, y0)
	end
end)

T.test("plan 13: pressed while standing, he stays standing and keeps his facing", function()
	local sc = loose_player(1)
	sc:hold_kick(1)
	for _, d in ipairs({ 3, 5, 2 }) do
		sc:stick(d):hold_kick(1)
		T.eq(sc.player.dir, 1)
		T.eq(sc.player.speed, 0)
		T.eq(sc.player.x, 0)
		T.eq(sc.player.y, 0)
	end
	-- pressed while slowing down, he goes on slowing
	sc = loose_player(1)
	sc:run(1, 5):stop(1)
	local slowing = sc.player.speed
	sc:hold_kick(1)
	sc:stick(3):hold_kick(1)
	T.lt(sc.player.speed, slowing)
	T.eq(sc.player.dir, 1)
end)

T.test("plan 13: the lock ends when the button is let go, the tick after the release", function()
	local sc = loose_player(1)
	sc:run(1, 5):hold_kick(2)
	sc:stick(3):hold_kick(2)
	T.eq(sc.player.dir, 1)
	sc:release(1) -- the release tick is still locked (a pass leaves his way)
	T.eq(sc.player.dir, 1)
	sc:wait(1)
	T.eq(sc.player.dir, 3, "the stick steers him again")
	T.eq(sc.player.move_dir, 3)
end)

T.test("plan 13: the lock ends when the power kick has gone, with the button still down", function()
	local hold = S.config().kick.hold_ticks
	-- with the ball at his feet the kick goes on the tick the hold runs out
	local sc = set_piece({ x = 0 })
	sc:hold_kick(2)
	sc:stick(3):hold_kick(hold - 2)
	T.ok(sc:find("kick"))
	T.eq(sc.player.dir, 1, "locked up to and on the tick of the kick")
	-- he stands and watches it (plan 14), then the stick is his again
	sc:hold_kick(S.config().kick.watch_ticks)
	T.eq(sc.player.dir, 1, "standing, watching the shot")
	sc:hold_kick(1)
	T.eq(sc.player.dir, 3, "then the stick is his again, button still held")
	-- with no ball to hit the swing stays open: locked until it misses
	sc = loose_player(1)
	sc:hold_kick(1)
	sc:stick(3)
	T.ok(sc:wait_until(function()
		sc.input.kick = true
		return sc:find("miss") ~= nil
	end, hold + sc.state.cfg.kick.swing_window_ticks + 2))
	T.eq(sc.player.dir, 1, "locked while the swing was open")
	sc:hold_kick(1)
	T.eq(sc.player.dir, 3, "free once it has missed")
	-- and holding on never locks him again: one lock per press
	sc:stick(5):hold_kick(1)
	T.eq(sc.player.dir, 5)
end)

T.test("plan 13: a stick moved during the press goes to aftertouch, not to the kick's line", function()
	-- running +x with the ball, press, then stick square left for the rest of
	-- the hold: the shot leaves along +x and curls left from the first tick
	-- of its flight (aftertouch is read before the kick on the kick's own tick)
	local over = { kick = { error_base = 0, error_control = 0 }, keeper = { active = 0 }, dribble = { sticky = 1 } }
	local sc = Scenario.new({ overrides = over, player = { x = -30, y = 0, dir = 1 }, ball = { x = -29.4, y = 0 } })
	sc:run(1, 20)
	T.eq(sc.ball.owner, sc.player.id, "he is carrying it")
	sc:hold_kick(1)
	sc:stick(3)
	T.ok(sc:wait_until(function()
		sc.input.kick = true
		return sc:find("kick") ~= nil
	end, S.config().kick.hold_ticks + 1))
	local k = sc:find("kick")
	T.eq(k.kind, "power")
	T.eq(k.dir, 1, "the shot leaves the way he was running")
	T.eq(sc.player.y, 0, "he never left his line")
	T.eq(sc.ball.at_dir, 1)
	T.eq(sc.ball.at_curl, 0)
	sc:hold_kick(1)
	T.gt(sc.ball.at_curl, 0, "curl to the left starts on the first tick of flight")
	sc:hold_kick(12)
	T.gt(sc.ball.y, 0.1, "and the ball bends left")
end)

-- ---------------------------------------------------------------------------
-- Plan 14: he stands and watches his shot
-- ---------------------------------------------------------------------------

local function carrying(kick_over)
	local k = { error_base = 0, error_control = 0 }
	for name, v in pairs(kick_over or {}) do
		k[name] = v
	end
	local over = { kick = k, keeper = { active = 0 }, dribble = { sticky = 1 } }
	local sc = Scenario.new({ overrides = over, player = { x = -30, y = 0, dir = 1 }, ball = { x = -29.4, y = 0 } })
	sc:run(1, 20)
	T.eq(sc.ball.owner, sc.player.id, "he is carrying it")
	return sc
end

T.test("plan 14: after a power kick he stops where he struck it and watches, then runs again", function()
	-- the owner: "they should stop running briefly to watch where the shot
	-- goes, at the point of dispatch (so they stay where they were when they
	-- struck the ball)"
	local sc = carrying()
	local p = sc.player
	local watch = sc.state.cfg.kick.watch_ticks
	T.gt(watch, 0, "the shipped build has him watch")
	local top = p.speed
	T.gt(top, 0)
	sc:power()
	local k = sc:find("kick")
	T.ok(k)
	T.eq(k.kind, "power")
	T.eq(p.speed, 0, "stopped dead on the tick of the kick, no slide")
	T.eq(p.vx, 0)
	T.eq(p.vy, 0)
	T.eq(p.watch_ticks, watch)
	local x0, y0 = p.x, p.y
	-- whatever the stick does he stays on the spot and keeps his facing
	local dirs = { 3, 5, 7, 0, 2 }
	for i = 1, watch do
		sc:run(dirs[i % 5 + 1], 1)
		T.eq(p.x, x0, "tick " .. i)
		T.eq(p.y, y0)
		T.eq(p.dir, 1)
		T.eq(p.speed, 0)
		T.eq(p.move_dir, 0)
	end
	T.eq(p.watch_ticks, 0)
	-- then the stick is his again, at full pace at once
	sc:run(3, 1)
	T.eq(p.dir, 3)
	T.eq(p.speed, top)
	T.gt(p.y, y0)
end)

T.test("plan 14: while he stands the stick still bends the ball", function()
	local sc = carrying()
	sc:power()
	T.ok(sc:find("kick"))
	local y0 = sc.player.y
	sc:run(3, 14)
	T.gt(sc.ball.at_curl, 0, "curl to the left")
	T.gt(sc.ball.y, 0.1, "the ball bends left")
	T.eq(sc.player.y, y0, "and he does not follow the stick")
end)

T.test("plan 14: a pass does not stop him, and watch_ticks 0 turns the stand off", function()
	local sc = carrying()
	local p = sc.player
	local top = p.speed
	sc:pass()
	T.eq(sc:find("kick").kind, "pass")
	T.eq(p.watch_ticks, 0)
	T.eq(p.speed, top, "still flat out")
	local x0 = p.x
	sc:wait(1)
	T.gt(p.x, x0)
	-- the knob at 0: the power kick does not stop him either
	sc = carrying({ watch_ticks = 0 })
	p = sc.player
	sc:power()
	T.eq(sc:find("kick").kind, "power")
	T.eq(p.watch_ticks, 0)
	T.eq(p.speed, top)
	x0 = p.x
	sc:run(1, 1)
	T.gt(p.x, x0)
end)

T.test("the stray of a punt is small, seeded and shrinks with passing", function()
	-- (from x -30 the power kick is the punt. A shot or a finish never
	-- strays: shot_spec)
	local function spread(passing, seed)
		local sc = set_piece({ overrides = {}, seed = seed })
		sc.player.attrs.passing = passing
		sc:power()
		T.eq(sc:find("kick").style, "punt", "set-up")
		local row = sc:now()
		return row.bvy / row.bvx
	end
	local cfg = S.config()
	local worst_poor, worst_good = 0, 0
	for seed = 1, 60 do
		worst_poor = math.max(worst_poor, math.abs(spread(0, seed)))
		worst_good = math.max(worst_good, math.abs(spread(1, seed)))
	end
	T.le(worst_good, cfg.kick.error_base + 1e-12)
	T.le(worst_poor, cfg.kick.error_base + cfg.kick.error_control + 1e-12)
	T.gt(worst_poor, 2 * worst_good)
	T.lt(worst_poor, 0.05, "even a poor player is within 3 degrees")
	T.eq(spread(0.5, 4), spread(0.5, 4), "same seed, same kick")
	T.ne(spread(0.5, 4), spread(0.5, 5))
end)

T.test("the power kick and the finish have his shooting rating's share of their speeds; the pass is the same for everybody", function()
	-- (the owner, 28 Nov 2026: a 10 is the base and everything below it a
	-- share of that; HOW HARD he strikes it, always the same, never where)
	local cfg = S.config()
	local kc = cfg.kick
	-- the punt, the pass, the shot and the finish as they are really struck
	local function speed(attrs, kind, gap)
		local sc = set_piece({ x = gap and (cfg.pitch.length / 2 - gap) or nil })
		for name, v in pairs(attrs) do
			sc.player.attrs[name] = v
		end
		if kind == "finish" then
			sc:finish()
		else
			sc[kind](sc)
		end
		local k = sc:find("kick")
		return k.speed, k.style
	end
	local kicks = {
		{ kind = "power", style = "punt", base = kc.power_speed },
		{ kind = "power", gap = 20, style = "shot", base = kc.power_speed },
		{ kind = "finish", gap = 6, style = "finish", base = kc.finish_speed },
	}
	for _, c in ipairs(kicks) do
		local function at(n)
			local v, style = speed({ shooting = (n - 1) / 9 }, c.kind, c.gap)
			T.eq(style, c.style, "set-up")
			return v
		end
		T.eq(at(10), c.base, c.style .. ": a 10 has the whole of it")
		T.eq(at(5), c.base * kc.shooting_5, c.style .. ": a 5")
		T.eq(at(1), c.base * kc.shooting_1, c.style .. ": a 1")
		T.near(at(3), c.base * (kc.shooting_1 + kc.shooting_5) / 2, 1e-9, c.style .. ": a 3, half way from a 1 to a 5")
		T.near(at(7.5), c.base * (kc.shooting_5 + 1) / 2, 1e-9, c.style .. ": half way from a 5 to a 10")
		T.eq((speed({}, c.kind, c.gap)), c.base * kc.shooting_5, c.style .. ": the shipped player is a 5")
		for n = 2, 10 do
			T.gt(at(n), at(n - 1), c.style .. ": a " .. n .. " strikes it harder than a " .. (n - 1))
		end
		-- nothing else he is rated for changes it
		for name in pairs(cfg.attrs.default) do
			if name ~= "shooting" then
				T.eq((speed({ [name] = 0 }, c.kind, c.gap)), c.base * kc.shooting_5, c.style .. ", " .. name .. " 0")
				T.eq((speed({ [name] = 1 }, c.kind, c.gap)), c.base * kc.shooting_5, c.style .. ", " .. name .. " 1")
			end
		end
	end
	for _, v in ipairs({ 0, 0.5, 1 }) do
		T.eq((speed({ shooting = v, passing = v }, "pass")), kc.pass_speed, "a pass")
	end
	-- anyone who is not an outfield player has a 5's
	local anyone = { attrs = { shooting = 1 } }
	T.eq(kick.launch_speed(cfg, anyone, "power"), kc.power_speed * kc.shooting_5)
	T.eq(kick.launch_speed(cfg, anyone, "pass"), kc.pass_speed)
	-- the tap finish is a shot: its own speed (plan 19)
	T.eq(kick.launch_speed(cfg, anyone, "pass", "finish"), kc.finish_speed * kc.shooting_5)
end)

T.test("a mistimed kick misses: ball out of reach for the whole swing is left untouched", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 2.5, y = 0 } })
	local before = util.hash(sc.ball)
	sc:pass()
	local window = sc.state.cfg.kick.swing_window_ticks
	T.eq(sc.player.swing_ticks, window, "the swing is open")
	T.eq(sc.player.swing_kind, "pass")
	sc:wait(window - 1)
	T.eq(sc:count("miss"), 0)
	sc:wait(1)
	T.eq(sc:count("miss"), 1, "the window closes after swing_window_ticks")
	T.eq(sc:find("miss").player, 1)
	T.eq(sc:find("miss").kind, "pass")
	T.eq(sc:find("miss").power, nil)
	T.eq(sc.player.swing_ticks, 0)
	-- the power kick swings while the button is still down, and misses the same way
	sc:hold_kick(sc.state.cfg.kick.hold_ticks)
	T.eq(sc.player.swing_ticks, window, "the power swing is open")
	T.eq(sc.player.swing_kind, "power")
	sc:hold_kick(window - 1)
	T.eq(sc:count("miss"), 1)
	sc:hold_kick(1)
	T.eq(sc:count("miss"), 2)
	T.eq(sc:last("miss").kind, "power")
	sc:hold_kick(30):release(1)
	T.eq(sc:count("miss"), 2, "one swing per press")
	sc:wait(60)
	T.eq(sc:count("kick"), 0)
	T.eq(sc:count("touch"), 0)
	T.eq(util.hash(sc.ball), before, "the ball has not been touched or moved")
	T.eq(sc.ball.last_touch, 0)
end)

-- The speed a ball rolled along the grass needs to cover `dist` m in `ticks`
-- ticks under the ball config bc, found by rolling it tick by tick as
-- ball.step does away from every obstacle.
local function roll_speed_in(bc, dist, ticks)
	local function covered(v)
		local d = 0
		for _ = 1, ticks do
			local s = ball.roll_distance(bc, v, 1 / 60)
			if s == 0 then
				break
			end
			d = d + s
			v = v - (bc.roll_decel + bc.roll_drag * v) / 60
			if v <= 0 then
				break
			end
		end
		return d
	end
	local lo, hi = 0, bc.max_speed
	for _ = 1, 60 do
		local mid = (lo + hi) / 2
		if covered(mid) < dist then
			lo = mid
		else
			hi = mid
		end
	end
	return hi
end

T.test("timing: a ball arriving inside the swing window is struck on first contact", function()
	-- a ball rolling in from 6 m that is inside his reach a few ticks before a
	-- swing opened on tick 28 closes, whatever the grass friction (about 11 m/s
	-- on plan 05's)
	local cfg = S.config(TRUE)
	local vin = roll_speed_in(cfg.ball, 6 - cfg.kick.reach, 28 + cfg.kick.swing_window_ticks - 3)
	local function attempt(release_tick)
		-- he stands and swings
		local sc = Scenario.new({ overrides = TRUE, player = { x = 0, y = 0, dir = 1 }, ball = { x = 6, y = 0, vx = -vin } })
		sc:wait(release_tick - 2):pass() -- the tap comes up on release_tick
		sc:wait(40)
		return sc
	end
	-- far too early: the swing is over before the ball is there
	local early = attempt(5)
	T.eq(early:count("kick"), 0)
	T.eq(early:count("miss"), 1)
	T.lt(early:find("miss").tick, 20)
	-- just early: the window is still open when it arrives; first contact kicks it
	local good = attempt(28)
	local k = good:find("kick")
	T.ok(k, "kicked")
	T.gt(k.tick, 28, "contact came after the release, when the ball arrived")
	T.eq(good:count("miss"), 0)
	T.eq(good:count("touch"), 0, "struck first time, not trapped")
	T.gt(good:now().bvx, 5, "sent back where it came from")
	local reach = good.state.cfg.kick.reach
	T.near(k.x, reach, 0.2, "struck at the edge of his reach")
	T.eq(k.kind, "pass")
	-- the power kick waits for the ball in the same way, with the button still down
	local held = Scenario.new({ overrides = TRUE, player = { x = 0, y = 0, dir = 1 }, ball = { x = 6, y = 0, vx = -vin } })
	held:wait(28 - held.state.cfg.kick.hold_ticks):hold_kick(60)
	T.eq(held:count("kick"), 1)
	local hk = held:find("kick")
	T.eq(hk.kind, "power")
	T.eq(hk.tick, k.tick, "first contact, on the same tick as the pass was")
	T.near(hk.x, k.x, 1e-9)
	T.eq(held:count("miss"), 0)
	T.eq(held:count("touch"), 0)
	-- never pressing: the ball just arrives and is gathered
	local idle = Scenario.new({ overrides = TRUE, player = { x = 0, y = 0, dir = 1 }, ball = { x = 6, y = 0, vx = -vin } })
	idle:wait(80)
	T.eq(idle:count("kick"), 0)
	T.eq(idle:find("touch").kind, "gather")
	T.eq(idle.ball.owner, 1)
end)

T.test("the kick zone reaches further ahead than to the side, and hardly behind", function()
	local front, back = 1.4, 0.4
	T.ok(kick.in_reach(1.39, 0, front, back))
	T.no(kick.in_reach(1.41, 0, front, back))
	T.ok(kick.in_reach(-0.39, 0, front, back))
	T.no(kick.in_reach(-0.41, 0, front, back))
	local side = math.sqrt(front * back)
	T.ok(kick.in_reach(0, side - 0.01, front, back))
	T.no(kick.in_reach(0, side + 0.01, front, back))
	T.ok(kick.in_reach(0, -(side - 0.01), front, back), "symmetric")
	T.no(kick.in_reach(0.5, 0, 0, 0), "a degenerate zone holds nothing")
end)

T.test("a ball he does not own cannot be kicked from behind him or from too far to the side", function()
	-- the swing is already open (so he gathers nothing) when the ball is put there
	-- wide of the zone: further out than its side reach, sqrt(reach * reach_back)
	local kc = S.config().kick
	local WIDE = math.sqrt(kc.reach * kc.reach_back) + 0.25
	local function swing_at(x, y)
		local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 20, y = 20 } })
		sc:pass()
		T.gt(sc.player.swing_ticks, 0)
		sc:place_ball(x, y)
		sc:wait(20)
		return sc
	end
	local sc = swing_at(-0.8, 0)
	T.eq(sc:count("kick"), 0, "behind him")
	T.eq(sc:count("miss"), 1)
	sc = swing_at(0.3, WIDE)
	T.eq(sc:count("kick"), 0, "too far out to the side")
	T.eq(sc:count("miss"), 1)
	sc = swing_at(0.3, 0.6)
	T.eq(sc:count("kick"), 1, "inside the zone")
	T.eq(sc:find("kick").tick, 3, "first time, on the tick it was there")
	T.eq(#sc:touches("gather"), 0)
	local p = { id = 9, x = 0, y = 0, fx = 1, fy = 0 }
	T.ok(kick.can_reach(Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.3, y = 0.6 } }).state, p))
	T.no(kick.can_reach(Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.3, y = WIDE } }).state, p))
end)

T.test("the ball he owns can be struck anywhere in front of him, and only there", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 20, y = 20 } })
	local st, p, b = sc.state, sc.player, sc.ball
	local function reach(x, y, owner)
		b.x, b.y, b.owner = x, y, owner
		return kick.can_reach(st, p)
	end
	local kc = S.config().kick
	local wide = math.sqrt(kc.reach * kc.reach_back) + 0.25 -- wide of the zone's side reach
	T.no(reach(0.3, wide, 0), "outside the kick zone, nobody's")
	T.ok(reach(0.3, wide, 1), "the same place, his")
	T.ok(reach(0, 1.5, 1), "level with him")
	T.no(reach(-0.5, 0.5, 1), "behind him and outside the zone: not yet")
	T.ok(reach(-0.3, 0, 1), "the kick zone still counts for his own ball")
	T.no(reach(0.3, wide, 2), "somebody else's ball is nobody's to him")
	b.z = st.cfg.kick.max_contact_height + 0.1
	T.no(reach(0.5, 0, 1), "too high is too high, his or not")
end)

T.test("volleys (no header of his: head.lua off): the same button and timing for a ball in the air below contact height", function()
	local kc = S.config().kick
	-- a ball dropping in front of him
	local function new()
		local sc = Scenario.new({ overrides = TRUE, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.8, y = 0, z = 3.0 } })
		sc.state.cfg.head = nil -- a press under a ball in the air is a header or a volley of head.lua's (plan 68); this is the kick's own
		return sc
	end
	local function drop(release_tick)
		local sc = new()
		sc:wait(release_tick - 2):pass() -- the tap comes up on release_tick
		sc:wait(30)
		return sc
	end
	-- When the falling ball is first low enough to strike, measured on the
	-- same drop with nothing pressed (ball.gravity sets it: 3 m took 47 ticks
	-- at 9.81, about 30 at 25). The foot looks for it at step 5 of a tick,
	-- before the ball moves, so the first tick it can be met is the next one.
	local free = new()
	T.ok(free:wait_until(function(s)
		return s:now().bz <= kc.max_contact_height
	end, 300))
	T.gt(free:now().bz, 0, "set-up: still in the air when it is low enough")
	local first = free:now().tick + 1
	-- released when it is low enough: a volley straight away
	local sc = drop(first)
	local k = sc:find("kick")
	T.ok(k)
	T.eq(k.tick, first)
	T.eq(k.volley, true)
	T.gt(k.z, 0)
	T.le(k.z, kc.max_contact_height)
	T.gt(sc.trace[k.tick].bvx, 14)
	-- released while it is still well above the foot, but inside the window:
	-- contact waits until the ball has dropped to contact height
	local early = first - math.floor(kc.swing_window_ticks / 2)
	sc = drop(early)
	k = sc:find("kick")
	T.ok(k)
	T.gt(k.tick, early)
	T.eq(k.tick, first, "hit as soon as it was low enough")
	T.eq(k.volley, true)
	T.le(k.z, kc.max_contact_height)
	-- released much too early: a miss, and the ball just bounces
	sc = drop(first - kc.swing_window_ticks - 5)
	T.eq(sc:count("kick"), 0)
	T.eq(sc:count("miss"), 1)
	-- a ball flying past above contact height is not kickable at all
	sc = Scenario.new({ overrides = { ball = { gravity = 0 }, sandbox = { dead_reset_ticks = 100000 } }, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.8, y = 0, z = 1.2 } })
	sc.state.cfg.head = nil
	sc:pass()
	sc:wait(20)
	T.eq(sc:count("kick"), 0)
end)

T.test("he keeps running while the button is down, and neither kick is spoiled by the dribble", function()
	for _, hold in ipairs({ 1, 5, 9, 10, 24, 50 }) do
		for phase = 0, 50, 5 do
			-- (watch_ticks 0: this is about the run up to the kick, not the
			-- stand after a power kick, plan 14)
			local sc = Scenario.new({ seed = 3, overrides = { kick = { watch_ticks = 0 } }, player = { x = -30, y = 0, dir = 1 }, ball = { x = -29.4, y = 0 } })
			local kc = sc.state.cfg.kick
			sc:run(1, 100 + phase)
			sc:hold_kick(hold)
			T.eq(sc.player.speed, player.top_speed(sc.state.cfg, sc.player), "flat out while the button is down")
			T.eq(sc.player.dir, 1)
			sc:release(1)
			local k = sc:find("kick")
			local label = "hold " .. hold .. " phase " .. phase
			T.ok(k, label .. ": the kick connected")
			if hold < kc.hold_ticks then
				T.eq(k.kind, "pass", label)
				T.eq(k.tick, 100 + phase + hold + 1, label .. ": on the release tick")
			else
				T.eq(k.kind, "power", label)
				T.eq(k.tick, 100 + phase + kc.hold_ticks, label .. ": on the tick the hold ran out")
			end
			-- and the ball really goes: no dribble touch takes it back off the kick
			local last = k.tick + kc.cooldown_ticks
			sc:wait(math.max(0, last - sc.state.tick))
			T.eq(sc:count("kick"), 1, label)
			T.eq(sc:count("miss"), 0)
			for _, e in ipairs(sc:all("touch")) do
				T.ok(e.tick < k.tick or e.tick > last, label .. ": no touch during the kick cooldown")
			end
			T.gt(sc.trace[last].gap, 2.0, label .. ": the ball has left him")
		end
	end
end)

T.test("while a swing is open he gathers no ball", function()
	-- a kick zone too small to ever connect, so the swing just stays open
	local tiny = { kick = { reach = 0.05, reach_back = 0.05, swing_window_ticks = 30 } }
	local function run_through(swing)
		local sc = Scenario.new({ overrides = tiny, player = { x = -9.5, y = 0, dir = 1 }, ball = { x = 0, y = 0 } })
		sc:run(1, 30)
		if swing then
			sc:pass()
		end
		sc:wait(25)
		return sc
	end
	local free, swinging = run_through(false), run_through(true)
	T.eq(free:find("touch").kind, "gather", "normally it would be his")
	T.eq(swinging:count("kick"), 0)
	local e = swinging:find("touch")
	T.ok(e, "the ball still met him")
	T.eq(e.kind, "deflect", "but off his body, not under control")
	T.eq(swinging.player.speed, player.top_speed(swinging.state.cfg, swinging.player), "and he kept running throughout")
end)

T.test("a new press abandons an open swing", function()
	for _, kind in ipairs({ "pass", "power" }) do
		local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 3, y = 0 } })
		local window = sc.state.cfg.kick.swing_window_ticks
		sc[kind](sc) -- swing open, nothing to hit
		T.eq(sc.player.swing_ticks, window, kind)
		T.eq(sc.player.swing_kind, kind)
		if kind == "power" then
			sc:release(1) -- letting go of the spent press leaves the swing alone
			T.eq(sc.player.swing_ticks, window - 1)
		end
		sc:hold_kick(1)
		T.eq(sc.player.swing_ticks, 0, kind .. ": the old swing is gone")
		sc:release(1)
		T.eq(sc.player.swing_ticks, window, "and the new press opened its own")
		T.eq(sc.player.swing_kind, "pass")
		sc:wait(window - 1)
		T.eq(sc:count("miss"), 0, "the old swing ended quietly")
		sc:wait(1)
		T.eq(sc:count("miss"), 1)
		T.eq(sc:find("miss").kind, "pass")
	end
end)

T.test("Triangle is read and edge-detected but changes nothing yet", function()
	local function play(with_through)
		local sc = Scenario.new({ seed = 4, player = { x = -25, y = 0, dir = 1 }, ball = { x = -24.4, y = 0 } })
		local edges = 0
		for i = 1, 200 do
			sc:through(with_through and (i % 20 < 8))
			sc:stick((i < 120) and 1 or 2)
			if i == 150 then
				sc:hold_kick(1)
			else
				sc:release(1)
			end
			if sc.state.pads[1].through_pressed then
				edges = edges + 1
			end
		end
		return sc, edges
	end
	local with, edges = play(true)
	local without = play(false)
	T.eq(edges, 11, "every press was seen")
	T.eq(util.hash(with.ball), util.hash(without.ball))
	T.eq(util.hash(with.state.players), util.hash(without.state.players))
	T.eq(util.hash(with.log), util.hash(without.log))
	T.eq(util.hash(with.state.stats), util.hash(without.state.stats))
end)

T.test("the reset flag puts the ball back on its spawn point and ends aftertouch", function()
	local sc = set_piece()
	sc:power()
	sc:stick(3):wait(3)
	T.gt(sc.ball.at_ticks, 0, "aftertouch running")
	local curl = sc.ball.at_curl
	T.ne(curl, 0, "and bending it")
	-- (plans 20 and 21: the reset stands him back on his start, just behind
	-- the spawn point with the ball at his feet; a stick still pushed would
	-- run him off with it, so it is let go with the reset)
	sc:stick(0):reset(true):wait(1)
	local e = sc:find("reset")
	T.ok(e)
	T.eq(e.reason, "debug")
	local sb = sc.state.cfg.sandbox
	T.eq(e.x, sb.ball_spawn_x)
	T.eq(e.y, sb.ball_spawn_y)
	T.eq(sc.ball.x, sb.ball_spawn_x)
	T.eq(sc.ball.y, sb.ball_spawn_y)
	T.eq(sc.ball.at_ticks, 0)
	sc:wait(30)
	T.eq(sc.ball.x, sb.ball_spawn_x, "and it stays there at his feet")
	T.eq(sc.ball.y, sb.ball_spawn_y)
	T.eq(sc.ball.spin, 0)
	-- the stick pushed to the side again only runs him: no curl on a respawned ball
	sc:stick(3):wait(10)
	T.eq(sc.ball.spin, 0, "no curl")
	T.eq(sc.ball.at_curl, curl, "aftertouch gives nothing more")
	T.eq(sc:count("reset"), 1, "one reset per press")
end)

T.test("kick.strike is available to AI code and reports through the same event", function()
	-- (the attacker starts inside the shot zone, so his power kick is the
	-- shot; stood further out it is the punt. kick.power_loft is gone: each
	-- style has its own loft, plan 19, and the shot none, plan 30)
	local cases = {
		{ kind = "pass", style = "pass" },
		{ kind = "power", style = "shot" },
		{ kind = "power", style = "punt", x = -20 },
	}
	for _, case in ipairs(cases) do
		local kind = case.kind
		local st = S.world(TRUE)
		local p = st.players[1]
		p.x = case.x or p.x
		st.ball.x, st.ball.y = p.x + 0.5, p.y
		local e = kick.strike(st, p, kind)
		T.eq(e.type, "kick")
		T.eq(e.kind, kind)
		T.eq(e.style, case.style)
		T.eq(e.power, nil)
		T.eq(e.charge, nil)
		T.eq(e.speed, st.cfg.kick[kind .. "_speed"] * (kind == "power" and st.cfg.kick.shooting_5 or 1), "a 5's share of the power kick, all of the pass")
		local loft = kick.launch_loft(st.cfg, kind, e.style)
		if e.style == "shot" then
			T.eq(loft, 0)
			T.near(st.ball.vx, e.speed, 1e-9, "a shot: all of its speed along the grass")
			T.gt(st.ball.vz, 0, "rising")
			T.eq(st.ball.fly_n, 1, "on its flight plan")
		else
			T.near(st.ball.vx, e.speed * math.sqrt(1 - loft * loft), 1e-9)
			T.near(st.ball.vz, e.speed * loft, 1e-9)
			T.eq(st.ball.fly_n, 0)
		end
		T.eq(st.ball.last_touch, p.id)
		T.eq(st.ball.at_player, p.id)
		T.eq(st.ball.at_kind, kind)
		T.eq(p.touch_cooldown, st.cfg.kick.cooldown_ticks)
		local ok, why = S.check_plain(st)
		T.ok(ok, why)
		ok, why = world.check(st)
		T.ok(ok, why)
	end
	-- anything that is not "power" is a pass: there is no third kick
	for _, junk in ipairs({ 0.5, 1, "shot", true }) do
		local st = S.world(TRUE)
		local p = st.players[1]
		st.ball.x, st.ball.y = p.x + 0.5, p.y
		local e = kick.strike(st, p, junk)
		T.eq(e.kind, "pass")
		T.eq(e.speed, st.cfg.kick.pass_speed)
		T.eq(st.ball.at_kind, "pass")
	end
	local st = S.world(TRUE)
	local e = kick.strike(st, st.players[1])
	T.eq(e.kind, "pass", "no kind given")
end)
