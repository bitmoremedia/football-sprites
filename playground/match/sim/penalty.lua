-- match/sim/penalty.lua
-- Penalties (plan 66), in both match modes: the kick-about
-- (match/sim/sandbox.lua) and the team match (match/sim/fixture.lua). The
-- foul that gives one is plan 65's (the keeper's dive at feet takes the man
-- and not the ball, match/sim/keeper.lua), which calls:
--
--   penalty.award(state, goal, by, on) -> true when a penalty was given
--     goal   index of the goal it is taken at (the fouling keeper's own)
--     by     id of the player who fouled
--     on     id of the player fouled (he takes it)
--
-- It may be called from inside the keeper's step, so it only notes the
-- penalty (state.penalty); everything else happens at the mode's own point
-- in the tick. Nothing is given (false) while one is already given or being
-- taken, when `on` is not an outfield player in the match whose side
-- attacks that goal, when the ball is in a goal or in anybody's hands, when
-- the mode's ball is dead already (the kick-about: a goal given, its
-- respawn pending; the team match: a goal given, a restart, the kick-off
-- pause, a ball out, a goal kick, half-time, full time), or in a state
-- whose config has no `penalty` section (made before penalties).
--
--   * GIVEN. At the mode's rules (world step 8) of the tick it was given,
--     unless a goal was scored on that tick or before (then the goal stands
--     and the penalty is forgotten): a "penalty" event { goal, team (the
--     side taking it), by, on, x, y (the penalty spot) }, and play stops.
--     The ball is DEAD where it is: stopped, nobody's at his feet, held by
--     the fouled man (ball.held_by = on, as a throw-in taker holds it), so
--     the ball model leaves it alone and no foot, body or keeper can play
--     it. For penalty.pause_ticks every pad is neutral: in the kick-about
--     M.pads (world step 2), in the team match control.lua (control.stopped).
--     A keeper in a dive or on the grass finishes it; on his feet he stands.
--   * SET UP (the pause's last tick, at the mode's rules): the ball at rest
--     on that goal's penalty spot (geom.penalty_spot_x, y = 0); the taker
--     `on` stood just behind it facing the goal, the ball his at his feet
--     (as the kick-off taker has it: ball.owner); the keeper of that goal
--     stood set on the middle of his goal line (keeper.depth_min off it, the
--     nearest he ever stands); every other outfield player stood outside the
--     penalty area and the arc and behind the ball (M.place), with no swing
--     open; every pad cleared; everybody floored stood up (p.floored = 0,
--     p.run_lock = nil,
--     plan 65). In the team match it is then a restart of kind "penalty"
--     (match/sim/restart.lua, THE PENALTY): the person's controller goes to
--     the taker when it is his side's, nobody else's kick counts,
--     contact.lua keeps everybody else where M.place says, the clock holds.
--     Until the kick the keeper of that goal is HELD: he neither moves,
--     steps, dives nor comes out (M.keeper "hold"; keeper.lua).
--   * THE KICK (the owner, 28 Nov 2026: "fot takng a penalty they can
--     choose firevctuion (left, right, forwrd) and tap p;ays it soft and
--     low, hold plays it high and hard. o need to worry about curl, the
--     keeper chooses one of three (left, right, centre) and saves if
--     guesses the right way"). The taker stands facing the goal and stays
--     so: his stick neither turns nor moves him. His kick button gives the
--     two presses as everywhere (the kick-about's button: let go before
--     kick.hold_ticks = the tap, struck as he lets go; still down then = the
--     hold, struck then; nothing leaves on the press, whatever
--     kick.press_strike says), read here and never by kick.lua (his pad
--     gets no button). A button already down at the set-up must be let go
--     first. The DIRECTION is his stick on the tick the ball leaves, by its
--     part across the pitch (y): any push to a side, the two diagonals on
--     that side too, sends it to that side of the goal (side +1 = +y, -1 =
--     -y); no stick, or straight up or back the pitch, the middle (side
--     0). Its AIM is the goal line at the middle of the goal, or
--     penalty.side_share of the way from the middle to that post's inner
--     face (geom.goal_half_width). The TAP is soft and low: along the
--     grass, at his finish's pace (kick.launch_speed of the finish: his
--     shooting rating sets how hard). The HOLD is high and hard: his shot's
--     pace (the power kick's) along the grass, and the upward speed that
--     the ball model itself, flown on a copy (fly_to_line), finds to put
--     the ball's middle penalty.high_share of the bar's height up as it
--     crosses the goal line (under the bar, never over it). No flight plan
--     (ball.fly_*), no lift, no spin: it flies true to its aim, and there
--     is NO aftertouch on a penalty (the stick after the strike does
--     nothing), no stray, no roll of any kind on the kick. A "kick" event
--     { player, x, y, z, dir, kind ("pass" | "power"), style ("finish" for
--     the tap, "shot" for the hold), speed, volley = false, penalty =
--     true, side }. After it he stands watching it for kick.watch_ticks.
--     A PERSON'S penalty is never taken for him: the game waits for his
--     press, however long. A CPU taker (team match only) takes it
--     penalty.cpu_wait_ticks after the set-up (restart.lua rule 19): his
--     direction (-1, 0, +1, a third each) and the tap or the hold (half
--     each), two rng.int draws from the match's PRNG (M.cpu_take; his own
--     choice: nothing is rolled on a person's kick).
--   * THE KEEPER GUESSES (M.keeper "guess", keeper.lua's penalty entry).
--     On the tick it is struck, at his own step, the keeper of that goal
--     picks one of three, -1, 0 or +1 (the same sides as the kick): this
--     roll is the keeper's, asked for by the owner, and it never changes
--     where the ball goes or how it is struck. THE ODDS (M.guess_chance;
--     the owner, 28 Nov 2026: "mayeb we shold allow for som variance on if
--     keeper goes teh right way basd on shooter skills and keeper skills
--     (but with a bit of a dice roll thrown in too and only when
--     significna mismatch in skill levels)"): the chance he goes the way
--     of the kick is one third, unless the keeper's agility and the
--     taker's shooting, as 1-to-10 ratings, are at least
--     penalty.mismatch_from apart; from there it moves in a straight line
--     to penalty.guess_most at a gap of 9 the keeper's way, or to
--     penalty.guess_least at 9 the taker's (clamped to 0..1). Two
--     rng.float draws from the match's PRNG, always both: the first < the
--     chance, the way of the kick; else the second picks one of the other
--     two ways, half each (the lower side first). A "penalty_guess" event {
--     player (the keeper), goal, guess, side (the kick's), chance }. He
--     does not read the ball and has no reaction wait: he
--     goes that tick (keeper.lua). From then until the ball is no longer
--     the taker's kick (someone else touched it, it came back off
--     anything, it is in a goal or in hands, or it has stopped) he does
--     nothing else of his own (stage "taken": M.keeper "hold" while he is
--     on his feet).
--   * TAKEN. The kick-about: a "restart_taken" event { kind = "penalty",
--     team, player, x, y (the spot), forced = false, style ("tap" |
--     "hold"), side }; the team match: restart.lua's own (forced = true for
--     the CPU's), with side. Then open play, handled as the mode handles
--     it (a save, a parry, a goal).
--   * FORGOTTEN (M.clear) by every reset of the mode: the kick-about's
--     respawn (sandbox.reset_ball), the team match's kick-off, a ball given
--     to a keeper, the whistle.
--
-- State: state.penalty, absent (nil) when there is no penalty, so a
-- snapshot from before penalties has none and plays as it always did:
--   { stage ("given" | "set" | "taken"), goal, team (the side taking it),
--     by, on (ids), ticks (given: ticks of pause left; set: ticks since the
--     set-up), up (1 = the taker's kick button has been up since the
--     set-up), press (ticks it has been down since, 0 = not pressed), side
--     (the kick's: -1, 0, +1), hold (1 = the hold, 0 = the tap), guess (the
--     keeper's: -1, 0, +1), guessed (1 once he has guessed), fresh (1 = the
--     "penalty" event is still to come) }

local events = require("match.sim.events")
local vec = require("match.sim.vec")
local trig = require("match.sim.trig")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local dribble = require("match.sim.dribble")
local input = require("match.sim.input")
local player = require("match.sim.player")
local rng = require("match.sim.rng")
local pitch = require("match.sim.pitch")
local attrs = require("match.sim.attrs")

local M = {}

M.GIVEN = "given"
M.SET = "set"
M.TAKEN = "taken"

local sqrt = math.sqrt
local whole = vec.whole

-- (keeper.lua requires this module, so this module can never require it,
-- not even inside a function: the Defold build refuses the loop. keeper.lua
-- hands its own place() over as it loads.)
M.keeper_place = nil

local function length(v)
	if not (v > 0) or v == math.huge then
		return 0
	end
	return v
end

-- Player by id, or nil.
local function player_of(state, id)
	local p = state.players[id]
	if type(p) == "table" and p.id == id then
		return p
	end
	return nil
end

-- The keeper defending goal gi, or nil.
local function keeper_of(state, gi)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and p.k_goal == gi then
			return p
		end
	end
	return nil
end

-- The penalty spot of goal gi: x, y.
local function spot(state, gi)
	local geom = state.geom
	return geom.goals[gi].side * geom.penalty_spot_x, 0
end

--- The penalty given or being taken, or nil.
function M.pending(state)
	return state.penalty
end

--- Is a penalty's pause running (every pad neutral)?
function M.paused(state)
	local pen = state.penalty
	return pen ~= nil and pen.stage == M.GIVEN
end

--- Is the ball dead for a penalty (given, or set up and not yet struck)?
function M.dead(state)
	local pen = state.penalty
	return pen ~= nil and (pen.stage == M.GIVEN or pen.stage == M.SET)
end

--- penalty.award: see the header.
function M.award(state, goal, by, on)
	if state.penalty ~= nil or state.cfg.penalty == nil or (goal ~= 1 and goal ~= 2) then
		return false
	end
	local p = player_of(state, on)
	if p == nil or p.role ~= "outfield" or p.out then
		return false
	end
	local side = state.teams[p.team]
	if side == nil or side.attacks ~= goal then
		return false
	end
	local b = state.ball
	if b.in_goal ~= 0 or b.held_by ~= 0 then
		return false
	end
	local fx = state.fixture
	if fx ~= nil then
		if fx.goal_timer > 0 or fx.restart ~= nil or fx.pause > 0 or fx.out_wait > 0 or fx.goal_kick ~= 0
			or (fx.phase ~= "first_half" and fx.phase ~= "second_half") then
			return false
		end
	elseif state.sandbox ~= nil and type(state.sandbox.reset_timer) == "number" and state.sandbox.reset_timer > 0 then
		return false
	end
	if type(by) ~= "number" or by ~= by then
		by = 0
	end
	state.penalty = {
		stage = M.GIVEN,
		goal = goal,
		team = p.team,
		by = by,
		on = on,
		ticks = whole(state.cfg.penalty.pause_ticks, 0),
		up = 0,
		press = 0,
		side = 0,
		hold = 0,
		guess = 0,
		guessed = 0,
		fresh = 1,
	}
	return true
end

--- Forget any penalty (a reset of the mode: see FORGOTTEN in the header).
function M.clear(state)
	state.penalty = nil
end

--- Where outfield player p may stand while the penalty is set up: (x, y)
-- itself if he may stand there, else the nearest place straight back from
-- it (away from the goal along the pitch) where he may. The taker anywhere.
-- Everybody else: his whole body (player.body_radius) outside the penalty
-- area and outside the arc (geom.penalty_arc_rx along, penalty_arc_ry
-- across, round the spot), and no nearer the goal line than the ball.
function M.place(state, p, x, y)
	local pen = state.penalty
	if pen == nil or p.id == pen.on then
		return x, y
	end
	local geom = state.geom
	local s = geom.goals[pen.goal].side
	local m = length(state.cfg.player.body_radius)
	local a = s * x -- along, toward the goal
	local ay = y
	if ay < 0 then
		ay = -ay
	end
	local sa = geom.penalty_spot_x
	if ay >= geom.penalty_area_half_width + m then
		-- beside the area: only no nearer the goal line than the ball
		if a > sa then
			a = sa
		end
		return s * a, y
	end
	-- across the area's width: outside its front, and outside the arc
	local front = geom.penalty_area_x - m
	if a > front then
		a = front
	end
	local rx, ry = geom.penalty_arc_rx + m, geom.penalty_arc_ry + m
	if rx > 0 and ry > 0 and ay < ry then
		local u = ay / ry
		local edge = sa - rx * sqrt(length(1 - u * u))
		if a > edge then
			a = edge
		end
	end
	return s * a, y
end

-- Face p along direction d (1..8).
local function face(p, d)
	p.dir = d
	p.fx, p.fy = trig.dir_vec(d)
end

-- The ball dead on the spot at the taker's feet, his (as a gather that has
-- settled).
local function own(state, p, bx, by)
	local b = state.ball
	b.held_by = 0
	b.x, b.y, b.z = bx, by, 0
	b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
	ball.end_flight(b)
	b.owner = p.id
	ball.played(b, p.id)
	kick.cancel_aftertouch(b)
	p.ctl_dir = p.dir
	p.ctl_ax, p.ctl_ay = nil, nil -- (ANY WAY, dribble.lua: he faces one of the 8 ways here)
	p.ctl_ticks = 1
	p.ctl_roll = 0
	p.ctl_run = 0
	p.ctl_idle = 0
	p.turn_from, p.turn_ticks, p.turn_lead = 0, 0, 0
end

-- The ball dead where it is (GIVEN): stopped and held by the fouled man.
local function freeze(state, pen)
	local b = state.ball
	if b.owner ~= 0 then
		dribble.release(state, nil)
	end
	kick.cancel_aftertouch(b)
	b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
	ball.end_flight(b)
	b.held_by = pen.on
end

-- The set-up (see SET UP in the header).
local function set_up(state, pen)
	local geom = state.geom
	local g = geom.goals[pen.goal]
	local bx, by = spot(state, pen.goal)
	local b = state.ball
	dribble.release(state, nil)
	ball.place(b, bx, by, 0)
	kick.cancel_aftertouch(b)
	local players = state.players
	local pads = state.pads
	for i = 1, #players do
		local p = players[i]
		p.floored = 0 -- everybody is up (plan 65)
		p.run_lock = nil -- (plan 65: no keeper's dive locks anybody's run now)
		if p.role == "outfield" then
			player.end_head(p) -- (plan 68)
			player.end_slide(p) -- (plan 77)
		end
		if p.role == "outfield" then
			p.swing_ticks = 0
			p.chip_wait = nil -- (plan 67: no finish waits for a second tap)
			if pads[p.slot] ~= nil then
				input.clear(pads[p.slot])
			end
		end
	end
	-- the taker, just behind the ball, facing the goal
	local t = player_of(state, pen.on)
	local d = (g.side > 0) and 1 or 5
	local cd = length(state.cfg.dribble.carry_distance)
	t.x, t.y = bx - g.side * cd, by
	t.vx, t.vy = 0, 0
	face(t, d)
	player.init(t) -- nothing left over from before (a swing, a turn, a cooldown, a run back)
	own(state, t, bx, by)
	-- the keeper of that goal, set on the middle of his line
	local k = keeper_of(state, pen.goal)
	if k ~= nil then
		local depth = length(state.cfg.keeper.depth_min)
		M.keeper_place(state, k, g.line_x - g.side * depth, 0)
		face(k, (g.side > 0) and 5 or 1)
	end
	-- everybody else outside the area and the arc, behind the ball, still
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and p.id ~= t.id and not p.out then
			p.x, p.y = M.place(state, p, p.x, p.y)
			p.vx, p.vy, p.speed = 0, 0, 0
		end
	end
	pen.stage = M.SET
	pen.ticks = 0
	pen.up = 0
	pen.press = 0
end

----------------------------------------------------------------------------
-- The kick (THE KICK in the header)
----------------------------------------------------------------------------

-- Scratch, rewritten before every use and never carried between ticks: a
-- copy of the ball and the little state ball.step needs, to fly the hold on.
local fly = { tick = 0, dt = 0, events = {}, ball = ball.new() }
local FLY_MOST = 240 -- ticks: the longest a kick is flown on the copy
local TRIES = 48 -- halvings of the hold's upward speed

-- The ball struck from (bx, by) on the grass at (vx, vy, vz), flown on the
-- copy to goal gi's line: the height of its middle as it crosses it (at a
-- wall or railing end, where it meets it), or nil if it meets anything
-- else first (the woodwork, a net) or never gets there.
local function fly_to_line(state, gi, bx, by, vx, vy, vz)
	local g = state.geom.goals[gi]
	local sb = fly.ball
	ball.place(sb, bx, by, 0)
	ball.launch(sb, vx, vy, vz, 0, nil)
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	local evs = fly.events
	local r = state.cfg.ball.radius
	local line = g.side * g.line_x
	if g.kind ~= pitch.NET then
		line = line - r -- (a wall or railing end: where the ball meets it)
	end
	local d0, z0 = g.side * sb.x, sb.z
	local got = nil
	for k = 1, FLY_MOST do
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		fly.tick = state.tick + k
		if not ball.step(fly) then
			break
		end
		for e = 1, #evs do
			local ev = evs[e]
			if ev.type == "wall" and ev.goal == gi then
				got = ev.z + r -- it met the end wall or railing there
			end
		end
		if got ~= nil then
			break
		end
		local d1 = g.side * sb.x
		if d1 >= line then
			local span = d1 - d0
			local f = 1
			if span > 0 then
				f = (line - d0) / span
			end
			got = z0 + (sb.z - z0) * f + r
			break
		end
		if #evs > 0 or not (g.side * sb.vx > 0) then
			break
		end
		d0, z0 = d1, sb.z
	end
	for e = #evs, 1, -1 do
		evs[e] = nil
	end
	fly.cfg, fly.geom = nil, nil
	return got
end

-- The way his stick sends it: -1, 0 or +1 (the sign of its part across the
-- pitch; d is the stick's snapped direction, 0 = none).
local function side_of(d)
	if d == nil or d < 1 or d > 8 then
		return 0
	end
	local fy = trig.DIR_Y[d]
	if fy > 0 then
		return 1
	elseif fy < 0 then
		return -1
	end
	return 0
end

--- The y where a kick to `side` (-1, 0, +1) of penalty pen's goal crosses
-- the plane x (it flies a straight line from the spot to its aim).
function M.aim_y(state, pen, side, x)
	local geom = state.geom
	local g = geom.goals[pen.goal]
	local bx = spot(state, pen.goal)
	local share = vec.clamp(state.cfg.penalty.side_share, 0, 1)
	local ty = side * share * geom.goal_half_width
	local span = g.line_x - bx
	if span == 0 then
		return ty
	end
	return ty * (x - bx) / span
end

-- Taker p strikes the penalty: to `side`, the hold when hold is true (see
-- THE KICK in the header). Returns the "kick" event.
local function strike(state, p, side, hold)
	local pen = state.penalty
	local cfg = state.cfg
	local geom = state.geom
	local g = geom.goals[pen.goal]
	local b = state.ball
	local bx, by = spot(state, pen.goal)
	local ty = M.aim_y(state, pen, side, g.line_x)
	local dx, dy = g.line_x - bx, ty - by
	local dl = sqrt(dx * dx + dy * dy)
	local ux, uy = g.side, 0
	if dl > 0 then
		ux, uy = dx / dl, dy / dl
	end
	local kind = hold and kick.POWER or kick.PASS
	local style = hold and kick.SHOT or kick.FINISH
	local speed = kick.launch_speed(cfg, p, kind, style)
	local vz = 0
	if hold then
		-- the upward speed that puts its middle at high_share of the bar as
		-- it crosses the line, found by halving on the real ball's flight
		local want = vec.clamp(cfg.penalty.high_share, 0, 1) * geom.bar_height
		local lo, hi = 0, speed
		for _ = 1, TRIES do
			local mid = (lo + hi) * 0.5
			local z = fly_to_line(state, pen.goal, bx, by, ux * speed, uy * speed, mid)
			if z ~= nil and z < want then
				lo = mid
			else
				hi = mid
			end
		end
		vz = lo
	end
	if b.owner ~= 0 then
		dribble.release(state, "kick")
	end
	b.held_by = 0
	b.x, b.y, b.z = bx, by, 0
	ball.launch(b, ux * speed, uy * speed, vz, 0, p.id)
	b.lift = 0
	ball.end_flight(b)
	-- no aftertouch on a penalty: the stick after it bends nothing
	b.at_ticks = 0
	b.at_player = p.id
	b.at_dir = p.dir
	b.at_ux, b.at_uy = nil, nil -- (ANY WAY, kick.lua: a penalty is struck along one of the 8 ways)
	b.at_kind = kind
	b.at_curl = 0
	p.touch_cooldown = whole(cfg.kick.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	local w = whole(cfg.kick.watch_ticks, 0)
	if w > 0 then
		p.watch_ticks = w
		p.speed, p.vx, p.vy = 0, 0, 0
	end
	p.swing_ticks = 0
	pen.stage = M.TAKEN
	pen.side = side
	pen.hold = hold and 1 or 0
	pen.guess, pen.guessed = 0, 0
	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = bx, by, 0
	e.dir = p.dir
	e.kind = kind
	e.style = style
	e.speed = speed
	e.volley = false
	e.penalty = true
	e.side = side
	return e
end

--- A person's kick button and stick for taker p this tick (the kick-about:
-- M.pads; the team match: restart.lua): down = the button is down, d = the
-- stick's snapped direction (0 = none). The button must have been up once
-- since the set-up; then let go before kick.hold_ticks is the tap, still
-- down at it the hold, each to the side the stick gives as it leaves.
-- Returns the "kick" event when it is struck, else nil.
function M.take(state, p, down, d)
	local pen = state.penalty
	if pen == nil or pen.stage ~= M.SET or p.id ~= pen.on then
		return nil
	end
	if pen.up == 0 then
		if not down then
			pen.up = 1
		end
		return nil
	end
	if down then
		pen.press = pen.press + 1
		if pen.press >= kick.hold_ticks(state.cfg) then
			return strike(state, p, side_of(d), true)
		end
		return nil
	end
	if pen.press > 0 then
		return strike(state, p, side_of(d), false)
	end
	return nil
end

--- The team match, restart.lua rule 19 for a CPU taker p: his direction
-- (rng.int -1..1) and the tap or the hold (rng.int 0..1), the CPU's own
-- choice. Returns the "kick" event.
function M.cpu_take(state, p)
	local side = rng.int(state.rng, -1, 1)
	local hold = rng.int(state.rng, 0, 1) == 1
	return strike(state, p, side, hold)
end

--- THE ODDS in the header: the chance keeper k guesses the way of taker
-- p's kick (0..1).
function M.guess_chance(cfg, k, p)
	local pc = cfg.penalty
	local third = 1 / 3
	local kr = 1 + 9 * attrs.get(cfg, k.attrs, "agility")
	local tr = 1 + 9 * attrs.get(cfg, p.attrs, "shooting")
	local gap = kr - tr
	local a = gap
	if a < 0 then
		a = -a
	end
	local from = pc.mismatch_from
	if not (a >= from) then
		return third
	end
	local t = 1
	if 9 - from > 0 then
		t = vec.clamp((a - from) / (9 - from), 0, 1)
	end
	local most = pc.guess_least
	if gap > 0 then
		most = pc.guess_most
	end
	return vec.clamp(third + (most - third) * t, 0, 1)
end

--- keeper.lua's penalty entry, for keeper k at his step (k_state "set"):
--   nil       it is not his penalty this tick: he is himself
--   "hold"    he stands where he is and does nothing else (set up and not
--             yet struck; or struck, guessed, and still on its way)
--   "guess", guess, side   it was struck this tick at his goal: his guess
--             (-1, 0, +1; THE ODDS: two rng.float draws) and the kick's
--             side. He goes now (keeper.lua). A "penalty_guess" event.
function M.keeper(state, k)
	local pen = state.penalty
	if pen == nil or pen.goal ~= k.k_goal or pen.stage == M.GIVEN then
		return nil
	end
	if pen.stage == M.SET or pen.guessed == 1 then
		return "hold"
	end
	local t = player_of(state, pen.on)
	local chance = M.guess_chance(state.cfg, k, t)
	local u1 = rng.float(state.rng)
	local u2 = rng.float(state.rng) -- (always drawn: the stream stays in step)
	local guess = pen.side
	if not (u1 < chance) then
		-- one of the other two ways, half each (the lower first)
		local o1, o2 = -1, 0
		if pen.side == -1 then
			o1, o2 = 0, 1
		elseif pen.side == 0 then
			o1, o2 = -1, 1
		end
		guess = (u2 < 0.5) and o1 or o2
	end
	pen.guess = guess
	pen.guessed = 1
	local e = events.emit(state, "penalty_guess")
	e.player = k.id
	e.goal = pen.goal
	e.guess = pen.guess
	e.side = pen.side
	e.chance = chance
	return "guess", pen.guess, pen.side
end

-- The kick-about's own "restart_taken" (the team match's is restart.lua's).
local function taken_event(state, pen, e)
	local tk = events.emit(state, "restart_taken")
	tk.kind = "penalty"
	tk.team = pen.team
	tk.player = pen.on
	tk.x, tk.y = spot(state, pen.goal)
	tk.forced = false
	tk.style = (e.kind == kick.POWER) and "hold" or "tap"
	tk.side = e.side
end

--- The mode's rules (world step 8, after the ball has moved): see GIVEN,
-- SET UP and THE KEEPER GUESSES in the header. goal_pending is true when
-- the mode has a goal given and its restart still to come (or one scored
-- this tick). Returns two booleans: dead (the ball is dead for the
-- penalty: the mode does none of its other rules this tick) and set (it
-- was set up on this tick: the team match makes it its restart now).
function M.rules(state, goal_pending)
	local pen = state.penalty
	if pen == nil then
		return false, false
	end
	local b = state.ball
	if pen.stage == M.GIVEN then
		if goal_pending or events.find(state, "goal") ~= nil or b.in_goal ~= 0 then
			state.penalty = nil -- the goal stands
			return false, false
		end
		if pen.fresh == 1 then
			pen.fresh = 0
			local e = events.emit(state, "penalty")
			e.goal, e.team, e.by, e.on = pen.goal, pen.team, pen.by, pen.on
			e.x, e.y = spot(state, pen.goal)
		end
		freeze(state, pen)
		if pen.ticks > 0 then
			pen.ticks = pen.ticks - 1
		end
		if pen.ticks <= 0 then
			set_up(state, pen)
			return true, true
		end
		return true, false
	end
	if pen.stage == M.SET then
		pen.ticks = pen.ticks + 1
		if b.owner ~= pen.on or b.held_by ~= 0 then
			own(state, player_of(state, pen.on), spot(state, pen.goal)) -- (it never leaves him but by his kick)
		end
		return true, false
	end
	-- taken: the keeper's turn lasts while the ball is still that kick
	local p = player_of(state, pen.on)
	local still = p ~= nil and kick.still_his(state, p) and (b.vx ~= 0 or b.vy ~= 0 or b.vz ~= 0)
	if not still then
		state.penalty = nil
	end
	return false, false
end

-- Neutral buttons on pad (stick left as it is): nothing held, no edges.
local function hush_buttons(pad)
	pad.kick, pad.through = false, false
	pad.kick_pressed, pad.kick_released = false, false
	pad.through_pressed, pad.through_released = false, false
	pad.kick_ticks = 0
end

-- No stick on pad: he does not run.
local function hush_stick(pad)
	pad.mx, pad.my = 0, 0
	pad.dir, pad.dir_prev = 0, 0
end

--- The kick-about, world step 2 right after input.read (the team match does
-- this in control.lua and restart.lua): during the pause every pad is
-- neutral but for the debug buttons; once it is set up the taker's kick
-- button and stick are the penalty's (M.take): his pad gets neither, so he
-- stands facing the goal. When it is struck, the "restart_taken" event.
function M.pads(state)
	local pen = state.penalty
	if pen == nil then
		return
	end
	local pads = state.pads
	if pen.stage == M.GIVEN then
		for slot = 1, #pads do
			hush_stick(pads[slot])
			hush_buttons(pads[slot])
		end
		return
	end
	if pen.stage ~= M.SET then
		return
	end
	local p = player_of(state, pen.on)
	local pad = p and pads[p.slot]
	if pad == nil then
		return
	end
	local e = M.take(state, p, pad.kick, pad.dir)
	hush_stick(pad)
	hush_buttons(pad)
	if e ~= nil then
		taken_event(state, pen, e)
	end
end

local function is_num(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local NUMBERS = { "goal", "team", "by", "on", "ticks", "up", "press", "side", "hold", "guess", "guessed", "fresh" }

--- True when state.penalty of snapshot `s` is whole (or absent).
function M.check(s)
	local pen = s.penalty
	if pen == nil then
		return true
	end
	if type(pen) ~= "table" or (pen.stage ~= M.GIVEN and pen.stage ~= M.SET and pen.stage ~= M.TAKEN) then
		return false
	end
	for i = 1, #NUMBERS do
		if not is_num(pen[NUMBERS[i]]) then
			return false
		end
	end
	if pen.goal ~= 1 and pen.goal ~= 2 then
		return false
	end
	local p = s.players[pen.on]
	return type(p) == "table" and p.id == pen.on and p.role == "outfield" and p.team == pen.team
end

return M
