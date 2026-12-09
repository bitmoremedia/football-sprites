-- The keeper's RULES (match/sim/keeper.lua; plans 64, 65 and 67), never his
-- tuning: how far, how fast, how soon and how often he does a thing is the
-- owner's to change by playing, so nothing here knows a figure. Drawing, poses
-- and the debug block are not tested. Penalties: penalty_spec.lua. The chip:
-- chip_spec.lua.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local dribble = require("match.sim.dribble")
local keeper = require("match.sim.keeper")
local kick = require("match.sim.kick")
local rng = require("match.sim.rng")
local trig = require("match.sim.trig")
local util = require("match.sim.util")

local STICKY = { dribble = { sticky = 1 } } -- (as shipped: a man running straight keeps the ball)
-- Hands that never hold a struck ball: the odds of a catch are 0.
local NO_HANDS = { keeper = { hold_sure_1 = 0, hold_sure_10 = 0, hold_never_1 = 0, hold_never_10 = 0 } }
local STAYS_HOME = { keeper = { rush_zone = 0 } } -- he does not come out
local CLEAN = { kick = { error_base = 0, error_control = 0 } }

local function with(...)
	local out = {}
	for _, o in ipairs({ ... }) do
		out = util.deep_merge(out, o)
	end
	return out
end

-- Ratings of 1 to 10, e.g. rated({ agility = 10 }).
local function rated(r)
	local d = {}
	for name, n in pairs(r) do
		d[name] = (n - 1) / 9
	end
	return { attrs = { default = d } }
end

-- Every tick's watch on keeper k for the two rules of his body. Call the
-- function returned after each step; it fails on the tick a rule is broken.
local function body_watch(st, k)
	local r = st.cfg.keeper.body_radius
	local function length()
		local dx, dy, dz = k.hand_x - k.x, k.hand_y - k.y, k.hand_z - (k.feet_z + r)
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	local full = length()
	local side = st.geom.goals[k.k_goal].side
	local was, px = k.k_state, k.x
	local got = { left = 0, right = 0, feet = 0 }
	return function(label)
		local at = label .. ", tick " .. st.tick
		T.near(length(), full, 1e-6, at .. ": one solid piece, his length never changes")
		T.eq(k.hand_x, k.x, at .. ": he never leans forward or back")
		local off = k.k_state == "dive" or k.k_state == "down"
		if off and (was == "dive" or was == "down") then
			if k.k_feet == 1 then
				T.ge(-side * (k.x - px), 0, at .. ": sliding out at feet he only goes out from his goal")
			else
				T.eq(k.x, px, at .. ": off his feet he never moves forward or back")
			end
		end
		for _, e in ipairs(st.events) do
			if e.type == "dive" and e.player == k.id and not e.jump then
				T.ok(e.side == 1 or e.side == -1, at .. ": a dive is to one side")
				if e.feet then
					got.feet = got.feet + 1
				elseif e.side == 1 then
					got.left = got.left + 1
				else
					got.right = got.right + 1
				end
			end
		end
		was, px = k.k_state, k.x
	end, got
end

-- Player 1 running straight at the goal with the ball at his feet, `gap`
-- metres from the line and y across, the keeper where he starts.
local function runner(gap, y, over, seed)
	local sc = Scenario.new({ overrides = with(STICKY, CLEAN, over), seed = seed })
	local st = sc.state
	local x = st.geom.half_length - gap
	sc:place_player(x, y, 1)
	sc:place_ball(x + st.cfg.dribble.carry_distance, y)
	return sc, st, st.players[2]
end

-- What happened on this step.
local function event(st, ev_type)
	return S.find(st.events, ev_type)
end

----------------------------------------------------------------------------
-- His body
----------------------------------------------------------------------------

T.test("he dives only sideways, and is one solid piece all through it: a sweep of shots", function()
	local left, right = 0, 0
	for seed = 1, 6 do
		local dice = rng.new(seed)
		local n = 1 + (seed % 3) * 4.5 -- ratings 1, 5.5 and 10
		local st = S.world(with(STAYS_HOME, rated({ agility = n, speed = n, handling = n })), seed)
		local k, b, line = st.players[2], st.ball, st.geom.half_length
		st.players[1].x, st.players[1].y = -40, 30
		local watch, got = body_watch(st, k)
		for shot = 1, 12 do
			-- from anywhere in front of goal, at anywhere across the mouth and a
			-- little beyond, along the grass or rising, straight or bent; he may
			-- still be getting up from the last one
			local x, y = line - rng.range(dice, 8, 26), rng.range(dice, -14, 14)
			local ty = rng.signed(dice) * st.geom.goal_half_width * 1.2
			local dx, dy = line - x, ty - y
			local v = rng.range(dice, 16, 40) / math.sqrt(dx * dx + dy * dy)
			ball.place(b, x, y, 0)
			ball.launch(b, dx * v, dy * v, rng.range(dice, 0, 11), rng.signed(dice) * 30, 1)
			S.step(st, 75, nil, function()
				watch("seed " .. seed .. " shot " .. shot)
			end)
		end
		left, right = left + got.left, right + got.right
	end
	T.gt(left, 5, "he was seen diving one way")
	T.gt(right, 5, "and the other")
end)

T.test("going down at feet he lies sideways too, and slides out only from his goal, one solid piece", function()
	local feet = 0
	for i, y in ipairs({ -4, 0, 1.5, 5 }) do
		local sc, st, k = runner(17, y, rated({ speed = (i % 2 == 0) and 10 or 3 }), i)
		local watch, got = body_watch(st, k)
		for _ = 1, 200 do
			sc:run(1, 1)
			watch("from y " .. y)
		end
		feet = feet + got.feet
	end
	T.gt(feet, 0, "he was seen going down at feet")
end)

T.test("a ball still at a man's feet is not a shot: he never dives at it as one", function()
	for _, over in ipairs({ STAYS_HOME, {} }) do
		for i, y in ipairs({ -9, -4, 0, 2, 7 }) do
			-- at pace 10 a carried ball is faster than many a shot
			local sc, st, k = runner(26, y, with(over, rated({ pace = 10, agility = 10, speed = 10 })), i)
			local dir = 1
			if y > 6 then
				dir = 8 -- in from the side
			elseif y < -6 then
				dir = 2
			end
			sc:place_player(nil, nil, dir)
			local c = st.cfg.dribble.carry_distance
			sc:place_ball(sc.player.x + c * trig.DIR_X[dir], y + c * trig.DIR_Y[dir])
			local carried = 0
			for _ = 1, 110 do
				local had = st.ball.owner == 1
				sc:run(dir, 1)
				local e = event(st, "dive")
				if had and st.ball.owner == 1 then
					carried = carried + 1
					T.no(e ~= nil and not e.feet, "dived at a carried ball, y " .. y .. " tick " .. st.tick)
				end
				if k.k_state ~= "set" or st.ball.x > st.geom.half_length - 2 then
					break
				end
			end
			T.gt(carried, 20, "he had it at his feet, y " .. y)
		end
	end
end)

----------------------------------------------------------------------------
-- At a man's feet (plan 65)
----------------------------------------------------------------------------

T.test("a ball he takes at a man's feet is always held, never parried", function()
	local claimed = 0
	for i, y in ipairs({ -3, -1, 0, 0.5, 2, 4 }) do
		for _, speed in ipairs({ 1, 10 }) do
			local sc, st, k = runner(17, y, with(NO_HANDS, rated({ speed = speed })), i)
			for _ = 1, 200 do
				local had = st.ball.owner == 1
				sc:run(1, 1)
				T.no(had and event(st, "save"), "parried off his feet, y " .. y .. " tick " .. st.tick)
				if had and event(st, "catch") then
					claimed = claimed + 1
					T.eq(st.ball.held_by, k.id)
				end
				if event(st, "penalty") or event(st, "catch") then
					break
				end
			end
		end
	end
	T.gt(claimed, 0, "he was seen taking it at a man's feet")
end)

-- A man runs in at the keeper from y, straight at the goal. `lead` ticks before
-- the keeper goes down at his feet `act` takes over his pad: called before
-- every tick with t = 0 on the tick after the keeper went down. Returns what
-- came of it, or nil if the keeper never went down at his feet.
local function taken(y, over, seed, lead, act)
	local down
	local ahead = runner(17, y, over, seed)
	for t = 1, 200 do
		ahead:run(1, 1)
		local e = event(ahead.state, "dive")
		if e and e.feet then
			down = t
			break
		end
	end
	if down == nil then
		return nil
	end
	local sc, st, k = runner(17, y, over, seed)
	sc:run(1, down - 1 - lead)
	local got = { down = false, touched = false, goal = false, keeper = k.id }
	local over_at = nil
	for t = down - lead, down + 300 do
		if over_at == nil and t >= down + 1 - lead then
			act(sc, t - down - 1)
		end
		sc:wait(1)
		for _, e in ipairs(st.events) do
			if e.type == "dive" and e.feet then
				got.down = true
			elseif got.down and (e.type == "catch" or e.type == "save") then
				got.touched = true
			elseif e.type == "floored" and e.player == 1 then
				got.floored = e
			elseif e.type == "goal" then
				got.goal = true
			elseif e.type == "penalty" then
				got.penalty = e
			end
		end
		if got.penalty then
			break
		end
		if over_at == nil and (got.goal or got.touched) then
			over_at = t + 60 -- (a penalty still to come would come at the judging, soon after)
		end
		if t == over_at then
			break
		end
	end
	return got
end

-- What the man does, on or after the tick the keeper goes down: name, lead, act.
local ACTS = {
	{ "runs on", 0, function(sc)
		sc:stick(1)
	end },
	{ "turns away", 0, function(sc)
		sc:stick(5)
	end },
	{ "cuts across", 0, function(sc)
		sc:stick(3)
	end },
	{ "stops", 0, function(sc)
		sc:stick(0)
	end },
	{ "taps it past him", 0, function(sc, t)
		sc.input.kick = t == 0
	end },
	{ "shoots", 8, function(sc, t)
		sc:stick(1)
		sc.input.kick = t < 6
	end },
	{ "has lost it", 0, function(sc, t)
		if t == 0 then -- the ball is nowhere near either of them
			dribble.release(sc.state, nil)
			sc:place_ball(0, 25)
		end
	end },
	{ "has it rolling in behind him", 0, function(sc, t)
		if t == 0 then -- his own kick, still on its way when the keeper's slide is over
			local geom = sc.state.geom
			local y = (sc.player.y > 0) and -geom.goal_half_width + 1 or geom.goal_half_width - 1
			dribble.release(sc.state, nil)
			sc:place_ball(geom.half_length - 5, y, 0, 6, 0)
			sc.ball.last_touch = 1
		end
	end, waits = true, over = { ball = { roll_decel = 0, roll_drag = 0 } } },
}

-- Every act from every place against keepers of these ratings: the rule, each
-- time.
local function takes_the_man(ratings)
	local downs, plays_on, fouls = 0, 0, 0
	for i, y in ipairs({ 0, 1.2, -4 }) do
		for _, r in ipairs(ratings) do
			for _, a in ipairs(ACTS) do
				local label = a[1] .. ", y " .. y .. ", keeper agility " .. r.agility .. " speed " .. r.speed
				local got = taken(y, with(rated({ agility = r.agility, speed = r.speed, shooting = 10 }), a.over or {}), i, a[2], a[3])
				if got and got.down then
					downs = downs + 1
					T.ok(got.floored or got.goal, label .. ": the man goes down")
					if a.waits then
						T.no(got.penalty, label .. ": his kick is still on its way, so the penalty waits for it")
					end
					if got.touched then
						plays_on = plays_on + 1
						T.no(got.penalty, label .. ": he got the ball, play on")
					elseif got.goal then
						T.no(got.penalty, label .. ": the goal stands")
					elseif got.floored.area then
						fouls = fouls + 1
						T.ok(got.penalty, label .. ": he took the man and not the ball, a penalty")
						T.eq(got.penalty.by, got.keeper)
						T.eq(got.penalty.on, 1)
					end
				end
			end
		end
	end
	T.gt(downs, 0, "he was seen going down at feet")
	T.gt(plays_on, 0, "and getting the ball")
	T.gt(fouls, 0, "and not getting it")
end

T.test("a keeper who goes down at feet always takes the man; a penalty only if he does not get the ball", function()
	takes_the_man({ { agility = 1, speed = 1 }, { agility = 1, speed = 4 } })
end)

-- (Who does it must not change the rule: a keeper with a long slide, or one who is
-- soon up again, must be judged too.)
T.test("a keeper with a long slide, or quick to get up, is judged for taking the man like any other", function()
	takes_the_man({ { agility = 1, speed = 10 }, { agility = 10, speed = 5 }, { agility = 10, speed = 10 } })
end)

----------------------------------------------------------------------------
-- His hands and his ratings (plan 64)
----------------------------------------------------------------------------

-- A ball struck straight at him at `v` as he stands, with this handling.
-- Returns "catch" or "save", and the match's hash then.
local function at_him(handling, seed, v)
	local st = S.world(with(STAYS_HOME, rated({ handling = handling })), seed)
	local k = st.players[2]
	st.players[1].x, st.players[1].y = -40, 30
	S.shoot(st, k.x - 6, k.y, 0.4, v, 0, 1, 0)
	local log = S.step(st, 40, nil, function()
		return event(st, "catch") ~= nil or event(st, "save") ~= nil
	end)
	return (S.find(log, "catch") and "catch") or (S.find(log, "save") and "save"), world.hash(st)
end

T.test("catch or parry is a seeded chance set by his handling", function()
	local cfg = S.config(rated({ handling = 5 }))
	local sure, never = keeper.hold_speeds(cfg, { attrs = {} }, 0)
	local v = (sure + never) / 2 -- a ball a 5 sometimes holds and sometimes does not
	local held = { [1] = 0, [5] = 0, [10] = 0 }
	for seed = 1, 60 do
		for _, h in ipairs({ 1, 5, 10 }) do
			local what = at_him(h, seed, v)
			T.ok(what, "it got to him")
			if what == "catch" then
				held[h] = held[h] + 1
			end
		end
	end
	T.gt(held[5], 0, "a 5 holds some of them")
	T.lt(held[5], 60, "and not all of them: the same ball, only the seed differs")
	T.ge(held[5], held[1], "better hands hold at least as many")
	T.ge(held[10], held[5])
	T.gt(held[10], held[1], "a 10 holds more than a 1")
	for seed = 1, 10 do
		local a, ha = at_him(5, seed, v)
		local b, hb = at_him(5, seed, v)
		T.eq(a, b, "the same seed, the same answer")
		T.eq(ha, hb)
	end
end)

-- Goals let in from the same spread of shots, struck as the game strikes them.
local function beaten(ratings)
	local goals = 0
	for _, gap in ipairs({ 13, 17, 21, 25 }) do
		for step = -4, 4 do
			local st = S.world(with(CLEAN, rated(ratings)), 3)
			local p, b = st.players[1], st.ball
			local y = step / 4 * (st.geom.goal_half_width - st.cfg.ball.radius - 0.1)
			ball.place(b, st.geom.half_length - gap, y, 0)
			p.x, p.y = b.x - 0.6, y
			p.dir, p.fx, p.fy = 1, trig.DIR_X[1], trig.DIR_Y[1]
			kick.strike(st, p, kick.POWER)
			local log = S.step(st, 90, nil, function()
				return event(st, "goal") ~= nil or event(st, "catch") ~= nil
			end)
			goals = goals + S.count(log, "goal")
		end
	end
	return goals
end

T.test("a better keeper is beaten less", function()
	local worst = beaten({ agility = 1, speed = 1, handling = 1 })
	local best = beaten({ agility = 10, speed = 10, handling = 10 })
	T.lt(best, worst * 0.75, "a 10 lets in clearly fewer than a 1")
	for _, name in ipairs({ "agility", "speed", "handling" }) do
		local r = { agility = 1, speed = 1, handling = 1 }
		r[name] = 10
		T.le(beaten(r), worst * 1.1, "better " .. name .. " alone does not make him worse")
	end
end)
