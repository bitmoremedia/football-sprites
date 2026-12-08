-- match/sim/slide.lua
-- THE SLIDING TACKLE (plan 77; the owner, 29 Nov 2026: "A controlled player
-- will perform a sliding tackle if they do not have the ball, and the fire
-- button is tapped ... Straight through the back is 100% a foul. A diagonal
-- through the back is 75% a foul"). Team match only: the config section
-- `slide` (match/config/fixture_defaults.lua) is there or it is off; the
-- kick-about has none and never slides.
--
-- THE PRESS (M.begin, from kick.step, on the tick the kick button goes down,
-- a person's or a brain's, after the header and the through ball and before
-- any swing opens). It is a slide when all of these hold (M.can):
--   * slide.on is 1;
--   * he is free: outfield, in the match, on his feet (not floored, not in a
--     header or a slide), not run-locked by a keeper, not running back, not
--     watching his kick, no chip wait, touch_cooldown and kick_cooldown 0 (a
--     man just robbed, or who has just kicked, does not slide on a double
--     tap);
--   * the ball is live (M.live): nobody's hands, in no goal, no restart,
--     penalty or free kick pending, no pause, no goal timer, not out, in a
--     half;
--   * it is not his nor a team-mate's at his feet (owner 0 or an opponent),
--     and no pass of his own side is on its way (that press is control.lua's
--     remembered press);
--   * an opponent has it, or it is free and his foot cannot strike it this
--     tick (kick.can_reach, and not dribble.cut_off: a free ball in his kick
--     zone is struck first time, as ever).
-- That press is spent (kick_spent 1, any open swing closed; under the press
-- strike his controller's ps stays PS_NONE, kick.lua). A "slide" event.
--
-- THE SLIDE. He goes the way he faces on that tick (the press tick's stick
-- has already turned him, as for any press), one of the 8, never steered.
--   ph 1  sliding: launched at player.pace x slide.speed_k, losing
--         slide.decel m/s each second until he stops (pace is the only
--         rating in it);
--   ph 2  on the grass for slide.down_ticks;
--   ph 3  getting up for slide.rise_ticks; then p.slide is removed and he is
--         on his feet where his feet are, facing the way he slid.
-- Until then his pad neither moves nor kicks (world.step 4 runs M.move in
-- place of player.step, kick.step runs M.step in place of his foot), he
-- gathers nothing, and the walls and goal frames hold him (player.hold_in).
--
-- HIS BODY is one solid piece, FEET LEADING: his feet are (p.x, p.y, feet_z
-- 0), his head end trails behind him, (hand_x, hand_y) = (p.x, p.y) - (x, y)
-- x len (len = player.body_height - 2 body_radius), hand_z = body_radius
-- (the header's and the keeper's field names, so the view draws them the
-- same way). Getting up (ph 3) his head end comes up over his feet.
--
-- THE BALL (each tick of ph 1, while hit and foul are 0, the ball first): a
-- ball whose bottom is below slide.ball_high, whose middle is within
-- body_radius + ball.radius of his body (the segment, seen from above), that
-- is live, free or an opponent's, and is there for him (not
-- dribble.cut_off), is KNOCKED along the way he slides at slide.knock_speed,
-- on the grass (no loft, no spin, no aftertouch, any flight plan or lift
-- ended: ball.launch). An opponent who had it loses it (dribble.release,
-- reason "tackle") and cannot gather any ball for take.retake_ticks.
-- ball.last_touch is the slider. A "tackle" event. Once a slide, never
-- twice; after it his body stops nothing.
--
-- THROUGH THE BACK (then, only while he has not touched the ball): his body
-- touching the body of the OPPONENT WHO HAS THE BALL (outfield; that man's
-- circle against the slider's segment, two body radii) is judged, once a
-- slide (judged = his id):
--   * from behind: the slider's feet are behind the man's centre along the
--     way the man faces; and the slide's way against the way he faces: the
--     same = STRAIGHT THROUGH THE BACK, slide.foul_back; one eighth of a turn
--     off = A DIAGONAL, slide.foul_diag;
--   * anything else (square, from the front, not from behind):
--     slide.foul_side.
--   The chance 1 or more: a foul; 0 or less: not; between: ONE draw from
--   state.rng (the roll the owner asked for on 29 Nov 2026; nothing else
--   here draws).
-- A FOUL: the man is floored (player.floor: slide.floor_ticks, lying the way
-- the slide went), he loses the ball (dribble.release, reason "foul"), the
-- slider slides on touching nothing more (foul = 1); a "foul" event, which
-- fixture.lua gives (a penalty, the dial free kick or the plain free kick).
-- NOT a foul: nothing happens, the slide goes on and may still reach the
-- ball (a clean tackle).
-- Anybody else he slides through (a man without the ball, a team-mate, a
-- keeper) passes through him: he has no body (contact.lua).
--
-- State: p.slide, only there while it lasts (absent = not):
--   dir the way he slides (1..8); x, y its unit vector; v m/s now; ph 1
--   sliding, 2 down, 3 getting up; k ticks in ph; t ticks since the press;
--   hit 1 once he has knocked the ball; foul 1 once he has fouled; judged
--   the id of the man whose touch was judged (0 = none yet).
--   With it p.feet_z, hand_x, hand_y, hand_z (his body's two ends).
-- Events:
--   "slide"  { player, x, y, dir }                at the press
--   "tackle" { player, from (the man who had it, 0 = nobody), x, y (the
--              ball), dir }                       the ball is knocked
--   "foul"   { by, on, x, y (the man), dir, back (1 straight, 2 diagonal,
--              0 any other way), chance }         through the back
--
-- This file cannot load kick.lua (kick.lua loads it): kick is handed in.

local trig = require("match.sim.trig")
local vec = require("match.sim.vec")
local events = require("match.sim.events")
local ball = require("match.sim.ball")
local dribble = require("match.sim.dribble")
local player = require("match.sim.player")
local back_pass = require("match.sim.back_pass")
local rng = require("match.sim.rng")

local M = {}

local sqrt = math.sqrt
local whole = vec.whole

M.SLIDING, M.DOWN, M.RISING = 1, 2, 3
M.STRAIGHT, M.DIAGONAL = 1, 2 -- (the "foul" event's back)

-- The longest a slide is looked ahead (M.reach) or counted down (M.left), ticks.
local MOST = 600

-- His body's length between its two end middles, and the end's radius.
local function body(cfg)
	local r = cfg.player.body_radius
	if not (r > 0) then
		r = 0
	end
	local len = cfg.player.body_height - 2 * r
	if not (len > 0) then
		len = 0
	end
	return len, r
end

local function player_of(state, id)
	local p = state.players[id]
	if type(p) == "table" and p.id == id then
		return p
	end
	return nil
end

--- Is the sliding tackle on in this state's config?
function M.on(state)
	local sc = state.cfg.slide
	return sc ~= nil and sc.on == 1
end

--- Is the ball live for a slide (see THE PRESS)?
function M.live(state)
	local b = state.ball
	if b.held_by ~= 0 or b.in_goal ~= 0 or state.penalty ~= nil then
		return false
	end
	if state.free_kick ~= nil and state.free_kick.stage ~= "taken" then
		return false
	end
	local fx = state.fixture
	if fx == nil or fx.restart ~= nil or (fx.out_wait or 0) > 0 or (fx.goal_timer or 0) > 0 or (fx.pause or 0) > 0 then
		return false
	end
	return fx.phase == "first_half" or fx.phase == "second_half"
end

-- Is p free to slide (see THE PRESS)?
local function free(p)
	return p.role == "outfield" and not p.out and p.slide == nil and p.head == nil and (p.floored or 0) <= 0
		and (p.run_lock or 0) == 0 and p.run_back == 0 and p.watch_ticks == 0 and (p.chip_wait or 0) == 0
		and p.touch_cooldown == 0 and p.kick_cooldown == 0
end

--- Would a press of the kick button by p, this tick, be a slide (THE PRESS)?
-- It changes nothing.
function M.can(state, p, kick)
	if not M.on(state) or not free(p) or not M.live(state) then
		return false
	end
	local fx = state.fixture
	if fx.pass_by ~= 0 and fx.pass_team == p.team then
		return false -- his side's pass on its way: control.lua's remembered press
	end
	local b = state.ball
	if b.owner ~= 0 then
		local o = player_of(state, b.owner)
		return o ~= nil and o.team ~= p.team
	end
	return not (kick.can_reach(state, p) and not dribble.cut_off(state, p))
end

-- How near (squared) the point (qx, qy) is to the segment from (ax, ay) to
-- (hx, hy), seen from above.
local function seg_d2(ax, ay, hx, hy, qx, qy)
	local dx, dy = hx - ax, hy - ay
	local l2 = dx * dx + dy * dy
	local f = 0
	if l2 > 1e-12 then
		f = ((qx - ax) * dx + (qy - ay) * dy) / l2
		if f < 0 then
			f = 0
		elseif f > 1 then
			f = 1
		end
	end
	local ex, ey = qx - (ax + dx * f), qy - (ay + dy * f)
	return ex * ex + ey * ey
end

-- THE BALL's touch (see the header): a ball at (bx, by) with its bottom at bz
-- against a body from (ax, ay) to (hx, hy).
local function ball_touches(cfg, ax, ay, hx, hy, bx, by, bz)
	if not (bz < cfg.slide.ball_high) then
		return false
	end
	local _, r = body(cfg)
	local reach = r + cfg.ball.radius
	return seg_d2(ax, ay, hx, hy, bx, by) <= reach * reach
end

-- THROUGH THE BACK's touch: a man at (ox, oy) against the body.
local function man_touches(cfg, ax, ay, hx, hy, ox, oy)
	local _, r = body(cfg)
	local reach = 2 * r
	return seg_d2(ax, ay, hx, hy, ox, oy) <= reach * reach
end

-- His body's two ends now (see HIS BODY).
local function pose(state, p, s)
	local cfg = state.cfg
	local len, r = body(cfg)
	local sx, cz = 1, 0 -- his axis: along the grass (sx), up (cz)
	if s.ph == M.RISING then
		local m = whole(cfg.slide.rise_ticks, 1)
		local u = s.k / m
		if u > 1 then
			u = 1
		end
		sx, cz = vec.normalize(1 - u, u)
	end
	p.feet_z = 0
	p.hand_x, p.hand_y = p.x - s.x * len * sx, p.y - s.y * len * sx
	p.hand_z = r + len * cz
end

--- Kick.step, the press: is it a slide (M.can)? Starts it, and knocks a ball
-- that is on him already. Returns true if it did.
function M.begin(state, p, kick)
	if not M.can(state, p, kick) then
		return false
	end
	local sc = state.cfg.slide
	local d = p.dir
	local x, y = trig.dir_vec(d)
	local v = player.pace(state, p) * sc.speed_k
	if not (v > 0) then
		v = 0
	end
	local s = { dir = d, x = x, y = y, v = v, ph = M.SLIDING, k = 0, t = 0, hit = 0, foul = 0, judged = 0 }
	p.slide = s
	p.swing_ticks = 0
	p.chip_wait = nil
	p.kick_spent = 1 -- the rest of this press does nothing
	p.move_dir = 0
	p.speed, p.vx, p.vy = v, x * v, y * v
	pose(state, p, s)
	local e = events.emit(state, "slide")
	e.player = p.id
	e.x, e.y = p.x, p.y
	e.dir = d
	M.step(state, p, kick)
	return true
end

-- THE BALL is knocked (see the header).
local function knock(state, p, s, kick)
	local b = state.ball
	local from = b.owner
	if from ~= 0 then
		local o = player_of(state, from)
		dribble.release(state, "tackle")
		local tc = state.cfg.take
		local back = tc and whole(tc.retake_ticks, 0) or 0
		if o ~= nil and o.touch_cooldown < back then
			o.touch_cooldown = back -- he cannot gather any ball for a while
		end
	end
	local k = state.cfg.slide.knock_speed
	if not (k > 0) then
		k = 0
	end
	ball.launch(b, s.x * k, s.y * k, 0, 0, p.id)
	kick.cancel_aftertouch(b)
	s.hit = 1
	local e = events.emit(state, "tackle")
	e.player = p.id
	e.from = from
	e.x, e.y = b.x, b.y
	e.dir = s.dir
end

--- The chance that a slide along `dir` into man o, the slider's feet at
-- (ax, ay), is a foul, and how it came through his back (THROUGH THE
-- BACK): M.STRAIGHT, M.DIAGONAL or 0. It changes nothing.
function M.chance(state, o, dir, ax, ay)
	local sc = state.cfg.slide
	if (ax - o.x) * o.fx + (ay - o.y) * o.fy < 0 then
		local turn = trig.turn_steps(o.dir, dir)
		if turn == 0 then
			return sc.foul_back, M.STRAIGHT
		elseif turn == 1 then
			return sc.foul_diag, M.DIAGONAL
		end
	end
	return sc.foul_side, 0
end

-- THROUGH THE BACK: his body has touched o, the man with the ball.
local function judge(state, p, s, o)
	s.judged = o.id
	local sc = state.cfg.slide
	local chance, back = M.chance(state, o, s.dir, p.x, p.y)
	local foul
	if not (chance > 0) then
		foul = false
	elseif chance >= 1 then
		foul = true
	else
		foul = rng.float(state.rng) < chance -- the one roll (see the header)
	end
	if not foul then
		return
	end
	s.foul = 1
	if state.ball.owner == o.id then
		dribble.release(state, "foul")
	end
	if o.role == "outfield" then
		player.floor(o, whole(sc.floor_ticks, 1), s.dir) -- (a keeper is not floored: plan 82 B; the foul stands)
	end
	local e = events.emit(state, "foul")
	e.by = p.id
	e.on = o.id
	e.x, e.y = o.x, o.y
	e.dir = s.dir
	e.back = back
	e.chance = chance
end

--- Kick.step for a man in a slide (world step 5, after everybody has moved):
-- does his body knock the ball, or go through the back of the man with it?
function M.step(state, p, kick)
	local s = p.slide
	pose(state, p, s) -- (contact.lua may have moved him since M.move)
	if s.ph ~= M.SLIDING or s.hit ~= 0 or s.foul ~= 0 or not M.live(state) then
		return
	end
	local cfg = state.cfg
	local b = state.ball
	local o = b.owner ~= 0 and player_of(state, b.owner) or nil
	if o ~= nil and o.team == p.team then
		return -- a team-mate's ball: his body passes it by
	end
	if not dribble.cut_off(state, p) and ball_touches(cfg, p.x, p.y, p.hand_x, p.hand_y, b.x, b.y, b.z) then
		knock(state, p, s, kick)
		return
	end
	-- (the man with the ball may be his keeper playing it with his feet: plan 82 B)
	if o ~= nil and s.judged == 0 and (o.role == "outfield" or back_pass.on(state, o)) and not o.out and (o.floored or 0) <= 0
		and man_touches(cfg, p.x, p.y, p.hand_x, p.hand_y, o.x, o.y) then
		judge(state, p, s, o)
	end
end

-- The slide is over: he is on his feet, himself again.
local function finish(p)
	player.end_slide(p)
	p.speed, p.vx, p.vy = 0, 0, 0
	p.move_dir = 0
end

--- World step 4 for a man in a slide, in place of player.step (not a man
-- the keeper has floored).
function M.move(state, p)
	local sc = state.cfg.slide
	local dt = state.dt
	local s = p.slide
	s.t = s.t + 1
	s.k = s.k + 1
	if s.ph == M.SLIDING then
		s.v = s.v - sc.decel * dt
		if not (s.v > 0) then
			s.v = 0
			s.ph, s.k = M.DOWN, 0
		end
	elseif s.ph == M.DOWN then
		if s.k >= whole(sc.down_ticks, 0) then
			s.ph, s.k = M.RISING, 0
		end
	elseif s.k >= whole(sc.rise_ticks, 1) then
		finish(p)
		return
	end
	local x0, y0 = p.x, p.y
	p.move_dir = 0
	p.speed = s.v
	p.vx, p.vy = s.x * s.v, s.y * s.v
	p.x, p.y = x0 + p.vx * dt, y0 + p.vy * dt
	local xf, yf = p.x, p.y
	player.hold_in(state, p)
	if (p.x ~= xf or p.y ~= yf) and dt > 0 then
		p.vx, p.vy = (p.x - x0) / dt, (p.y - y0) / dt -- held up by a wall or a net
	end
	pose(state, p, s)
end

--- Is p in the first part of a slide (a person is not switched off him)?
function M.busy(state, p)
	local s = p.slide
	return s ~= nil and s.ph == M.SLIDING
end

--- Ticks before p is on his feet again (0 = he is): a slider's time down
-- is a wait (race.lua), as a floored man's is.
function M.left(state, p)
	local s = p.slide
	if s == nil then
		return 0
	end
	local sc = state.cfg.slide
	local down, rise = whole(sc.down_ticks, 0), whole(sc.rise_ticks, 1)
	if s.ph == M.SLIDING then
		local per = sc.decel * state.dt
		local n = MOST
		if per > 0 then
			n = whole(s.v / per, 0) + 1
			if n > MOST then
				n = MOST
			end
		end
		return n + down + rise
	elseif s.ph == M.DOWN then
		local n = down - s.k
		return ((n > 0) and n or 0) + rise
	end
	local n = rise - s.k
	return (n > 0) and n or 0
end

-- Scratch for M.reach (rewritten before every read): a stand-in for the
-- slider that player.hold_in can hold.
local proxy = { x = 0, y = 0, fx = 1, fy = 0 }

--- For a brain (plan 77 section 8; pure, it changes nothing): a press by p
-- now with the stick along `dir`. The press tick he runs one tick along dir
-- at his pace (the press tick's stick still moves him) and the slide starts
-- there; the ball's owner (if any) runs on exactly as he is going this tick
-- and the ball stays where it is against him (a free ball rolls on at its
-- ground velocity, no friction). The slide's own ticks are stepped forward
-- with the real numbers and the real touches. Returns what happens first:
-- 1 his body reaches the ball (clean), 2 it touches the carrier's body
-- first, 0 neither before he stops (or no slide: the ball is not live, a
-- team-mate's, not there for him); and the tick it happens on (0 = the
-- press tick).
function M.reach(state, p, dir)
	local cfg = state.cfg
	local sc = cfg.slide
	if sc == nil or dir < 1 or dir > 8 or not M.live(state) then
		return 0, 0
	end
	local b = state.ball
	local o = nil
	if b.owner ~= 0 then
		o = player_of(state, b.owner)
		if o == nil or o.team == p.team then
			return 0, 0
		end
	elseif dribble.cut_off(state, p) then
		return 0, 0
	end
	local dt = state.dt
	local len = body(cfg)
	local ux, uy = trig.dir_vec(dir)
	local pace = player.top_speed(cfg, p) -- (he has not the ball: his full pace)
	local v = pace * sc.speed_k
	if not (v > 0) then
		v = 0
	end
	local bx, by, bvx, bvy = b.x, b.y, b.vx, b.vy
	local ox, oy, ovx, ovy = 0, 0, 0, 0
	if o ~= nil then
		ox, oy, ovx, ovy = o.x, o.y, o.vx, o.vy
		bvx, bvy = ovx, ovy
	end
	local bz = b.z
	-- the press tick: his run, then the slide from there
	proxy.x, proxy.y, proxy.fx, proxy.fy = p.x + ux * pace * dt, p.y + uy * pace * dt, ux, uy
	player.hold_in(state, proxy)
	for k = 0, MOST do
		if k > 0 then
			v = v - sc.decel * dt
			if not (v > 0) then
				return 0, k
			end
			proxy.x, proxy.y = proxy.x + ux * v * dt, proxy.y + uy * v * dt
			player.hold_in(state, proxy)
		end
		bx, by = bx + bvx * dt, by + bvy * dt
		ox, oy = ox + ovx * dt, oy + ovy * dt
		local hx, hy = proxy.x - ux * len, proxy.y - uy * len
		if ball_touches(cfg, proxy.x, proxy.y, hx, hy, bx, by, bz) then
			return 1, k
		end
		if o ~= nil and man_touches(cfg, proxy.x, proxy.y, hx, hy, ox, oy) then
			return 2, k
		end
	end
	return 0, MOST
end

return M
