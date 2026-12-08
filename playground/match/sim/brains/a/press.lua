-- match/sim/brains/a/press.lua
-- Intent "press" (brain a): they have the ball and you are our first man
-- (the one who can get to it soonest), so go at the man on it, if he is
-- within brain_a.press_distance. Our first man is the one who can get to
-- the ball soonest if the carrier runs on (perception), so the man in
-- front engages rather than the one trailing him. He runs at where
-- perception says he meets it, never more than brain_a.press_lead_ticks
-- ahead of the ball, to cut the carrier off rather than chase him; his
-- body on the ball challenges for it (match/sim/take.lua): won, he has it
-- cleanly; lost, he is beaten for a moment, and is not told so (perception
-- does not know it): he keeps pressing and goes again when he may. Never
-- at their throw-in or corner (the taker has a clear circle): mark.lua.
--
-- ONE PRESSER (brain_a.pressers 1): a man already pressing who is within
-- brain_a.press_stay of the ball keeps at it when a team-mate takes over as
-- first man (once you have closed a man down you do not walk away from
-- him), so at times two press; the next man covers (cover.lua).
--
-- THE PAIR (brain_a.pressers 2, plan 44 step 3): two go to the ball. The
-- first closes the carrier as above. The SECOND (M.pair, chosen once a tick
-- for the team) does not run at the ball behind him: he takes the lane the
-- carrier would escape along, brain_a.pair_gap off the carrier (where he
-- will be, as for the first), on the side away from the first man and
-- toward our goal: the way from the first man through the carrier, added
-- to the carrier's way to the middle of our goal. So with the first man
-- behind him the second stands in front of him (goal side); with the first
-- beside him, on the far diagonal ahead; with the first goal side of him
-- (the two ways cancel), across from him on the inside (toward the middle
-- of the pitch; on the middle line, on the second man's own side). A
-- carrier who turns away from the first, or beats him and runs on, runs
-- into the second; the moment the carrier is running into his lane the
-- second goes at the ball himself and challenges. Both commit: a beaten
-- man is out of the move for take.beaten_ticks, as ever. The second leaves
-- his own man and his place, and nobody is sent to fill them (no cover
-- with a pair): the gap is the price, so a side that plays out of the pair
-- finds a free man.
-- WHO IS THE SECOND (M.pair): only while their man has the ball in open
-- play and our first man is within press_distance of it.
--   * A person driving one of ours (state.control) who is not our first
--     man but is one of the two of us best placed (perception's first or
--     second) or already within press_stay of the ball IS the second: the
--     CPU sends nobody else (his brain frame is not used anyway).
--   * Else a team-mate already pressing within press_stay of the ball (and
--     free to take it: cool 0) stays on him (the lowest squad index of
--     them): once you have closed a man down you do not walk away.
--   * Else the next of us to the ball (perception's meet, ties to the lower
--     squad index) who is not our first man, not a person's, not just
--     robbed (cool 0: he does not chase his robber), and within pair_reach
--     of the ball. Nobody within it: no second. Last tick's second (the
--     team's memory, mind.pair) keeps the job while he still may, unless
--     another can get to the ball brain_a.first_margin_ticks sooner, so
--     it is not handed to and fro.
--
-- THE SECOND GOES IN (brain_a.second_goes_in 1, plan 48; the owner, 25 Nov
-- 2026: "the team without the ball should always send two men in to
-- challenge for the ball"; 0 = the lane above, exactly as before). With
-- pressers 2, whenever their man has the ball at his feet two of us go in
-- to take it, on both sides:
--   * THE TWO (M.first and M.pair). Neither may be a man who has just had
--     the ball taken off him (cool, as ever) nor one who is BEATEN
--     (state.fixture.beaten, take.lua: he cannot challenge yet): the next
--     man goes. Our first man as chosen by brain.lua (the soonest to the
--     ball, kept with first_margin_ticks) goes, unless he is beaten, then
--     the soonest of the rest. The second is the soonest of the rest
--     (perception's meet) within pair_reach of the ball. STEADINESS: the
--     second is picked afresh the moment the ball has a new owner (a pass
--     moves the job at once to the two soonest to the new man: the old
--     pair does not chase the ball round), and while the same man has it
--     last tick's second keeps the job unless another can get to where the
--     ball is first_margin_ticks sooner, straight there (not by the meet,
--     which swings with every turn of the carrier); when the first man's
--     job passes to the second, the old first is the second.
--   * A PERSON'S MAN (state.control). He is one of the two when he is
--     near: within press_stay of the ball (whether or not he is the
--     soonest of us). He is then counted as the first, so a CPU team-mate
--     is always the other and goes in properly. When he is not near, two
--     CPU team-mates go (he is not counted as the first even if perception
--     says he is the soonest: the soonest CPU man is) and he may join
--     them. The CPU men never wait for him.
--   * HOW THE SECOND GOES IN (M.act): at the ball too, at where the
--     carrier will be (as the first), but not along the first man's line.
--     While the way to our goal is open (our first man is not goal side of
--     the carrier) and he is not goal side of him himself, or while he
--     would come in behind the first along the same line, he runs for the
--     lane point above (pair_gap off the carrier, on the side away from
--     the first and toward our goal) without stopping there; once goal
--     side, or coming from another side, or within pair_gap of the ball,
--     he closes on it. So he cuts off the way to goal first, then closes,
--     and the carrier is met from two sides.
--   * Both keep going until the ball is won, played away or dead. Nobody
--     fills the places they leave (no cover with a pair).
--
-- SLIDE IN (brain_a.slide 1, plan 77 section 8, brains/a/slide.lua): on a
-- tick a man pressing runs at the ball itself (not for the second's lane
-- point), a clean lunge he would not make on his feet is a sliding tackle
-- instead: one tick of the kick button with the stick along the way.

local perceive = require("match.sim.perceive")
local slide_in = require("match.sim.brains.a.slide")

local sqrt = math.sqrt

local M = {}

M.NAME = "press"

local NONE = perceive.NONE -- (nobody can get to it)

-- The outfield player of `team` a person drives (state.control), 0.
local function driven(state, team)
	local control = state.control
	if control == nil then
		return 0
	end
	for k = 1, #control do
		local ctl = control[k]
		if ctl.team == team and ctl.player ~= 0 then
			return ctl.player
		end
	end
	return 0
end

local function dist2(p, b)
	local dx, dy = b.x - p.x, b.y - p.y
	return dx * dx + dy * dy
end

-- Beaten in a challenge and not yet free to challenge again (take.lua).
local function beaten(state, id)
	local bt = state.fixture.beaten
	return bt ~= nil and state.tick < (bt[id] or 0)
end
M.beaten = beaten

-- Free to be one of the two (THE SECOND GOES IN): not robbed just now, not
-- beaten, and somebody who can get to the ball at all.
local function free(c, id)
	return c.P.cool[id] == 0 and not beaten(c.state, id) and c.P.meet[id] < NONE
end

-- The soonest of us to the ball (perception's meet, ties to the lower
-- squad index) who is free and neither `a` nor `b`, within `reach` of the
-- ball (nil = anywhere). Last tick's man `was`, while he is still one of
-- those, keeps it unless that one can get to where the ball is now
-- first_margin_ticks sooner than he can (straight there: a carrier who
-- turns swings every meet by a second or more, and the job would be handed
-- to and fro while both are closing). 0 = nobody.
local function soonest(c, a, b, reach, was)
	local P, players, ball = c.P, c.state.players, c.b
	local squad = c.state.fixture.squads[c.team]
	local best, who = NONE, 0
	local kept = false
	local r2 = reach and reach * reach
	for i = 1, #squad do
		local id = squad[i]
		if id ~= a and id ~= b and free(c, id) and (r2 == nil or dist2(players[id], ball) <= r2) then
			local m = P.meet[id]
			if m < best then
				best, who = m, id
			end
			if id == was then
				kept = true
			end
		end
	end
	if kept and who ~= was then
		local reach_b = perceive.contact_reach(c.state)
		local tw = perceive.time_to(P, players[was], ball.x, ball.y, reach_b)
		local tn = perceive.time_to(P, players[who], ball.x, ball.y, reach_b)
		if not (tn + c.cfg.first_margin_ticks <= tw) then
			return was
		end
	end
	return who
end

-- Their man has the ball at his feet in open play (THE SECOND GOES IN).
local function their_ball(c)
	return c.P.owner_team == 3 - c.team and c.state.fixture.restart == nil and c.b.held_by == 0
end

--- THE SECOND GOES IN: settles our first man after brain.lua has chosen
-- him (`was` = last tick's first man): a person's man who is near is the
-- first; one who is not is never the first (the soonest CPU man is); a
-- beaten first man is replaced by the soonest of the rest. Only with
-- pressers 2 and second_goes_in 1, while their man has the ball.
function M.first(c, was)
	local cfg, mind = c.cfg, c.mind
	if not (cfg.pressers >= 2 and cfg.second_goes_in >= 1) or not their_ball(c) or mind.first == 0 then
		return
	end
	local state = c.state
	local players = state.players
	local h = driven(state, c.team)
	if h ~= 0 and not beaten(state, h) then
		local hp = players[h]
		local stay = cfg.press_stay
		if dist2(hp, c.b) <= stay * stay or perceive.person_goes(state, c.team, h) then
			mind.first = h -- (near, or the best placed and on his way: he is one of the two, a CPU man the other)
			return
		end
	end
	if mind.first == h or beaten(state, mind.first) then
		local keep = was
		if keep == h then
			keep = 0
		end
		mind.first = soonest(c, h, 0, nil, keep)
	end
end

-- The second (THE SECOND GOES IN): the soonest of the rest within
-- pair_reach, picked afresh for a new man on the ball.
local function pair_two(c)
	local mind, P = c.mind, c.P
	if not their_ball(c) or mind.first == 0 then
		return 0
	end
	local far = c.cfg.press_distance
	local first = c.state.players[mind.first]
	if first == nil or dist2(first, c.b) > far * far then
		return 0
	end
	local was = 0
	if mind.pair_of == P.owner then
		was = mind.pair
		if was == mind.first then
			was = c.was_first -- (the two swapped: the old first is the second now)
		end
	end
	return soonest(c, mind.first, driven(c.state, c.team), c.cfg.pair_reach, was)
end

--- The id of the team's second presser this tick (see THE PAIR), 0 when
-- there is none (one presser, not their ball, a restart, our first man not
-- pressing). Reads the context brain.lua has filled for the team (c.state,
-- c.team, c.mind, c.cfg, c.P, c.b); call it after our first man is settled.
function M.pair(c)
	local P, cfg, mind, state, b = c.P, c.cfg, c.mind, c.state, c.b
	local team = c.team
	if not (cfg.pressers >= 2) then
		return 0
	end
	if cfg.second_goes_in >= 1 then
		return pair_two(c)
	end
	if P.owner_team ~= 3 - team or state.fixture.restart ~= nil or mind.first == 0 then
		return 0
	end
	local players = state.players
	local first = players[mind.first]
	local far = cfg.press_distance
	if first == nil or dist2(first, b) > far * far then
		return 0
	end
	local stay = cfg.press_stay
	local stay2 = stay * stay
	-- a person's man, one of the two best placed: he is the second
	local h = driven(state, team)
	if h ~= 0 and h ~= mind.first then
		local hp = players[h]
		if h == P.first[team] or h == P.second[team] or (hp ~= nil and dist2(hp, b) <= stay2) then
			return h
		end
	end
	local squad = state.fixture.squads[team]
	-- a man already on him stays on him
	for i = 1, #squad do
		local id = squad[i]
		if id ~= mind.first and id ~= h and mind.intent[i] == M.NAME and P.cool[id] == 0 and dist2(players[id], b) <= stay2 then
			return id
		end
	end
	-- the next of us to the ball, within pair_reach
	local reach = cfg.pair_reach
	local best, who = NONE, 0
	local was, was_m = 0, NONE
	for i = 1, #squad do
		local id = squad[i]
		local m = P.meet[id]
		if id ~= mind.first and id ~= h and P.cool[id] == 0 and dist2(players[id], b) <= reach * reach then
			if m < best then
				best, who = m, id
			end
			if id == mind.pair then
				was, was_m = id, m
			end
		end
	end
	-- last tick's second keeps the job unless another is clearly sooner
	-- (first_margin_ticks, as for our first man)
	if was ~= 0 and not (best + cfg.first_margin_ticks <= was_m) then
		return was
	end
	return who
end

function M.score(c)
	local P, p, b = c.P, c.p, c.b
	if P.owner_team == 0 or P.owner_team == c.team or c.state.fixture.restart ~= nil then
		return 0 -- (their corner: nobody goes at the taker; mark.lua)
	end
	local dx, dy = b.x - p.x, b.y - p.y
	local d2 = dx * dx + dy * dy
	if c.mind.first == p.id then
		local far = c.cfg.press_distance
		if d2 > far * far then
			return 0
		end
		return 1
	end
	if c.cfg.pressers >= 2 then
		-- the pair: only the team's second (M.pair)
		if c.pair == p.id then
			return 1
		end
		return 0
	end
	-- once he has closed the man down he does not walk away from him (but
	-- a man of ours a person drives at the ball has it to himself:
	-- brain.lua, person_at_ball)
	local stay = c.cfg.press_stay
	if c.at_ball == 0 and c.mind.intent[c.i] == M.NAME and d2 <= stay * stay and c.P.cool[p.id] == 0 then
		return 1
	end
	return 0
end

-- Where the carrier will be when player p could be on him (perception's
-- meeting point), but never more than press_lead_ticks ahead of the ball.
local function ahead(c, p, owner)
	local P, b = c.P, c.b
	local lead = P.meet[p.id]
	local most = c.cfg.press_lead_ticks
	if lead <= most then
		return P.mx[p.id], P.my[p.id]
	end
	local dt = c.state.dt
	return b.x + owner.vx * dt * most, b.y + owner.vy * dt * most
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

-- The way from the carrier (at cx, cy) to the second man's lane point (see
-- THE PAIR), a unit vector; and our goal's way from him (gx, gy, a unit
-- vector) and the first man's way through him (ax, ay; 0, 0 without him).
local function lane_way(c, p, cx, cy)
	local state = c.state
	local first = state.players[c.mind.first]
	local own = state.geom.goals[state.teams[c.team].defends]
	-- the carrier's way to the middle of our goal
	local gx, gy = own.line_x - cx, -cy
	local lg = sqrt(gx * gx + gy * gy)
	if lg > 0 then
		gx, gy = gx / lg, gy / lg
	end
	-- the way from our first man through the carrier
	local ax, ay = 0, 0
	if first ~= nil then
		ax, ay = cx - first.x, cy - first.y
		local la = sqrt(ax * ax + ay * ay)
		if la > 0 then
			ax, ay = ax / la, ay / la
		end
	end
	local ux, uy = gx + ax, gy + ay
	local lu = sqrt(ux * ux + uy * uy)
	if lu < 0.5 then
		-- the first man is goal side of him: across, on the inside
		local px, py = -gy, gx
		local side = -cy * py
		if side == 0 then
			side = (p.x - cx) * px + (p.y - cy) * py
		end
		if side < 0 then
			px, py = -px, -py
		end
		ux, uy, lu = px, py, 1
	end
	return ux / lu, uy / lu, gx, gy, ax, ay
end

-- A point gap off the carrier along (ux, uy), kept edge_room inside the lines.
local function lane_point(c, cx, cy, ux, uy)
	local gap = c.cfg.pair_gap
	local edge = c.cfg.edge_room
	local tx = clamp(cx + ux * gap, -(c.hl - edge), c.hl - edge)
	local ty = clamp(cy + uy * gap, -(c.hw - edge), c.hw - edge)
	return tx, ty
end

-- The second man's point (see THE PAIR): world x, y.
local function lane(c, p, owner, cx, cy)
	local ux, uy = lane_way(c, p, cx, cy)
	-- the carrier running into the lane: go at the ball
	local vx, vy = owner.vx, owner.vy
	local v2 = vx * vx + vy * vy
	if v2 > 0 and (vx * ux + vy * uy) > 0.5 * sqrt(v2) then
		return nil
	end
	return lane_point(c, cx, cy, ux, uy)
end

-- THE SECOND GOES IN: where the second runs (world x, y), or nil to close
-- on the ball (the carrier at cx, cy, where he will be).
local function cut(c, p, cx, cy)
	local dx, dy = cx - p.x, cy - p.y
	local d = sqrt(dx * dx + dy * dy)
	if not (d > c.cfg.pair_gap) then
		return nil -- close enough: at the ball
	end
	local ux, uy, gx, gy = lane_way(c, p, cx, cy)
	local first = c.state.players[c.mind.first]
	-- the way to our goal is open (our first man is not goal side of him)
	-- and he is not goal side of him himself: cut it off first
	local open = first == nil or ((first.x - cx) * gx + (first.y - cy) * gy) < 0.5
	if open and ((p.x - cx) * gx + (p.y - cy) * gy) < -0.5 then
		return lane_point(c, cx, cy, ux, uy)
	end
	-- coming in behind the first along his line: from another side
	if first ~= nil and first.id ~= p.id then
		local fx, fy = cx - first.x, cy - first.y
		local fd = sqrt(fx * fx + fy * fy)
		if fd > 0 and fd < d and (fx * dx + fy * dy) > 0.8 * fd * d then
			return lane_point(c, cx, cy, ux, uy)
		end
	end
	return nil
end

function M.act(c, f)
	local P, p, b = c.P, c.p, c.b
	local tx, ty = b.x, b.y
	local band = 0
	local owner = P.owner ~= 0 and c.state.players[P.owner]
	local at_ball = false -- (he runs at their man on the ball this tick)
	if owner and owner.team ~= c.team then
		tx, ty = ahead(c, p, owner)
		at_ball = true
		if c.mind.first ~= p.id and c.cfg.pressers >= 2 then
			if c.cfg.second_goes_in >= 1 then
				-- THE SECOND GOES IN: cut off the way to goal, then close
				local lx, ly = cut(c, p, tx, ty)
				if lx ~= nil then
					tx, ty, at_ball = lx, ly, false
				end
			else
				-- the second of the pair: the carrier's escape lane
				local lx, ly = lane(c, p, owner, tx, ty)
				if lx ~= nil then
					tx, ty, band, at_ball = lx, ly, c.cfg.arrive_band, false
				end
			end
		end
	end
	c.mind.tx[c.i], c.mind.ty[c.i] = tx, ty
	if at_ball then
		-- SLIDE IN (brains/a/slide.lua): a clean lunge he would not make on
		-- his feet is a sliding tackle instead
		local d = slide_in.way(c, owner)
		if d ~= 0 then
			slide_in.go(c, f, d)
			return
		end
	end
	c.pad.go(f, p, tx, ty, band, band)
end

return M
