-- match/sim/head.lua
-- FIRST TIME: headers and volleys (plan 68; the owner, 29 Nov 2026: "this is
-- actually just a first time ball in air moment so can cover both heades and
-- volleys").
--
-- ONE PRESS of the kick button, by a person (or, with fixture.cpu_heads 1, by
-- a brain on the same pad: plan 81, kick.lua), while the ball is in the air
-- and coming within reach. There is no tap or hold: the rest of the press does
-- nothing. Plan 85 (the owner, 1 Dec 2026: "we need headers and volleys to
-- only go in the direction I am pressing when contact is made ... players
-- should only ever dive to meet the ball in the direction I am pushing"):
--   * HE GOES FOR IT ONLY THE WAY PUSHED AT THE PRESS (no push: the way he
--     faces, and he does not move): every movement to meet it, the launch,
--     a leap, a step to a volley, getting to an overhead kick, is along that
--     one of the 8 ways, never at an angle to it; and he meets only a ball
--     whose path comes within head.reach_side of that line (M.reach). No
--     push: only a ball that comes onto him where he stands.
--   * THE BALL GOES THE WAY PUSHED AT THE CONTACT (M.step): the stick as it
--     is on the tick he meets it; let go by then, the way he went for it.
--     (Until plan 85 it went the way pushed at the press, a push up to
--     head.aim_ticks later still counting, and he was thrown straight at the
--     ball at any angle.)
-- After the contact the stick never aims: it curls the ball once it has been
-- struck: for head.curl_ticks from the contact, not only the aftertouch's own
-- few (he presses before the contact, so he cannot be as quick on it as after
-- a kick), a hold of head.curl_full_ticks giving the whole of a kick's curl.
--
-- THE CONNECTION WINDOW (plan 83; the owner, 1 Dec 2026: "reduce the
-- 'connection window' to make it feel more like I really had to time it
-- well"; one number, head.window, for every header and volley, a person's
-- and the computer's alike; the knob a level of difficulty will move). ONE
-- MOMENT (round 2: the run of presses that meet the ball has no hole in
-- it): the press is timed against where the ball comes nearest him, from
-- where he stands. It is EARLY when it comes more than head.window ticks
-- before the last press that still gets him there (a ball that comes to
-- his head: before it gets there; one that passes further off, in the
-- launch's zone: before the last moment a full launch still reaches it).
-- Early is the MISS below (he goes and misses). From then on he meets it
-- in whatever way is still on, a launch at it (as far as THE HORIZON,
-- M.ahead: the dive reaches as far whatever the window), a leap, on his
-- feet, an overhead kick or a volley, until it has gone past him. A ball
-- he has taken out of the air on his body is headed at once only within
-- head.window ticks of taking it (below): later the press is late, and
-- not his header. (A ball that never comes in the air at all near him:
-- a press on his feet within head.window ticks of the contact, a launch
-- or a leap within head.window ticks of the last moment it still gets him
-- there.)
-- WHICH ONE is read off the ball's own path (the real ball model run forward
-- from now, look()): how high it is where it is nearest him in the next
-- head.window ticks, and whether it is IN FRONT OF HIM. Headers are only for a
-- ball in front (the owner, 29 Nov 2026: "anyhing on or behind a player should
-- be a vooley or over head kick"). In front: it is head.front or more ahead of
-- him along the way pushed (no push: the way he faces) where it is nearest,
-- or comes in to him from there.
--   DIVE    a DIVING HEADER: THE LAUNCH (the owner, 29 Nov 2026: "I need to
--           feel like I can launch forwards with perfect directional timig").
--           Pushing, with the ball in THE ZONE in front of him: a strip
--           from head.front ahead of him out to dive_reach along the way
--           pushed, head.reach_side either side of it, from the waist to
--           dive_high. He is thrown along the way pushed (plan 85; until
--           then straight at the ball, at any angle), at up to dive_speed,
--           to the first place on his line he can get to in time. A ball too
--           low to volley from there and further off is dived at down to
--           dive_low.
--   JUMP    a HEADER on his feet: in front, at head height (head.low) and up,
--           coming onto him, and no launch: not pushing, or pushing away from
--           it, or no time for one. Or over dive_high, as high as a small jump
--           gets him (he leaps to it, head.jump_speed at the most).
--   OVER    an OVERHEAD KICK: waist and up (to head.over_high), on him or
--           behind. He goes over backwards, boots up to it and leading the way
--           pressed, head under.
--   VOLLEY  below the waist (its bottom above head.volley_low: lower, it is an
--           ordinary kick), in front, on him or behind: he steps to it and
--           volleys.
--   A ball not coming onto him (nearest more than head.near away) is lunged
--   for: in front a dive, else a leap or a volley; not in front a volley or
--   an overhead kick, if it is near enough.
--   MISS    it comes that near but not in time (pressed up to
--           head.early_ticks early), or has gone past, or (plan 85) it does
--           not come to his line but passes in front of him within the
--           launch's reach: he goes for it all the same, the way pushed and
--           the way its height says, and does not touch it. No push: only
--           for a ball near him, on his feet.
--   Anything else is not his: the button is kick.lua's as ever.
-- A ball he OWNS and is still bringing down out of the air (gathered high) is
-- headed at once, if the press comes within head.window ticks of his taking
-- it out of the air (p.up_t, set by dribble.lua; plan 83). Later the press
-- is late: not his header, the button is kick.lua's.
-- A ball he is KEEPING UP (dribble.lua KEEPIE-UPPIES; the owner, 10 Dec 2026:
-- "if they press shoot then volley [it] the direction they are facing ...
-- it can then wait a bit longer for the ball to fall in to a natural volley
-- position (unless it is already at one) before striking it, and if the
-- player applies curl after that ... it acts like a normal shot and locks
-- in the player in their position and applies that curl to the way the
-- player was facing at the time of pressing shoot") is his first-time ball
-- whenever he presses, once it is off the grass (head.volley_low): always a
-- VOLLEY, the way he FACES at the press, exactly (not one of the 8 ways,
-- and whatever the stick does then or later). A ball below his waist is
-- struck at once. A higher one he lets drop: its lift is gone, it falls at
-- its own weight and comes across to in front of his foot
-- (dribble.carry_distance ahead of him) as it does, and he strikes it as
-- its underside comes down to dribble.juggle_volley. He stands where he is
-- from the press on. The strike is his shot's own (kick.strike, the power
-- kick; the owner: "make the curl window match a normal shot also it needs
-- to have the power of a normal shot too"): its power and its flight from
-- where he stands, its curl (the stick in aftertouch.window_ticks of the
-- contact, from the line he faced), and he stands and watches it go as
-- after a shot. Never a pass.
--
-- WHAT IT DOES is judged where the ball is met:
--   * SHOT: the ball is inside the penalty area of the goal he attacks and the
--     way pressed is toward that goal line (straight or a forward diagonal).
--     Exactly along the way pressed, head.shot_speed; with the foot as hard as
--     he strikes a shot (his shooting, kick.launch_speed, x volley_power; the
--     owner, 29 Nov 2026: "the same power as a shot for that player"). A header comes to the goal line at head.shot_drop of
--     the height it was met at; with the foot it comes there at volley_base +
--     volley_share of it. Never over the bar.
--   * PASS: anywhere else (and in that area with the way pressed square or
--     back: it could not be on target), a team-mate inside the pass's funnel
--     of the way pressed and within pass.range (seek.pick_funnel): to his
--     feet, struck as a pass (the "kick" event's `to`), so he is brought to
--     it. No aftertouch, as any ball played to a man. Team match only.
--   * CLEAR: nobody there: the way pressed, head.clear_speed (with the foot
--     the same shot's speed) and head.clear_rise up, with aftertouch.
--
-- THE RATINGS: heading for the two headers, volley for the volley and the
-- overhead kick. How hard (a header, and any pass), as a share of a 10's
-- speeds (head.power_1, power_5); and how true. A volley or overhead kick that
-- is no pass goes as hard as his shot, so the volley rating is how true. NOTHING IS ROLLED (AGENTS.md section 2): a 10 sends
-- it exactly along the way it was aimed; a lower rating leaves some of the
-- ball's own sideways movement in it (head.accuracy_1, accuracy_5: the share
-- he takes out), the same every time for the same ball. A shot whose way
-- pressed was inside the posts is never carried outside them.
--
-- THE BODY is one solid piece, as the keeper's: from his feet (p.x, p.y,
-- p.feet_z) to his head (p.hand_x, p.hand_y, p.hand_z, the middle of the end
-- sphere; the keeper's names, so the view draws both the same way). In the
-- volley he stays on his feet, leaning back as he strikes it.
-- A dive and an overhead kick: to the ball, then down under head.gravity,
-- head.down_ticks on the grass, head.rise_ticks getting up. Until it is over
-- his pad neither moves nor kicks (world.step 4 runs head.move in place of
-- player.step, kick.step runs head.step in place of his foot). He gathers
-- nothing meanwhile and his body stops nothing.
--
-- State: p.head, only there while it lasts (absent = not):
--   kind 1 jump, 2 dive, 3 overhead, 4 volley; t ticks since the press; n the
--   tick he meets the ball; m ticks his jump takes up, or his turn over in an
--   overhead kick; dir the way pressed; met 1 if he is in time, 0 a miss; hit
--   0, or the tick (of t) he met it; x, y the unit way his body's axis points
--   on the grass (feet to head); mx, my the unit way he is thrown; v m/s along
--   it; nd, nk always 0 (the late push, gone in plan 85); z the height his head (an overhead kick: his feet; a jump: how high
--   he jumps) is at the ball; s, c his axis (sideways, up); vz; ph 1 going to
--   the ball, 2 falling, 3 down (or landed), 4 getting up; k ticks in ph;
--   mu 1 = the computer's man of a person's side clearing it (below; absent
--   in a snapshot from before: 0).
-- MY MEN WAIT FOR ME (plan 82 A, kick.waits): a press by the computer's man
-- of a side a person plays for is a header or a volley only when he meets
-- the ball in his own penalty area and fixture.mates_clear is 1, and then
-- it is struck as a CLEAR whoever is that way: never at goal, never on to a
-- man.
-- Events: "head" { player, touch, dive, miss } at the press (miss: it will not
-- be met); the "kick" event with header "shot", "pass" or "clear" and touch
-- when he meets it; "miss" { player, kind "head" } if he never does. touch:
-- "header" | "diving" | "overhead" | "volley".

local trig = require("match.sim.trig")
local vec = require("match.sim.vec")
local attrs = require("match.sim.attrs")
local events = require("match.sim.events")
local ball = require("match.sim.ball")
local dribble = require("match.sim.dribble")
local seek = require("match.sim.seek")
local player = require("match.sim.player")

local M = {}

local sqrt = math.sqrt
local ceil = math.ceil
local whole = vec.whole
local clamp = vec.clamp

M.JUMP, M.DIVE, M.OVER, M.VOLLEY = 1, 2, 3, 4
M.TOUCH = { "header", "diving", "overhead", "volley" }
M.SHOT, M.PASS, M.CLEAR = "shot", "pass", "clear"
M.STYLE = "header" -- the "kick" event's style for a shot or a clearance

-- The axis a diving body has at the ball: all but level, head a little up.
local LEVEL_S, LEVEL_C = 0.984375, 0.176
-- An overhead kick's at the ball: on his back, feet over his head.
local BACK_S, BACK_C = 0.8, -0.6
-- How far a volley leans back as he strikes it (sideways share of his axis).
local VOLLEY_LEAN = 0.5

-- Scratch (rewritten before every read): the ball's path from now, its middle.
local scratch = { ball = ball.new(), events = {}, players = {} }
local PX, PY, PZ = {}, {}, {}
local PF = {} -- (plan: how far in front of him it is then)
local PS = {} -- (plan: how far off his line, either side)

-- His body's length between its two end middles, and the end's radius.
local function body(cfg)
	local r = cfg.player.body_radius
	local len = cfg.player.body_height - 2 * r
	if not (len > 0) then
		len = 0
	end
	return len, r
end

-- A free kick (plan 69, match/sim/free_kick.lua, which this file cannot load:
-- it loads kick.lua): is the ball dead for one?
local function fk_dead(state)
	return state.free_kick ~= nil and state.free_kick.stage ~= "taken"
end

-- Is p a man in its wall, still standing in it?
local function in_wall(state, p)
	local fk = state.free_kick
	if fk == nil or not (fk.hold > 0) then
		return false
	end
	for i = 1, #fk.wall do
		if fk.wall[i] == p.id then
			return true
		end
	end
	return false
end

--- Is the ball in a state anybody may meet it first time in?
function M.open(state)
	local b = state.ball
	if b.held_by ~= 0 or b.in_goal ~= 0 or state.penalty ~= nil or fk_dead(state) or state.cfg.head == nil then
		return false
	end
	local fx = state.fixture
	if fx ~= nil and (fx.restart ~= nil or (fx.out_wait or 0) > 0 or (fx.goal_timer or 0) > 0) then
		return false
	end
	if b.owner == 0 and state.sandbox ~= nil and (state.sandbox.reset_timer or 0) > 0 then
		return false
	end
	if b.owner ~= 0 then
		if b.z > state.cfg.kick.max_contact_height then
			return true
		end
		-- (KEEPIE-UPPIES, dribble.lua: the ball he is keeping up is his first-time
		-- ball however low, once it is off the grass)
		local o = state.players[b.owner]
		return o ~= nil and o.id == b.owner and (o.jug or 0) > 0 and b.z >= state.cfg.head.volley_low
	end
	return b.z > 0 or b.vz > 1
end

--- THE HORIZON: the most ticks from a press to the ball a press looks at:
-- the timing window, or the longest launch (a dive at head.dive_speed out to
-- the far end of the zone, head.dive_reach), whichever is longer. The launch
-- reaches as far as it ever did, whatever the window (plan 83).
function M.ahead(cfg)
	local hc = cfg.head
	local w = whole(hc.window, 1)
	local len = body(cfg)
	local far = hc.dive_reach - (len * LEVEL_S + hc.dive_meet)
	local per = hc.dive_speed / cfg.sim.hz
	if far > 0 and per > 0 then
		local k = whole(far / per, 0)
		if k * per < far then
			k = k + 1
		end
		if k > w then
			w = k
		end
	end
	return w
end

--- Run the ball forward: PX, PY, PZ[0..n], its middle k ticks from now.
-- Returns n. (Until it meets the frame, a net or a wall: after that nobody can
-- say from here.)
local function look(state)
	local cfg = state.cfg
	local b, sb = state.ball, scratch.ball
	sb.x, sb.y, sb.z = b.x, b.y, b.z
	sb.vx, sb.vy, sb.vz = b.vx, b.vy, b.vz
	sb.spin, sb.lift = b.spin, b.lift
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang
	sb.fly_dn, sb.fly_drop = b.fly_dn, b.fly_drop
	sb.bend, sb.bend_i, sb.bend_n, sb.bend_late = b.bend, b.bend_i, b.bend_n, b.bend_late
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by, sb.owner = 0, 0, 0, 0, 0
	scratch.cfg, scratch.geom, scratch.dt, scratch.tick = cfg, state.geom, state.dt, state.tick
	local r = cfg.ball.radius
	local n = whole(cfg.head.early_ticks, 1)
	local w = M.ahead(cfg)
	if n < w then
		n = w
	end
	PX[0], PY[0], PZ[0] = sb.x, sb.y, sb.z + r
	for k = 1, n do
		events.clear(scratch)
		if not ball.step(scratch) or sb.rebound ~= 0 or sb.in_goal ~= 0 then
			return k - 1
		end
		PX[k], PY[k], PZ[k] = sb.x, sb.y, sb.z + r
	end
	return n
end

-- The jump: ticks up, for a ball n ticks away (a near one is met going up, or
-- at the top; a far one at the top, the jump begun later).
local function jump_rise(hc, n)
	return clamp(n, 5, whole(hc.jump_ticks, 5))
end

-- The share of the jump's height he has at tick t of it.
local function jump_share(t, n, m)
	local from = (n > m) and n - m or 0
	local u = (t - from - m) / m
	if t <= from or u >= 1 then
		return 0
	end
	return 1 - u * u
end

--- HE GOES FOR IT ONLY THE WAY PUSHED (plan 85): how far a ball may be
-- either side of the line he goes along and still be his (head.reach_side,
-- never below 0).
function M.reach(hc)
	local r = hc.reach_side
	if not (type(r) == "number" and r > 0) then
		return 0
	end
	return r
end

--- What a press by player p, pointing `dir`, would be now, on the path look()
-- has just run (n of it). Returns the kind or nil, the ticks to the ball and
-- whether it will be met; the place of the ball then.
-- push: the stick is pushed (dir is the way); no push: dir is the way he faces.
local function plan(state, p, n, dir, push)
	local cfg = state.cfg
	local hc = cfg.head
	local dt = state.dt
	local len, r = body(cfg)
	local stand = len + r -- the height of his head's middle, standing
	local low = hc.volley_low + cfg.ball.radius
	local ax, ay = trig.dir_vec(dir)
	local side = M.reach(hc) -- (HE GOES FOR IT ONLY THE WAY PUSHED: the ball within this of his line)
	local window = whole(hc.window, 1)
	if window > n then
		window = n
	end
	local horizon = M.ahead(cfg)
	if horizon > n then
		horizon = n
	end
	-- THE CONNECTION WINDOW (plan 83) for the launch and the leap: the press
	-- comes no more than head.window ticks before the latest press that
	-- would still get him there (`need`: the fewest ticks it takes at its
	-- fastest). Earlier, it is mistimed (3. below). Everything else: within
	-- `window` ticks of the contact.
	local open -- (ONE MOMENT below: the press is not early, everything still on counts)
	local function timed(k, need)
		if open then
			return true
		end
		if not (need > 0) then
			need = 0
		end
		return k - need <= window
	end
	-- (all of it from where he is at the press: his run ends there, and he goes
	-- to the ball from there)

	local function top(k) -- the highest ball his head gets to k ticks from now
		return stand + hc.over + hc.jump_height * jump_share(k, k, jump_rise(hc, k))
	end

	-- (in front of him and on his line: along the way pushed, no push the
	-- way he faces; PF how far along it, PS how far off it either side)
	local near2 = hc.near * hc.near
	local function front(dx, dy) -- how far in front of him
		return dx * ax + dy * ay
	end
	for k = 0, n do
		local dx, dy = PX[k] - p.x, PY[k] - p.y
		PF[k] = dx * ax + dy * ay
		local q = dx * ay - dy * ax
		PS[k] = (q < 0) and -q or q
	end
	local function online(k)
		return PS[k] <= side
	end
	if state.ball.owner == p.id then
		-- his own, coming down under control: headed at once, but only within
		-- the window of taking it out of the air (later, the press is late:
		-- the ordinary kick's, once it is down)
		if not (state.tick - (p.up_t or -1e9) <= window) then
			return nil
		end
		local kind = M.OVER
		if PZ[0] < hc.waist then
			kind = M.VOLLEY
		elseif PF[0] >= hc.front then
			kind = M.JUMP
		end
		return kind, 0, true, PX[0], PY[0], PZ[0]
	end

	-- THE LAUNCH (see DIVE in the header): the best place in the zone, from
	-- height lo up, that he can be thrown to in time; or nil
	local least = whole(hc.dive_min_ticks, 1)
	local lead = len * LEVEL_S + hc.dive_meet -- his head is this far ahead of his feet at the ball
	-- (in the launch's reach: on his line, from head.front to dive_reach ahead)
	local function inreach(k)
		return PF[k] >= hc.front and PF[k] <= hc.dive_reach and PS[k] <= side
	end
	local function launch(lo)
		if not push then
			return nil -- (no push: no launch, he meets only what comes onto him)
		end
		for k = least, horizon do
			local z = PZ[k]
			if z >= lo and z <= hc.dive_high and inreach(k) then
				-- thrown along his line only, as far as its place along it
				local go = PF[k] - lead
				local full = hc.dive_speed * dt * k
				local need = least
				if go > hc.dive_speed * dt * least then
					need = go / (hc.dive_speed * dt) -- (the fewest ticks a full launch takes there)
				end
				if go <= full and timed(k, need) then
					return k -- (the first place on his line he can be thrown to in time)
				end
			end
		end
		return nil
	end

	-- 1. onto him: where it is nearest him, in the air, inside the window
	-- (onto(limit): within `limit` ticks)
	local function onto(limit)
	local bd, bk, from, fk, fd = 1e18, -1, nil, 0, 0
	local jd, jk = 1e18, -1 -- (the same, of the places in front of him his head gets to)
	local dd, dk = 1e18, -1 -- (and a dive)
	local od, ok = 1e18, -1 -- (of those his boots get to over him)
	local vd, vk = 1e18, -1 -- (of those low enough to volley)
	for k = 0, limit do
		local z = PZ[k]
		if z > low and online(k) then
			local dx, dy = PX[k] - p.x, PY[k] - p.y
			local d2 = dx * dx + dy * dy
			if from == nil and d2 <= near2 then
				from = PF[k] -- how far in front of him it comes in to him
				fk, fd = k, sqrt(d2)
			end
			if d2 < bd then
				bd, bk = d2, k
			end
			if z >= hc.low and z <= top(k) and PF[k] >= hc.front and d2 < jd then
				jd, jk = d2, k
			end
			if z >= hc.waist and z <= hc.dive_high and PF[k] >= hc.front and d2 < dd then
				dd, dk = d2, k
			end
			if z >= hc.waist and z <= hc.over_high and d2 < od then
				od, ok = d2, k
			end
			if z < hc.waist and d2 < vd then
				vd, vk = d2, k
			end
		end
	end
	if bk >= 0 and bd <= near2 then
		local z = PZ[bk]
		local f = PF[bk]
		local ahead = f >= hc.front or (from >= hc.front and f >= -hc.behind)
		local kind = nil
		if z < hc.waist then
			kind, bk = M.VOLLEY, vk
		elseif ahead then
			local away = (PX[bk] - p.x) * ax + (PY[bk] - p.y) * ay < -hc.behind
			local k = (push and not away) and launch(hc.waist) or nil
			if k ~= nil then
				kind, bk = M.DIVE, k
			elseif z >= hc.low then
				if jk >= 0 and jd <= near2 then
					kind, bk = M.JUMP, jk
				end
			else
				if dk >= 0 and dd <= near2 then
					kind, bk = M.DIVE, dk
				end
				if kind ~= nil and fd > sqrt(bd) + 0.5 and PF[fk] >= hc.front and PZ[fk] <= hc.dive_high then
					bk = fk -- coming straight at him: he goes to meet it, before it is on top of him
				end
			end
		elseif ok >= 0 and od <= near2 then
			kind, bk = M.OVER, ok
		end
		if kind ~= nil then
			return kind, bk
		end
	end
	return nil
	end
	-- ONE MOMENT (plan 83 round 2: no hole in the run of presses that meet
	-- it): the moment is where the ball comes nearest him, `kn` ticks from
	-- now and `dn` from him (from his body standing: a ball over his head
	-- is that much further), in the air, from where he stands (the press
	-- stops him). The press is early when it comes more than head.window
	-- ticks before the last press that still gets him there (`need`: the
	-- ticks a full launch takes out to where it passes, none for a ball that
	-- comes within his head's reach): it is mistimed (3. below). From then on he meets it
	-- in whatever way is still on, over the whole path (`open`).
	local kn, dn = nil, 1e18
	if push then
		-- (pushed: the moment is where the ball first comes to his line, from
		-- just behind him out to the launch's reach, and how far along it)
		for k = 0, n do
			if PZ[k] > low and PZ[k] <= hc.over_high and PS[k] <= side and PF[k] >= -hc.near and PF[k] <= hc.dive_reach then
				kn, dn = k, (PF[k] > 0) and PF[k] or 0
				break
			end
		end
	end
	if kn == nil then
		dn = 1e18
		local reach = stand + hc.over -- (the highest his head gets without a jump)
		for k = 0, n do
			if PZ[k] > low and PZ[k] <= hc.miss_high then
				local dx, dy = PX[k] - p.x, PY[k] - p.y
				local ez = PZ[k] - reach
				if not (ez > 0) then
					ez = 0
				end
				local d2 = dx * dx + dy * dy + ez * ez -- (from his body: over his head counts as further)
				if d2 < dn then
					kn, dn = k, d2
				end
			end
		end
		dn = sqrt(dn)
	end
	open = false
	if kn ~= nil then
		local need = (dn - lead) / (hc.dive_speed * dt) -- (a full launch's ticks out to it; none for a ball that comes to his head)
		if not (need > 0) then
			need = 0
		end
		if kn - need > window then
			kn = -1 -- (early)
		else
			open = true
		end
	end
	if kn ~= -1 then
		local kind, k = onto(open and n or window)
		if kind ~= nil then
			return kind, k, true, PX[k], PY[k], PZ[k]
		end
	end

	-- 2. with a launch, or on his feet (or over them), or a low launch (not
	-- when it is early)
	local far = 1.5 * hc.near
	if kn ~= -1 then
		do
			local k = launch(hc.waist)
			if k ~= nil then
				return M.DIVE, k, true, PX[k], PY[k], PZ[k]
			end
		end
		-- (a leap or a step: along his line only, and only when pushed;
		-- no push, he stays where he is)
		local go = push and 1 or 0
		for k = 3, horizon do
			local dx, dy = PX[k] - p.x, PY[k] - p.y
			local d = sqrt(dx * dx + dy * dy)
			local z = PZ[k]
			local f = PF[k]
			local soon = open or k <= window -- (a step to it: within the window; a leap, as a launch)
			if not online(k) then
				-- (off his line: not his)
			elseif f >= hc.front then
				if z >= hc.low then
					if z <= top(k) and f - 0.5 <= go * hc.jump_speed * dt * k and timed(k, (f - 0.5) / (hc.jump_speed * dt)) then
						return M.JUMP, k, true, PX[k], PY[k], z
					end
				elseif not soon then
					-- (beyond the window: only a leap)
				elseif z > low and z < hc.waist then
					if f - hc.foot - 0.3 <= go * hc.volley_speed * dt * k then
						return M.VOLLEY, k, true, PX[k], PY[k], z
					end
				end
			elseif d <= hc.near and soon then
				-- (on him or behind: he does not go back for it, it comes to him)
				if z > low and z < hc.waist then
					return M.VOLLEY, k, true, PX[k], PY[k], z
				elseif z >= hc.waist and z <= hc.over_high then
					return M.OVER, k, true, PX[k], PY[k], z
				end
			end
		end
		do
			local k = launch(hc.dive_low)
			if k ~= nil then
				return M.DIVE, k, true, PX[k], PY[k], PZ[k]
			end
		end
	end

	-- 3. too early or too late: the place it comes nearest him, in the air
	local early = whole(hc.early_ticks, 0)
	local bd, bk = 1e18, -1
	for k = 0, (early < n) and early or n do
		if PZ[k] > low and PZ[k] <= hc.miss_high then
			local dx, dy = PX[k] - p.x, PY[k] - p.y
			local d2 = dx * dx + dy * dy
			if d2 < bd then
				bd, bk = d2, k
			end
		end
	end
	if bk < 0 then
		return nil
	end
	local z = PZ[bk]
	local f = front(PX[bk] - p.x, PY[bk] - p.y)
	local kind
	-- (in front, within the launch's reach of him: he goes, the way pushed,
	-- and misses; further off it is nobody's press)
	local zone = f >= hc.front and bd <= hc.dive_reach * hc.dive_reach
	if not push then
		-- (no push: on his feet where he stands, only for a ball near him)
		if bd > far * far then
			kind = nil
		elseif z < hc.waist then
			kind = M.VOLLEY
		else
			kind = (f >= hc.front) and M.JUMP or M.OVER
		end
	elseif z < hc.waist then
		kind = (bd <= far * far) and M.VOLLEY or (zone and z >= hc.dive_low) and M.DIVE or nil
	elseif f >= hc.front then
		kind = zone and ((z > hc.dive_high) and M.JUMP or M.DIVE) or nil
	else
		kind = (bd <= far * far) and M.OVER or nil
	end
	return kind, whole(hc.window, 1), false, PX[bk], PY[bk], z
end

-- May p head at all (on his feet, free, an outfield man in the match)?
local function able(p)
	return p.role == "outfield" and not p.out and p.head == nil and p.slide == nil and p.run_back == 0 and (p.floored or 0) <= 0 -- (nor a man in a sliding tackle, plan 77)
		and (p.run_lock or 0) == 0 and p.watch_ticks == 0
end

-- The ball he has just struck himself, still on its way out.
local function his_own_kick(state, p)
	local b = state.ball
	return p.kick_cooldown > 0 and b.last_touch == p.id and b.rebound == 0 and b.owner ~= p.id
end

local function can(state, p, n, dir, push)
	local b = state.ball
	if not able(p) or in_wall(state, p) or (b.owner ~= 0 and b.owner ~= p.id) or his_own_kick(state, p) or dribble.cut_off(state, p) then
		return nil
	end
	return plan(state, p, n, dir, push)
end

--- Team match (control.lua): whose header a press by the person driving
-- player `id` of `team` is. He himself, if he can meet the ball; else the
-- team-mate who meets it soonest (ties: the lower squad index); else he
-- himself if he would go for it and miss; else the team-mate who would go
-- for it and miss nearest it (plan 83 round 2: too early is always he goes
-- and misses). 0: it is no header.
-- dir: the way the person's stick is (0: each man the way he faces).
function M.who(state, team, id, dir)
	if not M.open(state) then
		return 0
	end
	local players = state.players
	local n = look(state)
	local push = dir >= 1 and dir <= 8
	local kind, _, met = can(state, players[id], n, push and dir or players[id].dir, push)
	if kind ~= nil and met then
		return id
	end
	local best, bt = 0, 1e18
	local miss, md = 0, 1e18 -- (plan 83 round 2: nobody meets it, the man it comes nearest goes and misses)
	local squad = state.fixture.squads[team]
	for i = 1, #squad do
		local p = players[squad[i]]
		if p.id ~= id then
			local qk, t, m, x, y = can(state, p, n, push and dir or p.dir, push)
			if qk ~= nil and m and t < bt then
				best, bt = p.id, t
			elseif qk ~= nil and not m and x ~= nil then
				local d2 = (x - p.x) * (x - p.x) + (y - p.y) * (y - p.y)
				if d2 < md then
					miss, md = p.id, d2
				end
			end
		end
	end
	if best ~= 0 then
		return best
	end
	if kind ~= nil then
		return id
	end
	return miss
end

--- What a press by player p would be this moment, the stick as it is: kind (nil
-- = not his), ticks to the ball, whether he would meet it, the middle of the
-- ball where he would. For the practice picture (match/view/strike_zone.lua):
-- it changes nothing.
function M.probe(state, p)
	if not M.open(state) then
		return nil
	end
	local pad = state.pads[p.slot]
	local push = pad ~= nil and pad.dir >= 1 and pad.dir <= 8
	return can(state, p, look(state), push and pad.dir or p.dir, push)
end

--- For a brain choosing its press (plan 81, brains/a/head.lua): the ball's path
-- from now, run forward on the scratch copy as a press would (look). Returns
-- n, to hand to M.ask; nil when the ball is in no state to be met first time.
-- Each call rewrites the scratch, so M.ask reads the last one. Changes nothing.
function M.path(state)
	if not M.open(state) then
		return nil
	end
	return look(state)
end

--- What a press by player p with the stick pushed along `dir` would be this
-- tick, on the path M.path has just run (n of it), as M.begin would judge it
-- (p where he stands now): kind (nil = not his), ticks to the ball, whether
-- he would meet it, the middle of the ball where he would. `still` true: the
-- stick not pushed (the way he faces). Changes nothing.
function M.ask(state, p, n, dir, still)
	if still then
		return can(state, p, n, p.dir, false)
	end
	return can(state, p, n, dir, true)
end

--- The zones a press reaches from where he stands, m: the launch's (from, long,
-- wide), a low ball in front that he steps to and volleys (r), and a ball on
-- him or behind (back).
function M.zones(cfg)
	local hc = cfg.head
	local t = whole(hc.window, 1) / cfg.sim.hz
	local step = hc.volley_speed * t + 0.3
	local volley = step + hc.foot
	local back = 1.5 * hc.near
	local b = (step < back) and step or back
	return hc.front, hc.dive_reach, M.reach(hc), (volley > hc.near) and volley or hc.near, (b > hc.near) and b or hc.near
end

--- Is player p in the middle of a header (nothing may take a person off him):
-- until he has met the ball and stopped bending it, or is down having missed.
function M.busy(state, p)
	local h = p.head
	if h == nil then
		return false
	end
	if h.hit == 0 then
		return h.ph <= 2
	end
	return state.ball.at_ticks > 0 and state.ball.at_player == p.id
end

-- His body's two ends, from his feet's place and height and its axis.
local function pose(state, p, h)
	local len, r = body(state.cfg)
	p.hand_x, p.hand_y = p.x + h.x * len * h.s, p.y + h.y * len * h.s
	p.hand_z = p.feet_z + r + len * h.c
end

-- He is thrown along the grass so that he is at (x, y) at tick n of it, or as
-- near as `most` m/s takes him.
local function throw(state, p, h, x, y, most)
	local dx, dy = x - p.x, y - p.y
	local d = sqrt(dx * dx + dy * dy)
	h.v = 0
	if d > 1e-6 and h.n > 0 then
		h.mx, h.my = dx / d, dy / d
		h.v = d / (h.n * state.dt)
		if h.v > most then
			h.v = most
		end
	end
end

-- Is (x, y) in the penalty area of the goal p's side defends (MY MEN WAIT
-- FOR ME, M.begin)? nil x: no.
local function own_box(state, p, x, y)
	if x == nil or y == nil then
		return false
	end
	local geom = state.geom
	local g = geom.goals[state.teams[p.team].defends]
	local ay = (y < 0) and -y or y
	return g ~= nil and g.side * x >= geom.penalty_area_x and ay <= geom.penalty_area_half_width
end

--- Kick.step, the press: does it meet the ball first time? Starts it (and
-- strikes a ball that is there already). Returns true if it did; false and
-- true when it would have been a header or a volley that MY MEN WAIT FOR ME
-- does not let him play (the press is then nothing).
function M.begin(state, p, kick)
	if not M.open(state) then
		return false
	end
	local pad = state.pads[p.slot]
	local dir, push = p.dir, false
	if pad ~= nil and pad.dir >= 1 and pad.dir <= 8 then
		dir, push = pad.dir, true
	end
	local kind, t, met, x, y, z
	local jug = state.ball.owner == p.id and (p.jug or 0) > 0
	if jug then
		-- THE BALL HE IS KEEPING UP (see the header): a volley, the way he faces,
		-- now if it is below his waist, else when it has dropped to his foot
		local b = state.ball
		local cfg = state.cfg
		local dc = cfg.dribble
		local g, dt = cfg.ball.gravity, state.dt
		local at = dc.juggle_volley or 0
		local n = 0
		b.lift = 0
		if b.z + cfg.ball.radius >= cfg.head.waist and b.z > at then
			n = ceil((b.vz + sqrt(b.vz * b.vz + 2 * g * (b.z - at))) / g / dt)
			local far = dc.carry_distance or 0
			b.vx, b.vy = (p.x + p.fx * far - b.x) / (n * dt), (p.y + p.fy * far - b.y) / (n * dt)
		end
		dir, push = p.dir, false
		kind, t, met, x, y, z = M.VOLLEY, n, true, b.x, b.y, b.z + cfg.ball.radius
	else
		kind, t, met, x, y, z = can(state, p, look(state), dir, push)
	end
	if kind == nil then
		return false
	end
	local mu = 0
	if kick.waits(state, p) then
		-- MY MEN WAIT FOR ME (plan 82 A, kick.waits): the computer's man of a
		-- person's side heads or volleys only a clearance, met in his own
		-- box, and only with fixture.mates_clear (struck as one: M.strike)
		local on = state.cfg.fixture ~= nil and state.cfg.fixture.mates_clear
		if not met or type(on) ~= "number" or on < 1 or not own_box(state, p, x, y) then
			return false, true -- (the press is nothing: not a slide either, kick.step)
		end
		mu = 1
	end
	local cfg = state.cfg
	local hc = cfg.head
	local len, r = body(cfg)
	local ax, ay = trig.dir_vec(dir)
	local h = { kind = kind, t = 0, n = t, m = 0, dir = dir, hit = 0, met = met and 1 or 0, x = ax, y = ay, mx = ax, my = ay, v = 0, z = 0, s = 0, c = 1, vz = 0, ph = 1, k = 0, nd = 0, nk = 0, mu = mu }
	-- HE GOES FOR IT ONLY THE WAY PUSHED (plan 85): every movement to the
	-- ball is along his line (the way pushed), as far as the ball's place
	-- along it (f); no push, he stays where he is
	local f = (x - p.x) * ax + (y - p.y) * ay
	local along = function(back)
		local g = f - back
		if not push or not (g > 0) then
			return 0
		end
		return g
	end
	if kind == M.DIVE then
		if h.n < 1 then
			h.n = 1
		end
		local go = f - len * LEVEL_S - hc.dive_meet
		-- (a ball near him: he is thrown at it all the same, and meets it with
		-- his head no further on than just past it)
		local least = hc.dive_least * h.n * state.dt
		if go < least then
			local most = f - 0.75 * len
			go = (least < most) and least or ((go > most) and go or most)
		end
		if go < 0 or not push then
			go = 0
		end
		throw(state, p, h, p.x + ax * go, p.y + ay * go, hc.dive_speed)
		h.z = clamp(z, r + len * LEVEL_C, len + r + hc.jump_height)
	elseif kind == M.OVER then
		h.m = (h.n > 6) and h.n or 6
		h.x, h.y = -ax, -ay -- upside down, his boots leading the way pressed (a dive leads with the head)
		local g = along(hc.over_lean)
		throw(state, p, h, p.x + ax * g, p.y + ay * g, hc.over_speed)
		h.z = clamp(z - r, -len * BACK_C, hc.over_high)
	elseif kind == M.VOLLEY and jug then
		-- (where he stands, facing as he faces)
		h.jug, h.jx, h.jy = 1, p.fx, p.fy
		h.x, h.y, h.mx, h.my = p.fx, p.fy, p.fx, p.fy
	elseif kind == M.VOLLEY then
		local g = along(hc.foot)
		throw(state, p, h, p.x + ax * g, p.y + ay * g, hc.volley_speed)
		p.dir = dir
		p.fx, p.fy = ax, ay
	else
		h.m = jump_rise(hc, h.n)
		h.z = hc.jump_height
		if met then
			local g = along(0.25)
			throw(state, p, h, p.x + ax * g, p.y + ay * g, hc.jump_speed)
			h.z = clamp(z - len - r, 0.3, hc.jump_height)
		else
			-- (too soon: he runs on into it, along his line)
			h.v = 0
			if push then
				h.v = sqrt(p.vx * p.vx + p.vy * p.vy) * hc.jump_carry
			end
		end
	end
	p.head = h
	p.swing_ticks = 0
	p.chip_wait = nil
	p.kick_spent = 1 -- the rest of this press does nothing
	p.move_dir, p.speed = 0, 0
	p.feet_z = 0
	pose(state, p, h)
	local e = events.emit(state, "head")
	e.player = p.id
	e.touch = M.TOUCH[kind]
	e.dive = kind == M.DIVE
	e.miss = not met
	M.step(state, p, kick)
	return true
end

-- The rating this one is played with (see the header).
local function rating(h)
	return (h.kind == M.OVER or h.kind == M.VOLLEY) and "volley" or "heading"
end

--- The rating's two shares: of a 10's speed, and of the ball's own sideways
-- movement he takes out of it (1 at a 10: it goes exactly as aimed).
function M.power(cfg, p, key)
	return attrs.of_top(cfg, p.attrs, key, cfg.head.power_1, cfg.head.power_5)
end

function M.accuracy(cfg, p, key)
	return clamp(attrs.of_top(cfg, p.attrs, key, cfg.head.accuracy_1, cfg.head.accuracy_5), 0, 1)
end

-- The unit way a header aimed along (dx, dy) really leaves: what of the
-- ball's own sideways movement this player leaves in it (see the header).
local function carried(state, p, dx, dy, key)
	local b = state.ball
	local left = 1 - M.accuracy(state.cfg, p, key)
	local v = sqrt(b.vx * b.vx + b.vy * b.vy)
	if not (left > 0) or not (v > 0) or b.owner ~= 0 then
		return dx, dy
	end
	local across = (dx * b.vy - dy * b.vx) / v -- -1..1, + = to the left of the aim
	return vec.rotate_tan(dx, dy, left * across)
end

-- He meets the ball: what the header is, and its strike (see the header).
local function strike(state, p, h, kick)
	local cfg = state.cfg
	local hc = cfg.head
	local b = state.ball
	local r = cfg.ball.radius
	local g0 = cfg.ball.gravity
	local key = rating(h)
	local foot = key == "volley"
	if h.jug == 1 then
		-- THE BALL HE WAS KEEPING UP (see the header): struck as his shot is. It is
		-- kick.lua's own power kick, from where the ball is and exactly the way he
		-- faced at the press: a shot's power and flight, a shot's curl (its few ticks
		-- of the stick, from that line), and he stands and watches it as after a shot.
		p.fx, p.fy = h.jx, h.jy
		kick.strike(state, p, kick.POWER)
		h.hit = (h.t > 0) and h.t or 1
		return
	end
	local power = M.power(cfg, p, key)
	local dx, dy = trig.dir_vec(h.dir)
	local volley = b.z > 0
	local goal = state.geom.goals[state.teams[p.team].attacks]
	local geom = state.geom
	local ay = b.y < 0 and -b.y or b.y
	local gap = geom.half_length - goal.side * b.x
	local inside = goal.side * b.x >= geom.penalty_area_x and gap >= 0 and ay <= geom.penalty_area_half_width
	local what, to = M.CLEAR, nil
	local vh, vz
	if inside and goal.side * dx > 0 and h.mu ~= 1 then
		what = M.SHOT
		local aim_y = b.y + dy * gap / (goal.side * dx)
		local cx, cy = carried(state, p, dx, dy, key)
		-- going in as he aimed it: what is left of the ball's own line never
		-- takes it past the post
		local inner = geom.goal_half_width - r - hc.post_room
		if aim_y <= inner and aim_y >= -inner and gap > r then
			local y = (goal.side * cx > 0) and b.y + cy * gap / (goal.side * cx) or aim_y
			if y > inner or y < -inner then
				y = clamp(y, -inner, inner)
				local ux, uy, _, ok = vec.normalize(goal.side * gap, y - b.y)
				if ok then
					cx, cy = ux, uy
				end
			end
		end
		dx, dy = cx, cy
		vh = foot and kick.launch_speed(cfg, p, kick.POWER) * hc.volley_power or hc.shot_speed * power
		-- its height at the line, and the rise that takes it there; the top of
		-- the ball never over kick.shot_top on the way
		local arrive = clamp(foot and hc.volley_base + hc.volley_share * b.z or b.z * hc.shot_drop, 0, cfg.kick.shot_top - 2 * r)
		local t = gap / (vh * ((goal.side * dx > 0.1) and goal.side * dx or 0.1))
		if not (t >= state.dt) then
			t = state.dt
		end
		vz = (arrive - b.z) / t + 0.5 * g0 * t
		local room = cfg.kick.shot_top - 2 * r - b.z
		local most = (room > 0) and sqrt(2 * g0 * room) or 0
		if vz > most then
			vz = most
		end
		if vz < -hc.down_most then
			vz = -hc.down_most
		end
	else
		if cfg.pass ~= nil and h.mu ~= 1 then -- (MY MEN WAIT FOR ME: a clearance, never on to a man)
			to = seek.pick_funnel(state, p, dx, dy, b.x, b.y)
		end
		if to ~= nil then
			what = M.PASS
			local ux, uy, d, ok = vec.normalize(to.x - b.x, to.y - b.y)
			if ok then
				dx, dy = ux, uy
			end
			dx, dy = carried(state, p, dx, dy, key)
			vh = (foot and hc.volley_pass_speed or hc.pass_speed) * power
			-- down at his feet, or as far as it goes with the most rise it is
			-- given, and it runs on to him from there
			local t = d / vh
			vz = -b.z / t + 0.5 * g0 * t
			if vz > hc.pass_rise then
				vz = hc.pass_rise
			end
			if vz < -hc.down_most then
				vz = -hc.down_most
			end
		else
			dx, dy = carried(state, p, dx, dy, key)
			vh = foot and kick.launch_speed(cfg, p, kick.POWER) * hc.volley_power or hc.clear_speed * power
			vz = hc.clear_rise
		end
	end

	if b.owner ~= 0 then
		dribble.release(state, (b.owner == p.id) and "kick" or "contact")
	end
	ball.launch(b, dx * vh, dy * vh, vz, 0, p.id)
	p.dir = h.dir
	p.fx, p.fy = trig.dir_vec(h.dir)
	kick.open_aftertouch(state, p, h.dir, (what == M.SHOT) and kick.POWER or kick.PASS)
	if what == M.PASS then
		kick.cancel_aftertouch(b)
	else
		-- CURL AFTER THE CONTACT (see the header): longer to get the stick over
		kick.long_aftertouch(b, whole(hc.curl_ticks, 0), whole(hc.curl_full_ticks, 1))
	end
	p.touch_cooldown = whole(cfg.kick.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	h.hit = (h.t > 0) and h.t or 1

	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = h.dir
	e.kind = kick.PASS
	e.style = (what == M.PASS) and kick.PASS or foot and "volley" or M.STYLE
	e.speed = sqrt(vh * vh + vz * vz)
	e.volley = volley
	e.header = what
	e.touch = M.TOUCH[h.kind]
	e.dive = h.kind == M.DIVE
	if to ~= nil then
		e.to = to.id
		e.sought = true
	end
end


--- Kick.step for a man in a header (world step 5, after everybody has moved):
-- does his head meet the ball this tick?
function M.step(state, p, kick)
	local h = p.head
	local b = state.ball
	if h.met == 0 or h.hit ~= 0 or h.ph > 2 or b.held_by ~= 0 or b.in_goal ~= 0 or (b.owner ~= 0 and b.owner ~= p.id) then
		return
	end
	if state.penalty ~= nil or fk_dead(state) or (state.fixture ~= nil and (state.fixture.restart ~= nil or (state.fixture.out_wait or 0) > 0)) then
		return
	end
	if his_own_kick(state, p) or dribble.cut_off(state, p) then
		return
	end
	local hc = state.cfg.head
	local bz = b.z + state.cfg.ball.radius
	local meets = false
	if b.owner == p.id then
		meets = h.t >= h.n
	elseif h.t >= h.n and h.t <= h.n + 3 then
		-- the part of him that plays it: his head, his boots over him, his foot
		local x, y, z = p.hand_x, p.hand_y, bz
		if h.kind == M.DIVE then
			-- (anywhere from his chest to just past his head: a ball that is
			-- already on him is nearer than his head gets)
			local len = body(state.cfg)
			local to = (b.x - p.x) * h.x + (b.y - p.y) * h.y
			to = clamp(to, 0.5 * len, len * LEVEL_S + hc.dive_meet)
			x, y, z = p.x + h.x * to, p.y + h.y * to, p.hand_z
		elseif h.kind == M.OVER then
			x, y = p.x, p.y
		elseif h.kind == M.VOLLEY then
			-- (anywhere from under him to where his foot reaches: it may be on him or behind)
			local to = clamp((b.x - p.x) * h.x + (b.y - p.y) * h.y, 0, hc.foot)
			x, y = p.x + h.x * to, p.y + h.y * to
		end
		local dx, dy, dz = b.x - x, b.y - y, bz - z
		meets = dx * dx + dy * dy + dz * dz <= hc.near * hc.near
	end
	if meets then
		-- THE BALL GOES THE WAY PUSHED AT THE CONTACT (plan 85): the stick as
		-- it is now; let go, the way he went for it
		local pad = state.pads[p.slot]
		if pad ~= nil and pad.dir >= 1 and pad.dir <= 8 and h.jug ~= 1 then -- (not the ball he was keeping up: the way he faced at the press)
			h.dir = pad.dir
		end
		strike(state, p, h, kick)
	end
end

-- The header is over: he is on his feet, himself again.
local function finish(state, p, h)
	if h.hit == 0 and h.ph > 2 then
		local e = events.emit(state, "miss")
		e.player = p.id
		e.kind = "head"
	end
	player.end_head(p)
	p.speed, p.vx, p.vy = 0, 0, 0
end

--- World step 4 for a man in a header, in place of player.step: his body,
-- thrown (see THE BODY). Not a man the keeper has floored.
function M.move(state, p)
	local cfg = state.cfg
	local hc = cfg.head
	local dt = state.dt
	local h = p.head
	local len, r = body(cfg)
	h.t = h.t + 1
	h.k = h.k + 1
	if h.kind == M.VOLLEY then
		-- on his feet: a step to the ball, the kick, and he stands for a
		-- moment, and for as long as the stick still bends what he struck
		if h.ph == 1 and (h.hit ~= 0 or h.t > h.n + 3) then
			h.ph, h.k, h.v = 3, 0, 0
		end
		if h.ph == 3 and h.k >= whole(hc.land_ticks, 0) and not (state.ball.at_ticks > 0 and state.ball.at_player == p.id) then
			finish(state, p, h)
			return
		end
		if h.t > h.n then
			h.v = 0
		end
		-- he leans back from the ball as he strikes it, and comes up again
		local u
		if h.ph == 1 then
			u = (h.n > 0 and h.t < h.n) and h.t / h.n or 1
		else
			u = 1 - h.k / (whole(hc.land_ticks, 0) + 1)
			u = (u > 0) and u or 0
		end
		h.s = -VOLLEY_LEAN * u
		h.c = sqrt(1 - h.s * h.s)
	elseif h.kind == M.JUMP then
		local from = (h.n > h.m) and h.n - h.m or 0
		p.feet_z = h.z * jump_share(h.t, h.n, h.m)
		if h.t == h.n + 1 then
			h.v = h.v * hc.jump_carry
		end
		if h.t >= from + 2 * h.m then
			if h.ph < 3 then
				h.ph, h.k = 3, 0
				h.v = 0
			end
			-- landed: he stands for a moment, and for as long as the stick
			-- still bends the ball he headed
			local still = whole(hc.land_ticks, 0)
			if h.k >= still and not (state.ball.at_ticks > 0 and state.ball.at_player == p.id) then
				finish(state, p, h)
				return
			end
		elseif h.t > from + h.m then
			h.ph = 2
		end
	elseif h.kind == M.OVER and h.ph <= 2 then
		if h.ph == 1 then
			-- up and over: his feet go up to the ball as he turns onto his back
			local u = h.t / h.m
			if u > 1 then
				u = 1
			end
			local ease = u * (2 - u)
			h.s, h.c = vec.normalize(BACK_S * ease, 1 + (BACK_C - 1) * ease)
			p.feet_z = h.z * ease
			if h.t >= h.n then
				h.v = h.v * 0.8
			end
			if h.t >= h.m then
				h.ph, h.k, h.vz = 2, 0, 0
			end
		else
			h.vz = h.vz - hc.gravity * dt
			p.feet_z = p.feet_z + h.vz * dt
			if p.feet_z <= 0 then
				p.feet_z = 0
				h.ph, h.k, h.v = 3, 0, 0
			end
		end
		-- his head is never under the grass
		if len > 0 and h.c < -p.feet_z / len then
			h.c = -p.feet_z / len
			h.s = sqrt(1 - h.c * h.c)
		end
	elseif h.ph == 1 then
		-- to the ball: his axis turns from upright to all but level, his head
		-- goes evenly from where it was to the ball's height
		local u = h.t / h.n
		if u > 1 then
			u = 1
		end
		local ease = u * (2 - u)
		local s, c = vec.normalize(LEVEL_S * ease, 1 + (LEVEL_C - 1) * ease)
		h.s, h.c = s, c
		local z = (len + r) + (h.z - len - r) * u
		local feet = z - len * c - r
		p.feet_z = (feet > 0) and feet or 0
		if h.t >= h.n then
			h.ph, h.k, h.vz = 2, 0, 0
			h.v = hc.dive_follow -- he flies on through it
		end
	elseif h.ph == 2 then
		h.vz = h.vz - hc.gravity * dt
		p.feet_z = p.feet_z + h.vz * dt
		h.c = h.c - 2.5 * dt
		if h.c < 0 then
			h.c = 0
		end
		h.s = sqrt(1 - h.c * h.c)
		if p.feet_z <= 0 then
			p.feet_z = 0
			h.ph, h.k = 3, 0
		end
	elseif h.ph == 3 then
		h.c = h.c - 4 * dt
		if h.c < 0 then
			h.c = 0
		end
		h.s = sqrt(1 - h.c * h.c)
		h.v = h.v - hc.slide_decel * dt
		if h.v < 0 then
			h.v = 0
		end
		if h.k >= whole(hc.down_ticks, 0) then
			h.ph, h.k = 4, 0
			h.v = 0
		end
	else
		local m = whole(hc.rise_ticks, 1)
		local u = h.k / m
		if u >= 1 then
			finish(state, p, h)
			return
		end
		h.s, h.c = vec.normalize(1 - u, u)
	end
	-- along the way he was thrown, inside the walls and out of the goals
	p.vx, p.vy = h.mx * h.v, h.my * h.v
	p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
	player.hold_in(state, p)
	pose(state, p, h)
end

return M
