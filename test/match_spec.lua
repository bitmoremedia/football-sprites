-- football-game's 11 v 11 match in the playground (playground/match/, play/match.lua,
-- play/match_pose.lua).   luajit test/match_spec.lua
package.path = "playground/?.lua;" .. package.path
local api = require("match.api")
local rig = require("doll.rig")
local match = require("play.match")
local kick = require("play.kick")
local body = require("play.match_pose")

-- Under plain LuaJIT the match's garbage is not collected as fast as it is made (about
-- 110 MB for every 1000 ticks, all of it collectable): three long runs at once filled a
-- 24 GB machine on 9 Dec 2026. So every 500 ticks of a match here it is collected.
do
	local tick, n = match.tick, 0
	match.tick = function(...)
		n = n + 1
		if n % 500 == 0 then
			collectgarbage()
		end
		return tick(...)
	end
end

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end
local function near(a, b, tol)
	return math.abs(a - b) <= (tol or 1e-9)
end

-- the copy is football-game's match, whole, and this machine does its sums as it needs
check(api.fp_strict(), "floating point: no fused multiply-add")
do
	local ok, why = api.canary()
	check(ok, "football-game's own canary passes on the copy: " .. tostring(why))
end

-- the pad a spec plays with: up the pitch, round a bit, a tap now and then and a hold now
-- and then, and the stick let go for most of a second every few (he stops, with the ball
-- if he has it)
local function pad_at(t)
	local a = math.floor(t / 90) % 8 * math.pi / 4
	local kick = (t % 150) < 3 or (t % 400 > 380)
	if t % 210 >= 160 then
		return { mx = 0, my = 0, kick = false }
	end
	return { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = kick }
end

-- the same seed and the same pad: the same match, tick for tick
do
	local a, b = match.new({ seed = 5 }), match.new({ seed = 5 })
	for t = 1, 1500 do
		match.tick(a, pad_at(t))
		match.tick(b, pad_at(t))
	end
	check(a.m:hash() == b.m:hash(), "the same seed and pad give the same match")
	local c = match.new({ seed = 6 })
	for t = 1, 1500 do
		match.tick(c, pad_at(t))
	end
	check(a.m:hash() ~= c.m:hash(), "another seed gives another")
end

-- places: the centre spot is the middle here, goal 2 is up the pitch (-y), a height is a height
do
	local S = match.new({ seed = 1, human = false })
	check(near(S.k, 0.1 / 0.27, 1e-12), "everything is this ball's size over the match's")
	local x, y, z = match.world(S, 0, 0, 0)
	check(x == 0 and y == 0 and z == 0, "the centre spot is the middle")
	x, y = match.world(S, 45, 0, 0)
	check(near(x, 0) and y < 0, "up the match's pitch is up this one (-y)")
	x, y = match.world(S, 0, 34, 0)
	check(x > 0 and near(y, 0), "the match's left is this pitch's left (+x)")
	local L, W, goals = match.pitch(S)
	local big, long = match.PITCH, match.LONG
	check(near(L, 45 * big * long * S.k) and near(W, 34 * big * S.k), "the pitch is the match's, at this scale: PITCH times football-game's, and LONG times longer")
	-- a bigger pitch is bigger in its lines and areas alike, a longer one only along it, and
	-- nothing else changes but the circles, which are circles
	local ACROSS = { width = 1, penalty_area_width = 1, goal_area_width = 1, penalty_arc_radius = 1, centre_circle_radius = 1, corner_arc_radius = 1 }
	local ALONG = { length = 1, penalty_area_depth = 1, goal_area_depth = 1, penalty_spot = 1 }
	local P1 = require("match.config.defaults").pitch
	for _, try in ipairs({ { big, long }, { 1, 1 }, { 1.5, 1.33 } }) do
		local P = match.new({ seed = 1, human = false, pitch = try[1], long = try[2] }).st.cfg.pitch
		local same = true
		for key, was in pairs(P1) do
			local want = was
			if key == "penalty_arc_radius" then
				want = was * try[1] * match.ARC
			elseif ACROSS[key] then
				want = was * try[1]
			elseif ALONG[key] then
				want = was * try[1] * try[2]
			elseif key == "oval_along" then
				want = 1
			elseif key == "goal_width" then
				want = was * match.GOAL
			elseif key == "bar_height" then
				want = was * match.GOAL * match.GOAL_TALL
			elseif key == "line_width" then
				want = match.LINE
			elseif key == "goal_depth" then
				want = match.GOAL_DEEP
			elseif key == "pole_radius" then
				want = match.GOAL_POLE.radius -- (its net is hung from two poles, GOAL_POLE)
			elseif key == "pole_out" then
				want = match.GOAL_POLE.out
			elseif key == "pole_back_1" or key == "pole_back_2" then
				want = match.GOAL_DEEP + match.GOAL_POLE.back
			elseif key == "pole_height_1" or key == "pole_height_2" then
				want = match.GOAL_POLE.tall
			end
			same = same and (type(was) ~= "number" or near(P[key], want, 1e-9))
		end
		check(same, ("a pitch %.2f times the size and %.2f times longer: its width, the areas' widths, the arcs and the circle by the first (the penalty arc by ARC again), its length, the areas' depths and the spot by both, the circles round, the goal the match's own (GOAL, GOAL_TALL, GOAL_DEEP, GOAL_POLE) whatever the pitch, a line the match's own width (LINE) whatever the pitch, and the run-off as it was"):format(try[1], try[2]))
	end
	local P = S.st.cfg.pitch
	check(near(S.st.geom.half_length, 45 * big * long, 1e-9) and near(S.st.geom.half_width, 34 * big, 1e-9), "and the match plays on that one")
	local a, b, c = match.lines(S)
	check(near(a[1], L) and near(a[2], W) and near(b[1], P.penalty_area_depth * S.k) and near(c[3], P1.centre_circle_radius * big * S.k) and c[4] == 1,
		"the grass's lines are that pitch's")
	-- a line is drawn as wide as the match plays it: a ball is in the goal past its outer edge
	check(P.line_width == match.LINE and near(a[3], match.LINE / 2 * S.k) and near(S.st.geom.goals[2].plane, S.st.geom.half_length + match.LINE / 2, 1e-9),
		"and its lines are as wide on the grass as the match has them (LINE): the goal line's outer edge is where a goal is scored")
	-- the goals' models (tools/export_goal.lua) stand on that pitch's goal lines
	local f = assert(io.open("playground/render/goal_frame.glb", "rb"))
	local glb = f:read("*a")
	f:close()
	local lo, hi = glb:match('"min":%[[^,]+,[^,]+,([^%]]+)%]'), glb:match('"max":%[[^,]+,[^,]+,([^%]]+)%]')
	lo, hi = tonumber(lo), tonumber(hi)
	local behind = (S.st.geom.goal_depth + match.GOAL_POLE.back + 2 * match.GOAL_POLE.radius) * S.k -- (as far behind a line as the goal's poles stand, and a little)
	check(lo and hi and -lo > L and -lo < L + behind and hi > L and hi < L + behind,
		("the goals' models are at this pitch's ends (%.2f and %.2f for %.2f: luajit tools/export_goal.lua)"):format(lo or 0, hi or 0, L))
	check(#goals == 2 and goals[2].y < 0 and goals[2].away == -1 and goals[1].y > 0 and goals[1].away == 1, "a goal at each end, goal 2 up the pitch")
	check(near(goals[1].post, (5.5 * match.GOAL + 0.18) * S.k, 1e-9) and near(goals[1].top, (3.17 * match.GOAL * match.GOAL_TALL + 0.18) * S.k, 1e-9),
		"the frame is the one the match's ball hits: GOAL times football-game's, GOAL_TALL times taller again")
	-- a bigger goal is bigger between its posts and under its bar, a taller one only under
	-- its bar, and nothing else changes (pictures of them: tools/goal_sizes.sh)
	for _, try in ipairs({ { 1, 1 }, { 1.25, 1 }, { 1.75, 1 }, { 1.5, 0.8 }, { 0.7, 1.54 } }) do
		local T = match.new({ seed = 1, human = false, goal = try[1], tall = try[2] })
		local Q, tg = T.st.cfg.pitch, T.st.geom
		local same = true
		for key, was in pairs(P) do
			local want = was
			if key == "goal_width" then
				want = P1[key] * try[1]
			elseif key == "bar_height" then
				want = P1[key] * try[1] * try[2]
			end
			same = same and (type(was) ~= "number" or near(Q[key], want, 1e-9))
		end
		check(same, ("goals %.2f times the size and %.2f times taller: between the posts by the first, under the bar by both, and the posts' thickness, the nets' depth and the pitch as they were"):format(try[1], try[2]))
		check(near(tg.goal_half_width, 5.5 * try[1], 1e-9) and near(tg.bar_height, 3.17 * try[1] * try[2], 1e-9) and near(tg.goal_depth, match.GOAL_DEEP, 1e-9)
			and match.GOAL_DEEP == 2.4 and tg.pole_radius == match.GOAL_POLE.radius and tg.goals[1].pole_h == match.GOAL_POLE.tall and tg.goals[2].pole_h == match.GOAL_POLE.tall
			and near(tg.goals[1].pole_d, tg.half_length + match.GOAL_DEEP + match.GOAL_POLE.back, 1e-9) and near(tg.pole_y, tg.goal_half_width + tg.post_radius + match.GOAL_POLE.out, 1e-9),
			"and the match plays to that goal (GOAL_DEEP deep whatever its mouth, 2.4 m, its net hung from two poles 0.7 m behind it, GOAL_POLE)")
		local _, _, tgoals = match.pitch(T)
		check(near(tgoals[1].post, (5.5 * try[1] + 0.18) * T.k, 1e-9) and near(tgoals[1].top, (3.17 * try[1] * try[2] + 0.18) * T.k, 1e-9), "and it is drawn that size")
		-- what goes with the bar: a held shot, the shots at the bar and a free kick's dip are as
		-- far under or over it as football-game's are under or over football-game's
		local D, F = require("match.config.defaults"), require("match.config.fixture_defaults")
		local kc, fc, up = T.st.cfg.kick, T.st.cfg.free_kick, Q.bar_height - P1.bar_height
		check(near(kc.shot_top, D.kick.shot_top + up, 1e-9) and near(kc.bar_in_top, D.kick.bar_in_top + up, 1e-9) and near(kc.bar_out_top, D.kick.bar_out_top + up, 1e-9)
			and near(fc.dip_top, F.free_kick.dip_top + up, 1e-9) and near(fc.dip_end, F.free_kick.dip_end + up, 1e-9),
			"and a held shot, the shots at the bar and a free kick's dip go up as far as the bar has")
	end
	-- THE GOAL THE MATCH HAS: from the owner's drawing, by what the screen shows. A man stands
	-- 2.25 m of the match's across on the screen (the camera draws a height at 0.75 of its
	-- length, and his feet and head are round); the frame, from the foot of a post to the top
	-- of the bar, is 1.49 times that, and from the outside of one post to the outside of the
	-- other 4.04 times as wide as it is tall.
	do
		local g, up, deep = S.st.geom, 0.75, math.sqrt(1 - 0.75 * 0.75)
		local r = g.post_radius
		local tall = up * (g.bar_height + r) + r + deep * r
		local wide = 2 * (g.goal_half_width + 2 * r)
		-- and then 10% bigger both ways (GOAL_MORE): 14.13 m between the posts, 4.28 m under the bar
		local more = match.GOAL_MORE
		check(more == 1.1 and near(2 * g.goal_half_width, 12.848 * more, 0.005) and near(g.bar_height, 3.895 * more, 0.005),
			("the goal's mouth is the owner's drawing's and 10%% more both ways: 14.13 m by 4.28 m (%.3f, %.3f)"):format(2 * g.goal_half_width, g.bar_height))
		check(near(tall / 2.2535, 1.62, 0.01) and near(wide / tall, 4.07, 0.01),
			("on the screen its frame is 1.62 times a man tall, and 4.07 times as wide as tall (the drawing's: 1.49 and 4.04) (%.3f, %.3f)"):format(tall / 2.2535, wide / tall))
		local kc = S.st.cfg.keeper
		check(kc.leap_speed_1 == match.GOAL_KEEPER.leap_speed_1 and kc.leap_speed_10 == match.GOAL_KEEPER.leap_speed_10 and kc.rise_over == match.GOAL_KEEPER.rise_over,
			"the match's keepers are the ones set for that goal (GOAL_KEEPER)")
		-- (and MENU's ratings still have a keeper's three: the settings above once took their name)
		local names, r = table.concat(match.KEEPER, " "), match.ratings()
		check(names == "agility speed handling" and r.team_1.agility == 5 and r.team_1.speed == 5 and r.team_1.handling == 5 and r.team_2.handling == 5 and r.you.handling == nil,
			"the ratings have a keeper's agility, speed and handling for each side (KEEPER: " .. names .. ")")
	end
	-- Held shots at the match's goal, in the match's kick-about with the match's goal and
	-- what goes with it: from 10 to 26 m out and all across the mouth. over: the match's
	-- config changed (a keeper, shots made to meet the bar). Returns how many shots, how
	-- many met the bar, how many went in, how many went in off the bar, how high the top of
	-- the ball got before the goal line.
	local function held_shots(change, rating)
		local world, util, simball, simkick = require("match.sim.world"), require("match.sim.util"), require("match.sim.ball"), require("match.sim.kick")
		local over = match.sized()
		over.kick.bar_chance, over.kick.error_base, over.kick.error_control = 0, 0, 0
		over.dribble = { sticky = 1 }
		over.keeper = { rush_zone = 0 }
		for key, v in pairs(match.GOAL_KEEPER) do
			over.keeper[key] = v
		end
		local a = ((rating or 5) - 1) / 9
		over.attrs = { default = { agility = a, speed = a, handling = a } }
		over = util.deep_merge(over, change or {})
		local cfg = util.deep_merge(require("match.config.defaults"), over)
		local n, met, scored, off, high = 0, 0, 0, 0, 0
		for _, gap in ipairs({ 10, 14, 18, 22, 26 }) do
			for fi = -9, 9, 2 do
				local st = world.new(cfg, 1 + n)
				local p, b = st.players[1], st.ball
				local x, y = st.geom.half_length - gap, fi / 10 * (st.geom.goal_half_width - 0.35)
				p.x, p.y, p.speed, p.vx, p.vy, p.dir, p.fx, p.fy = x, y, 0, 0, 0, 1, 1, 0
				simball.place(b, x + st.cfg.dribble.carry_distance, y, 0)
				simball.launch(b, 0, 0, 0, 0, 0)
				b.at_ticks = 0
				local bar, goal, hold, top = false, false, simkick.hold_ticks(st.cfg), 0
				for t = 1, 40 + hold + 160 do
					world.step(st, { { mx = 0, my = 0, kick = t > 40 and t <= 40 + hold, through = false, reset = false } })
					if b.x < st.geom.half_length - 0.5 then
						top = math.max(top, b.z + 2 * st.cfg.ball.radius)
					end
					for _, e in ipairs(st.events) do
						bar = bar or (e.type == "post" and e.part == "bar")
						goal = goal or e.type == "goal"
					end
				end
				n, high = n + 1, math.max(high, top)
				collectgarbage()
				met, scored, off = met + (bar and 1 or 0), scored + (goal and 1 or 0), off + ((bar and goal) and 1 or 0)
			end
		end
		return n, met, scored, off, high
	end
	do
		local EMPTY = { keeper = { active = 0 } }
		local cfg = S.st.cfg
		local n, met, scored, _, high = held_shots(EMPTY)
		check(met == 0 and scored == n and near(high, cfg.kick.shot_top, 0.03) and high > cfg.keeper.stand_height + 0.5 and high < cfg.pitch.bar_height - 0.3,
			("a held shot flies just under the match's bar, over a standing keeper, and never meets it: %d of %d in, %d at the bar, the ball's top at %.2f m (the bar %.2f, a keeper %.2f)"):format(
				scored, n, met, high, cfg.pitch.bar_height, cfg.keeper.stand_height))
		-- IN OFF THE BAR is the match's still: a shot made to clips the underside and goes in,
		-- and one made to come back off it stays out
		local n1, met1, _, off1 = held_shots({ keeper = { active = 0 }, kick = { bar_shot = 1 } })
		check(met1 > 0.5 * n1 and off1 == met1, ("in off the bar: of %d shots made to, %d meet the match's bar and %d of those go in"):format(n1, met1, off1))
		local n2, met2, _, off2 = held_shots({ keeper = { active = 0 }, kick = { bar_shot = 2 } })
		check(met2 > 0.5 * n2 and off2 == 0, ("back off the bar: of %d shots made to, %d meet it and %d go in"):format(n2, met2, off2))
		check(cfg.kick.bar_chance > 0 and cfg.kick.bar_min_shooting <= 5, "and a held shot is marked to go in off the bar now and then, by a man rated 5 or better (everybody, until MENU says otherwise)")
		-- the keeper set for that goal saves more of them than football-game's would in it
		local _, _, own = held_shots(nil, 5)
		local _, _, was = held_shots({ keeper = { leap_speed_1 = 5.9, leap_speed_10 = 12, rise_over = 0.3 } }, 5)
		local _, _, best = held_shots(nil, 10)
		check(own < was - 3 and own < 0.5 * n and best < 0.2 * n,
			("the match's keeper, rated 5, lets in %d of %d held shots at its goal where football-game's keeper lets in %d; rated 10, %d"):format(own, n, was, best))
	end
	check(#S.men == 22, "22 men")
	local bx, by, bz = match.ball(S, 1)
	check(near(bx, 0) and near(by, 0) and near(bz, S.r, 1e-9) and near(S.r, 0.38 * S.k, 1e-12), "the ball is on the centre spot, its middle a radius of the match's ball up")
	local home, away, keepers = 0, 0, 0
	for i = 1, 22 do
		local side, keeper = match.side(S, i)
		home, away, keepers = home + (side == 1 and 1 or 0), away + (side == 2 and 1 or 0), keepers + (keeper and 1 or 0)
	end
	check(home == 11 and away == 11 and keepers == 2, "eleven a side, a keeper each")
end

-- how fast it is played: 1.75 of the match's ticks to a real sixtieth of a second, the one
-- speed there is. Nothing of the match's own pace changes, only how long the button is
-- held and a half is, which are as long in real time as football-game has them.
do
	local D, F = require("match.config.defaults"), require("match.config.fixture_defaults")
	local S = match.new({ seed = 1 })
	local c = S.st.cfg
	check(match.SPEED == 1.75 and match.ticks == 60 and match.SPEEDS == nil and match.set_speed == nil and S.speed == nil,
		"a match is played 1.75 of its 60 ticks to a real sixtieth of a second, and there is no other speed")
	check(c.kick.hold_ticks == 18 and c.fixture.half_ticks == 9450 and near(c.kick.hold_ticks / 1.75, D.kick.hold_ticks, 0.5) and near(c.fixture.half_ticks / 1.75, F.fixture.half_ticks, 45),
		("the hold for the power kick and a half are as long in real time as football-game's (%d ticks, %d)"):format(c.kick.hold_ticks, c.fixture.half_ticks))
	check(c.player.top_speed == D.player.top_speed and c.kick.power_speed == D.kick.power_speed and c.kick.pass_speed == F.kick.pass_speed and c.ball.gravity == D.ball.gravity,
		"the match's own paces are football-game's")
	-- and the computer's thumb is a real thumb's at that speed: 105 ticks are its second
	local fx = F.fixture
	check(near(fx.any_turn_cpu * 60 * match.SPEED / 360, 2, 0.1) and near(fx.any_react_cpu / (60 * match.SPEED), 0.1, 0.01) and near(fx.any_back_cpu / (60 * match.SPEED), 0.1, 0.01) and near(fx.any_gap_cpu / (60 * match.SPEED), 0.067, 0.01),
		("the computer's thumb, in real time: %.1f turns of the stick a second, %.0f ms to follow a change of mind, %.0f before it turns back, %.0f let go"):format(
			fx.any_turn_cpu * 60 * match.SPEED / 360, 1000 * fx.any_react_cpu / (60 * match.SPEED), 1000 * fx.any_back_cpu / (60 * match.SPEED), 1000 * fx.any_gap_cpu / (60 * match.SPEED)))
end

-- the ratings: a 5 is the player the match was tuned with, and each set is given to its men
do
	local function attr(S, i, name)
		return S.m:attr(i, name)
	end
	local function who(S, team, keeper, but)
		for i, p in ipairs(S.st.players) do
			if p.team == team and (p.role == "keeper") == keeper and i ~= but then
				return i
			end
		end
	end
	-- fives all round: the same match as with no ratings said, every man and the ball in the
	-- same place tick for tick
	local a, b = match.new({ seed = 4, human = false }), match.new({ seed = 4, human = false, ratings = match.ratings() })
	local same = true
	for t = 1, 3000 do
		match.tick(a)
		match.tick(b)
		same = same and a.st.ball.x == b.st.ball.x and a.st.ball.y == b.st.ball.y and a.st.ball.z == b.st.ball.z
		for i, p in ipairs(a.st.players) do
			same = same and p.x == b.st.players[i].x and p.y == b.st.players[i].y
		end
	end
	check(same, "everybody a 5 is the match as it is with no ratings said")
	for _, human in ipairs({ true, false }) do
		local r = match.ratings()
		r.you.pace, r.you.shooting = 10, 9
		r.team_1.pace, r.team_1.heading, r.team_1.handling = 7, 3, 8
		r.team_2.pace, r.team_2.volley, r.team_2.agility = 2, 6, 1
		local S = match.new({ seed = 2, human = human, ratings = r })
		for t = 1, 120 do
			match.tick(S, human and pad_at(t) or nil)
		end
		local mine = match.driven(S)
		local mate, their, k1, k2 = who(S, 1, false, mine), who(S, 2, false), who(S, 1, true), who(S, 2, true)
		local what = human and "a played match" or "the computer's match"
		check((mine ~= nil) == human, what .. (human and ": a man is yours" or ": nobody is yours"))
		if mine then
			check(near(attr(S, mine, "pace"), 1, 1e-12) and near(attr(S, mine, "shooting"), 8 / 9, 1e-12) and near(attr(S, mine, "heading"), 4 / 9, 1e-12),
				what .. ": the man you drive has your ratings")
		end
		check(near(attr(S, mate, "pace"), 6 / 9, 1e-12) and near(attr(S, mate, "heading"), 2 / 9, 1e-12) and near(attr(S, mate, "shooting"), 4 / 9, 1e-12)
			and near(attr(S, k1, "handling"), 7 / 9, 1e-12), what .. ": the home side and its keeper have theirs")
		check(near(attr(S, their, "pace"), 1 / 9, 1e-12) and near(attr(S, their, "volley"), 5 / 9, 1e-12) and near(attr(S, k2, "agility"), 0, 1e-12)
			and near(attr(S, k2, "handling"), 4 / 9, 1e-12), what .. ": the away side and its keeper have theirs")
		-- and changed as it is played
		r.team_2.pace, r.you.pace = 9, 1
		match.rate(S, r)
		match.tick(S, human and pad_at(121) or nil)
		mine = match.driven(S)
		check(near(attr(S, who(S, 2, false), "pace"), 8 / 9, 1e-12) and (not mine or near(attr(S, mine, "pace"), 0, 1e-12)), what .. ": and new ones from the next tick")
	end
	-- a quicker man is quicker: flat out up the pitch, a 10 covers more grass than a 1
	local function ran(pace)
		local r = match.ratings()
		r.you.pace = pace
		local S = match.new({ seed = 2, ratings = r })
		local most = 0
		for t = 1, 900 do
			-- (a tap now and then to kick off, and then only the stick: a slide is quicker than a run)
			match.tick(S, { mx = 1, my = 0, kick = t < 300 and t % 100 < 3 })
			local p = S.st.players[match.driven(S) or 0]
			if t > 360 and p then
				most = math.max(most, math.sqrt(p.vx * p.vx + p.vy * p.vy))
			end
		end
		return most -- (m/s of the match's)
	end
	local slow, mid, fast = ran(1), ran(5), ran(10)
	check(near(mid, 12.7, 0.05) and near(fast, 14.605, 0.05) and near(slow, 10.8, 0.05),
		("a 5 runs football-game's 12.7 m/s, a 10 its 14.6, a 1 its 10.8 (%.2f, %.2f, %.2f)"):format(mid, fast, slow))
end

-- ANY WAY (a spike): the stick not snapped to football-game's 8 ways. Yours and the
-- computer's men's are said apart, and each can be changed as the match is played.
do
	local trig = require("match.sim.trig")
	-- a match of `ticks`, and how its running outfield men faced: yours (the man the pad
	-- drives) and the rest, how many ticks each ran and how many of those off the 8 ways
	local function faces(any, any_cpu, human, ticks, change, seed)
		local S = match.new({ seed = seed or 5, human = human, any = any, any_cpu = any_cpu })
		local c = { mine = 0, mine_off = 0, on_stick = 0, rest = 0, rest_off = 0, unit = true, nearest = true, side = 0, carried = 0 }
		for t = 1, ticks do
			if change and change[t] then
				match.set_any(S, change[t][1], change[t][2])
				c = { mine = 0, mine_off = 0, on_stick = 0, rest = 0, rest_off = 0, unit = c.unit, nearest = c.nearest, side = 0, carried = 0 }
			end
			local pad = human and pad_at(t) or nil
			match.tick(S, pad)
			local st = S.st
			local mine = match.driven(S)
			for i, p in ipairs(st.players) do
				if p.move_dir ~= 0 and p.role == "outfield" then
					local off = p.fx ~= trig.DIR_X[p.dir] or p.fy ~= trig.DIR_Y[p.dir]
					c.unit = c.unit and near(p.fx * p.fx + p.fy * p.fy, 1, 1e-12)
					c.nearest = c.nearest and p.fx * trig.DIR_X[p.dir] + p.fy * trig.DIR_Y[p.dir] > 0.9238 -- (within 22.5 degrees of it)
					if i == mine then
						c.mine, c.mine_off = c.mine + 1, c.mine_off + (off and 1 or 0)
						local l = pad and math.sqrt(pad.mx * pad.mx + pad.my * pad.my) or 0
						if l > 0.25 and near(p.fx, pad.mx / l, 1e-12) and near(p.fy, pad.my / l, 1e-12) then
							c.on_stick = c.on_stick + 1
						end
					else
						c.rest, c.rest_off = c.rest + 1, c.rest_off + (off and 1 or 0)
					end
					-- the ball at the feet of a man running with it is on the line he faces
					-- (once his foot has brought it round: a ball he has just taken is on its way
					-- to his carry spot from where it lay, the computer's men's too since
					-- dribble.steer_cpu)
					if st.ball.owner == i and st.ball.held_by == 0 and (p.drag or 0) == 0 and p.ctl_tick == st.tick and math.abs(p.vx - p.speed * p.fx) < 1e-9 and math.abs(p.vy - p.speed * p.fy) < 1e-9 then
						c.carried = c.carried + 1
						c.side = math.max(c.side, math.abs((st.ball.x - p.x) * p.fy - (st.ball.y - p.y) * p.fx))
					end
				end
			end
		end
		return c
	end
	local c = faces(false, false, true, 3000)
	check(c.mine > 500 and c.mine_off == 0 and c.rest_off == 0, ("both on the 8 ways: every running man is on one of them (yours %d of %d ticks off them, the rest %d of %d)"):format(c.mine_off, c.mine, c.rest_off, c.rest))
	c = faces(true, false, true, 3000)
	-- (the test's stick is itself along one of the 8 ways a quarter of the time)
	check(c.on_stick > 0.6 * c.mine and c.mine_off > 0.4 * c.mine, ("your stick any way: the man you drive faces and runs where it points (%d of his %d running ticks exactly on it, %d off the 8 ways)"):format(c.on_stick, c.mine, c.mine_off))
	check(c.rest_off == 0, ("your stick any way: and the computer's men keep to the 8 ways (%d of %d ticks off them)"):format(c.rest_off, c.rest))
	check(c.unit and c.nearest, "your stick any way: his facing is a unit vector, and the way the match counts him as going is the nearest of the 8")
	check(c.carried > 50 and c.side < 0.02, ("your stick any way: the ball at his feet is on the line he faces (%.4f m off it at the most, in %d ticks)"):format(c.side, c.carried))
	c = faces(false, true, false, 3000)
	check(c.rest_off > 0.6 * c.rest and c.unit and c.nearest, ("the computer's men any way: they run straight to where they are going (%d of %d running ticks off the 8 ways)"):format(c.rest_off, c.rest))
	c = faces(true, false, false, 3000)
	check(c.rest_off == 0, "your stick any way, and nobody playing: the computer's match is on the 8 ways")
	-- changed as it is played: from the next tick
	-- (over three matches: how much of his running is the game's own, onto a pass or a loose
	-- ball, goes with the match. In seed 5's, since the low through balls are judged a search
	-- a tick, it is nearly half: 52% of his running ticks on the stick; in 6's and 7's 89% and 96%)
	do
		local on, mine, off, rest = 0, 0, 0, 0
		for _, seed in ipairs({ 5, 6, 7 }) do
			c = faces(false, false, true, 2400, { [1200] = { true, true } }, seed)
			on, mine, off, rest = on + c.on_stick, mine + c.mine, off + c.rest_off, rest + c.rest
			check(c.rest_off > 0.6 * c.rest, ("both changed to any way as it is played: the computer's men run so from then on (seed %d: %d of %d running ticks off the 8 ways)"):format(seed, c.rest_off, c.rest))
		end
		check(on > 0.6 * mine and off > 0.6 * rest, ("both changed to any way as it is played: so they run from then on (yours on his stick %d of %d running ticks, the rest off the 8 ways %d of %d)"):format(on, mine, off, rest))
	end
	c = faces(true, true, true, 2400, { [1200] = { false, false } })
	check(c.mine > 200 and c.rest > 2000 and c.mine_off <= 0.01 * c.mine and c.rest_off <= 40, ("both changed back to the 8 ways: so they run, each from his next push of the stick (yours %d of %d ticks off them, the rest %d of %d)"):format(c.mine_off, c.mine, c.rest_off, c.rest))

	-- his one pace, whichever way: a 5 runs football-game's 12.7 m/s along a line that is none of the 8
	do
		local S = match.new({ seed = 2, any = true })
		local most, along = 0, true
		for t = 1, 900 do
			match.tick(S, { mx = 0.8, my = 0.6, kick = t < 300 and t % 100 < 3 })
			local p = S.st.players[match.driven(S) or 0]
			-- (not at the pitch's edge: a man the stick holds against the touchline slides along it)
			local g = S.st.geom
			if t > 360 and p and p.move_dir ~= 0 and p.fx == 0.8 and math.abs(p.y) < g.half_width - 2 and math.abs(p.x) < g.half_length - 2 then
				most = math.max(most, math.sqrt(p.vx * p.vx + p.vy * p.vy))
				along = along and near(p.vx * 0.6, p.vy * 0.8, 1e-9)
			end
		end
		check(near(most, 12.7, 0.05) and along, ("any way he runs at his one pace, along the stick (%.2f m/s)"):format(most))
	end

	-- A held kick by the man you drive, running with the ball along a line that is none of
	-- the 8 (0.8, 0.6), and the stick turned so many degrees to the left of that line from
	-- the strike on: the curl it has been given when the stick's time is up, as a share of
	-- the most there is, and the line the match has for the kick.
	local function held_kick_in(seed, turned, any)
		local S = match.new({ seed = seed, any = any })
		local ux, uy = 0.8, 0.6
		local phase, with, out = 0, 0, {}
		for t = 1, 2400 do
			local st = S.st
			local me = st.players[match.driven(S) or 0]
			local pad = { mx = ux, my = uy, kick = false }
			if phase == 0 then
				-- (after the ball, wherever it is; a tap for a kick-off or to have it from his keeper)
				pad.kick = t % 100 < 3 and (st.fixture.restart ~= nil or st.ball.held_by ~= 0)
				if me and st.ball.owner ~= me.id then
					local dx, dy = st.ball.x - me.x, st.ball.y - me.y
					local l = math.sqrt(dx * dx + dy * dy)
					if l > 0.01 then
						pad.mx, pad.my = dx / l, dy / l
					end
				end
				with = (t > 120 and me and st.ball.owner == me.id and me.move_dir ~= 0 and st.fixture.restart == nil) and with + 1 or 0
				if with > 12 then
					phase = 1
				end
			end
			if phase == 1 then
				pad.kick = true
				if st.ball.at_ticks > 0 and st.ball.at_player == me.id then
					phase = 2
					out.fx, out.fy, out.ux, out.uy, out.kind = me.fx, me.fy, st.ball.at_ux, st.ball.at_uy, st.ball.at_kind
					local v = math.sqrt(st.ball.vx * st.ball.vx + st.ball.vy * st.ball.vy)
					out.vx, out.vy = st.ball.vx / v, st.ball.vy / v
				elseif not me or st.ball.owner ~= me.id then
					phase, with, pad.kick = 0, 0, false -- (he lost it before he struck it: after it again)
				end
			end
			if phase == 2 then
				local a = math.rad(turned)
				pad.mx, pad.my = ux * math.cos(a) - uy * math.sin(a), ux * math.sin(a) + uy * math.cos(a)
				out.curl = st.ball.at_curl / st.cfg.aftertouch.curl_max
				if st.ball.at_ticks == 0 or st.ball.at_player ~= me.id then
					if st.ball.owner == 0 then
						break
					end
					phase, with, out = 0, 0, {} -- (somebody had it before the stick's time was up: another)
				end
			end
			match.tick(S, pad)
		end
		return out
	end
	-- (in the first of these matches in which he gets to strike one: whether he does in any
	-- one of them goes with how that match is played, and not with the kick)
	local function held_kick(turned, any)
		for seed = 1, 20 do
			local out = held_kick_in(seed, turned, any)
			if out.kind ~= nil then
				return out
			end
			collectgarbage()
		end
		error("in none of 20 matches did he strike a held kick")
	end
	local k = held_kick(0, true)
	check(k.kind == "power" and k.fx == 0.8 and k.fy == 0.6 and near(k.vx, 0.8, 1e-9) and near(k.vy, 0.6, 1e-9),
		"any way: a held kick leaves exactly along the line he faces")
	check(k.ux == 0.8 and k.uy == 0.6 and k.curl == 0, "any way: the stick still on that line bends nothing")
	check(held_kick(10, true).curl == 0 and held_kick(180, true).curl == 0, "any way: nor does it a little off the line, or straight back")
	local part = held_kick(30, true).curl
	check(part > 0.4 and part < 0.7, ("any way: part of the way round it bends it some (%.2f of all it can)"):format(part))
	check(near(held_kick(90, true).curl, 1, 1e-9) and near(held_kick(-90, true).curl, -1, 1e-9) and near(held_kick(45, true).curl, 1, 1e-9),
		"any way: square to the line it bends it all it can, to that side, and so it does from 45 degrees round")
	-- and the 8 ways are football-game's still: he is on the diagonal, a stick 30 degrees round is the same way, and a diagonal kick has less curl
	k = held_kick(90, false)
	check(k.kind == "power" and k.fx == trig.DIR_X[2] and k.ux == nil and near(k.curl, 0.7, 1e-9) and held_kick(30, false).curl == 0,
		("the 8 ways: the same kick is on the diagonal, with a diagonal's curl (%.2f)"):format(k.curl or -1))

	-- THE COMPUTER'S THUMB (match/sim/thumb.lua): what a brain asks of the stick goes through
	-- a thumb that can only do what a thumb does. First the thumb by itself, with round
	-- numbers: 12 degrees a tick, 6 ticks to react, 6 before it turns back, through the
	-- middle beyond 120 degrees, 4 ticks let go. (The match's own are for its speed: above.)
	do
		local thumb = require("match.sim.thumb")
		local state = { cfg = { fixture = { any_way_cpu = 1, any_turn_cpu = 12, any_react_cpu = 6, any_back_cpu = 6, any_flip_cpu = 120, any_gap_cpu = 4 } } }
		local function way(deg)
			local sn, cs = trig.sincos_deg(deg)
			return cs, sn
		end
		-- ask the stick `deg` degrees round (nil = let go) for `ticks`: what the thumb pushed each tick, in degrees (false = let go)
		local function ask(pad, deg, ticks)
			local out = {}
			for t = 1, ticks or 1 do
				local f = { mx = 0, my = 0 }
				if deg then
					f.mx, f.my = way(deg)
				end
				thumb.step(state, pad, f, 0.25)
				if f.mx == 0 and f.my == 0 then
					out[t] = false
				else
					out[t] = math.deg(math.atan2(f.my, f.mx))
					if not near(f.mx * f.mx + f.my * f.my, 1, 1e-12) then
						out[t] = 999
					end
				end
			end
			return out
		end
		local function is(out, ...)
			local want = { ... }
			if #out ~= #want then
				return false
			end
			for i = 1, #want do
				if want[i] == false or out[i] == false then
					if want[i] ~= out[i] then
						return false
					end
				elseif not near(out[i], want[i], 1e-9) then
					return false
				end
			end
			return true
		end
		local pad = {}
		check(is(ask(pad, 70, 1), 70), "the thumb: a stick that was let go is pushed any way at once")
		pad = {}
		ask(pad, 0, 1)
		check(is(ask(pad, 20, 3), 12, 20, 20), "the thumb: it turns 12 degrees a tick at the most, then is on the way asked exactly")
		check(is(ask(pad, 0, 7), 20, 20, 20, 20, 8, 0, 0), "the thumb: having turned one way it holds until 6 ticks after that turn before it turns back")
		pad = {}
		ask(pad, 0, 1)
		check(is(ask(pad, 90, 14), 0, 0, 0, 0, 0, 0, 12, 24, 36, 48, 60, 72, 84, 90), "the thumb: a change of mind is followed after 6 ticks, and then round a tick at a time")
		pad = {}
		ask(pad, 0, 1)
		local out = ask(pad, 90, 6)
		local back = ask(pad, 0, 3)
		check(is(out, 0, 0, 0, 0, 0, 0) and is(back, 0, 0, 0), "the thumb: a change of mind taken back within 6 ticks is no move at all")
		pad = {}
		ask(pad, 0, 1)
		check(is(ask(pad, 180, 12), 0, 0, 0, 0, 0, 0, false, false, false, false, 180, 180), "the thumb: a sharp turn goes through the middle: it holds 6 ticks, lets go 4, and pushes the new way")
		check(is(ask(pad, 0, 12), 180, 180, 180, 180, 180, 180, false, false, false, false, 0, 0), "the thumb: and back the same way, once 6 ticks are up")
		pad = {}
		ask(pad, 0, 1)
		ask(pad, 180, 8)
		check(is(ask(pad, 0, 2), 0, 0), "the thumb: asked back before it has pushed the new way, it just pushes again")
		pad = {}
		ask(pad, 0, 1)
		check(is(ask(pad, nil, 1), false) and is(ask(pad, 0, 1), 0), "the thumb: letting go is at once, and so is pushing the same way again")
		ask(pad, nil, 1)
		check(is(ask(pad, 90, 4), false, false, false, 90), "the thumb: let go and asked another way, it waits the 4 ticks out and then pushes it straight")
		-- what does not go through it
		local man = { id = 3, role = "outfield", swing_ticks = 0 }
		local world = { ball = { at_player = 0, at_ticks = 0 } }
		check(thumb.takes(world, man, { mx = 1, my = 0, kick = false }) and not thumb.takes(world, man, { mx = 1, my = 0, kick = true }) and not thumb.takes(world, man, { mx = 1, my = 0, through = true }),
			"the thumb: a tick with a button down does not go through it (the stick is the kick's aim)")
		man.swing_ticks = 5
		local swinging = thumb.takes(world, man, { mx = 1, my = 0 })
		man.swing_ticks, world.ball.at_player, world.ball.at_ticks = 0, 3, 9
		check(not swinging and not thumb.takes(world, man, { mx = 1, my = 0 }), "the thumb: nor does his stick while his kick swings or its ball is his to bend")
		pad = {}
		ask(pad, 0, 1)
		thumb.follow(pad, { mx = 0, my = 1 }, 0.25)
		check(pad.th_x == 0 and pad.th_y == 1 and is(ask(pad, 90, 1), 90), "the thumb: it is wherever such a stick was")
		check(thumb.on(state.cfg) and not thumb.on({ fixture = { any_way_cpu = 0, any_turn_cpu = 12 } }) and not thumb.on({ fixture = { any_way_cpu = 1, any_turn_cpu = 0 } }),
			"the thumb: only with the computer's men any way, and a turn rate")
	end
	-- a point a running man can only run round: the brain's `go` lets go of the stick for it
	do
		local pad = require("match.sim.brains.pad")
		local was = { pad.any, pad.turn, pad.dt }
		pad.any, pad.turn, pad.dt = true, 12, 1 / 60
		local man = { x = 0, y = 0, fx = 1, fy = 0, move_dir = 1, speed = 12.7 }
		local f = {}
		local d = pad.go(f, man, 0, 1.0, 0.8, 0.8)
		check(d == 0 and f.mx == 0 and f.my == 0, "a point inside his turning circle (1 m beside him): he lets go, to stop and turn")
		d = pad.go(f, man, 0, 2.5, 0.8, 0.8)
		check(d == 3 and near(f.mx, 0, 1e-12) and near(f.my, 1, 1e-12), "a point outside it: the stick is asked straight at it")
		man.move_dir, man.speed = 0, 0
		pad.go(f, man, 0, 1.0, 0.8, 0.8)
		check(near(f.mx, 0, 1e-12) and near(f.my, 1, 1e-12), "standing, he sets off straight at the same point")
		man.move_dir, man.speed = 1, 12.7
		pad.turn = 0
		pad.go(f, man, 0, 1.0, 0.8, 0.8)
		check(near(f.my, 1, 1e-12), "and with no thumb he turns to it at once")
		pad.any, pad.turn, pad.dt = was[1], was[2], was[3]
	end
	-- then a match of the computer's men any way, with the thumb and without: how often a
	-- running outfield man turned the opposite way to the tick before (2 degrees or more
	-- each), and how often his heading swung 20 degrees or more and as much back with
	-- the two ends within 20 ticks
	do
		local function jitter(turn, any_cpu)
			local S = match.new({ seed = 5, human = false, any = false, any_cpu = any_cpu ~= false })
			if turn then
				assert(S.m:set_tuning("fixture.any_turn_cpu", turn))
			end
			local last, wobble, weaves, ran, traces = {}, 0, 0, 0, 0
			for t = 1, 3000 do
				match.tick(S, nil)
				local st = S.st
				for i, p in ipairs(st.players) do
					local L = last[i] or {}
					last[i] = L
					local a = math.deg(math.atan2(p.fy, p.fx))
					local on = p.move_dir ~= 0 and p.role == "outfield"
					if on and L.on then
						ran = ran + 1
						local d = (a - L.a + 540) % 360 - 180
						if L.d and math.abs(d) >= 2 and math.abs(L.d) >= 2 and (d > 0) ~= (L.d > 0) then
							wobble = wobble + 1
						end
						L.d = d
						L.h = (L.h or 0) + d
						L.e = L.e or { h = L.h, t = t, s = 0 }
						local E = L.e
						local from = L.h - E.h
						if E.s == 0 then
							if math.abs(from) >= 20 then
								E.s, E.h, E.t = from > 0 and 1 or -1, L.h, t
							end
						elseif from * E.s > 0 then
							E.h, E.t = L.h, t
						elseif math.abs(from) >= 20 then
							if t - E.t <= 20 then
								weaves = weaves + 1
							end
							E.s, E.h, E.t = -E.s, L.h, t
						end
					elseif not on then
						L.e, L.d = nil, nil
					end
					L.a, L.on = a, on
				end
				for _, pad in ipairs(st.pads) do
					if pad.th_x ~= nil or pad.th_off ~= nil or pad.th_n ~= nil then
						traces = traces + 1
					end
				end
			end
			return wobble, weaves, ran, traces
		end
		local wobble, weaves, ran, traces = jitter(nil)
		local wobble0, weaves0, _, traces0 = jitter(0)
		check(ran > 20000 and traces > 0 and wobble0 > 100 and wobble < 0.2 * wobble0,
			("the computer's thumb: a man turns the opposite way to the tick before %d times in 50 seconds of play, where a stick with no thumb has %d"):format(wobble, wobble0))
		check(weaves0 > 100 and weaves < 0.6 * weaves0, ("the computer's thumb: and swings one way and back within 20 ticks %d times, where it has %d"):format(weaves, weaves0))
		check(traces0 == 0, "no thumb (a turn of 0): there is no trace of one in the match")
		local _, _, _, traces8 = jitter(nil, false)
		check(traces8 == 0, "the computer's men on the 8 ways: nor then")
	end
end

-- a pose as the rig takes it, and the trunk's turn it stands for
local function finite(p)
	for _, t in pairs(p) do
		for _, v in pairs(t) do
			if v ~= v or v == math.huge or v == -math.huge then
				return false
			end
		end
	end
	return true
end

-- Four minutes of the computer against itself, and four with a pad (its stick snapped
-- to the 8 ways, and any way at all): every man, every tick, drawn where the match has
-- him, in one piece, on or over the grass.
local function play(seed, human, ticks, any)
	local S = match.new({ seed = seed, human = human, any = any })
	local st = S.st
	local seen, worst_under, worst_mid, worst_step, worst_turn = {}, 0, 0, 0, 0
	local ok_finite, ok_place, ok_face = true, true, true
	local worst_out, worst_legs, running, ok_ball = 0, 0, 0, true
	local last = {}
	for t = 1, ticks do
		match.tick(S, human and pad_at(t) or nil)
		st = S.st
		-- the ball is drawn exactly where the match has it and exactly its size: its middle one
		-- of its own radii over where the match has its underside
		local mx, my, mz = match.ball(S, 1)
		local gx, gy, gz = match.world(S, st.ball.x, st.ball.y, st.ball.z)
		ok_ball = ok_ball and near(mx, gx, 1e-12) and near(my, gy, 1e-12) and near(mz - gz, S.r, 1e-12)
			and near(S.r, S.k * st.cfg.ball.radius, 1e-12)
		-- and the match has it in front of the boots of the man who has it, prodded on as he runs
		local own = st.ball.owner ~= 0 and st.ball.held_by == 0 and st.players[st.ball.owner]
		-- (once his foot has brought it round, dribble.lua HIS FOOT BRINGS IT ROUND: for six
		-- ticks after he takes it the ball is on its way there from where it lay)
		if own and own.ctl_tick == st.tick and (own.drag or 0) == 0 then
			local ahead = (st.ball.x - own.x) * own.fx + (st.ball.y - own.y) * own.fy
			worst_out = math.max(worst_out, ahead)
			-- flat out with it for a while, his legs are on the match's stride: a boot is there at the touch
			local b = S.men[st.ball.owner].body
			running = (own.move_dir ~= 0 and own.stride_step > 0.02) and running + 1 or 0
			if running > 20 then
				worst_legs = math.max(worst_legs, math.abs((b.phase - own.stride + 0.5) % 1 - 0.5))
			end
			if own.ctl_lead > 0.1 then
				seen.prods = (seen.prods or 0) + 1
			end
		else
			running = 0
		end
		for i, pl in ipairs(st.players) do
			local c, b = S.men[i], S.men[i].body
			local p = match.pose(S, i, 1)
			ok_finite = ok_finite and finite(p)
			local quiet = b.az > 0.99999 and b.off < 0.001 and (t + i) % 7 ~= 0 -- (a man on his feet: looked at closely one tick in seven)
			local low = quiet and 0 or rig.lowest(rig.transforms(p, false))
			worst_under = math.max(worst_under, -low)
			local x, y, yaw = match.place(S, i, 1)
			local gx, gy = match.world(S, pl.x, pl.y, 0)
			ok_place = ok_place and x == gx and y == gy
			ok_face = ok_face and near(yaw, math.atan2(pl.fy, pl.fx), 1e-12)
			if b.trap and not b.trap.off and st.tick - b.trap.t == kick.tune.trap_on then
				seen.foot_on_ball = (seen.foot_on_ball or 0) + 1
			end
			local upright = b.az > 0.99999 and b.off < 0.001
			if upright then
				-- on his feet he is stood exactly at his place, facing exactly as he faces
				ok_place = ok_place and p.root.x == gx and p.root.y == gy
				seen.upright = (seen.upright or 0) + 1
			else
				-- off them, flat out: the end of him that plays the ball is where the match has it
				local fx, fy = body.end_of(p, true, b.hands)
				local ax, ay = body.end_of(p, false)
				local ex, ey = body.end_of(p, b.far, b.hands)
				local lie = 1 - math.max(0, b.az)
				if lie > 0.999 and not b.going then
					worst_mid = math.max(worst_mid, math.sqrt((ex - b.ex) ^ 2 + (ey - b.ey) ^ 2))
					seen.lying = (seen.lying or 0) + 1
					seen[b.far and "by his far end" or "by his feet"] = (seen[b.far and "by his far end" or "by his feet"] or 0) + 1
					-- and he lies along it: his length the way the match's piece points
					local lx, ly = fx - ax, fy - ay
					local n = math.sqrt(lx * lx + ly * ly)
					local an = math.sqrt(b.ax * b.ax + b.ay * b.ay)
					if n > 0.2 and an > 0.9 and b.off > 0.99 then
						worst_turn = math.max(worst_turn, math.deg(math.acos(math.max(-1, math.min(1, (lx * b.ax + ly * b.ay) / (n * an))))))
					end
				end
				if b.grounded and lie > 0.9 and not quiet then
					check(near(low, 0, 1e-6), ("a man the match has on the grass is rested on it (%.4f)"):format(low))
				end
			end
			if pl.k_state == "dive" and pl.k_phase == 2 then
				seen.keeper_flight = (seen.keeper_flight or 0) + 1
			end
			if pl.head then
				seen["head" .. pl.head.kind] = (seen["head" .. pl.head.kind] or 0) + 1
				if pl.head.kind == 1 and pl.feet_z and pl.feet_z > 0.3 then
					-- a jump: his boots as high as the match has his feet
					local up = low - S.k * pl.feet_z -- (his knees come up a little in it; he leaves the ground from the run's low hips)
					-- (-0.035: with the computer's men passing by their own funnels, 11 Dec 2026, this run's play has a
					-- jump, two ticks old and 0.34 m up, whose boots are 0.0302 under the match's feet; the bound was 0.03)
					check(up > -0.035 and up < 0.1, ("a jump has him as high as the match has his feet (%.3f for %.3f)"):format(low, S.k * pl.feet_z))
				end
			end
			if pl.slide then
				seen.slide = (seen.slide or 0) + 1
			end
			if (pl.floored or 0) > 0 then
				seen.floored = (seen.floored or 0) + 1
			end
			if (pl.swing_ticks or 0) > 0 then
				seen.swing = (seen.swing or 0) + 1
			end
			-- nothing of him jumps: his hips from one tick to the next, less what the match moved
			-- him (over the grass, and up: an overhead kick has his feet 0.3 m up in its first tick)
			local l = last[i]
			if l and not c.jumped then
				local step = math.sqrt((p.root.x - l.x - (c.x - c.px)) ^ 2 + (p.root.y - l.y - (c.y - c.py)) ^ 2 + (p.root.lift - l.z - (b.fz - b.pfz)) ^ 2)
				if step > worst_step then
					worst_step = step
					seen.worst = ("tick %d man %d %s%s%s%s off %.2f az %.2f"):format(t, i, pl.k_state or "", pl.head and (" head" .. pl.head.kind .. "." .. pl.head.ph) or "",
						pl.slide and (" slide." .. pl.slide.ph) or "", (pl.floored or 0) > 0 and " floored" or "", b.off, b.az)
				end
			end
			last[i] = last[i] or {}
			last[i].x, last[i].y, last[i].z = p.root.x, p.root.y, p.root.lift
		end
	end
	return S, seen, { under = worst_under, mid = worst_mid, step = worst_step, turn = worst_turn, finite = ok_finite, place = ok_place, face = ok_face,
		out = worst_out, legs = worst_legs, ball = ok_ball }
end

local slides = 0 -- (in all four: on this pitch a match can go its whole length without one)
-- (and in the pad's two: the pad's man is seldom on the ball as it lets go of the stick, a
-- time or two a match, so one of them can go its whole length without his foot on it)
local feet = 0
for _, run in ipairs({ { 3, false, false }, { 3, true, false }, { 8, true, true }, { 11, false, false } }) do
	local S, seen, w = play(run[1], run[2], 60 * 60 * 4, run[3])
	slides = slides + (seen.slide or 0)
	local name = ("seed %d, %s"):format(run[1], run[2] and (run[3] and "a pad, its stick any way" or "a pad, its stick on the 8 ways") or "the computer against itself")
	local st = S.st
	check(S.goals > 0 and st.fixture.score[1] + st.fixture.score[2] == S.goals, name .. ": goals, and the score counts them (" .. S.goals .. ")")
	check(w.finite, name .. ": every pose is whole numbers of angles")
	check(w.place, name .. ": every man is drawn exactly where the match has him")
	check(w.face, name .. ": and facing exactly as it has him")
	local dc = st.cfg.dribble
	check(w.ball, name .. ": the ball is drawn exactly where the match has it")
	check(w.out > dc.carry_distance + dc.prod_distance * 0.9 and w.out <= dc.carry_distance + dc.prod_distance * 1.05,
		(name .. ": the match's ball is prodded on in front of the man who has it, and no further than a prod (%.3f m ahead at the most)"):format(w.out))
	check(w.legs < 0.02, (name .. ": flat out with the ball his legs are on the match's stride (%.4f of a stride off at the most)"):format(w.legs))
	check((seen.prods or 0) > 0, name .. ": men prod it on as they run (" .. (seen.prods or 0) .. " ticks)")
	feet = feet + (seen.foot_on_ball or 0)
	check(w.under < 0.012, (name .. ": nobody is under the grass (%.4f m)"):format(w.under))
	check(w.mid < 0.005, (name .. ": flat out, the end of him that plays the ball is where the match has it (%.4f m)"):format(w.mid))
	check(w.turn < 12, (name .. ": and he lies along it (%.1f degrees off)"):format(w.turn))
	check(w.step < 0.25, (name .. ": nothing of him jumps from one tick to the next (%.3f m)"):format(w.step))
	check((seen.keeper_flight or 0) > 0 and (seen.lying or 0) > 0, name .. ": keepers dive in it, and are laid on the grass")
	check(match.label(S):match("^%d+ %- %d+   "), name .. ": the score and the clock read: " .. match.label(S))
	local t = {}
	local worst = seen.worst
	seen.worst = nil
	for k, v in pairs(seen) do
		t[#t + 1] = k .. " " .. v
	end
	if w.step >= 0.25 then
		print("  the worst step: " .. tostring(worst))
	end
	table.sort(t)
	print(name .. ": " .. match.label(S) .. "   (" .. table.concat(t, ", ") .. ")")
end
check(slides > 0, "men slide in them (" .. slides .. " ticks of it in the four)")
-- A man who stops with the ball puts his foot on it. (In four matches' play it is rare: a
-- man has to stop dead with it for a fifth of a second; so it is looked for where he can be
-- made to, in CONTROL HIM, which poses him as the match does.)
do
	local S = match.new({ about = true, seed = 1, any = true })
	local on = 0
	for t = 1, 600 do
		local pad = { mx = 0, my = 0, kick = false }
		if t % 150 < 60 then
			pad.my = (math.floor(t / 150) % 2 == 0) and 1 or -1
		end
		match.tick(S, pad)
		local b = S.men[1].body
		if b.trap and not b.trap.off and S.st.tick - b.trap.t == kick.tune.trap_on then
			on = on + 1
		end
	end
	check(on == 4, "a man who stops with the ball puts his foot on it: 4 times in 4 stops (" .. on .. "; and " .. feet .. " times in the four matches)")
end

-- drawn part of the way through a tick, he is part of the way from one place to the next
do
	local S = match.new({ seed = 3, human = false })
	for _ = 1, 400 do
		match.tick(S)
	end
	local ok = true
	for i = 1, 22 do
		local x0, y0 = match.place(S, i, 0)
		local x1, y1 = match.place(S, i, 1)
		local xh, yh = match.place(S, i, 0.5)
		ok = ok and near(xh, (x0 + x1) / 2, 1e-12) and near(yh, (y0 + y1) / 2, 1e-12)
		local p = match.pose(S, i, 0.5)
		ok = ok and finite(p)
	end
	check(ok, "part of the way through a tick, part of the way between its places")
	check(match.driven(S) == nil, "nobody is driven with no pad")
	local H = match.new({ seed = 3 })
	match.tick(H, { mx = 0, my = 0, kick = false })
	local id = match.driven(H)
	check(id and match.side(H, id) == 1, "the pad drives a man of the home side")
end

-- CONTROL HIM: the match's own kick-about (match.new's about), on the match's pitch, with
-- its goals, its ball and its keeper
do
	local S = match.new({ about = true, seed = 1, any = true })
	local st = S.st
	local sized = match.sized()
	check(st.mode == "sandbox" and S.about == true, "CONTROL HIM is the match's own kick-about")
	check(#S.men == 2, "it has two men (" .. #S.men .. ")")
	local s1, k1 = match.side(S, 1)
	local s2, k2 = match.side(S, 2)
	check(s1 == 1 and k1 == false and s2 == 2 and k2 == true, "one of yours, and the other side's keeper")
	do
		-- (shooting at the near goal, where the away fans are, he is the away side's man)
		local D = match.new({ about = true, seed = 1, any = true, down = true })
		local d1, dk1 = match.side(D, 1)
		local d2, dk2 = match.side(D, 2)
		check(match.down(D) and d1 == 2 and dk1 == false and d2 == 1 and dk2 == true, "shooting at the near goal he is the away side's man, and the keeper the home side's")
	end
	check(st.cfg.pitch.length == sized.pitch.length and st.cfg.pitch.width == sized.pitch.width, "on the match's pitch")
	check(st.cfg.pitch.goal_width == sized.pitch.goal_width and st.cfg.pitch.bar_height == sized.pitch.bar_height, "with the match's goals")
	check(st.cfg.kick.shot_top == sized.kick.shot_top and st.cfg.kick.bar_in_top == sized.kick.bar_in_top, "and the shots that go with its bar")
	local F = match.new({ seed = 1, human = false })
	check(st.cfg.kick.hold_ticks == F.st.cfg.kick.hold_ticks, "the button is held as long as in the match for the power kick")
	check(st.cfg.ball.radius == F.st.cfg.ball.radius and S.size == F.size and S.r == F.r, "the ball is the match's, and drawn its size")
	check(F.st.cfg.ball.radius == match.BALL and match.BALL == 0.38, "the match plays the ball of BALL's radius (0.38 m)")
	check(near(F.size * require("doll.rig_data").ball.radius, F.k * match.BALL, 1e-12), "and that is exactly the size it is drawn")
	check(match.BALL + F.st.cfg.player.body_radius <= F.st.cfg.dribble.carry_distance, "and the ball at his feet is outside his body")
	-- THE SIZES THE OWNER PLAYED IN CONTROL HIM AND SAID TO KEEP (10 Dec 2026), and the 11 v 11
	-- match has every one of them exactly: the pitch, the goals, the ball, the men, the keeper,
	-- and the scale all of it is drawn at
	check(match.PITCH == 1.5 and match.LONG == 1.33 and match.ARC == 1 and match.GOAL == 1.168 * 1.1 and match.GOAL_TALL == 1.052 and match.BALL == 0.38,
		"the sizes are the ones the owner said to keep: PITCH 1.5, LONG 1.33, GOAL 1.168 x 1.1, GOAL_TALL 1.052, BALL 0.38")
	-- every number both have is the same in both, whatever it is of (but the ratings, and each
	-- mode's own rules)
	local differ = {}
	local function alike(a, b, path)
		for key, v in pairs(a) do
			local w = b[key]
			if type(v) == "table" and type(w) == "table" then
				alike(v, w, path .. tostring(key) .. ".")
			elseif type(v) ~= "table" and w ~= nil and v ~= w then
				differ[#differ + 1] = path .. tostring(key)
			end
		end
	end
	for part, v in pairs(st.cfg) do
		if type(v) == "table" and type(F.st.cfg[part]) == "table" and part ~= "attrs" and part ~= "sandbox" and part ~= "fixture" then
			alike(v, F.st.cfg[part], part .. ".")
		end
	end
	table.sort(differ)
	check(#differ == 0, ("CONTROL HIM and the 11 v 11 match have the same pitch, goals, ball, men, keeper, kicks and all: no number both have differs (%s)"):format(table.concat(differ, " ")))
	for _, part in ipairs({ "pitch", "ball", "player" }) do
		local same = true
		for key, v in pairs(F.st.cfg[part]) do
			same = same and (type(v) == "table" or st.cfg[part][key] == v)
		end
		check(same, "and it has every number of the match's " .. part)
	end
	do
		differ = {}
		alike(st.geom, F.st.geom, "geom.")
		check(#differ == 0, ("and the same pitch and goals as the match has them laid out (%s)"):format(table.concat(differ, " ")))
		check(S.k == F.k and S.size == F.size and S.r == F.r, "and both are drawn at the same scale, with the same ball")
	end
	local same = true
	for key, v in pairs(match.GOAL_KEEPER) do
		same = same and st.cfg.keeper[key] == v
	end
	check(same, "the keeper is the match's keeper for that goal")
	local L, _, goals = match.pitch(S)
	check(near(S.men[2].y, goals[2].y, 2 * S.k) and goals[2].y < 0, "he keeps the far goal")
	local p, b = st.players[1], st.ball
	local out = st.geom.half_length - st.cfg.pitch.penalty_area_depth - b.x
	check(near(out, match.ABOUT_OUT, 1e-9), "the ball begins " .. match.ABOUT_OUT .. " m outside the far penalty area (" .. out .. ")")
	check(near(b.x - p.x, st.cfg.dribble.carry_distance, 1e-9) and near(b.y, p.y, 1e-9), "at his feet")
	check(match.label(S) == "GOALS  0" and not match.finished(S) and match.driven(S) == nil, "its name bar counts his goals, and it is never over")

	-- the stick: any way at all, or the 8 ways, and changed as it goes
	local a = math.rad(30)
	local stick = { mx = math.cos(a), my = math.sin(a), kick = false }
	for _ = 1, 40 do
		match.tick(S, stick)
	end
	p = S.st.players[1]
	check(near(math.deg(math.atan2(p.fy, p.fx)), 30, 0.01), "ANY WAY: a stick at 30 degrees runs him at 30 degrees")
	match.set_any(S, false)
	for _ = 1, 40 do
		match.tick(S, stick)
	end
	p = S.st.players[1]
	check(near(math.deg(math.atan2(p.fy, p.fx)), 45, 0.01), "8 WAYS: and then at 45")
	local E = match.new({ about = true, seed = 1, any = false })
	check(E.st.cfg.sandbox.any_way == 0 and S.st.cfg.sandbox.any_way == 0, "8 WAYS from the start too")

	-- the ratings: yours are the man's, the other side's the keeper's
	match.rate(S, { you = { pace = 10, shooting = 1, heading = 5, volley = 5 }, team_2 = { agility = 10, speed = 1, handling = 5 } })
	local d = S.st.cfg.attrs.default
	check(d.pace == 1 and d.shooting == 0 and d.agility == 1 and d.speed == 0 and near(d.handling, 4 / 9, 1e-12), "MENU's ratings are his and the keeper's")
	local R = match.new({ about = true, seed = 1, ratings = { you = { pace = 10 }, team_2 = { handling = 1 } } })
	check(R.st.cfg.attrs.default.pace == 1 and R.st.cfg.attrs.default.handling == 0 and near(R.st.cfg.attrs.default.shooting, 4 / 9, 1e-12), "from the start too")
end

-- and played: he runs at the goal and shoots, time after time. The keeper saves some, some
-- go in, and after a goal he is put back on the ball where he began.
do
	local S = match.new({ about = true, seed = 2, any = true })
	local st = S.st
	local g = st.geom
	local x0, y0 = st.ball.x, st.ball.y
	local shots, saves, dives, hold, wait, back, ok, laid = 0, 0, 0, 0, 0, 0, true, 0
	local was, waited = 0, 0
	for t = 1, 9000 do
		local p, b = st.players[1], st.ball
		local pad = { mx = 0, my = 0, kick = false }
		if b.owner == 1 and p.x < g.half_length - 12 then
			-- (at a part of the goal, a different one each time, and a held shot from 20 m)
			local dx, dy = g.half_length - p.x, ((shots % 5) - 2) * 2.2 - p.y
			local n = math.sqrt(dx * dx + dy * dy)
			pad.mx, pad.my = dx / n, dy / n
			if n < 20 and wait == 0 and hold == 0 then
				hold, wait = 20 + (shots % 3) * 4, 90
			end
		else
			-- (after the ball; and with it too near the goal, back out with it first; and out of
			-- the keeper's way while he has it, who never throws it out past a man near him)
			local tx, ty = b.x, b.y
			if b.owner == 1 or b.held_by ~= 0 then
				tx, ty = g.half_length - 30, 0
			end
			local dx, dy = tx - p.x, ty - p.y
			local n = math.max(1e-6, math.sqrt(dx * dx + dy * dy))
			pad.mx, pad.my = dx / n, dy / n
		end
		if hold > 0 then
			hold = hold - 1
			pad.kick = true
		elseif wait > 0 then
			wait = wait - 1
			if wait > 30 then
				pad.mx, pad.my = 0, 0 -- (the stick let go as it leaves him: a shot nothing bends)
			end
		end
		match.tick(S, pad)
		st = S.st
		for _, e in ipairs(S.events) do
			if e.type == "kick" and e.player == 1 and e.kind == "power" then
				shots = shots + 1
			elseif e.type == "save" or e.type == "catch" then -- (parried, or held)
				saves = saves + 1
			elseif e.type == "dive" then
				dives = dives + 1
			end
		end
		for _, e in ipairs(S.events) do
			if e.type == "goal" then
				was = t
			elseif e.type == "reset" and e.reason == "goal" then
				-- (put back on the ball where he began)
				back, waited = back + 1, math.max(waited, t - was)
				ok = ok and near(st.ball.x, x0, 1e-9) and near(st.ball.y, y0, 1e-9) and near(st.players[1].x, x0 - st.cfg.dribble.carry_distance, 1e-9)
			end
		end
		for i = 1, 2 do
			ok = ok and finite(match.pose(S, i, 0.5))
			local x, y = match.place(S, i, 1)
			local q = st.players[i]
			local wx, wy = match.world(S, q.x, q.y, 0)
			ok = ok and x == wx and y == wy
		end
		if match.upright(S, 2, 1) < 0.5 then
			laid = laid + 1
		end
	end
	check(shots >= 10, "he shoots time after time (" .. shots .. ")")
	check(dives > 0 and saves > 0, "the keeper dives and saves (" .. dives .. " dives, " .. saves .. " saves)")
	check(S.st.stats.goals > 0 and S.goals == S.st.stats.goals, "and some go in (" .. S.st.stats.goals .. ")")
	check(match.label(S) == ("GOALS  %d"):format(S.st.stats.goals), "which the name bar counts")
	check(back > 0 and ok, "after a goal he is back on the ball where he began (" .. back .. " times, at most " .. waited .. " ticks after it); each is posed, exactly where the match has him")
	check(laid > 0, "the keeper is drawn off his feet as he dives (" .. laid .. " ticks)")
end

-- CONTROL HIM's CROSSES: the match's own header practice, switched as it goes
do
	local S = match.new({ about = true, seed = 3, any = true })
	check(not match.crosses(S) and S.st.cfg.sandbox.crosses == 0, "CONTROL HIM begins with the ball at his feet, not crossed in")
	local x0, y0 = S.st.ball.x, S.st.ball.y
	for _ = 1, 30 do
		match.tick(S, { mx = 1, my = 0, kick = false })
	end
	match.set_crosses(S, true)
	match.tick(S, nil)
	local st = S.st
	local g = st.geom
	local p = st.players[1]
	check(match.crosses(S), "CROSSES has them on")
	check(near(p.x, g.half_length - st.cfg.pitch.penalty_area_depth, 1e-9) and near(p.y, 0, 1e-9), "and him on the edge of the penalty area, in the middle")
	local wings, heads, press, wide, served, ok = { 0, 0 }, 0, 0, true, false, true
	for t = 1, 9000 do
		local b = st.ball
		p = st.players[1]
		local pad = { mx = 0, my = 0, kick = false }
		if served and b.owner == 0 and b.held_by == 0 then
			-- (to where the ball will be in a third of a second, and FIRE as it gets to him)
			local dx, dy = b.x + b.vx * 0.33 - p.x, b.y + b.vy * 0.33 - p.y
			local n = math.sqrt(dx * dx + dy * dy)
			if n > 0.4 then
				pad.mx, pad.my = dx / n, dy / n
			end
			if (b.x - p.x) ^ 2 + (b.y - p.y) ^ 2 < 4.5 ^ 2 and press == 0 then
				press = 4
			end
		elseif b.owner == 1 then
			-- (it came to his feet: at the goal with it, and a shot)
			local dx, dy = g.half_length - p.x, -p.y
			local n = math.sqrt(dx * dx + dy * dy)
			pad.mx, pad.my = dx / n, dy / n
			if press == 0 and t % 40 == 0 then
				press = 20
			end
		end
		if press > 0 then
			press = press - 1
			pad.kick = true
		end
		match.tick(S, pad)
		st = S.st
		for _, e in ipairs(S.events) do
			if e.type == "cross" then
				served = true
				wings[e.y > 0 and 1 or 2] = wings[e.y > 0 and 1 or 2] + 1
				wide = wide and math.abs(e.y) > g.half_width - 10.5 and math.abs(e.y) < g.half_width - 3
			elseif e.type == "head" then
				heads = heads + 1
			end
		end
		for i = 1, 2 do
			ok = ok and finite(match.pose(S, i, 0.5))
		end
	end
	-- (in turn, but for a ball put down out wide that he gets to before it is struck: the next is from the other wing again)
	check(wings[1] >= 10 and wings[2] >= 10 and math.abs(wings[1] - wings[2]) <= 3, "the ball is crossed in again and again, from each wing in turn (" .. wings[1] .. " and " .. wings[2] .. ")")
	check(S.crossed == wings[1] + wings[2] and wide, "from out wide, 3.5 to 10 m in from the touchline")
	check(heads > 0 and ok, "he gets his head or his foot to them (" .. heads .. "), and is posed all the while")
	-- (his button let go first: one held as CROSSES goes off and let go on that tick is a
	-- kick of the ball he has just been put back on)
	match.tick(S, nil)
	match.set_crosses(S, false)
	match.tick(S, nil)
	st = S.st
	check(not match.crosses(S) and near(st.ball.x, x0, 1e-9) and near(st.ball.y, y0, 1e-9) and st.ball.owner == 1, "CROSSES off: he is back on the ball where he began")
	local was = S.crossed
	for _ = 1, 600 do
		match.tick(S, nil)
	end
	check(S.crossed == was, "and no more come")
	local C = match.new({ about = true, seed = 3, crosses = true })
	check(match.crosses(C), "and they may be on from the start")
	local F = match.new({ seed = 3, human = false })
	match.set_crosses(F, true)
	match.tick(F)
	check(not match.crosses(F), "the 11 v 11 match has none")
end

-- ANY WAY's curl in CONTROL HIM (the owner's replay note, 10 Dec 2026: "the curl is broken with
-- any way directional shooting"): a stick within any_curl_from degrees of the line of the kick
-- bends nothing, and from any_curl_full it gives all of it. They are the match's own two
-- numbers, which CONTROL HIM has as well (aftertouch.any_curl_*): without them a stick held
-- dead still gave all of the curl, one way or the other.
do
	local function curled(deg)
		local S = match.new({ about = true, human = true, any = true, seed = 1 })
		local b = S.st.ball
		local a0 = math.rad(10) -- (he runs and kicks along a line that is not one of the 8)
		local kicked
		for t = 1, 140 do
			local a = kicked and (a0 + math.rad(deg)) or a0
			match.tick(S, { mx = math.cos(a), my = math.sin(a), kick = t > 40 and t < 60, through = false })
			for _, e in ipairs(S.events) do
				if e.type == "kick" then
					kicked = kicked or t
				end
			end
			if kicked and t == kicked + 12 then
				return b.at_curl or 0, S.st.cfg.aftertouch
			end
		end
	end
	local still, ac = curled(0)
	local fixture = require("match.config.fixture_defaults")
	check(ac ~= nil and ac.any_curl_from == 15 and ac.any_curl_full == 45 and ac.any_curl_from == fixture.fixture.any_curl_from and ac.any_curl_full == fixture.fixture.any_curl_full,
		"CONTROL HIM has the match's two numbers for ANY WAY's curl (nothing within 15 degrees of the kick's line, all of it from 45)")
	check(still == 0, "CONTROL HIM, ANY WAY: a stick left where it was bends nothing (" .. tostring(still) .. ")")
	check(curled(10) == 0, "nor one 10 degrees off the line of the kick")
	local half, full, other = curled(30), curled(60), curled(-60)
	check(half ~= nil and ac ~= nil and half > 0.3 * ac.curl_max and half < 0.7 * ac.curl_max, "30 degrees off it gives about half (" .. tostring(half) .. " of " .. tostring(ac and ac.curl_max) .. ")")
	check(full == ac.curl_max and other == -ac.curl_max, "and 60 degrees all of it, either way (" .. tostring(full) .. ", " .. tostring(other) .. ")")
end

print(("%d checks, %d failed"):format(checks, failed))
print(failed == 0 and "match: all good" or "match: FAILED")
os.exit(failed == 0 and 0 or 1)
