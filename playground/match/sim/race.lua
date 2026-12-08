-- match/sim/race.lua
-- Who gets to a ball rolling along the grass first: the one implementation
-- shared by perception (match/sim/perceive.lua: the carrier's lines, his
-- through balls and high balls, the free ball's meets) and the through ball
-- itself (match/sim/through.lua: which line into space a low through ball
-- is played along, and how hard), so the brain's view of a ball and the
-- ball the sim strikes are judged by the same rules. Team match only:
-- everything here reads state.fixture (squads, keepers, the lines).
--
-- Moved here unchanged from perceive.lua (the race) and seek.lua (the pace
-- table), so neither has a second copy that could disagree:
--   * BODIES (M.bodies): each player's pace a tick, the ticks before he can
--     move (a man watching his own kick) and before he may touch the ball
--     (his touch cooldown; the taker of a throw-in or corner, NONE until
--     somebody else has touched it), as perception keeps them (P.v, P.wait,
--     P.cool).
--   * THE SCAN (M.load, M.load_sides): the players a ball is judged
--     against, in a fixed order (the striker's team-mates, then the
--     opponents, then their keeper), in the arrays M.sid .. M.sh.
--   * THE RACE (M.judge): along a line from a point, rolling as a table
--     says, the first of the team-mates and the first of the opponents who
--     can be on it, and when it would reach the edge of play.
--     A scan entry may carry a smaller reach while the ball goes fast (sk,
--     sq: A PASS RUNS ON PAST HIM, M.cut, dribble.lua); only perception
--     sets it, so the sim's own aims are judged by the gather zone as ever.
--     sk -1 is A PASS IS NEVER CUT OUT (fixture.no_cut_out, dribble.lua):
--     he cannot have it at all while it goes at sq metres a tick or more,
--     or is in the air, before table tick M.pass_most (it is a pass); once
--     it is a loose ball, his gather zone as ever.
--     sk -2 is the same rule with fixture.ball_through_men 0 (AT HIS FEET IT
--     IS HIS, dribble.lua): while it is a pass he does not go for it, but
--     it is his where its path comes within his reach of where he stands.
--   * THE PACE TABLE (M.pace_table): a ball rolling along the grass from a
--     top pace, as ball.step slows it; any slower ball is the same ball from
--     the tick it is that slow (M.index_of_speed).

local ball = require("match.sim.ball")
local player = require("match.sim.player")
local pitch = require("match.sim.pitch")
local hide = require("match.sim.hide")
local attrs = require("match.sim.attrs")
local slide = require("match.sim.slide")
local back_pass = require("match.sim.back_pass")

local M = {}

--- Ticks meaning never / not known (perceive.NONE).
M.NONE = 9999
local NONE = M.NONE

local K8 = math.sqrt(2) - 1
local floor = math.floor
local huge = math.huge
local sqrt = math.sqrt

local function whole(v, lo)
	if not (v >= lo) or v == huge then
		return lo
	end
	return floor(v)
end

--- Path length of an 8-way run across the gap (dx, dy).
local function d8(dx, dy)
	if dx < 0 then
		dx = -dx
	end
	if dy < 0 then
		dy = -dy
	end
	if dx > dy then
		return dx + K8 * dy
	end
	return dy + K8 * dx
end
M.d8 = d8

--- THE EDGE OF PLAY (perceive.edges, which is this). With fixture.lines
-- live (plan 33) the ball is out the moment the whole of it is over a
-- touchline, or over the goal line outside the goal at a net end, on the
-- ground or in the air, exactly as fixture.lua (out_of_play) calls it: its
-- centre beyond `ey` across, or beyond `xn` at the -x end / `xp` at the +x
-- end (the edge a goal is given at, plus the ball's radius). A wall or
-- railing end stays a wall (math.huge there: the ball comes back off it).
-- Returns on (false with the lines off: then the edges are the walls, as
-- before), ey, xn, xp.
function M.edges(state)
	local fc = state.cfg.fixture
	if fc == nil or whole(fc.lines, 0) < 1 then
		return false, huge, huge, huge
	end
	local geom = state.geom
	local r = state.cfg.ball.radius
	local half_line = geom.line_width * 0.5
	if not (half_line > 0) then
		half_line = 0
	end
	local ey = geom.half_width + half_line + r
	local g1, g2 = geom.goals[1], geom.goals[2]
	local xn, xp = huge, huge
	if g1.kind == pitch.NET then
		xn = g1.plane + r
	end
	if g2.kind == pitch.NET then
		xp = g2.plane + r
	end
	return true, ey, xn, xp
end

--- Where a ball rolling or flying along the pitch stops counting (the lines
-- of the carrier's passes, through balls and throws): across, and at the
-- -x and +x ends. Live lines: the edge of play (M.edges; a wall end, the end
-- line as before). Lines off: the walls across, the end lines, as before.
function M.limits(state)
	local geom = state.geom
	local r = state.cfg.ball.radius
	local on, ey, xn, xp = M.edges(state)
	local lx = geom.half_length - r
	if not on then
		return geom.wall_y - r, lx, lx
	end
	if xn == huge then
		xn = lx
	end
	if xp == huge then
		xp = lx
	end
	return ey, xn, xp
end

--- Reach (m) within which player p gets to a free ball.
function M.reach_of(state, p)
	local cfg = state.cfg
	if p.role == "keeper" and not back_pass.on(state, p) then -- (with the ball at his feet: an outfield man's reach, plan 82 B)
		return cfg.keeper.body_radius + cfg.keeper.loose_reach
	end
	return cfg.dribble.gather_radius
end
local reach_of = M.reach_of

--- A PASS RUNS ON PAST HIM (dribble.lua, fixture.intercept_radius): the
-- reach (m) within which an outfield man of the side that did NOT strike a
-- ball moving at fixture.intercept_speed (m/s) or more takes it, and that
-- speed; nil when the rule is off (no fixture section, the radius 0), as
-- dribble.lua's cut_zone. Never more than dribble.gather_radius.
function M.cut(state)
	local cfg = state.cfg
	local fc = cfg.fixture
	if fc == nil then
		return nil
	end
	local r = fc.intercept_radius
	if type(r) ~= "number" or r <= 0 then
		return nil
	end
	if r > cfg.dribble.gather_radius then
		r = cfg.dribble.gather_radius
	end
	return r, fc.intercept_speed or 0
end

--- BODIES: B.v[i] (pace, m a tick; the man on the ball his carrying pace),
-- B.wait[i] (ticks before he can move: watching his kick, or lying
-- floored by the keeper, plan 65, or down in a sliding tackle, plan 77, or
-- in a header or a volley, plan 81),
-- B.cool[i] (ticks before he may touch
-- the ball) for every player, from the state as it is now.
function M.bodies(state, B)
	local players = state.players
	local cfg = state.cfg
	local kc = cfg.keeper
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and not back_pass.on(state, p) then -- (a keeper playing the ball with his feet is an outfield man's body: plan 82 B)
			B.v[i] = attrs.rated(cfg, p.attrs, "speed", kc.feet_speed_1, kc.feet_speed_10) * state.dt -- his pace on his feet (keeper.lua, his speed rating)
			B.wait[i] = 0
			B.cool[i] = 0
		else
			B.v[i] = player.pace(state, p) * state.dt -- (the man on the ball: his carrying pace)
			B.wait[i] = p.watch_ticks + (p.floored or 0) + slide.left(state, p) + player.head_left(cfg, p) -- (and in a sliding tackle: until he is up, plan 77; in a header or a volley, plan 81)
			B.cool[i] = p.touch_cooldown
		end
	end
	local fx = state.fixture
	local lock = fx.lock
	if lock ~= nil and lock ~= 0 and players[lock] ~= nil then
		-- the taker of a throw-in or corner may not play the ball again until
		-- someone else has touched it (restart.lua, rule 20)
		B.cool[lock] = NONE
	end
end

-- THE SCAN: scratch, rewritten before every read, never carried between
-- calls (sh: the highest a ball can be for him to take it; sk, sq: his
-- reach while the ball goes at least sq metres a tick, 0 = his reach at
-- any pace: M.load sets 0, only perception sets it, A PASS RUNS ON PAST
-- HIM, perceive.lua).
local sid, sx, sy, sv, sw, sr, sc, sh = {}, {}, {}, {}, {}, {}, {}, {}
local sk, sq = {}, {}
M.sid, M.sx, M.sy, M.sv, M.sw, M.sr, M.sc, M.sh = sid, sx, sy, sv, sw, sr, sc, sh
M.sk, M.sq = sk, sq
--- A PASS IS NEVER CUT OUT (scratch, set with sk -1 by perception before
-- a judge): the table tick from which a pass is over whatever its pace
-- (fixture.pass_max_ticks), NONE = never.
M.pass_most = NONE
--- AT HIS FEET IT IS HIS (sk -2; set by perception with the scan): the
-- reach of a man who stands while a pass goes at stand_q metres a tick or
-- more (0 = his own reach at any pace), and the ticks of its way looked
-- back over (the scan's stride); stand_run: the ticks of running that
-- still count for him (fixture.pass_stride_ticks).
M.stand_r, M.stand_q, M.stand_back, M.stand_run = 0, 0, 1, 0

--- Fill the scan arrays from n + 1 on with the players of `squad` (ids),
-- less `skip`, their bodies from B (M.bodies). Returns the count.
function M.load(state, B, squad, skip, n)
	local players = state.players
	for i = 1, #squad do
		local p = players[squad[i]]
		if p.id ~= skip then
			n = n + 1
			sid[n], sx[n], sy[n], sv[n], sw[n], sr[n], sc[n] = p.id, p.x, p.y, B.v[p.id], B.wait[p.id], reach_of(state, p), B.cool[p.id]
			sh[n] = state.cfg.dribble.gather_height
			sk[n], sq[n] = 0, 0
		end
	end
	return n
end

--- Load the scan arrays for a ball played by cp: his team-mates first
-- (1..nm), then the opponents and their keeper (nm+1..n). Returns nm, n.
function M.load_sides(state, B, cp)
	local fx = state.fixture
	local team = cp.team
	local nm = M.load(state, B, hide.squad(state, team), cp.id, 0)
	local n = M.load(state, B, hide.squad(state, 3 - team), 0, nm)
	-- a ball in the air: a team-mate must take it (low enough to gather), an
	-- opponent only has to get his body in its way
	local tall = state.cfg.player.body_height
	for j = nm + 1, n do
		sh[j] = tall
	end
	local k_id = fx.keepers[3 - team]
	if k_id ~= 0 then
		local k = state.players[k_id]
		n = n + 1
		sid[n], sx[n], sy[n], sv[n], sw[n], sr[n], sc[n] = k.id, k.x, k.y, B.v[k.id], 0, reach_of(state, k), 0
		sh[n] = huge -- a keeper takes it in his hands at any height
		sk[n], sq[n] = 0, 0
	end
	return nm, n
end

-- A tap struck from (bx, by) along the unit way (ux, uy), rolling as the
-- table ps[0..pn] says (ps[k] = where it is k + lead ticks from now): the
-- first of the loaded team-mates (scan 1..nm) and of the loaded opponents
-- (nm+1..n) to get to it, by the rules of the carrier's lines (see
-- perceive.lua's header), and when it reaches a wall or an end line (lim_x,
-- lim_y). Returns bm, bmk, bo, bok, kw as table ticks (NONE = never).
-- Can a scan player (at x, y; pace v a tick; wait w; reach rr; cooldown
-- cl; highest ball hh) be on a ball struck from (bx, by) along (ux, uy) at
-- table tick k (where it is k + lead ticks from now; zs its height, nil =
-- on the grass)? (judge) ck > 0: his reach is ck while the ball goes at
-- least cq metres a tick there (sk, sq).
local function can_at(k, bx, by, ux, uy, ps, lead, x, y, v, w, rr, cl, hh, zs, base, p0, ck, cq)
	if k + lead < cl then
		return false
	end
	if zs ~= nil and zs[k] > hh then
		return false -- over his head: he cannot take it there
	end
	if ck ~= 0 then
		local nx = ps[base + k + 1]
		local fast = nx ~= nil and nx - ps[base + k] >= cq
		if ck < 0 then
			-- A PASS IS NEVER CUT OUT (sk -1): not his while it is a pass, on
			-- its way at cq or more, or still in the air, until M.pass_most
			if k < M.pass_most and (fast or (zs ~= nil and zs[k] > 0)) then
				if ck > -2 then
					return false
				end
				-- AT HIS FEET IT IS HIS (sk -2): he does not go for it, but
				-- where he stands a pass that comes to him is his: its path
				-- within his reach of him (the smaller reach M.stand_r while
				-- it goes at M.stand_q or more). Looked at over the last
				-- M.stand_back ticks of its way, so a scan that strides
				-- cannot step over him.
				local e = rr
				if M.stand_r > 0 and nx ~= nil and nx - ps[base + k] >= M.stand_q then
					e = M.stand_r
				end
				-- (a man already running, the one closing on the passer most
				-- of all, is not where he stood a moment later: his first
				-- M.stand_run ticks of running count)
				local run = k + lead - w
				if run > M.stand_run then
					run = M.stand_run
				end
				if run > 0 then
					e = e + run * v
				end
				local tx, ty = x - bx, y - by
				local off = tx * uy - ty * ux
				local half = e * e - off * off
				if half < 0 then
					return false -- its line does not come to him
				end
				half = sqrt(half)
				local along = tx * ux + ty * uy
				local at = ps[base + k] - p0
				local kb = k - M.stand_back
				if kb < 0 then
					kb = 0
				end
				return at >= along - half and ps[base + kb] - p0 <= along + half
			end
		elseif fast then
			rr = ck -- a pass running on past him (sk)
		end
	end
	local at = ps[base + k] - p0
	local d = d8(bx + ux * at - x, by + uy * at - y) - rr
	local avail = k + lead - w
	return d <= 0 and avail >= 0 or d <= avail * v
end

--- When a ball struck from (bx, by) along (ux, uy), rolling as the table
-- says (ps[base + k] - p0 at table tick k, k = 0..pn), first reaches a wall
-- or an end line (lim_y across, lim_xn / lim_xp at the -x / +x end): kw
-- (NONE = it stops first) and the last table tick to look at (kw, or pn).
function M.wall_tick(bx, by, ux, uy, ps, pn, lim_y, lim_xn, lim_xp, base, p0)
	-- how far it can roll before a wall or an end line (the lines live: before
	-- it is out of play)
	local room = huge
	if ux > 0 then
		room = (lim_xp - bx) / ux
	elseif ux < 0 then
		room = (-lim_xn - bx) / ux
	end
	if uy > 0 then
		local ry = (lim_y - by) / uy
		if ry < room then
			room = ry
		end
	elseif uy < 0 then
		local ry = (-lim_y - by) / uy
		if ry < room then
			room = ry
		end
	end
	if room < 0 then
		room = 0
	end
	local kw = NONE
	local last = pn
	if base == 0 then
		for k = 0, pn do
			if ps[k] >= room then
				kw, last = k, k
				break
			end
		end
	elseif ps[base + pn] - p0 >= room then
		-- the pace table climbs strictly: the first tick there, halving
		local lo, hi = -1, pn -- not there at lo (or before 0), there at hi
		while hi - lo > 1 do
			local mid = floor((lo + hi) / 2)
			if ps[base + mid] - p0 >= room then
				hi = mid
			else
				lo = mid
			end
		end
		kw, last = hi, hi
	end
	return kw, last
end

--- THE RACE (see the block above can_at). The table may be read from tick
-- `base` on (ps[base + k] - ps[base] is where it is k + lead ticks from
-- now; pn counts from there): a ball struck at a pace below the table's top
-- reads it from where its pace is. `only` (a scan index, 0 = all, -1 =
-- none) is the one team-mate who counts: the man a ball is for. `till`
-- (nil = no limit): the opponents are only looked for before that table
-- tick (none found by then: bok = NONE).
function M.judge(bx, by, ux, uy, ps, pn, lead, step, slack, nm, n, lim_y, lim_xn, lim_xp, zs, base, only, till)
	base = base or 0
	only = only or 0
	local p0 = 0
	if base ~= 0 then
		p0 = ps[base]
	end
	local kw, last = M.wall_tick(bx, by, ux, uy, ps, pn, lim_y, lim_xn, lim_xp, base, p0)
	-- the first of each side to get to it, scanning each only as far as
	-- the best found so far
	local bm, bmk, bo, bok = 0, NONE, 0, NONE
	-- (with `only`, of the team-mates just him: the scan starts at nm, which
	-- stands for him)
	local j0 = 1
	if only > 0 then
		j0 = nm
	elseif only < 0 then
		j0 = nm + 1 -- (no team-mate at all)
	end
	for jj = j0, n do
		local j = jj
		if only > 0 and jj == nm then
			j = only
		end
		local x, y, v, w, rr, cl, hh = sx[j], sy[j], sv[j], sw[j], sr[j], sc[j], sh[j]
		local ck, cq = sk[j], sq[j]
		local mate = j <= nm
		if mate then
			w = w + slack -- he must be there that much before the ball
		end
		local best = mate and bmk or bok
		local far = false
		if till ~= nil and not mate then
			if till < best then
				best = till
			end
			-- (a quick look: if he cannot get near the part of its way it
			-- covers before then, he is not on it before then at all)
			local kt = best
			if kt > last then
				kt = last
			end
			kt = floor(kt)
			if kt >= 0 then
				local a1 = ps[base + kt] - p0
				local tx, ty = x - bx, y - by
				local along = tx * ux + ty * uy
				if along < 0 then
					along = 0
				elseif along > a1 then
					along = a1
				end
				local ex, ey = tx - ux * along, ty - uy * along
				local gap = sqrt(ex * ex + ey * ey) - rr
				local avail = best + lead - w
				if gap > 0 and (avail <= 0 or gap > avail * v) then
					far = true
				end
			end
		end
		local found = NONE
		-- he cannot be on its line at all before k0 (his straight-line
		-- distance to the line, at his pace: an 8-way run is never shorter),
		-- so the scan starts there
		local k = 0
		if v > 0 then
			local px, py = x - bx, y - by
			local off = px * uy - py * ux
			if off < 0 then
				off = -off
			end
			local k0 = (off - rr) / v + w - lead
			if k0 > 0 then
				k = floor(k0)
			end
		end
		if far then
			k = last + 1 -- (nothing to look at)
		end
		local prev = k - 1
		while k <= last and k < best do
			if can_at(k, bx, by, ux, uy, ps, lead, x, y, v, w, rr, cl, hh, zs, base, p0, ck, cq) then
				while k - 1 > prev and can_at(k - 1, bx, by, ux, uy, ps, lead, x, y, v, w, rr, cl, hh, zs, base, p0, ck, cq) do
					k = k - 1
				end
				found = k
				break
			end
			prev = k
			k = k + step
		end
		if not far and found == NONE and last > prev and last < best and can_at(last, bx, by, ux, uy, ps, lead, x, y, v, w, rr, cl, hh, zs, base, p0, ck, cq) then
			k = last
			while k - 1 > prev and can_at(k - 1, bx, by, ux, uy, ps, lead, x, y, v, w, rr, cl, hh, zs, base, p0, ck, cq) do
				k = k - 1
			end
			found = k
		end
		if not far and found == NONE and kw == NONE then
			-- lying still where it stopped: whenever he gets there
			local at = ps[base + pn] - p0
			local d = d8(bx + ux * at - x, by + uy * at - y) - rr
			local t = w - lead
			if d > 0 and v > 0 then
				t = t + d / v
			elseif d > 0 then
				t = NONE
			end
			if t < cl - lead then
				t = cl - lead
			end
			if t < pn then
				t = pn
			end
			if t < best then
				found = t
			end
		end
		if found < best then
			if mate then
				bm, bmk = sid[j], found
			else
				bo, bok = sid[j], found
			end
		end
	end
	return bm, bmk, bo, bok, kw
end

-- Is the ball his at table tick k (M.run_meet)? He is at the point (px, py)
-- from `there` ticks from now; before that on his way from (x, y) (off at w,
-- ve a tick along the straight line of length len, (dx, dy)).
local function has_at(k, bx, by, ux, uy, ps, lead, base, p0, x, y, dx, dy, len, ve, v, w, rr, px, py, there)
	local at = ps[base + k] - p0
	local cx, cy = bx + ux * at, by + uy * at
	local t = k + lead -- ticks from now
	if t >= there then
		-- at the point: waiting for it, or after it from there
		local d = d8(cx - px, cy - py) - rr
		return d <= 0 or d <= (t - there) * v
	end
	-- on his way (or not yet off): where he is then
	local hx, hy = x, y
	if t > w and len > 0 then
		local f = (t - w) * ve / len
		hx, hy = x + dx * f, y + dy * f
	end
	return d8(cx - hx, cy - hy) <= rr
end

--- THE RUN ONTO IT: a man who runs for the point (px, py) a ball is
-- played to (the low through ball's man, through.lua). He sets off from
-- (x, y) after w ticks (his wait, and any slack), at v a tick (an 8-way
-- run: along the straight line at the pace that covers d8 in its time),
-- and stops there. The ball is struck from (bx, by) along (ux, uy), table
-- tick k where it is k + lead ticks from now (ps[base + k] - ps[base], k =
-- 0..pn; it reaches a wall or end line at kw, race.wall_tick). Returns the
-- first table tick he has it (NONE = never): on his way, the first tick it
-- is within his reach rr of him (a ball going past him in his stride);
-- once at the point, as M.judge has a man waiting there (it comes to him,
-- or he chases it from there); a ball lying still, whenever he gets to it.
-- Never before his cooldown cl is out. Looked at every `step` ticks, then
-- back over the ticks the stride skipped (a ball in his reach is there for
-- several ticks: gather_radius is far wider than a tick of the ball).
function M.run_meet(bx, by, ux, uy, ps, pn, lead, base, kw, x, y, v, w, rr, cl, px, py, step)
	local p0 = 0
	if base ~= 0 then
		p0 = ps[base]
	end
	local last = pn
	if kw < NONE then
		last = kw
	end
	local dx, dy = px - x, py - y
	local len = sqrt(dx * dx + dy * dy)
	local path = d8(dx, dy)
	local ve = 0 -- his pace along the straight line, a tick
	if path > 0 and v > 0 then
		ve = v * len / path
	end
	local there = huge -- ticks from now he is at the point
	if len <= 0 then
		there = w
	elseif v > 0 then
		there = w + path / v
	end
	local k = 0
	if cl - lead > k then
		k = cl - lead
		local f = floor(k)
		if f < k then
			k = f + 1
		end
	end
	if not (step >= 1) then
		step = 1
	end
	local first = k
	local prev = k - 1
	while k <= last do
		if has_at(k, bx, by, ux, uy, ps, lead, base, p0, x, y, dx, dy, len, ve, v, w, rr, px, py, there) then
			while k - 1 > prev and has_at(k - 1, bx, by, ux, uy, ps, lead, base, p0, x, y, dx, dy, len, ve, v, w, rr, px, py, there) do
				k = k - 1
			end
			return k
		end
		prev = k
		k = k + step
	end
	if last > prev and last >= first and has_at(last, bx, by, ux, uy, ps, lead, base, p0, x, y, dx, dy, len, ve, v, w, rr, px, py, there) then
		k = last
		while k - 1 > prev and has_at(k - 1, bx, by, ux, uy, ps, lead, base, p0, x, y, dx, dy, len, ve, v, w, rr, px, py, there) do
			k = k - 1
		end
		return k
	end
	if kw == NONE then
		-- lying still where it stopped: whenever he gets there from the point
		local at = ps[base + pn] - p0
		local d = d8(bx + ux * at - px, by + uy * at - py) - rr
		local t = there - lead
		if d > 0 and v > 0 then
			t = t + d / v
		elseif d > 0 then
			t = NONE
		end
		if t < cl - lead then
			t = cl - lead
		end
		if t < pn then
			t = pn
		end
		return t
	end
	return NONE
end

--- THE PACE TABLE: a ball rolling along the grass from `top` m/s, as
-- ball.step slows it (ball.roll_distance tick by tick): s[k] how far it has
-- gone and v[k] its pace (m/s) k ticks after it was struck, k = 0..n, until
-- it lies still (v[n] is then 0) or `most` ticks. Clears what lies beyond.
-- Returns n. Any slower ball is the same ball from the tick it is that slow.
function M.pace_table(state, top, most, s, v)
	local bc, dt = state.cfg.ball, state.dt
	if not (top > 0) then
		top = 0
	end
	s[0], v[0] = 0, top
	local sp, dist, n = top, 0, 0
	if sp > 0 then
		for k = 1, most do
			local step = ball.roll_distance(bc, sp, dt)
			if not (step > 0) then
				break
			end
			local decel = bc.roll_decel + bc.roll_drag * sp
			if decel < 0 then
				decel = 0
			end
			sp = sp - decel * dt
			dist = dist + step
			n = k
			s[k] = dist
			if not (sp > bc.rest_speed) then
				v[k] = 0
				break
			end
			v[k] = sp
		end
	end
	for k = #s, n + 1, -1 do
		s[k] = nil
	end
	for k = #v, n + 1, -1 do
		v[k] = nil
	end
	return n
end

--- Where in the pace table the ball is going at `sp` m/s: a tick count,
-- with a fraction (0 for sp at or above the top, n at or below its end).
function M.index_of_speed(v, n, sp)
	if not (sp < v[0]) then
		return 0
	end
	if not (sp > v[n]) then
		return n
	end
	local lo, hi = 0, n -- v[lo] >= sp > v[hi]
	while hi - lo > 1 do
		local mid = floor((lo + hi) / 2)
		if v[mid] >= sp then
			lo = mid
		else
			hi = mid
		end
	end
	return lo + (v[lo] - sp) / (v[lo] - v[hi])
end

--- How far the table's ball has gone at fractional tick x (0..n).
function M.dist_at(s, n, x)
	if not (x > 0) then
		return 0
	end
	if not (x < n) then
		return s[n]
	end
	local k = floor(x)
	return s[k] + (x - k) * (s[k + 1] - s[k])
end

--- Its pace at fractional tick x.
function M.speed_at(v, n, x)
	if not (x > 0) then
		return v[0]
	end
	if not (x < n) then
		return v[n]
	end
	local k = floor(x)
	return v[k] + (x - k) * (v[k + 1] - v[k])
end

--- The fractional tick at which the table's ball has gone `d` metres (n if
-- it never does).
function M.index_of_dist(s, n, d)
	if not (d > 0) then
		return 0
	end
	if not (d < s[n]) then
		return n
	end
	local lo, hi = 0, n -- s[lo] <= d < s[hi]
	while hi - lo > 1 do
		local mid = floor((lo + hi) / 2)
		if s[mid] <= d then
			lo = mid
		else
			hi = mid
		end
	end
	return lo + (d - s[lo]) / (s[hi] - s[lo])
end

return M
