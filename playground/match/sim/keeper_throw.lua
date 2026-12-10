-- match/sim/keeper_throw.lua
-- The team match's keeper throws to a man (plan 46 C; the owner, 25 Nov
-- 2026: "when he throws it he should throw it to one of his own players").
-- keeper.lua asks M.pick when a hold runs out, but only while the config has
-- fixture.keeper_throw_to_man 1, which only the team match has (match/config/
-- fixture_defaults.lua). The kick-about never comes here. With nobody to
-- throw to (nil) he throws as he always has (keeper.lua, hold).
--
--   * THE THROWS HE HAS. SPEEDS paces along the ground, from
--     keeper.throw_man_speed_min up to throw_man_speed_max, and at each AIRS
--     rises: from the flat throw (no rise: it drops from his hands) up to the
--     one that stays up keeper.throw_man_hang seconds before it first comes
--     down. Each is flown once by the real ball model (ball.step on a scratch
--     ball, never the state's), from where the ball leaves his hands, up the
--     pitch, and kept as how far along its way it is, how high and how many
--     times it has bounced, tick by tick, up to its second bounce (and
--     keeper.throw_man_margin_ticks more). Thrown any other way, the same
--     throw goes the same along that way (nothing a throw to a man could
--     reach is near a wall or the goal).
--   * WHO. Each outfield team-mate in the match (hide.squad), lowest id
--     first, whose feet are between keeper.throw_man_min and throw_man_max
--     from where the ball would leave his hands.
--   * WHERE. To his feet where he is as it is thrown (plan 47, pass.lead 0,
--     seek.leads: he is brought to it, match/sim/receive.lua). With
--     pass.lead 1, as before, where he will be: where he is, or, running,
--     where his run (the way he is going, at the pace he is going) takes him
--     by the time that throw gets there (worked out once from the throw to
--     where he is now), kept inside the lines as the sought pass keeps it
--     (through.room, through.edge). Along the true angle to that point (not
--     one of the 8).
--   * IS IT HIS. A throw is good for him when it gets to his feet low: it
--     comes within his reach (dribble.gather_radius) of that point no
--     higher than he can take it (dribble.gather_height) before it has
--     struck his body (passing within player.body_radius + ball.radius of
--     him higher than that and no higher than player.body_height) or gone
--     past him, it has bounced at most once before then, on its way it does not hit another
--     team-mate's body (too high for him to take, too low to clear him),
--     and no opponent (their outfield men, who only need to get a body in
--     its way below player.body_height, by THE RACE's rule, race.lua: pace,
--     wait, touch cooldown; their keeper at any height) could be on it
--     before throw_man_margin_ticks after it gets there. The first good
--     throw (softest pace, then lowest rise) is the throw to that man.
--   * WHICH MAN. The one with the most room as he gets it: the ticks from
--     the ball reaching him to the soonest any opponent could get to where
--     he takes it, counted up to keeper.throw_man_room_ticks (any further
--     is just free). Ties: the lowest id.
--   * The "throw" event names him (to), and fixture.lua makes the throw a
--     pass on its way to him (THE PASS ON ITS WAY), so his side's brain
--     sends him to it, not whoever else is nearest.
--   * THE SHARP THROW (plan 79, item 4; the owner, 30 Nov 2026: "keeper
--     distribution needs improving, a tap in the direction of my player
--     should be a sharp throw to their feet"). To a man no further than
--     keeper.throw_sharp_range from where it leaves his hands, the throw is
--     sharp: bowled out low and flat from his hand at the grass, so that it
--     runs along it with no bounce to kill its pace, straight to the man's
--     feet, at the pace a tap pass to him would have (seek.pace: it gets to
--     him with pass.run_on metres still to roll, no firmer than
--     pass.speed_max; plan 86). A thrown ball that comes down from his
--     hands loses most of its pace on every bounce (the ball model), so the
--     only throws that got to a man's feet were the loopy ones, slow and on
--     the bounce. A person's tap (M.to) throws it to the man he points at;
--     the computer's keeper (M.pick) tries it first for each man in range,
--     and throws it when it is good for him by the same rules as any other
--     throw (it gets to his feet, no team-mate in the way, no opponent on
--     it first). Further away, or 0: the throws as before. Both return a
--     sixth value, true for the sharp throw: the ball leaves his hand at
--     the grass (z 0) instead of his carrying height.
-- Pure geometry and the ball model: no randomness.

local ball = require("match.sim.ball")
local events = require("match.sim.events")
local race = require("match.sim.race")
local through = require("match.sim.through")
local hide = require("match.sim.hide")
local seek = require("match.sim.seek")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local huge = math.huge
local d8 = race.d8
local NONE = race.NONE

local SPEEDS = 6 -- paces he has, softest first
local AIRS = 4 -- rises at each pace, lowest first
local MOST = 180 -- ticks: the longest a throw is flown

-- Scratch (rewritten before every read, nothing carried between calls).
local scratch = { tick = 0, dt = 0, events = {}, ball = ball.new() }
local B = { v = {}, wait = {}, cool = {} }
-- the throws he has, f = 1 .. SPEEDS * AIRS: velocity, ticks flown, and by
-- tick ((f - 1) * MOST + k) how far along, underside height, bounces so far
local tvh, tvz, tn = {}, {}, {}
local ts, tz, tb = {}, {}, {}
-- one throw laid along a way, by tick 1..n: centre x, y, underside z
local fx_, fy_, fz_ = {}, {}, {}
-- his team-mates' ids, lowest first
local ids = {}
-- the sought pass's pace table (seek.pace_table; rewritten before every read)
local ps, pv = { [0] = 0 }, { [0] = 0 }

-- A config tick count: a whole number, not negative (junk -> 0).
local function whole(v)
	if not (v > 0) or v == huge then
		return 0
	end
	return floor(v)
end

-- A config number that must not be negative (junk -> 0).
local function pos(v)
	if not (v > 0) or v == huge then
		return 0
	end
	return v
end

-- Fly throw f (velocity vh along the ground up the pitch, vz up) released
-- at (x0, y0, z0) from the goal on side `side`: fills tn[f] and its ticks.
local function fly(state, f, x0, y0, z0, side, vh, vz, after)
	local sb = scratch.ball
	sb.x, sb.y, sb.z = x0, y0, z0
	sb.vx, sb.vy, sb.vz, sb.spin = -side * vh, 0, vz, 0
	ball.end_flight(sb)
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by, sb.owner = 0, 0, 0, 0, 0
	sb.net_goal, sb.net_panel, sb.net_held, sb.net_back = 0, 0, 0, 0
	sb.net_a, sb.net_b, sb.net_depth, sb.net_vel, sb.net_peak = 0, 0, 0, 0, 0
	sb.net_grip, sb.net_ua, sb.net_ub, sb.net_uva, sb.net_uvb = 0, 0, 0, 0, 0
	sb.net_p2, sb.net_g2, sb.net_d2, sb.net_v2, sb.net_k2, sb.net_h2 = 0, 0, 0, 0, 0, 0
	scratch.cfg = state.cfg
	scratch.geom = state.geom
	scratch.dt = state.dt
	scratch.tick = state.tick
	tvh[f], tvz[f] = vh, vz
	local base = (f - 1) * MOST
	local bounces = 0
	local n = 0
	local stop = MOST
	for k = 1, MOST do
		if k > stop then
			break
		end
		events.clear(scratch)
		if not ball.step(scratch) then
			break
		end
		local nb = events.count(scratch, "bounce")
		if bounces <= 1 and bounces + nb > 1 then
			-- the second bounce: it can get to nobody after this, but an
			-- opponent may still be on it for a while after it gets to him
			stop = k + after
		end
		bounces = bounces + nb
		ts[base + k] = -side * (sb.x - x0)
		tz[base + k] = sb.z
		tb[base + k] = bounces
		n = k
		if sb.vx == 0 and sb.vy == 0 and sb.vz == 0 and sb.z <= 0 then
			break -- lying still
		end
	end
	events.clear(scratch)
	scratch.cfg, scratch.geom = nil, nil
	tn[f] = n
end

-- The tick a man standing d along the way of throw f takes it: the first
-- tick it is within his reach rr of him and low enough to take (gh); NONE
-- when it never is, or when before that it strikes his body (within body
-- of him, higher than gh and no higher than tall) or has gone past him.
local function arrives(f, d, rr, body, gh, tall)
	local base = (f - 1) * MOST
	local pe, pz = -d, huge -- (where it was the tick before: at his hands)
	for k = 1, tn[f] do
		local e = ts[base + k] - d
		if e > rr then
			return NONE -- gone past him
		end
		local z = tz[base + k]
		if pe < -body and e >= -body then
			-- it gets to his body during this tick: how high it is there
			local zb = pz
			if e > pe then
				zb = pz + (z - pz) * (-body - pe) / (e - pe)
			end
			if zb > gh and zb <= tall then
				return NONE -- into his body
			end
		end
		if e >= -rr then
			if z <= gh then
				return k
			end
			if e >= -body and e <= body and z <= tall then
				return NONE -- into his body
			end
		end
		pe, pz = e, z
	end
	return NONE
end

-- Lay throw f along the unit way (ux, uy) from (x0, y0) into fx_ .. fz_ for
-- ticks 1..n.
local function lay(f, x0, y0, ux, uy, n)
	local base = (f - 1) * MOST
	for k = 1, n do
		local s = ts[base + k]
		fx_[k], fy_[k], fz_[k] = x0 + ux * s, y0 + uy * s, tz[base + k]
	end
end

-- The first tick (1..last) at which a player at (x, y) (pace v a tick,
-- wait w, reach rr, touch cooldown cl, highest ball hh) can be on the
-- laid ball, or NONE. (race.lua's can_at, with no lead.)
local function first_on(x, y, v, w, rr, cl, hh, last)
	for k = 1, last do
		if k >= cl and fz_[k] <= hh then
			local d = d8(fx_[k] - x, fy_[k] - y) - rr
			local avail = k - w
			if (d <= 0 and avail >= 0) or d <= avail * v then
				return k
			end
		end
	end
	return NONE
end

-- Does the laid ball, before tick `last`, hit the body of one of his own
-- men other than q (standing where he is), passing him too high to take and
-- too low to clear him?
local function blocked_by_mate(state, team, q, last)
	local players = state.players
	local cfg = state.cfg
	local gh, tall = cfg.dribble.gather_height, cfg.player.body_height
	local body = cfg.player.body_radius + cfg.ball.radius
	local mine = hide.squad(state, team)
	for i = 1, #mine do
		local o = players[mine[i]]
		if o.id ~= q.id then
			for k = 1, last - 1 do
				local z = fz_[k]
				if z > gh and z <= tall then
					local ex, ey = fx_[k] - o.x, fy_[k] - o.y
					if ex * ex + ey * ey <= body * body then
						return true
					end
				end
			end
		end
	end
	return false
end

-- The ticks before player o (body from B) can be at (x, y) (within his reach).
local function time_to(state, o, x, y)
	local id = o.id
	local d = d8(x - o.x, y - o.y) - race.reach_of(state, o)
	local w = B.wait[id]
	if o.role == "keeper" then
		w = 0
	end
	if d <= 0 then
		return w
	end
	local v = B.v[id]
	if not (v > 0) then
		return NONE
	end
	return w + d / v
end

-- The soonest any opponent of `team` could be at (x, y).
local function soonest_at(state, team, x, y)
	local players = state.players
	local theirs = hide.squad(state, 3 - team)
	local soonest = huge
	for i = 1, #theirs do
		local t = time_to(state, players[theirs[i]], x, y)
		if t < soonest then
			soonest = t
		end
	end
	local kid = state.fixture.keepers[3 - team]
	if kid ~= nil and kid ~= 0 then
		local t = time_to(state, players[kid], x, y)
		if t < soonest then
			soonest = t
		end
	end
	return soonest
end

-- Could any opponent of `team` be on the laid ball by tick `last`?
local function cut_out(state, team, last)
	local players = state.players
	local tall = state.cfg.player.body_height
	local theirs = hide.squad(state, 3 - team)
	for i = 1, #theirs do
		local o = players[theirs[i]]
		local id = o.id
		if first_on(o.x, o.y, B.v[id], B.wait[id], race.reach_of(state, o), B.cool[id], tall, last) ~= NONE then
			return true
		end
	end
	local kid = state.fixture.keepers[3 - team]
	if kid ~= nil and kid ~= 0 then
		local k = players[kid]
		if first_on(k.x, k.y, B.v[kid], 0, race.reach_of(state, k), 0, huge, last) ~= NONE then
			return true
		end
	end
	return false
end

-- Fly THE THROWS HE HAS (see the header) from keeper p's hands: paces
-- s_lo .. s_hi, softest first, and at each the rises from the flat throw
-- (up for `flat` seconds) to the one up for `hang`. Returns how many
-- (f = 1 .. that, pace by pace).
local function throws(state, p, side, z0, s_lo, s_hi, flat, hang, g, margin)
	local nf = 0
	for s = 0, SPEEDS - 1 do
		local vh = s_lo
		if SPEEDS > 1 then
			vh = s_lo + (s_hi - s_lo) * s / (SPEEDS - 1)
		end
		for a = 0, AIRS - 1 do
			local t1 = flat
			if AIRS > 1 then
				t1 = flat + (hang - flat) * a / (AIRS - 1)
			end
			-- up for t1 before it comes down: z0 + vz t1 - g t1^2 / 2 = 0
			local vz = 0
			if t1 > 0 then
				vz = (0.5 * g * t1 * t1 - z0) / t1
			end
			nf = nf + 1
			fly(state, nf, p.x, p.y, z0, side, vh, vz, margin)
		end
	end
	return nf
end

-- THE SHARP THROW (see the header): its pace along the grass to a man d
-- metres away, or nil when there is none (keeper.throw_sharp_range absent,
-- 0 or short of him; no `pass` section).
local function sharp_pace(state, d)
	local range = state.cfg.keeper.throw_sharp_range
	if type(range) ~= "number" or not (range > 0) or not (d <= range) or state.cfg.pass == nil then
		return nil
	end
	local n = seek.pace_table(state, ps, pv)
	return (seek.pace(state, d, ps, pv, n))
end

--- The throw of keeper p (on his feet, holding the ball, defending the goal
-- on side `side`) to a team-mate: the man it is for, the unit way it leaves
-- on (ux, uy) and its velocity (vh along the ground, vz up); nil when no
-- throw to a man is on (see the header). kr: his body radius (the ball
-- leaves his hands that far along the way), z0: the height it leaves at.
function M.pick(state, p, side, kr, z0)
	local cfg = state.cfg
	local kc = cfg.keeper
	local players = state.players
	local dt = state.dt
	local g = pos(cfg.ball.gravity)
	local lo, hi = pos(kc.throw_man_min), pos(kc.throw_man_max)
	local s_lo, s_hi = pos(kc.throw_man_speed_min), pos(kc.throw_man_speed_max)
	if s_hi < s_lo then
		s_hi = s_lo
	end
	local margin = whole(kc.throw_man_margin_ticks)
	local room_cap = pos(kc.throw_man_room_ticks)
	local gh = cfg.dribble.gather_height
	local tall = cfg.player.body_height
	local body = cfg.player.body_radius + cfg.ball.radius
	local edge = cfg.through and cfg.through.edge or 0
	if not (s_lo > 0) or not (hi > 0) or not (g > 0) then
		return nil
	end
	-- the time a flat throw (no rise) takes to drop from his hands, and the
	-- longest any stays up
	local flat = sqrt(2 * z0 / g)
	local hang = pos(kc.throw_man_hang)
	if hang < flat then
		hang = flat
	end
	race.bodies(state, B)

	-- the throws he has
	local nf = throws(state, p, side, z0, s_lo, s_hi, flat, hang, g, margin)

	local lead = seek.leads(state) -- (plan 47: pass.lead 0 throws to where he is)
	-- his men, lowest id first (so a tie goes to the first found)
	local mine = hide.squad(state, p.team)
	local nm = #mine
	for i = 1, nm do
		local id = mine[i]
		local j = i - 1
		while j >= 1 and ids[j] > id do
			ids[j + 1] = ids[j]
			j = j - 1
		end
		ids[j + 1] = id
	end
	local best_q, best_room = nil, -huge
	local bux, buy, bvh, bvz, blow = 0, 0, 0, 0, false
	local sf = nf + 1 -- (THE SHARP THROW's slot)
	for i = 1, nm do
		if best_room >= room_cap then
			break -- nobody after him can have more room (a tie goes to him)
		end
		local q = players[ids[i]]
		local qr = race.reach_of(state, q)
		-- where he is going, and how far he can get that way inside the lines
		local rv = 0
		if lead then
			rv = sqrt(q.vx * q.vx + q.vy * q.vy)
		end
		local rx, ry, room = 0, 0, 0
		local rounds = 1
		local skip = false
		if rv > 0 then
			rx, ry = q.vx / rv, q.vy / rv
			room = through.room(state, q.x, q.y, rx, ry, edge)
			rounds = 2
		else
			-- standing: the most room he could have (no throw gets there
			-- sooner than at the hardest pace in a straight line) is no more
			-- than a man found already has
			local dx, dy = q.x - p.x, q.y - p.y
			local at_min = (sqrt(dx * dx + dy * dy) - kr - qr) / (s_hi * dt)
			local most = soonest_at(state, p.team, q.x, q.y) - at_min
			if most > room_cap then
				most = room_cap
			end
			skip = most <= best_room
		end
		local f = 1
		if skip then
			f = nf + 1
		end
		if not skip and not lead then
			-- THE SHARP THROW to his feet where he is, if he is in its range
			-- and it is good for him; else the throws he has, as before
			local dx0, dy0 = q.x - p.x, q.y - p.y
			local d0 = sqrt(dx0 * dx0 + dy0 * dy0)
			local d = d0 - kr
			local sp = (d0 > kr and d >= lo and d <= hi) and sharp_pace(state, d) or nil
			if sp ~= nil then
				fly(state, sf, p.x, p.y, 0, side, sp, 0, margin)
				local at = arrives(sf, d, qr, body, gh, tall)
				if at ~= NONE then
					local n = at + margin
					if n > tn[sf] then
						n = tn[sf]
					end
					local ux, uy = dx0 / d0, dy0 / d0
					lay(sf, p.x + ux * kr, p.y + uy * kr, ux, uy, n)
					if not blocked_by_mate(state, p.team, q, at) and not cut_out(state, p.team, n) then
						f = nf + 1 -- (the throws he has are not looked at)
						local free = soonest_at(state, p.team, q.x, q.y) - at
						if free > room_cap then
							free = room_cap
						end
						if free > best_room or (free == best_room and q.id < best_q.id) then
							best_q, best_room = q, free
							bux, buy, bvh, bvz, blow = ux, uy, sp, 0, true
						end
					end
				end
			end
		end
		while f <= nf do
			local tx, ty = q.x, q.y
			local good = false
			for round = 1, rounds do
				local dx0, dy0 = tx - p.x, ty - p.y
				local d0 = sqrt(dx0 * dx0 + dy0 * dy0)
				if not (d0 > kr) then
					break
				end
				local ux, uy = dx0 / d0, dy0 / d0
				local d = d0 - kr
				if d < lo or d > hi then
					break
				end
				local at = arrives(f, d, qr, body, gh, tall)
				if at == NONE then
					break
				end
				if round < rounds then
					-- where his run takes him by then
					local run = rv * dt * at
					if run > room then
						run = room
					end
					tx, ty = q.x + rx * run, q.y + ry * run
				else
					local base = (f - 1) * MOST
					if tb[base + at] <= 1 then
						local n = at + margin
						if n > tn[f] then
							n = tn[f]
						end
						local x0, y0 = p.x + ux * kr, p.y + uy * kr
						lay(f, x0, y0, ux, uy, n)
						if not blocked_by_mate(state, p.team, q, at) and not cut_out(state, p.team, n) then
							good = true
							local free = soonest_at(state, p.team, tx, ty) - at
							if free > room_cap then
								free = room_cap
							end
							if free > best_room or (free == best_room and q.id < best_q.id) then
								best_q, best_room = q, free
								bux, buy, bvh, bvz, blow = ux, uy, tvh[f], tvz[f], false
							end
						end
					end
				end
			end
			if good then
				break -- the softest good throw to him
			end
			f = f + 1
		end
	end
	if best_q == nil then
		return nil
	end
	return best_q, bux, buy, bvh, bvz, blow
end

--- THE THROW IS YOURS (plan 60, fixture.keeper_yours; keeper.lua THE
-- KEEPER'S BALL IS YOURS): the throw of keeper p, facing the unit way
-- (fx, fy), to the team-mate that way. Returns as M.pick does, or nil with
-- nobody that way.
--   * WHO. As the tap pass finds its man (match/sim/seek.lua): of his
--     outfield team-mates in the match within keeper.throw_man_max, the one
--     in the funnel of his facing (pass.arc; of several the nearest, a man
--     off to the side counting as further), or, with nobody there, the one
--     nearest his facing by angle in the half in front of him
--     (pass.arc_wide). Ties: the nearer, then the lowest id. Nobody that
--     way within his longest throw: the same look at any distance (the
--     throw falls short and the man comes to it).
--   * THE THROW. To his feet where he is: of the throws he has that get
--     there low, after no more than one bounce and without hitting another
--     team-mate's body, the softest of at least keeper.throw_yours_speed
--     (then the lowest); none that firm, the firmest that does; none at
--     all, his hardest, highest throw that way. Opponents are not weighed:
--     the choice is the person's.
function M.to(state, p, side, kr, z0, fx, fy)
	local cfg = state.cfg
	local kc = cfg.keeper
	local pc = cfg.pass
	local players = state.players
	local g = pos(cfg.ball.gravity)
	local hi = pos(kc.throw_man_max)
	local s_lo, s_hi = pos(kc.throw_man_speed_min), pos(kc.throw_man_speed_max)
	if s_hi < s_lo then
		s_hi = s_lo
	end
	if pc == nil or not (pc.arc > 0) or not (s_lo > 0) or not (hi > 0) or not (g > 0) then
		return nil
	end
	local arc = pc.arc
	local share = 1 - arc
	local wshare = 2 -- (no wide look)
	if pc.arc_wide ~= nil and pc.arc_wide > arc then
		wshare = 1 - pc.arc_wide
	end
	-- his men, lowest id first (so a tie goes to the first found)
	local mine = hide.squad(state, p.team)
	local nm = #mine
	for i = 1, nm do
		local id = mine[i]
		local j = i - 1
		while j >= 1 and ids[j] > id do
			ids[j + 1] = ids[j]
			j = j - 1
		end
		ids[j + 1] = id
	end
	-- within his longest throw first; nobody that way, then any distance
	local q = nil
	local far2 = hi * hi
	for _ = 1, 2 do
		local best = huge
		local wdot, wd, wq = -2, 0, nil
		for i = 1, nm do
			local o = players[ids[i]]
			local dx, dy = o.x - p.x, o.y - p.y
			local d2 = dx * dx + dy * dy
			if d2 > kr * kr and d2 <= far2 then
				local d = sqrt(d2)
				local dot = (dx * fx + dy * fy) / d
				if dot >= share then
					local score = d * (1 + (1 - dot) / arc)
					if score < best then
						best, q = score, o
					end
				elseif dot >= wshare and (dot > wdot or (dot == wdot and d < wd)) then
					wdot, wd, wq = dot, d, o
				end
			end
		end
		if q == nil then
			q = wq
		end
		if q ~= nil then
			break
		end
		far2 = huge
	end
	if q == nil then
		return nil
	end

	local dx0, dy0 = q.x - p.x, q.y - p.y
	local d0 = sqrt(dx0 * dx0 + dy0 * dy0)
	local ux, uy = dx0 / d0, dy0 / d0
	local d = d0 - kr
	-- THE SHARP THROW (see the header): to his feet where he is, if he is in
	-- its range (the man the person points at: opponents are not weighed)
	local sp = sharp_pace(state, d)
	if sp ~= nil then
		return q, ux, uy, sp, 0, true
	end
	local flat = sqrt(2 * z0 / g)
	local hang = pos(kc.throw_man_hang)
	if hang < flat then
		hang = flat
	end
	local nf = throws(state, p, side, z0, s_lo, s_hi, flat, hang, g, 0)
	local x0, y0 = p.x + ux * kr, p.y + uy * kr
	local qr = race.reach_of(state, q)
	local gh = cfg.dribble.gather_height
	local tall = cfg.player.body_height
	local body = cfg.player.body_radius + cfg.ball.radius
	local least = pos(kc.throw_yours_speed or 0)
	local f = 0
	for i = 1, nf do
		local at = arrives(i, d, qr, body, gh, tall)
		if at ~= NONE and tb[(i - 1) * MOST + at] <= 1 then
			lay(i, x0, y0, ux, uy, at)
			if not blocked_by_mate(state, p.team, q, at) then
				f = i -- (paces rise with i: the firmest so far)
				if tvh[i] >= least then
					break
				end
			end
		end
	end
	if f == 0 then
		f = nf
	end
	return q, ux, uy, tvh[f], tvz[f], false
end

return M
