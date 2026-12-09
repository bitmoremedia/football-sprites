-- Which kick a press gives from where he stands, and how the shot flies
-- (plans 19 to 28 and 30; the header of match/sim/kick.lua):
--   * hold: the punt from his own half, the shot from halfway on (no punt zone
--     on a pitch shorter than kick.punt_min_pitch); tap: a pass, or a finish
--     close in while he faces the goal line;
--   * the shot's flight plan: up to where the goal is, or would be, then it
--     falls as any ball does; never over the bar when struck at the goal;
--   * the same pace whichever way he faces; the punt keeps its lift.
-- Expected numbers are worked out from the config, so a tuning round moves
-- them with it; tolerances are about one tick of the ball's travel.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local kick = require("match.sim.kick")
local chip = require("match.sim.chip")
local ball = require("match.sim.ball")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local venues = require("match.config.venues")

-- No kick error (the ball leaves exactly along his facing) and the keeper
-- stood aside (keeper.active 0: the ball passes through him). The keeper is
-- a placeholder; nothing here is about him.
local CLEAN = { kick = { error_base = 0, error_control = 0 }, keeper = { active = 0 } }

-- A player rated 10 for shooting (the shipped carry, kick.shot_carry, takes his
-- shot past halfway), and one whose shot is carried as far as it likes: the
-- flight plan itself, up to where the goal is. What a lower rating's carry
-- does to it has tests of its own (HOW FAR A SHOT CARRIES).
local TEN = { attrs = { default = { shooting = 1 } } }
local CARRIED = { kick = { shot_carry = 1000 } }
local FAR = util.deep_merge(TEN, CARRIED)

-- The edge of the shot zone: halfway (pitch.lua).
local ZONE = S.config().pitch.length / 2

local function overrides(over)
	return util.deep_merge(CLEAN, over)
end

-- Player 1 standing `gap` metres from the goal line he attacks (the +x one
-- in the kick-about) and `y` across, facing dir, with the ball at rest where
-- a standing player keeps it (dribble.carry_distance ahead of him).
local function stand(gap, y, dir, over)
	local sc = Scenario.new({ overrides = overrides(over) })
	local st = sc.state
	T.eq(st.geom.goals[st.teams[1].attacks].side, 1, "set-up: he attacks the +x goal")
	local x = st.geom.half_length - gap
	local c = st.cfg.dribble.carry_distance
	sc:place_player(x, y, dir)
	sc:place_ball(x + c * trig.DIR_X[dir], y + c * trig.DIR_Y[dir])
	return sc
end

-- Strike the hold kick and follow the ball for n ticks, holding `stick`
-- (a direction, for curl) from the strike on. Returns the "kick" event and
-- one row per tick from the tick it was struck (row 1: the ball has flown
-- that tick): x, y, z (its bottom), top (z + 2 radius), vz, d (along the
-- grass from where it was struck), plan (still on its flight plan) and ev
-- (the event types of that tick as a set, plus "bar" for the crossbar).
-- Third: the flight plan as it was set at the strike (up: ticks it climbs,
-- hang: ticks it then flies level).
local function strike(sc, n, stick)
	sc:power()
	local k = sc:find("kick")
	T.ok(k, "struck")
	local set = { up = sc.ball.fly_up, hang = sc.ball.fly_hang }
	if stick then
		sc:stick(stick)
	end
	local b, r = sc.ball, sc.state.cfg.ball.radius
	local rows = {}
	local function row()
		local ev = {}
		for _, e in ipairs(sc.state.events) do
			ev[e.type] = true
			if e.type == "post" and e.part == "bar" then
				ev.bar = true
			end
		end
		rows[#rows + 1] = {
			x = b.x,
			y = b.y,
			z = b.z,
			top = b.z + 2 * r,
			vz = b.vz,
			d = math.sqrt((b.x - k.x) ^ 2 + (b.y - k.y) ^ 2),
			plan = b.fly_n > 0,
			ev = ev,
		}
	end
	row()
	for _ = 2, n do
		sc:wait(1)
		row()
	end
	return k, rows, set
end

-- The top of the ball, interpolated, when the ball's x first reaches `x`
-- (and the row it does it on); nil if it never does.
local function top_at(rows, x)
	for i = 2, #rows do
		local a, b = rows[i - 1], rows[i]
		if a.x < x and b.x >= x then
			local f = (x - a.x) / (b.x - a.x)
			return a.top + (b.top - a.top) * f, i
		end
	end
	return nil
end

-- The first row (from `from`) with any of the given event types, or nil.
local function first_event(rows, from, ...)
	for i = from, #rows do
		for _, t in ipairs({ ... }) do
			if rows[i].ev[t] then
				return i
			end
		end
	end
	return nil
end

-- The last row still on the flight plan.
local function last_plan_row(rows)
	local last = 0
	for i = 1, #rows do
		if rows[i].plan then
			last = i
		end
	end
	return last
end

-- What the shipped player (a 5 for shooting) strikes a kick at: his share of
-- the speed in the config, which is a 10's (kick_spec tests the shares).
local function struck_at(cfg, kind, style)
	return kick.launch_speed(cfg, { role = "outfield", attrs = {} }, kind, style)
end

-- How far the ball goes along the grass in one tick at the power kick's pace.
local function one_tick(cfg)
	return struck_at(cfg, "power", "shot") / cfg.sim.hz
end

-- The ball after its flight plan is ordinary: from row i on, until anything
-- but the air acts on it, its upward speed changes each tick by gravity
-- (and a little drag).
local function falls_freely(rows, i, cfg, label)
	local g = cfg.ball.gravity / cfg.sim.hz
	local n = 0
	for j = i + 1, #rows do
		local ev = rows[j].ev
		if ev.bounce or ev.wall or ev.post or ev.net or ev.goal then
			break
		end
		T.no(rows[j].plan, label .. ": the plan is over")
		T.near(rows[j].vz - rows[j - 1].vz, -g, 0.05, label .. ": gravity has it, row " .. j)
		n = n + 1
	end
	T.gt(n, 2, label .. ": it was seen falling")
end

local FORWARD = { 1, 2, 8 } -- facing the goal line he attacks: straight up and both forward diagonals
local NOT_FORWARD = { 3, 4, 5, 6, 7 } -- square and back

----------------------------------------------------------------------------
-- Which kick
----------------------------------------------------------------------------

T.test("a hold in his own half is the punt and from halfway on the shot, whichever way he faces", function()
	local zone = ZONE
	local cases = {
		{ zone + 30, "punt" },
		{ zone + 10, "punt" },
		{ zone + 0.5, "punt" },
		{ zone, "shot" }, -- the edge is in
		{ zone - 0.5, "shot" },
		{ zone / 2, "shot" },
		{ 3, "shot" },
	}
	for _, case in ipairs(cases) do
		for dir = 1, 8 do
			local label = case[1] .. " m out, facing " .. dir
			local sc = stand(case[1], 0, dir)
			T.eq(sc.state.geom.shot_zone, zone, "set-up: a pitch with a punt zone")
			T.eq(kick.style(sc.state, sc.player, "power"), case[2], label)
			sc:power()
			local k = sc:find("kick")
			T.eq(k.kind, "power", label)
			T.eq(k.style, case[2], label .. ": the event says which")
			T.eq(k.speed, struck_at(sc.state.cfg, "power", case[2]), label .. ": the same strike")
		end
	end
end)

T.test("a pitch shorter than kick.punt_min_pitch has no punt zone: every hold kick on it is the shot", function()
	local kc = S.config().kick
	-- just under the limit: from his own end it is still the shot
	local short = { pitch = { length = kc.punt_min_pitch - 2 } }
	local sc = stand(kc.punt_min_pitch - 4, 0, 1, short)
	T.gt(kc.punt_min_pitch - 4, sc.state.geom.half_length, "set-up: in his own half")
	sc:power()
	T.eq(sc:find("kick").style, "shot", "no punt on a short pitch")
	-- at the limit there is a punt zone again
	sc = stand(kc.punt_min_pitch / 2 + 5, 0, 1, { pitch = { length = kc.punt_min_pitch } })
	sc:power()
	T.eq(sc:find("kick").style, "punt", "a pitch of punt_min_pitch has a punt zone")
	-- the playground venue is that short: shot from end to end, every way
	local play = venues.playground
	T.lt(play.pitch.length, kc.punt_min_pitch, "set-up: the playground is a short pitch")
	for dir = 1, 8 do
		sc = stand(play.pitch.length - 1, 0, dir, play)
		sc:power()
		T.eq(sc:find("kick").style, "shot", "playground, from his own end, facing " .. dir)
	end
	-- punt_min_pitch 0: every pitch has its punt zone, the short one too
	sc = stand(kc.punt_min_pitch / 2 + 5, 0, 1, util.deep_merge(short, { kick = { punt_min_pitch = 0 } }))
	sc:power()
	T.eq(sc:find("kick").style, "punt", "punt_min_pitch 0")
end)

T.test("a tap is a pass, or a finish within kick.finish_range of the goal while he faces its goal line", function()
	local kc = S.config().kick
	local range = kc.finish_range
	T.gt(range, 4, "set-up: room for a finish")
	-- A tap facing the goal line, inside finish_range or the chip's own zone
	-- around it (kick.chip_range), waits kick.chip_ticks for a second tap
	-- (plan 67) and is struck then, for what it is there; every other tap is
	-- struck as he lets go.
	local near = math.max(range, kc.chip_range)
	local wait = chip.window(S.config())
	T.gt(wait, 0, "set-up: the chip is on")
	local function tap(gap, y, dir, over)
		local sc = stand(gap, y, dir, over)
		sc:pass()
		local facing = dir == 1 or dir == 2 or dir == 8
		if facing and gap * gap + y * y <= near * near and chip.window(sc.state.cfg) > 0 then
			T.eq(sc:count("kick"), 0, "waiting for a second tap")
			sc:wait(wait - 1)
			T.eq(sc:count("kick"), 0, "waiting still, to the last tick")
			sc:wait(1)
		end
		local k = sc:find("kick")
		T.ok(k, "struck")
		T.eq(sc.state.tick, k.tick, "on this very tick")
		T.eq(k.kind, "pass", "the button's kick is the tap")
		return k
	end
	-- (distances to the middle of the goal: inside and outside the range)
	local inside = { { range / 2, 0 }, { range * 0.6, range * 0.6 }, { 1.5, -range * 0.8 } }
	local outside = { { range + 1, 0 }, { range * 0.75, range * 0.75 } }
	for _, at in ipairs(inside) do
		for _, dir in ipairs(FORWARD) do
			local k = tap(at[1], at[2], dir)
			T.eq(k.style, "finish", "facing the goal line (" .. dir .. ") from " .. at[1] .. ", " .. at[2])
			T.eq(k.speed, struck_at(S.config(), "pass", "finish"))
			T.gt(k.speed, kc.pass_speed, "a finish is struck harder than a pass")
			-- with the chip off (chip_ticks 0) the same kick goes on the release
			local now = tap(at[1], at[2], dir, { kick = { chip_ticks = 0 } })
			T.eq(now.style, "finish", "no chip: still the finish")
			T.eq(now.tick, 2, "struck as he lets go")
		end
		for _, dir in ipairs(NOT_FORWARD) do
			local k = tap(at[1], at[2], dir)
			T.eq(k.style, "pass", "facing square or back (" .. dir .. "): a lay-off still works")
			T.eq(k.speed, kc.pass_speed)
		end
		T.eq(tap(at[1], at[2], 1, { kick = { finish_range = 0 } }).style, "pass", "finish_range 0: a tap is always a pass")
	end
	for _, at in ipairs(outside) do
		for _, dir in ipairs(FORWARD) do
			T.eq(tap(at[1], at[2], dir).style, "pass", "outside the range, facing " .. dir)
		end
	end
	T.eq(tap(30, 0, 1).style, "pass", "far out")
end)

----------------------------------------------------------------------------
-- The shot's flight plan
----------------------------------------------------------------------------

T.test("a shot at goal climbs for shot_climb_ticks to shot_top and flies level there until it is in", function()
	local sc = stand(20, 0, 1, TEN)
	local cfg = sc.state.cfg
	local kc = cfg.kick
	local climb = kc.shot_climb_ticks
	local k, rows, set = strike(sc, 90)
	T.eq(k.style, "shot")
	T.eq(set.up, climb, "from 20 m: the whole climb")
	for i = 2, climb do
		T.gt(rows[i].top, rows[i - 1].top, "climbing, row " .. i)
	end
	T.near(rows[climb].top, kc.shot_top, 0.01, "at the top when the climb is done")
	local goal = first_event(rows, 1, "goal")
	T.ok(goal, "it goes in")
	for i = climb, goal do
		T.near(rows[i].top, kc.shot_top, 0.01, "level at shot_top, row " .. i)
	end
	T.near(top_at(rows, sc.state.geom.half_length - cfg.ball.radius), kc.shot_top, 0.01, "arriving at full height")
	-- the plan is over the tick after it is in the net
	T.no(rows[goal + 1].plan, "in the net: an ordinary ball")
end)

T.test("from close in the climb is shortened to be up by the goal line, never below shot_climb_min_ticks", function()
	local cfg = S.config(CLEAN)
	local kc = cfg.kick
	local least, climb = kc.shot_climb_min_ticks, kc.shot_climb_ticks
	T.lt(least, climb, "set-up")
	local line = cfg.pitch.length / 2 - cfg.ball.radius -- the front of the ball at the goal line
	local was = 0
	local rising_in, up_in = 0, 0
	for _, gap in ipairs({ 1.5, 2, 3, 4, 5, 6, 8, 10, 15, 20 }) do
		local label = gap .. " m out"
		local sc = stand(gap, 0, 1)
		local _, rows, set = strike(sc, 40)
		T.ge(set.up, least, label .. ": never below shot_climb_min_ticks")
		T.le(set.up, climb, label .. ": never above shot_climb_ticks")
		T.ge(set.up, was, label .. ": the climb is only shortened from closer in")
		was = set.up
		-- line_row: the first tick the front of the ball is over the line
		local at_line, line_row = top_at(rows, line)
		T.ok(at_line, label .. ": it gets to the line")
		if set.up <= line_row then
			-- up by the time it gets there (to within a tick, and a short
			-- climb tops out a few centimetres under shot_top: ball.step flies
			-- the climb's speed exactly but its height only to about
			-- fly_h * (1 - shot_jump) / climb_ticks^2, 3 cm at 6 ticks)
			up_in = up_in + 1
			T.near(rows[line_row].top, kc.shot_top, 0.035, label .. ": up when it gets to the line")
			T.near(at_line, kc.shot_top, 0.05, label)
		else
			-- too close to be up even in shot_climb_min_ticks: in still rising
			rising_in = rising_in + 1
			T.eq(set.up, least, label .. ": only from inside the shortest climb")
			T.gt(rows[line_row].vz, 0, label .. ": still rising at the line")
			T.lt(at_line, kc.shot_top - 0.1, label)
		end
	end
	T.eq(was, climb, "from distance: the whole climb")
	T.gt(rising_in, 0, "set-up: some went in still rising")
	T.gt(up_in, 5, "set-up: most were up in time")
end)

T.test("shot_climb_ticks is never taken as less than 1", function()
	local function flight(v)
		local sc = stand(20, 0, 1, { kick = { shot_climb_ticks = v } })
		local k, rows, set = strike(sc, 40)
		T.eq(k.style, "shot", "shot_climb_ticks " .. v)
		return rows, set
	end
	local one = flight(1)
	for _, v in ipairs({ 0, -3, 0.4 }) do
		local rows, set = flight(v)
		T.eq(set.up, 1, "shot_climb_ticks " .. v .. ": one tick")
		T.ok(rows[1].plan, "shot_climb_ticks " .. v .. ": still a flight plan")
		for i = 1, #rows do
			T.eq(rows[i].top, one[i].top, "shot_climb_ticks " .. v .. " flies as 1 does, row " .. i)
		end
	end
	-- up at once and then level
	T.gt(one[1].top, 2 * S.config().ball.radius + 0.5, "up off the grass in one tick")
	for i = 2, 30 do
		T.eq(one[i].top, one[1].top, "level, row " .. i)
	end
end)

T.test("a 10's shot at goal arrives at shot_top from anywhere in the shot zone, straight or on a forward diagonal as far as it carries", function()
	local cfg = S.config(overrides(TEN))
	local kc = cfg.kick
	local line = cfg.pitch.length / 2 - cfg.ball.radius
	local reached = 0
	for _, gap in ipairs({ 4, 6, 8, 10, 15, 20, 25, 30, ZONE - 0.5 }) do
		-- aimed at the middle of the goal: straight, and from the side on a diagonal
		for _, case in ipairs({ { 1, 0 }, { 2, -gap }, { 8, gap } }) do
			local label = gap .. " m out, facing " .. case[1]
			-- (a diagonal from further out than he carries falls short of the
			-- line, as it should: below)
			if gap / trig.DIR_X[case[1]] <= kc.shot_carry then
				reached = reached + 1
				-- (from close in the shipped 5: a 10's is there before it is up, as
				-- the climb's own test above says)
				local sc = stand(gap, case[2], case[1], gap > 10 and TEN or nil)
				local k, rows, set = strike(sc, 120)
				T.eq(k.style, "shot", label)
				local at_line, line_row = top_at(rows, line)
				if set.up < line_row then
					-- its whole climb, then level: at shot_top
					T.near(at_line, kc.shot_top, 0.01, label .. ": at full height at the line")
				else
					-- from close in, up just as it gets there (within a tick)
					T.near(at_line, kc.shot_top, 0.05, label .. ": at about full height at the line")
				end
				T.ok(first_event(rows, 1, "goal"), label .. ": in")
			end
		end
	end
	T.ge(reached, 25, "set-up: all but the diagonals from near halfway")
end)

T.test("struck at the goal from anywhere in the shot zone it never crosses the goal line above the bar, curled or not", function()
	local cfg = S.config(CLEAN)
	local kc = cfg.kick
	local hl = cfg.pitch.length / 2
	local bar = cfg.pitch.bar_height -- the underside of the crossbar
	local crossings = 0
	for _, gap in ipairs({ 1.5, 3, 6, 10, 15, 20, 25, ZONE - 0.5 }) do
		for _, case in ipairs({ { 1, 0 }, { 2, -gap }, { 8, gap }, { 1, gap / 3 }, { 2, -gap / 2 } }) do
			local dir = case[1]
			for _, stick in ipairs({ 0, trig.turn(dir, 2), trig.turn(dir, -2), trig.turn(dir, 1), trig.turn(dir, -1) }) do
				local label = gap .. " m out at " .. case[2] .. ", facing " .. dir .. ", stick " .. stick
				local sc = stand(gap, case[2], dir, TEN)
				local k, rows = strike(sc, 150, stick)
				T.eq(k.style, "shot", label)
				for i = 1, #rows do
					T.no(rows[i].ev.bar, label .. ": never off the bar")
					if rows[i].x < hl then
						T.le(rows[i].top, kc.shot_top + 0.01, label .. ": never above shot_top in front of the goal")
					end
				end
				local top = top_at(rows, hl)
				if top then
					crossings = crossings + 1
					T.lt(top, bar, label .. ": under the bar as it crosses the goal line")
				end
			end
		end
	end
	T.gt(crossings, 150, "set-up: most of them got to the line")
end)

T.test("a shot not going in is level only until it would be at the back of the net, then falls as any ball does", function()
	local cfg = S.config(overrides(FAR))
	local kc = cfg.kick
	local hl = cfg.pitch.length / 2
	local r = cfg.ball.radius
	local back = hl + cfg.pitch.goal_depth -- where the back of the net is
	local post = cfg.pitch.goal_width / 2 + cfg.pitch.post_radius
	-- wide of the post straight up the pitch, and on diagonals that miss
	local cases = {
		{ 10, post + 3, 1 },
		{ 20, -(post + 3), 1 },
		{ ZONE - 1, post + 3, 1 },
		{ 10, 0, 2 },
		{ 20, 0, 8 },
	}
	for _, case in ipairs(cases) do
		local gap, y, dir = case[1], case[2], case[3]
		local label = gap .. " m out at " .. y .. ", facing " .. dir
		-- (from far out a 10: a 5's takes longer to get there than shot_hold_ticks)
		local sc = stand(gap, y, dir, gap > 25 and FAR or CARRIED)
		local k, rows = strike(sc, 150)
		T.eq(k.style, "shot", label)
		T.no(first_event(rows, 1, "goal", "net", "post"), label .. ": set-up: it misses")
		local last = last_plan_row(rows)
		T.gt(last, kc.shot_climb_ticks, label .. ": it flew level")
		for i = kc.shot_climb_ticks, last do
			T.near(rows[i].top, kc.shot_top, 0.01, label .. ": level, row " .. i)
		end
		-- level as far as the back of the net, and no further
		local step = one_tick(sc.state.cfg) * trig.DIR_X[dir]
		T.near(rows[last].x + r, back, step, label .. ": the front of the ball is about at the back of the net")
		T.lt(rows[last - 1].x + r, back, label .. ": not there a tick sooner")
		T.le(last - kc.shot_climb_ticks, kc.shot_hold_ticks, label .. ": never level for longer than shot_hold_ticks")
		falls_freely(rows, last, cfg, label)
	end
	-- shot_hold_ticks is the most it flies level: turned down, a long shot
	-- falls before the goal line
	local hold = 10
	local sc = stand(25, 0, 1, util.deep_merge(FAR, { kick = { shot_hold_ticks = hold } }))
	local _, rows = strike(sc, 120)
	local last = last_plan_row(rows)
	T.le(last, kc.shot_climb_ticks + hold, "level for shot_hold_ticks at the most")
	T.lt(rows[last].x, hl - 5, "so it starts to fall well before the goal")
	falls_freely(rows, last, cfg, "shot_hold_ticks " .. hold)
	T.lt(top_at(rows, hl - r), kc.shot_top - 0.5, "and arrives lower")
end)

T.test("struck square or back it is the shot at goal from that square, turned: rising all the way to shot_top as far out as the goal line is, then it falls and bounces", function()
	local cfg = S.config(overrides(FAR))
	local kc = cfg.kick
	local hl = cfg.pitch.length / 2
	local r = cfg.ball.radius
	local c = cfg.dribble.carry_distance
	for _, gap in ipairs({ 8, 15, 25 }) do
		-- the shot at goal from the same spot: when its front gets to the line
		local ref = stand(gap + c, 0, 1, FAR) -- (the ball is then where it is below)
		local rk, ref_rows = strike(ref, 120)
		local _, line_row = top_at(ref_rows, hl - r)
		for _, dir in ipairs(NOT_FORWARD) do
			-- (stood with room to fly: away from the touchline it goes toward)
			local y = (trig.DIR_Y[dir] > 0) and -25 or ((trig.DIR_Y[dir] < 0) and 25 or 0)
			local label = gap .. " m out, facing " .. dir
			local sc = stand(gap, y, dir, FAR)
			local k, rows = strike(sc, 150)
			T.eq(k.style, "shot", label)
			local far = hl - k.x - r -- as far as the goal line is from where it was struck
			local peak = 1
			for i = 2, #rows do
				if rows[i].top > rows[peak].top then
					peak = i
				end
			end
			for i = 2, peak do
				T.gt(rows[i].top, rows[i - 1].top, label .. ": rising all the way, row " .. i)
			end
			T.near(rows[peak].top, kc.shot_top, 0.01, label .. ": up to shot_top")
			T.near(rows[peak].d, far, one_tick(cfg), label .. ": as far from his foot as the goal line is")
			if dir == 3 or dir == 7 then
				T.near(k.x, rk.x, 1e-9, "set-up: struck from where the shot at goal was")
				T.le(math.abs(peak - line_row), 1, label .. ": at the moment the shot at goal gets to the line")
			end
			local land = first_event(rows, peak + 1, "bounce", "wall")
			T.ok(land, label .. ": it comes down")
			T.ok(rows[land].ev.bounce, label .. ": on the grass, nothing in the way")
			for i = peak + 1, land - 1 do
				T.lt(rows[i].top, rows[i - 1].top, label .. ": falling, row " .. i)
			end
			falls_freely(rows, peak, cfg, label)
		end
	end
end)

T.test("shot_free_rise 0: struck square, it is up early and level as far out as the goal line is, then falls", function()
	local cfg = S.config(overrides(FAR))
	local kc = cfg.kick
	local hl = cfg.pitch.length / 2
	local sc = stand(20, -25, 3, util.deep_merge(FAR, { kick = { shot_free_rise = 0 } }))
	local k, rows = strike(sc, 120)
	T.eq(k.style, "shot")
	local climb = kc.shot_climb_ticks
	T.near(rows[climb].top, kc.shot_top, 0.01, "up in the shot at goal's climb")
	local last = last_plan_row(rows)
	for i = climb, last do
		T.near(rows[i].top, kc.shot_top, 0.01, "level, row " .. i)
	end
	T.near(rows[last].d, hl - k.x - cfg.ball.radius, one_tick(cfg), "as far as the goal line is")
	falls_freely(rows, last, cfg, "free_rise 0")
end)

T.test("the flight plan ends when the shot goes in, hits a post or a wall, or is touched", function()
	local cfg = S.config(CLEAN)
	local post = cfg.pitch.goal_width / 2 + cfg.pitch.post_radius
	-- in the net
	local sc = stand(12, 0, 1)
	local _, rows = strike(sc, 60)
	local i = first_event(rows, 1, "goal")
	T.ok(i, "in")
	T.ok(rows[i - 1].plan, "on its plan until then")
	T.no(rows[i + 1].plan, "in the net: the plan is over")
	-- a post
	sc = stand(12, post, 1)
	_, rows = strike(sc, 60)
	i = first_event(rows, 1, "post")
	T.ok(i, "off the post")
	T.no(rows[i].ev.bar, "the post, not the bar")
	T.no(rows[i + 1].plan, "off the post: the plan is over")
	falls_freely(rows, i + 1, cfg, "off the post")
	-- a wall: struck square at the side wall from near the touchline
	local wall_y = cfg.pitch.width / 2 + cfg.pitch.margin
	sc = stand(25, wall_y - 8, 3)
	_, rows = strike(sc, 60)
	i = first_event(rows, 1, "wall")
	T.ok(i, "into the wall")
	T.ok(rows[i - 1].plan, "on its plan until then")
	T.no(rows[i + 1].plan, "off the wall: the plan is over")
	-- a touch by anyone: every touch goes through ball.played
	sc = stand(20, 0, 1)
	strike(sc, cfg.kick.shot_climb_ticks + 5)
	T.gt(sc.ball.fly_n, 0, "set-up: on its plan")
	T.eq(sc.ball.vz, 0, "set-up: flying level")
	ball.played(sc.ball, sc.state.players[2].id)
	T.eq(sc.ball.fly_n, 0, "touched: the plan is over")
	T.eq(sc.ball.lift, 0)
	local vz = sc.ball.vz
	sc:wait(1)
	T.near(sc.ball.vz - vz, -cfg.ball.gravity / cfg.sim.hz, 0.03, "and gravity has it")
end)

----------------------------------------------------------------------------
-- Pace and the punt
----------------------------------------------------------------------------

T.test("the same pace every way: the shot leaves at his power kick's speed whichever of the 8 ways he faces", function()
	local dist
	for dir = 1, 8 do
		-- the strike itself, as AI code would call it
		local st = S.world(CLEAN)
		local p = st.players[1]
		p.x, p.y = st.geom.half_length - 20, 0
		p.dir = dir
		p.fx, p.fy = trig.dir_vec(dir)
		st.ball.x, st.ball.y = p.x + 0.5 * p.fx, p.y + 0.5 * p.fy
		local e = kick.strike(st, p, "power")
		T.eq(e.style, "shot", "facing " .. dir)
		local power = struck_at(st.cfg, "power", "shot")
		T.eq(e.speed, power, "facing " .. dir)
		T.near(math.sqrt(st.ball.vx ^ 2 + st.ball.vy ^ 2), power, 1e-9, "facing " .. dir .. ": all of it along the grass")
		-- and the way it carries: the same along the grass every way
		local y = (trig.DIR_Y[dir] > 0) and -25 or ((trig.DIR_Y[dir] < 0) and 25 or 0)
		local sc = stand(20, y, dir)
		local _, rows = strike(sc, 25)
		dist = dist or rows[25].d
		T.near(rows[25].d, dist, 0.05, "facing " .. dir .. ": as far in the same time")
	end
end)

T.test("the punt keeps its lift: it climbs higher and carries further than its loft alone would", function()
	local cfg = S.config(CLEAN)
	local kc = cfg.kick
	T.gt(kc.punt_lift, 0, "set-up: the punt has lift")
	-- struck with lift; a shot and a pass are not
	local st = S.world(CLEAN)
	local p = st.players[1]
	p.x, p.y = st.geom.half_length - ZONE - 20, 0
	st.ball.x, st.ball.y = p.x + 0.5, p.y
	local e = kick.strike(st, p, "power")
	T.eq(e.style, "punt")
	T.near(st.ball.lift, kc.punt_lift * cfg.ball.gravity, 1e-9)
	T.eq(st.ball.fly_n, 0, "a punt has no flight plan")
	st = S.world(CLEAN)
	p = st.players[1]
	p.x = 20
	st.ball.x, st.ball.y = p.x + 0.5, p.y
	T.eq(kick.strike(st, p, "power").style, "shot")
	T.eq(st.ball.lift, 0, "a shot has no lift")
	st = S.world(CLEAN)
	p = st.players[1]
	st.ball.x, st.ball.y = p.x + 0.5, p.y
	T.eq(kick.strike(st, p, "pass").style, "pass")
	T.eq(st.ball.lift, 0, "a pass has no lift")
	-- the flight, with and without it
	local function punt(over)
		local sc = stand(ZONE + 20, 0, 1, over)
		local k, rows = strike(sc, 150)
		T.eq(k.style, "punt")
		local apex = 0
		for i = 1, #rows do
			apex = math.max(apex, rows[i].top)
		end
		local land = first_event(rows, 1, "bounce")
		T.ok(land, "it lands")
		return apex, rows[land].d
	end
	local apex, carry = punt()
	local plain_apex, plain_carry = punt({ kick = { punt_lift = 0 } })
	T.gt(apex, plain_apex + 0.5, "higher than its loft alone")
	T.gt(carry, plain_carry + 5, "and further")
	-- the lift fades in the air and is gone at the first bounce
	local sc = stand(ZONE + 20, 0, 1)
	sc:power()
	local lift = sc.ball.lift
	sc:wait(20)
	T.gt(sc.ball.lift, 0, "still carried")
	T.lt(sc.ball.lift, lift, "but fading")
	sc:wait_for("bounce", 200)
	T.eq(sc.ball.lift, 0, "gone once it has landed")
end)

T.test("a shot and a finish leave exactly the way he faces: the kick's random stray never applies to them", function()
	-- (AGENTS.md section 2: no roll may aim or spoil a shot. The stray,
	-- kick.error_base and error_control, is left at its shipped values here,
	-- and the keeper stood aside.)
	local rng = require("match.sim.rng")
	local kc = S.config().kick
	T.gt(kc.error_base + kc.error_control, 0, "set-up: the shipped kick does stray")
	-- (kick.bar_chance 0: the roll for in off the bar, plan 99, is a draw of
	-- its own for a shooter of 6 or better, and only changes the height)
	local STRAY = { keeper = { active = 0 }, kick = { bar_chance = 0 } }
	local STRAIGHT = { keeper = { active = 0 }, kick = { error_base = 0, error_control = 0, bar_chance = 0 } }
	-- Player 1 `gap` metres from the goal line he attacks, facing dir, with
	-- rated `rating` for everything (passing is what scales the stray, shooting
	-- how hard he strikes it) and the ball where a standing player keeps it;
	-- tap (true: "finish" close in, which waits out the chip's window, else the
	-- pass) or hold, on this seed. Returns the "kick" event, the ball and the
	-- PRNG state just before the strike.
	local function strike(over, seed, gap, y, dir, rating, tap)
		local sc = Scenario.new({ overrides = over, seed = seed })
		local st = sc.state
		local x = st.geom.half_length - gap
		local c = st.cfg.dribble.carry_distance
		sc:place_player(x, y, dir)
		sc:place_ball(x + c * trig.DIR_X[dir], y + c * trig.DIR_Y[dir])
		for name in pairs(st.cfg.attrs.default) do
			sc.player.attrs[name] = rating
		end
		local before = { s1 = st.rng.s1, s2 = st.rng.s2 }
		if tap == "finish" then
			sc:finish()
		elseif tap then
			sc:pass()
		else
			sc:power()
		end
		local k = sc:find("kick")
		T.ok(k, "struck")
		T.eq(k.tick, st.tick, "just now: the ball has flown one tick")
		return k, sc.ball, before, st.rng
	end
	local cases = {}
	for dir = 1, 8 do
		cases[#cases + 1] = { gap = 12, y = 0, dir = dir, tap = false, style = "shot" }
	end
	for _, dir in ipairs(FORWARD) do
		cases[#cases + 1] = { gap = 5, y = 1, dir = dir, tap = "finish", style = "finish" }
	end
	for _, rating in ipairs({ 0, 0.5, 1 }) do
		for seed = 1, 40 do
			for _, cs in ipairs(cases) do
				local what = cs.style .. " dir " .. cs.dir .. " rating " .. rating .. " seed " .. seed
				local k, b, before, after = strike(STRAY, seed, cs.gap, cs.y, cs.dir, rating, cs.tap)
				T.eq(k.style, cs.style, what)
				if trig.DIR_Y[cs.dir] == 0 then
					T.eq(b.vy, 0, what .. ": not a hair sideways")
				elseif trig.DIR_X[cs.dir] == 0 then
					T.eq(b.vx, 0, what .. ": not a hair sideways")
				end
				T.near(b.vx * trig.DIR_Y[cs.dir] - b.vy * trig.DIR_X[cs.dir], 0, 1e-12, what .. ": exactly along his facing")
				T.gt(b.vx * trig.DIR_X[cs.dir] + b.vy * trig.DIR_Y[cs.dir], 0, what .. ": and forward along it")
				T.eq(k.dir, cs.dir, what)
				local k0, b0 = strike(STRAIGHT, seed, cs.gap, cs.y, cs.dir, rating, cs.tap)
				T.eq(k0.style, cs.style, what)
				for _, f in ipairs({ "x", "y", "z", "vx", "vy", "vz", "spin" }) do
					T.eq(b[f], b0[f], what .. ": the same as with no stray at all (" .. f .. ")")
				end
				-- the stray's one draw is still made (and thrown away), so every
				-- later draw in a replay is what it was
				rng.tri(before)
				T.eq(after.s1, before.s1, what .. ": one tri drawn")
				T.eq(after.s2, before.s2, what .. ": one tri drawn")
			end
		end
	end
	-- A pass still strays as before, more for a poor player.
	local poor, good, moved = 0, 0, 0
	for seed = 1, 40 do
		local k, b, before = strike(STRAY, seed, 40, 0, 1, 0, true)
		T.eq(k.style, "pass")
		local want = (kc.error_base + kc.error_control) * rng.tri(before)
		T.near(b.vy / b.vx, want, 1e-9, "pass seed " .. seed .. ": the stray it always had")
		poor = math.max(poor, math.abs(b.vy / b.vx))
		local _, bg = strike(STRAY, seed, 40, 0, 1, 1, true)
		good = math.max(good, math.abs(bg.vy / bg.vx))
		if b.vy ~= 0 then
			moved = moved + 1
		end
	end
	T.gt(moved, 30, "passes do stray")
	T.le(poor, kc.error_base + kc.error_control + 1e-12)
	T.le(good, kc.error_base + 1e-12)
	T.gt(poor, good, "a poor player's pass strays more")
end)

T.test("a second tap in the wait is the chip: struck on that press, exactly the way he faces, with no stray and no curl", function()
	-- (plan 67. A chip is a shot: nothing aims or spoils it. With no keeper
	-- playing there is no roll either: the PRNG is not asked at all)
	local wait = chip.window(S.config())
	for _, rating in ipairs({ 0, 1 }) do
		for _, dir in ipairs(FORWARD) do
			for _, n in ipairs({ 1, wait }) do
				local label = "facing " .. dir .. ", rating " .. rating .. ", second press " .. n .. " ticks on"
				local sc = Scenario.new({ overrides = { keeper = { active = 0 } }, seed = 11 }) -- the stray as shipped
				local st = sc.state
				local c = st.cfg.dribble.carry_distance
				local x, y = st.geom.half_length - 8, -8 * trig.DIR_Y[dir]
				sc:place_player(x, y, dir)
				sc:place_ball(x + c * trig.DIR_X[dir], y + c * trig.DIR_Y[dir])
				for name in pairs(st.cfg.attrs.default) do
					sc.player.attrs[name] = rating
				end
				local before = util.hash(st.rng)
				sc:pass()
				sc:stick(trig.turn(dir, 2)) -- the stick is thrown over in the wait: it must not turn him
				sc:wait(n - 1)
				T.eq(sc:count("kick"), 0, label .. ": nothing struck yet")
				sc:hold_kick(1)
				local k = sc:find("kick")
				T.ok(k, label .. ": struck on the press")
				T.eq(k.tick, 2 + n, label)
				T.eq(k.style, "chip", label)
				T.eq(k.dir, dir, label .. ": the way he faced at the first press")
				sc:wait(12)
				local b = sc.ball
				T.eq(b.spin, 0, label .. ": no curl, whatever the stick does")
				T.near((b.x - k.x) * trig.DIR_Y[dir] - (b.y - k.y) * trig.DIR_X[dir], 0, 1e-9, label .. ": on the line he faced")
				T.gt((b.x - k.x) * trig.DIR_X[dir] + (b.y - k.y) * trig.DIR_Y[dir], 1, label .. ": and forward along it")
				T.eq(util.hash(st.rng), before, label .. ": nothing drawn")
				sc:release(20)
				T.eq(sc:count("kick"), 1, label .. ": the second press is spent")
			end
		end
	end
end)

----------------------------------------------------------------------------
-- HOW FAR A SHOT CARRIES (plan 72; the owner, 29 Nov 2026: "long range shots
-- for players with lower shooting ability should just bounce and stop before
-- goal naturally")
----------------------------------------------------------------------------

local function rated(n)
	return { attrs = { default = { shooting = (n - 1) / 9 } }, walls = { active = 0 } }
end

T.test("how far a shot carries is his shooting: a 10 has kick.shot_carry, a lower rating a share of it, and no key is no limit", function()
	local cfg = S.config()
	local kc = cfg.kick
	local function carry(n)
		return kick.shot_carry(cfg, { role = "outfield", attrs = { shooting = (n - 1) / 9 } })
	end
	T.near(carry(10), kc.shot_carry, 1e-9)
	T.near(carry(5), kc.shot_carry * kc.shot_carry_5, 1e-9)
	T.near(carry(1), kc.shot_carry * kc.shot_carry_1, 1e-9)
	for n = 2, 10 do
		T.gt(carry(n), carry(n - 1), "a " .. n .. " carries further than a " .. (n - 1))
	end
	cfg.kick.shot_carry = nil
	T.eq(kick.shot_carry(cfg, { role = "outfield", attrs = {} }), nil, "a session saved before plan 72")
end)

T.test("a shot is up only as far as it carries, then falls, bounces and rolls out: the same from anywhere and every way he faces", function()
	for _, n in ipairs({ 1, 5 }) do
		local dist
		for dir = 1, 8 do
			for _, gap in ipairs({ 35, 44 }) do
				-- (stood with room to fly, wide of the goal)
				local y = (trig.DIR_Y[dir] > 0) and -25 or 25
				local label = "a " .. n .. " from " .. gap .. " m, facing " .. dir
				local sc = stand(gap, y, dir, rated(n))
				local carry = kick.shot_carry(sc.state.cfg, sc.player)
				local k, rows = strike(sc, 60)
				T.eq(k.style, "shot", label)
				local last = last_plan_row(rows)
				T.near(rows[last].d, carry, one_tick(sc.state.cfg) * 1.5, label .. ": up as far as it carries")
				dist = dist or rows[last].d
				T.near(rows[last].d, dist, 0.05, label .. ": as far as any other way")
				falls_freely(rows, last, sc.state.cfg, label)
			end
		end
	end
end)

T.test("from halfway a poor shooter's shot bounces and stops before the goal, and the better he is the further it goes", function()
	local was = 0
	for n = 1, 10 do
		local sc = stand(ZONE - 0.5, 12, 1, rated(n)) -- (wide of the goal: the whole run is seen)
		local k, rows = strike(sc, 100)
		local line = top_at(rows, sc.state.geom.half_length)
		local land = first_event(rows, 2, "bounce")
		local far = 0
		for i = 1, #rows do
			far = math.max(far, rows[i].d)
		end
		if not line then -- (past the line the end wall is in its way)
			T.gt(far, was, "a " .. n .. " sends it further than a " .. (n - 1))
			was = far
		end
		if n <= 3 then
			T.ok(land, "a " .. n .. ": it bounces")
			sc:wait(600)
			T.lt(sc.ball.x, sc.state.geom.half_length, "a " .. n .. ": it never gets to the goal line")
		elseif n == 10 then
			T.ok(line, "a 10: it gets there")
			T.near(line, sc.state.cfg.kick.shot_top, 0.01, "a 10: at full height")
		end
	end
end)

----------------------------------------------------------------------------
-- The punt never gets to the goal line (plan 71)
----------------------------------------------------------------------------

T.test("a punt stops kick.punt_short short of the goal line he attacks, from anywhere in his own half, curled or not", function()
	local softer = 0
	for _, n in ipairs({ 1, 5, 10 }) do
		for _, gap in ipairs({ ZONE + 0.5, ZONE + 4, ZONE + 15, 2 * ZONE - 2 }) do
			for _, dir in ipairs(FORWARD) do
				for _, stick in ipairs({ 0, trig.turn(dir, 2), trig.turn(dir, -2) }) do
					local label = "a " .. n .. " from " .. gap .. " m, facing " .. dir .. ", stick " .. stick
					local sc = stand(gap, 0, dir, util.deep_merge(rated(n), { sandbox = { dead_reset_ticks = 100000 } }))
					local k = strike(sc, 1, stick)
					T.eq(k.style, "punt", label)
					sc:stick(0)
					if stick ~= 0 then
						sc:stick(stick):wait(10):stick(0)
					end
					local most = -1e9
					for _ = 1, 400 do
						sc:wait(1)
						most = math.max(most, sc.ball.x)
					end
					T.le(most, sc.state.geom.half_length - sc.state.cfg.kick.punt_short + 0.05, label)
					if dir == 1 and stick == 0 and most > sc.state.geom.half_length - sc.state.cfg.kick.punt_short - 1 then
						softer = softer + 1
					end
				end
			end
		end
	end
	T.gt(softer, 0, "set-up: some were struck softer, to stop just short")
end)
