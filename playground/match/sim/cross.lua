-- match/sim/cross.lua
-- THE CROSSES of header practice (plan 68; sandbox.crosses 1). Who is served
-- and when is match/sim/sandbox.lua's; this is what each one is. They vary,
-- by the state's own random numbers (a practice feed, nothing a player does):
--
--   WHIPPED  sandbox.cross_whip of them: struck hard (cross_whip_speed) from
--            out wide, near the goal line or a little back from it. It climbs
--            to head height and over, bends (most toward the goal, some away
--            from it: cross_whip_curl) and dips in across the goal at head
--            height, in front of him and to one side: near post, middle or
--            far. He has to run onto it. (The motion the owner's clip of
--            29 Nov 2026 shows: 28 m wide, 25 m in 0.6 s, up to a little over
--            3 m, then down onto the head.)
--   DRIVEN   sandbox.cross_driven of them: the same, flatter and lower: shin
--            to chest.
--   TO HIM   the rest: to within cross_spread of where he stands, at a height
--            between cross_low and cross_high, at cross_speed, on a plain arc.
--
--   cross.stand(state, w, side)     puts the ball where the next is struck from
--   cross.strike(state, w, side, p) strikes it, for player p

local vec = require("match.sim.vec")
local ball = require("match.sim.ball")
local rng = require("match.sim.rng")
local kick = require("match.sim.kick")
local events = require("match.sim.events")
local dribble = require("match.sim.dribble")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local clamp = vec.clamp

M.WHIPPED, M.DRIVEN, M.TO_HIM = "whipped", "driven", "to_him"

local MOST = 120 -- ticks: the longest a cross is looked ahead

local scratch = { ball = ball.new(), events = {}, players = {} }

--- The ball is put down out wide, on the side it comes from next. w: which way
-- he attacks (1 = +x); side: the wing (1 = +y).
function M.stand(state, w, side)
	local geom = state.geom
	local x = w * (geom.half_length - rng.range(state.rng, 2, 11))
	local y = side * (geom.half_width - rng.range(state.rng, 3.5, 10))
	dribble.release(state, nil)
	ball.place(state.ball, x, y, 0)
	kick.cancel_aftertouch(state.ball)
end

-- Fly the ball as it is struck with (vx, vy), spin and plan, until it has gone
-- `far` m from (x, y) along (dx, dy). Returns how far it is off that line then
-- and the ticks it took, or nil.
local function off_line(state, x, y, vx, vy, spin, rise, up, hang, dx, dy, far)
	local sb = scratch.ball
	ball.place(sb, x, y, 0)
	scratch.cfg, scratch.geom, scratch.dt, scratch.tick = state.cfg, state.geom, state.dt, state.tick
	sb.vx, sb.vy, sb.vz, sb.spin, sb.lift = vx, vy, 0, spin, 0
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = 1, rise, up, M.JUMP, hang
	for k = 1, MOST do
		events.clear(scratch)
		if not ball.step(scratch) or sb.rebound ~= 0 or sb.in_goal ~= 0 then
			return nil
		end
		local ex, ey = sb.x - x, sb.y - y
		if ex * dx + ey * dy >= far then
			return ex * -dy + ey * dx, k
		end
	end
	return nil
end

M.JUMP = 0.6 -- the shape of its climb (ball.fly_jump)

-- A struck cross to (tx, ty), the bottom of the ball z up there, at `speed`,
-- with `spin`, `share` of the way climbing. It dips the rest of the way.
local function struck(state, tx, ty, z, speed, spin, share)
	local b = state.ball
	local bc = state.cfg.ball
	local x, y = b.x, b.y
	local dx, dy, d = vec.normalize(tx - x, ty - y)
	if not (d > 1) then
		return false
	end
	local n = d / (speed * (1 - bc.air_drag * d * 0.5)) / state.dt -- about the ticks it takes
	local up = floor(n * share)
	if up < 4 then
		up = 4
	end
	local fall = (n - up) * state.dt
	local rise = z + 0.5 * bc.gravity * fall * fall
	-- the way to strike it so the bend brings it there: tried, then corrected
	local ux, uy = dx, dy
	for _ = 1, 4 do
		local off = off_line(state, x, y, ux * speed, uy * speed, spin, rise, up, 0, dx, dy, d)
		if off == nil then
			break
		end
		-- turned back by the angle it was off by
		ux, uy = vec.normalize(ux + dy * off / d, uy - dx * off / d)
	end
	ball.launch(b, ux * speed, uy * speed, 2 * M.JUMP * rise / (up * state.dt), spin, 0)
	b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = 1, rise, up, M.JUMP, 0
	b.at_player = 0 -- (nobody's kick: a flight plan lasts only while the last to touch it is its kicker, kick.aftertouch)
	return true
end

-- To him, as he stands: a plain arc.
local function to_him(state, p)
	local sb = state.cfg.sandbox
	local bc = state.cfg.ball
	local b = state.ball
	local geom = state.geom
	local s = sb.cross_spread
	local tx = clamp(p.x + rng.range(state.rng, -s, s), -geom.half_length + 1, geom.half_length - 1)
	local ty = clamp(p.y + rng.range(state.rng, -s, s), -geom.half_width + 1, geom.half_width - 1)
	local tz = rng.range(state.rng, sb.cross_low, sb.cross_high) - bc.radius
	local dx, dy, d = vec.normalize(tx - b.x, ty - b.y)
	if not (d > 1) then
		return
	end
	local t = d / sb.cross_speed
	local v = sb.cross_speed * (1 + bc.air_drag * d * 0.5) -- (what the air takes off it on the way)
	ball.launch(b, dx * v, dy * v, tz / t + 0.5 * bc.gravity * t, 0, 0)
end

--- The ball M.stand put down is struck, for player p.
function M.strike(state, w, side, p)
	local sb = state.cfg.sandbox
	local geom = state.geom
	local r = state.rng
	local b = state.ball
	local pick = rng.range(r, 0, 1)
	local kind = M.TO_HIM
	if pick < sb.cross_whip then
		kind = M.WHIPPED
	elseif pick < sb.cross_whip + sb.cross_driven then
		kind = M.DRIVEN
	end
	if kind == M.TO_HIM then
		to_him(state, p)
	else
		-- in front of him, toward the goal, and to one side: to be run onto
		local out = clamp(geom.half_length - w * p.x - rng.range(r, 2, 7), 3.5, 9.5)
		local tx = w * (geom.half_length - out)
		local ty = clamp(p.y + rng.range(r, -3.5, 3.5), -6, 6)
		local speed = sb.cross_whip_speed * rng.range(r, 0.88, 1.04)
		local curl = sb.cross_whip_curl * rng.range(r, 0.5, 1)
		if rng.range(r, 0, 1) < 0.25 then
			curl = -0.6 * curl -- away from the goal
		end
		local z, share
		if kind == M.WHIPPED then
			z, share = rng.range(r, 1.6, 2.65), rng.range(r, 0.58, 0.72)
		else
			z, share = rng.range(r, 0.55, 1.4), rng.range(r, 0.68, 0.82)
			curl = curl * 0.5
		end
		-- (positive spin bends it left of its travel: from the +y wing, toward +x)
		struck(state, tx, ty, z - state.cfg.ball.radius, speed, side * w * curl, share)
	end
	local e = events.emit(state, "cross")
	e.x, e.y = b.x, b.y
	e.kind = kind
end

return M
