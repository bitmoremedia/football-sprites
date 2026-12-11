-- match/sim/brains/a/support.lua
-- Intent "support" (brain a, off the ball): our man has the ball, or our
-- pass is on its way to one of us, so offer him a pass. A tap finds the man
-- in the funnel of the way it is struck and goes to his feet at the pace
-- that gets it there (the sought pass, match/sim/seek.lua), so a man is an
-- option where a ball to his feet would get to him before any opponent can:
-- he looks for such a spot near him, off his marker.
--
-- FROM WHERE. From the ball while our man has it. While our pass (or any
-- loose ball we touched last) is rolling and one of us will get to it
-- first, from the point where our first man will take it (go.lua's choice,
-- or the earliest point): he moves before the ball arrives, as a footballer
-- reads the pass, so the man who receives has options at once. At our
-- throw-in or corner, from where the ball leaves the taker (the spot; a
-- throw from where he stands), and any spot into the pitch counts, not
-- only forward and square ones (a throw is judged as if it were a tap).
--
-- WHO. A man whose place in the shape (shape.lua, the side stepped up) is
-- not more than brain_a.support_behind behind that point: the men ahead of
-- it, and those about level. The rest hold their places behind the ball.
--
-- WHERE. At a look he tries a few spots: where he is, his place in the
-- shape, brain_a.offer_step metres from where he is along each of the 8
-- ways, and the spot he is offering at (if he is). A spot counts when it is
-- forward of or level with the ball (any way at a restart), between
-- support_near (and pass_min_length) and support_far (and pass.range) from
-- it, inside the lines by edge_room, within support_reach of him, not
-- within support_gap of where a team-mate is going, and a tap to his feet
-- there is ON by the carrier's rules, judged roughly (M.safe): struck
-- kick_delay_ticks from now at the pace that gets it to him (seek.pace on
-- perception's pace table), no opponent (outfield or keeper) can get to the
-- point of its way nearest him before the ball passes it, nor to the spot
-- sooner than pass_margin_ticks after the ball, and he takes it
-- wall_margin_ticks before it would go out. So a man next to his marker
-- steps off him. A spot is worth the metres it is up the pitch from the
-- ball, less support_run for each metre he must run to get there; he takes
-- the best (ties to the first tried).
--
-- COMMIT. He keeps his spot between looks, where it is from the ball (it
-- moves with the ball), and at a look only changes it for one better by
-- support_switch metres. A spot in the carrier's lane is moved out of it
-- (shape.clear). Standing, he sets off again once his spot is restart_band
-- away, but at once (arrive_band) while our man is running with the ball:
-- his spot runs away from him as fast as he can run.
--
-- FREEDOM (plan 45 B; brain_a.freedom > 0; at 0 all of the above holds
-- exactly). A man's place in the shape is a reference point, not a post
-- (the owner, 25 Nov 2026: "their starting position is only a referemces
-- point"). How far from it he may go to offer, R, depends on the third the
-- next pass is played from, for our side: free_own in our own third (the
-- shape holds), free_mid in the middle, free_final in their final third,
-- each times freedom. In their final third a man may also offer up to
-- free_back behind the ball (the edge of the box, the ball back out), and
-- men whose places are up to free_back further back than support_behind
-- come up to offer. The men further back still hold their places: some
-- always stay behind the ball. At a look he tries where he is, the 8 steps off it, his place,
-- 8 spots R/2 from his place and 8 spots R from it (the rings only when R
-- is more than offer_step), and the spot he has. A spot counts when it is
-- inside the lines, forward of or level with the ball (or behind it as
-- above), within R + offer_step of his place, between support_near and
-- free_far (support_far at freedom 0; never beyond pass.range) from the
-- ball, within support_reach of him, and not within support_gap of where a
-- team-mate is going. It need not be ON: a man with no free spot goes to
-- the most nearly free one and keeps looking, instead of standing on his
-- place. Its worth, in metres as before: how far it is up the pitch from
-- the ball, less support_run for each metre he must run, plus free_open
-- for each tick a tap to his feet there has to spare over their nearest
-- man by M.safe's tests (M.spare; up to room_ticks either way; the
-- carrier's own risk margin, pass.margin, or back_margin_ticks for a ball
-- back), less free_on when it is not ON by those tests or a team-mate going
-- to a point nearer the ball is in the sought pass's funnel the way to it
-- (the carrier's tap would find him first), plus free_box for a spot in
-- their box while the ball is in their final third. He keeps his spot
-- unless another beats it by support_switch, so nobody jitters; a marker
-- closing on him takes the spare from it and at his next look he moves.
-- Looks stay staggered by squad index (brain.lua). Spots that could not
-- beat the best found even fully free are not judged in full.
--
-- THE LANE (plan 78; brain_a.free_lane > 0, at 0 the above exactly; the
-- owner, 30 Nov 2026: "we need players to try and make them selves
-- available for a pass ... by creating passing angles between the ball ...
-- and the opposition"). Since a pass is never cut out (below) M.spare no
-- longer looks across the ball's way for their outfield men, so a spot
-- straight behind one of them was worth what a spot in the clear is. So in
-- the freedom look: the straight line from where the next pass is played
-- to the spot, and the outfield men of theirs (not their keeper) who stand
-- between the two (along it, past the ball and short of the spot), where
-- they are now. The lane's clearance is how near the line the nearest of
-- them is, up to brain_a.lane_clear (nobody between: fully clear). A spot
-- gains freedom x free_lane metres times clearance / lane_clear, and with
-- one of them nearer the line than lane_block it counts as not on
-- (free_on): he is hidden behind their man. So a man screened by one of
-- theirs steps out to where the man on the ball can see him. (The
-- clearance is show.lua's; FROM WHERE is show.lua's M.from, kept here as
-- M.from.)
--
-- HE SHOWS (show.lua; brain_a.show_step > 0): every tick, in the act, the
-- point he is sent to (his spot, moved with the ball) is moved square to
-- the line from the ball when one of their men stands in it, before it is
-- kept on the pitch and out of our man's way. His spot stays as it was,
-- and he holds the side he stepped to (show.lua HE HOLDS HIS SIDE).
--
-- A PASS RUNS ON PAST HIM (fixture.intercept_radius, race.cut): in M.safe
-- and M.spare an outfield man of theirs gets to the tap only within the
-- intercept radius of its path where it goes at the intercept speed or
-- more (their keeper, and a slower ball, as before).
--
-- A PASS IS NEVER CUT OUT (fixture.no_cut_out, plan 50; perceive.lua THE
-- ARRIVAL): in M.safe and M.spare an outfield man of theirs cannot get to
-- the tap on its way at all, so the test across its way is gone for them,
-- and the test at the spot is THE ARRIVAL: how soon, from where he stands,
-- he can be on our man there (his body on the ball), against the margin
-- counted from when our man has it (not from now). Their keeper as before.
-- So a man may offer where a ball could not have reached him before, as
-- long as he will have time on the ball when it gets there.
--
-- ONSIDE (plan 46 B, keep.lua): while our man has the ball a spot more than
-- his cap up the pitch (brain_a.onside_gap behind our offside line, c.cap)
-- does not count, and the spot he keeps is held to it as the line moves.

local perceive = require("match.sim.perceive")
local dribble = require("match.sim.dribble")
local seek = require("match.sim.seek")
local trig = require("match.sim.trig")
local shape = require("match.sim.brains.a.shape")
local pass = require("match.sim.brains.a.pass")
local hide = require("match.sim.hide")
local restart = require("match.sim.brains.a.restart")
local show = require("match.sim.brains.a.show")

local M = {}

M.NAME = "support"

local race = require("match.sim.race")
local funnel = require("match.sim.funnel")

-- A PASS RUNS ON PAST HIM (fixture.intercept_radius, race.cut): the reach
-- of an outfield man of theirs at the point `at` metres along a tap from
-- our man (the pace table s, v, n): the intercept radius while it goes
-- there at the intercept speed or more, else the gather zone (`reach`).
local function cut_reach(reach, cr, cv, s, v, n, at)
	if cr == nil then
		return reach
	end
	if race.speed_at(v, n, race.index_of_dist(s, n, at)) >= cv then
		return cr
	end
	return reach
end

local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local d8 = perceive.d8
local sqrt = math.sqrt
local floor = math.floor
local FAR = 1e18

-- The worth of a spot found (above shape's DEFAULT, below the run and
-- going for a loose ball or pressing).
M.WORTH = 0.7

--- Where the next pass will be played from (FROM WHERE; show.lua M.from).
M.from = show.from

--- Is a tap from (bx, by) to his feet at (x, y), dist metres away, ON (see
-- WHERE)? Rough: each opponent at the point of the ball's way nearest him.
function M.safe(c, bx, by, x, y, dist)
	local P, cfg, state = c.P, c.cfg, c.state
	local s, v, n = P.ms, P.mv, P.mn
	if not (n > 0) or not (dist > 0) then
		return false
	end
	local ux, uy = (x - bx) / dist, (y - by) / dist
	local lead = floor(state.cfg.perceive.kick_delay_ticks)
	local sp, arrive = seek.pace(state, dist, s, v, n)
	local x0 = seek.index_of_speed(v, n, sp)
	local s0 = seek.dist_at(s, n, x0)
	arrive = arrive + lead
	-- out of play (the walls with the lines off): taken wall_margin_ticks before
	local on, ey, xn, xp = perceive.edges(state)
	if not on then
		ey, xn, xp = state.geom.wall_y, state.geom.half_length, state.geom.half_length
	end
	local room = FAR
	if ux > 0 and xp < FAR then
		room = (xp - bx) / ux
	elseif ux < 0 and xn < FAR then
		room = (-xn - bx) / ux
	end
	if uy ~= 0 then
		local r = ((uy > 0 and ey or -ey) - by) / uy
		if r < room then
			room = r
		end
	end
	if room < FAR and seek.index_of_dist(s, n, s0 + room) - x0 + lead - arrive < cfg.wall_margin_ticks then
		return false
	end
	local reach = state.cfg.dribble.gather_radius
	local margin = cfg.pass_margin_ticks
	local fx = state.fixture
	local squad = hide.squad(state, 3 - c.team) -- (only their keeper while they are out of the match)
	local players = state.players
	local cr, cv = race.cut(state)
	local at_spot = cut_reach(reach, cr, cv, s, v, n, s0 + dist)
	local nocut = dribble.no_cut(state.cfg)
	local contact = perceive.contact_reach(state)
	for j = 1, #squad + 1 do
		local o = players[(j <= #squad) and squad[j] or fx.keepers[3 - c.team]]
		if o ~= nil then
			local keeper = j > #squad
			if nocut and not keeper then
				-- A PASS IS NEVER CUT OUT (see the header): only THE ARRIVAL
				if perceive.time_to(P, o, x, y, contact) < margin then
					return false -- on him as he takes it
				end
			elseif perceive.take_time(P, o, x, y, keeper and reach or at_spot) < arrive + margin then
				return false -- at his feet first, or as he takes it
			end
			local a = (o.x - bx) * ux + (o.y - by) * uy
			if a > 0 and a < dist and (keeper or not nocut) then
				local ka = seek.index_of_dist(s, n, s0 + a) - x0 + lead
				if perceive.take_time(P, o, bx + ux * a, by + uy * a, keeper and reach or cut_reach(reach, cr, cv, s, v, n, s0 + a)) <= ka then
					return false -- across its way before it passes
				end
			end
		end
	end
	return true
end

--- FREEDOM (see the header): how many ticks to spare a tap from (bx, by)
-- to his feet at (x, y), dist metres away, has by M.safe's tests, the
-- least over every test (wall_margin_ticks before a wall, `margin` ticks
-- before any opponent at the spot, before any opponent across its way),
-- and whether it is ON by them (M.safe's verdict exactly, with this
-- margin). -FAR, false when it cannot be judged. Once the spare is below
-- floor_at (at most 0, so the tap is not on) the rest is not looked at: the
-- answer is then below floor_at too.
function M.spare(c, bx, by, x, y, dist, margin, floor_at)
	local P, cfg, state = c.P, c.cfg, c.state
	local s, v, n = P.ms, P.mv, P.mn
	if not (n > 0) or not (dist > 0) then
		return -FAR, false
	end
	local ux, uy = (x - bx) / dist, (y - by) / dist
	local lead = floor(state.cfg.perceive.kick_delay_ticks)
	local sp, arrive = seek.pace(state, dist, s, v, n)
	local x0 = seek.index_of_speed(v, n, sp)
	local s0 = seek.dist_at(s, n, x0)
	arrive = arrive + lead
	local on, ey, xn, xp = perceive.edges(state)
	if not on then
		ey, xn, xp = state.geom.wall_y, state.geom.half_length, state.geom.half_length
	end
	local room = FAR
	if ux > 0 and xp < FAR then
		room = (xp - bx) / ux
	elseif ux < 0 and xn < FAR then
		room = (-xn - bx) / ux
	end
	if uy ~= 0 then
		local r = ((uy > 0 and ey or -ey) - by) / uy
		if r < room then
			room = r
		end
	end
	local spare, ok = FAR, true
	if room < FAR then
		local w = seek.index_of_dist(s, n, s0 + room) - x0 + lead - arrive - cfg.wall_margin_ticks
		if w < 0 then
			ok = false
		end
		spare = w
		if spare < floor_at then
			return spare, false
		end
	end
	local reach = state.cfg.dribble.gather_radius
	local fx = state.fixture
	local squad = hide.squad(state, 3 - c.team)
	local players = state.players
	local cr, cv = race.cut(state)
	local at_spot = cut_reach(reach, cr, cv, s, v, n, s0 + dist)
	local nocut = dribble.no_cut(state.cfg)
	local contact = perceive.contact_reach(state)
	for j = 1, #squad + 1 do
		local o = players[(j <= #squad) and squad[j] or fx.keepers[3 - c.team]]
		if o ~= nil then
			local keeper = j > #squad
			local t
			if nocut and not keeper then
				t = perceive.time_to(P, o, x, y, contact) - margin -- A PASS IS NEVER CUT OUT: THE ARRIVAL
			else
				t = perceive.take_time(P, o, x, y, keeper and reach or at_spot) - arrive - margin
			end
			if t < 0 then
				ok = false
			end
			if t < spare then
				spare = t
			end
			local a = (o.x - bx) * ux + (o.y - by) * uy
			if a > 0 and a < dist and (keeper or not nocut) then
				local ka = seek.index_of_dist(s, n, s0 + a) - x0 + lead
				local t2 = perceive.take_time(P, o, bx + ux * a, by + uy * a, keeper and reach or cut_reach(reach, cr, cv, s, v, n, s0 + a)) - ka
				if t2 <= 0 then
					ok = false
				end
				if t2 < spare then
					spare = t2
				end
			end
			if spare < floor_at then
				return spare, false
			end
		end
	end
	return spare, ok
end

-- Is (x, y) within support_gap of where a team-mate of squad player i
-- (other than the man on the ball) is going? (Also run.lua's COMING SHORT.)
local function taken(c, x, y)
	local mind, i = c.mind, c.i
	local gap = c.cfg.support_gap
	local squad = c.state.fixture.squads[c.team]
	local owner = c.P.owner
	for j = 1, #squad do
		if j ~= i and squad[j] ~= owner then
			local dx, dy = mind.tx[j] - x, mind.ty[j] - y
			if dx * dx + dy * dy < gap * gap then
				return true
			end
		end
	end
	return false
end

M.taken = taken

-- The worth of offering at (x, y) for a pass from (bx, by), or nil when it
-- does not count (see WHERE). any: a restart, every way counts.
local function worth(c, bx, by, x, y, any)
	local cfg, p, s = c.cfg, c.p, c.s
	local lx, ly = c.hl - cfg.edge_room, c.hw - cfg.edge_room
	if x > lx or x < -lx or y > ly or y < -ly then
		return nil
	end
	if c.cap ~= nil and s * x > c.cap then
		return nil -- offside (ONSIDE)
	end
	if not any and s * (x - bx) < 0 then
		return nil
	end
	local dx, dy = x - bx, y - by
	local dist = sqrt(dx * dx + dy * dy)
	local near, far = cfg.support_near, cfg.support_far
	if cfg.pass_min_length > near then
		near = cfg.pass_min_length
	end
	local pc = c.state.cfg.pass
	if pc ~= nil and pc.range < far then
		far = pc.range
	end
	if dist < near or dist > far then
		return nil
	end
	local run = d8(x - p.x, y - p.y)
	if run > cfg.support_reach or taken(c, x, y) or not M.safe(c, bx, by, x, y, dist) then
		return nil
	end
	return s * dx - cfg.support_run * run
end

-- FREEDOM: would the carrier's tap find somebody else first on the way to
-- (x, y), dist from (bx, by)? A team-mate (not the man on the ball) going to
-- a point nearer the ball inside the sought pass's funnel round that way
-- (pass.arc) is the one a tap that way finds (match/sim/seek.lua).
local function hidden(c, bx, by, x, y, dist)
	local pc = c.state.cfg.pass
	if pc == nil or not (pc.arc > 0) then
		return false
	end
	local mind, i = c.mind, c.i
	local squad = c.state.fixture.squads[c.team]
	local owner = c.P.owner
	local ux, uy = (x - bx) / dist, (y - by) / dist
	local arc = pc.arc
	local op = c.state.players[owner]
	if op ~= nil then
		arc = funnel.arc_of(c.state, op, arc) -- (pass.aim 2: the carrier's own funnel)
	end
	local cut = 1 - arc
	for j = 1, #squad do
		if j ~= i and squad[j] ~= owner then
			local dx, dy = mind.tx[j] - bx, mind.ty[j] - by
			local a = dx * ux + dy * uy
			if a > 0 and a < dist and a >= cut * sqrt(dx * dx + dy * dy) then
				return true
			end
		end
	end
	return false
end

-- FREEDOM: the band the next pass is played from, for the side with the
-- ball (1 its own third, 2 the middle, 3 the final third), and how far
-- from his place in the shape a man may go to offer there (m, freedom
-- scaled).
local function band(c, bx)
	local a, third = c.s * bx, c.hl / 3
	local cfg = c.cfg
	if a > third then
		return 3, cfg.freedom * cfg.free_final
	elseif a < -third then
		return 1, cfg.freedom * cfg.free_own
	end
	return 2, cfg.freedom * cfg.free_mid
end

-- FREEDOM: the worth of offering at (x, y) for a pass from (bx, by), or nil
-- when it does not count (see FREEDOM in the header). (px, py) is his place,
-- R how far from it he may go, bd the band.
local function free_worth(c, bx, by, x, y, any, px, py, R, bd, beat, behind_ok)
	local cfg, p, s = c.cfg, c.p, c.s
	local lx, ly = c.hl - cfg.edge_room, c.hw - cfg.edge_room
	if x > lx or x < -lx or y > ly or y < -ly then
		return nil
	end
	if c.cap ~= nil and s * x > c.cap then
		return nil -- offside (ONSIDE)
	end
	local f = cfg.freedom
	local back = s * (x - bx) < 0
	if back and not any and not (behind_ok and s * (x - bx) >= -f * cfg.free_back) then
		return nil
	end
	local reach = R + cfg.offer_step
	if d8(x - px, y - py) > reach then
		return nil -- too far from his place
	end
	local dx, dy = x - bx, y - by
	local dist = sqrt(dx * dx + dy * dy)
	local near, far = cfg.support_near, cfg.support_far + f * (cfg.free_far - cfg.support_far)
	if cfg.pass_min_length > near then
		near = cfg.pass_min_length
	end
	local pc = c.state.cfg.pass
	if pc ~= nil and pc.range < far then
		far = pc.range
	end
	if dist < near or dist > far then
		return nil
	end
	local run = d8(x - p.x, y - p.y)
	if run > cfg.support_reach then
		return nil
	end
	local w = s * dx - cfg.support_run * run
	if bd == 3 then
		local geom = c.state.geom
		if s * x >= geom.penalty_area_x and y <= geom.penalty_area_half_width and y >= -geom.penalty_area_half_width then
			w = w + f * cfg.free_box
		end
	end
	local cap = cfg.room_ticks
	if not (cap > 0) then
		cap = 0
	end
	local open = f * cfg.free_open
	if not (open > 0) then
		open = 0
	end
	local lane, clear = 0, cfg.lane_clear
	if cfg.free_lane ~= nil and cfg.free_lane > 0 and clear ~= nil and clear > 0 then
		lane = f * cfg.free_lane
	end
	if w + open * cap + lane < beat then
		return nil -- it cannot beat the best spot found already, however open
	end
	local blocked = false
	if lane > 0 then
		-- THE LANE (see the header)
		local d = show.clearance(c, bx, by, dx / dist, dy / dist, dist, clear, 0)
		w = w + lane * d / clear
		blocked = cfg.lane_block ~= nil and d < cfg.lane_block
		if w + open * cap - (blocked and cfg.free_on or 0) < beat then
			return nil
		end
	end
	if taken(c, x, y) then
		return nil
	end
	local margin = pass.margin(c, x, y) -- the carrier's own risk margin (pass.lua)
	if back then
		margin = cfg.back_margin_ticks -- a ball back is played only when it is certain (pass.lua)
	end
	local spare, ok = M.spare(c, bx, by, x, y, dist, margin, -cap)
	if spare == -FAR then
		return nil
	end
	if blocked or (ok and hidden(c, bx, by, x, y, dist)) then
		ok = false
	end
	if spare > cap then
		spare = cap
	elseif spare < -cap then
		spare = -cap
	end
	w = w + open * spare
	if not ok then
		w = w - cfg.free_on
	end
	return w
end

-- FREEDOM: the look (see FREEDOM in the header). Returns the worth of the
-- best spot (-1e9 when none) and sets mind.sox, soy.
local function free_score(c, bx, by, px, py, rmax)
	local mind, i, p, cfg = c.mind, c.i, c.p, c.cfg
	local bd, R = band(c, bx)
	if rmax ~= nil and R > rmax then
		R = rmax -- (one of the men offering at our throw-in: M.score)
	end
	local behind_ok = bd == 3 -- their final third: he may come short behind the ball
	local any = c.state.fixture.restart ~= nil
	local step = cfg.offer_step
	local switch = cfg.support_switch
	-- the spot he has first: another is taken only when it beats it by
	-- support_switch, so nothing that cannot is judged in full
	local kw, kx, ky = nil, 0, 0
	if mind.intent[i] == M.NAME then
		kx, ky = bx + mind.sox[i], by + mind.soy[i]
		kw = free_worth(c, bx, by, kx, ky, any, px, py, R, bd, -FAR, behind_ok)
	end
	local best, sx, sy = -FAR, 0, 0
	for k = 0, 25 do
		local x, y
		if k == 0 then
			x, y = p.x, p.y
		elseif k <= 8 then
			local d = c.world_dir[k]
			x, y = p.x + DIR_X[d] * step, p.y + DIR_Y[d] * step
		elseif k == 9 then
			x, y = px, py
		elseif k <= 17 then
			local d = c.world_dir[k - 9]
			x, y = px + DIR_X[d] * R * 0.5, py + DIR_Y[d] * R * 0.5
		else
			local d = c.world_dir[k - 17]
			x, y = px + DIR_X[d] * R, py + DIR_Y[d] * R
		end
		if k < 10 or R > step then
			local beat = best
			if kw ~= nil and kw + switch > beat then
				beat = kw + switch
			end
			local w = free_worth(c, bx, by, x, y, any, px, py, R, bd, beat, behind_ok)
			if w ~= nil and w > best then
				best, sx, sy = w, x, y
			end
		end
	end
	if kw ~= nil and not (best > kw + switch) then
		best, sx, sy = kw, kx, ky
	end
	if best == -FAR then
		return -1e9
	end
	mind.sox[i], mind.soy[i] = sx - bx, sy - by
	return M.WORTH
end

--- At a look: the best spot for him (into mind.sox[i], mind.soy[i]: where
-- it is from the ball) and its worth (-1e9 when none).
function M.score(c)
	local mind, i, p = c.mind, c.i, c.p
	local bx, by = M.from(c)
	if bx == nil then
		return -1e9
	end
	local cfg, s = c.cfg, c.s
	local px, py = shape.place(c)
	local f = cfg.freedom
	if f ~= nil and f > 0 then
		local tx, ty = restart.offers(c, p.id)
		if tx ~= nil then
			-- THE NEW THROW-IN (brains/a/restart.lua M.offers): one of the
			-- men nearest the spot of our throw-in offers in short-throw
			-- range: his place brought to within throw_offer_dist of the
			-- spot, and no further from it than that
			local near = cfg.throw_offer_dist
			local dx, dy = px - tx, py - ty
			local d = sqrt(dx * dx + dy * dy)
			if d > near then
				px, py = tx + dx * near / d, ty + dy * near / d
			end
			return free_score(c, bx, by, px, py, near)
		end
		local behind = cfg.support_behind
		if s * bx > c.hl / 3 then
			behind = behind + f * cfg.free_back -- their final third: men arrive at the edge of the box
		end
		if s * (px - bx) < -behind then
			return -1e9
		end
		return free_score(c, bx, by, px, py)
	end
	if s * (px - bx) < -cfg.support_behind then
		return -1e9
	end
	local any = c.state.fixture.restart ~= nil
	local step = cfg.offer_step
	local best, sx, sy = -FAR, 0, 0
	for k = 0, 9 do
		local x, y
		if k == 0 then
			x, y = p.x, p.y
		elseif k == 9 then
			x, y = px, py
		else
			local d = c.world_dir[k]
			x, y = p.x + DIR_X[d] * step, p.y + DIR_Y[d] * step
		end
		local w = worth(c, bx, by, x, y, any)
		if w ~= nil and w > best then
			best, sx, sy = w, x, y
		end
	end
	if mind.intent[i] == M.NAME then
		-- the spot he has: kept unless another is clearly better
		local x, y = bx + mind.sox[i], by + mind.soy[i]
		local w = worth(c, bx, by, x, y, any)
		if w ~= nil and not (best > w + cfg.support_switch) then
			best, sx, sy = w, x, y
		end
	end
	if best == -FAR then
		return -1e9
	end
	mind.sox[i], mind.soy[i] = sx - bx, sy - by
	return M.WORTH
end

function M.act(c, f)
	local mind, i, p = c.mind, c.i, c.p
	local tx, ty = mind.tx[i], mind.ty[i]
	local bx, by = M.from(c)
	if bx ~= nil then
		-- his spot moves with the ball
		tx, ty = show.show(c, bx + mind.sox[i], by + mind.soy[i]) -- HE SHOWS (show.lua)
		local edge = c.cfg.edge_room
		local lx, ly = c.hl - edge, c.hw - edge
		if tx > lx then
			tx = lx
		elseif tx < -lx then
			tx = -lx
		end
		if ty > ly then
			ty = ly
		elseif ty < -ly then
			ty = -ly
		end
		tx, ty = shape.clear(c, tx, ty)
	else
		show.forget(mind, i) -- (HE HOLDS HIS SIDE: nothing to show for)
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, M.band_out(c))
end

--- The band a standing man offering (or running) sets off again at: while
-- our man runs with the ball his spot runs away from him as fast as he can
-- run, so he goes with it at once (arrive_band); otherwise restart_band,
-- so he does not shuffle.
function M.band_out(c)
	local P, cfg = c.P, c.cfg
	if P.owner_team == c.team and P.owner ~= 0 then
		local o = c.state.players[P.owner]
		if o.move_dir ~= 0 then
			return cfg.arrive_band
		end
	end
	return cfg.restart_band
end

return M
