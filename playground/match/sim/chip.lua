-- match/sim/chip.lua
-- The chip (plan 67; the owner, 28 Nov 2026: "when close to goal - I guess
-- in the tap finishing zone - if they double tap then it tries a dinky chip
-- over the keeper. It should compare shooting vs agility stats of player
-- and keeper to determine the outcome. And even within that it should have
-- a weighted dice roll (so it doesn't always just work for strong
-- players). The keeper will either dive under it (and the player scores) or
-- stand upright and catch it." Round 2, the same day: "the chip needs to go
-- much higher, much quicker. So it's a proper like satisfying dink over the
-- keeper").
--
-- The pieces kick.lua and keeper.lua share; the button is kick.lua's (THE
-- CHIP there: the finish waits kick.chip_ticks after a person lets go of a
-- tap in the finish zone, and a second press in that time is the chip,
-- struck from his feet) and the keeper's part keeper.lua's (THE CHIP
-- there). Pure: no state is kept here.
--
--   * THE FLIGHT (M.flight). From where the ball is, exactly along the way
--     he faces (as every kick leaves), no spin, no aftertouch, no stray, the
--     same for every player. Its height is a flight plan (ball.fly_*, as a
--     shot's is): it CLIMBS until its middle is at kick.chip_top (lower
--     from closer in, down to kick.chip_top_near at the line: LOWER FROM
--     CLOSER IN in M.flight), in kick.chip_climb_ticks ticks (fewer for a
--     lower top) (kick.chip_jump shapes the climb, as
--     kick.shot_jump does a shot's), does not fly level, and then gravity
--     has it: it is coming down through kick.chip_drop (its middle) as it
--     crosses the goal line it is struck at (at a wall or railing end: where
--     it meets the wall or the infill). From close in it falls so steeply
--     that, so, it would drop onto the bar (a net's, or a railing's top
--     rail): then it comes down through the drop a little short of the line
--     instead, just far enough short for its way down to pass under the
--     bar, and never further than the last plane before the frame (the
--     ball's radius and the bar's, 0.45 m, short of it). Where even that
--     will not do (from within about 2.3 m of a net's line), or a chip
--     struck well inside the posts would not go in, there is no chip from
--     there (kick.lua strikes the finish). So the height is fixed by the
--     plan and one thing is found, the pace along the grass, by flying the
--     real ball model (ball.step) with the plan on a copy and putting the
--     pace right by how far along it came down, until it no longer changes.
--     A chip at a corner or wide goes where he faced.
--   * THE ROLL (M.chance): asked for by the owner, the only one on the chip.
--     Made once, on the chip's tick, from the match's PRNG (one rng.float),
--     for the keeper of the goal the kicker attacks:
--       fooled = chip_even + chip_point * (shooting - agility)
--     the kicker's shooting and the keeper's agility as 1-to-10 ratings,
--     held between chip_least and chip_most. No keeper there, or
--     keeper.active 0: no roll.
--     ONLY IN A REAL ONE-ON-ONE (plan 79, item 1; the owner, 30 Nov 2026:
--     "dinky chip from too far out should just be caught by the keeper!
--     They should only really be effective in genuine one-on-ones if the
--     keeper is close to the player"). That chance is then scaled by how
--     close the keeper is to the kicker as it is struck (his feet to the
--     kicker's): all of it within kick.chip_near, none from kick.chip_far
--     on, evenly between. A keeper who has come out to the man is beaten
--     by the ball over him; one still back near his line, or far from the
--     kicker, reads it, stays up and holds it. The draw is still made, one
--     per chip, whatever the chance (none of it: never fooled).
--
-- Ball state (all absent when there is no chip in the air, so a snapshot
-- from before the chip restores as it is; ball.played and ball.place clear
-- it, so any touch, kick or respawn ends it):
--   chip_by   id of the kicker whose chip the ball is
--   chip_t    tick the chip was struck
--   chip_s    stage: M.FOOLED its keeper was fooled on his feet (he goes
--             down at once that tick, keeper.lua); M.READ its keeper read it
--             on his feet (he stands for it and holds it). (Round 1's stage 1,
--             the finish's window, is gone: a snapshot that has it is tidied
--             away by kick.lua.) M.WIDE it is going wide of the goal
--             (M.wide): no roll was made, and while it is still that kick
--             its keeper does not read it as a shot (keeper.lua).
--   chip_k    id of the keeper the chip was rolled for (M.WIDE: the keeper
--             of the goal it is going wide of)
-- Player state (kick.lua): chip_wait, the tick the waiting finish is struck
-- on (absent or 0 = no wait).

local ball = require("match.sim.ball")
local pitch = require("match.sim.pitch")
local vec = require("match.sim.vec")
local attrs = require("match.sim.attrs")

local M = {}

local sqrt = math.sqrt

--- Stages of ball.chip_s (see the header).
M.FOOLED = 2
M.READ = 3
M.WIDE = 4

--- kick.chip_ticks as a whole number of ticks, 0 = no chip.
function M.window(cfg)
	return vec.whole(cfg.kick.chip_ticks or 0, 0)
end

--- Forget any chip on ball b.
function M.clear(b)
	b.chip_by, b.chip_t, b.chip_s, b.chip_k = nil, nil, nil, nil
end

--- The chance (0..1) that keeper k is fooled by kicker p's chip (THE ROLL
-- in the header).
function M.chance(cfg, p, k)
	local kc = cfg.kick
	local shoot = 1 + 9 * attrs.get(cfg, p.attrs, "shooting")
	local agile = 1 + 9 * attrs.get(cfg, k.attrs, "agility")
	local c = kc.chip_even + kc.chip_point * (shoot - agile)
	local lo, hi = vec.clamp(kc.chip_least, 0, 1), vec.clamp(kc.chip_most, 0, 1)
	if hi < lo then
		hi = lo
	end
	c = vec.clamp(c, lo, hi)
	-- ONLY IN A REAL ONE-ON-ONE (see the header). (A config from before it,
	-- without the two knobs: the chance as it was.)
	local near, far = kc.chip_near, kc.chip_far
	if type(near) == "number" and type(far) == "number" then
		local dx, dy = k.x - p.x, k.y - p.y
		local d = sqrt(dx * dx + dy * dy)
		if not (d > near) then
			return c
		end
		if not (far > near) or not (d < far) then
			return 0
		end
		c = c * (far - d) / (far - near)
	end
	return c
end

--- Is keeper k on his feet (THE KEEPER: THE ROLL in plan 67)? Standing,
-- stepping, running out, waiting to react ("set"), gathering himself before
-- a dive with his feet still planted ("dive", k_phase 1), or landed on his
-- feet after a jump ("down", k_phase 4). Not in the air or on the grass.
function M.on_feet(k)
	local s = k.k_state
	if s == "set" then
		return true
	end
	if s == "dive" then
		return k.k_phase == 1
	end
	if s == "down" then
		return k.k_phase == 4
	end
	return false
end

----------------------------------------------------------------------------
-- The flight (THE FLIGHT in the header)
----------------------------------------------------------------------------

-- Scratch, rewritten before every use and never carried between ticks: the
-- little state ball.step needs (its ball is a fresh copy for each flight).
local fly = { tick = 0, dt = 0, events = {}, ball = nil }
local FLY_MOST = 300 -- ticks: the longest a chip is flown on the copy
local TRIES = 12 -- the most times the pace is put right (it is exact well before)

local function clear_events()
	local evs = fly.events
	for e = #evs, 1, -1 do
		evs[e] = nil
	end
end

-- Did the ball meet the grass among these events?
local function events_landed(evs)
	for e = 1, #evs do
		if evs[e].type == "bounce" then
			return true
		end
	end
	return false
end

-- The chip struck from (bx, by, bz) along the unit line (ux, uy) at vh
-- along the grass, vz upward and on the plan (h, up, jump), flown on the
-- copy toward goal g. Returns how far along its line it is when its middle
-- comes down through `drop`, and its speeds then (down, + = falling; along
-- its line); nil if it lands, stops or meets anything first, or is still
-- climbing at the frame. It is flown as far as `read` (side * x: the last
-- plane before the frame could touch it); from there on, a few
-- centimetres, it is carried on as a thrown ball goes (gravity alone).
local function fly_once(state, g, read, bx, by, bz, ux, uy, vh, vz, h, up, jump, drop)
	local cfg = state.cfg
	local r = cfg.ball.radius
	local grav = cfg.ball.gravity
	local sb = ball.new() -- (a fresh copy every time: nothing of one flight is left for the next)
	fly.ball = sb
	ball.place(sb, bx, by, bz)
	ball.launch(sb, ux * vh, uy * vh, vz, 0, nil)
	sb.fly_n = 1
	sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = h, up, jump, 0
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	local side = g.side
	-- where it was at the start of the tick, and how it was going
	local d0, s0, z0, w0 = side * bx, 0, bz + r, vz
	local x0, vs0, climbing = side * ux * vh, vh, true
	local along, down, fwd = nil, 0, 0
	for k = 1, FLY_MOST do
		clear_events()
		fly.tick = state.tick + k
		if not ball.step(fly) then
			break
		end
		local d1 = side * sb.x
		local s1 = (sb.x - bx) * ux + (sb.y - by) * uy
		local z1, w1 = sb.z + r, sb.vz
		local vs = sb.vx * ux + sb.vy * uy
		if sb.fly_n == 0 and w1 < 0 and z1 <= drop and z0 > drop and d1 < read then
			-- coming down through drop before the frame
			local f = (z0 - drop) / (z0 - z1)
			along = s0 + (s1 - s0) * f
			down, fwd = -(w0 + (w1 - w0) * f), vs
			break
		end
		local met = #fly.events > 0 -- (a wall or railing end: it has met it, and may be on its way back)
		if d1 >= read or met then
			-- at the last plane before the frame, from where it was at the start
			-- of this tick: the rest as a thrown ball
			if climbing or not (x0 > 0) or (met and d1 < read and events_landed(fly.events)) then
				break -- still on its climb there (too close for a chip), or it landed
			end
			local t = (read - d0) / x0
			if t < 0 then
				t = 0
			end
			local sp, zp, wp = s0 + vs0 * t, z0 + w0 * t - 0.5 * grav * t * t, w0 - grav * t
			local q = wp * wp + 2 * grav * (zp - drop)
			if q >= 0 and vs0 > 0 then
				along = sp + vs0 * (wp + sqrt(q)) / grav
				down, fwd = sqrt(q), vs0
			end
			break
		end
		if not (side * sb.vx > 0) then
			break -- turned back
		end
		d0, s0, z0, w0 = d1, s1, z1, w1
		x0, vs0, climbing = side * sb.vx, vs, sb.fly_n > 0
	end
	clear_events()
	fly.cfg, fly.geom = nil, nil
	return along, down, fwd
end

-- The pace along the grass that brings the chip (vz and the plan h, up,
-- jump) down through `drop` at the plane `plane` (side * x), starting from
-- the guess vh: flown on the copy and put right by how far along it came
-- down (the way along goes as the pace) until it no longer changes. Returns
-- the pace and its speeds down and along there, or nil.
local function solve(state, g, read, plane, bx, by, bz, ux, uy, vh, vz, h, up, jump, drop)
	local way = (plane - g.side * bx) / (g.side * ux) -- along its line to there
	local down, fwd = 0, 0
	for _ = 1, TRIES do
		local along, dn, fw = fly_once(state, g, read, bx, by, bz, ux, uy, vh, vz, h, up, jump, drop)
		if along == nil or not (along > 0) then
			return nil
		end
		down, fwd = dn, fw
		local nh = vh * way / along
		local dh = nh - vh
		vh = nh
		if dh * dh <= 1e-18 * vh * vh then
			break
		end
	end
	return vh, down, fwd
end

-- Does the chip (as M.flight launches it) go in: the "goal" event before
-- it meets the grass, the frame, a net or a wall, or turns back? Flown on
-- the copy as far as FLY_MOST.
local function goes_in(state, bx, by, bz, ux, uy, vh, vz, h, up, jump)
	local sb = ball.new()
	fly.ball = sb
	ball.place(sb, bx, by, bz)
	ball.launch(sb, ux * vh, uy * vh, vz, 0, nil)
	sb.fly_n = 1
	sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = h, up, jump, 0
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	local ok = false
	for k = 1, FLY_MOST do
		clear_events()
		fly.tick = state.tick + k
		if not ball.step(fly) then
			break
		end
		local evs = fly.events
		for e = 1, #evs do
			if evs[e].type == "goal" then
				ok = true -- (at a wall or railing end its "wall" comes on the same tick)
			end
		end
		if #evs > 0 or sb.in_goal ~= 0 then
			ok = ok or sb.in_goal ~= 0 -- (else a bounce, the frame, a net or a wall first)
			break
		end
	end
	clear_events()
	fly.cfg, fly.geom = nil, nil
	return ok
end

--- Is a chip struck from (bx, by) along the unit line (ux, uy) going wide
-- of goal gi: its line crosses the goal line with the whole ball outside
-- the post (WIDE in kick.lua's THE CHIP; the owner, 29 Nov 2026: "No need
-- to dive if someone chips it off the pitch!")? A line that does not run to
-- that goal line is not a chip at all (M.flight gives none): false.
function M.wide(state, gi, bx, by, ux, uy)
	local geom = state.geom
	local g = geom.goals[gi]
	if g == nil or not (g.side * ux > 0) then
		return false
	end
	local yl = by + uy * (g.side * g.line_x - g.side * bx) / (g.side * ux)
	if yl < 0 then
		yl = -yl
	end
	return yl > geom.goal_half_width + 2 * geom.post_radius + state.cfg.ball.radius
end

local CLEAR = 0.03 -- m: what a chip from close in is meant to clear the bar by
local MOVES = 6 -- the most times the plane it comes down through is moved for the bar

--- The chip's launch from the ball's place (bx, by, bz) along the unit line
-- (ux, uy) at goal gi (THE FLIGHT in the header). Returns the pace along
-- the grass, the upward speed it leaves with and its flight plan (fly_h,
-- fly_up, fly_jump; it flies level for none), or nil when there is no such
-- chip (the line does not run to that goal line, the ball is too near the
-- frame or already above kick.chip_top).
--
-- Without the air the pace is a sum: the way to the line over the time the
-- plan's climb and the fall from the top through the drop take. The real
-- ball is then flown with it and the pace put right (solve). At a net end,
-- when it comes down so steeply (from close in) that falling through the
-- drop on the line it would meet the bar, the plane it comes down through
-- is moved back toward the field until its line down passes under the
-- bar's middle by the two radii and CLEAR; when that would be further back
-- than the last plane before the frame (the ball's radius and the bar's
-- short of the line) there is no chip from there.
function M.flight(state, gi, bx, by, bz, ux, uy, top_at)
	local cfg = state.cfg
	local kc = cfg.kick
	local geom = state.geom
	local g = geom.goals[gi]
	if g == nil or not (g.side * ux > 0) then
		return nil
	end
	local r = cfg.ball.radius
	local grav = cfg.ball.gravity
	if type(kc.chip_climb_ticks) ~= "number" or type(kc.chip_jump) ~= "number" then
		return nil -- (a state restored as it is from before round 2, its config without them: no chip)
	end
	local up = vec.whole(kc.chip_climb_ticks, 1)
	local jump = vec.clamp(kc.chip_jump, 0, 1)
	-- LOWER FROM CLOSER IN (the owner, 28 Nov 2026: "the closer we are to
	-- goal the chip doesn't have to go quite as high"; the full height from
	-- close in "just really slows down the chip"). Its top is kick.chip_top
	-- from the edge of the finish zone (kick.finish_range along its line to
	-- the goal line, or further) and comes down evenly to kick.chip_top_near
	-- at the line; the climb takes the same share fewer ticks, so it leaves
	-- his foot as sharply from anywhere. A lower top is a shorter flight, so
	-- more pace along the grass.
	local top = kc.chip_top
	local near, zone = kc.chip_top_near, kc.finish_range
	if type(near) == "number" and near < top and type(zone) == "number" and zone > 0 then
		local share = vec.clamp((g.side * g.line_x - g.side * bx) / (g.side * ux) / zone, 0, 1)
		local full = top
		top = near + (full - near) * share
		if full - r - bz > 0 then
			up = vec.whole(up * (top - r - bz) / (full - r - bz) + 0.5, 2)
		end
	end
	if top_at ~= nil then
		-- the chip the keeper has read (kick.chip_read_top): under-hit, its
		-- climb as slow as ever
		if top_at < top then
			top = top_at
		end
		up = vec.whole(kc.chip_climb_ticks, 1)
	end
	local drop = kc.chip_drop
	if drop > top then
		drop = top
	end
	if drop < r then
		drop = r
	end
	-- the last plane before the frame could touch it (at a wall or railing
	-- end where the ball meets it), and where it comes down through the drop
	local line = g.side * g.line_x
	local bar = g.kind ~= pitch.WALL -- (a net's bar, or a railing's top rail, on the goal line)
	local read = line - r - geom.post_radius
	local plane = line
	if g.kind ~= pitch.NET then
		plane = line - r
		if not bar then
			read = plane
		end
	end
	local back = line - plane -- how far short of the line it comes down through the drop
	if not (read - g.side * bx > 0) or not (grav > 0) then
		return nil
	end
	local h = top - r - bz -- the plan's climb, its bottom from where it is to the top
	if not (h > 0) then
		return nil
	end
	local dt = state.dt
	local vz = 2 * jump * h / (up * dt) -- as ball.step will fly it
	-- the sum without the air
	local way = (plane - g.side * bx) / (g.side * ux)
	local vh = way / (up * dt + sqrt(2 * (top - drop) / grav))
	for _ = 1, MOVES do
		local down, fwd
		vh, down, fwd = solve(state, g, read, plane, bx, by, bz, ux, uy, vh, vz, h, up, jump, drop)
		if vh == nil then
			return nil
		end
		if not bar or not (fwd > 0) then
			break
		end
		-- its line down there, as a straight line, past the bar's middle
		-- (geom.top, on the goal line)
		local s = down / (fwd * g.side * ux) -- (its fall against its way across the line)
		local need = (r + geom.post_radius + CLEAR) * sqrt(1 + s * s) - (geom.top - drop)
		local e = 0
		if need > 0 and s > 0 then
			e = need / s
		end
		if e > line - read then
			return nil -- even down through the drop at the last plane it would meet the bar: too close for a chip
		end
		if not (e > back + 1e-4) then
			break
		end
		back = e
		plane = line - back
	end
	-- Struck well inside the posts it must go in: from right under the bar
	-- it can only land short of the line or drop onto the bar, and then
	-- there is no chip from there. (Struck at a corner or wide, where it
	-- goes is the way he faced.)
	local yl = by + uy * (line - g.side * bx) / (g.side * ux)
	if yl < 0 then
		yl = -yl
	end
	if yl < geom.goal_half_width - r - 2 * geom.post_radius and not goes_in(state, bx, by, bz, ux, uy, vh, vz, h, up, jump) then
		return nil
	end
	return vh, vz, h, up, jump
end

return M
