-- match/sim/brains/a/run.lua
-- Intent "run" (brain a, off the ball): we have the ball (or our pass is on
-- its way to one of us), so men run beyond their back line, several at
-- once, each in his own channel, and arrive in their box when the ball
-- gets there (plan 44: the moment a side wins the ball, men are running
-- beyond the defence). There is no offside yet, so until the ball gets
-- there a run is tied to their back line (the deepest of their outfield
-- players, perception's `back`): never more than brain_a.run_beyond beyond
-- it. No goal-hanging.
--
-- WHEN (M.assign, once a tick for the team, before anybody looks). The
-- next pass is played from a point (support.from for the team: the ball,
-- or where our first man will take our rolling pass, or the spot of our
-- restart; while our pass is on its way into a race nobody of ours is sure
-- to win, the ball) no further than brain_a.run_reach behind their back line (a ball
-- can get there), and at least run_room metres lie between their back line
-- and their goal line (space in behind); or the runners are ARRIVING
-- (below), when neither need hold.
--
-- WHO. brain_a.runners men (at most 3), one to a CHANNEL: one runner, the
-- middle; two, left and right; three, all three. The channels run up the
-- pitch, the middle one down its middle and the side ones run_wide of the
-- half width out from it. Only front men (shape.front), never the man on
-- the ball, our first man (the one going for it) nor the taker of our
-- restart. Each channel takes the man whose home is nearest it across the
-- pitch: of every channel and man left, the closest pair first (ties to
-- the channel on the right, then the lower squad index), and so on. So the
-- same men run each time unless one of them has the ball or goes for it,
-- and a channel is never empty while a front man is free for it. The
-- team's memory keeps each man's channel (mind.rw[i], 0 = not a runner);
-- a man whose channel changes looks at once (brain.lua), so the runs start
-- on the tick the ball is won, and a man who stops being a runner drops it
-- at once.
--
-- WHERE, running in behind: in his channel, run_beyond beyond their back
-- line (no nearer their goal line than half run_room), and he stays there,
-- going with their line, while the ball is behind it and coming.
--
-- ARRIVING. Once the ball is level with their back line or beyond it, or a
-- pass of ours is on its way to a man (fixture.pass_to) who meets it level
-- with their back line or beyond, or (ATTACK THE BOX, plan 81, with the
-- computer's cross on: cross.lua) our man has it out wide in their final
-- third (through.high_zone from their goal line, brain_a.cross_wide or more
-- from the middle across), where a cross may come, the runners go on into
-- the box, one to
-- each spot (brain_a.*_depth out from the goal line, *_across from its
-- middle): the man in the channel on the ball's side to the near post, the
-- one on the other side to the far post, the middle one to the penalty
-- spot (spot_across toward the ball's side). Near and far go by which side
-- of the middle the ball is (on the middle, the left as he attacks). The
-- man on the ball and the man going for it are never runners, so never
-- sent to a spot.
--
-- OUR SHOT ON ITS WAY (brain.lua, mind.shot): the runs stay on and every
-- runner holds the spot he was going to, so he does not cross the shot's
-- way (strike.lua judges it against where they are as it is struck).
--
-- Either way, a spot in the lane of our man on the ball is moved out of it
-- (shape.clear); standing, he sets off again as a man offering does
-- (support.band_out).
--
-- ONSIDE (plan 46 B, keep.lua): while our man has the ball every runner's
-- point is held brain_a.onside_gap behind our offside line (in behind, that
-- is on it rather than run_beyond past their back line; arriving, short of
-- the box until the ball is played in), so he goes the moment the ball is
-- struck: the man a through ball is for goes for it (go.lua) and, once it
-- is on its way, the rest are free to arrive. When a man is given a run
-- (his channel set from none) it strays, about one in
-- brain_a.offside_stray (mind.ro[i] = 1): then he is not held, as before.
-- Held on the line running in behind, he stands IN THE GAP: across from
-- their men near the line (up to brain_a.run_gap), near his channel, so a
-- ball through is his to race for.

-- COMING SHORT (brain_a.come_short > 0; the owner, 25 Nov 2026: "The three
-- attackers ahead of me are useless! They need to be dropping deep and
-- trying to lose their markers ... right now none of them can be passed
-- to"). Held onside on their line, the runners are no use to a man on the
-- ball who cannot reach them. So while our man has the ball at his feet
-- (or our restart) and the runs are on but not arriving, the team decides
-- once a tick (M.assign) whether its front men come short: they start to
-- when he is more than short_reach behind their back line, or more than
-- short_near behind it with no runner a tap could reach (support.safe,
-- within pass.range); they keep at it until he is within short_near of
-- it, the runners are arriving or the runs are off (while our pass rolls
-- nothing changes). Then up to come_short runners come short, never all of
-- them (one always stays high, on the line, to keep their back line back):
-- a man who came short keeps the job while he is a runner, it is on and
-- he is still up the pitch from the ball; the rest are filled by the
-- runners nearest the ball of those at least half short_ahead up the pitch
-- from it (ties to the lower squad index), so nobody swaps jobs from tick
-- to tick (mind.rs[i]; a man whose job changes looks at once). At his looks a man coming short finds
-- a spot as a man offering does (support.check: FREEDOM's spots, worth
-- what they are up the pitch, more the more ticks a tap to his feet has
-- over their nearest man, much less where it is not on), round the point
-- short_ahead up the pitch from the ball, half way across from his
-- channel to the ball, up to short_room from it: so he checks back toward
-- the ball into a gap away from his marker, and a man who is marked keeps
-- moving until he is free. No spot: he runs as before this look. The man
-- who stays high stands in the gap on their line (IN THE GAP): when a
-- marker follows a man coming short, the gap he leaves is there for him
-- and for the through ball. Keep onside holds the man coming short as
-- every man offering. 0 = nobody comes short, as before.

local perceive = require("match.sim.perceive")
local shape = require("match.sim.brains.a.shape")
local support = require("match.sim.brains.a.support")
local keep = require("match.sim.brains.a.keep")
local hide = require("match.sim.hide")
local pass = require("match.sim.brains.a.pass")
local trig = require("match.sim.trig")
local cross = require("match.sim.brains.a.cross")
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y

local M = {}

M.NAME = "run"

local short_jobs, short_spot -- (COMING SHORT, below)

-- The worth of making the run (above support's and marking, below going
-- for a loose ball or pressing).
M.WORTH = 0.9

local floor = math.floor

-- The channels for 1, 2 and 3 runners (1 = right, 2 = middle, 3 = left, as
-- the team attacks).
local CHANNELS = { { 2 }, { 1, 3 }, { 1, 2, 3 } }

-- Scratch (rewritten before every read): the channel each squad player is
-- given this tick, whether a man may run, which channels are filled, who
-- comes short (COMING SHORT).
local NEW, CAN, FILLED, RS = {}, {}, {}, {}

-- Attack-relative across of the middle of channel k (m).
local function channel_across(c, k)
	return (k - 2) * c.cfg.run_wide * (c.hw - c.cfg.edge_room)
end

-- Is the ball, or a pass of ours on its way to a man, level with their
-- back line (attack-relative depth `line`) or beyond? Or ours out wide in
-- their final third, where a cross may come (ATTACK THE BOX, plan 81)?
local function arriving(c, line)
	local s = c.s
	if s * c.b.x >= line then
		return true, false
	end
	if c.P.owner_team == c.team and cross.is_on(c) then
		local state = c.state
		local by = c.b.y
		local tc = state.cfg.through
		local zone = tc and (tc.high_zone or state.geom.shot_zone) or 0
		if c.hl - s * c.b.x <= zone and (by < 0 and -by or by) >= c.cfg.cross_wide then
			return true, true -- ATTACK THE BOX: our man on the ball out wide in their final third
		end
	end
	local fx, P = c.state.fixture, c.P
	local to = fx.pass_to
	if to ~= 0 and fx.pass_by ~= 0 and fx.pass_team == c.team and P.loose == 1 then
		return P.meet[to] < perceive.NONE and s * P.mx[to] >= line, false
	end
	return false, false
end

--- For the team: are the runs on (WHEN), and are the runners arriving?
-- Returns on, arrive, and whether they arrive only to ATTACK THE BOX.
function M.on(c)
	if c.mind.shot ~= 0 then
		return true, true, false -- our shot on its way: they hold their spots
	end
	local bx = support.from(c, 0)
	if bx == nil then
		-- our pass on its way into a race (nobody of ours surely first):
		-- the runs carry on from where the ball is
		local fx = c.state.fixture
		if fx.pass_by ~= 0 and fx.pass_team == c.team and c.P.loose == 1 then
			bx = c.b.x
		else
			return false, false, false
		end
	end
	local cfg, s = c.cfg, c.s
	local line = s * c.P.back[3 - c.team]
	local arr, box = arriving(c, line)
	if arr then
		return true, true, box
	end
	return c.hl - line >= cfg.run_room and line - s * bx <= cfg.run_reach, false, false
end

-- COMING SHORT: can a tap from (bx, by) reach any runner (NEW) where he
-- is (support.safe, within pass.range)?
local function any_on(c, bx, by, squad, n)
	local players = c.state.players
	local pc = c.state.cfg.pass
	local range = pc and pc.range or 0
	for j = 1, n do
		if NEW[j] ~= 0 then
			local q = players[squad[j]]
			local dx, dy = q.x - bx, q.y - by
			local dist = math.sqrt(dx * dx + dy * dy)
			if dist <= range and support.safe(c, bx, by, q.x, q.y, dist) then
				return true
			end
		end
	end
	return false
end

-- COMING SHORT (see the header): whether the front men come short this
-- tick (mind.short) and who (mind.rs, from NEW); a man whose job changes
-- looks at once.
short_jobs = function(c, on, arrive, squad, n)
	local mind, cfg, s = c.mind, c.cfg, c.s
	local want = floor(cfg.come_short or 0)
	local runners = 0
	for j = 1, n do
		if NEW[j] ~= 0 then
			runners = runners + 1
		end
	end
	if want > runners - 1 then
		want = runners - 1 -- one always stays high
	end
	local short = false
	local bx, by = 0, 0
	if on and not arrive and want > 0 then
		local fbx, fby, fown = support.from(c, 0)
		if fbx ~= nil and fown == true then
			bx, by = fbx, fby
			local gap = s * c.P.back[3 - c.team] - s * bx
			if mind.short == 1 then
				short = gap >= cfg.short_near
			else
				short = gap > cfg.short_reach or (gap > cfg.short_near and not any_on(c, bx, by, squad, n))
			end
		elseif fbx ~= nil then
			short = mind.short == 1 -- our pass rolling: nothing changes
			bx, by = fbx, fby
		end
	end
	mind.short = short and 1 or 0
	local count = 0
	local players = c.state.players
	for j = 1, n do
		RS[j] = 0
		if short and NEW[j] ~= 0 and mind.rs[j] == 1 and s * (players[squad[j]].x - bx) > 0 then
			RS[j] = 1
			count = count + 1
		end
	end
	while short and count < want do
		local best, bj = 1e18, 0
		for j = 1, n do
			if NEW[j] ~= 0 and RS[j] == 0 and s * (players[squad[j]].x - bx) >= cfg.short_ahead * 0.5 then
				local q = players[squad[j]]
				local d = perceive.d8(q.x - bx, q.y - by)
				if d < best then
					best, bj = d, j
				end
			end
		end
		if bj == 0 then
			break
		end
		RS[bj] = 1
		count = count + 1
	end
	for j = 1, n do
		if RS[j] ~= mind.rs[j] then
			mind.rs[j] = RS[j]
			if RS[j] == 0 then
				mind.rc[j] = 0
			end
			c.relook[j] = true
		end
	end
end

--- Once a tick for the team, before anybody looks (WHO): each squad
-- player's channel into mind.rw (0 = not a runner), c.run_on and
-- c.run_arrive for the team, and c.relook[i] = true for every man whose
-- channel has changed (he looks at once).
function M.assign(c)
	local mind, cfg, s = c.mind, c.cfg, c.s
	local fx = c.state.fixture
	local squad = fx.squads[c.team]
	local n = #squad
	local on, arrive, box = M.on(c)
	c.run_on, c.run_arrive, c.run_box = on, arrive, box
	local want = floor(cfg.runners)
	if not (want >= 0) then
		want = 0
	elseif want > 3 then
		want = 3
	end
	for j = 1, n do
		NEW[j] = 0
	end
	if on and want > 0 then
		local P = c.P
		local rs = fx.restart
		local taker = (rs ~= nil) and rs.taker or 0
		for j = 1, n do
			local id = squad[j]
			CAN[j] = id ~= P.owner and id ~= mind.first and id ~= taker and shape.front(c, j)
		end
		local list = CHANNELS[want]
		for k = 1, 3 do
			FILLED[k] = false
		end
		for _ = 1, #list do
			local best, bk, bj = 1e18, 0, 0
			for li = 1, #list do
				local k = list[li]
				if not FILLED[k] then
					local a = channel_across(c, k)
					for j = 1, n do
						if CAN[j] and NEW[j] == 0 then
							local d = s * fx.home_y[squad[j]] - a
							if d < 0 then
								d = -d
							end
							if d < best then
								best, bk, bj = d, k, j
							end
						end
					end
				end
			end
			if bj == 0 then
				break
			end
			NEW[bj] = bk
			FILLED[bk] = true
		end
	end
	short_jobs(c, on, arrive, squad, n)
	for j = 1, n do
		if NEW[j] ~= mind.rw[j] then
			if NEW[j] == 0 then
				mind.ro[j] = 0
			elseif mind.rw[j] == 0 then
				-- a new run: does it stray offside (ONSIDE)?
				mind.ro[j] = keep.strays(c, squad[j]) and 1 or 0
			end
			mind.rw[j] = NEW[j]
			c.relook[j] = true
		end
	end
end

-- COMING SHORT: the worth of a spot (x, y) for a man coming short, for a
-- tap from (bx, by), or nil when it does not count: inside the lines,
-- onside (c.cap), not behind the ball, between support_near (and
-- pass_min_length) and pass.range from it, within short_room + offer_step
-- of the middle (px, py), not where a team-mate is going (support_gap).
-- Worth: the ticks a tap to his feet there has over their nearest man
-- (support.spare with the carrier's risk margin, counted up to room_ticks
-- either way), less free_on when the tap is not on, plus short_up for
-- each metre it is up the pitch from the ball, less support_run for each
-- metre he must run.
local function short_worth(c, bx, by, x, y, px, py, beat)
	local cfg, p, s = c.cfg, c.p, c.s
	local lx, ly = c.hl - cfg.edge_room, c.hw - cfg.edge_room
	if x > lx or x < -lx or y > ly or y < -ly then
		return nil
	end
	if c.cap ~= nil and s * x > c.cap then
		return nil
	end
	local up = s * (x - bx)
	if up < 0 then
		return nil
	end
	if perceive.d8(x - px, y - py) > cfg.short_room + cfg.offer_step then
		return nil
	end
	local dx, dy = x - bx, y - by
	local dist = math.sqrt(dx * dx + dy * dy)
	local near = cfg.support_near
	if cfg.pass_min_length > near then
		near = cfg.pass_min_length
	end
	local pc = c.state.cfg.pass
	local far = pc and pc.range or 0
	if dist < near or dist > far then
		return nil
	end
	local cap = cfg.room_ticks
	if not (cap > 0) then
		cap = 0
	end
	local w = cfg.short_up * up - cfg.support_run * perceive.d8(x - p.x, y - p.y)
	if w + cap < beat or support.taken(c, x, y) then
		return nil
	end
	local spare, ok = support.spare(c, bx, by, x, y, dist, pass.margin(c, x, y), -cap)
	if spare == -1e18 then
		return nil
	end
	if spare > cap then
		spare = cap
	elseif spare < -cap then
		spare = -cap
	end
	w = w + spare
	if not ok then
		w = w - cfg.free_on
	end
	return w
end

-- COMING SHORT: at a look, the best spot for him (into mind.sox, soy, from
-- the ball): where he is, offer_step from him each of the 8 ways, the
-- middle (px, py), and 8 spots half short_room and short_room from it
-- (ties to the first tried); the spot he has (keep) is kept unless another
-- beats it by support_switch. True when one counts.
short_spot = function(c, bx, by, px, py, keep)
	local mind, i, p, cfg = c.mind, c.i, c.p, c.cfg
	local step, R = cfg.offer_step, cfg.short_room
	local kw, kx, ky = nil, 0, 0
	if keep then
		kx, ky = bx + mind.sox[i], by + mind.soy[i]
		kw = short_worth(c, bx, by, kx, ky, px, py, -1e18)
	end
	local best, sx, sy = -1e18, 0, 0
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
		local beat = best
		if kw ~= nil and kw + cfg.support_switch > beat then
			beat = kw + cfg.support_switch
		end
		local w = short_worth(c, bx, by, x, y, px, py, beat)
		if w ~= nil and w > best then
			best, sx, sy = w, x, y
		end
	end
	if kw ~= nil and not (best > kw + cfg.support_switch) then
		best, sx, sy = kw, kx, ky
	end
	if best == -1e18 then
		return false
	end
	mind.sox[i], mind.soy[i] = sx - bx, sy - by
	return true
end

function M.score(c)
	local mind, i = c.mind, c.i
	if mind.rw[i] == 0 or not c.run_on then
		return -1e9
	end
	if mind.rs[i] == 1 then
		-- COMING SHORT: his spot, round a point toward the ball
		local bx, by = support.from(c)
		mind.rc[i] = 0
		if bx ~= nil then
			local cfg, s = c.cfg, c.s
			local depth = s * bx + cfg.short_ahead
			if c.cap ~= nil and depth > c.cap then
				depth = c.cap
			end
			local across = (channel_across(c, mind.rw[i]) + s * by) * 0.5
			local keep = mind.intent[i] == M.NAME and mind.rph[i] == 3
			if short_spot(c, bx, by, s * depth, s * across, keep) then
				mind.rc[i] = 1
			end
		end
	end
	return M.WORTH
end

-- ONSIDE, IN THE GAP (see the header): the across (attack-relative) a
-- runner held at depth `line` (attack-relative, our offside line) stands
-- at, near `across`, his channel: of the spots run_gap / 2 apart up to
-- twice run_gap either side, the one furthest across from their nearest
-- outfield man within run_gap of the line in depth (counted up to
-- run_gap), less a quarter of each metre it is off his channel (ties to
-- the first tried, from the right).
local function in_gap(c, across, line)
	local cfg, s = c.cfg, c.s
	local want = cfg.run_gap
	if not (want > 0) then
		return across
	end
	local squad = hide.squad(c.state, 3 - c.team)
	local players = c.state.players
	local ly = c.hw - cfg.edge_room
	local best, by = -1e18, across
	for k = -4, 4 do
		local y = across + k * want * 0.5
		if y > ly then
			y = ly
		elseif y < -ly then
			y = -ly
		end
		local near = want
		for j = 1, #squad do
			local o = players[squad[j]]
			local oa = s * o.x
			if oa > line - want and oa < line + want then
				local d = s * o.y - y
				if d < 0 then
					d = -d
				end
				if d < near then
					near = d
				end
			end
		end
		local off = y - across
		if off < 0 then
			off = -off
		end
		local w = near - 0.25 * off
		if w > best then
			best, by = w, y
		end
	end
	return by
end

-- Where his run takes him now (world x, y), and 1 running in behind or 2
-- arriving; nil when he has no channel or the runs are off.
local function target(c)
	local mind, i, cfg, s = c.mind, c.i, c.cfg, c.s
	local k = mind.rw[i]
	if k == 0 or not c.run_on or mind.shot ~= 0 then
		return nil -- (our shot on its way: where he was going, kept)
	end
	if mind.rs[i] == 1 and mind.rc[i] == 1 and not c.run_arrive then
		-- COMING SHORT: his spot moves with the ball, as a man offering's
		local bx, by = support.from(c)
		if bx ~= nil then
			local edge = cfg.edge_room
			local lx, ly = c.hl - edge, c.hw - edge
			local x, y = bx + mind.sox[i], by + mind.soy[i]
			if x > lx then
				x = lx
			elseif x < -lx then
				x = -lx
			end
			if y > ly then
				y = ly
			elseif y < -ly then
				y = -ly
			end
			x, y = shape.clear(c, x, y)
			return x, y, 3
		end
	end
	local depth, across
	if c.run_arrive then
		-- the ball's side, as the team attacks (on the middle: the left)
		local side = (s * c.b.y < 0) and -1 or 1
		local mine = k - 2
		if mine == 0 then
			depth, across = cfg.spot_depth, side * cfg.spot_across
		elseif mine == side then
			depth, across = cfg.near_post_depth, side * cfg.near_post_across
		else
			depth, across = cfg.far_post_depth, mine * cfg.far_post_across
		end
		depth = c.hl - depth
	else
		depth = s * c.P.back[3 - c.team] + cfg.run_beyond
		local most = c.hl - cfg.run_room * 0.5
		if depth > most then
			depth = most
		end
		across = channel_across(c, k)
		if c.cap ~= nil and mind.ro[i] ~= 1 and depth > c.cap then
			-- held onside: on the line, in the gap between their men
			across = in_gap(c, across, c.cap + cfg.onside_gap)
		end
	end
	local edge = cfg.edge_room
	local lx, ly = c.hl - edge, c.hw - edge
	if depth > lx then
		depth = lx
	end
	if across > ly then
		across = ly
	elseif across < -ly then
		across = -ly
	end
	local x, y = shape.clear(c, s * depth, s * across)
	return x, y, c.run_arrive and 2 or 1
end

function M.act(c, f)
	local mind, i, p, cfg = c.mind, c.i, c.p, c.cfg
	local tx, ty = mind.tx[i], mind.ty[i]
	local x, y, phase = target(c)
	if x ~= nil then
		tx, ty = x, y
		mind.rph[i] = phase
	end
	if c.run_box and phase == 2 then
		keep.level(cfg) -- ATTACK THE BOX: level with their line (onside), not a step behind it
	end
	mind.tx[i], mind.ty[i] = tx, ty
	c.pad.go(f, p, tx, ty, cfg.arrive_band, support.band_out(c))
end

return M
