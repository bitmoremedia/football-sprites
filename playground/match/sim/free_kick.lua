-- match/sim/free_kick.lua
-- Free kicks in the attacking final third (plan 69), in the team match
-- (match/sim/fixture.lua; a restart of kind "free_kick", match/sim/
-- restart.lua). The owner, 29 Nov 2026: "It uses a custom dial (for more
-- precise aim) and then a power bar for the height of the shot. Stray in to
-- the red and the shot flies over ... there is a 'dip' zone. Which if the
-- player lands on that sends the ball up high over the wall and then dips
-- down under the bar."
--
--   free_kick.award(state, goal, by, on, x, y, pause) -> true when given
--     goal  index of the goal it is taken at; by, on = ids of who fouled (0 =
--     nobody) and who was fouled (he takes it); (x, y) the spot; pause = ticks
--     before it is set up (nil = free_kick.pause_ticks)
--
--   * GIVEN. At the mode's rules of that tick (a goal on it or before stands
--     instead): a "free_kick" event { goal, team, by, on, x, y }; the ball is
--     dead where it is and every pad neutral for the pause.
--   * SET UP. The ball dead on the spot, held by the taker (ball.held_by), who
--     has it at his feet as he has any ball, facing the goal; THE WALL (place_wall); the keeper in
--     the middle of his goal (keeper_shade); everybody else in the box or
--     upfield, out of the way between the ball and the goal. Everybody stands
--     still until it is struck (restart.lua); the keeper is held.
--   * AIM. The dial swings left and right by itself (THE SWING, M.aim_at) until
--     he presses: fk.aim is the y at which the kick's line meets the goal line.
--     THE STICK DOES NOTHING until it is struck (the owner, 29 Nov 2026): not
--     the dial, not the taker. He can be holding his curl already.
--   * BAR. His kick button, pressed, stops the dial there and starts the bar: fk.bar goes 0 to 1 in fill_ticks.
--     Let go and it is struck at once (no run up); at 1 it goes by itself.
--   * THE KICK. The zone of the bar (M.zones):
--       below red_from   his ordinary shot (kick.flight, his shooting
--                        rating's pace), flown to a height from low_top (bar
--                        0) to kick.shot_top (the edge of the red)
--       the DIP zone     the same pace, up to dip_top by dip_rise of the way and then
--                        down (ball.fly_dn, fly_drop) to dip_end at the goal line
--       the rest (red)   the same pace, over the bar: over_low to over_high
--                        above it, the further up the bar the higher
--     It leaves exactly along its line. THE BEND: the stick after the strike
--     (kick.lua, bend) is left or right of that line, and what an ordinary
--     shot's whole curl turns it by (x curl) is spread over its way to goal,
--     late rather than early (curl_late): it sets off along the line and comes
--     away from it as it goes. No
--     roll of any kind. The freekicks rating sets the width of the DIP zone
--     (dip_width_1 .. dip_width_10) and nothing else.
--   * UNSIGHTED (the owner, 29 Nov 2026: "can we ensure that the keeper doesn't
--     'see it' until it's over the wall"). A kick whose line goes over a man in
--     the wall is hidden from the keeper: he stands where he was put (M.holds)
--     until it is sight_past m beyond the wall (- = short of it), or somebody or something has
--     touched it, and only then begins to read it (his reaction starts). One
--     that goes outside the wall he sees from the strike. No roll.
--   * THE WALL stands where it is wall_ticks after the strike, or until the
--     ball is past it. A ball that comes to a man in it below his height is
--     his (dribble.lua: his whole body, no gaps).
--
-- State: state.free_kick, absent when there is none: { stage ("given" | "set"
-- | "taken"), goal, team, by, on, x, y, ticks (in this stage), wait
-- (given: ticks left), up (1 = his button has been up since the set-up), bar
-- (0..1), press (1 = the bar is filling), aim (y on the goal line), swing
-- (ticks it has swung), blind (1 = the keeper cannot see it yet; absent in a
-- snapshot from before it), hold (ticks the wall still stands after
-- the strike), wall_d (m from the spot to the wall), wall (ids), tx, ty
-- (where he stands), fresh }.

local events = require("match.sim.events")
local vec = require("match.sim.vec")
local trig = require("match.sim.trig")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local dribble = require("match.sim.dribble")
local input = require("match.sim.input")
local player = require("match.sim.player")
local rng = require("match.sim.rng")
local attrs = require("match.sim.attrs")
local hide = require("match.sim.hide")

local M = {}

M.GIVEN = "given"
M.SET = "set"
M.TAKEN = "taken"

local sqrt = math.sqrt
local whole = vec.whole

-- (handed over by keeper.lua as it loads, which requires this module)
M.keeper_place = nil

local function length(v)
	if not (v > 0) or v == math.huge then
		return 0
	end
	return v
end

local function abs(v)
	return v < 0 and -v or v
end

local function player_of(state, id)
	local p = state.players[id]
	if type(p) == "table" and p.id == id then
		return p
	end
	return nil
end

--- Is (x, y) where a free kick is given at goal g (a geom.goals entry):
-- within free_kick.zone of its line, on the pitch, outside its area?
-- (M.in_zone: M.zone further down is the bar's, and as both were M.zone that
-- one replaced this; plan 77)
function M.in_zone(state, g, x, y)
	local fc = state.cfg.free_kick
	if fc == nil or state.fixture == nil then
		return false
	end
	local geom = state.geom
	local out = geom.half_length - g.side * x
	if out < 0 or out > fc.zone or abs(y) > geom.half_width then
		return false
	end
	return not (g.side * x >= geom.penalty_area_x and abs(y) <= geom.penalty_area_half_width)
end

--- Is its pause running (every pad neutral)?
function M.paused(state)
	local fk = state.free_kick
	return fk ~= nil and fk.stage == M.GIVEN
end

--- Is the ball dead for a free kick (given or set up)?
function M.dead(state)
	local fk = state.free_kick
	return fk ~= nil and fk.stage ~= M.TAKEN
end

--- Is keeper k held (a free kick set up at his goal, not yet struck, or struck
-- and hidden from him by the wall)?
function M.holds(state, k)
	local fk = state.free_kick
	return fk ~= nil and fk.goal == k.k_goal and (fk.stage == M.SET or (fk.stage == M.TAKEN and fk.blind == 1))
end

--- Forget any free kick.
function M.clear(state)
	state.free_kick = nil
end

--- See the header.
function M.award(state, goal, by, on, x, y, pause)
	local fc = state.cfg.free_kick
	local fx = state.fixture
	if fc == nil or fx == nil or state.penalty ~= nil or (goal ~= 1 and goal ~= 2) then
		return false
	end
	if state.free_kick ~= nil and state.free_kick.stage ~= M.TAKEN then
		return false
	end
	local p = player_of(state, on)
	if p == nil or p.role ~= "outfield" or p.out or state.teams[p.team].attacks ~= goal then
		return false
	end
	local b = state.ball
	if b.in_goal ~= 0 or b.held_by ~= 0 or fx.goal_timer > 0 or fx.restart ~= nil or fx.pause > 0 or fx.out_wait > 0 or fx.goal_kick ~= 0
		or (fx.phase ~= "first_half" and fx.phase ~= "second_half") then
		return false
	end
	state.free_kick = {
		stage = M.GIVEN,
		goal = goal,
		team = p.team,
		by = by,
		on = on,
		x = x,
		y = y,
		ticks = 0,
		wait = whole(pause or fc.pause_ticks, 1),
		up = 0,
		bar = 0,
		press = 0,
		aim = 0,
		swing = 0,
		blind = 0,
		hold = 0,
		wall_d = 0,
		wall = {},
		tx = x,
		ty = y,
		fresh = 1,
	}
	return true
end

----------------------------------------------------------------------------
-- The set-up
----------------------------------------------------------------------------

-- Places in the box and upfield: { m out from the goal line, m across (+ =
-- the side of the pitch away from the ball) }.
local DEFEND = { { 7, 4 }, { 10, 8 }, { 9, -7 }, { 12, 14 }, { 15, 6 }, { 16, -13 }, { 21, 15 }, { 26, -7 }, { 25, 8 }, { 30, 0 } }
local ATTACK = { { 9, 5 }, { 12, 10 }, { 11, -9 }, { 14, 16 }, { 18, 8 }, { 19, -15 }, { 27, 12 }, { 42, 12 }, { 44, -12 }, { 34, 2 } }

local function face(p, d)
	if d >= 1 and d <= 8 then
		p.dir = d
		p.fx, p.fy = trig.dir_vec(d)
	end
end

local function stand(state, p, x, y)
	p.x, p.y = x, y
	p.vx, p.vy, p.speed = 0, 0, 0
	player.init(p)
	local b = state.ball
	face(p, trig.snap8(b.x - x, b.y - y, 0))
end

-- The nearest man of `men` (ids; taken[id] = already stood) to (x, y), or nil.
local function nearest(state, men, taken, x, y)
	local best, bd = nil, 0
	for i = 1, #men do
		local p = state.players[men[i]]
		if not p.out and not taken[p.id] then
			local dx, dy = p.x - x, p.y - y
			local d2 = dx * dx + dy * dy
			if best == nil or d2 < bd then
				best, bd = p, d2
			end
		end
	end
	return best
end

-- (out, y): m out from the goal line and across; moved out of the way
-- between the ball (bo out, by) and the goal mouth if it is in it.
-- (each a little further from it than the last, so they are not all in a row).
local function out_of_lane(state, bo, by, out, y, i)
	if out >= bo or bo <= 0 then
		return out, y
	end
	local half = state.geom.goal_half_width
	local t = (bo - out) / bo
	local lo = by + (-half - by) * t - state.cfg.free_kick.lane
	local hi = by + (half - by) * t + state.cfg.free_kick.lane
	if y > lo and y < hi then
		local more = (i % 3) * 1.7
		if y - lo < hi - y then
			y = lo - more
		else
			y = hi + more
		end
	end
	return out, y
end

-- THE WALL: how many men, and where its middle is.
local function wall_size(fc, dist, ay)
	local n = 4
	if dist > fc.wall_far then
		n = 2
	elseif dist > fc.wall_near then
		n = 3
	end
	if ay > fc.wall_wide and n > 2 then
		n = n - 1
	end
	return n
end

local function set_up(state, fk)
	local cfg = state.cfg
	local fc = cfg.free_kick
	local geom = state.geom
	local g = geom.goals[fk.goal]
	local s = g.side
	local b = state.ball
	local players = state.players
	local pads = state.pads
	local inset = cfg.ball.radius
	fk.x = s * vec.clamp(s * fk.x, -geom.half_length, geom.half_length - fc.min_out)
	fk.y = vec.clamp(fk.y, -(geom.half_width - inset), geom.half_width - inset)
	dribble.release(state, nil)
	ball.place(b, fk.x, fk.y, 0)
	kick.cancel_aftertouch(b)
	b.held_by = fk.on -- dead: nobody can play it until he strikes it
	for i = 1, #players do
		local p = players[i]
		p.floored = 0
		p.run_lock = nil
		if p.role == "outfield" then
			player.end_head(p) -- (plan 68)
			player.end_slide(p) -- (plan 77)
			p.swing_ticks = 0
			p.chip_wait = nil
			if pads[p.slot] ~= nil then
				input.clear(pads[p.slot])
			end
		end
	end
	local bo, by = geom.half_length - s * fk.x, fk.y
	local near = (by < 0) and -1 or 1 -- the side of the pitch the ball is on
	local half = geom.goal_half_width
	local taken = {}
	-- the taker, with the ball at his feet as it is when he has it, facing the goal
	local t = players[fk.on]
	local dx, dy = g.line_x - fk.x, -by
	local dist = sqrt(dx * dx + dy * dy)
	local ux, uy = dx / dist, dy / dist
	face(t, trig.snap8(ux, uy, 0))
	local at_feet = length(cfg.dribble.carry_distance)
	fk.tx, fk.ty = fk.x - t.fx * at_feet, fk.y - t.fy * at_feet
	stand(state, t, fk.tx, fk.ty)
	face(t, trig.snap8(ux, uy, 0))
	taken[t.id] = true
	-- the wall, square to the line from the ball to near its side of the goal
	local theirs, mine = hide.squad(state, 3 - fk.team), hide.squad(state, fk.team)
	local wx, wy = dx, near * half * fc.wall_cover - by
	local wl = sqrt(wx * wx + wy * wy)
	wx, wy = wx / wl, wy / wl
	local d = fc.wall_dist
	if d > dist * 0.55 then
		d = dist * 0.55
	end
	fk.wall_d = d
	local n = wall_size(fc, dist, abs(by))
	local gap = 2 * length(cfg.player.body_radius) * fc.wall_gap
	local mx, my = fk.x + wx * d, fk.y + wy * d
	fk.wall = {}
	for i = 1, n do
		local o = (i - (n + 1) * 0.5) * gap
		local x, y = mx - wy * o, my + wx * o
		local p = nearest(state, theirs, taken, x, y)
		if p ~= nil then
			taken[p.id] = true
			stand(state, p, x, y)
			fk.wall[#fk.wall + 1] = p.id
		end
	end
	-- everybody else
	local sets = { { theirs, DEFEND }, { mine, ATTACK } }
	for k = 1, 2 do
		local men, spots = sets[k][1], sets[k][2]
		for i = 1, #spots do
			local out, y = out_of_lane(state, bo, by, spots[i][1], -near * spots[i][2], i)
			local x = s * (geom.half_length - out)
			local ex, ey = x - fk.x, y - fk.y
			local clear = (k == 1) and (d + 0.5) or fc.mate_clear
			local e = sqrt(ex * ex + ey * ey)
			if e < clear then
				-- too near the ball: straight back up the pitch from it
				x = fk.x - s * clear
				y = fk.y + ((ey < 0) and -2 or 2)
			end
			y = vec.clamp(y, -(geom.half_width - 1), geom.half_width - 1)
			local p = nearest(state, men, taken, x, y)
			if p == nil then
				break
			end
			taken[p.id] = true
			stand(state, p, x, y)
		end
	end
	-- the keeper, keeper_shade toward the side the wall leaves open
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and p.k_goal == fk.goal then
			M.keeper_place(state, p, g.line_x - s * length(state.cfg.fixture.keeper_depth), -near * half * fc.keeper_shade)
			face(p, trig.snap8(fk.x - p.x, fk.y - p.y, 0))
		end
	end
	fk.stage = M.SET
	fk.ticks = 0
	fk.up, fk.bar, fk.press, fk.aim, fk.swing, fk.hold = 0, 0, 0, 0, 0, 0
	fk.blind = 0
end

----------------------------------------------------------------------------
-- The bar and the kick
----------------------------------------------------------------------------

--- The bar's zones for taker p: where the red starts, and the DIP zone's two
-- ends (0..1). (The view draws the bar from these.)
function M.zones(cfg, p)
	local fc = cfg.free_kick
	local w = attrs.rated(cfg, p and p.attrs, "freekicks", fc.dip_width_1, fc.dip_width_10)
	local red = vec.clamp(fc.red_from, 0.05, 0.95)
	local lo, hi = fc.dip_at - w * 0.5, fc.dip_at + w * 0.5
	lo = vec.clamp(lo, red, 1)
	hi = vec.clamp(hi, lo, 0.99)
	return red, lo, hi
end

--- The zone bar v is in for taker p: "shot" (below the red), "dip", or "over"
-- (the red). It is the dip only with the whole of the marker in the blue: on
-- either white edge it is the red (the owner, 29 Nov 2026: "it has to be in
-- the blue zone to get the dip").
function M.zone(cfg, p, v)
	local red, lo, hi = M.zones(cfg, p)
	if v < red then
		return "shot"
	end
	local half = length(cfg.free_kick.mark or 0) * 0.5
	if v - half >= lo - 1e-9 and v + half <= hi + 1e-9 then
		return "dip"
	end
	return "over"
end

--- The unit line of the kick as it is aimed, and its length to the goal line.
function M.line(state, fk)
	local g = state.geom.goals[fk.goal]
	local dx, dy = g.line_x - fk.x, fk.aim - fk.y
	local l = sqrt(dx * dx + dy * dy)
	return dx / l, dy / l, l
end

--- Where on the goal line it is aimed this tick: THE SWING, aim_swing m to
-- one side of the middle of the goal, back, and as far to the other, all of it
-- in aim_swing_ticks, at one steady pace (0 of either: it stays in the middle).
function M.aim_at(state, fk)
	local fc = state.cfg.free_kick
	local n = whole(fc.aim_swing_ticks, 0)
	local w = length(fc.aim_swing)
	local a = 0
	if n >= 4 and w > 0 then
		local t = (fk.swing / n) % 1 -- 0 the middle, 1/4 one end, 3/4 the other
		local k = (t < 0.25 and 4 * t) or (t < 0.75 and 2 - 4 * t) or 4 * t - 4
		a = w * k
	end
	return a
end

-- Does the line (ux, uy) of kick fk go over (or into) a man in the wall?
local function over_wall(state, fk, ux, uy)
	local w = length(state.cfg.player.body_radius) + state.cfg.ball.radius
	for i = 1, #fk.wall do
		local p = player_of(state, fk.wall[i])
		if p ~= nil then
			local dx, dy = p.x - fk.x, p.y - fk.y
			if dx * ux + dy * uy > 0 and abs(dy * ux - dx * uy) <= w then
				return true
			end
		end
	end
	return false
end

-- m from the spot at which a kick over the wall is seen
local function seen_at(state, fk)
	return fk.wall_d + (state.cfg.free_kick.sight_past or 0.5)
end

local MOST = 240 -- ticks: the longest a kick is counted to the line

-- He strikes it. Returns the "kick" event.
local function strike(state, p)
	local fk = state.free_kick
	local cfg = state.cfg
	local fc = cfg.free_kick
	local kc = cfg.kick
	local geom = state.geom
	local g = geom.goals[fk.goal]
	local b = state.ball
	local ux, uy, dist = M.line(state, fk)
	local speed = kick.launch_speed(cfg, p, kick.POWER, kick.SHOT)
	local red = M.zones(cfg, p)
	local r2 = 2 * cfg.ball.radius
	local v = fk.bar
	b.held_by = 0
	b.owner = 0
	b.x, b.y, b.z = fk.x, fk.y, 0
	local up, h, jump, hang, vz = 0, 0, 0, 0, 0
	local dn, drop = nil, nil
	local zone = M.zone(cfg, p, v)
	local n = kick.ticks_to(state, dist, speed, MOST)
	if zone == "shot" then
		local top = fc.low_top + (kc.shot_top - fc.low_top) * (v / red)
		local vh, lift
		vh, vz, lift, up, h, jump, hang = kick.flight(state, p.team, kick.SHOT, speed, 0, g.side, ux, top)
	elseif zone == "dip" then
		up = whole(n * vec.clamp(fc.dip_rise, 0.1, 0.9) + 0.5, 1)
		h = length(fc.dip_top - r2)
		jump = 1
		drop = n - up
		if drop < 1 then
			drop = 1
		end
		dn = length(h - length(fc.dip_end - r2))
		vz = 2 * jump * h / (up * state.dt)
	else
		-- an arc that is already over the wall's heads when it gets there, and
		-- is that far over the bar at the line
		local at = geom.bar_height + 2 * geom.post_radius + fc.over_low + (fc.over_high - fc.over_low) * ((v - red) / (1 - red))
		up = whole(n * 0.55 + 0.5, 1)
		h = at + fc.over_arc
		jump = 0.75
		drop = n - up
		if drop < 1 then
			drop = 1
		end
		dn = length(fc.over_arc)
		vz = 2 * jump * h / (up * state.dt)
	end
	face(p, trig.snap8(ux, uy, 0))
	ball.launch(b, ux * speed, uy * speed, vz, 0, p.id)
	b.lift = 0
	ball.end_flight(b)
	if up > 0 then
		b.fly_n = 1
		b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = h, up, jump, hang
		b.fly_dn, b.fly_drop = dn, drop
	end
	kick.open_aftertouch(state, p, p.dir, kick.POWER)
	b.spin = 0
	b.bend, b.bend_i, b.bend_n, b.bend_late = 0, 0, n, vec.clamp(fc.curl_late, 0, 1)
	p.touch_cooldown = whole(kc.cooldown_ticks, 0)
	p.kick_cooldown = p.touch_cooldown
	p.swing_ticks = 0
	p.speed, p.vx, p.vy = 0, 0, 0
	p.watch_ticks = whole(kc.watch_ticks, 0)
	fk.stage = M.TAKEN
	fk.ticks = 0
	fk.hold = whole(fc.wall_ticks, 0)
	fk.blind = (seen_at(state, fk) > 0 and over_wall(state, fk, ux, uy)) and 1 or 0 -- (UNSIGHTED)
	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = p.dir
	e.kind = kick.POWER
	e.style = kick.SHOT
	e.speed = speed
	e.volley = false
	e.free_kick = true
	e.zone = zone
	e.bar = v
	return e
end

--- A person's kick button for taker p this tick (down = it is down): see AIM
-- and BAR. His stick has no say here.
function M.take(state, p, down)
	local fk = state.free_kick
	if fk == nil or p.id ~= fk.on then
		return nil
	end
	if fk.stage ~= M.SET then
		return nil
	end
	local fc = state.cfg.free_kick
	local fill = whole(fc.fill_ticks, 2)
	if fk.press == 0 then
		-- AIM: it swings by itself
		if not down or fk.up == 0 then
			fk.swing = fk.swing + 1
			fk.aim = M.aim_at(state, fk)
		end
		if fk.up == 0 then
			if not down then
				fk.up = 1 -- (a button already down must be let go first)
			end
			return nil
		end
		if down then
			fk.press = 1
			fk.bar = 0
		end
		return nil
	end
	if not down then
		return strike(state, p)
	end
	fk.bar = fk.bar + 1 / fill
	if fk.bar >= 1 - 1e-9 then
		fk.bar = 1
		return strike(state, p)
	end
	return nil
end

--- A CPU taker p: after free_kick.cpu_wait_ticks he picks (the match's PRNG,
-- his own choice) over the wall with the dip, or past the side of it the
-- keeper is on, and how near the middle of the bar's zone he gets.
function M.cpu_take(state, p)
	local fk = state.free_kick
	if fk == nil or p.id ~= fk.on then
		return nil
	end
	if fk.stage ~= M.SET or fk.ticks < whole(state.cfg.free_kick.cpu_wait_ticks, 0) then
		return nil
	end
	local half = state.geom.goal_half_width
	local near = (fk.y < 0) and -1 or 1
	local red, lo, hi = M.zones(state.cfg, p)
	local over = rng.int(state.rng, 0, 1) == 1
	local u, w = rng.tri(state.rng), rng.tri(state.rng)
	if over then
		fk.aim = near * half * vec.clamp(0.7 + 0.2 * u, -1, 1)
		fk.bar = vec.clamp((lo + hi) * 0.5 + w * state.cfg.free_kick.cpu_miss, 0, 1)
	else
		fk.aim = -near * half * vec.clamp(0.8 + 0.15 * u, -1, 1)
		fk.bar = vec.clamp(red * 0.7 + w * red * 0.29, 0, 1)
	end
	return strike(state, p)
end

----------------------------------------------------------------------------
-- The mode's rules (world step 8)
----------------------------------------------------------------------------

--- Returns dead (the mode does none of its other rules this tick) and set (it
-- was set up on this tick: the mode makes it its restart now).
function M.rules(state, goal_pending)
	local fk = state.free_kick
	if fk == nil then
		return false, false
	end
	local b = state.ball
	fk.ticks = fk.ticks + 1
	if fk.stage == M.GIVEN then
		if goal_pending or b.in_goal ~= 0 then
			state.free_kick = nil
			return false, false
		end
		if fk.fresh == 1 then
			fk.fresh = 0
			local e = events.emit(state, "free_kick")
			e.goal, e.team, e.by, e.on, e.x, e.y = fk.goal, fk.team, fk.by, fk.on, fk.x, fk.y
		end
		if b.owner ~= 0 then
			dribble.release(state, nil)
		end
		kick.cancel_aftertouch(b)
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
		ball.end_flight(b)
		b.held_by = fk.on
		fk.wait = fk.wait - 1
		if fk.wait <= 0 then
			set_up(state, fk)
			return true, true
		end
		return true, false
	end
	if fk.stage == M.SET then
		b.held_by = fk.on
		b.owner = 0
		b.x, b.y, b.z = fk.x, fk.y, 0
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
		local p = player_of(state, fk.on)
		p.x, p.y = fk.tx, fk.ty
		p.vx, p.vy, p.speed = 0, 0, 0
		return true, false
	end
	-- taken: the keeper cannot see it until it is over the wall (UNSIGHTED)
	if fk.blind == 1 then
		local dx, dy = b.x - fk.x, b.y - fk.y
		local at = seen_at(state, fk)
		if b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 or b.rebound ~= 0 or b.last_touch ~= fk.on or not (at > 0) or dx * dx + dy * dy >= at * at then
			fk.blind = 0
		end
	end
	-- the wall stands until the ball is past it
	if fk.hold > 0 then
		local dx, dy = b.x - fk.x, b.y - fk.y
		local past = fk.wall_d + 1.5
		if b.owner ~= 0 or b.held_by ~= 0 or b.rebound ~= 0 or dx * dx + dy * dy > past * past then
			fk.hold = 0
		else
			fk.hold = fk.hold - 1
		end
	end
	if fk.ticks >= whole(state.cfg.free_kick.show_ticks, 1) and fk.hold <= 0 and fk.blind ~= 1 then
		state.free_kick = nil
	end
	return false, false
end

local NUMBERS = { "goal", "team", "by", "on", "x", "y", "ticks", "wait", "up", "bar", "press", "aim", "swing", "hold", "wall_d", "tx", "ty", "fresh" }

--- True when state.free_kick of snapshot `s` is whole (or absent).
function M.check(s)
	local fk = s.free_kick
	if fk == nil then
		return true
	end
	if type(fk) ~= "table" or (fk.stage ~= M.GIVEN and fk.stage ~= M.SET and fk.stage ~= M.TAKEN) or type(fk.wall) ~= "table" then
		return false
	end
	for i = 1, #NUMBERS do
		if not vec.finite(fk[NUMBERS[i]]) then
			return false
		end
	end
	if fk.blind ~= nil and not vec.finite(fk.blind) then
		return false
	end
	for i = 1, #fk.wall do
		if s.players[fk.wall[i]] == nil then
			return false
		end
	end
	local p = s.players[fk.on]
	return (fk.goal == 1 or fk.goal == 2) and type(p) == "table" and p.id == fk.on and p.role == "outfield" and p.team == fk.team
end

return M
