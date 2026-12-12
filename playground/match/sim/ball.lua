-- match/sim/ball.lua
-- The ball: a physical object that only ever moves by its own velocity.
-- An outfield player can OWN it (owner, see match/sim/dribble.lua): his feet
-- then set its velocity and this module still moves it. Two things write its
-- position directly: a keeper's hands (held_by) and dribble.sticky = 1.
--
-- State (state.ball, plain numbers):
--   x, y        m, centre projected on the grass
--   z           m, height of the BOTTOM of the ball above the grass (rest = 0)
--   vx, vy, vz  m/s
--   spin        rad/s about the vertical axis. Positive spin bends the path to
--               the LEFT of travel, i.e. toward (-vy, vx).
--   lift        m/s^2, an upward push on the ball while it flies (the lift a
--               struck ball gets from the way it was hit). It works against
--               gravity, fades by ball.lift_decay a second, and is gone at
--               the first bounce. Set by a kick (match/sim/kick.lua): with
--               it a ball can leave the foot low and climb as it goes,
--               instead of jumping up at the strike. 0 = a plain arc.
--   fly_n, fly_h, fly_up, fly_jump, fly_hang
--               a FLIGHT PLAN: the height of a struck shot is flown to a
--               shape set at the strike, not left to gravity (plan 21; set by
--               match/sim/kick.lua, flown by ball.step). fly_n is 0 with no
--               plan, else 1 + the ticks flown so far. It CLIMBS fly_h metres
--               in fly_up ticks, then flies LEVEL for fly_hang ticks; then
--               the plan ends and gravity has it. fly_jump
--               (0..1) shapes the climb: 1 = it has all its upward speed at
--               the strike and loses it steadily (jumps up, levels off); 0 =
--               it starts level and curves up and over (leaves flat); between
--               is a mix.
--               Along the grass it moves as any ball does (drag,
--               curl). The plan ends at the first bounce and whenever the
--               ball is played, rebounds, is owned or is in a goal
--               (ball.end_flight).
--   bar_wait    1 = a shot marked at its strike to go in off the bar, waiting
--               for the kicker's stick to be done with it (match/sim/
--               kick.lua, IN OFF THE BAR, NOW AND THEN, plan 99); else nil.
--               Gone with the flight plan (ball.end_flight).
--   fly_dn, fly_drop
--               THE DIP (plan 69, match/sim/free_kick.lua): only there on a
--               dipping free kick; absent otherwise. After the climb and the
--               level part the plan goes on DOWN: fly_dn metres in fly_drop
--               ticks, steeper and steeper (as if gravity were stronger);
--               then it ends and gravity has it, falling as it then is.
--   bend, bend_i, bend_n, bend_late
--               THE BEND (plan 69, match/sim/free_kick.lua): only there on a
--               free kick until something stops it; absent otherwise. Instead
--               of spin, its line turns by `bend` radians (+ = left) in all
--               over the bend_n ticks of its flight to the goal line (bend_i
--               of them done): evenly with bend_late 0, hardly at all at first
--               and more and more as it goes with 1. A bounce does not end it;
--               a touch, a post, a net or a wall does (ball.end_bend).
--   net_*       THE DENT IN A NET (plan 40, a spike: it lives on the ball
--               because only the ball makes one). The net is soft from the
--               inside: the ball goes on past where the panel hangs, the net
--               stops it and carries it back, and the dent then rings down.
--               net_goal   0, or the goal whose net is dented
--               net_panel  1 back, 2 the -y side, 3 the +y side, 4 the roof
--               net_held   1 while the ball is in the pocket, else 0
--               net_back   1 once the net has stopped it and is carrying it back
--               net_a, net_b  where on the panel the deepest point is: back
--                          (y, height), a side (metres beyond the goal line,
--                          height), roof (metres beyond the goal line, y)
--               net_depth  m the deepest point is out from where the panel
--                          hangs (+ out of the goal; it swings a little the
--                          other way as it settles)
--               net_vel    m/s, how fast that is changing while it settles
--               net_peak   m, the deepest it got this time
--   wx, wy, wz, qx, qy, qz, qw
--               THE BALL'S TURNING (match/sim/turn.lua): how it is turning (rad/s
--               about x, y and up) and how it is turned (a quaternion). Worked
--               out there, after ball.step, from what the ball did; nothing in
--               here reads them, and ball.step does not touch them.
--   last_touch  id of the last player to touch it, 0 = nobody
--   rebound     1 once the ball has come off a post, the bar, a net or a wall
--               since a player last played it, else 0. A player's body leaves
--               alone, and his foot cannot strike again, only the ball he has
--               just played while it leaves him; a rebound is a new ball for
--               both (dribble.lua, kick.lua). It also ends the ownership of a
--               ball somebody was carrying (dribble.after_ball).
--   in_goal     0, or the index into state.geom.goals of the goal it is in.
--               Once set the ball is kept inside that net until ball.place.
--               At a wall end it is set when the ball strikes the painted
--               goal and the ball comes back off the wall, dead, until
--               ball.place.
--   held_by     0, or the id of a keeper holding the ball in his hands. While
--               non-zero ball.step leaves the ball completely alone (no
--               physics, contacts or goal test): the holder writes its
--               position each tick and sets held_by back to 0 to release it.
--               Dribbling never uses this: outfield players never hold the ball.
--   owner       0, or the id of the outfield player who has the ball under
--               control at his feet. Written only by match/sim/dribble.lua
--               (gather, release); ball.place clears it. ball.step ignores it.
--   chip_by, chip_t, chip_s, chip_k
--               THE CHIP (plan 67, match/sim/chip.lua): only there while a
--               person's finish may still become the chip, or the chip is
--               in the air; absent otherwise. ball.played and ball.place
--               clear them (any touch, kick or respawn ends the chip).
--
-- Physics per tick (ball.step), all values from state.cfg.ball:
--   * In the air: gravity (less the ball's lift), quadratic air drag and
--     curl (sideways acceleration
--     = curl_strength * spin * horizontal speed). The acceleration is fixed
--     for the tick and positions use x + v*t + a*t*t/2, so with drag and
--     spin off the flight is an exact parabola. A ball on a flight plan
--     (fly_n > 0) takes its upward speed and acceleration from the plan
--     instead of from gravity, lift and drag.
--   * Grass contact is solved at the exact time of impact inside the tick:
--     vertical speed * bounce_restitution, horizontal speed reduced by Coulomb
--     friction, capped by bounce_grip_max. A rebound slower than
--     bounce_stop_speed stays down, which ends the bouncing cleanly.
--   * On the grass (z = 0, vz = 0): deceleration roll_decel + roll_drag * speed
--     until slower than rest_speed, then a dead stop (spin cleared too).
--     No gravity, no jitter.
--   * Collisions with posts, bar, net and walls are discrete tests on a path
--     cut into pieces no longer than sweep_step whenever the ball is near a
--     goal. A piece is never longer than half a ball radius whatever
--     sweep_step says, so the centre can never skip over a post (thicker
--     than that) or through a zero-thickness net panel (it would have to
--     start within one radius of it), whatever the speed. That argument
--     needs the ball to START each tick clear of the frame, and a keeper's
--     contact can leave it pressed against a panel or a post (he moves the
--     ball to where it rests against his body), so the frame is also tested
--     once before the first piece: an overlapping ball is pushed back out on
--     the side its centre is on and comes off the net or the woodwork.
--     Away from the goals only planes are involved (grass, walls), which
--     cannot be tunnelled, so one piece per tick is enough.
--   * The walls (cfg.walls, at geom.wall_x / wall_y) are optional: with
--     walls.active = 0 the ball is free to leave and the match mode decides
--     what happens to it.
--   * A WALL END (cfg.ends.kind_N = 1, geom.goals[N].kind = pitch.WALL) has a
--     wall on its goal line with the goal painted on it, always solid, up to
--     geom.end_wall_height: the ball comes straight back off it (see
--     collide_end). A strike inside the painted frame is a goal: the
--     "goal" event fires, in_goal is set, and the ball drops dead at the
--     foot of the wall (only ends.goal_keep of its rebound is left), dead
--     (nobody can play it) until it is placed again. The pieces
--     used near a net goal are used near the wall too, so the point where
--     the ball meets it is exact to a fraction of a piece.
--   * A RAILING END (kind 2, pitch.RAIL) works the same way, with real goal
--     posts and a top rail (the bar, across the whole width) in front of the
--     infill, and its top at the top rail (see collide_end).
--
-- Events emitted: "bounce", "post", "net", "wall", "goal" (see events.lua).
-- A "wall" event from an end wall or railing also carries goal (the end's
-- index) and part ("wall" | "railing"); off the infill or the wall its x,
-- y, z are where the ball met it.
-- The ball never uses the PRNG.

local events = require("match.sim.events")
local pitch = require("match.sim.pitch")

local M = {}

local sqrt = math.sqrt
local ceil = math.ceil
local huge = math.huge

local MAX_PIECES = 256 -- hard cap on path pieces per tick
local MAX_IMPACTS = 4 -- grass impacts handled inside one piece

local function finite(v)
	return v == v and v ~= huge and v ~= -huge
end

--- A new ball at rest on the centre spot.
function M.new()
	return {
		x = 0,
		y = 0,
		z = 0,
		vx = 0,
		vy = 0,
		vz = 0,
		spin = 0,
		lift = 0,
		fly_n = 0,
		fly_h = 0,
		fly_up = 0,
		fly_jump = 0,
		fly_hang = 0,
		last_touch = 0,
		rebound = 0,
		in_goal = 0,
		held_by = 0,
		owner = 0,
		net_goal = 0,
		net_panel = 0,
		net_held = 0,
		net_back = 0,
		net_a = 0,
		net_b = 0,
		net_depth = 0,
		net_vel = 0,
		net_peak = 0,
		net_grip = 0,
		net_ga = 0,
		net_gb = 0,
		net_ua = 0,
		net_ub = 0,
		net_uva = 0,
		net_uvb = 0,
		net_p2 = 0,
		net_g2 = 0,
		net_a2 = 0,
		net_c2 = 0,
		net_d2 = 0,
		net_v2 = 0,
		net_k2 = 0,
		net_h2 = 0,
		wx = 0, -- (match/sim/turn.lua)
		wy = 0,
		wz = 0,
		qx = 0,
		qy = 0,
		qz = 0,
		qw = 1,
	}
end

-- The net lets go of the ball: from here its dent settles by itself
-- (settle_net), carrying on at the pace `vel` it was moving at.
local function net_release(b, vel)
	if b.net_held ~= 0 then
		b.net_held = 0
		b.net_back = 0
		b.net_vel = vel
	end
end

--- End whatever the last kick gave the ball's flight: its lift and its
-- flight plan. From here it is an ordinary ball.
function M.end_flight(b)
	b.lift = 0
	b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = 0, 0, 0, 0, 0
	b.fly_dn, b.fly_drop = nil, nil
	b.bar_wait = nil -- (kick.lua, plan 99: a shot marked to go in off the bar)
end

--- End a free kick's bend: from here the ball runs straight (plan 69).
function M.end_bend(b)
	b.bend, b.bend_i, b.bend_n, b.bend_late = nil, nil, nil, nil
end

--- Put the ball at rest at (x, y, z); z defaults to 0. Clears spin, last_touch,
-- rebound, in_goal, held_by and owner. Used for spawns and resets.
function M.place(b, x, y, z)
	b.x, b.y, b.z = x, y, z or 0
	b.vx, b.vy, b.vz = 0, 0, 0
	b.spin = 0
	b.wx, b.wy, b.wz = 0, 0, 0 -- (match/sim/turn.lua: put down, it is not turning)
	M.end_flight(b)
	M.end_bend(b)
	b.last_touch = 0
	b.rebound = 0
	b.in_goal = 0
	b.held_by = 0
	b.owner = 0
	if b.chip_by ~= nil then
		b.chip_by, b.chip_t, b.chip_s, b.chip_k = nil, nil, nil, nil -- (plan 67: no chip about)
	end
	net_release(b, 0) -- taken out of the net: the dent it leaves settles by itself
end

--- Give the ball a new velocity (replacing the old one). spin and player_id
-- are optional: nil leaves spin / last_touch unchanged. With a player_id the
-- ball has been played: last_touch is set and rebound cleared.
function M.launch(b, vx, vy, vz, spin, player_id)
	b.vx, b.vy, b.vz = vx, vy, vz
	if spin ~= nil then
		b.spin = spin
	end
	if player_id ~= nil then
		M.played(b, player_id)
	end
end

--- Record that player `player_id` has just played the ball. That ends the
-- flight the last kick gave it (a new kick sets its own afterwards).
function M.played(b, player_id)
	b.last_touch = player_id
	b.rebound = 0
	M.end_flight(b)
	M.end_bend(b)
	if b.chip_by ~= nil then
		b.chip_by, b.chip_t, b.chip_s, b.chip_k = nil, nil, nil, nil -- (plan 67: a touch ends the chip)
	end
end

--- Total speed in m/s.
function M.speed(b)
	return sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
end

--- Speed along the grass in m/s.
function M.ground_speed(b)
	return sqrt(b.vx * b.vx + b.vy * b.vy)
end

--- True when the ball is on the grass and not moving vertically.
function M.grounded(b)
	return b.z <= 0 and b.vz == 0
end

--- Distance in m a ball rolling on the grass at `speed` m/s covers in one
-- tick of `dt` seconds. This is exactly what ball.step does to a grounded
-- ball away from every obstacle (bc = cfg.ball); dribble.lua uses it to know
-- where a ball it has just played will be at the end of the tick.
function M.roll_distance(bc, speed, dt)
	if not (speed > 0) or speed <= bc.rest_speed then
		return 0 -- too slow to roll: ball.step stops it dead
	end
	local decel = bc.roll_decel + bc.roll_drag * speed
	if decel < 0 then
		decel = 0
	end
	if decel * dt >= speed then
		return speed * (speed / decel) * 0.5 -- stops inside the tick
	end
	return speed * dt - 0.5 * decel * dt * dt
end

--- The inverse of ball.roll_distance: the speed in m/s a rolling ball needs at
-- the start of a tick to cover `dist` metres during it. Returns 0 when dist
-- is so short that the ball would have to roll slower than cfg.ball.rest_speed
-- (it cannot: a fraction of a millimetre with the shipped grass friction).
function M.roll_speed(bc, dist, dt)
	if not (dist > 0) or dist == huge then
		return 0
	end
	local c0, k = bc.roll_decel, bc.roll_drag
	if not (c0 > 0) then
		c0 = 0
	end
	if not (k > 0) then
		k = 0
	end
	-- rolling for the whole tick: dist = v * dt - (c0 + k * v) * dt * dt / 2
	local den = dt * (1 - 0.5 * k * dt)
	if den > 0 then
		local v = (dist + 0.5 * c0 * dt * dt) / den
		if (c0 + k * v) * dt < v and v > bc.rest_speed then
			return v
		end
	end
	-- stopping inside the tick: dist = v * v / (2 * (c0 + k * v))
	local v = k * dist + sqrt(k * k * dist * dist + 2 * c0 * dist)
	if v > bc.rest_speed then
		return v
	end
	return 0
end

--- True when every number in the ball is finite.
function M.valid(b)
	return finite(b.x)
		and finite(b.y)
		and finite(b.z)
		and finite(b.vx)
		and finite(b.vy)
		and finite(b.vz)
		and finite(b.spin)
		and finite(b.lift)
		and finite(b.fly_n)
		and finite(b.fly_h)
		and finite(b.fly_up)
		and finite(b.fly_jump)
		and finite(b.fly_hang)
		and finite(b.net_a)
		and finite(b.net_b)
		and finite(b.net_depth)
		and finite(b.net_vel)
		and finite(b.net_peak)
end

----------------------------------------------------------------------------
-- Grass
----------------------------------------------------------------------------

-- The ball is at z = 0 with vz <= 0: bounce or settle.
local function ground_bounce(state, b, bc)
	local vin = -b.vz
	if vin < 0 then
		vin = 0
	end
	local vout = vin * bc.bounce_restitution
	local vx, vy = b.vx, b.vy
	local sh = sqrt(vx * vx + vy * vy)
	if sh > 0 then
		local dv = bc.bounce_friction * (vin + vout)
		local cap = bc.bounce_grip_max * sh
		if dv > cap then
			dv = cap
		end
		local k = (sh - dv) / sh
		if k < 0 then
			k = 0
		elseif k > 1 then
			k = 1
		end
		b.vx, b.vy = vx * k, vy * k
	end
	local keep = 1 - bc.bounce_spin_loss
	if keep < 0 then
		keep = 0
	elseif keep > 1 then
		keep = 1
	end
	b.spin = b.spin * keep
	M.end_flight(b) -- whatever was carrying it is gone once it has landed
	if vout < bc.bounce_stop_speed then
		vout = 0
	end
	b.z = 0
	b.vz = vout
	if vin >= bc.bounce_stop_speed then
		local e = events.emit(state, "bounce")
		e.x, e.y, e.speed = b.x, b.y, vin
	end
end

-- Move the ball for time h under constant acceleration, resolving grass
-- impacts at their exact time.
local function advance(state, b, bc, ax, ay, az, h)
	for _ = 1, MAX_IMPACTS do
		if b.z <= 0 and b.vz == 0 and not (az > 0) then
			-- on the grass: slide/roll for the rest of the piece
			b.z = 0
			b.x = b.x + b.vx * h + 0.5 * ax * h * h
			b.y = b.y + b.vy * h + 0.5 * ay * h * h
			b.vx = b.vx + ax * h
			b.vy = b.vy + ay * h
			return
		end
		local z1 = b.z + b.vz * h + 0.5 * az * h * h
		if z1 >= 0 then
			b.x = b.x + b.vx * h + 0.5 * ax * h * h
			b.y = b.y + b.vy * h + 0.5 * ay * h * h
			b.z = z1
			b.vx = b.vx + ax * h
			b.vy = b.vy + ay * h
			b.vz = b.vz + az * h
			return
		end
		-- Time of impact t in [0, h]: z + vz*t + az*t*t/2 = 0.
		local t, vc
		if az ~= 0 then
			local disc = b.vz * b.vz - 2 * az * b.z
			if disc < 0 then
				disc = 0
			end
			vc = -sqrt(disc) -- vertical speed at impact
			t = (vc - b.vz) / az
		elseif b.vz < 0 then
			vc = b.vz
			t = -b.z / b.vz
		else
			vc = 0
			t = 0
		end
		if not (t >= 0) then
			t = 0
		elseif t > h then
			t = h
		end
		b.x = b.x + b.vx * t + 0.5 * ax * t * t
		b.y = b.y + b.vy * t + 0.5 * ay * t * t
		b.vx = b.vx + ax * t
		b.vy = b.vy + ay * t
		b.z = 0
		b.vz = vc
		ground_bounce(state, b, bc)
		h = h - t
		if h <= 0 then
			return
		end
	end
	-- Too many impacts in one piece (degenerate tuning): settle on the grass.
	b.z = 0
	b.vz = 0
	b.x = b.x + b.vx * h
	b.y = b.y + b.vy * h
end

----------------------------------------------------------------------------
-- Contacts
----------------------------------------------------------------------------

-- Ball centre (cx, cy, cz) against the point (qx, qy, qz) of a shape nearest
-- to it, where contact happens at distance R. Pushes the ball out along the
-- contact normal and reflects its velocity with restitution e and tangential
-- loss f. Returns the closing speed (>= 0), or -1 when there is no contact.
local function resolve(b, r, qx, qy, qz, R, e, f, stop_speed)
	local dx, dy, dz = b.x - qx, b.y - qy, (b.z + r) - qz
	local d2 = dx * dx + dy * dy + dz * dz
	if d2 >= R * R then
		return -1
	end
	local nx, ny, nz
	if d2 > 1e-18 then
		local d = sqrt(d2)
		nx, ny, nz = dx / d, dy / d, dz / d
	else
		-- centre exactly on the shape: back out the way it came
		local sp = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
		if sp > 1e-9 then
			nx, ny, nz = -b.vx / sp, -b.vy / sp, -b.vz / sp
		else
			nx, ny, nz = 0, 0, 1
		end
	end
	b.x = qx + nx * R
	b.y = qy + ny * R
	b.z = qz + nz * R - r
	if b.z < 0 then
		b.z = 0
	end
	local vn = b.vx * nx + b.vy * ny + b.vz * nz
	if vn >= 0 then
		return 0
	end
	if -vn < stop_speed then
		e = 0 -- soft contact: no rebound, so a resting ball does not chatter
	end
	local keep = 1 - f
	local tx, ty, tz = b.vx - vn * nx, b.vy - vn * ny, b.vz - vn * nz
	b.vx = tx * keep - e * vn * nx
	b.vy = ty * keep - e * vn * ny
	b.vz = tz * keep - e * vn * nz
	return -vn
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

local function contact_event(state, b, ev_type, speed, min_speed)
	if speed < min_speed then
		return nil
	end
	local e = events.emit(state, ev_type)
	e.x, e.y, e.z, e.speed = b.x, b.y, b.z, speed
	return e
end

-- The walls: four vertical planes (only called while cfg.walls.active). At
-- a wall or railing end the barrier stands on the goal line instead and
-- collide_end handles that end.
local function collide_walls(state, b, bc, wc, geom, r)
	local e, keep = wc.restitution, 1 - wc.friction
	local min_speed = bc.contact_event_speed
	local lim = geom.wall_x - r
	local goals = geom.goals
	if b.x > lim and goals[2].kind ~= pitch.NET or b.x < -lim and goals[1].kind ~= pitch.NET then
		-- that end has its own wall or railing (collide_end): nothing to do here
		lim = huge
	end
	if b.x > lim then
		b.x = lim
		if b.vx > 0 then
			local s = b.vx
			b.vx, b.vy, b.vz = -s * e, b.vy * keep, b.vz * keep
			b.rebound = 1
			contact_event(state, b, "wall", s, min_speed)
		end
	elseif b.x < -lim then
		b.x = -lim
		if b.vx < 0 then
			local s = -b.vx
			b.vx, b.vy, b.vz = s * e, b.vy * keep, b.vz * keep
			b.rebound = 1
			contact_event(state, b, "wall", s, min_speed)
		end
	end
	lim = geom.wall_y - r
	if b.y > lim then
		b.y = lim
		if b.vy > 0 then
			local s = b.vy
			b.vy, b.vx, b.vz = -s * e, b.vx * keep, b.vz * keep
			b.rebound = 1
			contact_event(state, b, "wall", s, min_speed)
		end
	elseif b.y < -lim then
		b.y = -lim
		if b.vy < 0 then
			local s = -b.vy
			b.vy, b.vx, b.vz = s * e, b.vx * keep, b.vz * keep
			b.rebound = 1
			contact_event(state, b, "wall", s, min_speed)
		end
	end
end

-- The barrier of a wall or railing end (goal g, index gi; pitch.WALL or
-- pitch.RAIL): the plane of the goal line from the grass up to its top
-- (pitch.end_height). (x0, y0, z0) is where the ball was at the start of the
-- piece just moved.
--   * Railing first: its goal posts and its top rail are round bars that
--     stand out in front of the infill, so they are met first and the ball
--     comes off them as off a post (ball.post_restitution, post_friction):
--     a "post" event (part "post", or "bar" for the top rail between the
--     posts) or, for the top rail outside the goal, a "wall" event with
--     part "railing".
--   * Then the plane: a ball whose centre has come within r of it is put back
--     against it and, if it was moving into it, comes straight back off: its
--     speed into it times restitution, the rest times 1 - friction, spin
--     times 1 - spin loss (ends.wall_* for a wall, ends.rail_* for a
--     railing). The point where it met the plane (where its centre crossed
--     the contact plane during the piece) decides a goal: centre between the
--     middles of the posts (|y| < post_y) and below the middle of the bar
--     (top). A ball whose centre was at or above the top as it got there goes
--     over, and a ball whose centre is beyond the goal line is behind it: both
--     are left alone (the match mode deals with a ball that has gone over).
--     A goal drops dead instead of coming back: only ends.goal_keep of the
--     rebound is left (out from the end, along it, its rise and its spin), so
--     it falls to the ground at the foot of the paint or the bars.
-- Returns ends.goal_keep when the ball has just scored (so ball.step can cut
-- the rest of the tick's drag and curl the same way), else nil.
local function collide_end(state, b, bc, ec, geom, r, g, gi, x0, y0, z0, min_speed)
	local drop_keep = nil
	local hl = geom.half_length
	local side = g.side
	local rail = g.kind == pitch.RAIL
	local d = side * b.x
	if rail then
		local R = r + geom.post_radius
		if d > hl - R and d < hl + R then
			local py, top = geom.post_y, geom.top
			local pe, pf, stop = bc.post_restitution, bc.post_friction, bc.bounce_stop_speed
			for _ = 1, 2 do
				local hit = false
				for sy = -1, 1, 2 do
					local s = resolve(b, r, g.line_x, sy * py, clamp(b.z + r, 0, top), R, pe, pf, stop)
					if s >= 0 then
						hit = true
						if s > 0 then
							b.rebound = 1
						end
						local ev = contact_event(state, b, "post", s, min_speed)
						if ev then
							ev.goal, ev.part = gi, "post"
						end
					end
				end
				local s = resolve(b, r, g.line_x, b.y, top, R, pe, pf, stop)
				if s >= 0 then
					hit = true
					if s > 0 then
						b.rebound = 1
					end
					local ev
					if b.y > -py and b.y < py then
						ev = contact_event(state, b, "post", s, min_speed)
						if ev then
							ev.goal, ev.part = gi, "bar"
						end
					else
						ev = contact_event(state, b, "wall", s, min_speed)
						if ev then
							ev.goal, ev.part = gi, "railing"
						end
					end
				end
				if not hit then
					break
				end
			end
			d = side * b.x
		end
	end
	local lim = hl - r
	if d <= lim or d >= hl then
		return
	end
	-- where it met the plane
	local yi, zi = b.y, b.z + r
	local d0 = side * x0
	if d0 < lim and d > d0 then
		local f = (lim - d0) / (d - d0)
		yi = y0 + (b.y - y0) * f
		zi = z0 + (b.z - z0) * f + r
	end
	if not (zi < pitch.end_height(geom, g)) then
		return -- over the top
	end
	b.x = side * lim
	local s = side * b.vx
	if not (s > 0) then
		return -- already coming away from it (a keeper left it pressed there)
	end
	local e, f, loss
	if rail then
		e, f, loss = ec.rail_restitution, ec.rail_friction, ec.rail_spin_loss
	else
		e, f, loss = ec.wall_restitution, ec.wall_friction, ec.wall_spin_loss
	end
	local speed = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
	local keep = clamp(1 - f, 0, 1)
	local scored = b.in_goal == 0 and yi > -geom.post_y and yi < geom.post_y and zi < geom.top
	b.vx = -side * s * clamp(e, 0, 1)
	b.vy = b.vy * keep
	b.vz = b.vz * keep
	b.spin = b.spin * clamp(1 - loss, 0, 1)
	if scored then
		-- a goal drops dead: only ends.goal_keep of the rebound (out from the
		-- end, along it, and any rise) is left, so it falls at the foot of the
		-- paint or the bars; a falling ball keeps falling
		local k = clamp(ec.goal_keep or 0, 0, 1)
		b.vx = b.vx * k
		b.vy = b.vy * k
		if b.vz > 0 then
			b.vz = b.vz * k
		end
		b.spin = b.spin * k
		drop_keep = k
	end
	b.rebound = 1
	if scored then
		-- goal first, then the thud: a mode reading "wall" as a miss sees the
		-- goal before it
		b.in_goal = gi
		local ev = events.emit(state, "goal")
		ev.goal = gi
		ev.x, ev.y, ev.z = b.x, yi, zi - r
		ev.speed = speed
	end
	if s >= min_speed then
		local ev = events.emit(state, "wall")
		ev.x, ev.y, ev.z, ev.speed = b.x, yi, zi - r, s
		ev.goal = gi
		ev.part = rail and "railing" or "wall"
	end
	return drop_keep
end

-- THE SOFT NET (plan 40). From inside the goal a panel of the net is not a
-- wall: the ball goes on past where it hangs, the net pulls against it harder
-- the further it is pushed (a spring: a shot arriving at net_give_speed is
-- stopped net_give metres out, a slower one sooner, and never further than
-- net_give_max), and once it has stopped it the net brings it back to where
-- the panel hangs, the ball cradled in it (a damped spring, net_return and
-- net_wobble). There the net lets go: the ball keeps only net_release_keep of
-- that pace and drops at the foot of the net, and the net swings on in past
-- where it hangs and settles (settle_net).
-- While the ball is in the pocket the dent is the ball: its deepest point is
-- the far side of the ball. h is the time of the piece just moved (0: only
-- look for a contact). Returns true while the ball is in the pocket: the
-- stiff panels are then left out, and the panels next to the pushed one are
-- taken to carry on outward, so it cannot leave through a seam.
-- How far the far side of the ball is out past panel p of goal g's net, and
-- its pace outward through it.
local function net_pen(b, r, g, geom, p)
	if p == 1 then
		return g.side * b.x + r - g.back, g.side * b.vx
	elseif p == 2 then
		return r - geom.net_y - b.y, -b.vy
	elseif p == 3 then
		return b.y + r - geom.net_y, b.vy
	end
	return b.z + 2 * r - geom.top, b.vz
end

-- The ball meets panel p of goal gi's net at pace s into it. What it loses
-- along the net and how it rides up it are the net's old rules
-- (net_friction, net_lift, plan 38), with one change: the net can only take
-- from its pace ALONG it net_grip times its pace INTO it, so a ball that
-- brushes a panel on its way past (the bounce up after in off the bar,
-- brushing the back net on its way to the roof) is not stopped by it.
local function net_meet(state, b, bc, gi, p, s)
	if s > 0 then
		local ta, tb
		if p == 1 then
			ta, tb = b.vy, b.vz
		elseif p == 4 then
			ta, tb = b.vx, b.vy
		else
			ta, tb = b.vx, b.vz
		end
		local along = sqrt(ta * ta + tb * tb)
		local lose = bc.net_friction
		if lose < 0 then
			lose = 0
		elseif lose > 1 then
			lose = 1
		end
		local grip = (bc.net_grip or 1e9) * s
		if along > 0 and lose * along > grip then
			lose = grip / along
		end
		local keep = 1 - lose
		ta, tb = ta * keep, tb * keep
		if p == 1 then
			b.vy, b.vz = ta, tb
		elseif p == 4 then
			b.vx, b.vy = ta, tb
		else
			b.vx, b.vz = ta, tb
		end
		if p ~= 4 and s >= bc.bounce_stop_speed then
			b.vz = b.vz + (bc.net_lift or 0) * s
		end
		b.rebound = 1
		local ev = contact_event(state, b, "net", s, bc.contact_event_speed)
		if ev then
			ev.goal = gi
		end
	end
	-- the net takes hold of it where it is now (soft_net); a net still
	-- swinging back from where this ball carried it has hold of it as it is
	b.net_grip = (b.net_goal == gi and b.net_panel == p) and 2 or 0
	b.net_goal, b.net_panel = gi, p
	b.net_held, b.net_back = 1, 0
	b.net_peak, b.net_vel = 0, 0
end

local function soft_net(state, b, bc, geom, r, g, gi, h)
	local give = bc.net_give or 0
	if not (give > 0) then
		net_release(b, 0)
		return false
	end
	local gs = g.side
	local py, top = geom.net_y, geom.top
	local d = gs * b.x
	local zc = b.z + r
	local panel = 0
	if b.net_held ~= 0 and b.net_goal == gi then
		panel = b.net_panel
		-- in one panel's pocket it can still strike another (riding up the
		-- back net into the roof): the harder hit takes the dent. Harder =
		-- it would push that panel further than this one is pushed now
		local now, out = net_pen(b, r, g, geom, panel)
		local per = give / (bc.net_give_speed or 30)
		local best, best_s = 0, 0
		for p = 1, 4 do
			if p ~= panel then
				local pj, sj = net_pen(b, r, g, geom, p)
				if pj > 0 and sj >= bc.bounce_stop_speed and sj > out and sj * per > now and sj > best_s then
					best, best_s = p, sj
				end
			end
		end
		if best ~= 0 then
			-- (the panel it was in still has it too: that dent is the second one now)
			if panel ~= 4 then
				b.net_p2, b.net_g2, b.net_d2, b.net_v2, b.net_k2 = panel, gi, b.net_depth, b.net_vel, 1
			end
			panel = best
			net_meet(state, b, bc, gi, panel, best_s)
		end
	else
		-- a ball inside the goal that has reached a panel: the one it is
		-- furthest into
		if not (d > g.plane and d < g.back and b.y > -py and b.y < py and zc < top) then
			return false
		end
		local pen = 0
		for p = 1, 4 do
			local pj = net_pen(b, r, g, geom, p)
			if pj > pen then
				pen, panel = pj, p
			end
		end
		if panel == 0 then
			return false
		end
		local _, s = net_pen(b, r, g, geom, panel)
		net_meet(state, b, bc, gi, panel, s)
	end

	-- how far the far side of the ball is out past the panel, and its pace
	-- outward
	local pen, vn = net_pen(b, r, g, geom, panel)
	if b.net_back ~= 0 and panel ~= 4 then
		-- once a back or side net has stopped it, the net carries it: how far into the
		-- net it is, and how fast that is changing, are the net's own from
		-- then on (net_depth, net_vel), whatever the grass does to a slow
		-- ball (a ball at rest on it would never be eased back otherwise)
		pen, vn = b.net_depth, b.net_vel
	end
	local cap = bc.net_give_max or give
	if cap < give then
		cap = give
	end
	local let_go = false
	local moved = false -- the net has put the ball somewhere other than where it flew to
	local dent_vel = vn -- the pace the dent keeps when the ball is let go
	if pen <= 0 then
		-- back where the panel hangs (or it has left the net by itself)
		pen = 0
		let_go = true
		if b.net_back ~= 0 and panel ~= 4 then
			-- the net lets go: the ball keeps only a little of the pace the
			-- net was bringing it back at, the net swings on by itself
			local keep = bc.net_release_keep or 0
			if keep < 0 then
				keep = 0
			elseif keep > 1 then
				keep = 1
			end
			vn = vn * keep
		end
	else
		if b.net_back == 0 then
			if vn > 0 then
				local w = (bc.net_give_speed or 30) / give
				vn = vn - w * w * pen * h
			end
			if not (vn > 0) then
				vn = 0
				b.net_back = 1
			end
		end
		if pen > cap then
			pen = cap
			moved = true
			if vn > 0 then
				vn = 0
			end
			b.net_back = 1
		end
		if b.net_back ~= 0 then
			-- the net brings it back, the ball cradled in it: a damped
			-- spring to where the panel hangs (net_return, net_wobble). The
			-- roof only ever pushes down: a ball falling out of it is let fall.
			-- THE BALL LIES IN THE NET ON ITS WAY DOWN (the owner, 10 Dec
			-- 2026: it "just drops dead as it hits the net rather than
			-- rolling into it and slowing down / bulging out the net
			-- material the whole time until coming to a rest"): a back or
			-- side net is slack, so while the ball is off the grass the net
			-- brings it back only as far as net_sag (never deeper than this
			-- strike pushed it), and it slides down the net in that pocket;
			-- over the last net_sag_height of its fall the pocket closes, so
			-- it comes to the grass where the panel hangs and is let go there
			local sag = 0
			if panel ~= 4 then
				sag = bc.net_sag or 0
				if sag > b.net_peak then
					sag = b.net_peak
				end
				local over = bc.net_sag_height or 0
				if over > 0 and b.z < over then
					sag = sag * (b.z > 0 and b.z or 0) / over
				end
			end
			local w = bc.net_return or 0
			local z = 1 - (bc.net_wobble or 0)
			if z < 0.05 then
				z = 0.05
			end
			local a = -w * w * (pen - sag) - 2 * z * w * vn
			if panel ~= 4 or a < 0 then
				vn = vn + a * h
			end
			if panel ~= 4 then
				pen = pen + vn * h
				moved = true
				if pen < 0 then
					pen = 0
				end
			end
			dent_vel = vn
			local slow = vn < 0 and -vn or vn
			if sag < 0.005 and pen < 0.005 and slow < 0.05 then
				pen = 0
				moved = true
				let_go = true
			end
		end
	end
	-- THE NET HAS HOLD OF IT ALONG ITSELF TOO (the owner, 10 Dec 2026: "in
	-- a real net it would take into account the angle of the ball as it
	-- arrives and move accordingly across the net, right now it is still
	-- just a vertical drop no matter the angle of the shot"). Where it meets
	-- the net, the net takes hold of it (net_ga, net_gb: where that piece of
	-- net hangs). A ball going on ACROSS the net carries that piece with it,
	-- and the further it is carried the harder the net pulls it back
	-- (net_pull): it runs on across, slowing, and swings back. All the while
	-- it rolls on through the net (net_slip): the piece that has hold of it
	-- creeps after it, so it does not come all the way back. DOWN the net it
	-- only rubs (net_drag, a share of that pace each second: it slides down
	-- slower than it would fall); UP it, net_drag_up times as hard: it has the
	-- net to lift, so a bounce in the pocket is a small one, and a rising shot
	-- is held where it went in (at 3 times, a steep one climbed 0.65 m up the
	-- back net before it fell; the owner, 12 Dec 2026, wanted the net to hold
	-- it). In the roof it is held both ways across.
	if not let_go then
		local a, c, va, vc
		if panel == 1 then
			a, c, va, vc = b.y, b.z + r, b.vy, b.vz
		elseif panel == 4 then
			a, c, va, vc = gs * b.x - g.plane, b.y, gs * b.vx, b.vy
		else
			a, c, va, vc = gs * b.x - g.plane, b.z + r, gs * b.vx, b.vz
		end
		if b.net_grip == 0 then
			b.net_grip, b.net_ga, b.net_gb = 1, a, c
		elseif b.net_grip == 2 then
			b.net_grip, b.net_ga, b.net_gb = 1, a - b.net_ua, c - b.net_ub
		end
		if h > 0 then
			local pull = bc.net_pull or 0
			local slip = (bc.net_slip or 0) * h
			if slip > 1 then
				slip = 1
			end
			-- (IT IS STOPPED, NOT SENT BACK: net_recoil. The net pulls with all it has
			-- only while the ball is still carrying it further; once the ball has
			-- stopped along it, with this share of that, so it eases back a little
			-- and does not swing back as off a wall)
			local recoil = bc.net_recoil or 1
			local ua = a - b.net_ga
			va = va - pull * pull * ua * h * ((va * ua > 0) and 1 or recoil)
			b.net_ga = b.net_ga + slip * ua
			if panel == 4 then
				local uc = c - b.net_gb
				vc = vc - pull * pull * uc * h * ((vc * uc > 0) and 1 or recoil)
				b.net_gb = b.net_gb + slip * uc
			else
				local keep = 1 - (bc.net_drag or 0) * h * (vc > 0 and (bc.net_drag_up or 3) or 1)
				if keep < 0 then
					keep = 0
				end
				vc = vc * keep
			end
			if panel == 1 then
				b.vy, b.vz = va, vc
			elseif panel == 4 then
				b.vx, b.vy = gs * va, vc
			else
				b.vx, b.vz = gs * va, vc
			end
		end
	end
	-- the ball where that leaves it, kept between the panels next door
	local lo_d, hi_d = g.plane + r, g.back - r
	local hi_y = py - r
	local hi_z = top - 2 * r
	local second = 0 -- the panel next door it is pushed into as well (set below)
	if panel == 1 then
		if moved then
			b.x = gs * (g.back - r + pen)
		end
		b.vx = gs * vn
	elseif panel == 2 then
		if moved then
			b.y = -(py - r + pen)
		end
		b.vy = -vn
	elseif panel == 3 then
		if moved then
			b.y = py - r + pen
		end
		b.vy = vn
	else
		if moved then
			b.z = top - 2 * r + pen
		end
		b.vz = vn
	end
	-- THE NET NEXT DOOR GIVES TOO (the owner, 10 Dec 2026: "the side net needs to bulge
	-- too if hit at an angle that would make the net bulge to the side"). A ball in one
	-- panel's pocket that runs into the back net or a side net as well is not stopped
	-- dead at it: that net is pushed out and stops it as the first did (net_give,
	-- net_give_speed), and brings it back as gently (net_return, net_wobble). It is the
	-- net's SECOND dent (net_p2 the panel, net_a2 and net_c2 where on it, net_d2 how
	-- deep), and when the ball has left it, it settles by itself (settle_second).
	do
		local most = 0
		for p = 1, 3 do
			if p ~= panel then
				local pj = net_pen(b, r, g, geom, p)
				if pj > most then
					most, second = pj, p
				end
			end
		end
	end
	if second ~= 0 then
		local pen2, v2 = net_pen(b, r, g, geom, second)
		if b.net_p2 ~= second or b.net_g2 ~= gi then
			b.net_p2, b.net_g2, b.net_k2 = second, gi, 0
		elseif b.net_k2 ~= 0 then
			-- (once that net has stopped it, that net carries it too: see the first)
			pen2, v2 = b.net_d2, b.net_v2
		end
		local put = false -- the net has put the ball somewhere along that way
		if b.net_k2 == 0 and v2 > 0 then
			local w = (bc.net_give_speed or 30) / give
			v2 = v2 - w * w * pen2 * h
			if not (v2 > 0) then
				v2 = 0
				b.net_k2 = 1
			end
		else
			b.net_k2 = 1
			local w = bc.net_return or 0
			local z = 1 - (bc.net_wobble or 0)
			if z < 0.05 then
				z = 0.05
			end
			v2 = v2 + (-w * w * pen2 - 2 * z * w * v2) * h
			pen2 = pen2 + v2 * h
			if pen2 < 0 then
				pen2 = 0
			end
			put = true
		end
		if pen2 > cap then
			pen2 = cap
			put = true
			if v2 > 0 then
				v2 = 0
			end
			b.net_k2 = 1
		end
		if second == 1 then
			if put then
				b.x = gs * (g.back - r + pen2)
			end
			b.vx = gs * v2
			b.net_a2, b.net_c2 = b.y, b.z + r
		else
			if put then
				b.y = (second == 2) and -(py - r + pen2) or (py - r + pen2)
			end
			b.vy = (second == 2) and -v2 or v2
			b.net_a2, b.net_c2 = gs * b.x - g.plane, b.z + r
		end
		b.net_d2, b.net_v2, b.net_h2 = pen2, v2, 1
		if let_go and pen2 > 0.005 then
			-- the first net has let it go and this one still has it: this is its pocket now
			panel, pen, vn, dent_vel, let_go = second, pen2, v2, v2, false
			b.net_panel, b.net_back, b.net_grip, b.net_peak = panel, 1, 0, pen2
			b.net_p2, b.net_g2, b.net_d2, b.net_v2, b.net_k2, b.net_h2 = 0, 0, 0, 0, 0, 0
			second = -1 -- (and nothing next door is held hard against it this tick)
		end
	end
	if panel ~= 1 then
		local dd = gs * b.x
		if dd > hi_d and second ~= 1 and second ~= -1 then
			b.x = gs * hi_d
			if gs * b.vx > 0 then
				b.vx = 0
			end
		elseif dd < lo_d and b.in_goal == gi then
			b.x = gs * lo_d
			if gs * b.vx < 0 then
				b.vx = 0
			end
		end
	end
	if (panel == 1 or panel == 4) and second ~= 2 and second ~= 3 and second ~= -1 then
		if b.y > hi_y then
			b.y = hi_y
			if b.vy > 0 then
				b.vy = 0
			end
		elseif b.y < -hi_y then
			b.y = -hi_y
			if b.vy < 0 then
				b.vy = 0
			end
		end
	end
	if panel ~= 4 and b.z > hi_z then
		b.z = hi_z
		if b.vz > 0 then
			b.vz = 0
		end
	end
	-- the dent is the ball
	if panel == 1 then
		b.net_a, b.net_b = b.y, b.z + r
	elseif panel == 4 then
		b.net_a, b.net_b = gs * b.x - g.plane, b.y
	else
		b.net_a, b.net_b = gs * b.x - g.plane, b.z + r
	end
	-- and how far it has carried the net along itself (for whoever draws
	-- it: the piece of net that hangs at net_a - net_ua is at the ball)
	if b.net_grip == 1 then
		if panel ~= 4 then
			b.net_gb = b.net_b
		end
		b.net_ua, b.net_ub = b.net_a - b.net_ga, b.net_b - b.net_gb
		b.net_uva, b.net_uvb = 0, 0
	elseif b.net_grip == 0 then
		b.net_ua, b.net_ub, b.net_uva, b.net_uvb = 0, 0, 0, 0
	end
	b.net_depth = pen
	if panel ~= 4 then
		b.net_vel = vn -- (while the net carries it: see above)
	end
	if pen > b.net_peak then
		b.net_peak = pen
	end
	if let_go then
		net_release(b, dent_vel)
		return false
	end
	return true
end

-- The dent the ball has left in a net settles: a spring back to where the
-- panel hangs, swinging a little past it and back (net_wobble_hz,
-- net_wobble). Once a tick.
-- The net's second dent (soft_net: the panel next door to the ball's pocket), once the
-- ball is not pushing it: it swings back to where that panel hangs, as the first does
local function settle_second(b, bc, dt)
	if b.net_p2 == 0 then
		return
	end
	if b.net_h2 ~= 0 then
		b.net_h2 = 0 -- (the ball pushed it this tick)
		return
	end
	local w = 6.283185307179586 * (bc.net_wobble_hz or 0)
	local z = 1 - (bc.net_wobble or 0)
	if z < 0.05 then
		z = 0.05
	end
	local v = b.net_v2 + (-w * w * b.net_d2 - 2 * z * w * b.net_v2) * dt
	local p = b.net_d2 + v * dt
	if not (w > 0) or (p * p < 0.002 * 0.002 and v * v < 0.02 * 0.02) then
		b.net_p2, b.net_g2, b.net_d2, b.net_v2, b.net_k2 = 0, 0, 0, 0, 0
	else
		b.net_d2, b.net_v2 = p, v
	end
end

local function settle_net(b, bc, dt)
	if b.net_goal == 0 or b.net_held ~= 0 then
		return
	end
	local w = 6.283185307179586 * (bc.net_wobble_hz or 0)
	local z = 1 - (bc.net_wobble or 0)
	if z < 0.05 then
		z = 0.05
	end
	if not (w > 0) then
		b.net_goal, b.net_panel, b.net_depth, b.net_vel = 0, 0, 0, 0
		b.net_ua, b.net_ub, b.net_uva, b.net_uvb = 0, 0, 0, 0
		return
	end
	local v = b.net_vel + (-w * w * b.net_depth - 2 * z * w * b.net_vel) * dt
	local p = b.net_depth + v * dt
	-- (and where it was carried along itself, the same way)
	local va = b.net_uva + (-w * w * b.net_ua - 2 * z * w * b.net_uva) * dt
	local vb = b.net_uvb + (-w * w * b.net_ub - 2 * z * w * b.net_uvb) * dt
	local ua, ub = b.net_ua + va * dt, b.net_ub + vb * dt
	local ap = p * p + ua * ua + ub * ub
	local av = v * v + va * va + vb * vb
	if ap < 0.002 * 0.002 and av < 0.02 * 0.02 then
		b.net_goal, b.net_panel, b.net_depth, b.net_vel = 0, 0, 0, 0
		b.net_ua, b.net_ub, b.net_uva, b.net_uvb = 0, 0, 0, 0
	else
		b.net_depth, b.net_vel = p, v
		b.net_ua, b.net_ub, b.net_uva, b.net_uvb = ua, ub, va, vb
	end
end

-- Contacts with the frame and net of goal g (index gi): the ball is pushed
-- out of whatever it overlaps, on the side its centre is on, and its
-- velocity reflected. The frame is one round tube: two posts, the bar and
-- the bend at each top corner (pitch.frame_point gives the nearest point of
-- its middle line). The net is as wide as the frame (geom.net_y).
local function frame_contacts(state, b, bc, geom, r, g, gi, h)
	local pocket = soft_net(state, b, bc, geom, r, g, gi, h)
	local py = geom.net_y
	local top = geom.top
	local pr = geom.post_radius
	local line_x, back_x = g.line_x, g.back_x
	local x_lo, x_hi = line_x, back_x
	if x_lo > x_hi then
		x_lo, x_hi = x_hi, x_lo
	end
	local pe, pf = bc.post_restitution, bc.post_friction
	local ne, nf = bc.net_restitution, bc.net_friction
	local nl = bc.net_lift or 0
	local stop = bc.bounce_stop_speed
	local min_speed = bc.contact_event_speed
	local R = r + pr

	for _ = 1, 3 do
		local hit = false
		local s, ev

		-- the frame: its nearest point, on a post, the bar or a bend
		local qy, qz, part = pitch.frame_point(geom, g, b.y, b.z + r)
		-- In off the bar (plan 37): a ball that meets the tube from below,
		-- going toward the goal, and that a mirror bounce would send down
		-- and into it, is driven into the grass bar_in_land beyond the
		-- line, the way it was heading, at bar_in_pace times the speed it
		-- arrived with. The ordinary bounce then throws it up into the net.
		local pace = bc.bar_in_pace or 0
		local sp_in, vx0, vy0 = 0, b.vx, b.vy
		if pace > 0 and b.in_goal == 0 and g.side * vx0 > 0 then
			local dx, dy, dz = b.x - line_x, b.y - qy, (b.z + r) - qz
			local d2 = dx * dx + dy * dy + dz * dz
			if dz < 0 and d2 < R * R and d2 > 1e-18 then
				local d = sqrt(d2)
				local nx, nz = dx / d, dz / d
				local vn = vx0 * nx + vy0 * (dy / d) + b.vz * nz
				if -vn >= stop and g.side * (vx0 - 2 * vn * nx) > 0 and b.vz - 2 * vn * nz < 0 then
					sp_in = sqrt(vx0 * vx0 + vy0 * vy0 + b.vz * b.vz)
				end
			end
		end
		if sp_in > 0 then
			s = resolve(b, r, line_x, qy, qz, R, 1, 0, stop)
			local hs = sqrt(vx0 * vx0 + vy0 * vy0)
			local fwd = g.side * vx0 / hs -- share of its heading that is toward the goal
			if fwd < 0.2 then
				fwd = 0.2
			end
			local run = g.plane + (bc.bar_in_land or 0) - g.side * b.x -- along the pitch, to where it lands
			if run < 0.05 then
				run = 0.05
			end
			run = run / fwd -- along its heading
			local drop = b.z
			local out = pace * sp_in
			if out > bc.max_speed then
				out = bc.max_speed -- the hard safety clamp holds here too
			end
			local k = out / sqrt(run * run + drop * drop)
			b.vx, b.vy, b.vz = k * run * vx0 / hs, k * run * vy0 / hs, -k * drop
		else
			s = resolve(b, r, line_x, qy, qz, R, pe, pf, stop)
		end
		if s >= 0 then
			hit = true
			if s > 0 then
				b.rebound = 1
			end
			ev = contact_event(state, b, "post", s, min_speed)
			if ev then
				ev.goal, ev.part = gi, part
			end
		end
		-- net: two side panels, roof, back panel (thin, two-sided). From
		-- inside the goal the net is soft (soft_net): these are what a ball
		-- OUTSIDE it meets, and are left out while the ball is in the pocket
		for side = -1, 1, 2 do
			s = pocket and -1 or resolve(b, r, clamp(b.x, x_lo, x_hi), side * py, clamp(b.z + r, 0, top), r, ne, nf, stop)
			if s >= 0 then
				hit = true
				if s > 0 then
					b.rebound = 1
				end
				if s >= stop then
					b.vz = b.vz + nl * s -- it rides up the net (plan 38)
				end
				ev = contact_event(state, b, "net", s, min_speed)
				if ev then
					ev.goal = gi
				end
			end
		end
		s = pocket and -1 or resolve(b, r, clamp(b.x, x_lo, x_hi), clamp(b.y, -py, py), top, r, ne, nf, stop)
		if s >= 0 then
			hit = true
			if s > 0 then
				b.rebound = 1
			end
			ev = contact_event(state, b, "net", s, min_speed)
			if ev then
				ev.goal = gi
			end
		end
		s = pocket and -1 or resolve(b, r, back_x, clamp(b.y, -py, py), clamp(b.z + r, 0, top), r, ne, nf, stop)
		if s >= 0 then
			hit = true
			if s > 0 then
				b.rebound = 1
			end
			if s >= stop then
				b.vz = b.vz + nl * s -- it rides up the net (plan 38)
			end
			ev = contact_event(state, b, "net", s, min_speed)
			if ev then
				ev.goal = gi
			end
		end
		-- the two poles behind the goal (plan 36): upright, round, and hit
		-- like woodwork
		if g.pole_h > 0 then
			local pz = clamp(b.z + r, 0, g.pole_h)
			for side = -1, 1, 2 do
				s = resolve(b, r, g.pole_x, side * geom.pole_y, pz, r + geom.pole_radius, pe, pf, stop)
				if s >= 0 then
					hit = true
					if s > 0 then
						b.rebound = 1
					end
					ev = contact_event(state, b, "pole", s, min_speed)
					if ev then
						ev.goal = gi
					end
				end
			end
		end
		-- after a goal the mouth is closed: the ball stays in the net
		if b.in_goal == gi then
			local d = g.side * b.x
			local lim = g.plane + r
			if d < lim then
				b.x = g.side * lim
				local vd = g.side * b.vx
				if vd < 0 then
					b.vx = -g.side * vd * ne
					b.vy = b.vy * (1 - nf)
					b.vz = b.vz * (1 - nf)
				end
				hit = true
			end
		end
		if not hit then
			break
		end
	end
end

-- Posts, bar and net of goal g (index gi), then the goal test.
local function collide_goal(state, b, bc, geom, r, g, gi, h)
	frame_contacts(state, b, bc, geom, r, g, gi, h)

	-- Goal: the whole ball beyond the outer edge of the line, between the
	-- posts and under the bar. The net panels make this region reachable only
	-- through the mouth, so being in it is proof of a goal.
	if b.in_goal == 0 then
		local py = geom.net_y
		local d = g.side * b.x
		if d - r > g.plane and (d < g.back or (b.net_held ~= 0 and b.net_goal == gi)) and b.y > -py and b.y < py and b.z + r < geom.top then
			b.in_goal = gi
			local e = events.emit(state, "goal")
			e.goal = gi
			e.x, e.y, e.z = b.x, b.y, b.z
			e.speed = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
		end
	end
end

----------------------------------------------------------------------------
-- Lift
----------------------------------------------------------------------------

--- The share of its lift a flying ball keeps over one tick (ball.lift_decay).
function M.lift_keep(bc, dt)
	local keep = 1 - bc.lift_decay * dt
	if not (keep >= 0) then
		keep = 0
	elseif keep > 1 then
		keep = 1
	end
	return keep
end

----------------------------------------------------------------------------
-- Step
----------------------------------------------------------------------------

--- Advance the ball one tick. Returns true, or false if the ball held a
-- non-finite number and had to be zeroed (the caller should then respawn it).
function M.step(state)
	local b = state.ball
	local bc = state.cfg.ball
	local geom = state.geom
	local dt = state.dt
	local r = bc.radius
	local ok = true

	-- 0. Sanity: nothing non-finite may survive a step.
	if not M.valid(b) then
		ok = false
		if not (finite(b.x) and finite(b.y) and finite(b.z)) then
			b.x, b.y, b.z = 0, 0, 0
		end
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
		M.end_flight(b)
	end
	settle_net(b, bc, dt)
	settle_second(b, bc, dt)
	if b.held_by ~= 0 then
		net_release(b, 0)
		M.end_bend(b)
		return ok -- in a keeper's hands: the holder moves it
	end
	-- a flight plan lasts only while the ball flies on untouched
	if b.fly_n > 0 and (b.rebound ~= 0 or b.in_goal ~= 0 or b.owner ~= 0) then
		M.end_flight(b)
	end
	if b.bend ~= nil and (b.rebound ~= 0 or b.in_goal ~= 0 or b.owner ~= 0) then
		M.end_bend(b)
	end
	local sp2 = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz
	local max_speed = bc.max_speed
	if sp2 > max_speed * max_speed then
		local k = max_speed / sqrt(sp2)
		b.vx, b.vy, b.vz = b.vx * k, b.vy * k, b.vz * k
	end
	local max_spin = bc.max_spin
	if b.spin > max_spin then
		b.spin = max_spin
	elseif b.spin < -max_spin then
		b.spin = -max_spin
	end

	-- 1. A ball at (or below) grass level moving down bounces straight away.
	if b.z < 0 then
		b.z = 0
	end
	if b.z == 0 and b.vz < 0 then
		ground_bounce(state, b, bc)
	end

	-- 2. Acceleration for this tick.
	local ax, ay, az = 0, 0, 0
	local vx, vy, vz = b.vx, b.vy, b.vz
	local curl = bc.curl_strength * b.spin
	local bend = 0
	if b.bend ~= nil then
		-- THE BEND: this tick's share of it, as a turn of the ball's line
		local x = (b.bend_i + 0.5) / b.bend_n
		bend = b.bend * ((1 - b.bend_late) + 2 * b.bend_late * x) / (b.bend_n * dt)
		b.bend_i = b.bend_i + 1
		if b.bend_i >= b.bend_n then
			M.end_bend(b) -- all of it done
		end
	end
	local decay
	local lift = b.lift
	if not (lift > 0) then
		lift = 0
	end
	local plan = b.fly_n > 0
	if b.z == 0 and vz == 0 and not plan and not (lift > bc.gravity) then
		-- rolling
		b.lift = 0
		decay = bc.spin_decay_ground
		local sh = sqrt(vx * vx + vy * vy)
		if sh <= bc.rest_speed or not (sh > 0) then
			b.vx, b.vy, b.spin = 0, 0, 0 -- dead stop: nothing left to change
		else
			local decel = bc.roll_decel + bc.roll_drag * sh
			if decel < 0 then
				decel = 0
			end
			if decel * dt >= sh then
				-- stops inside this tick: cover the stopping distance, then rest
				local ts = sh / decel
				b.x = b.x + vx * ts * 0.5
				b.y = b.y + vy * ts * 0.5
				b.vx, b.vy, b.spin = 0, 0, 0
			else
				local c = curl * bc.curl_ground_factor + bend
				ax = -decel * vx / sh - c * vy
				ay = -decel * vy / sh + c * vx
			end
		end
	else
		-- flying
		decay = bc.spin_decay
		local k = bc.air_drag * sqrt(vx * vx + vy * vy + vz * vz)
		if k < 0 then
			k = 0
		end
		local drag = k / (1 + k * dt) -- 1/s, cannot reverse the velocity
		ax = -drag * vx - (curl + bend) * vy
		ay = -drag * vy + (curl + bend) * vx
		if plan then
			-- its height follows the plan: upward speed and acceleration for
			-- this tick (see the header). The climb's speed is
			-- (h / T) * (2j(1 - x) + 6(1 - j)x(1 - x)) at the share x of
			-- the climb done, so its acceleration falls in a straight line;
			-- the value at the middle of the tick lands the speed exactly
			-- on the plan at the end of it.
			local i = b.fly_n - 1
			local up, hang = b.fly_up, b.fly_hang
			if i < up then
				local T = up * dt
				local j = b.fly_jump
				local x0 = i / up
				local xm = (i + 0.5) / up
				local rate = b.fly_h / T
				vz = rate * (2 * j * (1 - x0) + 6 * (1 - j) * x0 * (1 - x0))
				az = rate / T * (6 * (1 - j) * (1 - 2 * xm) - 2 * j)
				b.fly_n = b.fly_n + 1
			elseif i < up + hang then
				-- level
				vz, az = 0, 0
				b.fly_n = b.fly_n + 1
			elseif i < up + hang + (b.fly_drop or 0) then
				-- THE DIP: down, the speed growing evenly
				local T = b.fly_drop * dt
				az = -2 * b.fly_dn / (T * T)
				vz = az * (i - up - hang) * dt
				b.fly_n = b.fly_n + 1
			else
				-- the plan is over: gravity has it
				M.end_flight(b)
				az = -bc.gravity - drag * vz
			end
			b.vz = vz
			b.lift = 0
		else
			az = lift - bc.gravity - drag * vz
			b.lift = lift * M.lift_keep(bc, dt)
		end
	end
	local spin_keep = 1 - decay * dt
	if spin_keep < 0 then
		spin_keep = 0
	elseif spin_keep > 1 then
		spin_keep = 1
	end
	b.spin = b.spin * spin_keep

	-- 3. How far can it travel this tick, and is a goal frame within range?
	local reach = (sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz) + sqrt(ax * ax + ay * ay + az * az) * dt) * dt
	local gi = pitch.goal_index(b.x)
	local g = geom.goals[gi]
	local wall_end = g.kind ~= pitch.NET
	local pieces = 1
	local near = false
	do
		local d = g.side * b.x
		local pad = reach + r + geom.post_radius
		local ay_abs = b.y
		if ay_abs < 0 then
			ay_abs = -ay_abs
		end
		local close
		if wall_end then
			-- in front of the wall or railing (or just over a railing's top
			-- rail), within reach of it, not above it
			local behind = 0
			if g.kind == pitch.RAIL then
				behind = pad
			end
			close = d + pad >= geom.half_length and d < geom.half_length + behind and b.z - pad <= pitch.end_height(geom, g)
		else
			-- the box that holds the goal and, when it has them, its poles
			-- (and the pocket the ball can push the net out into, plan 40)
			local give = bc.net_give or 0
			if give > 0 then
				give = bc.net_give_max or give
			else
				give = 0
			end
			local back, wide, high = g.back + give, geom.net_y + give, geom.top + give
			if g.pole_h > 0 then
				if g.pole_d + geom.pole_radius > back then
					back = g.pole_d + geom.pole_radius
				end
				wide = geom.pole_y + geom.pole_radius
				if g.pole_h > high then
					high = g.pole_h
				end
			end
			close = d + pad >= geom.half_length and d - pad <= back and ay_abs - pad <= wide and b.z - pad <= high
		end
		if close then
			near = true
			-- never longer than half a radius, or a thin panel could be skipped
			local step_len = bc.sweep_step
			if not (step_len <= 0.5 * r) then
				step_len = 0.5 * r
			end
			if not (step_len >= 0.005) then
				step_len = 0.005
			end
			pieces = ceil(reach / step_len)
			if pieces < 1 then
				pieces = 1
			elseif pieces > MAX_PIECES then
				pieces = MAX_PIECES
			end
		end
	end

	-- 4. Move in pieces, testing contacts after each. The frame is tested
	-- once BEFORE the first piece as well: the no-tunnelling rule above only
	-- holds for a ball that starts each piece clear of the netting, and a
	-- keeper's contact may have left it pressed into a panel or a post and
	-- sent it on toward the goal (keeper.lua moves the ball to where it rests
	-- against his body). Such a ball is pushed back out on the side its
	-- centre is on and comes off the net or the woodwork, instead of taking
	-- its first piece through it.
	-- At a wall end the pieces make the point where the ball meets the wall
	-- (and so the goal call) exact to a fraction of a piece.
	local wc = state.cfg.walls
	local ec = state.cfg.ends
	local walled = wc.active > 0
	local min_speed = bc.contact_event_speed
	local h = dt / pieces
	if near then
		if wall_end then
			local k = collide_end(state, b, bc, ec, geom, r, g, gi, b.x, b.y, b.z, min_speed)
			if k then
				ax, ay, az = ax * k, ay * k, (az + bc.gravity) * k - bc.gravity
			end
		else
			frame_contacts(state, b, bc, geom, r, g, gi, 0)
		end
	end
	for _ = 1, pieces do
		local x0, y0, z0 = b.x, b.y, b.z
		advance(state, b, bc, ax, ay, az, h)
		if near then
			if wall_end then
				local k = collide_end(state, b, bc, ec, geom, r, g, gi, x0, y0, z0, min_speed)
				if k then
					-- a goal drops dead: the drag and curl worked out for this
					-- tick before it struck must not move it on (only gravity
					-- and goal_keep of the rest act for the rest of the tick)
					ax, ay, az = ax * k, ay * k, (az + bc.gravity) * k - bc.gravity
				end
			else
				collide_goal(state, b, bc, geom, r, g, gi, h)
			end
		elseif b.net_held ~= 0 then
			net_release(b, 0) -- (it cannot be in a pocket away from the goal)
		end
		if walled then
			collide_walls(state, b, bc, wc, geom, r)
		end
	end
	if b.z < 0 then
		b.z = 0
	end

	if not M.valid(b) then
		ok = false
		b.x, b.y, b.z = 0, 0, 0
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
		M.end_flight(b)
	end
	return ok
end

return M
