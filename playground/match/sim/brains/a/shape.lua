-- match/sim/brains/a/shape.lua
-- Intent "shape" (brain a): hold your place in the team. What a player does
-- when no other rule calls him.
--
-- His place is his home (his kick-off spot in the formation), moved with
-- the ball: brain_a.slide_along of the ball's distance up or down the pitch
-- and slide_across of its distance across, then the whole team up by
-- push_up (of half the pitch's length) while it has the ball, or back by
-- drop_back while the other side has it. While the other side has it the
-- BACK LINE (the brain_a.back_share of the side whose homes are nearest
-- its own goal) holds one line, level with each other (M.line): where the
-- shape puts the middle of them, stepped up by line_up, so it drops off as
-- the ball comes at it and steps up as the ball goes away, never deeper
-- than `deepest` and never higher than line_top (a share of half the pitch
-- up from our goal line); everybody else stands at
-- least line_screen in front of it and no more than `compact` up from it,
-- except the men who STAY UP (M.up: the brain_a.stay_up of the side whose
-- homes are furthest up the pitch): they hold level with their deepest
-- outfield player (perception's back), never deeper than stay_deep behind
-- halfway, across the pitch where their places are, an outlet for when the
-- ball is won (they mark nobody: mark.lua), and with brain_a.onside
-- onside_gap behind our offside line (perception's off), so they are onside
-- the moment it is won (plan 46 B). While our man has the ball every place
-- is held onside by the same gap (keep.lua, brain.lua).
-- While it has the ball the whole
-- side commits forward: the front men (the brain_a.attack_share of the side
-- whose homes are furthest up the pitch) come up at least level with the
-- ball, and nobody else's place is more than step_up behind it (the back
-- players step up behind it). While a keeper holds the ball
-- nobody slides: they stand on their homes (ours: spread, so he can find
-- one of them; theirs: dropped off, so he can throw it out). A throw-in or
-- a corner is not that: both sides keep their shape round the spot. No place is
-- deeper than brain_a.deepest of half the pitch behind halfway. A team-mate
-- on the ball is given room (a body in his way blocks his run, and
-- crowding him brings opponents onto him): a place within brain_a.keep_clear
-- of the ball, or in the lane ahead of him (carry_look + keep_clear long,
-- keep_clear either side), is moved out to the side, keep_clear off his
-- line.
--
-- ONE SHAPE (plan 53; the owner, 26 Nov 2026, of a clip of a 4-4-2 passing
-- between the lines: "note how the players move from a tactical
-- perspective. the space between players (and the lines) ... this is what
-- we are striving to achieve"). With brain_a.one_shape 1 the side holds
-- the same spread shape whether or not it has the ball, moved only by where
-- the ball is: every home's depth from our own goal line is stretched by
-- play_stretch and lifted by play_lift (of half the pitch), so with the
-- ball in the middle the back men stand about a quarter of the way up the
-- pitch, the midfield near halfway and the front men well into their half
-- (the kick-off spots themselves are all in our own half, bunched), and
-- that place slides with the ball as before. The side leans only
-- shape_lean (of half the pitch) up with the ball and back without it, in
-- place of push_up and drop_back, and its front men are no longer brought
-- level with the ball nor its back men to within step_up of it: who goes
-- beyond his place is left to the rules that send him (run.lua,
-- support.lua). So each line stays in its own part of the pitch, there is
-- room between the lines, and losing the ball does not leave the side up
-- the pitch. The back line, the men who stay up, `compact` and
-- line_screen work as above, from the stretched places. While a keeper
-- holds the ball every man stands on his stretched place. one_shape 2 is
-- the same with the front men still brought level with the ball (and the
-- back men to step_up) while we have it. 0 = as before.
--
-- THREE PHASES (plan 54; the owner, 27 Nov 2026: "each player can be moved
-- a few key anchor points in any direction ... across three phases of the
-- game defending, midfield, attacking. so i want a 3 phase formation
-- approach for our built in formations (so them applying custom tweaks
-- after that will hopefully just be applying by weighting)"). With
-- brain_a.phases 1 and a formation that gives every man three anchors
-- (match/config/formations.lua: def, mid, att), his place is a weighted
-- blend of them by how far up the pitch the ball is, in place of the
-- stretched kick-off spot and slide_along: all his defending anchor with
-- the ball phase_def of the way up or deeper, his midfield one at halfway,
-- his attacking one at phase_att or beyond. Everything else is ONE SHAPE
-- as above (slide_across, shape_lean, the level back line, the men who stay
-- up, compact), worked from the blended places. A side whose formation has
-- no anchors, or phases 0, plays ONE SHAPE as above.

local keep = require("match.sim.brains.a.keep")

local M = {}

local sqrt = math.sqrt

M.NAME = "shape"

--- The worth of holding shape: the default every other rule must beat.
M.DEFAULT = 0.5

-- ONE SHAPE (the header): 0 off, 1 on, 2 on with the front men still
-- brought level with the ball. Off unless every number it needs is there.
local function one_shape(cfg)
	local v = cfg.one_shape
	if type(v) ~= "number" or not (v >= 1) then
		return 0
	end
	if type(cfg.play_stretch) ~= "number" or type(cfg.play_lift) ~= "number" or type(cfg.shape_lean) ~= "number" then
		return 0
	end
	if not (cfg.play_stretch > 0) then
		return 0
	end
	return (v >= 2) and 2 or 1
end

-- THREE PHASES (plan 54; the header): is this side's place a blend of its
-- formation's three anchors? Only with brain_a.phases on, the numbers it
-- needs there, and a formation that gives every man all three.
local function phased(c)
	local cfg = c.cfg
	if type(cfg.phases) ~= "number" or not (cfg.phases >= 1) then
		return false
	end
	if type(cfg.shape_lean) ~= "number" or type(cfg.phase_def) ~= "number" or type(cfg.phase_att) ~= "number" then
		return false
	end
	if not (cfg.phase_def < 0.5 and cfg.phase_att > 0.5) then
		return false
	end
	local fx = c.state.fixture
	return type(fx.phased) == "table" and fx.phased[c.team] == true
end

--- THREE PHASES: is this side's place the blend of its formation's three
-- anchors (brain_a.phases on, its numbers there, every man with all three)?
-- Shared with brain b (plan 74), which stands on the same blend.
M.phased = phased

-- ONE SHAPE's setting for this side (THREE PHASES is always one shape), and
-- whether its places are the blend.
local function mode(c)
	local one, ph = one_shape(c.cfg), phased(c)
	if ph and one == 0 then
		one = 1
	end
	return one, ph
end

-- How far up the pitch the ball is as this side sees it: 0 = its own goal
-- line, 1 = the one it attacks.
local function ball_up(c)
	return (c.s * c.b.x + c.hl) / (2 * c.hl)
end

--- How far up the pitch the ball is as this side sees it (0 = its own goal
-- line, 1 = the one it attacks). Shared with brain b (plan 74).
M.ball_up = ball_up

-- THREE PHASES: player id's place (attack-relative depth from the centre
-- spot, and across) with the ball f of the way up the pitch: his defending
-- anchor at phase_def or deeper, his midfield one at halfway, his attacking
-- one at phase_att or beyond, a straight blend of the two nearest between.
local function phase_place(c, id, f)
	local cfg, s = c.cfg, c.s
	local fx = c.state.fixture
	local k1, k2, w = 2, 3, 0
	if f <= cfg.phase_def then
		k1, k2, w = 1, 1, 0
	elseif f >= cfg.phase_att then
		k1, k2, w = 3, 3, 0
	elseif f < 0.5 then
		k1, k2, w = 1, 2, (f - cfg.phase_def) / (0.5 - cfg.phase_def)
	else
		k1, k2, w = 2, 3, (f - 0.5) / (cfg.phase_att - 0.5)
	end
	local a1, c1 = s * fx.phase_x[k1][id], s * fx.phase_y[k1][id]
	local a2, c2 = s * fx.phase_x[k2][id], s * fx.phase_y[k2][id]
	return a1 + (a2 - a1) * w, c1 + (c2 - c1) * w
end

--- THREE PHASES: player id's blended anchor (attack-relative depth from the
-- centre spot, and across) with the ball f of the way up the pitch (see
-- phase_place). Shared with brain b (plan 74), so both read one blend.
M.anchor = phase_place

-- A home's depth in play (attack-relative x from the centre spot): the
-- kick-off depth `ha` itself, or with ONE SHAPE its distance from our own
-- goal line stretched by play_stretch and lifted by play_lift of hl.
local function play_depth(cfg, ha, hl)
	if one_shape(cfg) == 0 then
		return ha
	end
	return (ha + hl) * cfg.play_stretch + cfg.play_lift * hl - hl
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

-- How many of squad player i's team-mates have homes further up the pitch
-- than his (ties to the lower squad index).
local function ahead_of(c, i)
	local fx = c.state.fixture
	local squad = fx.squads[c.team]
	local s = c.s
	local mine = s * fx.home_x[squad[i]]
	local ahead = 0
	for j = 1, #squad do
		local a = s * fx.home_x[squad[j]]
		if a > mine or (a == mine and j < i) then
			ahead = ahead + 1
		end
	end
	return ahead
end

--- Is squad player i (nil: c.i, player c.p) one of the team's front men:
-- his home among the brain_a.attack_share of the side furthest up the
-- pitch (ties to the lower squad index)? Only where his home is counts,
-- never which formation.
function M.front(c, i)
	local n = #c.state.fixture.squads[c.team]
	return ahead_of(c, i or c.i) < math.floor(c.cfg.attack_share * n + 0.5)
end

--- Does squad player i (nil: c.i) stay up while they have the ball: his
-- home among the brain_a.stay_up furthest up the pitch (ties to the lower
-- squad index)?
function M.up(c, i)
	return ahead_of(c, i or c.i) < math.floor(c.cfg.stay_up)
end

--- Is player c.p one of the team's back men: his home among the
-- brain_a.back_share of the side nearest its own goal (ties to the lower
-- squad index)? Only where his home is counts, never which formation.
function M.back(c)
	local fx = c.state.fixture
	local squad = fx.squads[c.team]
	local s, me = c.s, c.p.id
	local mine = s * fx.home_x[me]
	local behind = 0
	for j = 1, #squad do
		local id = squad[j]
		local a = s * fx.home_x[id]
		if a < mine or (a == mine and j < c.i) then
			behind = behind + 1
		end
	end
	return behind < math.floor(c.cfg.back_share * #squad + 0.5)
end

--- The depth (attack-relative x) of our back line while they have the
-- ball: where the shape puts the middle of the back men (their homes'
-- average depth, moved with the ball by slide_along and dropped by
-- drop_back, as every place is), stepped up by line_up, and by line_high
-- of the ball's distance up the pitch from that (up to half the pitch; so
-- it holds higher while the ball is far from it and gives the ground back
-- as the ball comes at it), and never deeper
-- than `deepest` (a share of half the pitch behind halfway) nor higher
-- than line_top (a share of half the pitch up from our own goal line: 1 =
-- halfway). One depth for all of them: the line is level.
function M.line(c)
	local cfg = c.cfg
	local fx = c.state.fixture
	local squad = fx.squads[c.team]
	local s = c.s
	local k = math.floor(cfg.back_share * #squad + 0.5)
	if k < 1 then
		k = 1
	end
	-- the k deepest homes (ties to the lower squad index), averaged
	local one, ph = mode(c)
	local f = ball_up(c)
	local sum, last, last_j = 0, -1e18, 0
	for _ = 1, k do
		local best, bj = 1e18, 0
		for j = 1, #squad do
			local a = s * fx.home_x[squad[j]]
			if (a > last or (a == last and j > last_j)) and (a < best or (a == best and j < bj)) then
				best, bj = a, j
			end
		end
		if ph and bj > 0 then
			-- THREE PHASES: where the blend puts him now
			sum = sum + (phase_place(c, squad[bj], f))
		else
			sum = sum + best
		end
		last, last_j = best, bj
	end
	local back_off = cfg.drop_back
	if one ~= 0 then
		back_off = cfg.shape_lean
	end
	local L
	if ph then
		L = sum / k - back_off * c.hl + cfg.line_up * c.hl
	else
		L = play_depth(cfg, sum / k, c.hl) + cfg.slide_along * s * c.b.x - back_off * c.hl + cfg.line_up * c.hl
	end
	-- higher still while the ball is far from it: line_high of the ball's
	-- distance up the pitch from it (counted up to half the pitch)
	local far = s * c.b.x - L
	if far > c.hl then
		far = c.hl
	end
	if far > 0 then
		L = L + cfg.line_high * far
	end
	local lo, hi = -cfg.deepest * c.hl, (cfg.line_top - 1) * c.hl
	if hi < lo then
		hi = lo
	end
	return clamp(L, lo, hi)
end

--- His place in the team's shape now (world x, y), before any room is
-- made for our man on the ball. A brain built on this one may hand brain
-- a's pads a place object (brain.lua M.pads, c.place; brain b, plan 74):
-- its at(c) is asked first, for the man c.p (squad index c.i), and a
-- place it gives is his place; nil = brain a's own place below.
function M.place(c)
	if c.place ~= nil then
		local x, y = c.place.at(c)
		if x ~= nil then
			return x, y
		end
	end
	local cfg, P, s, b = c.cfg, c.P, c.s, c.b
	local p = c.p
	local fx = c.state.fixture
	local one, ph = mode(c)
	-- (a throw-in is held too, by its taker: that is not the keeper's ball)
	local live = P.held_team == 0 or c.state.fixture.restart ~= nil
	local ha, hc
	if ph then
		-- THREE PHASES: the blend for where the ball is (a keeper's ball: the
		-- midfield anchors, spread for his throw)
		ha, hc = phase_place(c, p.id, live and ball_up(c) or 0.5)
	else
		ha, hc = play_depth(cfg, s * fx.home_x[p.id], c.hl), s * fx.home_y[p.id]
	end
	local ta, tc = ha, hc
	if live then
		local fa, fc = s * b.x, s * b.y
		if not ph then
			ta = ha + cfg.slide_along * fa
		end
		tc = hc + cfg.slide_across * fc
		if P.poss == c.team then
			if one ~= 0 then
				-- ONE SHAPE: the same shape as without it, leaning up a little
				ta = ta + cfg.shape_lean * c.hl
			else
				ta = ta + cfg.push_up * c.hl
			end
			if one ~= 1 then
				-- the whole side commits forward: the front men come up at
				-- least level with the ball, the back players step up behind
				-- it, never more than step_up behind it
				local least = fa - cfg.step_up
				if M.front(c) then
					least = fa
				end
				if ta < least then
					ta = least
				end
			end
		elseif P.poss ~= 0 and M.up(c) then
			-- they have it and he stays up: level with their deepest
			-- outfield player, never deeper than stay_deep behind halfway
			ta = s * P.back[3 - c.team]
			if keep.onside_on(cfg) then
				-- ONSIDE: onside_gap behind our offside line, so he is onside
				-- the moment we win it
				local gap = cfg.onside_gap
				if not (gap >= 0) then
					gap = 0
				end
				local cap = s * P.off[c.team] - gap
				if ta > cap then
					ta = cap
				end
			end
			if ta < -cfg.stay_deep then
				ta = -cfg.stay_deep
			end
		elseif P.poss ~= 0 then
			-- they have it: the back men hold one line, level with each
			-- other, that moves with the ball; everybody else is in front of
			-- it and no further than `compact` up from it
			if one ~= 0 then
				ta = ta - cfg.shape_lean * c.hl
			else
				ta = ta - cfg.drop_back * c.hl
			end
			if cfg.back_share > 0 then
				local L = M.line(c)
				if M.back(c) then
					ta = L
				else
					ta = clamp(ta, L + cfg.line_screen, L + cfg.compact)
				end
			end
		end
	end
	local edge = cfg.edge_room
	ta = clamp(ta, -cfg.deepest * c.hl, c.hl - edge)
	tc = clamp(tc, -(c.hw - edge), c.hw - edge)
	return s * ta, s * tc
end

--- (tx, ty) moved out of the way of our own man on the ball, if it is in
-- it: not near the ball, and not in the lane he is running along.
function M.clear(c, tx, ty)
	local cfg, P, s, b = c.cfg, c.P, c.s, c.b
	local p = c.p
	if P.owner_team == c.team and P.owner ~= p.id then
		local o = c.state.players[P.owner]
		local keep = cfg.keep_clear
		local edge = cfg.edge_room
		local ox, oy = o.fx, o.fy -- the way he faces
		local dx, dy = tx - b.x, ty - b.y
		local along = dx * ox + dy * oy
		local across = dx * oy - dy * ox -- + = to his right
		local lane = cfg.carry_look + keep
		if dx * dx + dy * dy < keep * keep or (along > 0 and along < lane and across < keep and across > -keep) then
			-- step out to the side he is already on (his own side of the
			-- pitch on a tie), level with where he would have stood
			local side = across
			if side == 0 then
				-- a tie: toward his own flank (hc + = his left as he attacks),
				-- or, with the man on the ball facing straight across, up the
				-- pitch; worked out in the team's own terms so both teams step
				-- out as mirror images
				local hc = s * c.state.fixture.home_y[p.id]
				side = -s * ox * hc
				if side == 0 then
					side = s * oy
				end
				if side == 0 then
					side = 1
				end
			end
			side = (side > 0) and 1 or -1
			if along < 0 then
				along = 0
			end
			tx = b.x + ox * along + oy * side * keep
			ty = b.y + oy * along - ox * side * keep
			tx = clamp(tx, -(c.hl - edge), c.hl - edge)
			ty = clamp(ty, -(c.hw - edge), c.hw - edge)
		end
	end
	return tx, ty
end

--- Where player c.p should stand now (world x, y).
function M.target(c)
	local tx, ty = M.place(c)
	return M.clear(c, tx, ty)
end

function M.score(c)
	return M.DEFAULT
end

function M.act(c, f)
	local tx, ty = M.target(c)
	c.mind.tx[c.i], c.mind.ty[c.i] = tx, ty
	-- standing near our own man on the ball he must not drift into it: a
	-- body inside keep_clear moves at once, whatever the bands
	local P, p, b = c.P, c.p, c.b
	local band_out = c.cfg.restart_band
	if P.owner_team == c.team and P.owner ~= p.id then
		local dx, dy = p.x - b.x, p.y - b.y
		local keep = c.cfg.keep_clear
		if dx * dx + dy * dy < keep * keep then
			band_out = c.cfg.arrive_band
		end
	end
	c.pad.go(f, p, tx, ty, c.cfg.arrive_band, band_out)
end

return M
