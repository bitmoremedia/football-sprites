-- Close control (plan 02): a player owns the ball or he does not.
-- Gather, settle, carry, turn, stop, losing it, sticky mode.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local dribble = require("match.sim.dribble")
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local player = require("match.sim.player")

local DT = 1 / 60
local DEFAULTS = S.config()
local DC = DEFAULTS.dribble
local CARRY, PUSH = DC.carry_distance, DC.push_distance
-- the shipped player's running speed: a 5's share of player.top_speed
local PACE = player.top_speed(DEFAULTS, { role = "outfield", attrs = {} })
-- his body for a ball: closer than this and the two overlap
local BODY = DEFAULTS.player.body_radius + DEFAULTS.ball.radius
local SPOT_TOL = 0.003 -- a rolling ball cannot be placed finer than this (ball.rest_speed)

-- A pitch big enough to run a long way in any direction, nobody in goal.
local OPEN = { pitch = { length = 1600, width = 1600 }, keeper = { active = 0 } }

-- Lead (ahead along the facing) and offset to the left of player 1's line.
local function lead(sc)
	local p, b = sc.player, sc.ball
	local rx, ry = b.x - p.x, b.y - p.y
	return rx * p.fx + ry * p.fy, p.fx * ry - p.fy * rx
end

-- The same from a trace row.
local function row_lead(row)
	local fx, fy = trig.DIR_X[row.pdir], trig.DIR_Y[row.pdir]
	local rx, ry = row.bx - row.px, row.by - row.py
	return rx * fx + ry * fy, fx * ry - fy * rx
end

-- Player 1 running in direction dir with the ball, `ticks` after picking it
-- up from just ahead of him.
local function carrying(opts)
	opts = opts or {}
	local dir = opts.dir or 1
	local x, y = opts.x or -30, opts.y or 0
	local sc = Scenario.new({
		overrides = opts.overrides,
		seed = opts.seed,
		player = { x = x, y = y, dir = dir },
		ball = { x = x + 0.9 * trig.DIR_X[dir], y = y + 0.9 * trig.DIR_Y[dir] },
	})
	if opts.dribbling then
		sc.player.attrs.dribbling = opts.dribbling
	end
	sc:run(dir, opts.ticks or 100)
	return sc
end

-- Events of the newest step with this kind.
local function kinds_now(sc)
	local out = {}
	for _, e in ipairs(sc.state.events) do
		if e.type == "touch" then
			out[#out + 1] = e.kind
		end
	end
	return table.concat(out, " ")
end

-- What one tick on the grass takes off a ball rolling at `speed` m/s
-- (ball.roll_decel + ball.roll_drag * speed, for one tick). The lost and
-- released balls below are slowed by this and nothing else.
local function grass_tick(sc, speed)
	local bc = sc.state.cfg.ball
	return (bc.roll_decel + bc.roll_drag * speed) * DT
end

local function touches(sc, kind)
	local out = {}
	for _, e in ipairs(sc.log) do
		if e.type == "touch" and e.kind == kind then
			out[#out + 1] = e
		end
	end
	return out
end

----------------------------------------------------------------------------
-- 1. Ownership is plain state
----------------------------------------------------------------------------

T.test("ownership is plain sim state: in the hash, the snapshot and the restore", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 0, y = 0.8 } })
	T.eq(sc.ball.owner, 0, "nobody owns a ball that has just been placed")
	sc:wait(1)
	T.eq(sc.ball.owner, 1)
	local ok, why = S.check_plain(sc.state)
	T.ok(ok, why)
	-- the hash sees the owner and every counter
	local base = world.hash(sc.state)
	local copy = world.snapshot(sc.state)
	T.eq(world.hash(copy), base)
	copy.ball.owner = 0
	T.ne(world.hash(copy), base, "ball.owner")
	for _, field in ipairs({ "ctl_dir", "ctl_ticks", "ctl_roll", "ctl_run", "ctl_idle", "turn_from", "turn_ticks", "turn_lead" }) do
		copy = world.snapshot(sc.state)
		T.eq(type(copy.players[1][field]), "number", field)
		copy.players[1][field] = copy.players[1][field] + 1
		T.ne(world.hash(copy), base, field)
	end
	-- a snapshot without them is refused
	copy = world.snapshot(sc.state)
	T.eq(world.check(copy), true)
	copy.ball.owner = nil
	T.eq((world.check(copy)), false)
	copy = world.snapshot(sc.state)
	copy.players[1].ctl_ticks = nil
	T.eq((world.check(copy)), false)
end)

T.test("snapshot and restore mid-settle, mid-turn and mid-carry replay every hash", function()
	local script = { { 1, 3 }, { 1, 40 }, { 3, 2 }, { 3, 30 }, { 4, 25 }, { 0, 6 }, { 1, 30 }, { 5, 20 } }
	local function play(sc, from)
		local hashes = {}
		for i = from, #script do
			for _ = 1, script[i][2] do
				sc:run(script[i][1], 1)
				hashes[#hashes + 1] = world.hash(sc.state)
			end
		end
		return hashes
	end
	for cut = 2, #script do
		local sc = Scenario.new({ player = { x = -20, y = 0, dir = 1 }, ball = { x = -20.6, y = 0.6 } })
		for i = 1, cut - 1 do
			sc:run(script[i][1], script[i][2])
		end
		local snap = world.snapshot(sc.state)
		local first = play(sc, cut)
		sc.state = world.restore(snap)
		sc.player, sc.ball = sc.state.players[1], sc.state.ball
		local again = play(sc, cut)
		for i = 1, #first do
			T.eq(again[i], first[i], "cut " .. cut .. " tick " .. i)
		end
	end
end)

----------------------------------------------------------------------------
-- 2. Gather
----------------------------------------------------------------------------

T.test("gather: a free ball within gather_radius is his from any angle, standing", function()
	local R = DC.gather_radius
	for facing = 1, 8 do
		for around = 1, 8 do
			local ax, ay = trig.DIR_X[around], trig.DIR_Y[around]
			local sc = Scenario.new({ player = { x = 0, y = 0, dir = facing }, ball = { x = ax * R * 0.95, y = ay * R * 0.95 } })
			sc:wait(1)
			local label = "facing " .. facing .. ", ball toward " .. around
			T.eq(sc.ball.owner, 1, label)
			local e = sc:find("touch")
			T.eq(e.kind, "gather", label)
			T.eq(e.player, 1)
			T.eq(sc.ball.last_touch, 1)
			T.eq(sc:count("touch"), 1, label .. ": his body does not come into it")
			-- just outside the radius it is left alone
			sc = Scenario.new({ player = { x = 0, y = 0, dir = facing }, ball = { x = ax * R * 1.05, y = ay * R * 1.05 } })
			sc:wait(30)
			T.eq(sc.ball.owner, 0, label)
			T.eq(sc:count("touch"), 0, label)
			T.eq(sc.ball.x, ax * R * 1.05, "and has not moved")
		end
	end
end)

T.test("gather: running past a ball lying beside his path picks it up, at any angle to his run", function()
	for dir = 1, 8 do
		local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
		for _, side in ipairs({ -0.8, 0, 0.8 }) do
			-- he runs along his facing from 6 m short of a ball lying `side` m off his line
			local sc = Scenario.new({ overrides = OPEN, player = { x = -6 * fx, y = -6 * fy, dir = dir }, ball = { x = -fy * side, y = fx * side } })
			sc:run(dir, 120)
			local label = "direction " .. dir .. ", " .. side .. " m to the side"
			local e = sc:find("touch")
			T.ok(e, label .. ": he got it")
			T.eq(e.kind, "gather", label)
			T.eq(sc.ball.owner, 1, label .. ": and still has it")
			local a, l = lead(sc)
			T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH, label .. ": in front of him, lead " .. a)
			T.near(l, 0, SPOT_TOL, label .. ": on his line")
		end
		-- one lying further out than the radius is run past
		local wide = DC.gather_radius + 0.2
		local sc = Scenario.new({ overrides = OPEN, player = { x = -6 * fx, y = -6 * fy, dir = dir }, ball = { x = -fy * wide, y = fx * wide } })
		sc:run(dir, 120)
		T.eq(sc.ball.owner, 0)
		T.eq(sc:count("touch"), 0)
	end
end)

T.test("gather: the speed the ball arrived with is thrown away, standing or running", function()
	-- Starting points are close enough that even the 6 m/s ball still carries
	-- most of its pace when it reaches him: on the plan 05 grass (roll_decel
	-- 10) a 6 m/s ball stops after under 2 m, so from 3 m away it never
	-- arrived. The arrival speeds here match what the old 3 m / 20 m setup gave.
	for _, speed in ipairs({ 6, 15, 30 }) do
		-- a pass along the ground at a standing player facing away from it
		local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = -1.8, y = 0.2, vx = speed } })
		local e = sc:wait_for("touch", 300)
		T.ok(e, "it reached him")
		T.eq(e.kind, "gather")
		T.gt(e.speed, speed * 0.5, "the event reports how hard it arrived")
		sc:wait(DC.settle_ticks + 2)
		T.eq(sc.ball.owner, 1)
		T.eq(sc.ball.vx, 0, speed .. " m/s: dead")
		T.eq(sc.ball.vy, 0)
		local a, l = lead(sc)
		T.near(a, CARRY, SPOT_TOL, "at his feet, in front of him")
		T.near(l, 0, SPOT_TOL)
		T.eq(sc.player.x, 0, "and he never moved")
		T.eq(sc:count("touch"), 1, "one touch: no deflection, no second go")
		sc:wait(120)
		T.near((lead(sc)), CARRY, SPOT_TOL, "and there it stays")
		-- the same ball at a running player: head on, and catching him up from behind
		for _, from in ipairs({ 5, -1.8 }) do
			local v = (from > 0) and -speed or speed + PACE
			sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = from, y = 0.3, vx = v } })
			sc:run(1, 150)
			local label = speed .. " m/s from " .. from
			T.eq(sc:find("touch").kind, "gather", label)
			T.eq(sc.ball.owner, 1, label)
			local a, l = lead(sc)
			T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH, label .. ": at his feet, going his way")
			T.near(l, 0, SPOT_TOL, label)
			T.eq(#touches(sc, "deflect"), 0, label)
		end
	end
end)

T.test("gather: a 30 m/s ball cannot skip the zone inside one tick", function()
	-- 30 m/s is half a metre a tick. Every line through the zone, every phase.
	local R = DC.gather_radius
	local offsets = { -0.95, -0.7, -0.5, 0, 0.5, 0.7, 0.95 }
	for _, off in ipairs(offsets) do
		for k = 0, 9 do
			local sc = Scenario.new({ player = { x = 0, y = 0, dir = 3 }, ball = { x = -4 - k * 0.05, y = off * R, vx = 30 } })
			sc:wait(20)
			local label = "line " .. off .. " phase " .. k
			T.eq(sc.ball.owner, 1, label)
			T.eq(sc:count("touch"), 1, label)
			T.eq(sc:find("touch").kind, "gather", label)
			for _, row in ipairs(sc.trace) do
				T.lt(row.bx, R + 0.6, label .. ": it never went through")
			end
		end
	end
	-- and with him running straight at it (about 43 m/s closing)
	for k = 0, 12 do
		local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 5 }, ball = { x = -14 - k * 0.05, y = 0.7, vx = 30 } })
		sc:run(5, 40)
		T.eq(sc:find("touch").kind, "gather", "phase " .. k)
		T.eq(sc.ball.owner, 1, "phase " .. k)
	end
	-- a line that misses the zone is no business of his
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 3 }, ball = { x = -4, y = R + 0.1, vx = 30 } })
	sc:wait(20)
	T.eq(sc:count("touch"), 0)
	T.gt(sc.ball.x, 3)
end)

T.test("gather: height. Above gather_height it is not his: body height bounces off him, over his head is clear", function()
	local flat = { ball = { gravity = 0, air_drag = 0 }, sandbox = { dead_reset_ticks = 100000 } }
	local h = DC.gather_height
	-- just under the limit: gathered
	local sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -5, y = 0.7, z = h - 0.05, vx = 6 } })
	sc:wait(90)
	T.eq(sc:find("touch").kind, "gather")
	T.eq(sc.ball.owner, 1)
	-- just over it, passing beside him: nothing
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -5, y = BODY + 0.1, z = h + 0.05, vx = 6 } })
	sc:wait(90)
	T.eq(sc:count("touch"), 0)
	T.gt(sc.ball.x, 3)
	-- knee height straight at him: off his body
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -5, y = 0, z = 0.9, vx = 6 } })
	sc:wait(90)
	local e = sc:find("touch")
	T.eq(e.kind, "deflect")
	T.eq(sc.ball.owner, 0)
	T.lt(sc.ball.x, 0, "it came back off him")
	T.eq(sc.ball.last_touch, 1)
	-- over his head: clear
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -5, y = 0, z = DEFAULTS.player.body_height + 0.4, vx = 6 } })
	sc:wait(90)
	T.eq(sc:count("touch"), 0)
	T.gt(sc.ball.x, 3)
	-- a dropping ball is gathered as soon as it is low enough, not before
	sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = BODY + 0.15, y = 0, z = 3 } })
	e = sc:wait_for("touch", 120)
	T.eq(e.kind, "gather")
	T.le(e.z, h)
	T.gt(e.z, h - 0.2)
end)

T.test("gather: a hard low drive at his body is controlled, a high one bounces off without tunnelling", function()
	-- on the ground: his, however hard
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 5 }, ball = { x = -12, y = 0.1, vx = 28 } })
	sc:wait(60)
	T.eq(sc:find("touch").kind, "gather")
	-- at chest height: it comes back off him and never passes through
	local flat = { ball = { gravity = 0, air_drag = 0 }, sandbox = { dead_reset_ticks = 100000 } }
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -12, y = 0.1, z = 1.2, vx = 28 } })
	sc:wait(60)
	local e = sc:find("touch")
	T.eq(e.kind, "deflect")
	T.eq(sc:count("touch"), 1)
	T.lt(sc.trace[e.tick].bvx, -3, "it came back off him")
	for _, row in ipairs(sc.trace) do
		T.lt(row.bx, 0.5, "no tunnelling")
	end
	-- from behind and from the side as well
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 1 }, ball = { x = -10, y = 0, z = 1.2, vx = 25 } })
	sc:wait(40)
	T.eq(sc:find("touch").kind, "deflect")
	T.lt(sc.ball.x, 0)
	sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.2, y = -10, z = 1.2, vy = 25 } })
	sc:wait(40)
	T.eq(sc:find("touch").kind, "deflect")
	T.lt(sc.ball.y, 0)
	-- a running player chests a bouncing ball on ahead of him
	sc = Scenario.new({ overrides = flat, player = { x = -6, y = 0, dir = 1 }, ball = { x = 0, y = 0, z = 0.9 } })
	sc:run(1, 60)
	T.eq(sc:find("touch").kind, "deflect")
	T.gt(sc.ball.vx, sc.player.vx, "it comes off his chest going forward")
end)

T.test("gather: the ball he has just kicked is not gathered until the kick lockout ends", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.8, y = 0 } })
	sc:wait(DC.settle_ticks + 2)
	sc:kick(1)
	local k = sc:find("kick")
	T.ok(k)
	T.eq(sc.ball.owner, 0, "kicking it ends the ownership")
	local lock = sc.state.cfg.kick.cooldown_ticks
	T.eq(sc.player.touch_cooldown, lock)
	-- test scaffolding: stop the ball dead beside him, well inside the radius
	sc.ball.x, sc.ball.y, sc.ball.z = 0.2, 0.6, 0
	sc.ball.vx, sc.ball.vy, sc.ball.vz = 0, 0, 0
	local n = #sc.log
	sc:wait(lock - 1)
	T.eq(sc.ball.owner, 0, "not while the lockout runs")
	T.eq(#sc.log, n, "nothing happens to it at all")
	sc:wait(1)
	T.eq(sc.ball.owner, 1, "the tick it ends, it is his again")
	T.eq(sc:last("touch").kind, "gather")
	T.eq(sc:last("touch").tick - k.tick, lock)
end)

T.test("gather: not through the netting of a goal", function()
	local sc = Scenario.new({ overrides = { keeper = { active = 0 }, pitch = { pole_radius = 0 } } })
	local g = sc.state.geom
	-- he stands outside the side netting, the ball lies inside the goal
	local x = g.goals[2].back - 0.3 -- along the netting, clear of the post
	sc:place_player(x, g.net_y + 0.45, 7)
	sc:place_ball(x, g.net_y - 0.3)
	sc.ball.in_goal = 0
	sc:wait(20)
	T.eq(sc.ball.owner, 0)
	T.eq(sc:count("touch"), 0)
end)

T.test("gather: the zone is never smaller than his body, so a ball he can gather never bounces off him", function()
	-- regression: with gather_radius below body_radius + ball radius a rolling
	-- ball met his body first and was deflected instead of gathered
	local body = DEFAULTS.player.body_radius + DEFAULTS.ball.radius
	for _, gr in ipairs({ 0.05, 0.3, 0.4, 0.45 }) do
		local over = { dribble = { gather_radius = gr } }
		local label = "gather_radius " .. gr
		T.lt(gr, body)
		-- he runs onto a ball lying still
		local sc = Scenario.new({ overrides = util.deep_merge(OPEN, over), player = { x = 0, y = 0, dir = 1 }, ball = { x = 3, y = 0.1 } })
		sc:run(1, 60)
		T.eq(sc:find("touch").kind, "gather", label .. ": he ran onto it")
		T.eq(#touches(sc, "deflect"), 0, label)
		T.eq(sc.ball.owner, 1, label)
		-- a ball comes at him as he stands, from every side, soft and hard,
		-- 0.2 m off the line through his middle. From 1.5 m out: on the plan 05
		-- grass the soft one would stop short from further (it still arrives at
		-- about 4 m/s, as it did from 3 m on the old grass).
		for around = 1, 8 do
			local ax, ay = trig.DIR_X[around], trig.DIR_Y[around]
			for _, speed in ipairs({ 6, 30 }) do
				sc = Scenario.new({
					overrides = over,
					player = { x = 0, y = 0, dir = 1 },
					ball = { x = ax * 1.5 - ay * 0.2, y = ay * 1.5 + ax * 0.2, vx = -ax * speed, vy = -ay * speed },
				})
				sc:wait(90)
				local l2 = label .. ", " .. speed .. " m/s from " .. around
				local e = sc:find("touch")
				T.ok(e, l2 .. ": it reached him")
				T.eq(e.kind, "gather", l2)
				T.eq(sc:count("touch"), 1, l2 .. ": no deflection")
				T.near(math.sqrt(e.x * e.x + e.y * e.y), body, 1e-9, l2 .. ": he met it where it reached his body, no sooner")
				T.eq(sc.ball.owner, 1, l2)
				local a, l = lead(sc)
				T.near(a, CARRY, SPOT_TOL, l2 .. ": dead at his feet")
				T.near(l, 0, SPOT_TOL, l2)
			end
		end
	end
	-- a ball he cannot gather still comes off his body
	local flat = { ball = { gravity = 0, air_drag = 0 }, sandbox = { dead_reset_ticks = 100000 }, dribble = { gather_radius = 0.3 } }
	local sc = Scenario.new({ overrides = flat, player = { x = 0, y = 0, dir = 5 }, ball = { x = -12, y = 0.1, z = 1.2, vx = 28 } })
	sc:wait(60)
	T.eq(sc:find("touch").kind, "deflect")
	-- and the overlay does not offer the values that would all feel the same
	local range = require("match.config.tuning").ranges["dribble.gather_radius"]
	T.ge(range[1], body, "the lowest gather_radius the overlay can set")
	T.le(range[1], DC.gather_radius)
end)

T.test("gather: not on the tick the ball is about to hit a net or a wall before it reaches his zone", function()
	-- A zone big enough to reach round the post into the goal. The ball is
	-- fired at the OUTSIDE of the side netting; its path "enters" his zone
	-- only behind the net. He sees that point through the open mouth, but the
	-- ball never gets there.
	local sc = Scenario.new({ overrides = { keeper = { active = 0 }, dribble = { gather_radius = 2.0, lose_radius = 4.0 } } })
	local g = sc.state.geom
	local hl, py = g.half_length, g.post_y
	sc:place_player(hl - 1, py - 0.9, 1)
	sc:place_ball(hl + 0.8, py + 0.3, 0, 0, -30)
	sc:wait(1)
	T.ok(sc:find("net"), "it hit the netting on the first tick")
	sc:wait(40)
	T.eq(sc:count("touch"), 0, "he never touched it through the net")
	T.eq(sc.ball.owner, 0)
	T.gt(sc.ball.y, py, "it stayed outside the goal")
	-- A ball flying at the wall beside him, on a line that enters his zone
	-- only beyond the wall: it hits the wall first, and what comes back off
	-- it is his.
	sc = Scenario.new({})
	g = sc.state.geom
	local px = g.wall_x - 0.36
	sc:place_player(px, 0, 5)
	local ux, uy = 0.3, -0.954 -- its direction
	sc:place_ball(px + 0.5 - 0.9 * ux, 0.866 - 0.9 * uy, 0, 60 * ux, 60 * uy)
	sc:wait(30)
	local wall, first = sc:find("wall"), sc:find("touch")
	T.ok(wall, "it hit the wall")
	T.eq(first.kind, "gather")
	T.gt(first.tick, wall.tick, "he gathered what came back, not the ball on its way into the wall")
	T.eq(sc:count("touch"), 1, "and never lost it")
	T.eq(sc.ball.owner, 1)
end)

----------------------------------------------------------------------------
-- 3. Settle
----------------------------------------------------------------------------

-- Every step the ball takes is the step its velocity gives it: no teleport.
-- cap: the longest step it may take in one tick (default 0.6 m).
-- (The default cap was 0.6 m at plan 08's 8 m/s; it grows by the extra
-- distance the 12.7 m/s player covers in a tick, which the ball's guided
-- steps follow.)
-- (And it was 0.6 m with the ball carried 0.5 to 0.75 m ahead: a ball
-- carried further out swings further in a turn, in proportion.)
local STEP_CAP = 0.6 * (CARRY + PUSH) / 0.75 + (PACE - 8) * DT
local function no_teleport(sc, label, cap)
	for i = 2, #sc.trace do
		local row, prev = sc.trace[i], sc.trace[i - 1]
		local moved = math.sqrt((row.bx - prev.bx) ^ 2 + (row.by - prev.by) ^ 2)
		local speed = math.sqrt(row.bvx ^ 2 + row.bvy ^ 2)
		T.near(moved, speed * DT, 0.006, label .. " tick " .. i .. ": it moved as far as its velocity carries it")
		T.lt(moved, cap or STEP_CAP, label .. " tick " .. i)
	end
end

T.test("settle: a gathered ball travels to the carry spot within settle_ticks, it is not teleported", function()
	local n = DC.settle_ticks
	for facing = 1, 8 do
		for around = 1, 8 do
			local ax, ay = trig.DIR_X[around], trig.DIR_Y[around]
			local sc = Scenario.new({ player = { x = 0, y = 0, dir = facing }, ball = { x = ax * 0.9, y = ay * 0.9 } })
			local label = "facing " .. facing .. ", ball toward " .. around
			sc:wait(n - 1)
			local a, l = lead(sc)
			if around ~= facing then
				T.gt(math.abs(a - CARRY) + math.abs(l), 0.02, label .. ": still on its way one tick before")
			end
			sc:wait(1)
			a, l = lead(sc)
			T.near(a, CARRY, SPOT_TOL, label .. ": on the carry spot after settle_ticks")
			T.near(l, 0, SPOT_TOL, label)
			sc:wait(3)
			T.eq(sc.ball.vx, 0, label .. ": and dead")
			T.eq(sc.ball.vy, 0)
			no_teleport(sc, label)
		end
	end
end)

T.test("settle: the same on the run, and the knob sets how long it takes", function()
	for _, n in ipairs({ 1, 3, 6, 12 }) do
		local over = util.deep_merge(OPEN, { dribble = { settle_ticks = n } })
		local sc = Scenario.new({ overrides = over, player = { x = -6, y = 0, dir = 1 }, ball = { x = 0, y = 0.8 } })
		local e
		for _ = 1, 100 do
			sc:run(1, 1)
			e = sc:find("touch")
			if e then
				break
			end
		end
		T.eq(e.kind, "gather")
		sc:run(1, n - 1)
		local a, l = lead(sc)
		T.near(a, CARRY, SPOT_TOL, n .. " ticks: at the carry spot")
		T.near(l, 0, SPOT_TOL, n .. " ticks: on his line")
		T.eq(sc:count("touch"), 1, "nothing but the settle so far")
		sc:run(1, 1)
		T.eq(kinds_now(sc), "dribble", "the next tick is the first carry touch")
		if n > 1 then
			no_teleport(sc, n .. " ticks")
		end
	end
end)

T.test("settle: a hard ball is met where its path enters the zone, not where the tick happened to find it", function()
	-- regression: a 30 m/s ball was stopped dead at its start-of-tick
	-- position, up to half a metre outside gather_radius
	local n = DC.settle_ticks
	-- the default zone, and a small one just outside his body (the zone is
	-- never smaller than body_radius + ball radius)
	local small = DEFAULTS.player.body_radius + DEFAULTS.ball.radius + 0.04
	for _, R in ipairs({ 1.0, small }) do
		for _, off in ipairs({ 0, 0.3 }) do
			for k = 0, 11 do
				-- 30 m/s is half a metre a tick: every phase of that
				local sc = Scenario.new({
					overrides = { dribble = { gather_radius = R } },
					player = { x = 0, y = 0, dir = 1 },
					ball = { x = 6 + k * 0.05, y = off, vx = -30 },
				})
				local label = "radius " .. R .. ", line " .. off .. ", phase " .. k
				local e = sc:wait_for("touch", 40)
				T.ok(e, label .. ": it reached him")
				T.eq(e.kind, "gather", label)
				T.near(math.sqrt(e.x * e.x + e.y * e.y), R, 1e-9, label .. ": his foot met it on the edge of the zone")
				T.eq(e.y, off, label .. ": on its own line")
				T.gt(e.speed, 25, label .. ": the event reports how hard it arrived")
				local row, prev = sc:now(), sc.trace[#sc.trace - 1]
				T.gt(prev.gap, R, label .. ": the tick before it was still outside")
				T.lt(prev.bvx, -25, label .. ": and still flying")
				T.lt(row.gap, R + 1e-6, label .. ": the tick he gathers it takes it into the zone")
				sc:wait(n - 1)
				local a, l = lead(sc)
				T.near(a, CARRY, SPOT_TOL, label .. ": on the carry spot after settle_ticks")
				T.near(l, 0, SPOT_TOL, label)
				sc:wait(3)
				T.eq(sc.ball.vx, 0, label .. ": dead")
				T.eq(sc.ball.vy, 0, label)
				T.eq(sc:count("touch"), 1, label .. ": one touch")
				no_teleport(sc, label)
			end
		end
	end
	-- the same with him running: head on (about 43 m/s closing at plan 10's 12.7 m/s) and caught up from behind (about 21 m/s)
	local R = DC.gather_radius
	for k = 0, 12 do
		for _, from in ipairs({ "ahead", "behind" }) do
			local bx, bv = -14 - k * 0.05, 30
			if from == "behind" then
				bx, bv = 6 + k * 0.05, -34
			end
			local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 5 }, ball = { x = bx, y = 0.7, vx = bv } })
			local label = "running, ball from " .. from .. ", phase " .. k
			sc:stick(5)
			local e = sc:wait_for("touch", 60)
			T.eq(e.kind, "gather", label)
			T.eq(e.y, 0.7, label)
			-- Inside the zone on the tick he gathers it, but for his own step: he
			-- has already taken this tick's step when his foot meets the ball,
			-- and the ball is moved by its own velocity to the point where its
			-- path relative to him enters the zone. Head on at 12.7 m/s (plan
			-- 10) that leaves it up to about 4 cm outside for that one tick
			-- (it was 2 cm inside at 8 m/s); the settle brings it in from there.
			T.lt(sc:now().gap, R + sc.player.speed * DT, label .. ": inside the zone on the tick he gathers it")
			sc:wait(n + 30)
			T.eq(sc.ball.owner, 1, label)
			T.eq(#touches(sc, "lose"), 0, label)
			-- (the tick he gathers it: the rest of its way in, plus the first settle step)
			no_teleport(sc, label, 0.9)
		end
	end
end)

T.test("the owner's own body never deflects his ball: it comes through him from behind", function()
	local sc = Scenario.new({ player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.9, y = 0 } })
	local body = sc.state.cfg.player.body_radius
	local inside = 0
	for _ = 1, DC.settle_ticks do
		sc:wait(1)
		if sc:now().gap < body then
			inside = inside + 1
		end
	end
	T.gt(inside, 0, "it passed through where his body is")
	T.near((lead(sc)), CARRY, SPOT_TOL)
	T.eq(sc:count("touch"), 1, "a gather and no deflection")
end)

----------------------------------------------------------------------------
-- 4. Carry
----------------------------------------------------------------------------

T.test("carry: a long straight run holds the ball in the band and on his line, in all 8 directions", function()
	for dir = 1, 8 do
		local sc = carrying({ dir = dir, x = 0, y = 0, overrides = OPEN, ticks = 3600 }) -- a minute: 480 m
		local label = "direction " .. dir
		T.eq(sc.ball.owner, 1, label)
		local first = touches(sc, "dribble")[1]
		T.ok(first, label)
		local lo, hi, off = math.huge, 0, 0
		for i = first.tick, #sc.trace do
			local a, l = row_lead(sc.trace[i])
			lo, hi = math.min(lo, a), math.max(hi, a)
			off = math.max(off, math.abs(l))
		end
		T.ge(lo, CARRY - SPOT_TOL, label .. ": never closer than carry_distance")
		T.le(hi, CARRY + PUSH, label .. ": never further than carry_distance + push_distance")
		T.gt(hi, CARRY + 0.9 * PUSH, label .. ": and it does use the band")
		T.lt(lo, CARRY + 0.1 * PUSH, label)
		T.lt(off, 1e-9, label .. ": dead on his line the whole way, no drift")
		-- nothing but the gather and the carry touches happened
		T.eq(#touches(sc, "gather"), 1, label)
		T.eq(sc:count("touch"), 1 + #touches(sc, "dribble"), label)
		-- a steady rhythm: every gap between touches at full speed is the same
		local ds = touches(sc, "dribble")
		T.gt(#ds, 60, label)
		local gap = ds[#ds].tick - ds[#ds - 1].tick
		for i = 4, #ds do
			T.near(ds[i].tick - ds[i - 1].tick, gap, 1, label .. ": touch " .. i)
		end
		T.ok(gap > 15 and gap < 60, label .. ": a touch every " .. gap .. " ticks")
	end
end)

T.test("carry: from a standing start he is at full pace at once and the ball stays in the band", function()
	for dir = 1, 8 do
		local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
		local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = dir }, ball = { x = fx * CARRY, y = fy * CARRY } })
		sc:wait(10)
		T.eq(sc.ball.owner, 1)
		local n = #sc.trace
		sc:run(dir, 1)
		T.eq(kinds_now(sc), "dribble", "pushing the stick starts the carry at once")
		sc:run(dir, 119)
		for i = n + 1, #sc.trace do
			local a, l = row_lead(sc.trace[i])
			T.ge(a, CARRY - SPOT_TOL, "direction " .. dir .. " tick " .. i)
			T.le(a, CARRY + PUSH, "direction " .. dir .. " tick " .. i)
			T.near(l, 0, 1e-9)
		end
		local ds = touches(sc, "dribble")
		T.le(#ds, 10, "the rhythm from the first touch; got " .. #ds)
		for i = 2, #ds do
			T.ge(ds[i].tick - ds[i - 1].tick, 3, "never one a tick")
		end
		T.gt(ds[1].speed, player.top_speed(sc.state.cfg, sc.player), "the first one is a full-speed touch: he is already at pace")
		T.gt(ds[#ds].speed, player.top_speed(sc.state.cfg, sc.player), "and so is the last")
		-- the ball never runs away from him as he sets off: never more than one
		-- carry touch faster than he runs (dribble.loose_speed). This was pinned
		-- at 1.6 m/s, its value on the old grass; on the plan 05 grass a touch
		-- must be harder (about 2.2 m/s) to reach the far end of the band.
		local touch = dribble.loose_speed(sc.state.cfg, sc.player, DT) - player.top_speed(sc.state.cfg, sc.player)
		for i = n + 1, n + 15 do
			local row = sc.trace[i]
			T.lt(math.sqrt(row.bvx ^ 2 + row.bvy ^ 2), row.pspeed + touch, "direction " .. dir .. " tick " .. i)
		end
	end
end)

T.test("carry: the touch speed comes from push_distance and the ball's rolling deceleration", function()
	local sc = carrying({ overrides = OPEN, ticks = 600 })
	local cfg = sc.state.cfg
	local top = player.top_speed(cfg, sc.player)
	local ds = touches(sc, "dribble")
	local e = ds[#ds]
	-- at full speed: his speed plus about sqrt(2 * decel * push)
	local decel = cfg.ball.roll_decel + cfg.ball.roll_drag * top
	T.gt(e.speed, top, "faster than he runs")
	T.near(e.speed - top, math.sqrt(2 * decel * PUSH), 0.2)
	-- exactly: dribble.touch_speed for the distance left to the far end of the
	-- band, with the deceleration the ball has at the speed it will average
	local push = CARRY + PUSH - (row_lead(sc.trace[e.tick - 1]))
	local average = decel + cfg.ball.roll_drag * math.sqrt(2 * decel * push) * (2 / 3)
	T.near(e.speed, top + dribble.touch_speed(push, average, DT), 1e-9)
	-- the function itself solves s^2 / (2 d) + s dt / 2 = push
	for _, p2 in ipairs({ 0.05, 0.25, 0.6, 1.5 }) do
		for _, d in ipairs({ 1.5, 4.7, 9 }) do
			local s = dribble.touch_speed(p2, d, DT)
			T.near(s * s / (2 * d) + s * DT / 2, p2, 1e-12)
			T.lt(s, math.sqrt(2 * d * p2), "a shade under the textbook value, for the tick")
			T.gt(s, math.sqrt(2 * d * p2) - d * DT)
		end
	end
	T.eq(dribble.touch_speed(0, 4, DT), 0)
	T.eq(dribble.touch_speed(-1, 4, DT), 0, "junk is harmless")
	T.eq(dribble.touch_speed(0.25, 0, DT), 0, "on ice the ball would never come back: no push")
	-- bigger push_distance, harder and rarer touches; the band follows the knobs
	local function rhythm(push, carry)
		local s2 = carrying({ overrides = util.deep_merge(OPEN, { dribble = { push_distance = push, carry_distance = carry } }), ticks = 900 })
		local d2 = touches(s2, "dribble")
		local hi, lo = 0, math.huge
		for i = d2[2].tick, #s2.trace do
			local a = row_lead(s2.trace[i])
			hi, lo = math.max(hi, a), math.min(lo, a)
		end
		return #d2, d2[#d2].speed, lo, hi
	end
	local n_small, v_small, lo_small, hi_small = rhythm(0.1, 0.5)
	local n_big, v_big, lo_big, hi_big = rhythm(0.6, 0.8)
	T.gt(n_small, n_big * 1.5)
	T.gt(v_big, v_small + 0.5)
	T.ok(lo_small >= 0.5 - SPOT_TOL and hi_small <= 0.6 and hi_small > 0.58)
	T.ok(lo_big >= 0.8 - SPOT_TOL and hi_big <= 1.4 and hi_big > 1.3)
end)

T.test("carry: between touches the ball is an ordinary rolling ball moved by ball.lua", function()
	local sc = carrying({ overrides = OPEN, ticks = 200 })
	local ds = touches(sc, "dribble")
	local from, to = ds[#ds - 1].tick, ds[#ds].tick
	T.gt(to - from, 10)
	-- a free ball with the same start, nobody near it
	local free = S.world(OPEN)
	free.players[1].x, free.players[1].y = 0, 500
	local row = sc.trace[from]
	ball.place(free.ball, row.bx, row.by, 0)
	ball.launch(free.ball, row.bvx, row.bvy, 0, 0, 0)
	for i = from + 1, to - 1 do
		world.step(free)
		T.eq(free.ball.x, sc.trace[i].bx, "tick " .. i)
		T.eq(free.ball.vx, sc.trace[i].bvx, "tick " .. i)
		T.eq(free.ball.y, sc.trace[i].by)
	end
end)

T.test("carry: having the ball never changes how he runs", function()
	local script = { { 1, 60 }, { 2, 30 }, { 3, 40 }, { 2, 25 }, { 1, 50 }, { 8, 35 }, { 0, 20 }, { 7, 40 } }
	local with = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.9, y = 0 } })
	local without = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = 300, y = 300 } })
	for _, seg in ipairs(script) do
		with:run(seg[1], seg[2])
		without:run(seg[1], seg[2])
	end
	T.gt(#touches(with, "dribble"), 3, "he really was dribbling")
	T.gt(#touches(with, "turn"), 3)
	for i = 1, #with.trace do
		local a, b = with.trace[i], without.trace[i]
		T.eq(a.px, b.px, "tick " .. i)
		T.eq(a.py, b.py, "tick " .. i)
		T.eq(a.pspeed, b.pspeed, "tick " .. i)
		T.eq(a.pdir, b.pdir)
	end
end)

T.test("carry: nothing is random. Any seed, any dribbling or passing: the same run, and no draw from the PRNG", function()
	local function trace_hash(seed, skill)
		local sc = Scenario.new({ overrides = OPEN, seed = seed, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.9, y = 0 } })
		sc.player.attrs.dribbling = skill
		sc.player.attrs.passing = skill
		local rng_before = util.hash(sc.state.rng)
		for _, seg in ipairs({ { 1, 200 }, { 2, 60 }, { 3, 60 }, { 0, 30 }, { 5, 90 } }) do
			sc:run(seg[1], seg[2])
		end
		T.eq(util.hash(sc.state.rng), rng_before, "the generator was never asked")
		return util.hash(sc.trace)
	end
	local base = trace_hash(1, 0.5)
	T.eq(trace_hash(2, 0.5), base)
	T.eq(trace_hash(999, 0.5), base)
	T.eq(trace_hash(1, 0.0), base, "45 and 90 degree turns come off for anyone")
end)

----------------------------------------------------------------------------
-- 5. Turns
----------------------------------------------------------------------------

-- Carry for 100 + phase ticks, then turn by `steps` (signed) and run on.
-- Returns the scenario, the lead the ball had when the stick moved, and
-- whether he still owns it one tick later.
local function turn_trial(steps, phase, opts)
	opts = opts or {}
	opts.ticks = 100 + phase
	opts.overrides = opts.overrides or OPEN
	local sc = carrying(opts)
	local before = lead(sc)
	sc:run(trig.turn(sc.player.dir, steps), 1)
	return sc, before, sc.ball.owner == 1
end

T.test("turn: 45 and 90 degree turns are always kept, whatever the ball's place in its rhythm", function()
	for _, steps in ipairs({ 1, -1, 2, -2 }) do
		for phase = 0, 40 do
			local sc, _, kept = turn_trial(steps, phase)
			local label = steps .. " steps, phase " .. phase
			T.ok(kept, label)
			T.eq(kinds_now(sc), "turn", label)
			local e = sc:last("touch")
			T.eq(e.steps, math.abs(steps))
			-- the ball comes round to the new front within turn_drag_ticks
			local dir = sc.player.dir
			sc:run(dir, DC.turn_drag_ticks - 1)
			local a, l = lead(sc)
			T.near(a, CARRY, SPOT_TOL, label .. ": in front of him again")
			T.near(l, 0, SPOT_TOL, label)
			sc:run(dir, 1)
			T.eq(kinds_now(sc), "dribble", label .. ": and the carry goes on")
			sc:run(dir, 200)
			T.eq(sc.ball.owner, 1, label)
			a, l = lead(sc)
			T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH, label)
			T.near(l, 0, SPOT_TOL, label)
		end
	end
end)

T.test("turn: the drag is velocity only, and turn_drag_ticks sets how long it takes", function()
	for _, n in ipairs({ 2, 5, 10 }) do
		local over = util.deep_merge(OPEN, { dribble = { turn_drag_ticks = n } })
		local sc = turn_trial(2, 7, { overrides = over })
		sc:run(3, n - 2)
		local a, l = lead(sc)
		T.gt(math.abs(a - CARRY) + math.abs(l), 0.02, n .. ": not there yet")
		sc:run(3, 1)
		a, l = lead(sc)
		T.near(a, CARRY, SPOT_TOL, n .. ": there")
		T.near(l, 0, SPOT_TOL)
		no_teleport(sc, "drag " .. n)
	end
end)

T.test("turn: 135 degrees is kept only when the ball is near the close end of its rhythm", function()
	local reach = DC.turn_reach_135
	T.ok(reach > CARRY and reach < CARRY + PUSH, "the default sits inside the band")
	local kept_n, lost_n = 0, 0
	for _, steps in ipairs({ 3, -3 }) do
		for phase = 0, 71 do
			local sc, before, kept = turn_trial(steps, phase)
			local label = steps .. " steps, phase " .. phase .. ", lead " .. before
			T.eq(kept, before <= reach, label)
			if kept then
				kept_n = kept_n + 1
				T.eq(kinds_now(sc), "turn", label)
				sc:run(sc.player.dir, DC.turn_drag_ticks + 60)
				T.eq(sc.ball.owner, 1, label)
			else
				lost_n = lost_n + 1
				local e = sc:last("touch")
				T.eq(e.kind, "lose", label)
				T.eq(e.reason, "turn")
				T.eq(e.steps, 3)
			end
		end
	end
	T.gt(kept_n, 10, "it does come off")
	T.gt(lost_n, 2 * kept_n, "but mostly it does not: kept " .. kept_n .. ", lost " .. lost_n)
end)

T.test("turn: 180 degrees is always lost", function()
	for phase = 0, 40 do
		local sc, _, kept = turn_trial(4, phase)
		T.no(kept, "phase " .. phase)
		local e = sc:last("touch")
		T.eq(e.kind, "lose")
		T.eq(e.reason, "turn")
		T.eq(e.steps, 4)
		sc:run(5, 60)
		T.eq(sc.ball.owner, 0)
		T.gt(sc.ball.x, sc.player.x + 5, "the ball went on, he went back")
	end
end)

T.test("turn: a lost turn lets go of the ball with its velocity untouched and locks him out", function()
	local sc = carrying({ overrides = OPEN, ticks = 110 })
	local before = sc:now()
	T.gt(before.bvx, 5)
	sc:run(5, 1)
	local row = sc:now()
	T.eq(sc.ball.owner, 0)
	T.eq(row.bvy, 0, "still rolling exactly the way it was going")
	T.lt(row.bvx, before.bvx, "only the grass has slowed it")
	T.near(row.bvx, before.bvx - grass_tick(sc, before.bvx), 1e-9, "by one tick of rolling deceleration")
	T.eq(sc.player.touch_cooldown, DC.regather_lockout_ticks)
	local lost = sc:last("touch")
	T.near(lost.speed, before.bvx, 1e-9, "the event reports the speed it goes on with")
	-- test scaffolding: stop the ball and stand him right next to it
	sc.ball.vx, sc.ball.vy = 0, 0
	sc:place_player(sc.ball.x - 0.5, sc.ball.y + 0.3, 1)
	sc:stop(DC.regather_lockout_ticks - 1)
	T.eq(sc.ball.owner, 0, "locked out: it lies at his feet and is not his")
	T.eq(sc:last("touch"), lost, "and his body leaves it alone")
	sc:stop(1)
	T.eq(sc.ball.owner, 1, "the tick the lockout ends he has it again")
	T.eq(sc:last("touch").tick - lost.tick, DC.regather_lockout_ticks)
end)

-- The owner's report: "sometimes when I turn, without pressing pass the ball
-- launches really far away as if kicked, that should NEVER happen". While his
-- feet bring the ball to the carry spot (settle, turn, stop) its velocity is
-- whatever gets it there on time, several times his running speed, and a ball
-- lost at that moment used to keep it.
T.test("turn: a ball lost while it is still being settled never leaves faster than a dribbled ball", function()
	local most_guided = 0
	for k = 0, DC.settle_ticks + 3 do
		-- running past a ball lying beside and behind his line: a long settle
		local sc = Scenario.new({ overrides = OPEN, player = { x = -30, y = 0, dir = 1 }, ball = { x = -27, y = 0.9 } })
		sc:stick(1)
		sc:wait_until(function()
			return sc.ball.owner == 1
		end, 200)
		T.eq(sc.ball.owner, 1)
		if k > 0 then
			sc:run(1, k)
		end
		T.eq(sc.ball.owner, 1, "still his after " .. k)
		local guided = math.sqrt(sc.ball.vx ^ 2 + sc.ball.vy ^ 2)
		most_guided = math.max(most_guided, guided)
		local limit = dribble.loose_speed(sc.state.cfg, sc.player, DT)
		sc:run(5, 1) -- a half turn: always lost
		T.eq(sc.ball.owner, 0, "lost after " .. k)
		local lost = sc:last("touch")
		T.eq(lost.kind, "lose")
		T.eq(lost.reason, "turn")
		T.le(lost.speed, limit + 1e-9, "the ball leaves no faster than a carry touch, lost " .. k .. " ticks into the settle")
		T.le(math.sqrt(sc.ball.vx ^ 2 + sc.ball.vy ^ 2), limit + 1e-9)
		-- and it stays near: a dribbled ball rolls a few metres, a kicked one tens
		local x0, y0 = sc.ball.x, sc.ball.y
		sc:stop(400)
		T.lt(math.sqrt((sc.ball.x - x0) ^ 2 + (sc.ball.y - y0) ^ 2), 12, "it rolls on, it is not launched")
	end
	T.gt(most_guided, 1.5 * dribble.loose_speed(DEFAULTS, { attrs = {} }, DT), "the settle really does move the ball faster than that: " .. most_guided)
end)

T.test("turn: a ball lost while it is still coming round from a turn is not launched either", function()
	for k = 1, DC.turn_drag_ticks + 1 do
		for _, phase in ipairs({ 100, 108, 116, 124, 135 }) do
			local sc = carrying({ overrides = OPEN, ticks = phase })
			sc:run(3, k) -- a quarter turn, kept; the ball starts round
			T.eq(sc.ball.owner, 1)
			local limit = dribble.loose_speed(sc.state.cfg, sc.player, DT)
			sc:run(5, 1) -- on round to a half turn from where he started: lost
			T.eq(sc.ball.owner, 0, "the two add up to a half turn")
			T.le(sc:last("touch").speed, limit + 1e-9, "phase " .. phase .. ", " .. k .. " ticks into the drag")
			T.le(math.sqrt(sc.ball.vx ^ 2 + sc.ball.vy ^ 2), limit + 1e-9)
		end
	end
end)

T.test("stop: a ball let go while it is still being settled or brought round rolls on at dribbling pace at most", function()
	for k = 0, DC.settle_ticks + 2 do
		local sc = Scenario.new({ overrides = OPEN, player = { x = -30, y = 0, dir = 1 }, ball = { x = -27, y = 0.9 } })
		sc:stick(1)
		sc:wait_until(function()
			return sc.ball.owner == 1
		end, 200)
		if k > 0 then
			sc:run(1, k)
		end
		local limit = dribble.loose_speed(sc.state.cfg, sc.player, DT)
		sc:stop(DC.stop_grace_ticks + 1)
		T.eq(sc.ball.owner, 0, "let go after " .. k)
		T.eq(sc:last("touch").kind, "release")
		T.le(sc:last("touch").speed, limit + 1e-9)
	end
	-- and straight after a kept turn
	for k = 1, DC.turn_drag_ticks do
		local sc = carrying({ overrides = OPEN, ticks = 120 })
		sc:run(3, k)
		local limit = dribble.loose_speed(sc.state.cfg, sc.player, DT)
		sc:stop(DC.stop_grace_ticks + 1)
		T.eq(sc.ball.owner, 0)
		T.le(sc:last("touch").speed, limit + 1e-9, k .. " ticks into the drag")
	end
end)

T.test("loose_speed is his full pace plus one carry touch, and a clean release is not slowed by it", function()
	local sc = carrying({ overrides = OPEN, ticks = 110 })
	local limit = dribble.loose_speed(sc.state.cfg, sc.player, DT)
	T.gt(limit, PACE)
	T.lt(limit, PACE + 3, "a dribbling pace, far below a pass (" .. DEFAULTS.kick.pass_speed .. " m/s)")
	T.lt(limit, DEFAULTS.kick.pass_speed)
	-- every carry touch of a long run is within it, so letting go mid-carry
	-- leaves the ball exactly as it was
	for _, e in ipairs(touches(sc, "dribble")) do
		T.le(e.speed, limit + 1e-9)
	end
end)

T.test("fuzz: with the kick button never pressed, no turn or stop ever sends the ball away faster than a dribble", function()
	local rng = require("match.sim.rng")
	local checked = 0
	for seed = 1, 6 do
		local dice = rng.new(700 + seed)
		local st = S.world(OPEN, seed)
		local p, b = st.players[1], st.ball
		p.x, p.y, b.x, b.y = 0, 0, 0.7, 0
		local limit = dribble.loose_speed(st.cfg, p, DT)
		local dir = 1
		for _ = 1, 6000 do
			local r = rng.range(dice, 0, 1)
			if b.owner == p.id then
				if r < 0.08 then
					dir = (dir - 1 + rng.int(dice, 1, 7)) % 8 + 1
				elseif r < 0.1 then
					dir = 0
				elseif dir == 0 and r < 0.4 then
					dir = rng.int(dice, 1, 8)
				end
			elseif r < 0.3 then
				dir = trig.snap8(b.x - p.x, b.y - p.y, 0)
			end
			local mx, my = 0, 0
			if dir > 0 then
				mx, my = trig.dir_vec(dir)
			end
			world.step(st, { { mx = mx, my = my } })
			for _, e in ipairs(st.events) do
				if e.type == "touch" and (e.kind == "lose" or e.kind == "release") and e.reason ~= "contact" then
					T.le(e.speed, limit + 1e-9, "seed " .. seed .. " tick " .. st.tick .. " " .. e.kind)
					checked = checked + 1
				end
			end
			if b.owner == 0 then
				T.le(math.sqrt(b.vx * b.vx + b.vy * b.vy), limit + 1e-9, "seed " .. seed .. " tick " .. st.tick .. ": a free ball on open grass")
			end
		end
	end
	T.gt(checked, 300, "plenty of lost and released balls were checked")
end)

T.test("turn: the dribbling attribute stretches the reach (turn_control_spread)", function()
	local cfg = S.config()
	local p = { attrs = {} }
	T.eq(dribble.turn_reach(cfg, p, 1), DC.turn_reach_45, "the shipped player, a 5, has exactly the reaches")
	T.eq(dribble.turn_reach(cfg, p, 2), DC.turn_reach_90)
	T.eq(dribble.turn_reach(cfg, p, 3), DC.turn_reach_135)
	T.eq(dribble.turn_reach(cfg, p, 4), DC.turn_reach_180)
	local spread = DC.turn_control_spread
	T.gt(spread, 0)
	T.near(dribble.turn_reach(cfg, { attrs = { dribbling = 1 } }, 3), DC.turn_reach_135 * (1 + spread / 2), 1e-12)
	T.near(dribble.turn_reach(cfg, { attrs = { dribbling = 0 } }, 3), DC.turn_reach_135 * (1 - spread / 2), 1e-12)
	T.eq(dribble.turn_reach(S.config({ dribble = { turn_control_spread = 0 } }), { attrs = { dribbling = 1 } }, 3), DC.turn_reach_135)
	-- in play: the best player keeps every 135, the worst none
	local best, worst = 0, 0
	for phase = 0, 40 do
		local _, _, kept = turn_trial(3, phase, { dribbling = 1 })
		if kept then
			best = best + 1
		end
		_, _, kept = turn_trial(3, phase, { dribbling = 0 })
		if kept then
			worst = worst + 1
		end
	end
	T.eq(best, 41)
	T.eq(worst, 0)
	-- and the reach knobs themselves decide: 90 can be made to fail, 180 to work
	local over = util.deep_merge(OPEN, { dribble = { turn_reach_90 = 0.2, turn_reach_180 = 2 } })
	for phase = 0, 40, 5 do
		local _, _, kept = turn_trial(2, phase, { overrides = over })
		T.no(kept)
		_, _, kept = turn_trial(4, phase, { overrides = over })
		T.ok(kept)
	end
end)

T.test("turn: turns inside the window add up and are judged as one turn from where he started", function()
	local W = DC.turn_window_ticks
	T.ge(W, 3)
	-- sweeping 0-45-90-135-180, two ticks a step, at every phase: never a free 180
	for phase = 0, 40 do
		local sc = carrying({ overrides = OPEN, ticks = 100 + phase })
		local before = lead(sc)
		local lost_at
		for _, dir in ipairs({ 2, 3, 4, 5 }) do
			sc:run(dir, 2)
			if sc.ball.owner ~= 1 and not lost_at then
				lost_at = dir
			end
		end
		local label = "phase " .. phase .. ", lead " .. before
		T.eq(sc.ball.owner, 0, label .. ": the sweep lost it")
		local e = sc:last("touch")
		T.eq(e.kind, "lose", label)
		T.eq(e.reason, "turn", label)
		-- exactly as jumping straight there would have: at the 135 if the ball
		-- was too far ahead for that when the sweep began, otherwise at the 180
		T.eq(lost_at, (before <= DC.turn_reach_135) and 5 or 4, label)
		T.eq(e.steps, (before <= DC.turn_reach_135) and 4 or 3, label)
	end
	-- the same four 45s with more than the window between them: four free turns
	for phase = 0, 40, 4 do
		local sc = carrying({ overrides = OPEN, ticks = 100 + phase })
		for _, dir in ipairs({ 2, 3, 4, 5 }) do
			sc:run(dir, W + 1)
			T.eq(sc.ball.owner, 1, "phase " .. phase .. " direction " .. dir)
			T.eq(sc:last("touch").kind ~= "lose", true)
		end
		for _, e in ipairs(touches(sc, "turn")) do
			T.eq(e.steps, 1, "each judged on its own")
		end
	end
	-- exactly at the window they still add up; one tick more and they do not
	local function two_turns(gap)
		local sc = carrying({ overrides = OPEN, ticks = 135 }) -- ball at the far end of its rhythm
		T.gt((lead(sc)), DC.turn_reach_135)
		sc:run(3, gap)
		sc:run(4, 1)
		return sc.ball.owner == 1, sc:last("touch").steps
	end
	local kept, steps = two_turns(W)
	T.no(kept, "90 then 45 inside the window is a 135")
	T.eq(steps, 3)
	kept, steps = two_turns(W + 1)
	T.ok(kept, "after the window the 45 stands alone")
	T.eq(steps, 1)
	-- turning back inside the window is no turn at all: always kept
	for phase = 0, 40, 5 do
		local sc = carrying({ overrides = OPEN, ticks = 100 + phase })
		sc:run(3, 2)
		sc:run(1, 2)
		T.eq(sc.ball.owner, 1)
		T.eq(sc:last("touch").steps, 0)
		sc:run(8, 2)
		sc:run(2, 2)
		T.eq(sc.ball.owner, 1, "a wiggle either side of his line")
	end
	-- a window shorter than the drag cannot be used to chain turns while the
	-- ball is still coming round
	local over = util.deep_merge(OPEN, { dribble = { turn_window_ticks = 0, turn_drag_ticks = 6 } })
	local sc = carrying({ overrides = over, ticks = 135 })
	sc:run(3, 3)
	sc:run(5, 1)
	T.eq(sc.ball.owner, 0, "90 + 90 mid-drag is still a 180")
end)

T.test("turn: from standing with the ball dead at his feet any direction is kept", function()
	for dir = 1, 8 do
		local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = CARRY, y = 0 } })
		sc:wait(10)
		sc:run(dir, 1)
		T.eq(sc.ball.owner, 1, "direction " .. dir)
		sc:run(dir, 60)
		T.eq(sc.ball.owner, 1, "direction " .. dir)
		local a, l = lead(sc)
		T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH, "direction " .. dir)
		T.near(l, 0, SPOT_TOL)
	end
end)

----------------------------------------------------------------------------
-- 6. Stop
----------------------------------------------------------------------------

T.test("stop: letting go of the stick lets go of the ball; it rolls on, he pulls up", function()
	T.eq(DC.release_on_stop, 1)
	local grace = DC.stop_grace_ticks
	for phase = 0, 40, 4 do
		local sc = carrying({ overrides = OPEN, ticks = 100 + phase })
		local label = "phase " .. phase
		sc:stop(grace)
		T.eq(sc.ball.owner, 1, label .. ": not before the grace is up")
		local before = sc:now()
		sc:stop(1)
		T.eq(sc.ball.owner, 0, label)
		local e = sc:last("touch")
		T.eq(e.kind, "release", label)
		T.eq(e.reason, nil)
		local row = sc:now()
		T.eq(row.bvy, 0, label .. ": the velocity it had")
		T.lt(row.bvx, before.bvx, label)
		T.near(row.bvx, before.bvx - grass_tick(sc, before.bvx), 1e-9, label .. ": less only the grass")
		T.eq(sc.player.touch_cooldown, DC.regather_lockout_ticks)
		-- he stops within a few strides, the ball rolls on and dies on its own
		sc:stop(400)
		T.eq(sc.player.speed, 0)
		T.eq(sc.ball.vx, 0)
		T.eq(sc.ball.owner, 0, label .. ": and he did not gather it again")
		-- it rolled out all the way the grass lets a ball at its release speed
		-- roll (never decelerating harder than at that speed), and ended out
		-- of his reach ahead of him. This was pinned at 4 m on the old grass;
		-- on the plan 05 grass a released dribble rolls on about 1.5 to 4 m.
		local bc = sc.state.cfg.ball
		local least = (row.bvx ^ 2 - bc.rest_speed ^ 2) / (2 * (bc.roll_decel + bc.roll_drag * row.bvx))
		T.gt(sc.ball.x - row.bx, least, label .. ": it rolled on the whole way")
		T.gt(sc.ball.x, sc.player.x, label .. ": ahead of him")
		T.gt(sc:now().gap, DC.gather_radius, label .. ": it ended out of his reach")
		T.eq(sc:last("touch"), e, label .. ": nothing touched it after the release")
		for i = e.tick + 1, #sc.trace do
			T.le(sc.trace[i].bvx, sc.trace[i - 1].bvx, label .. ": it only ever slows down")
		end
	end
end)

T.test("stop: stop_grace_ticks forgives a stick that passes through the middle", function()
	local grace = DC.stop_grace_ticks
	T.ge(grace, 1)
	local sc = carrying({ overrides = OPEN, ticks = 110 })
	sc:stop(grace)
	sc:run(1, 200)
	T.eq(sc.ball.owner, 1, "let go for exactly the grace: still his")
	T.eq(#touches(sc, "release"), 0)
	local a = lead(sc)
	T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH)
	-- through the middle and out at a right angle: an ordinary 90 degree turn
	sc:stop(grace)
	sc:run(3, 60)
	T.eq(sc.ball.owner, 1)
	T.eq(sc:last("touch").kind, "dribble")
	T.eq(touches(sc, "turn")[1].steps, 2)
	-- grace 0: gone on the first tick
	sc = carrying({ overrides = util.deep_merge(OPEN, { dribble = { stop_grace_ticks = 0 } }), ticks = 110 })
	sc:stop(1)
	T.eq(sc.ball.owner, 0)
	T.eq(sc:last("touch").kind, "release")
end)

T.test("stop: with release_on_stop = 0 the ball stops with him", function()
	local over = util.deep_merge(OPEN, { dribble = { release_on_stop = 0 } })
	for phase = 0, 40, 4 do
		local sc = carrying({ overrides = over, ticks = 100 + phase })
		sc:stop(60)
		local label = "phase " .. phase
		T.eq(sc.ball.owner, 1, label)
		T.eq(sc.player.speed, 0)
		T.eq(sc.ball.vx, 0, label .. ": dead")
		local a, l = lead(sc)
		T.near(a, CARRY, SPOT_TOL, label .. ": at his feet")
		T.near(l, 0, SPOT_TOL)
		T.eq(#touches(sc, "release"), 0)
		T.eq(#touches(sc, "lose"), 0)
		no_teleport(sc, label)
		-- and off he goes again
		local x = sc.player.x
		sc:run(1, 120)
		T.eq(sc.ball.owner, 1)
		T.gt(sc.player.x, x + 10)
		T.gt(sc.ball.x, sc.player.x)
	end
end)

T.test("stop: a standing player who gathers keeps it dead at his feet until the stick is pushed", function()
	local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = -3, y = 0.5, vx = 9 } })
	sc:wait(300)
	T.eq(sc.ball.owner, 1)
	T.eq(sc.ball.vx, 0)
	T.eq(sc.ball.vy, 0)
	T.near((lead(sc)), CARRY, SPOT_TOL)
	T.eq(sc:count("touch"), 1, "the gather and nothing since")
	local x = sc.ball.x
	sc:wait(300)
	T.eq(sc.ball.x, x, "it does not creep")
	T.eq(sc.ball.owner, 1, "and standing still never releases it")
	sc:run(1, 90)
	T.eq(sc.ball.owner, 1)
	T.gt(sc.ball.x, x + 5, "he carries it away")
	-- one who gathers while still slowing down from a run keeps it too
	sc = Scenario.new({ overrides = OPEN, player = { x = -4.5, y = 0, dir = 1 }, ball = { x = 0, y = 0.3 } })
	sc:run(1, 12) -- 2.5 m at 12.7 m/s: still out of reach
	T.eq(sc.ball.owner, 0)
	sc:stop(60)
	T.eq(sc.ball.owner, 1, "gathered on the way to a stop")
	T.eq(#touches(sc, "release"), 0)
	T.eq(sc.ball.vx, 0)
end)

----------------------------------------------------------------------------
-- 7. Everything else that ends ownership
----------------------------------------------------------------------------

T.test("lose: his own kick ends it, with no lose event", function()
	local sc = carrying({ overrides = OPEN, ticks = 110 })
	sc:kick(1)
	T.ok(sc:find("kick"))
	T.eq(sc.ball.owner, 0)
	T.eq(#touches(sc, "lose"), 0)
	T.eq(#touches(sc, "release"), 0)
	sc:run(1, 10)
	T.eq(sc.ball.owner, 0)
end)

T.test("lose: beyond lose_radius the ball is no longer his", function()
	local sc = carrying({ overrides = OPEN, ticks = 110 })
	sc.ball.x = sc.player.x + DC.lose_radius + 0.5 -- test scaffolding: it got away
	sc:run(1, 1)
	T.eq(sc.ball.owner, 0)
	local e = sc:last("touch")
	T.eq(e.kind, "lose")
	T.eq(e.reason, "range")
	T.eq(sc.player.touch_cooldown, DC.regather_lockout_ticks)
	-- inside the radius it would still have been his
	sc = carrying({ overrides = OPEN, ticks = 110 })
	sc.ball.x = sc.player.x + DC.lose_radius - 0.3
	sc:run(1, 1)
	T.eq(sc.ball.owner, 1)
end)

T.test("lose: a wall", function()
	local sc = Scenario.new({ player = { x = 0, y = 32, dir = 3 }, ball = { x = 0, y = 32.9 } })
	local wall
	for _ = 1, 120 do
		sc:run(3, 1)
		wall = sc:find("wall")
		if wall then
			break
		end
	end
	T.ok(wall, "the ball ran into the wall ahead of him")
	T.eq(sc.ball.owner, 0)
	local e = sc:last("touch")
	T.eq(e.kind, "lose")
	T.eq(e.reason, "contact")
	T.eq(e.tick, wall.tick)
	T.gt(sc.player.touch_cooldown, 0)
	-- held up against the wall he gets it back and then simply holds it there
	sc:run(3, 120)
	T.eq(sc.ball.owner, 1)
	local n = #sc.log
	sc:run(3, 400)
	T.eq(sc.ball.owner, 1)
	T.eq(#sc.log, n, "no chatter against the wall")
	T.eq(sc.ball.vy, 0)
	-- the same sliding along it on a diagonal. (He starts pressed against it:
	-- at plan 10's 12.7 m/s, run in from 6 m out, the ball he loses at the
	-- wall comes back off his body and away from the wall, and he slides on
	-- past it.)
	sc = Scenario.new({ player = { x = 0, y = sc.state.geom.wall_y - DEFAULTS.player.body_radius, dir = 2 }, ball = { x = 0.4, y = sc.state.geom.wall_y - 0.4 } })
	sc:run(2, 150)
	T.eq(sc.ball.owner, 1, "he has it")
	n = #sc.log
	sc:run(2, 75) -- 225 ticks along the wall in all: about 34 m, short of the corner
	T.eq(sc.ball.owner, 1)
	T.eq(#sc.log, n, "and slides along the wall with it at his feet")
	T.gt(sc.ball.vx, 3, "it moves with him")
end)

T.test("lose: a net. Held up against a net or a post he holds the ball clear of it: no gather-and-lose loop", function()
	-- regression: the carry spot was kept clear of the walls only. Against a
	-- goal net it lay on the far side of the netting, so a ball resting there
	-- was gathered, pushed into the net and lost every regather_lockout_ticks.
	local r = DEFAULTS.ball.radius
	local MIRROR = { 5, 4, 3, 2, 1, 8, 7, 6 } -- a direction seen from the other end
	for _, sticky in ipairs({ 0, 1 }) do
		for gi = 1, 2 do
			-- the netting and the posts only: the poles behind the goal
			-- (plan 36) stand where he would run along the side netting
			local over = { keeper = { active = 0 }, dribble = { sticky = sticky }, pitch = { pole_radius = 0 } }
			local geom = Scenario.new({ overrides = over }).state.geom
			local goal = geom.goals[gi]
			local side = goal.side
			local hl, back, py = geom.half_length, goal.back, geom.net_y
			local side_x = back - 0.3 -- |x| on the side netting, clear of the post
			-- a scenario at this goal: |x| values and directions as for the +x goal
			local function at(px, pyy, dir, bx, by)
				local sc = Scenario.new({ overrides = over })
				sc.dir = (side > 0) and dir or MIRROR[dir]
				sc:place_player(side * px, pyy, sc.dir)
				sc:place_ball(side * bx, by)
				return sc
			end
			-- how far the ball (or `o`, e.g. the player) is from the back
			-- netting, the side netting (+y) and the +y post
			local function clear_back(sc, o)
				o = o or sc.ball
				return side * o.x - back
			end
			local function clear_side(sc, o)
				o = o or sc.ball
				return o.y - py
			end
			local function clear_post(sc, o)
				o = o or sc.ball
				return math.sqrt((o.x - goal.line_x) ^ 2 + (o.y - py) ^ 2) - geom.post_radius
			end
			-- A ball's width clear of it. Where his body against it leaves less
			-- room than that (a post is round, and the ball is big), the carry
			-- spot stops at his feet, still clear of it.
			local function held_clear(sc, clear, label)
				local room = clear(sc, sc.player)
				if room < 2 * r then
					T.near(clear(sc), room, SPOT_TOL, label .. ": no room for a ball's width: at his feet")
					T.gt(clear(sc), r, label .. ": not touching it")
				else
					T.gt(clear(sc), 2 * r - SPOT_TOL, label .. ": a ball's width clear of it")
				end
			end
			-- { name, player |x|, y, facing, ball |x|, y, the clearance that matters }
			-- the ball rests against the obstacle, he stands with his body against it
			local touch = geom.post_radius + r + 0.01 -- ball centre resting against a post
			local lean = geom.post_radius + DEFAULTS.player.body_radius + 0.01 -- his centre, his body against a post
			local cases = {
				{ "behind the back net", back + 0.36, 0, 5, back + r + 0.01, 0, clear_back },
				{ "outside the side net", side_x, py + 0.36, 7, side_x, py + r + 0.01, clear_side },
				{ "at a post, from the pitch", hl - lean, py, 1, hl - touch, py + 0.02, clear_post },
				{ "at a post, from the side", hl, py + lean, 7, hl - 0.02, py + touch, clear_post },
			}
			for _, c in ipairs(cases) do
				for _, pushing in ipairs({ false, true }) do
					local sc = at(c[2], c[3], c[4], c[5], c[6])
					local label = c[1] .. (pushing and ", pushing into it" or ", standing") .. ", goal " .. gi .. ", sticky " .. sticky
					sc:run(pushing and sc.dir or 0, 30)
					local n = #sc.log
					sc:wait(210) -- 3.5 s more: the old loop lost it 10 times in that
					T.eq(#touches(sc, "gather"), 1, label .. ": gathered once")
					T.eq(#touches(sc, "lose"), 0, label .. ": never lost")
					T.eq(sc:count("net") + sc:count("post"), 0, label .. ": never pushed into it")
					T.eq(#sc.log, n, label .. ": and no chatter")
					T.eq(sc.ball.owner, 1, label)
					T.eq(sc.ball.vx, 0, label .. ": the ball lies still")
					T.eq(sc.ball.vy, 0, label)
					held_clear(sc, c[7], label)
					T.ge((lead(sc)), -SPOT_TOL, label .. ": in front of him or at his feet")
				end
			end
			-- he runs the ball into the net or the post from 3 m out
			cases = {
				{ "into the back net", back + 3, 0.5, 5, back + 2.2, 0.5, clear_back, "net" },
				{ "into the side net", side_x, py + 3, 7, side_x, py + 2.2, clear_side, "net" },
				{ "into a post", hl - 3, py, 1, hl - 2.2, py, clear_post, "post" },
			}
			for _, c in ipairs(cases) do
				local sc = at(c[2], c[3], c[4], c[5], c[6])
				local label = "running " .. c[1] .. ", goal " .. gi .. ", sticky " .. sticky
				sc:run(sc.dir, 100)
				local n = #sc.log
				sc:wait(300)
				T.eq(#sc.log, n, label .. ": no chatter once he is held up")
				T.eq(sc.ball.owner, 1, label .. ": he has it")
				held_clear(sc, c[7], label)
				if sticky == 1 then
					-- pinned to his feet: it never reaches the net at all
					T.eq(#touches(sc, "lose"), 0, label)
					T.eq(sc:count(c[8]), 0, label)
				else
					-- the contact loses it (plan 02, item 6), once; then he
					-- gets it back and holds it
					local lost = touches(sc, "lose")
					T.eq(#lost, 1, label .. ": lost once")
					T.eq(lost[1].reason, "contact", label)
					T.eq(lost[1].tick, sc:find(c[8]).tick, label .. ": on the tick it met the " .. c[8])
					T.eq(#touches(sc, "gather"), 2, label .. ": and gathered once more")
				end
			end
			-- sliding along the back net on a diagonal he takes the ball with
			-- him, clear of the netting, round the corner and away
			local sc = at(back + 0.36, -2, 4, back + 0.25, -1.9)
			-- (55 ticks at plan 08's 8 m/s: the same 5.2 m along the net)
			local along = math.floor(55 * 8 / PACE + 0.5)
			sc:run(sc.dir, along)
			T.eq(sc.ball.owner, 1)
			held_clear(sc, clear_back, "sliding")
			T.gt(sc.ball.vy, 3, "it moves with him")
			sc:run(sc.dir, math.floor(45 * 8 / PACE + 0.5))
			T.eq(sc.ball.owner, 1, "round the corner he still has it")
			T.eq(#touches(sc, "lose"), 0)
			T.eq(sc:count("net"), 0)
		end
	end
end)

T.test("lose: jammed. A ball run dead straight into a post, a wall or a railing stops at his feet: it never goes back through him", function()
	-- regression: his body only bounced a ball that was coming at his middle.
	-- Run into a post at 12.7 m/s, the ball came back off the woodwork and
	-- past his middle inside one tick (his own step covers more ground than
	-- it was ahead of him), and so went on out through his back: 2.7 m behind
	-- him 25 ticks on with the 0.175 m ball (the 0.11 m ball happened to stop
	-- just short of his middle).
	local MIRROR = { 5, 4, 3, 2, 1, 8, 7, 6 } -- a direction seen from the other end
	local runs = 0
	for _, radius in ipairs({ DEFAULTS.ball.radius, 0.11, 0.2 }) do
		-- end kinds: a net goal (its posts), a wall, a railing (its goal posts)
		for kind = 0, 2 do
			for gi = 1, 2 do
				local over = { keeper = { active = 0 }, dribble = { sticky = 0 }, ball = { radius = radius }, ends = { kind_1 = kind, kind_2 = kind } }
				local geom = Scenario.new({ overrides = over }).state.geom
				local side = geom.goals[gi].side
				local hl, py = geom.half_length, geom.post_y
				-- { facing (as for the +x goal), start: |x| short of the line, y from the post }
				local cases = {
					{ 1, 3.0, 0 }, { 1, 2.2, 0 }, { 1, 4.1, 0 }, -- straight up the pitch, at three strides
					{ 2, 2.5, -2.5 }, { 8, 2.5, 2.5 }, -- on each diagonal
				}
				if kind == 1 then
					-- a wall has no posts: straight at the brick, clear of the painted goal
					cases = { { 1, 3.0, 1.5 }, { 1, 2.2, 1.5 }, { 1, 4.1, 1.5 } }
				elseif kind == 2 then
					-- a railing's post stands in the bars: only straight on is dead
					-- straight at it (on a diagonal the ball meets the bars first
					-- and comes away off them at an angle)
					cases = { cases[1], cases[2], cases[3] }
				end
				for ci, c in ipairs(cases) do
					for _, post in ipairs({ 1, -1 }) do
						local dir = (side > 0) and c[1] or MIRROR[c[1]]
						local label = ("radius %.3f, end kind %d, goal %d, post %+d, case %d"):format(radius, kind, gi, post, ci)
						local sc = Scenario.new({ overrides = over })
						local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
						local x0, y0 = side * (hl - c[2]), post * (py + c[3] * (kind == 1 and 1 or 0)) + (kind == 1 and 0 or c[3])
						sc:place_player(x0, y0, dir)
						sc:place_ball(x0 + fx * 0.8, y0 + fy * 0.8)
						runs = runs + 1
						-- he pushes on into it for 25 ticks, then lets go of the
						-- stick (pushing on at a round post for seconds he would slip
						-- round it in the end, which is not what this is about)
						local behind = 0
						for t = 1, 60 do
							sc:run(t <= 25 and dir or 0, 1)
							local ahead = lead(sc)
							if -ahead > behind then
								behind = -ahead
							end
						end
						T.le(sc:count("post"), 1, label .. ": it met the post once at most (a railing's bars may stop it first); no rattling between him and it")
						T.eq(#touches(sc, "deflect"), 0, label .. ": and never bounced off his body there")
						T.lt(behind, DEFAULTS.player.body_radius, label .. ": the ball never came out behind him (at most under his feet)")
						T.eq(sc.ball.owner, 1, label .. ": and he has it again, held up there")
						T.eq(#touches(sc, "lose"), 1, label .. ": lost once, on the contact")
						T.eq(#touches(sc, "gather"), 2, label)
						T.eq(sc:count("goal"), 0, label)
					end
				end
			end
		end
	end
	T.eq(runs, 3 * 2 * 2 * (5 + 3 + 3))
end)

T.test("lose: a post, and a goal", function()
	local off = { keeper = { active = 0 } }
	local sc = Scenario.new({ overrides = off })
	local g = sc.state.geom
	sc:place_player(g.half_length - 6, g.post_y, 1)
	sc:place_ball(g.half_length - 5.2, g.post_y)
	local post
	for _ = 1, 120 do
		sc:run(1, 1)
		post = sc:find("post")
		if post then
			break
		end
	end
	T.ok(post, "he ran it into the post")
	T.eq(sc.ball.owner, 0)
	T.eq(sc:last("touch").kind, "lose")
	T.eq(sc:last("touch").reason, "contact")
	-- straight into the goal: a goal ends it, silently
	sc = Scenario.new({ overrides = off })
	sc:place_player(g.half_length - 6, 1, 1)
	sc:place_ball(g.half_length - 5.2, 1)
	local goal
	for _ = 1, 120 do
		sc:run(1, 1)
		goal = sc:find("goal")
		if goal then
			break
		end
	end
	T.ok(goal, "he walked it in")
	T.eq(sc.ball.owner, 0)
	T.eq(#touches(sc, "lose"), 0)
	sc:run(1, 30)
	T.eq(sc.ball.owner, 0, "a ball in the net is nobody's")
end)

T.test("lose: the keeper taking it", function()
	local sc = Scenario.new({ seed = 3 })
	local g = sc.state.geom
	sc:place_player(g.half_length - 14, 0, 1)
	sc:place_ball(g.half_length - 13.2, 0)
	sc:run(1, 20)
	T.eq(sc.ball.owner, 1)
	local e
	for _ = 1, 200 do
		sc:run(1, 1)
		e = sc:find("catch") or sc:find("save")
		if e then
			break
		end
	end
	T.ok(e, "the keeper got to it")
	T.eq(sc.ball.owner, 0)
	local lost = touches(sc, "lose")
	T.eq(#lost, 1)
	T.eq(lost[1].reason, "contact")
	T.eq(lost[1].tick, e.tick)
	sc:run(1, 20)
	T.eq(sc.ball.owner, 0, "and it stays lost while he holds it")
end)

T.test("lose: contact with another player's body, who may then gather it himself", function()
	local sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.9, y = 0 } })
	-- a second outfield player standing in his path (test scaffolding)
	local other = util.deep_copy(sc.player)
	other.id, other.team, other.slot = 3, 2, 0
	other.x, other.y = 6, 0.2
	sc.state.players[3] = other
	-- kicking his legs out of the gather: this one is locked out, so only his body counts
	other.touch_cooldown = 1000
	local e
	for _ = 1, 120 do
		sc:run(1, 1)
		e = sc:find("touch") and touches(sc, "deflect")[1]
		if e then
			break
		end
	end
	T.ok(e, "the ball met his body")
	T.eq(e.player, 3)
	T.eq(sc.ball.owner, 0)
	T.eq(sc.ball.last_touch, 3)
	local lost = touches(sc, "lose")[1]
	T.eq(lost.player, 1)
	T.eq(lost.reason, "contact")
	T.eq(lost.tick, e.tick)
	T.gt(sc.player.touch_cooldown, 0, "the dribbler is locked out")
	-- an owned ball cannot be gathered off its owner by walking near it
	sc = Scenario.new({ overrides = OPEN, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.9, y = 0 } })
	other = util.deep_copy(sc.player)
	other.id, other.team, other.slot = 3, 2, 0
	other.x, other.y = 6, 0.9 -- within his gather radius of the dribbler's line, clear of his body
	sc.state.players[3] = other
	sc:run(1, 120)
	T.eq(sc.ball.owner, 1, "it went straight past him")
	T.eq(#touches(sc, "lose"), 0)
	-- but a free ball is his like anyone's
	sc = Scenario.new({ overrides = OPEN, player = { x = -30, y = 0, dir = 1 }, ball = { x = 6.5, y = 0.2 } })
	other = util.deep_copy(sc.player)
	other.id, other.team, other.slot = 3, 2, 0
	other.x, other.y = 6, 0.9
	sc.state.players[3] = other
	sc:wait(1)
	T.eq(sc.ball.owner, 3)
end)

-- The events of the newest step, as "type" or "type/kind".
local function events_now(sc)
	local out = {}
	for _, e in ipairs(sc.state.events) do
		out[#out + 1] = e.type .. (e.kind and ("/" .. e.kind) or "")
	end
	return table.concat(out, " ")
end

T.test("lose: a respawn clears the owner", function()
	-- a ball that respawns by itself, far from him: it is nobody's, and stays so
	local sc = carrying({ ticks = 60 })
	T.eq(sc.ball.owner, 1)
	world.reset_ball(sc.state, "dead")
	T.eq(sc.ball.owner, 0)
	sc:run(1, 5)
	T.eq(sc.ball.owner, 0)
	T.eq(#sc:touches("gather"), 1, "only the first gather, before the respawn")
	-- the reset button puts him back on his start, where the new ball lies at
	-- his feet (plan 21): the respawn clears the old owner and he takes the
	-- new ball afresh on that same tick, a gather like any other
	sc = carrying({ ticks = 60 })
	T.eq(sc.ball.owner, 1)
	sc:reset(true):run(1, 1)
	T.eq(events_now(sc), "reset touch/gather")
	T.eq(sc.ball.owner, 1)
end)

----------------------------------------------------------------------------
-- 8. Sticky mode
----------------------------------------------------------------------------

-- (this repo's: THE PROD, match/sim/dribble.lua)
T.test("sticky = 1, prod = 1: he prods the ball on once a stride and catches it up, and it is his all the while", function()
	local over = util.deep_merge(OPEN, { dribble = { sticky = 1, prod = 1 } })
	local reach, stride = DC.prod_distance, DC.prod_stride
	local sc = Scenario.new({ overrides = over, player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.6, y = 0.5 } })
	-- (HIS FOOT BRINGS IT ROUND, dribble.lua HE IS RUN ONTO IT: a person's man has a ball at
	-- his feet where it lies, and it is on his carry spot dribble.steer_touch_ticks later)
	sc:run(0, 1)
	T.eq(sc.ball.owner, 1)
	T.eq(sc.player.drag, DC.steer_touch_ticks - 1)
	sc:run(0, DC.steer_touch_ticks)
	T.eq(sc.ball.owner, 1)
	T.eq(sc.player.drag, 0)
	T.near(lead(sc), CARRY, 1e-9, "standing, it is on the carry spot")

	-- running: between the carry spot and a prod beyond it, on his line, a touch a stride
	local most, least, made, x0 = 0, 10, 0, sc.player.x
	for _ = 1, 150 do
		local since = sc.player.ctl_since
		sc:run(1, 1)
		T.eq(sc.ball.owner, 1)
		local a, l = lead(sc)
		T.near(l, 0, 1e-9, "on his line")
		T.ge(a, CARRY - 1e-9)
		T.le(a, CARRY + reach * 1.05, "never much beyond one prod")
		most, least = math.max(most, a), math.min(least, a)
		if sc.player.ctl_since < since then
			made = made + 1
			-- (the touch is made as the foot he kicks with comes through)
			local at = (sc.player.stride - DC.prod_at) % 1
			T.lt(at, sc.player.stride_step + 1e-12, "the touch is at prod_at of his stride")
		end
	end
	T.near(most, CARRY + reach, 0.01, "all the way out")
	T.near(least, CARRY, 0.02, "and caught up")
	T.near(made, (sc.player.x - x0) / stride, 1.01, "a touch a stride")
	T.ge(made, 3)

	-- the stick let go: it has stopped on the carry spot when he has
	sc:run(0, 40)
	T.eq(sc.player.speed, 0)
	T.eq(sc.ball.owner, 1)
	T.near(lead(sc), CARRY, 1e-9, "stopped: on the carry spot")

	-- every turn keeps it, in front of him the new way at once
	for _, seg in ipairs({ { 1, 20 }, { 3, 9 }, { 5, 9 }, { 8, 9 }, { 4, 9 }, { 2, 9 }, { 0, 30 }, { 6, 20 } }) do
		for _ = 1, seg[2] do
			sc:run(seg[1], 1)
			T.eq(sc.ball.owner, 1)
			local a, l = lead(sc)
			T.near(l, 0, 1e-9)
			T.ge(a, CARRY - 1e-9)
			T.le(a, CARRY + reach * 1.05)
		end
	end
	T.eq(#touches(sc, "lose"), 0)
	T.eq(#touches(sc, "release"), 0)

	-- a kick swing open: no new touch is made
	local sc2 = Scenario.new({ overrides = over, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.5, y = 0 } })
	sc2:run(1, 30)
	local same = true
	sc2.player.swing_ticks = 1000
	local was = sc2.player.ctl_since
	for _ = 1, 60 do
		sc2:run(1, 1)
		if sc2.ball.owner ~= 1 then
			break
		end
		sc2.player.swing_ticks = 1000
		same = same and sc2.player.ctl_since >= was
		was = sc2.player.ctl_since
	end
	T.ok(same, "no prod while a swing is open")
end)

T.test("sticky = 1, prod = 1: the same match from the same seed, and a snapshot carries the prod", function()
	local over = util.deep_merge(OPEN, { dribble = { sticky = 1, prod = 1 } })
	local function run()
		local sc = Scenario.new({ overrides = over, player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.6, y = 0.5 } })
		sc:run(0, 5)
		sc:run(1, 47)
		sc:run(4, 23)
		return sc
	end
	local a, b = run(), run()
	T.eq(world.hash(a.state), world.hash(b.state))
	T.gt(a.player.ctl_lead, 0, "set-up: mid prod")
	local copy = util.deep_copy and util.deep_copy(a.state) or nil
	if copy then
		T.eq(world.hash(copy), world.hash(a.state))
	end
end)

T.test("sticky = 1, prod = 0: the ball is pinned to the carry spot through every turn and stop", function()
	local over = util.deep_merge(OPEN, { dribble = { sticky = 1, prod = 0 } })
	local sc = Scenario.new({ overrides = over, player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.6, y = 0.5 } })
	local script = { { 0, 5 }, { 1, 40 }, { 5, 30 }, { 1, 2 }, { 3, 2 }, { 5, 2 }, { 7, 2 }, { 4, 30 }, { 0, 30 }, { 8, 30 }, { 4, 30 }, { 0, 3 }, { 2, 40 } }
	-- (HIS FOOT BRINGS IT ROUND: the first dribble.steer_touch_ticks ticks he has it, it is on
	-- its way to the spot from where it lay, and never further from him than it lay)
	local was = math.sqrt(0.6 * 0.6 + 0.5 * 0.5)
	local round = 0
	for _, seg in ipairs(script) do
		for _ = 1, seg[2] do
			sc:run(seg[1], 1)
			T.eq(sc.ball.owner, 1)
			local a, l = lead(sc)
			if round < DC.steer_touch_ticks then
				round = round + 1
				T.le(math.sqrt(a * a + l * l), was + 1e-9, "brought round")
			else
				T.eq(sc.player.drag, 0)
				T.near(a, CARRY, 1e-9, "pinned")
				T.near(l, 0, 1e-9)
			end
		end
	end
	T.eq(#touches(sc, "lose"), 0)
	T.eq(#touches(sc, "release"), 0)
	T.eq(#touches(sc, "dribble"), 0, "no carry touches: it never leaves his foot")
	T.gt(#touches(sc, "turn"), 6)
	-- it moves with him: its velocity is his, not zero
	sc:run(2, 30)
	T.near(sc.ball.vx, sc.player.vx, 0.15)
	T.near(sc.ball.vy, sc.player.vy, 0.15)
	-- and it can still be kicked, which ends it like any kick
	sc:kick(1)
	T.ok(sc:find("kick"))
	T.eq(sc.ball.owner, 0)
	sc:run(2, 30)
	T.gt(sc:now().gap, 2)
end)

T.test("sticky: shipped on (owner's call for testing shots), the tests run with it off, one switch on the same code path", function()
	T.eq(require("match.config.defaults").dribble.sticky, 1, "shipped default")
	T.eq(S.config().dribble.sticky, 0, "the sim tests' base")
	-- switched on in the middle of a normal carry, off again later
	local sc = carrying({ overrides = OPEN, ticks = 135 })
	T.gt((lead(sc)), CARRY + 0.1)
	T.ok(world.tune(sc.state, "dribble", "sticky", 1))
	sc:run(1, 1)
	T.near((lead(sc)), CARRY, 1e-9, "pinned from the next tick")
	sc:run(5, 20)
	T.eq(sc.ball.owner, 1, "a 180 is nothing to a sticky ball")
	T.ok(world.tune(sc.state, "dribble", "sticky", 0))
	sc:run(5, 60)
	T.eq(sc.ball.owner, 1, "back to the real thing: he carries on with touches")
	T.gt(#touches(sc, "dribble"), 3)
	local a, l = lead(sc)
	T.ok(a >= CARRY - SPOT_TOL and a <= CARRY + PUSH)
	T.near(l, 0, SPOT_TOL)
	sc:run(1, 2)
	T.eq(sc.ball.owner, 0, "and a 180 loses it again")
end)

T.test("sticky: walls hold him up without taking the ball, and it is never pinned through a net", function()
	local sc = Scenario.new({ overrides = { dribble = { sticky = 1 } }, player = { x = 35, y = 20, dir = 1 }, ball = { x = 35.9, y = 20 } })
	sc:run(1, 200)
	T.eq(sc.ball.owner, 1)
	T.eq(sc:count("wall"), 0)
	sc:run(5, 30)
	T.eq(sc.ball.owner, 1)
	-- pressed against the outside of the side netting, facing the goal's inside
	sc = Scenario.new({ overrides = { dribble = { sticky = 1 }, keeper = { active = 0 }, pitch = { pole_radius = 0 } } })
	local g = sc.state.geom
	local x = g.goals[2].back - 0.3 -- along the netting, clear of the post
	sc:place_player(x, g.net_y + 3, 7)
	sc:place_ball(x, g.net_y + 2.2)
	sc:run(7, 120)
	T.eq(sc:count("goal"), 0, "no goal through the side net")
	T.gt(sc.ball.y, g.post_y, "the ball stayed outside")
	T.eq(sc.ball.in_goal, 0)
end)

----------------------------------------------------------------------------
-- 9. Kicking the ball he owns
----------------------------------------------------------------------------

T.test("kick: an owned ball in front of him is always strikable, on the tick the foot swings", function()
	for phase = 0, 40, 2 do
		for _, hold in ipairs({ 1, 20 }) do
			local sc = carrying({ overrides = OPEN, ticks = 100 + phase })
			local hold_ticks = sc.state.cfg.kick.hold_ticks
			sc:hold_kick(hold):release(1)
			local k = sc:find("kick")
			local label = "phase " .. phase .. " hold " .. hold
			T.ok(k, label)
			if hold < hold_ticks then
				T.eq(k.kind, "pass", label)
				T.eq(k.tick, 100 + phase + hold + 1, label .. ": the pass, as the button comes up")
			else
				T.eq(k.kind, "power", label)
				T.eq(k.tick, 100 + phase + hold_ticks, label .. ": the power kick, as the hold runs out")
			end
			T.eq(sc:count("kick"), 1, label)
			T.eq(sc:count("miss"), 0)
			T.eq(sc.ball.owner, 0)
		end
	end
	-- straight out of a 90 degree turn, while the ball is still coming round
	local sc = carrying({ overrides = OPEN, ticks = 135 })
	sc:run(3, 1)
	sc:kick(1)
	local k = sc:find("kick")
	T.ok(k)
	T.le(k.tick, 135 + 1 + 2 + 1, "within a tick or two")
	T.eq(k.dir, 3, "along the new facing")
end)

T.test("kick: a ball gathered from behind is struck as soon as it is in front of him", function()
	local sc = Scenario.new({ overrides = { kick = { error_base = 0, error_control = 0 } }, player = { x = 0, y = 0, dir = 1 }, ball = { x = -0.9, y = 0 } })
	sc:wait(1)
	T.eq(sc.ball.owner, 1)
	sc:kick(1)
	sc:wait(DC.settle_ticks)
	local k = sc:find("kick")
	T.ok(k, "the swing waited for the ball to come round")
	T.ge(k.x, -sc.state.cfg.kick.reach_back, "struck once it was at his feet, not from behind him")
	T.eq(sc:count("miss"), 0)
	T.gt(sc.ball.vx, 10)
	T.eq(sc.ball.vy, 0)
end)

----------------------------------------------------------------------------
-- 10. Events and housekeeping
----------------------------------------------------------------------------

T.test("events: every touch has a known kind, a player, a place and a speed", function()
	local known = { gather = true, dribble = true, turn = true, lose = true, release = true, deflect = true }
	local sc = Scenario.new({ seed = 21, player = { x = 0, y = 0, dir = 1 }, ball = { x = 0.6, y = 0 } })
	-- run at the ball until it is his (the lockout may have to run out first)
	local function fetch()
		for _ = 1, 600 do
			if sc.ball.owner == 1 then
				return
			end
			sc:run(trig.snap8(sc.ball.x - sc.player.x, sc.ball.y - sc.player.y, 0), 1)
		end
		T.fail("he never got the ball back")
	end
	for round = 1, 4 do
		fetch()
		sc:run(sc.player.dir, 30 + round * 3) -- carry
		sc:run(trig.turn(sc.player.dir, 2), 30) -- a 90: kept
		sc:stop(20) -- let go
		fetch()
		sc:run(trig.turn(sc.player.dir, 4), 12) -- a 180: lost
		fetch()
		sc.ball.x = sc.ball.x + 4 -- test scaffolding: it gets away from him
		sc:wait(2)
	end
	local seen = {}
	for _, e in ipairs(sc:all("touch")) do
		T.ok(known[e.kind], tostring(e.kind))
		seen[e.kind] = true
		T.eq(e.player, 1)
		T.eq(type(e.x), "number")
		T.eq(type(e.y), "number")
		T.eq(type(e.z), "number")
		T.ok(e.speed >= 0)
		T.eq(e.error, nil, "the old touch error is gone")
		if e.kind == "lose" then
			T.ok(e.reason == "turn" or e.reason == "range" or e.reason == "contact")
		end
		if e.kind == "turn" then
			T.ok(e.steps >= 0 and e.steps <= 4)
		end
	end
	for _, kind in ipairs({ "gather", "dribble", "turn", "lose", "release" }) do
		T.ok(seen[kind], "the session produced a " .. kind)
	end
	local ok, why = S.check_plain(sc.state)
	T.ok(ok, why)
	T.eq(util.hash(sc.state), util.hash(util.deep_copy(sc.state)))
end)

T.test("plan 10: at 12.7 m/s close control behaves as it did at plan 08's 8 m/s", function()
	-- The same knobs at both paces: the band ahead of him and the rhythm of
	-- the touches come from push_distance and the grass, not from his pace.
	local SLOW = { player = { top_speed = 8 / DEFAULTS.player.pace_5, decel = 40 } } -- (a 5 runs at pace_5 of top_speed)
	local function measure(pace)
		local over = util.deep_merge(OPEN, pace or {})
		-- 1. ten seconds of carrying straight on: the lead and the touches
		local sc = carrying({ overrides = over, ticks = 60 })
		local lo, hi, sum, n, count = math.huge, -math.huge, 0, 0, 0
		for _ = 1, 600 do
			sc:run(1, 1)
			local a = lead(sc)
			lo, hi, sum, n = math.min(lo, a), math.max(hi, a), sum + a, n + 1
			for _, e in ipairs(sc.state.events) do
				if e.type == "touch" and e.kind == "dribble" then
					count = count + 1
				end
			end
		end
		T.eq(sc.ball.owner, 1, "he kept it all the way")
		-- 2. turns made at every point of the touch rhythm
		local kept = {}
		for steps = 1, 4 do
			kept[steps] = 0
			for phase = 0, 59 do
				local t = carrying({ overrides = over, ticks = 60 + phase })
				t:run(trig.turn(1, steps), 31)
				if #touches(t, "lose") == 0 and t.ball.owner == 1 then
					kept[steps] = kept[steps] + 1
				end
			end
			kept[steps] = kept[steps] / 60
		end
		-- 3. let go of the stick: he pulls up and the ball rolls on
		local let = carrying({ overrides = over, ticks = 75 })
		let:stop(120)
		return { lo = lo, hi = hi, mean = sum / n, per_s = count / 10, kept = kept, rolled = let.ball.x - let.player.x, released = #touches(let, "release"), owner = let.ball.owner }
	end
	local old, new = measure(SLOW), measure(nil)
	T.near(new.lo, old.lo, 0.01, "closest to his feet")
	T.near(new.hi, old.hi, 0.01, "furthest ahead")
	T.near(new.mean, old.mean, 0.01, "ahead on average: " .. new.mean)
	T.near(new.per_s, old.per_s, 0.15, "touches a second: " .. new.per_s)
	T.ok(new.lo >= CARRY - SPOT_TOL and new.hi <= CARRY + PUSH, "inside the band")
	T.eq(new.kept[1], 1, "45 degree turns are always kept")
	T.eq(new.kept[2], 1, "and 90")
	T.near(new.kept[3], old.kept[3], 0.05, "135 only near his feet, as often as before: " .. new.kept[3])
	T.gt(new.kept[3], 0.1)
	T.lt(new.kept[3], 0.35)
	T.eq(new.kept[4], 0, "180 always lost")
	-- letting go lets it roll on, never sticky; at the faster pace it runs on
	-- further (about 7.4 m ahead of him once both have stopped, 3.2 m at 8 m/s)
	T.eq(new.released, 1)
	T.eq(new.owner, 0)
	T.gt(new.rolled, old.rolled, "it rolls on further from a faster run")
	T.gt(old.rolled, 2)
end)
