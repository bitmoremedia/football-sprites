-- match/sim/player.lua
-- Player movement under the 8-direction lock.
--
-- A player is always in one of two states: running flat out in one of the 8
-- directions, or slowing to a stop. There is no walking, no sprint button and
-- no turning: the stick (already snapped to 8 directions by match/sim/input.lua)
-- is the direction of travel.
--
--   * Stick pushed: the facing becomes the stick direction ON THIS TICK and
--     he is at his full running speed ON THIS TICK, from a standing start and
--     through any turn. There is one pace only: no acceleration, no turn
--     rate, no arc, no speed lost in a turn and no blend of the old and new
--     directions. (Owner's rule: "one pace only and it starts immediately".)
--   * Stick neutral: the speed falls by decel to zero; the facing is kept
--     (in the team match a CPU man standing still turns to watch the ball:
--     match/sim/watch.lua, plan 45 A).
--   * Top speed = cfg.player.top_speed, the same for everybody. The analogue
--     length of the stick never matters. (The team match only, whose config
--     has fixture.carry_pace: a man with the ball at his feet runs at that
--     share of it, M.pace. The sandbox never reaches it.)
--   * The kick button locks the run (plan 13, the owner's rule). The tick
--     the button goes down the stick still counts. From the next tick, until
--     that press's kick has gone (the ball is struck or the swing misses:
--     kick.lua) or the button is let go, the stick neither moves nor turns
--     him: he keeps running the way he was, or keeps slowing and standing
--     with the facing he had. The tick of the release is still locked, so a
--     pass leaves the way he was going. The stick is then free for
--     aftertouch the moment the ball is struck. A tap finish that waits
--     for a second tap (kick.lua THE CHIP, p.chip_wait) keeps the lock
--     through the wait.
--   * After a POWER kick he stands and watches it (plan 14, the owner's
--     rule): kick.strike stops him dead on the spot and sets watch_ticks
--     (cfg.kick.watch_ticks). While it runs, move() ignores the direction it
--     is given: he neither moves nor turns, so the stick only bends the ball.
--   * After his goal he runs back to the halfway line on his own (plan 41,
--     the owner's rule): while p.run_back is 1 player.step ignores his pad
--     and runs him straight back toward his own half, slowing to a stop on
--     the halfway line (or where he stands, if he is already in his own
--     half); behind the back of a net he first steps out to its side. Once
--     he starts slowing there run_back is 2: he only slows, then stands,
--     still off the stick, until the mode's restart gives him back (the
--     kick-about's respawn, sandbox.lua, or the team match's kick-off,
--     fixture.lua: each sets it through M.start_run_back and clears it
--     through M.end_run_back). In the team match a CPU man's brain still
--     fills his pad, and it is ignored here just as a person's stick is.
--     If his celebration is the aeroplane (p.celebration 3) he weaves back
--     in one full S of diagonals, then to halfway (plan 42, weave()).
--     That is the kick-about. In the team match (plan 79; the owner, 30 Nov
--     2026: "after a goal all players should run back to position (and not
--     wait for the celebrating player)") EVERY outfield man of both sides
--     runs back from the goal, to his kick-off place (p.back_x, p.back_y,
--     set by fixture.lua through M.start_return), by the 8 ways at his own
--     pace like any run (keeping the way he is going while the place is
--     within fixture.steady of it, as the brains' runs do), and lets go of
--     the stick to stop on it; the scorer's aeroplane flies its S first.
--     Who celebrates, and when (p.celebration, p.cel_at, p.cel_end), is the
--     mode's: M.celebrating says whether he is celebrating on a tick.
--   * FLOORED (plan 65): a man the keeper's dive at feet took down
--     (keeper.lua HE TAKES THE MAN) lies where he was hit for
--     keeper.floor_ticks. While p.floored > 0 player.step ignores his pad
--     (a person's stick and buttons, or his brain's frame) and he stands
--     still on the spot without turning; world.step gives him no kick and
--     no close control (so he cannot kick, tackle, challenge, gather or be
--     hit by the ball), contact.lua gives him no body, and the brains and
--     the game's pass seeking never pick him (seek.lua, through.lua, brain
--     a, race.lua counts his time down as a wait). It counts down here, one
--     a tick; on the tick it runs out he stands up where he lay (the field
--     is removed; he does not move that tick) and is back in play.
--   * THE KEEPER HAS HIM (plan 65; the owner, 28 Nov 2026: "it shouuldn't
--     be possible to tiurn away, if the keeper commits he needs to take
--     down then man"). From the tick a keeper goes down at the feet of the
--     man with the ball (keeper.lua come_out) that man's run is LOCKED:
--     p.run_lock is the keeper's id. Until the keeper's body has floored
--     him or the dive is over (the keeper's k_take is no longer 1, or he
--     has marked somebody else: M.run_locked checks it every tick and
--     removes a lock that no longer holds), the stick of whoever drives
--     him (pad or brain) neither turns, stops nor moves him: he keeps
--     going exactly as he was (move_dir; standing if he was standing), as
--     the kick press locks the run, and a standing man does not turn to
--     watch the ball. He may still strike the ball (both presses, the
--     press strike, Triangle's through ball); a strike during the lock
--     does not stop him to watch it (kick.lua), and Triangle does not
--     switch a person away from him (control.lua).
--   * ANY WAY (this repo's spike; the team match's fixture.any_way and
--     any_way_cpu). A pad that is not snapped (match/sim/input.lua: pad.ux,
--     pad.uy) runs him exactly where its stick points: his facing (fx, fy)
--     and his travel are that unit vector, on that tick, at his one pace, as
--     above. dir and move_dir are still the nearest of the 8 ways to it, for
--     every rule that counts in them; nothing may take (fx, fy) to be dir's
--     vector. Where "he keeps running the way he was" is said below, it is
--     that vector he keeps. A snapped pad, or anything else that runs him by
--     one of the 8 ways, puts him back on it exactly. p.any (true, only
--     there on a man who has been run this way) says his facing may be off
--     the 8 ways.
--   * The player is kept inside the walls and cannot run through the side
--     or back netting of a goal (he can run in through the mouth). At a wall
--     or railing end the barrier on the goal line keeps him in. While a
--     wall or net holds him up, (vx, vy) reports how he actually moved (zero
--     if he is pinned head-on, along the wall if he is sliding) and speed
--     stays the speed his legs are running at.
--
-- Per-player fields this module owns (all set by player.init):
--   speed           m/s, scalar: his running speed. (vx, vy) is exactly
--                   speed * (fx, fy) unless a wall or net is holding him up
--   move_dir        the direction 1..8 the player was told to run this tick,
--                   0 = no push (slowing or standing)
--   dir, fx, fy     facing: direction index 1..8 and its unit vector
--   touch_cooldown  ticks until he can gather a ball again: set by his kick and
--                   by losing or letting go of the ball (dribble.lua, kick.lua).
--                   While it runs the ball he has just played is also left
--                   alone by his body as it leaves him
--   kick_cooldown   ticks until he can strike the ball again after a kick (kick.lua)
--   kick_spent      1 once the current press of the kick button has swung for
--                   its power kick: the rest of that press does nothing. 0 at
--                   every other time (kick.lua)
--   watch_ticks     ticks left of standing still after his power kick,
--                   watching it go (set by kick.strike, counted down here)
--   swing_ticks     ticks left of an open kick swing, 0 = foot free (kick.lua)
--   swing_kind      "pass" | "power": which of the two kicks the open swing
--                   is; only meaningful while swing_ticks > 0 (kick.lua)
-- Close-control bookkeeping, owned by dribble.lua and only meaningful while
-- state.ball.owner is this player's id (see that file):
--   ctl_dir         the facing 1..8 the ball is being carried along
--   ctl_ticks       ticks left of bringing the ball to the carry spot (after
--                   a gather, a kept turn or a stop); 0 = it is there
--   ctl_roll        1 while the ball rolls freely between two carry touches
--   ctl_run         1 while he is running with the ball, 0 while standing
--   ctl_idle        ticks in a row the stick has been let go while running
--   ctl_lead, ctl_l0, ctl_bump, ctl_since, ctl_pace, ctl_tick
--                   THE PROD (dribble.prod, dribble.lua): how far beyond the
--                   carry spot the ball is; the touch it is on (from ctl_l0,
--                   knocked ctl_bump on, ctl_since of a stride ago); his pace
--                   a tick ago; the tick all that was last worked out on
-- His stride, kept by M.move for every player, whoever has the ball:
--   stride          how far through the two steps of his run he is, 0 to 1
--                   (dribble.prod_stride metres to the whole of it). The foot
--                   he kicks with comes through to the ball at
--                   dribble.prod_at, and from standing he sets off at
--                   dribble.prod_from. A view runs his legs by it, so that a
--                   boot is at the ball when the ball is touched.
--   stride_step     how much of that this tick's step was
--   up_t            (plan 83) the tick he last took a ball out of the air on
--                   his body (dribble.lua, THE BALL NEVER HITS A MAN); absent
--                   = never. head.lua: a ball he is bringing down is headed
--                   at once only within head.window ticks of it
--   turn_from       the facing before the first turn of the turn being judged
--   turn_ticks      ticks left in which another turn counts with that one
--   turn_lead       m the ball was ahead of him when that turn began
--   run_back        0 = on the stick; 1 = running back to halfway after his
--                   goal; 2 = slowing to a stop there or stopped, waiting for
--                   the restart (plan 41)
--   celebration     0 = none; while run_back is set, his celebration: 1 cheer,
--                   2 punch, 3 plane (the aeroplane weaves back, plan 42)
--   weave_from      x where the aeroplane's S began (see weave())
--   weave_side      0 = no S begun; +1 / -1 its first leg's side (+y / -y);
--                   2 = the S is done
--   back_x, back_y  the team match only, while run_back is set (plan 79):
--                   his kick-off place, where he runs back to. Absent = the
--                   kick-about's run back to halfway
--   cel_at, cel_end with back_x (plan 79): the tick his celebration starts,
--                   and the tick it is over (0 = while he is still running
--                   back: the scorer's). Only with celebration > 0
--   floored         ticks left lying on the grass (plan 65; set by
--                   keeper.lua). Only there while he is down: absent (or 0)
--                   = on his feet, so a state from before plan 65 plays on
--   floor_dir       while floored: the way he lies, from his feet to his
--                   head (one of the 8: the way the keeper was travelling)
--   run_lock        id of the keeper whose dive at feet has locked his run
--                   (plan 65; set by keeper.lua). Only there while it
--                   holds: absent (or 0) = his stick is his own
--   head            a header (plan 68, head.lua): only there while he jumps
--                   or dives for one, and feet_z, hand_x, hand_y, hand_z
--                   (his body's two ends) with it
--   slide           a sliding tackle (plan 77, slide.lua): only there while
--                   he slides, lies or gets up, and the same four body
--                   fields with it (feet leading). world.step 4 runs
--                   slide.move in place of player.step; a slider is treated
--                   as down wherever a floored man is (M.floor, the shared
--                   flooring, is slide.lua's foul too)
--   chip_wait      THE CHIP (plan 67, kick.lua): the tick his tap finish,
--                   waiting for a second tap, is struck on. Up to and
--                   including that tick the press's run lock holds (the
--                   stick neither moves nor turns him, the second press's
--                   tick too). Absent (or 0) = no wait

local trig = require("match.sim.trig")
local pitch = require("match.sim.pitch")
local watch = require("match.sim.watch")
local attrs = require("match.sim.attrs")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local huge = math.huge

local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y

local function finite(v)
	return v == v and v ~= huge and v ~= -huge
end

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

--- Add the movement and ball-contact fields to a freshly made player table.
function M.init(p)
	p.speed = 0
	p.move_dir = 0
	p.touch_cooldown = 0
	p.kick_cooldown = 0
	p.kick_spent = 0
	p.watch_ticks = 0
	p.swing_ticks = 0
	p.swing_kind = "pass"
	p.ctl_dir = 0
	p.ctl_ticks = 0
	p.ctl_roll = 0
	p.ctl_run = 0
	p.ctl_idle = 0
	p.ctl_lead = 0
	p.ctl_l0 = 0
	p.ctl_bump = 0
	p.ctl_since = 0
	p.ctl_pace = 0
	p.ctl_tick = -1
	p.stride = 0
	p.stride_step = 0
	p.turn_from = 0
	p.turn_ticks = 0
	p.turn_lead = 0
	p.run_back = 0
	p.celebration = 0
	p.weave_from = 0
	p.weave_side = 0
	p.back_x, p.back_y, p.cel_at, p.cel_end = nil, nil, nil, nil -- (plan 79: only while he runs back after a goal)
	p.floored, p.floor_dir, p.run_lock = nil, nil, nil -- on his feet, his stick his own (plan 65)
	p.any = nil -- (ANY WAY: on one of the 8 ways)
	M.end_head(p)
	M.end_slide(p)
	return p
end

--- A header is over, or cut off (plan 68, head.lua): he is upright again.
function M.end_head(p)
	if p.head ~= nil then
		p.head = nil
		p.feet_z, p.hand_x, p.hand_y, p.hand_z = nil, nil, nil, nil
	end
end

--- About how many ticks before a man in a header or a volley (plan 68,
-- head.lua: p.head) can run again; 0 when he is in none. For what the brains
-- know (race.bodies, plan 81: the computer's men head too, and a man lying
-- after a dive is going nowhere). From head.lua's phases and the config's
-- ticks: a jump or a volley is to the ball, up and down and land_ticks
-- standing; a dive or an overhead kick to the ball, about 10 ticks falling,
-- down_ticks on the grass and rise_ticks getting up.
function M.head_left(cfg, p)
	local h = p.head
	local hc = cfg.head
	if h == nil or hc == nil then
		return 0
	end
	local function n0(v)
		return (type(v) == "number" and v > 0) and math.floor(v) or 0
	end
	local land, down, rise = n0(hc.land_ticks), n0(hc.down_ticks), n0(hc.rise_ticks)
	local left = n0(h.n - h.t)
	if h.kind == 1 or h.kind == 4 then
		if h.ph >= 3 then
			return n0(land - h.k)
		end
		return left + n0(h.m) + land
	end
	if h.ph <= 2 then
		return left + 10 + down + rise
	elseif h.ph == 3 then
		return n0(down - h.k) + rise
	end
	return n0(rise - h.k)
end

--- A sliding tackle is over, or cut off (plan 77, slide.lua): he is upright
-- again.
function M.end_slide(p)
	if p.slide ~= nil then
		p.slide = nil
		p.feet_z, p.hand_x, p.hand_y, p.hand_z = nil, nil, nil, nil
	end
end

--- FLOORED (see the header): man p goes down where he stands for `ticks`,
-- lying the way `dir` (feet to head), whatever he was doing with his feet.
-- The ball is the caller's (keeper.lua's floor_man, slide.lua's foul).
function M.floor(p, ticks, dir)
	p.run_lock = nil
	p.speed, p.vx, p.vy = 0, 0, 0
	p.move_dir = 0
	p.swing_ticks = 0
	p.chip_wait = nil
	p.watch_ticks = 0
	M.end_head(p)
	M.end_slide(p)
	p.floored = ticks
	p.floor_dir = dir
end

--- Top running speed of this player in m/s: his pace rating's share of
-- player.top_speed, which is what a 10 runs at (player.pace_5 of it at a
-- rating of 5, player.pace_1 at a 1). Anyone who is not an outfield player
-- (and p = nil) has a 5's.
function M.top_speed(cfg, p)
	local top = cfg.player.top_speed
	if not finite(top) or top < 0 then
		return 0
	end
	local k = cfg.player.pace_5
	if p ~= nil and p.role == "outfield" then
		k = attrs.of_top(cfg, p.attrs, "pace", cfg.player.pace_1, cfg.player.pace_5)
	end
	if finite(k) and k > 0 then
		top = top * k
	end
	return top
end

--- His pace now in m/s: his top speed, but in the team match (whose config
-- has fixture.carry_pace) that share of it while the ball is at his feet
-- (ball.owner). The sandbox has no such key and never slows anybody.
function M.pace(state, p)
	local top = M.top_speed(state.cfg, p)
	local fc = state.cfg.fixture
	if fc ~= nil and fc.carry_pace ~= nil and state.ball.owner == p.id then
		local share = fc.carry_pace
		if not (share >= 0) then
			share = 0
		elseif share > 1 then
			share = 1
		end
		top = top * share
	end
	return top
end

-- Push the circle (p.x, p.y, radius) off the point (qx, qy).
local function push_out(p, qx, qy, radius)
	local dx, dy = p.x - qx, p.y - qy
	local d2 = dx * dx + dy * dy
	if d2 >= radius * radius then
		return
	end
	if d2 > 1e-12 then
		local k = radius / sqrt(d2)
		p.x = qx + dx * k
		p.y = qy + dy * k
	else
		-- dead centre on the obstacle: back out the way he came
		p.x = qx - p.fx * radius
		p.y = qy - p.fy * radius
	end
end

-- Posts and netting: two side panels and the back panel of the nearer goal,
-- each a thin wall the body cannot cross, and the two posts, round and as
-- thick as the sim has them (geom.post_radius). The mouth is left open.
local function collide_goal(p, geom, radius)
	local ax = p.x
	if ax < 0 then
		ax = -ax
	end
	local ay = p.y
	if ay < 0 then
		ay = -ay
	end
	local py = geom.net_y -- the side netting hangs from the middle of the posts
	local post = radius + geom.post_radius -- his middle stays this far from a post's
	if ax < geom.half_length - post then
		return
	end
	local g = geom.goals[pitch.goal_index(p.x)]
	if g.kind ~= pitch.NET then
		return -- a wall end has nothing standing out from it (see the clamp in move)
	end
	-- the two poles behind the goal (plan 36)
	if g.pole_h > 0 then
		local pole = radius + geom.pole_radius
		push_out(p, g.pole_x, geom.pole_y, pole)
		push_out(p, g.pole_x, -geom.pole_y, pole)
		ax, ay = p.x, p.y
		if ax < 0 then
			ax = -ax
		end
		if ay < 0 then
			ay = -ay
		end
	end
	if ay > py + post or ax > g.back + radius then
		return
	end
	local x_lo, x_hi = g.line_x, g.back_x
	if x_lo > x_hi then
		x_lo, x_hi = x_hi, x_lo
	end
	for _ = 1, 2 do
		push_out(p, clamp(p.x, x_lo, x_hi), py, radius)
		push_out(p, clamp(p.x, x_lo, x_hi), -py, radius)
		push_out(p, g.back_x, clamp(p.y, -py, py), radius)
		push_out(p, g.line_x, geom.post_y, post)
		push_out(p, g.line_x, -geom.post_y, post)
	end
end

--- Keep player p out of the goal frames and inside the walls.
function M.hold_in(state, p)
	local geom = state.geom
	local radius = state.cfg.player.body_radius
	if not (radius > 0) then
		radius = 0
	end
	if radius > 0 then
		collide_goal(p, geom, radius)
	end
	local lo, hi = pitch.x_range(geom, radius, true)
	p.x = clamp(p.x, lo, hi)
	p.y = clamp(p.y, -(geom.wall_y - radius), geom.wall_y - radius)
end

--- Move player p one tick toward direction `dir` (1..8), or let him slow to
-- a stop when dir is 0. This is the whole movement model; AI code drives its
-- players through the same call. ANY WAY (see the header): with (ux, uy), a
-- unit vector whose nearest way is dir, he faces and runs along that.
function M.move(state, p, dir, ux, uy)
	local cfg = state.cfg
	local pc = cfg.player
	local dt = state.dt
	local top = M.pace(state, p)
	local speed = p.speed
	if not finite(speed) or speed < 0 then
		speed = 0
	end
	local stood = not (speed > 0)
	if p.watch_ticks > 0 then
		-- standing on the spot, watching his shot: no step and no turn
		p.watch_ticks = p.watch_ticks - 1
		dir = 0
		speed = 0
	end

	if dir >= 1 and dir <= 8 and DIR_X[dir] ~= nil then
		-- Instant turn: facing and travel switch together, this tick.
		if ux ~= nil then
			p.dir = dir
			p.fx, p.fy = ux, uy -- (ANY WAY)
			p.any = true
		elseif dir ~= p.dir or p.any then
			p.dir = dir
			p.fx, p.fy = DIR_X[dir], DIR_Y[dir]
			p.any = nil
		end
		p.move_dir = dir
		-- One pace only: full speed on the tick the stick is pushed.
		speed = top
	else
		p.move_dir = 0
		local decel = pc.decel
		if decel > 0 then
			speed = speed - decel * dt
		end
		if speed < 0 then
			speed = 0
		end
		if speed > top then
			speed = top
		end
	end

	local x0, y0 = p.x, p.y
	p.speed = speed
	p.vx = speed * p.fx
	p.vy = speed * p.fy
	p.x = p.x + p.vx * dt
	p.y = p.y + p.vy * dt
	local xf, yf = p.x, p.y -- where he would be with nothing in the way
	M.hold_in(state, p)
	if (p.x ~= xf or p.y ~= yf) and dt > 0 then
		-- held up by a wall or net: report the movement he really made
		p.vx = (p.x - x0) / dt
		p.vy = (p.y - y0) / dt
	end
	if not (finite(p.x) and finite(p.y)) then
		p.x, p.y = 0, 0
		p.speed, p.vx, p.vy = 0, 0, 0
	end

	-- His stride, by the ground he has really covered. From standing he sets
	-- off on the foot he kicks with: it is the first through, and to the ball
	-- if he has it (dribble.lua THE PROD).
	local whole_stride = cfg.dribble.prod_stride or 0
	local step = 0
	if whole_stride > 0 then
		local dx, dy = p.x - x0, p.y - y0
		step = sqrt(dx * dx + dy * dy) / whole_stride
		if not finite(step) or step > 0.5 then
			step = 0
		end
		local at = p.stride or 0
		if stood and step > 0 then
			at = cfg.dribble.prod_from or 0
		end
		at = at + step
		p.stride = at - floor(at)
	end
	p.stride_step = step
end

-- The aeroplane's S (plan 42): which way he runs this tick, or nil once
-- the S is done (or there is none). back is the direction of his own half
-- (1 or 5), d his metres into the half he attacks. One S, always full size
-- wherever he scored from (owner, 24 Nov 2026): half a diagonal leg toward
-- the middle of the pitch, player.weave_straight straight back, a full leg
-- (player.weave_width sideways) across to the other side, straight again,
-- half a leg back onto the line he started on. Then run_back takes him to
-- halfway. p.weave_from is the x he started the S from, p.weave_side the
-- first leg's side (+1 toward +y; 0 = not started, 2 = done). Until he is in front of
-- the goal line he runs straight (no S into the side netting), and he never
-- runs a leg that would take him into a wall.
local function weave(state, p, back, d, radius)
	local pc = state.cfg.player
	local w = pc.weave_width
	local s = pc.weave_straight
	if not (w > 0) then
		return nil
	end
	if not (s >= 0) then
		s = 0
	end
	if p.weave_side == 2 then
		return nil -- done
	end
	if p.weave_side == 0 then
		if d > state.geom.half_length - radius then
			return back -- not in front of the goal line yet
		end
		p.weave_from = p.x
		p.weave_side = (p.y > 0) and -1 or 1 -- first toward the middle
	end
	local u = p.weave_from - p.x -- how far into the S he is (m toward his own half)
	if back == 1 then
		u = -u
	end
	local toward, rest -- +1: the first leg's side, -1: the other, 0: straight; m of this leg to run
	if u < w / 2 then
		toward, rest = 1, w / 2 - u
	elseif u < w / 2 + s then
		toward = 0
	elseif u < 3 * w / 2 + s then
		toward, rest = -1, 3 * w / 2 + s - u
	elseif u < 3 * w / 2 + 2 * s then
		toward = 0
	elseif u < 2 * w + 2 * s then
		toward, rest = 1, 2 * w + 2 * s - u
	else
		p.weave_side = 2
		return nil -- the S is done
	end
	toward = toward * p.weave_side
	if toward ~= 0 and toward * p.y + rest > state.geom.wall_y - radius then
		toward = 0 -- that leg would take him into the wall
	end
	if toward == 0 then
		return back
	elseif back == 5 then
		return (toward > 0) and 4 or 6
	else
		return (toward > 0) and 2 or 8
	end
end

-- Where a man slides to a stop if he lets go of the stick now: x, y.
local function landing(state, p)
	local pc = state.cfg.player
	local speed = p.speed
	if not finite(speed) or speed <= 0 then
		return p.x, p.y
	end
	local slide = 0
	if pc.decel > 0 then
		slide = speed * speed / (2 * pc.decel)
	end
	return p.x + p.fx * slide, p.y + p.fy * slide
end

-- (THE NEAR END: inside this many metres of his place he goes to it across
-- and along the pitch apart, so he stops on it rather than beside it)
local NEAR_PLACE = 3

-- Back to his kick-off place after a goal, the team match (plan 79), one
-- tick of run_back 1. See the header.
local function run_to_place(state, p)
	local geom = state.geom
	local team = state.teams and state.teams[p.team]
	local g = team and geom.goals[team.attacks]
	local side = (g and g.side < 0) and -1 or 1
	local back = (side > 0) and 5 or 1 -- the direction of his own half
	local d = side * p.x -- metres into the half he attacks
	local pc = state.cfg.player
	local radius = pc.body_radius
	if not (radius > 0) then
		radius = 0
	end
	local y = p.y
	if y < 0 then
		y = -y
	end
	local dir
	local s_dir = p.celebration == 3 and weave(state, p, back, d, radius) or nil
	if g and g.kind == pitch.NET and d > g.back and y < geom.net_y + radius + 0.5 then
		dir = (p.y >= 0) and 3 or 7 -- behind the net: out to its side first
	elseif s_dir ~= nil then
		dir = s_dir -- the aeroplane's S, all of it
	else
		local dx, dy = p.back_x - p.x, p.back_y - p.y
		local dist = sqrt(dx * dx + dy * dy)
		-- he lets go where he would slide to a stop within
		-- fixture.goal_back_near of his place (else on he runs, turning
		-- back at once if he has run past it)
		local near = state.cfg.fixture and state.cfg.fixture.goal_back_near or 0
		if not (near > 0) then
			near = 0
		end
		local lx, ly = landing(state, p)
		lx, ly = p.back_x - lx, p.back_y - ly
		local step = M.top_speed(state.cfg, p) * state.dt
		if lx * lx + ly * ly <= 0.25 * near * near then
			dir = 0 -- (he stops within half of it: the kick-off leaves him there)
		elseif dist <= NEAR_PLACE then
			-- THE NEAR END: across and along the pitch apart, a diagonal
			-- until one is done, then straight on, so he comes onto it
			-- head-on and does not stop beside it
			local ax = (dx > step) and 1 or (dx < -step) and -1 or 0
			local ay = (dy > step) and 1 or (dy < -step) and -1 or 0
			dir = (ax == 0 and ay == 0) and 0 or trig.snap8(ax, ay, 0)
		else
			dir = trig.snap8(dx, dy, 0)
			-- HE KEEPS HIS DIRECTION (fixture.steady, as a brain's run does):
			-- one long run and one turn, not a flicker between two ways
			local k = state.cfg.fixture and state.cfg.fixture.steady or 0
			local cur = p.move_dir
			if dir ~= cur and cur ~= 0 and type(k) == "number" and k > 0 then
				local ux, uy = trig.dir_vec(cur)
				local dot = dx * ux + dy * uy
				if dot > 0 and dot * dot >= k * k * dist * dist * (ux * ux + uy * uy) then
					dir = cur
				end
			end
		end
	end
	local x0, y0 = p.x, p.y
	M.move(state, p, dir)
	if dir == 0 then
		p.run_back = 2 -- letting go on his place: from now on he only slows, then stands
	elseif dir ~= 3 and dir ~= 7 or s_dir ~= nil then
		local mx, my = p.x - x0, p.y - y0
		local top = M.top_speed(state.cfg, p)
		if mx * mx + my * my < (0.25 * top * state.dt) * (0.25 * top * state.dt) then
			p.run_back = 2 -- held up head-on (a post, the netting, a wall) or no pace: he stops here
		end
	end
end

-- Run back to the halfway line after his goal (plan 41), one tick. See the
-- header; p.run_back is 1 or 2.
local function run_back(state, p)
	if p.run_back ~= 1 then
		M.move(state, p, 0) -- stopped at halfway: he stands, waiting for the restart
		return
	end
	if p.back_x ~= nil then
		run_to_place(state, p)
		return
	end
	local geom = state.geom
	local team = state.teams and state.teams[p.team]
	local g = team and geom.goals[team.attacks]
	local side = (g and g.side < 0) and -1 or 1
	local back = (side > 0) and 5 or 1 -- the direction of his own half
	local d = side * p.x -- metres into the half he attacks; the halfway line is 0
	local pc = state.cfg.player
	local top = M.top_speed(state.cfg, p)
	local dt = state.dt
	local radius = pc.body_radius
	if not (radius > 0) then
		radius = 0
	end
	local dir = back
	local y = p.y
	if y < 0 then
		y = -y
	end
	local s_dir = p.celebration == 3 and weave(state, p, back, d, radius) or nil
	if g and g.kind == pitch.NET and d > g.back and y < geom.net_y + radius + 0.5 then
		dir = (p.y >= 0) and 3 or 7 -- behind the net: out to its side first
	elseif s_dir ~= nil then
		dir = s_dir -- the aeroplane's S, all of it, wherever he is
	else
		-- to halfway: back toward his own half, or, if the S has taken him
		-- past it, forward to it (without an S, in his own half he stops)
		local dist = d
		if d < 0 and p.weave_side ~= 0 then
			dist = -d
			dir = 6 - back -- 1 or 5: the other way
		end
		local speed = p.speed
		if not finite(speed) or speed < 0 then
			speed = 0
		end
		local decel = pc.decel
		local stop -- the distance he needs to come to rest
		if decel > 0 then
			stop = speed * speed / (2 * decel)
		else
			stop = top * dt
		end
		if dist <= stop then
			dir = 0
			if not (decel > 0) then
				p.speed = 0 -- nothing would ever slow him: he stops on the spot
			end
		end
	end
	local x0 = p.x
	M.move(state, p, dir)
	if dir ~= 0 and dir ~= 3 and dir ~= 7 then -- running up or down the pitch, straight or in the S
		local moved = x0 - p.x
		if moved < 0 then
			moved = -moved
		end
		if moved < 0.25 * top * dt then
			p.run_back = 2 -- held up head-on (a post, the netting, a wall) or no pace: he stops here
		end
	elseif dir == 0 then
		p.run_back = 2 -- slowing to a stop on halfway: from now on he only slows
	end
end

--- The goal is given and p scored it (plan 41): take him off the stick to
-- run back to halfway, with the celebration of the match's goal number
-- `goals` (state.stats.goals, already counting this goal). The
-- celebrations take turns, goal by goal (1 cheer, 2 punch, 3 plane, plan
-- 42): plane first for easier testing (owner, 24 Nov 2026), then cheer,
-- punch, plane, ... He reacts at once, even while watching his shot, and
-- any open swing is closed. The mode lets go of the ball for him if it is
-- at his feet. Used by both modes (sandbox.lua, fixture.lua).
function M.start_run_back(p, goals)
	p.run_back = 1
	p.celebration = (goals + 1) % 3 + 1
	p.watch_ticks = 0 -- he reacts at once, even while watching his shot
	p.swing_ticks = 0
	p.chip_wait = nil -- (plan 67: no finish waits for a second tap)
end

--- The team match's run back after a goal (plan 79, fixture.lua): p runs
-- back to his kick-off place (x, y), off the stick, from this tick. His
-- celebration: 0 none, else an index of the kick-about's (1 cheer, 2
-- punch, 3 plane), from tick cel_at until tick cel_end (0 = while he is
-- still running back). Any open swing is closed, as at the kick-about's.
function M.start_return(p, x, y, celebration, cel_at, cel_end)
	p.run_back = 1
	p.back_x, p.back_y = x, y
	p.celebration = celebration
	p.weave_from, p.weave_side = 0, 0
	if celebration ~= 0 then
		p.cel_at, p.cel_end = cel_at, cel_end
	else
		p.cel_at, p.cel_end = nil, nil
	end
	p.watch_ticks = 0
	p.swing_ticks = 0
	p.chip_wait = nil
end

--- Is p celebrating on tick `tick`? While he runs back after a goal with a
-- celebration: the kick-about's scorer all the while (no cel_at); in the
-- team match from cel_at, until cel_end or, with cel_end 0, until he is
-- back on his place (run_back 2). Read by the view (match/view/anim.lua).
function M.celebrating(p, tick)
	if (p.run_back or 0) == 0 or (p.celebration or 0) == 0 then
		return false
	end
	local at = p.cel_at
	if at == nil then
		return true
	end
	if tick < at then
		return false
	end
	local e = p.cel_end or 0
	if e == 0 then
		return p.run_back == 1
	end
	return tick < e
end

--- Is anyone still running back after his goal, or not yet at rest on
-- halfway? A mode's restart after a goal waits for him.
function M.running_back(state)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.run_back == 1 or (p.run_back == 2 and p.speed > 0) then
			return true
		end
	end
	return false
end

--- Every player back on the stick, with no celebration (a restart).
function M.end_run_back(state)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		p.run_back = 0
		p.celebration = 0
		p.weave_from = 0
		p.weave_side = 0
		p.back_x, p.back_y, p.cel_at, p.cel_end = nil, nil, nil, nil
	end
end

-- FLOORED (see the header): one tick on the grass, still, off his pad. On
-- the last he is up where he lay.
local function lie(p)
	p.speed, p.vx, p.vy = 0, 0, 0
	p.move_dir = 0
	p.floored = p.floored - 1
	if not (p.floored > 0) then
		p.floored, p.floor_dir = nil, nil
	end
end

--- THE KEEPER HAS HIM (see the header): is p's run locked by a keeper's
-- dive at feet? A lock that no longer holds is removed here.
function M.run_locked(state, p)
	local id = p.run_lock or 0
	if id == 0 then
		return false
	end
	local players = state.players
	local k = players[id]
	if k == nil or k.id ~= id then
		k = nil
		for i = 1, #players do
			if players[i].id == id then
				k = players[i]
				break
			end
		end
	end
	if k ~= nil and k.role == "keeper" and k.k_take == 1 and k.k_man == p.id then
		return true
	end
	p.run_lock = nil
	return false
end

-- He carries on as he was: the way he was told to run a tick ago (or
-- slowing, or standing). ANY WAY: along the line he was on, if it is not
-- one of the 8.
local function as_was(state, p)
	local d = p.move_dir
	if p.any and d ~= 0 and d == p.dir then
		M.move(state, p, d, p.fx, p.fy)
	else
		M.move(state, p, d)
	end
end

--- World step 4 for one player: players on an input slot follow their pad.
-- Players without a slot (AI) are moved by their own module via player.move.
-- A floored man (plan 65) only lies there, whoever drives him; a man the
-- keeper has (plan 65) runs on as he was.
function M.step(state, p)
	if (p.floored or 0) > 0 then
		M.end_head(p) -- (the keeper has taken him out in the middle of a header)
		M.end_slide(p) -- (or of a slide, plan 77)
		lie(p)
		return
	end
	local locked = M.run_locked(state, p)
	local pad = state.pads[p.slot]
	if pad == nil then
		if locked then
			as_was(state, p)
		end
		return
	end
	if p.run_back ~= 0 then
		run_back(state, p) -- off the stick after his goal
		return
	end
	if locked then
		as_was(state, p) -- as he was at the keeper's commit: the stick does nothing
		return
	end
	local wait = p.chip_wait
	if wait ~= nil and wait ~= 0 and wait >= state.tick then
		-- THE CHIP (kick.lua): his tap finish is waiting for a second tap.
		-- The press's lock holds right through it, and through that second
		-- press's tick: the chip or the finish leaves the way he was going.
		as_was(state, p)
		return
	end
	local dir = pad.dir
	-- The kick button locks the run (see the header): from the tick after
	-- the press until that press's kick has gone or the button is let go,
	-- he carries on as he was and the stick is left to aftertouch.
	local held = false
	if pad.kick then
		if not pad.kick_pressed and (p.kick_spent == 0 or p.swing_ticks > 0) then
			held = true
		end
	elseif pad.kick_released and p.kick_spent == 0 then
		held = true -- the release tick: the pass leaves the way he was going
	end
	if held then
		dir = p.move_dir
		as_was(state, p)
	else
		local ux, uy = pad.ux, pad.uy
		if M.steer ~= nil then
			-- HE IS RUN ONTO IT (match/sim/dribble.lua, which sets M.steer): a
			-- person's man near a loose ball is run at it, whatever his stick's line
			-- (and, right by it, with his stick let go)
			local way, sx, sy = M.steer(state, p, dir, pad)
			if way ~= nil then
				dir, ux, uy = way, sx, sy
			end
		end
		M.move(state, p, dir, ux, uy) -- (ANY WAY: a pad not snapped has its stick's own line)
	end
	if dir == 0 and state.cfg.fixture ~= nil then
		-- team match only: a CPU man standing turns to watch the ball
		-- (match/sim/watch.lua; the kick-about's config has no fixture section)
		watch.face(state, p, pad)
	end
end

return M
