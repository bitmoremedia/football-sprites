-- match/sim/brains/a/head.lua
-- FIRST TIME (brain a, plan 81; the owner, 1 Dec 2026: "we need the cpu team
-- to also do occasional crosses and headers and volleys"; rules.md rule 3a).
-- With fixture.cpu_heads 1 a press of the kick button by one of our men while
-- the ball is in the air and coming within reach is a header or a volley,
-- exactly as a person's (match/sim/kick.lua, head.lua: the same press, the
-- same code, the same ratings; in the box toward their goal line a shot under
-- the bar, otherwise a pass to a team-mate that way or a clearance; mistimed,
-- he goes and misses). This file decides when one of our men makes that
-- press, and which way the stick is. It never moves a man or touches the
-- ball: its only output is his pad frame. Nothing is rolled.
--
-- Once a tick for the team (M.tick, after every intent has written its
-- frames, so it has the last word on the one man it picks):
--   * A man of ours in a header (p.head) has his stick let go and his button
--     up until it is over: the stick then would re-aim the ball or bend it.
--   * THE BALL IN THE AIR. While the ball is loose (or ours, being brought
--     down out of the air) and in a state to be met first time
--     (head.open), each man of both sides is timed to it IN THE AIR
--     (air_meet): the first tick, on perception's free-ball track, at
--     which the middle of the ball is between a volley's height
--     (head.volley_low over the grass) and an overhead kick's
--     (head.over_high) and he, running at his own pace from where he is
--     (perception's pace and wait, as for any ball), can be within
--     brain_a.head_reach of where it is over the grass. Of our CPU men who
--     can play it (on his feet, not just struck it), the soonest goes:
--     the man our pass is for if he can, else the one kept from the last
--     tick unless another is first_margin_ticks sooner, else the soonest
--     (ties to the lower squad index).
--   * A PERSON'S MAN: our pass to the man a person drives, or one a person
--     drives who can meet it in the air no more than brain_a.head_contest
--     ticks after our CPU man, is his: our CPU men leave it to him (his own
--     press, control.lua; as A PERSON AT THE BALL, brain.lua).
--   * WHETHER HE GOES, from where it is met and who else gets there (plan
--     81 round 2: "occasional", and only what a real player heads). AN
--     AERIAL DUEL: one of theirs can meet it in the air no more than
--     brain_a.head_contest ticks after our man; contested: that, or one of
--     theirs on it where it drops as soon:
--       their pass on its way, not where our defending third is
--         (brain_a.head_defend from our goal line): never (brain.lua THEIR
--         PASS ON ITS WAY: we respond to where it ends up);
--       one of theirs in the air head_contest ticks before him: never (he
--         cannot win it);
--       in their box: AT GOAL, when our pass (a cross) is on its way to one
--         of us or the ball is contested, it is met within
--         brain_a.head_shot_from of the middle of their goal, and a way
--         toward their goal line from there crosses it brain_a.head_inside
--         inside a post: of those, the one furthest from their keeper; else
--         in a duel ON; else he brings it down (and shoots with his foot);
--       in our box: CLEAR when contested, or their cross or ball on its way
--         into it (he would not be let go for their pass otherwise), and
--         only when he meets it in the air no later than brain_a.head_beat
--         ticks after the soonest of theirs (-4: at least 4 ticks before
--         him: a defender does not take a cross off a man arriving on it);
--       anywhere else only AN AERIAL DUEL is headed: CLEAR in our third, ON
--         in their half (to a team-mate that way who is free, nobody of
--         theirs within brain_a.head_free of him, forward first; nobody, on
--         toward their goal), CLEAR in the rest of our half. A ball nobody of
--         theirs can meet in the air he brings down (the intents as ever:
--         the ball that comes to him is his), wherever it came from.
--     Clearing: a way up the pitch, square toward the near touchline, or
--     back the way the ball came (counted best: it is then in front of him,
--     a header on his feet); never back toward our goal. Never a way toward
--     a touchline within brain_a.head_edge of him (the stick would be cut,
--     control.lua KEEP IN, and the ball sent out).
--   * HE GETS THERE FIRST. The man going runs for where it is over the grass
--     at the tick he meets it, at his real pace, like anybody else; as he
--     arrives under it (within head.near, head_lead + 2 ticks before) he
--     turns to the best way, so a header on his feet goes that way.
--   * THE PRESS, TIMED, ON HIS FEET. Every tick he asks the sim what a
--     press now would be (head.path, head.ask: the sim's own judgement),
--     from where this tick's running takes him and from where he stands
--     (both must give a kind he may use: a press on the edge of two kinds
--     could be either): first with the stick let go when he faces a way it
--     may go (a header the way he faces: no launch, as a person's press
--     with no push), then with the stick pushed (a volley, or a header over
--     a launch's height), each kept clear of the heights where a step could
--     make it a dive (EDGE_Z). A DIVING HEADER (a pushed press at a ball in
--     front in reach) only at goal in their box or clearing in our box, at
--     a ball at least waist high, and only when he cannot be under it on
--     his feet at all (no tick at which he can be within head.near of it at
--     a header's or a volley's height); an OVERHEAD KICK only at goal, in a
--     duel, from the penalty spot or nearer, and never from our own pass
--     to him. He presses the first tick it would be met (never a miss on
--     purpose) within brain_a.head_lead ticks of the contact, or (going for
--     goal or heading it on in a duel) as soon as it would be met; for a
--     shot only along a way that is on. Pressed, the press is the sim's:
--     kind, timing and where it goes.
--   * OUR CROSS TO HIM (plan 89; the owner, 2 Dec 2026, told the computer
--     headed every cross on its feet: "why doesn't the computer get the
--     variety? they 100% should"; brain_a.head_cross 1). On a side no
--     person plays for, while our cross (fixture pass_aim 1, no through
--     ball: pass_thru 0) is on its way to one of our men in their box who
--     can play it, and a way at goal is on from where it is met (choose's
--     SHOT, as above), that man is ours whoever is soonest and whoever of
--     theirs is there: he goes to HIS point (fixture pass_x, pass_y: where
--     a person's man is run; until the ball has gone past it, then where
--     it is met), not under the ball, so the first-man rule cannot walk
--     him into it. One press, always pushed, along the ways at goal (GO
--     ONE WAY, SEND IT ANOTHER when none gets him there), on the first
--     tick the sim says it is met within head_lead ticks (in a duel the
--     launch's whole look) and no sooner than brain_a.head_cross_early
--     ticks before the ball is nearest his point (perception's track: as a
--     person who times it well, so a ball put low is volleyed where it
--     comes to him). The kind is whatever the sim makes of it: a diving
--     header in front of him, an overhead kick on him, a volley below the
--     waist, a header on his feet; none of the limits on a dive or an
--     overhead kick below. Never a press that would miss. No way at goal
--     on: all as below.
--   * MY MEN WAIT FOR ME (plan 82 A; match/sim/kick.lua waits): on a side
--     a person plays for, our CPU men only ever head or volley a CLEAR met
--     in our box, and only with fixture.mates_clear 1; anything else they
--     bring down (and it is the person's). HIS OWN BALL COMING DOWN is
--     never theirs to play.
--   * HIS OWN BALL COMING DOWN (he has gathered it high): in their box with a
--     shot on, or in our box, and one of theirs within head_contest ticks of
--     him, he heads or volleys it at once (the same press); anywhere else he
--     brings it down (the on-ball choices), and a pass or shot those choices
--     would press while the ball is still up out of his foot's reach waits
--     until it is down (BROUGHT DOWN FIRST: pressed then it would be a
--     header, which he has not chosen).
-- 0 (fixture.cpu_heads): none of this; the computer's men never head or
-- volley.
--
-- Memory (state.minds[team]): air = id of our man going to meet it in the
-- air (0 = none).

local perceive = require("match.sim.perceive")
local sim_head = require("match.sim.head")
local seek = require("match.sim.seek")
local trig = require("match.sim.trig")
local dribble = require("match.sim.dribble")
local player = require("match.sim.player")
local hide = require("match.sim.hide")

local M = {}

local NONE = perceive.NONE
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local d8 = perceive.d8
local sqrt = math.sqrt
local floor = math.floor

-- What to do with the ball (kinds of the choice)
local SHOT, ON, CLEAR = 1, 2, 3

--- Is it on (fixture.cpu_heads)?
function M.on(state)
	local fc = state.cfg.fixture
	local v = fc ~= nil and fc.cpu_heads
	return type(v) == "number" and v >= 1
end

local function num(v, d)
	if type(v) == "number" and v == v then
		return v
	end
	return d
end

-- The controller driving player id (0 = his brain's).
local function driven(state, id)
	local control = state.control
	if control == nil then
		return false
	end
	for k = 1, #control do
		if control[k].player == id then
			return true
		end
	end
	return false
end

-- Does a person play for team t (MY MEN WAIT FOR ME, plan 82 A)?
local function persons(state, t)
	local control = state.control
	if control == nil then
		return false
	end
	for k = 1, #control do
		if control[k].team == t then
			return true
		end
	end
	return false
end

-- With fixture.mates_clear 1?
local function mates_clear(state)
	local v = state.cfg.fixture.mates_clear
	return type(v) == "number" and v >= 1
end

-- Can p play a ball in the air at all (on his feet and free)?
local function able(p)
	return p.role == "outfield" and not p.out and p.head == nil and p.slide == nil and p.run_back == 0
		and (p.floored or 0) <= 0 and (p.run_lock or 0) == 0
end

local EDGE_Z = 0.1 -- m: the margin a press on his feet keeps from a dive's heights (THE PRESS, TIMED)
local AIR_STEP = 3 -- ticks between the looks of air_meet's scan (then back to the first)

-- THE BALL IN THE AIR (see the header): the first tick (from the percept's
-- tick) at which man p can be within `reach` of where the ball is over the
-- grass while its middle is between lo and hi; the track index then. NONE, 0.
local function air_meet(P, p, lo, hi, reach, most, r)
	local now = P.tick - P.t0
	local last = now + most
	if last > P.tn then
		last = P.tn
	end
	local id = p.id
	local v, w, cl = P.v[id], P.wait[id], P.cool[id]
	local tx, ty, tz = P.tx, P.ty, P.tz
	local px, py = p.x, p.y
	local function at(k)
		local rel = k - now
		local z = tz[k] + r
		if rel >= cl and z >= lo and z <= hi then
			local d = d8(tx[k] - px, ty[k] - py) - reach
			return (d <= 0 and rel >= w) or d <= (rel - w) * v
		end
		return false
	end
	-- (every AIR_STEP-th tick, then back to the first that does: cost)
	local k = now + 1
	while k <= last do
		if at(k) then
			local j = k - 1
			while j > now and j > k - AIR_STEP and at(j) do
				j = j - 1
			end
			return j + 1 - now, j + 1
		end
		k = k + AIR_STEP
	end
	if last > now and at(last) then
		local j = last - 1
		while j > now and j > last - AIR_STEP and at(j) do
			j = j - 1
		end
		return j + 1 - now, j + 1
	end
	return NONE, 0
end

-- Does the ball's track get into the air band at all within `most` ticks?
local function airborne(P, lo, hi, most, r)
	local now = P.tick - P.t0
	local last = now + most
	if last > P.tn then
		last = P.tn
	end
	for k = now + 1, last do
		local z = P.tz[k] + r
		if z >= lo and z <= hi then
			return true
		end
	end
	return false
end

-- The nearest man of team t (outfield) to (x, y), m.
local function nearest(state, t, x, y)
	local squad = hide.squad(state, t)
	local players = state.players
	local best = 1e18
	for i = 1, #squad do
		local o = players[squad[i]]
		if not o.out then
			local dx, dy = o.x - x, o.y - y
			local d = dx * dx + dy * dy
			if d < best then
				best = d
			end
		end
	end
	return sqrt(best)
end

-- Is (x, y) in the penalty area at the end whose side is gs, give or take m?
local function in_box(state, gs, x, y, m)
	local geom = state.geom
	local ay = (y < 0) and -y or y
	return gs * x >= geom.penalty_area_x - m and ay <= geom.penalty_area_half_width + m
end

-- Scratch: the ways tried, best first, and their count.
local WAYS, WS = {}, {}

-- Insert way d with worth w into WAYS (best first, ties to the earlier).
local function add(n, d, w)
	local j = n + 1
	while j > 1 and WS[j - 1] < w do
		WAYS[j], WS[j] = WAYS[j - 1], WS[j - 1]
		j = j - 1
	end
	WAYS[j], WS[j] = d, w
	return n + 1
end

-- AT GOAL: the ways toward their goal line from (ax, ay) that cross it
-- head_inside inside a post, furthest from their keeper first. Returns n.
local function shot_ways(c, ax, ay)
	local state, cfg = c.state, c.cfg
	local geom = state.geom
	local gs = c.goal.side
	local gap = geom.half_length - gs * ax
	if not (gap > 0) then
		return 0
	end
	local inner = geom.goal_half_width - state.cfg.ball.radius - num(cfg.head_inside, 0.7)
	local k = state.players[state.fixture.keepers[3 - c.team]]
	local ky = k and k.y or 0
	local n = 0
	for d = 1, 8 do
		local dx = gs * DIR_X[d]
		if dx > 0.1 then
			local y = ay + DIR_Y[d] * gap / dx
			if y <= inner and y >= -inner then
				local off = y - ky
				n = add(n, d, (off < 0) and -off or off)
			end
		end
	end
	return n
end

-- ON or CLEAR: the ways from (ax, ay) for man p, best first. Never back
-- toward our goal; never toward a touchline within head_edge. A free
-- team-mate that way (the sim's own funnel: it will be a headed pass to
-- him) counts for more; `on` (heading it on) only ways up the pitch or
-- square; clearing, square only toward the near touchline or back the way
-- the ball came, and back the way it came counts for more (a cross is
-- headed back out the way it came in, the ball in front of him, on his
-- feet). Returns n.
local function ways(c, p, ax, ay, on)
	local state, cfg = c.state, c.cfg
	local s = c.s
	local edge = num(cfg.head_edge, 4)
	local free = num(cfg.head_free, 4)
	local hw = state.geom.half_width
	local b = state.ball
	local bv = sqrt(b.vx * b.vx + b.vy * b.vy)
	local n = 0
	for d = 1, 8 do
		local fx, fy = DIR_X[d], DIR_Y[d]
		local up = s * fx
		local ok = up >= -0.1
		if ok and fy ~= 0 and (fy > 0 and ay > hw - edge or fy < 0 and ay < -(hw - edge)) then
			ok = false -- (toward a touchline he is near)
		end
		local back = (bv > 0) and -(fx * b.vx + fy * b.vy) / bv or 0 -- (1: straight back the way it came)
		if ok and not on and up < 0.1 and fy * ay < 0 and back < 0.5 then
			ok = false -- (clearing square: only toward the near touchline, or back the way it came)
		end
		if ok then
			local w = 2 * up
			if not on and back > 0 then
				w = w + 1.5 * back -- (clearing: back the way it came, the ball in front of him: a header on his feet)
			end
			local q = seek.pick_funnel(state, p, fx, fy, ax, ay)
			if q ~= nil and nearest(state, 3 - c.team, q.x, q.y) >= free then
				w = w + 1.5 + 0.05 * s * (q.x - ax)
			elseif q ~= nil then
				w = w - 1 -- (to a man who is marked: a ball to them)
			end
			if on and up > 0.1 then
				-- toward the middle of their goal
				local gx, gy = c.goal.line_x - ax, -ay
				local gl = sqrt(gx * gx + gy * gy)
				if gl > 0 then
					w = w + 0.5 * (fx * gx + fy * gy) / gl
				end
			end
			n = add(n, d, w)
		end
	end
	return n
end

-- What our man meeting the ball at (ax, ay) does with it (SHOT, ON, CLEAR)
-- or nil (he leaves it: brings it down), and the ways in WAYS (n; -1 for ON
-- and CLEAR: worked out by ways() only when he is about to press).
local function choose(c, p, ax, ay, contested, duel, their_pass, our_pass)
	local state, cfg = c.state, c.cfg
	local s = c.s
	local hl = state.geom.half_length
	local depth = s * ax -- up the pitch, from halfway
	local defend = num(cfg.head_defend, 30)
	local ours = depth <= -(hl - defend)
	if their_pass and not ours then
		return nil, 0
	end
	if in_box(state, c.goal.side, ax, ay, 0) then
		-- AT GOAL: a cross of ours or a ball they are at too, close enough
		-- to the middle of their goal for a header to be a chance
		local gx = c.goal.line_x - ax
		local from = num(cfg.head_shot_from, 12)
		if (contested or our_pass) and gx * gx + ay * ay <= from * from then
			local n = shot_ways(c, ax, ay)
			if n > 0 then
				return SHOT, n
			end
		end
		if not duel then
			return nil, 0 -- (no chance on, nobody of theirs in the air with him: he brings it down)
		end
		return ON, -1
	end
	if in_box(state, -c.goal.side, ax, ay, 0) then
		if not contested and not their_pass then
			return nil, 0 -- (in our box with nobody of theirs near it: he takes it down)
		end
		return CLEAR, -1 -- (their cross or ball into our box he attacks: he would not be let go for it otherwise)
	end
	if not duel then
		return nil, 0 -- (outside the boxes only an aerial duel is headed: anything else he brings down)
	end
	if ours then
		return CLEAR, -1
	end
	if depth >= 0 then
		return ON, -1
	end
	return CLEAR, -1
end

-- Is a ball met at x (along the pitch) no further from their goal line than
-- the penalty spot? (An overhead kick at goal only from there.)
local function close(c, x)
	local geom = c.state.geom
	return geom.half_length - c.goal.side * x <= geom.half_length - geom.penalty_spot_x
end

-- Scratch: the man as a press this tick would find him (head.ask reads only
-- these: see head.lua can, able, plan), rewritten before every use.
local Q = {}
local function as_pressed(state, p, d)
	Q.id, Q.team, Q.slot, Q.role, Q.out = p.id, p.team, p.slot, p.role, p.out
	Q.head, Q.slide, Q.run_back, Q.floored, Q.run_lock = p.head, p.slide, p.run_back, p.floored, p.run_lock
	Q.watch_ticks, Q.kick_cooldown, Q.attrs = p.watch_ticks, p.kick_cooldown, p.attrs
	local dt = state.dt
	if d == 0 then
		-- the stick let go: about one more tick of the way he is going
		Q.x, Q.y, Q.dir = p.x + p.vx * dt, p.y + p.vy * dt, p.dir
	else
		local v = player.pace(state, p) * dt
		Q.x, Q.y, Q.dir = p.x + DIR_X[d] * v, p.y + DIR_Y[d] * v, d
	end
	return Q
end

-- THE PRESS, TIMED (see the header): the stick for a press now (0 = let go)
-- if one along the first n of WAYS would meet the ball within `lead` ticks;
-- nil if none. An overhead kick only at goal (what SHOT), with one of
-- theirs at it too and no further out than the penalty spot (`over`): a
-- ball dropping over his shoulder further out, or his alone, he brings
-- down.
local function press_way(c, p, n, lead, path, what, over, dive)
	local state = c.state
	local hc = state.cfg.head
	local waist = hc.waist
	local dives = false
	local function ok(kind, t, met, _, _, z)
		if kind == nil or not met or t > lead then
			return false
		end
		if kind == sim_head.OVER then
			return what == SHOT and over
		end
		if kind == sim_head.DIVE then
			return dives and z ~= nil and z >= waist
		end
		-- (a header on his feet or a volley clear of the height a step of
		-- his running could turn into a dive: a margin either side of it)
		if kind == sim_head.JUMP then
			return dives or z == nil or z >= hc.low + EDGE_Z
		end
		return dives or z == nil or z <= waist - EDGE_Z
	end
	-- on his feet first: the stick let go (a header the way he faces), then
	-- pushed (a volley, or a header over a launch's height); a dive only
	-- where it is allowed (`dive`) and nothing on his feet will do
	-- (and no kind he may not use from where he stands now either: a press
	-- on the edge between two kinds, a header and an overhead kick, could be
	-- either when it is made)
	local function sure(d, still)
		local k1, t1, m1, _, _, z1 = sim_head.ask(state, as_pressed(state, p, d), path, still and p.dir or d, still)
		if not ok(k1, t1, m1, nil, nil, z1) then
			return false
		end
		local k2, _, _, _, _, z2 = sim_head.ask(state, p, path, still and p.dir or d, still)
		return k2 == nil or k2 == k1 or ok(k2, 0, true, nil, nil, z2)
	end
	for pass = 1, dive and 2 or 1 do
		dives = pass == 2
		for j = 1, n do
			if WAYS[j] == p.dir and sure(0, true) then
				return 0
			end
		end
		for j = 1, n do
			local d = WAYS[j]
			if sure(d, false) then
				return d
			end
		end
	end
	-- GO ONE WAY, SEND IT ANOTHER (plan 85: he goes for it only the way he
	-- pushes at the press, and it goes the way pushed at the contact): no
	-- way it may go gets him to it, so he goes for it another way and, by
	-- the contact, pushes the best way it may go (mind.hw)
	if n >= 1 then
		for pass = 1, dive and 2 or 1 do
			dives = pass == 2
			for d = 1, 8 do
				if sure(d, false) then
					return d, WAYS[1]
				end
			end
		end
	end
	return nil
end

-- OUR CROSS TO HIM (plan 89, see the header): with brain_a.head_cross 1,
-- on a side no person plays for, our cross on its way (a ball to a man with
-- the point he is run to, fixture pass_aim, that is no through ball) to one
-- of our men who can play it, in their box: that man, and his squad index.
local function our_cross(c, state, fx)
	local hc = c.cfg.head_cross
	if not (type(hc) == "number" and hc >= 1) then
		return nil, 0
	end
	if fx.pass_by == 0 or fx.pass_team ~= c.team or fx.pass_to == 0 or fx.pass_aim ~= 1 or (fx.pass_thru or 0) ~= 0 then
		return nil, 0
	end
	if persons(state, c.team) then
		return nil, 0 -- (MY MEN WAIT FOR ME: a person's side is as before)
	end
	local q = state.players[fx.pass_to]
	if q == nil or q.team ~= c.team or not able(q) or driven(state, q.id) or not in_box(state, c.goal.side, fx.pass_x, fx.pass_y, 0) then
		return nil, 0
	end
	local squad = state.fixture.squads[c.team]
	for i = 1, #squad do
		if squad[i] == q.id then
			return q, i
		end
	end
	return nil, 0
end

-- OUR CROSS TO HIM, THE PRESS (plan 89): the stick for a press now along
-- one of the first n of WAYS (pushed: never let go) that the sim says
-- meets the ball within `lead` ticks and no sooner than `soon` ticks,
-- whatever kind it would be (a diving header, a header on his feet, an
-- overhead kick, a volley), from where this tick's running takes him and
-- from where he stands (both must meet it: no miss on purpose); none: GO
-- ONE WAY, SEND IT ANOTHER as in press_way. nil if nothing meets it.
local function cross_press(c, p, n, lead, soon, path)
	local state = c.state
	local function sure(d)
		local k1, t1, m1 = sim_head.ask(state, as_pressed(state, p, d), path, d, false)
		if k1 == nil or not m1 or t1 > lead or t1 < soon then
			return false
		end
		local k2, _, m2 = sim_head.ask(state, p, path, d, false)
		return k2 == nil or m2
	end
	for j = 1, n do
		local d = WAYS[j]
		if sure(d) then
			return d
		end
	end
	if n >= 1 then
		for d = 1, 8 do
			if sure(d) then
				return d, WAYS[1]
			end
		end
	end
	return nil
end

-- Press now: the button down, the stick along d (0 = let go).
local function press(f, d)
	f.mx, f.my = DIR_X[d] or 0, DIR_Y[d] or 0
	if d == 0 then
		f.mx, f.my = 0, 0
	end
	f.kick = true
	f.through = false
end

--- Once a tick for team c.team, after every intent has written its frame
-- (see the header). out[i]: the frames.
function M.tick(c, out)
	local state, mind, P, cfg = c.state, c.mind, c.P, c.cfg
	if not M.on(state) then
		mind.air = 0
		return
	end
	local fx = state.fixture
	local squad = fx.squads[c.team]
	local players = state.players
	-- a man of ours in a header: the stick let go, the button up (or, when
	-- he went for it one way to send it another, that way: GO ONE WAY, SEND
	-- IT ANOTHER, held until it is over)
	for i = 1, #squad do
		local p = players[squad[i]]
		if p.head ~= nil and not driven(state, p.id) then
			local f = out[i]
			f.mx, f.my, f.kick, f.through = 0, 0, false, false
			local w = mind.hw[i]
			if w >= 1 and w <= 8 then
				f.mx, f.my = DIR_X[w], DIR_Y[w]
			end
		elseif mind.hw[i] ~= 0 then
			mind.hw[i] = 0
		end
	end
	local b = state.ball
	if fx.pause > 0 or fx.goal_timer > 0 or fx.restart ~= nil or not sim_head.open(state) then
		mind.air = 0
		return
	end
	local hc = state.cfg.head
	local r = state.cfg.ball.radius
	local lead = floor(num(cfg.head_lead, 6))

	-- HIS OWN BALL COMING DOWN (see the header)
	if b.owner ~= 0 then
		mind.air = 0
		local p = players[b.owner]
		if p.team ~= c.team or driven(state, p.id) or p.head ~= nil or persons(state, c.team) then
			return -- (a person's side: the man on it waits for him, MY MEN WAIT FOR ME)
		end
		local i = 0
		for j = 1, #squad do
			if squad[j] == p.id then
				i = j
			end
		end
		local what, n = nil, 0
		local near = P.first_t[3 - c.team] <= num(cfg.head_contest, 6) -- (one of theirs on him)
		if in_box(state, c.goal.side, b.x, b.y, 0) and near then
			n = shot_ways(c, b.x, b.y) -- (first time; else he brings it down)
			what = (n > 0) and SHOT or nil
		elseif in_box(state, -c.goal.side, b.x, b.y, 0) and near then
			what = CLEAR
			n = ways(c, p, b.x, b.y, false)
		end
		if what ~= nil and i ~= 0 and n > 0 then
			local path = sim_head.path(state)
			local d = nil
			if path ~= nil then
				d = press_way(c, p, n, 0, path, what, close(c, b.x), false)
			end
			if d ~= nil then
				c.pad.kick_clear(mind, i) -- (no kick of the ground's on top)
				press(out[i], d)
				return
			end
		end
		-- BROUGHT DOWN FIRST: a kick of the grass (a pass, a shot) that his
		-- on-ball choice would press now, while the ball is still up out of
		-- his foot's reach, waits for it to come down (pressed now it would
		-- be a header or a volley, which he has not chosen)
		local f = i ~= 0 and out[i] or nil
		local pd = state.pads[p.slot]
		if f ~= nil and f.kick and pd ~= nil and not pd.kick and b.z > state.cfg.kick.max_contact_height then
			f.kick = false
			if mind.k_phase[i] == 2 and mind.k_t[i] == 0 then
				mind.k_phase[i], mind.k_t[i] = 1, mind.k_len[i] - 1
			elseif mind.k_phase[i] == 1 and mind.k_t[i] > 0 then
				mind.k_t[i] = mind.k_t[i] - 1
			end
		end
		return
	end
	if P.loose ~= 1 or P.tn <= 0 or (fx.shot ~= 0 and players[fx.shot].team ~= c.team) then
		mind.air = 0 -- (their shot on its way is the keeper's: nobody heads it)
		return
	end
	if fx.pass_by ~= 0 and (fx.pass_thru or 0) ~= 0 then
		-- A THROUGH BALL ON ITS WAY (plan 84): never headed or volleyed by
		-- our men (kick.lua heads), ours or theirs; its man runs on to it
		-- (go.lua). A later "world class" level would let them here.
		mind.air = 0
		return
	end
	local lo = hc.volley_low + r
	local hi = hc.over_high
	local most = floor(num(cfg.head_horizon, 90))
	if not airborne(P, lo, hi, most, r) then
		mind.air = 0
		return
	end
	local reach = num(cfg.head_reach, 1.0)
	local contest = num(cfg.head_contest, 6)
	local window = sim_head.ahead(state.cfg) -- (the most ticks before the contact a press looks: the launch's; the sim's own head.window says whether a press then is in time, plan 83)
	-- OUR CROSS TO HIM (plan 89, see the header): he goes to his point and
	-- goes for goal as a person's man would
	local oc, oi = our_cross(c, state, fx)
	if oc ~= nil then
		local ot, ok = air_meet(P, oc, lo, hi, reach, most, r)
		local ax, ay = fx.pass_x, fx.pass_y
		if ok > 0 then
			ax, ay = P.tx[ok], P.ty[ok]
		end
		local them = 3 - c.team
		local tt = NONE
		local their = hide.squad(state, them)
		for i = 1, #their do
			local o = players[their[i]]
			if able(o) then
				local t = air_meet(P, o, lo, hi, reach, most, r)
				if t < tt then
					tt = t
				end
			end
		end
		local drop = P.first_t[them]
		if tt < drop then
			drop = tt
		end
		local duel = tt <= ot + contest
		local what, n = choose(c, oc, ax, ay, drop <= ot + contest, duel, false, true)
		if what == SHOT and n > 0 then
			mind.air = oc.id
			local f = out[oi]
			-- HIS POINT: while the ball is still coming to it; once it has
			-- gone past, where it is met
			local tx, ty = ax, ay
			if (fx.pass_x - b.x) * b.vx + (fx.pass_y - b.y) * b.vy > 0 then
				tx, ty = fx.pass_x, fx.pass_y
				c.pad.go(f, oc, tx, ty, cfg.arrive_band, cfg.arrive_band)
			else
				c.pad.go(f, oc, tx, ty, 0.3, 0.3)
			end
			mind.tx[oi], mind.ty[oi] = tx, ty
			-- AS A PERSON TIMES IT: met no more than head_cross_early ticks
			-- before the ball is nearest his point (perception's track), so
			-- a ball put low is volleyed where it comes to him, not dived
			-- at while it is still high in front of him
			local now = P.tick - P.t0
			local last = now + most
			if last > P.tn then
				last = P.tn
			end
			local near, nd = now, 1e18
			for k = now + 1, last do
				local dx, dy = P.tx[k] - fx.pass_x, P.ty[k] - fx.pass_y
				local d2 = dx * dx + dy * dy
				if d2 < nd then
					near, nd = k, d2
				end
			end
			local soon = near - now - floor(num(cfg.head_cross_early, 1))
			local path = sim_head.path(state)
			if path ~= nil then
				local l = duel and window or lead
				if soon > l then
					soon = l + 1 -- (not yet: nothing is pressed)
				end
				local d, send = cross_press(c, oc, n, l, soon, path)
				if d ~= nil then
					press(f, d)
					mind.hw[oi] = send or 0
				end
			end
			return
		end
		-- (no way at goal on: as before)
	end
	-- ours: the soonest who can play it
	local to = (fx.pass_by ~= 0 and fx.pass_team == c.team) and fx.pass_to or 0
	local best, bt, bk, bi = nil, NONE, 0, 0
	local kept, kt, kk, ki = nil, NONE, 0, 0
	local mine, mt, mk, mi = nil, NONE, 0, 0
	for i = 1, #squad do
		local p = players[squad[i]]
		if able(p) and not driven(state, p.id) and not (p.kick_cooldown > 0 and b.last_touch == p.id) then
			local t, k = air_meet(P, p, lo, hi, reach, most, r)
			if t < bt then
				best, bt, bk, bi = p, t, k, i
			end
			if p.id == mind.air and t < NONE then
				kept, kt, kk, ki = p, t, k, i
			end
			if p.id == to and t < NONE then
				mine, mt, mk, mi = p, t, k, i
			end
		end
	end
	if mine ~= nil then
		best, bt, bk, bi = mine, mt, mk, mi
	elseif kept ~= nil and not (bt + num(cfg.first_margin_ticks, 6) <= kt) then
		best, bt, bk, bi = kept, kt, kk, ki
	end
	if best == nil then
		mind.air = 0
		return
	end
	-- A PERSON'S MAN (see the header): our pass to the man a person drives,
	-- or a person's man who meets it in the air about as soon: it is his
	for i = 1, #squad do
		local p = players[squad[i]]
		if driven(state, p.id) and able(p) then
			local t = air_meet(P, p, lo, hi, reach, most, r)
			if (p.id == to and t < NONE) or t <= bt + contest then
				mind.air = 0
				return
			end
		end
	end
	-- theirs: the soonest in the air, and on it where it drops
	local them = 3 - c.team
	local tt = NONE
	local their = hide.squad(state, them)
	for i = 1, #their do
		local o = players[their[i]]
		if able(o) then
			local t = air_meet(P, o, lo, hi, reach, most, r)
			if t < tt then
				tt = t
			end
		end
	end
	if tt + contest < bt then
		mind.air = 0 -- (one of theirs is there well before him: he cannot win it)
		return
	end
	local drop = P.first_t[them]
	if tt < drop then
		drop = tt
	end
	local contested = drop <= bt + contest
	local their_pass = fx.pass_by ~= 0 and fx.pass_team == them and dribble.no_cut(state.cfg)
	local ax, ay = P.tx[bk], P.ty[bk]
	local duel = tt <= bt + contest -- (an aerial duel: one of theirs meets it in the air about as soon)
	local what, n = choose(c, best, ax, ay, contested, duel, their_pass, to ~= 0)
	if what ~= nil and persons(state, c.team) and not (what == CLEAR and mates_clear(state) and in_box(state, -c.goal.side, ax, ay, 0)) then
		what = nil -- MY MEN WAIT FOR ME: on a person's side only a clearance in our box (he brings anything else down)
	end
	if what == nil or n == 0 or (what == CLEAR and tt < bt - num(cfg.head_beat, -4)) then
		mind.air = 0 -- (clearing: one of theirs meets it in the air first, he leaves it to drop)
		return
	end
	mind.air = best.id
	local f = out[bi]
	-- HE GETS THERE FIRST: he runs for it
	c.pad.go(f, best, ax, ay, 0.3, 0.3)
	mind.tx[bi], mind.ty[bi] = ax, ay
	-- THE PRESS, TIMED
	if bt > window + 2 then
		return
	end
	if n < 0 then
		n = ways(c, best, ax, ay, what == ON)
	end
	local path = sim_head.path(state)
	if path == nil or n == 0 then
		return
	end
	local l = lead
	if tt <= bt + contest and what ~= CLEAR then
		l = window -- (contested in the air, going for goal or on: as soon as he would meet it)
	end
	-- THE DIVE (see the header): at goal in their box or clearing in ours,
	-- and only when he cannot be under it on his feet
	local dive = false
	if (what == SHOT and in_box(state, c.goal.side, ax, ay, 0)) or (what == CLEAR and in_box(state, -c.goal.side, ax, ay, 0)) then
		local near = hc.near
		local top = hc.low + hc.over + hc.jump_height + 0.9 -- (as high as his head gets in a jump, about)
		dive = air_meet(P, best, hc.low, top, near, most, r) >= NONE and air_meet(P, best, lo, hc.waist, near, most, r) >= NONE
	end
	local d, send = press_way(c, best, n, l, path, what, duel and to == 0 and close(c, ax), dive)
	if d ~= nil then
		press(f, d)
		mind.hw[bi] = send or 0
	elseif d == nil and WAYS[1] ~= nil and WAYS[1] ~= best.dir and bt <= lead + 2 then
		-- FACE IT: he turns to the way it is to go as he arrives under it,
		-- so the header on his feet goes that way
		local dx, dy = ax - best.x, ay - best.y
		if dx * dx + dy * dy <= hc.near * hc.near then
			c.pad.stick(f, WAYS[1])
		end
	end
end

return M
