-- match/sim/brains/a/slide.lua
-- SLIDE IN (brain a, plan 77 section 8; rules.md rule 34b): a man of ours
-- going in for their man on the ball (press.lua: the first presser, the
-- second, a man who stays on him), on a tick he would otherwise run at the
-- ball, presses the kick button instead (one tick: the stick along way d and
-- the button down, then the button up: brains/pad.lua, a tap along d) when
-- ALL of these hold (M.way):
--   1. brain_a.slide is 1, the press would be a slide (match/sim/slide.lua
--      slide.can), and the ball is their man's at his feet (never a free
--      ball);
--   2. slide.reach says CLEAN for d: if the carrier runs on exactly as he is
--      going, the slider's body gets to the ball before it touches the
--      carrier's. Tried along the way he is running (standing: the way he
--      faces) first, then its neighbour nearer the ball, then the other
--      neighbour; the first that is clean. Never when reach says he would
--      touch the man first, or reach nothing;
--   3. a lunge, not a step: the ball is further from him than
--      brain_a.slide_min, and reach's tick is no later than
--      brain_a.slide_share of the slide's own length in ticks (not a ball he
--      only gets to as he stops);
--   4. he would not get it on his feet: running straight at the ball at his
--      pace, against the carrier's velocity (straight lines), his body
--      would not be on it within brain_a.slide_patience ticks (a carrier
--      coming at him is met on his feet);
--   5. he has not pressed for a slide in the last brain_a.slide_wait ticks
--      (mind.sl, the tick of his last one).
-- LAST DITCH: their man on the ball inside our penalty area, or within
-- brain_a.shoot_range of the middle of our goal: the same without 4
-- (waiting costs a shot). In OUR PENALTY AREA (the carrier in it) he goes
-- only when also slide.chance for the way he comes at him is 0 (never from
-- behind in the box: a penalty).
-- NOT OVER OUR OWN LINE (29 Nov 2026: in the first matches one defender gave
-- away a corner every few seconds, and one slide was an own goal): never a
-- way whose knock would carry the ball to our own goal line.
-- Nothing is rolled, nothing rigs a foul: he goes only when it looks clean
-- on the tick he commits; a foul comes from what the carrier does after.
-- Decided every tick the press intent acts (it works its target out afresh
-- every tick: press.lua M.act), as the rest of the press is.
--
-- Memory (state.minds[team], by squad index i): sl[i] the tick of his last
-- press for a slide (NEVER = none).

local slide = require("match.sim.slide")
local kick = require("match.sim.kick")
local perceive = require("match.sim.perceive")
local player = require("match.sim.player")
local trig = require("match.sim.trig")

local M = {}

M.NEVER = -1000000000 -- (mind.sl: no slide yet)

local dir_vec = trig.dir_vec

-- Is (x, y) inside the penalty area of the goal `team` defends?
local function in_our_box(state, team, x, y)
	local geom = state.geom
	local g = geom.goals[state.teams[team].defends]
	local ay = (y < 0) and -y or y
	return g.side * x >= geom.penalty_area_x and ay <= geom.penalty_area_half_width
end

-- Is their man on the ball (at x, y) where waiting costs a shot (LAST DITCH)?
local function last_ditch(c, x, y)
	local state = c.state
	if in_our_box(state, c.team, x, y) then
		return true
	end
	local own = state.geom.goals[state.teams[c.team].defends]
	local dx, dy = x - own.line_x, y
	local r = c.cfg.shoot_range
	return dx * dx + dy * dy <= r * r
end

-- Condition 4: would p, running straight at the ball at his pace, have his
-- body on it within `ticks`, the ball going on at the carrier's velocity?
-- |D + u t| <= v t + R for some t in [0, T], squared (both sides are >= 0):
-- g(t) = (u.u - v v) t t + 2 (D.u - v R) t + (D.D - R R) <= 0.
local function on_feet(c, p, owner, ticks)
	local state = c.state
	local dt = state.dt
	local v = c.P.v[p.id]
	if not (v > 0) then
		return false
	end
	v = v / dt -- (m/s)
	local R = perceive.contact_reach(state)
	local b = c.b
	local dx, dy = b.x - p.x, b.y - p.y
	local ux, uy = owner.vx, owner.vy
	local qa = ux * ux + uy * uy - v * v
	local qb = dx * ux + dy * uy - v * R
	local qc = dx * dx + dy * dy - R * R
	if qc <= 0 then
		return true
	end
	local T = ticks * dt
	if not (T > 0) then
		return false
	end
	if qa * T * T + 2 * qb * T + qc <= 0 then
		return true
	end
	if qa > 0 then
		local t = -qb / qa
		if t > 0 and t < T and qa * t * t + 2 * qb * t + qc <= 0 then
			return true
		end
	end
	return false
end

-- The slide's own length in ticks for p (match/sim/slide.lua: launched at
-- his pace x speed_k, losing decel m/s each second).
local function length(state, p)
	local sc = state.cfg.slide
	local per = sc.decel * state.dt
	if not (per > 0) then
		return 600
	end
	return player.top_speed(state.cfg, p) * sc.speed_k / per
end

-- NOT OVER OUR OWN LINE: would the ball, knocked along way d from where it is
-- (slide.knock_speed, slowing as a rolling ball does), get to our own goal
-- line? (A corner given away, or an own goal.)
local function behind(c, d)
	local state = c.state
	local own = state.geom.goals[state.teams[c.team].defends]
	local ux = dir_vec(d)
	local toward = ux * own.side
	if not (toward > 0) then
		return false
	end
	local k = state.cfg.slide.knock_speed
	local decel = state.cfg.ball.roll_decel
	local far = 1e9
	if decel > 0 then
		far = k * k / (2 * decel)
	end
	return toward * far >= state.geom.half_length - own.side * c.b.x
end

-- Is way d clean for p (conditions 2 and 3, and the box)? box: the carrier
-- is in our penalty area.
local function clean(c, p, owner, d, most, box)
	if behind(c, d) then
		return false
	end
	local what, tick = slide.reach(c.state, p, d)
	if what ~= 1 or tick > most then
		return false
	end
	if box and slide.chance(c.state, owner, d, p.x, p.y) > 0 then
		return false
	end
	return true
end

--- The way squad player c.i (c.p) slides now (1..8), or 0 = he does not
-- (see the header). owner: their man on the ball. Changes nothing.
function M.way(c, owner)
	local cfg, state, p, b = c.cfg, c.state, c.p, c.b
	if not (cfg.slide >= 1) or b.owner ~= owner.id or b.held_by ~= 0 then
		return 0
	end
	local sl = c.mind.sl
	if sl == nil or state.tick - sl[c.i] < cfg.slide_wait then
		return 0
	end
	local dx, dy = b.x - p.x, b.y - p.y
	local mn = cfg.slide_min
	if dx * dx + dy * dy <= mn * mn then
		return 0
	end
	if not slide.can(state, p, kick) then
		return 0
	end
	local box = in_our_box(state, c.team, owner.x, owner.y)
	if not last_ditch(c, owner.x, owner.y) and on_feet(c, p, owner, cfg.slide_patience) then
		return 0
	end
	local most = cfg.slide_share * length(state, p)
	local d = p.move_dir
	if d == 0 then
		d = p.dir
	end
	if d < 1 or d > 8 then
		return 0
	end
	if clean(c, p, owner, d, most, box) then
		return d
	end
	-- the neighbour nearer the ball first (ties: turn +1)
	local a, z = trig.turn(d, 1), trig.turn(d, -1)
	local ax, ay = dir_vec(a)
	local zx, zy = dir_vec(z)
	if dx * zx + dy * zy > dx * ax + dy * ay then
		a, z = z, a
	end
	if clean(c, p, owner, a, most, box) then
		return a
	end
	if clean(c, p, owner, z, most, box) then
		return z
	end
	return 0
end

--- He slides along d: the press (pad.lua: a tap along d), written into f
-- now, and remembered (mind.sl).
function M.go(c, f, d)
	local mind, i = c.mind, c.i
	mind.sl[i] = c.state.tick
	c.pad.kick_start(mind, i, d, 1, 0)
	c.pad.kick_step(c.state, mind, i, c.p, f)
end

return M
