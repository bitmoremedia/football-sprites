-- A man of the match (play/match.lua) as the footballer: his pose, from what
-- football-game's match says of him.
--
-- The match has no limbs. A man in it is a place, one of 8 facings, a pace, and a few
-- facts: a kick's swing is open, he is in a header or a slide, he is floored, he is a
-- keeper in a dive. Off his feet he is one solid piece, from his feet to his head (a
-- keeper: to his hands). So his pose is worked out here, as football-game's own view picks
-- a sprite frame (its match/view/anim.lua), and only from the match's state: a rewind
-- would be drawn the same.
--
-- WHAT IS THE MATCH'S AND IS NEVER SMOOTHED: where he is, the way he faces, how high a
-- jump has him, and off his feet the line of his body (where its two ends are).
-- WHAT IS OURS AND EASES: his joints, from one pose towards the next, a share of the way
-- each tick (M.tune.ease); and how much of him the run cycle has.
--
--   the match says                         he is
--   standing                               stand (a keeper: ready, his arms out a little)
--   moving                                 the run cycle, by the ground he covers; a short
--                                          stride and less of it when he is only jogging
--   a kick's swing open (swing_ticks)      kick_1, the leg drawn back
--   his "kick" event, for follow ticks     kick_2, the leg through (laid over the run)
--   a header: a jump                       header, as high as the match has his feet
--             a dive                       dive along his body's line, then down, then up
--             an overhead kick             overhead, down on his back, over, and up
--             a volley                     volley, leaning as the match leans him
--   a slide                                slide along its way, feet first, and up
--   floored                                floored, along the way the match lays him
--   a keeper's dive                        dive along feet to hands, then down, then up
--   a keeper holding the ball              his arms out to it
--   celebrating                            cheer_1 (cheer), cheer_2 (punch), arms wide (plane)
--
-- His body's line: every man has one, from his feet to his head end. Standing it is
-- upright and none of this matters: he is stood at his place, facing as he faces. Off his
-- feet the trunk is turned to lie along the match's line (solve), with the pose's own lean
-- on top, and he is moved, by as much as he is over, so that one end of him is where the
-- match has that end: the end that plays the ball. A keeper's hands, the head of a diving
-- header; the feet of a slide and of an overhead kick. (He and the match's man are not the
-- same length, so the other end is out by the difference.) When the match has him on the
-- grass he is rested on it; in the air he is where the match has him, and never under the
-- grass. Where the match turns him in one tick (a slide and a flooring have him flat at
-- once; a keeper is on his feet at once after a save) he goes over, or gets up, in a few.
local rig = require("doll.rig")
local anim = require("doll.anim")
local poses = require("doll.poses")
local kick = require("play.kick")

local M = {}

local sqrt, sin, cos, atan2, asin, deg, rad, floor, min, max, abs = math.sqrt, math.sin, math.cos, math.atan2, math.asin,
	math.deg, math.rad, math.floor, math.min, math.max, math.abs

M.tune = {
	pace = 12.7,        -- m/s of the match's: a man at this pace is flat out (its player.top_speed x pace_5)
	jog = 0.35,         -- how much of his pose is the run cycle the moment he moves at all; all of it flat out
	jog_stride = 0.95,  -- m here: the ground one turn of the run cycle covers at a walk; kicking's stride (2.1) flat out
	run_in = 0.3,       -- the share of the way into the run cycle (and out of it) his pose goes each tick
	lean_go = 16,       -- degrees he would lean forward if his legs were a whole run behind his pace
	ease = 0.3,         -- the share of the way to the next pose his joints go each tick
	ease_kick = 0.5,    -- and for a kick: it is over in a fifth of a second
	follow = 12,        -- ticks the leg is through after a kick (football-game's sizes.kick_follow_s)
	up = 0.25,          -- the share of the way back upright his line goes each tick, once the match has stood him up
	cut = 0.9,          -- the match's line turned more than this in one tick (the cosine: 26 degrees) is a cut: a slide, a flooring
	over = 0.4,         -- and he then goes over to it by this share each tick
	thick = 0.09,       -- m here: how far above the grass the middle of him is, lying on it
	look = 0.8,         -- how far round to the ball his head turns, of all the way (within 70 degrees)
	-- His own ball. The match prods it on as he runs (match/sim/dribble.lua THE PROD), once
	-- a stride, and keeps his stride (players[i].stride): his legs here run by it, so that
	-- a boot is at the ball when the ball is touched. As he stops he puts a foot on it:
	-- that is the view's, and kicking's (play/kick.lua trap_*, as they are there).
	lock = 0.3,         -- the share of the way to the match's stride his legs go each tick, when they are off it
	-- His keepie-uppies (the match's: match/sim/dribble.lua KEEPIE-UPPIES). The match says
	-- when each touch is, where the ball then is and what it is made with (a foot, a knee,
	-- his head); here that part of him comes to the ball for it.
	jug_lift = { 26, 22, 30 }, -- ticks before a touch (a foot's, a knee's, his head's) he starts for it
	jug_land = { 24, 18, 22 }, -- and after it, until he is as he was
	jug_back = 0.085,   -- m here: the ankle is this far behind the ball's middle as the boot meets it (keepie-uppies' instep)
	jug_low = 0.11,     -- m here: the ankle's height for the flick up off the grass
	jug_toe = 22,       -- degrees the toes go down for that flick, to get under it
	jug_knee = { -0.030, -0.302, 24, 11 }, -- a knee: the ankle from the ball's middle, forward and up (m here); the toes down; and he leans back this far (degrees), out of its way (play/keepy.lua's knee)
	jug_head = { 6, -24, 0.03 }, -- his head: he leans forward this far and his head is tipped back this far (degrees) as he meets it, the top of his head under it; and his knees dip this far (m here) on the way
	jug_off = 0.3,      -- the share of the way back he goes each tick once the spell is over
	jug_arms = 20,      -- degrees his arms come out from his sides, and (jug_bend) bend, while he is at it
	jug_bend = 24,
	jug_eye = 0.85,     -- m here: how high his eyes are, to look at it
	jug_sink = 0.012,   -- m here his hips are lower, his knees soft
	-- HIS FOOT BRINGS IT ROUND (match/sim/dribble.lua HE IS RUN ONTO IT): as he has the ball
	-- he has run onto, the leg on its side goes out to it, its sole on the ball, and comes in
	-- with it
	drag_in = 0.5,      -- the share of the way out his leg goes each tick, as he has it
	drag_off = 0.3,     -- and of the way back, once it is in his path
	drag_from = 0.06,   -- m here: a ball no further to that side than this is run onto, no leg out
	drag_full = 0.22,   -- and from this far, all of it
	drag_roll = 13,     -- degrees he leans over to that side
	drag_sink = 0.03,   -- m here his hips are lower
	drag_arm = 28,      -- degrees his other arm goes out
	drag_near = 0.03,   -- m: his boot is this far to his own side of the ball's middle
	trap_up_k = 1.0,    -- his foot on the ball: this much higher for each metre the drawn ball's radius is over the match's
	trap_back_k = 0.5,  -- and this much further back
}

-- ------------------------------------------------------------------------ his arms as he runs
-- A TRIAL (ARMS under MENU). The run cycle's arms (doll/poses.lua run_1 to run_8) are 24
-- degrees out from his sides, the elbow at 80, swung 42 forward and 42 back. The owner,
-- of those: "running vertically from behind looks really daft now ... looks fine from
-- other angles". From behind and above, the fist of the arm that is forward comes up
-- beside his head, a side at a time. So, to try: that hand kept in front of his chest
-- (the arm in to his side and the forearm across him as it comes forward, and not as far
-- forward), and the elbow driven back and out; and with it his trunk turned a little by
-- his stride, his hips' way or his shoulders'. Only the drawing: the match has no arms.
-- A style, all in degrees and all at the run cycle's full swing:
--   out     further out from his sides, all the way round
--   flare   and further out again as the arm is back (the elbow goes back and out)
--   tuck    and this much less far out as it is forward
--   cross   the forearm turned this much across him as it is forward
--   swing   times the swing; fwd: times the swing forward (else as swing)
--   back    the swing's middle is this far behind him
--   open    the elbow opens this much as the arm goes back, and closes as much forward
--   yaw     his trunk turned this much with the arm that is forward (his head is not)
M.ARMS = {
	{ name = "TUCKED", tuck = 16, cross = 30, fwd = 0.75, flare = 8, swing = 1.15, open = 15 },
	{ name = "TUCKED + HIPS", tuck = 16, cross = 30, fwd = 0.75, flare = 8, swing = 1.15, open = 15, yaw = 8 },
	{ name = "TUCKED + SHOULDERS", tuck = 16, cross = 30, fwd = 0.75, flare = 8, swing = 1.15, open = 15, yaw = -8 },
	{ name = "WIDE", same = true }, -- (as the poses have it)
	{ name = "NARROW", out = -12 }, -- (as it was until 2026-12-10)
}
M.arms = 1 -- (which of them)
local SWUNG = 42 -- (the run cycle's own swing)

local function run_arms(run, s)
	local turn = run.arm_l.flex / SWUNG -- (the left arm: 1 forward, -1 back)
	for _, name in ipairs({ "arm_l", "arm_r" }) do
		local a = run[name]
		local f = a.flex / SWUNG -- (1 forward, -1 back)
		local behind, ahead = f < 0 and -f or 0, f > 0 and f or 0
		a.flex = a.flex * (f > 0 and (s.fwd or s.swing or 1) or (s.swing or 1)) - (s.back or 0)
		a.abd = a.abd + (s.out or 0) + (s.flare or 0) * behind - (s.tuck or 0) * ahead
		a.bend = a.bend - (s.open or 0) * f
		a.twist = a.twist - (s.cross or 0) * ahead
	end
	run.root.yaw = run.root.yaw + (s.yaw or 0) * turn
	run.head.turn = run.head.turn - (s.yaw or 0) * turn
end

-- ------------------------------------------------------------------------ the poses
-- A pose here: the joints of a named pose (doll/poses.lua), its root's lean as it is
-- stood or lain along his line (pitch about his left, roll about his front, yaw about his
-- length), and `own`: how much of each part of him it keeps from the run cycle.
local PARTS = { "root", "head", "arm_l", "arm_r", "leg_l", "leg_r" }

local function named(name, own, lean, over)
	local p = anim.copy(poses.POSES[name])
	local r = p.root
	r.x, r.y, r.lift = nil, nil, 0
	r.pitch, r.roll, r.yaw = lean and lean[1] or r.pitch, lean and lean[2] or r.roll, lean and lean[3] or 0
	for part, t in pairs(over or {}) do
		for k, v in pairs(t) do
			p[part][k] = v
		end
	end
	p.own = {}
	for _, part in ipairs(PARTS) do
		p.own[part] = type(own) == "table" and (own[part] or 0) or own
	end
	return p
end

local ARMS = { arm_l = 1, arm_r = 1, head = 1 }
local KICKING = { root = 0.6, head = 0.5, arm_l = 0.8, arm_r = 0.8, leg_l = 0.35, leg_r = 1 }
local POSE = {
	stand = named("stand", 0),
	ready = named("stand", 0, nil, { arm_l = { abd = 36, bend = 32, flex = 14 }, arm_r = { abd = 36, bend = 32, flex = 14 } }),
	crouch = named("stand", 1, { 14, 0, 0 }, {
		arm_l = { abd = 40, bend = 40, flex = 20 }, arm_r = { abd = 40, bend = 40, flex = 20 },
		leg_l = { flex = 38, bend = 62, ankle = -22 }, leg_r = { flex = 38, bend = 62, ankle = -22 },
	}),
	hold = named("stand", ARMS, nil, {
		arm_l = { flex = 52, abd = 6, bend = 72, twist = -20 }, arm_r = { flex = 52, abd = 6, bend = 72, twist = -20 },
		head = { nod = 8 },
	}),
	kick_1 = named("kick_1", KICKING),
	kick_2 = named("kick_2", KICKING),
	header = named("header", 1),
	volley = named("volley", 1, { 0, 0, 0 }), -- (the match leans him)
	cheer = named("cheer_1", ARMS),
	punch = named("cheer_2", ARMS),
	plane = named("stand", ARMS, nil, { arm_l = { abd = 86, flex = 0, bend = 4, twist = 0 }, arm_r = { abd = 86, flex = 0, bend = 4, twist = 0 }, head = { nod = -6 } }),
	-- lying: the lean is what the pose has over lying flat along his line (on his front: a pitch of 90; on his back: -90)
	dive = named("dive", 1, { poses.POSES.dive.root.pitch - 90, 0, 0 }),
	down = named("down", 1, { 0, 0, 0 }),
	overhead = named("overhead", 1, { poses.POSES.overhead.root.pitch + 90, 0, 0 }),
	overhead_down = named("overhead_down", 1, { 0, 0, 0 }),
	slide = named("slide", 1, { poses.POSES.slide.root.pitch + 90, 0, poses.POSES.slide.root.roll }),
	floored = named("floored", 1, { 0, 0, 0 }),
}
local CELEBRATIONS = { "cheer", "punch", "plane" } -- (the match's player.celebration)
M.POSE = POSE

local function ease(u)
	u = u < 0 and 0 or (u > 1 and 1 or u)
	return u * u * (3 - 2 * u)
end

-- the match's rule for who is celebrating now (football-game's match/view/anim.lua, M.celebrating)
local function celebrating(pl, tick)
	if (pl.run_back or 0) == 0 then
		return false
	end
	local at = pl.cel_at
	if at == nil then
		return pl.back_x == nil
	end
	if (pl.celebration or 0) == 0 or tick < at then
		return false
	end
	local e = pl.cel_end or 0
	if e == 0 then
		return pl.run_back == 1
	end
	return tick < e
end

-- one of the match's 8 ways (1 up the pitch, round to its left), as a way on the ground here
local WAY = {}
for d = 1, 8 do
	local a = (d - 1) * math.pi / 4
	WAY[d] = { sin(a), -cos(a) }
end

-- ---------------------------------------------------------------------- each tick
--- Every man's body, as it stands before the first tick
function M.new(S)
	for i, c in ipairs(S.men) do
		local p = S.st.players[i]
		local b = {
			j = anim.copy(p.role == "keeper" and POSE.ready or POSE.stand), pj = nil,
			runs = 0, pruns = 0, phase = (i * 0.37) % 1, pphase = 0, lean = 0, plean = 0,
			fz = 0, pfz = 0,
			-- his line: its way (a unit vector) and where the match has the end of him that
			-- plays the ball (far: his head or hands, else his feet); and off his feet, the
			-- facing he went over from and how far he has rolled over since
			ax = 0, ay = 0, az = 1, ex = c.x, ey = c.y, ez = 0, far = false,
			pax = 0, pay = 0, paz = 1, pex = c.x, pey = c.y, pez = 0,
			off = 0, poff = 0, fx = sin(c.yaw), fy = -cos(c.yaw), over = 0, pover = 0, side = false, grounded = true, hands = false, going = false,
			-- his own ball (the view's): was he pushing a tick ago and from where in his
			-- stride; his foot on the ball as he stops
			pushed = false, from = 0, trap = nil,
			-- his keepie-uppies: the touch he has just made (a) and the one he is going to
			-- (b): how far into each he is (w; pw a tick ago), what it is made with, on
			-- which side, and where the ball is for it; and how much of the stance he has
			drag = { w = 0, pw = 0, foot = 1 }, -- (his foot brings it round: how much of it, and with which foot)
			jug = { at = 0, pat = 0, a = { w = 0, pw = 0, kind = 1, side = 1, l = 0, s = 0, z = 0, toe = 0 }, b = { w = 0, pw = 0, kind = 1, side = 1, l = 0, s = 0, z = 0, toe = 0 }, n = 0 },
			scratch = {}, run = {},
		}
		b.pj = anim.copy(b.j)
		b.pphase = b.phase
		c.body = b
	end
end

-- what the match has him doing: the pose to go to, how fast, and whether he is off his feet
local function doing(S, p, c, tick)
	local T = M.tune
	local keeper = p.role == "keeper"
	if keeper and (p.k_state == "dive" or p.k_state == "down") then
		local ph = p.k_phase or 0
		if ph == 1 then
			return POSE.crouch, T.ease, true
		elseif ph == 2 then
			return POSE.dive, T.ease_kick, true
		elseif ph == 3 then
			return POSE.down, T.ease, true
		end
		return POSE.ready, T.ease, true
	end
	local h = p.head
	if h then
		if h.kind == 1 then
			return h.ph <= 2 and POSE.header or POSE.stand, T.ease_kick, true
		elseif h.kind == 4 then
			return (h.ph == 1 or (h.ph == 3 and h.k < 6)) and POSE.volley or POSE.stand, T.ease_kick, true
		elseif h.kind == 2 then
			return h.ph <= 2 and POSE.dive or (h.ph == 3 and POSE.down or POSE.stand), h.ph <= 2 and T.ease_kick or T.ease, true
		end
		return h.ph <= 2 and POSE.overhead or (h.ph == 3 and POSE.overhead_down or POSE.stand), h.ph <= 2 and T.ease_kick or T.ease, true
	end
	if p.slide then
		return p.slide.ph <= 2 and POSE.slide or POSE.stand, p.slide.ph <= 2 and T.ease_kick or T.ease, true
	end
	if (p.floored or 0) > 0 then
		return POSE.floored, T.ease, true
	end
	if (p.swing_ticks or 0) > 0 and not keeper then
		return POSE.kick_1, T.ease_kick, false
	end
	local since = tick - c.kick_tick
	if since >= 0 and since < T.follow then
		return POSE.kick_2, T.ease_kick, false
	end
	if celebrating(p, tick) then
		return POSE[CELEBRATIONS[p.celebration or 0] or "cheer"], T.ease, false
	end
	if keeper then
		return p.k_state == "hold" and POSE.hold or POSE.ready, T.ease, false
	end
	return POSE.stand, T.ease, false
end

-- His foot onto his ball as he stops, from a run of a stride or so (kicking's trap,
-- play/kick.lua): called off by the stick, a kick or the ball's going. has: the match has
-- the ball at his feet. busy: a kick of his is open or just gone.
local function own_ball(b, p, has, busy, tick)
	local K = kick.tune
	local pushing = (p.move_dir or 0) ~= 0
	local tr = b.trap
	if tr then
		if not tr.off and (pushing or not has or busy) then
			tr.off = tick
		end
		if tick - (tr.off or (tr.t + K.trap_on + K.trap_hold + K.trap_down)) > 6 then
			b.trap = nil
		end
	end
	if pushing and not b.pushed then
		b.from = b.phase
	end
	if has and not pushing and b.pushed and not busy and b.phase - b.from > 0.4 then
		b.trap = { t = tick }
	end
	b.pushed = pushing
end

-- His keepie-uppies, one tick. He is all the way into a touch on the tick the match has
-- it; he starts for it jug_lift ticks before and is as he was jug_land after. Before the
-- flick the match is counting (jug_wait), and his right foot goes to the ball on the
-- grass. Once the spell is over (or he has struck it first time) he comes out of it.
local function juggling(J, p, tick, cfg, k)
	local T = M.tune
	local A, B = J.a, J.b
	A.pw, B.pw, J.pat = A.w, B.w, J.at
	local dc = cfg.dribble
	local n = p.jug or 0
	local at = 0
	if n > 0 and p.jug_tick ~= nil and p.head == nil then
		if n ~= J.n then
			-- (a touch: what he was going to is what he has just made)
			A.pw, B.pw = 1, 0
		end
		local since, to = tick - p.jug_tick, p.jug_tick + (p.jug_n or 0) - tick
		A.kind, A.side, A.l, A.s, A.z = p.jug_was or 1, p.jug_by or 1, (p.jug_l0 or 0) * k, (p.jug_s0 or 0) * k, (p.jug_z0 or 0) * k
		B.kind, B.side, B.l, B.s, B.z = p.jug_kind or 1, p.jug_foot or 1, (p.jug_l1 or 0) * k, (p.jug_s1 or 0) * k, (p.jug_z or 0) * k
		A.toe, B.toe = (n == 1) and T.jug_toe or 0, 0
		if n == 1 then
			A.z = 0 -- (the flick: off the grass)
		end
		A.w = 1 - ease(since / T.jug_land[A.kind])
		B.w = ease(1 - to / T.jug_lift[B.kind])
		at = 1
	elseif n == 0 and (p.jug_wait or 0) > 0 and (p.jug_live or 0) == 1 and p.head == nil then
		local to = (dc.juggle_after or 0) - p.jug_wait
		B.kind, B.side, B.l, B.s, B.z, B.toe = 1, 1, (dc.carry_distance or 0) * k, 0, 0, T.jug_toe
		B.w = ease(1 - to / T.jug_lift[1])
		A.w = A.w * (1 - T.jug_off)
		at = B.w
	else
		A.w, B.w = A.w * (1 - T.jug_off), B.w * (1 - T.jug_off)
	end
	J.n = n
	J.at = J.at + (at - J.at) * (at > J.at and 0.2 or T.jug_off)
end

--- One tick of every man's body, after the match's (play/match.lua calls it)
function M.tick(S)
	local T, st, k = M.tune, S.st, S.k
	local cfg = st.cfg
	local tick = st.tick
	local ball = st.ball
	local owner = (ball.held_by or 0) == 0 and ball.z <= 0.05 and ball.owner or 0
	for i, p in ipairs(st.players) do
		local c = S.men[i]
		local b = c.body
		local target, rate, off = doing(S, p, c, tick)
		local has = p.id == owner and not off

		-- his joints, towards the pose
		anim.mix(b.j, b.j, 0, b.pj)
		anim.mix(b.j, target, rate, b.j)

		-- how much of him the run cycle has, and how far through its stride he is
		local pace = sqrt(p.vx * p.vx + p.vy * p.vy)
		local g = ease(pace / (0.85 * T.pace))
		local want = (pace > 0.05 and not off) and (T.jog + (1 - T.jog) * g) or 0
		b.pruns, b.plean, b.pphase = b.runs, b.lean, b.phase
		b.runs = b.runs + (want - b.runs) * T.run_in
		b.lean = b.lean + ((want - b.runs) - b.lean) * 0.35
		-- (the ground a turn of his legs covers flat out is the match's own stride,
		-- dribble.prod_stride; a jog's is the same share of it as jog_stride is of kicking's)
		local whole = (cfg.dribble.prod_stride or 0) * k
		if whole <= 0 then
			whole = kick.tune.stride
		end
		local short = T.jog_stride * whole / kick.tune.stride
		b.phase = b.phase + c.moved / (short + (whole - short) * g)
		-- Flat out, his legs are the match's stride (it prods the ball by it): at once
		-- from standing, and caught up with in a few ticks from a jog's shorter one.
		if p.stride and g > 0.999 and pace > 0.05 then
			local d = (p.stride - b.phase + 0.5) % 1 - 0.5
			if b.pruns < 0.05 then
				b.phase = b.phase + d
				b.pphase = b.phase - (p.stride_step or 0)
			else
				b.phase = b.phase + d * T.lock
			end
		end
		own_ball(b, p, has, (p.swing_ticks or 0) > 0 or (tick - c.kick_tick >= 0 and tick - c.kick_tick < T.follow), tick)
		juggling(b.jug, p, tick, cfg, k)
		-- HIS FOOT BRINGS IT ROUND (match/sim/dribble.lua): out to it at once, and back once it is his path's
		local D = b.drag
		local dragging = (p.drag or 0) > 0 and ball.owner == p.id and p.head == nil and not off
		if dragging then
			D.foot = p.drag_foot or 1
		end
		D.pw = D.w
		D.w = D.w + ((dragging and 1 or 0) - D.w) * (dragging and T.drag_in or T.drag_off)

		-- his line
		b.pax, b.pay, b.paz, b.pex, b.pey, b.pez = b.ax, b.ay, b.az, b.ex, b.ey, b.ez
		b.poff, b.pover, b.pfz = b.off, b.over, b.fz
		local r = p.role == "keeper" and cfg.keeper.body_radius or cfg.player.body_radius
		local tall = (p.role == "keeper" and cfg.keeper.stand_height or cfg.player.body_height) - r
		if off then
			local fz = p.feet_z or 0
			local hx, hy, hz = p.hand_x or p.x, p.hand_y or p.y, p.hand_z or (fz + tall)
			if (p.floored or 0) > 0 and not p.hand_x then
				-- (the match only says which way he lies: feet to head, on the grass)
				local w = WAY[p.floor_dir or p.dir] or WAY[1]
				hx, hy, hz = p.x + (tall - r) * -w[2], p.y + (tall - r) * w[1], r
			end
			local ax, ay, az = hx - p.x, hy - p.y, hz - (fz + r)
			local n = sqrt(ax * ax + ay * ay + az * az)
			if n < 1e-6 then
				ax, ay, az, n = 0, 0, 1, 1
			end
			ax, ay, az = ay / n, -ax / n, az / n
			-- The match's line, as it is: a dive, a jump and a getting up all turn it bit by
			-- bit. A slide and a flooring do not: the match has him flat in one tick. There
			-- he goes over in a few (T.over), and is on its line from then on.
			local d = ax * b.ax + ay * b.ay + az * b.az
			if d < T.cut or b.going then
				local u = T.over
				ax, ay, az = b.ax + (ax - b.ax) * u, b.ay + (ay - b.ay) * u, b.az + (az - b.az) * u
				n = sqrt(ax * ax + ay * ay + az * az)
				ax, ay, az = ax / n, ay / n, az / n
				b.going = d < 0.9995
			end
			b.ax, b.ay, b.az = ax, ay, az
			-- the end of him that plays the ball: a keeper's hands and a diving header's head; else his feet
			b.far = p.role == "keeper" or (p.head ~= nil and p.head.kind == 2)
			if b.far then
				b.ex, b.ey, b.ez = k * hy, -k * hx, k * (hz - r) + T.thick
			else
				b.ex, b.ey, b.ez = c.x, c.y, k * fz + T.thick
			end
			b.fz = k * fz
			b.grounded = fz <= 0.02 or hz - r <= 0.02
			b.off = b.off + (1 - b.off) * 0.5
			b.side, b.hands = false, false
			b.over = 0
			if p.role == "keeper" then
				-- a keeper goes over sideways: his chest stays to the pitch
				local G = st.geom.goals[p.k_goal or 1]
				b.side, b.hands = true, true
				b.fx, b.fy = 0, G and G.side or 1 -- (out of his goal: down the pitch from goal 2, here +y)
			elseif p.head then
				local h = p.head
				local s = h.kind == 3 and -1 or 1 -- (an overhead kick: his head goes back, the way he was not facing)
				b.fx, b.fy = s * h.y, -s * h.x
				if h.kind == 3 then
					-- (and on the grass he turns over onto his front, to get up facing the other way, as the match then has him)
					b.over = h.ph <= 2 and 0 or (h.ph == 3 and ease(h.k / max(1, cfg.head.down_ticks)) or 1)
				end
			elseif p.slide then
				b.fx, b.fy = p.slide.y, -p.slide.x
			else
				local w = WAY[p.floor_dir or p.dir] or WAY[1]
				b.fx, b.fy = -w[1], -w[2]
			end
		else
			-- stood up: upright at once if he was, or eased upright from where the match left him
			local u = b.off > 0.02 and T.up or 1
			local ax, ay, az = b.ax * (1 - u), b.ay * (1 - u), b.az + (1 - b.az) * u
			local n = sqrt(ax * ax + ay * ay + az * az)
			b.ax, b.ay, b.az = ax / n, ay / n, az / n
			-- (that end goes with him, to where it is when he stands)
			local ez = b.far and k * (tall - r) + T.thick or T.thick
			b.ex, b.ey, b.ez = b.ex + (c.x - c.px) + (c.x - b.ex - (c.x - c.px)) * u, b.ey + (c.y - c.py) + (c.y - b.ey - (c.y - c.py)) * u, b.ez + (ez - b.ez) * u
			b.off = u == 1 and 0 or b.off * (1 - T.up)
			b.fz, b.grounded = 0, true
			b.going = false
			if u == 1 then
				b.ax, b.ay, b.az, b.side, b.hands, b.over, b.far = 0, 0, 1, false, false, 0, false
				b.ex, b.ey, b.ez = c.x, c.y, T.thick
			end
		end
		if c.jumped then
			b.pax, b.pay, b.paz, b.pex, b.pey, b.pez, b.pfz = b.ax, b.ay, b.az, b.ex, b.ey, b.ez, b.fz
		end
	end
end

-- ------------------------------------------------------------------------ his pose
-- his chest's way, for a body along A that went over from facing fx, fy (on the ground):
-- upright it is that facing, and it turns over with him
local function chest(ax, ay, az, fx, fy)
	local d = ax * fx + ay * fy
	return az * fx, az * fy, -d
end

-- the trunk's turn that lays its length along A with its chest to C (made square to A)
local function solve(ax, ay, az, cx, cy, cz)
	local d = cx * ax + cy * ay + cz * az
	cx, cy, cz = cx - d * ax, cy - d * ay, cz - d * az
	local n = sqrt(cx * cx + cy * cy + cz * cz)
	if n < 1e-6 then
		return nil
	end
	cx, cy, cz = cx / n, cy / n, cz / n
	-- his left: his back x his length
	local lx, ly, lz = -cy * az + cz * ay, -cz * ax + cx * az, -cx * ay + cy * ax
	return { lx, -cx, ax, ly, -cy, ay, lz, -cz, az }
end

-- a turn as the rig's root takes it: rz(yaw) ry(roll) rx(pitch), degrees
local function angles(R)
	if abs(R[7]) > 0.999999 then
		return 0, R[7] < 0 and 90 or -90, deg(atan2(-R[2], R[5]))
	end
	return deg(atan2(R[8], R[9])), deg(asin(-R[7])), deg(atan2(R[4], R[1]))
end

local function clamp(v, lo, hi)
	return v < lo and lo or (v > hi and hi or v)
end

--- Where an end of a posed man is: his feet (between his ankles), or the far end of him
-- (far: his head, or with hands his hands, between the wrists)
function M.end_of(p, far, hands)
	local B = rig.bones(p)
	if not far then
		return (B[13].x + B[14].x) / 2, (B[13].y + B[14].y) / 2, (B[13].z + B[14].z) / 2
	elseif hands then
		return (B[7].x + B[8].x) / 2, (B[7].y + B[8].y) / 2, (B[7].z + B[8].z) / 2
	end
	-- (the middle of his head: up from the neck along his head)
	local h = B[2]
	return h.x + h.R[3] * 0.1, h.y + h.R[6] * 0.1, h.z + h.R[9] * 0.1
end

--- How upright man i is a part of the way through the latest tick: 1 on his feet, 0 laid
-- flat (a keeper down, a slide, a man floored), and between as he goes over or gets up
function M.upright(S, i, u)
	local b = S.men[i].body
	return max(0, min(1, b.paz + (b.az - b.paz) * u))
end

--- Man i's pose a part (0 to 1) of the way through the latest tick, for doll/rig.lua (its
-- root is placed: show it with ground = false). Reads S and changes nothing but its own
-- scratch tables: the pose returned is his until the next call for him.
function M.pose(S, i, u)
	local T = M.tune
	local c = S.men[i]
	local b = c.body
	local x, y, yaw = c.x - (c.x - c.px) * (1 - u), c.y - (c.y - c.py) * (1 - u), c.yaw -- (at the tick itself, exactly the match's place)
	local p = anim.mix(b.pj, b.j, u, b.scratch)
	local own, r = p.own, p.root
	local lean, roll, twist = r.pitch, r.roll, r.yaw
	local lift = b.pfz + (b.fz - b.pfz) * u

	-- his head, round to the ball (as far as a head goes, and not at all to one behind him)
	local ball = S.ball
	local bx, by = ball.px + (ball.x - ball.px) * u - x, ball.py + (ball.y - ball.py) * u - y
	local fx, fy = sin(yaw), -cos(yaw)
	local to = deg(atan2(bx * cos(yaw) + by * sin(yaw), bx * fx + by * fy))
	local see = (1 - own.head) * ease((140 - abs(to)) / 50) * T.look
	p.head.turn = p.head.turn + clamp(to, -70, 70) * see

	-- running: the run cycle over as much of each part of him as the pose leaves it
	local g = b.pruns + (b.runs - b.pruns) * u
	local feet = false
	if g > 0.002 then
		local phase = (b.pphase + (b.phase - b.pphase) * u) % 1
		local run = anim.cycle(kick.RUN, phase, b.run)
		local style = M.ARMS[M.arms] or M.arms_own
		if style and not style.same then
			run_arms(run, style) -- (the trial: ARMS under MENU)
		end
		for n = 1, #PARTS do
			local part = PARTS[n]
			local w = g * (1 - own[part])
			if w > 0 then
				local tp, tr = p[part], run[part]
				if part == "root" then
					lean, roll, twist = lean + (tr.pitch - lean) * w, roll + (tr.roll - roll) * w, twist + (tr.yaw - twist) * w
					lift = lift + kick.run_lift(phase) * w
				else
					for key, v in pairs(tp) do
						tp[key] = v + ((tr[key] or 0) - v) * w
					end
				end
			end
		end
		lean = lean + (b.plean + (b.lean - b.plean) * u) * T.lean_go * (1 - own.root)
		feet = true
	end

	-- his line: upright, he is stood at his place and faces as he faces
	local ax, ay, az = b.pax + (b.ax - b.pax) * u, b.pay + (b.ay - b.pay) * u, b.paz + (b.az - b.paz) * u
	local off = b.poff + (b.off - b.poff) * u
	r.x, r.y, r.lift = x, y, lift
	if az > 0.99999 and off < 0.001 then
		r.pitch, r.roll, r.yaw = lean, roll, deg(yaw) + twist
		-- His foot on his ball as he stops (kicking's trap): up first and then over it, so
		-- that the boot goes over the ball and not through it, and it rests on the ball's
		-- shoulder, on the foot's own side, toes up.
		local tr, on = b.trap, 0
		if tr then
			local K = kick.tune
			local t = S.st.tick - 1 + u
			local at = t - tr.t
			on = ease((at - K.trap_from) / (K.trap_on - K.trap_from)) * (1 - ease((at - K.trap_on - K.trap_hold) / K.trap_down))
			if tr.off then
				on = on * (1 - ease((t - tr.off) / 4))
			end
		end
		if on > 0.001 then
			local K = kick.tune
			local big = S.r * (1 - 1 / S.size) -- (how much more the match's ball's radius is than the model's own)
			r.pitch = r.pitch + 3 * on
			p.head.nod = p.head.nod + 18 * on
			local A = rig.bones(p)[14] -- (his right ankle, as the pose has it)
			local lx, ly = cos(yaw), sin(yaw)
			local a, l = bx * fx + by * fy, bx * lx + by * ly
			local over, up = on * on, 1 - (1 - on) * (1 - on)
			local ta, tl = a - K.trap_back - big * T.trap_back_k, l - K.trap_side
			local tx, ty = x + fx * ta + lx * tl, y + fy * ta + ly * tl
			rig.reach(p, "leg_r", A.x + (tx - A.x) * over, A.y + (ty - A.y) * over,
				A.z + (K.trap_up + big * T.trap_up_k - A.z) * up + 0.03 * sin(math.pi * on), K.trap_toe * on, 0)
			kick.ground_feet(p, "leg_r", 1)
		elseif feet or own.leg_r > 0.01 or own.leg_l > 0.01 then -- (standing as he stands, his boots are on the grass already)
			kick.ground_feet(p)
		end
		-- His foot brings it round: he leans out to the side it is on, that leg out to it and its
		-- sole on the ball, by as much as the ball is to that side of him (one in front of
		-- him he just runs onto), and his other arm out.
		local D = b.drag
		local dw = D.pw + (D.w - D.pw) * u
		if dw > 0.002 then
			local lx, ly = cos(yaw), sin(yaw)
			local s = D.foot == 1 and -1 or 1 -- (his left is +)
			local q = dw * clamp((s * (bx * lx + by * ly) - T.drag_from) / (T.drag_full - T.drag_from), 0, 1)
			if q > 0.002 then
				local K = kick.tune
				local part = D.foot == 1 and "leg_r" or "leg_l"
				local arm = D.foot == 1 and p.arm_l or p.arm_r
				r.roll = r.roll + T.drag_roll * s * q
				r.lift = r.lift - T.drag_sink * q
				p.head.nod = p.head.nod + 10 * q
				arm.abd = arm.abd + T.drag_arm * q
				local An = rig.bones(p)[D.foot == 1 and 14 or 13] -- (that ankle, as the pose has it)
				local big = S.r * (1 - 1 / S.size)
				local tx, ty = x + bx - lx * s * T.drag_near, y + by - ly * s * T.drag_near
				local tz = K.trap_up + big * T.trap_up_k
				rig.reach(p, part, An.x + (tx - An.x) * q, An.y + (ty - An.y) * q, An.z + (tz - An.z) * q, K.trap_toe * 0.6 * q, 0)
				kick.ground_feet(p, part, q)
			end
		end
		-- His keepie-uppies: his arms out, his knees soft, his eyes on it, and what the
		-- touch is made with brought to the ball: a boot up under it (forward first and
		-- then up, so that it comes up under the ball and not through it), a knee (up
		-- first, as he leans back out of its way), or the top of his head (a dip, and up).
		local J = b.jug
		local at = J.pat + (J.at - J.pat) * u
		local A, B = J.a, J.b
		local wa, wb = A.pw + (A.w - A.pw) * u, B.pw + (B.w - B.pw) * u
		if at > 0.002 or wa > 0.002 or wb > 0.002 then
			local lx, ly = cos(yaw), sin(yaw)
			local bz = ball.pz + (ball.z - ball.pz) * u
			local knee, head, dip = 0, 0, 0
			for s = 1, 2 do
				local X, w = s == 1 and A or B, s == 1 and wa or wb
				if X.kind == 2 then
					knee = max(knee, w)
				elseif X.kind == 3 then
					head = max(head, w)
					if s == 2 then
						dip = 4 * w * (1 - w) -- (down on the way to it, up as he meets it)
					end
				end
			end
			local K, H = T.jug_knee, T.jug_head
			r.lift = r.lift - T.jug_sink * at - 0.008 * knee - H[3] * dip
			r.pitch = r.pitch - (2 + K[4]) * knee + H[1] * head
			-- (his eyes on it: down to a ball at his feet, up to one over him; under it, his head as it meets it)
			local ah = bx * fx + by * fy
			local look = max(-38, min(42, -deg(atan2(bz - T.jug_eye, abs(ah) + 0.12)) * 0.85))
			p.head.nod = p.head.nod + ((look + (H[2] - look) * head) - p.head.nod) * max(at, head)
			for _, arm in ipairs({ p.arm_l, p.arm_r }) do
				arm.abd, arm.bend = arm.abd + (T.jug_arms + 10 * head) * at, arm.bend + T.jug_bend * at
			end
			local B13 = rig.bones(p)
			local done = {}
			for s = 2, 1, -1 do -- (the touch he is going to first: it has the leg, if both would)
				local X, w = s == 1 and A or B, s == 1 and wa or wb
				if w > 0.002 and X.kind ~= 3 then
					local part = X.side == 1 and "leg_r" or "leg_l"
					if not done[part] then
						done[part] = true
						local arm, other = X.side == 1 and p.arm_l or p.arm_r, X.side == 1 and p.arm_r or p.arm_l
						arm.flex, other.flex = arm.flex + 14 * w, other.flex - 14 * w -- (against the leg that is up)
						local An = B13[X.side == 1 and 14 or 13] -- (that ankle, as the pose has it)
						local px, py = x + fx * X.l + lx * X.s, y + fy * X.l + ly * X.s -- (the ball's place at that touch)
						if X.kind == 2 then
							local over, up = w * w, 1 - (1 - w) * (1 - w)
							local tx, ty, tz = px + fx * K[1], py + fy * K[1], X.z + S.r + K[2]
							rig.reach(p, part, An.x + (tx - An.x) * over, An.y + (ty - An.y) * over, An.z + (max(tz, An.z) - An.z) * up, K[3] * w, 0)
						else
							local over, up = 1 - (1 - w) * (1 - w), w * w
							local tx, ty, tz = px - fx * T.jug_back, py - fy * T.jug_back, max(X.z, T.jug_low)
							rig.reach(p, part, An.x + (tx - An.x) * over, An.y + (ty - An.y) * over, An.z + (max(tz, An.z) - An.z) * up, X.toe * w, 0)
						end
					end
				end
			end
			kick.ground_feet(p)
		end
		return p
	end

	-- off his feet: along the match's line, his chest as he went over (a keeper's to the pitch)
	local n = sqrt(ax * ax + ay * ay + az * az)
	ax, ay, az = ax / n, ay / n, az / n
	local cx, cy, cz
	if b.side then
		cx, cy, cz = b.fx, b.fy, 0
	else
		cx, cy, cz = chest(ax, ay, az, b.fx, b.fy)
		local over = (b.pover + (b.over - b.pover) * u) * math.pi
		if over > 0 then -- (turned over about his length)
			local s, co = sin(over), cos(over)
			cx, cy, cz = cx * co + (ay * cz - az * cy) * s, cy * co + (az * cx - ax * cz) * s, cz * co + (ax * cy - ay * cx) * s
		end
	end
	-- (and as the match stands him up again, round to the way he now faces)
	local kx, ky, kz = chest(ax, ay, az, fx, fy)
	local w = min(1, off)
	local mx, my, mz = cx * w + kx * (1 - w), cy * w + ky * (1 - w), cz * w + kz * (1 - w)
	local R = solve(ax, ay, az, mx, my, mz) or solve(ax, ay, az, cx, cy, cz) or solve(ax, ay, az, kx, ky, kz) or rig.rz(deg(yaw))
	R = rig.mul(R, rig.mul(rig.mul(rig.rz(twist), rig.ry(roll)), rig.rx(lean)))
	r.pitch, r.roll, r.yaw = angles(R)

	-- where: by as much as he is over, the end of him that plays the ball where the match
	-- has it (upright, a jump: he is as high as the match has his feet); on the grass when
	-- the match has him there, and never under it
	local lie = 1 - max(0, az)
	if lie > 0.001 then
		local dx, dy, dz = M.end_of(p, b.far, b.hands)
		local ex, ey, ez = b.pex + (b.ex - b.pex) * u, b.pey + (b.ey - b.pey) * u, b.pez + (b.ez - b.pez) * u
		r.x, r.y, r.lift = x + (ex - dx) * lie, y + (ey - dy) * lie, lift + (ez - dz) * lie
	end
	local low = rig.lowest(rig.transforms(p, false))
	if b.grounded or low < 0 then
		r.lift = r.lift - low
	end
	return p
end

return M
