-- match/sim/brains/a/pass.lua
-- Intent "pass" (brain a, on the ball): a tap with the stick on one of the 8
-- ways. A tap finds the team-mate in the funnel of that way, on its own way
-- and at the pace that gets it to his feet (the sought pass,
-- match/sim/seek.lua), or with nobody there goes along it into space.
-- Perception has judged the ball each tap would really be (percept.lm.. lw:
-- who of ours could take it first, when, where (for a sought pass only the
-- man it is for counts); who of theirs could get to it first, when; when it
-- would reach a wall or an end line; lto, lux, luy, lsp: who it is for, its
-- way and pace). Everything below is measured on that ball. A line is ON
-- when:
--   * a team-mate takes it at least the RISK MARGIN (below) before any
--     opponent can get to it (back_margin_ticks for a ball played back
--     toward his own goal line: he plays that only when it is certain), at
--     least wall_margin_ticks before it would reach a wall or an end line
--     (he never kicks at a wall), at least pass_min_length from the ball
--     (no little balls a presser can cover both ends of);
--   * it would not roll into his own goal if nobody touched it
--     (own_goal_margin outside a post counts as in), and on its way to the
--     team-mate it does not come within keeper.claim_dist of the middle of
--     his own goal (his own keeper would collect it first);
--   * a tap that way would really be a pass: facing the goal line within
--     kick.finish_range of the goal a tap is the finish, a shot (M.finish),
--     so it is never played as a pass;
--   * and it gains something: at least pass_min_gain metres toward the goal
--     they attack (or nearer the middle of it: THE BALL ACROSS, below); or it is any safe ball (square or back) while he is
--     under pressure (an opponent can be on him within pressure_ticks) or
--     has no run ahead (carry.lua's AHEAD band, c.ahead): with nothing on
--     going forward he keeps the ball moving rather than run with it.
--   * and he can turn to it without losing the ball (perceive.turn_kept),
--     and may face that way (face.lua NEVER TURN BACK);
--   * FACE IT FIRST (brain_a.face_first, face.lua): the ball surely leaves
--     within the 8-way sector of d (M.sector_ok), so the wide look is never
--     used and the funnel never finds a man off his facing; and he plays it
--     only once he has faced d for face_ticks (brain.lua TURN FIRST: until
--     then he runs along d, M.act).
--   * NEVER STRAIGHT BACK (the owner, 24 Nov 2026: "CPU should never pass
--     back to the player who passed it to him"): the ball must not go to
--     the team-mate who gave him this ball (perception's giver, percept.gv;
--     c.giver): not a tap the funnel would play to him (lto), and not a
--     ball into space he would be the first of us to (lm). Nor a tap whose
--     funnel could find the giver after all by the time it is struck (the
--     funnel picks its man at the strike, kick_delay_ticks on, and men
--     move: M.giver_risk). Absolute: if that is the only pass on, he
--     carries or shoots instead. It lasts while he keeps that ball; the man
--     he passes to may play it to the giver.
-- THE BALL ACROSS (plan 44 step 2: a ball across the box to a man
-- arriving). From wide of their penalty area and level with it (near their
-- goal line), a pass the team-mate first takes inside their penalty area
-- gains what it brings the ball nearer the middle of their goal, when that
-- is more than it gains up the pitch (M.across_gain): so a square ball or a
-- cut-back to a man at the near post, far post or spot is a ball forward,
-- and is judged with the risk margin of its prize, not back_margin_ticks.
-- Only at risk above 0: at risk 0 a ball forward is one that gains ground
-- up the pitch, as before.
-- THE RISK MARGIN (the owner, 24 Nov 2026: the CPU is "too accurate"; a
-- side should take risks): the bigger the prize, the closer the race he
-- plays it into. The PRIZE of a ball (M.prize, 0..1) is judged where the
-- team-mate first takes it: brain_a.risk_behind of it if that is beyond
-- their back line (their deepest outfield player), and the rest by how far
-- up their half it is (nothing in our own half, all of it on their goal
-- line). The margin is pass_margin_ticks - risk * risk_ticks * prize
-- (M.margin), so at risk 0 it is pass_margin_ticks whatever the ball, and
-- at full risk a ball in behind near their goal may be played at an even
-- or slightly losing race. A ball back toward his own goal line keeps
-- back_margin_ticks. Where the team-mate will really take it is still
-- judged with no less than an even race (M.take_point).
-- Worth (the bands of worth.lua): a pass that gains pass_min_gain is a ball
-- FORWARD, played before any run with the ball, worth pass_gain * (gain /
-- gain_scale, 0..1) plus prize_worth * its prize where he will take it
-- within its band (so the ball in behind near goal beats a short gain); any other safe pass (square or back,
-- open only under pressure or with no run ahead) is in the SAFE band, below
-- a run ahead into space, pass_gain * (gain / gain_scale, -1..1) within it. Whether a pass gains pass_min_gain is judged where the
-- team-mate could first take it; what it is worth is measured where he will
-- really take it as he chooses it himself (go.lua: the best safe point,
-- receive_slack_ticks early, or named_slack_ticks for a ball to a man),
-- never less than at the first point. So a
-- ball into a runner's path is worth more than one to a man standing
-- still, and a team-mate who waits for the ball never makes a pass worth
-- less than before. The receiver is the man the tap finds (into space:
-- whoever perception says is first to the ball); once it is struck the team
-- makes him first man (brain.lua) and his own "go" takes him onto it.
-- THE PASS BACK TO THE KEEPER (plan 82 B; brain_a.back_keeper 1, with
-- pass.keeper 1: a tap may find his own keeper, funnel.lua THE KEEPER, and
-- perception then counts no man of ours as taking it, so no line above is
-- ever on to him). Seldom, by its own rule (M.back_keeper): only when NO
-- line above is on, he is in his own third (the ball no further up than a
-- third of the pitch from his own goal line), and he is pressed
-- (pressure_ticks): a tap whose ball goes to his keeper (lto) is on when he
-- can turn to it (and, with face_first, it surely leaves within that way's
-- sector), the keeper did not give him this ball, it would not reach a
-- line first, and no opponent can be on the keeper (his body on the ball,
-- from where each stands now) before back_margin_ticks after it gets to
-- him (the pace table from the tap's pace). It is the lowest SAFE ball, so
-- a run ahead still comes first. At the commit it is judged afresh
-- (M.confirm). Where it goes is then his keeper's (keeper_feet.lua).
-- At the look that commits to a pass, the chosen facing is judged once more
-- from the pitch as it is that tick (M.confirm: perceive.tap_line, one
-- facing, not eight); no longer on, he does the best of the rest.

local trig = require("match.sim.trig")
local perceive = require("match.sim.perceive")
local go = require("match.sim.brains.a.go")
local worth_of = require("match.sim.brains.a.worth")
local face = require("match.sim.brains.a.face")
local funnel = require("match.sim.funnel")

local M = {}

M.NAME = "pass"

local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local sqrt = math.sqrt

-- One man's place in the funnel of a kick along unit facing (fx, fy) from
-- (ox, oy), taken over every point within u of (x, y): with best = true his
-- best case (could he be in it, and the lowest score he could have), with
-- best = false his worst (is he surely in it, and the highest score he
-- could have). arc ~= nil: the funnel's score, dist * (1 + (1 - dot) /
-- arc) (the sought pass and the low through ball: match/sim/funnel.lua);
-- nil: the high through ball's, dist (through.target). Returns in, score.
local function funnel_bound(x, y, ox, oy, fx, fy, u, share, range, arc, best)
	local dx, dy = x - ox, y - oy
	local dd = sqrt(dx * dx + dy * dy)
	if dd <= u then
		return best, 0 -- he could be anywhere about the ball
	end
	local cs = (dx * fx + dy * fy) / dd -- cos of his angle off the facing
	local sn = 1 - cs * cs
	sn = sn > 0 and sqrt(sn) or 0
	local sa = u / dd -- sin of the most u can turn that angle
	local ca = sqrt(1 - sa * sa)
	local dist, dot
	if best then
		dist = dd - u
		if cs >= ca then
			dot = 1
		else
			dot = cs * ca + sn * sa -- cos(angle - turn)
		end
	else
		dist = dd + u
		dot = cs * ca - sn * sa -- cos(angle + turn)
	end
	if dist > range or dot < share then
		return false, 0
	end
	if arc ~= nil then
		return true, dist * (1 + (1 - dot) / arc)
	end
	return true, dist
end

M.funnel_bound = funnel_bound

--- FACE IT FIRST (face.lua): will the tap along facing d, by the line facts
-- F, surely leave within d's 8-way sector (22.5 degrees either side)? The
-- man the funnel finds is picked at the strike, kick_delay_ticks on, from
-- where everybody is then, and men move: each team-mate is taken where his
-- run takes him by then, but he may have turned meanwhile (twice his pace
-- a tick, every tick), and the ball's own place may be a tick of his run
-- out (pass.giver_risk's bounds). It does when the man it is for (F.lto)
-- is surely in the funnel (so the wide look never comes) and surely in the
-- sector, and every other team-mate the funnel could find instead (he
-- could be in it with a score no worse than that man's) is surely in the
-- sector too; for a tap into space (nobody found), when nobody the funnel
-- or the wide look could find is anywhere but surely in the sector.
function M.sector_ok(c, d, F)
	local state, P, p = c.state, c.P, c.p
	local pc = state.cfg.pass
	if pc == nil or not (pc.arc > 0) then
		return true -- no funnel: every tap goes along his facing
	end
	local cos = face.cos_of(state, p)
	local fx, fy = DIR_X[d], DIR_Y[d]
	local ox, oy = F.lox[d], F.loy[d]
	local ahead = math.floor(state.cfg.perceive.kick_delay_ticks)
	local adt = ahead * state.dt
	local slack = P.v[p.id]
	local arc = funnel.arc_of(state, p, pc.arc) -- (pass.aim 2: his own funnel)
	local share = 1 - arc
	local range = pc.range
	local wide = pc.arc_wide
	local wshare = nil
	if wide ~= nil and wide > arc then
		wshare = 1 - wide
	end
	local players = state.players
	local q = F.lto[d]
	local qs = 1e18 -- the worst score the man it is for could have (none: any)
	if q ~= 0 then
		local m = players[q]
		local u = 2 * P.v[q] * ahead + slack
		local mx, my = m.x + m.vx * adt, m.y + m.vy * adt
		local inq, sq = funnel_bound(mx, my, ox, oy, fx, fy, u, share, range, arc, false)
		if not inq then
			return false -- he may be found only by the wide look, or not at all
		end
		if not funnel_bound(mx, my, ox, oy, fx, fy, u, cos, 1e18, nil, false) then
			return false -- he may be off the sector
		end
		qs = sq
	end
	for k = 1, #players do
		local o = players[k]
		if o.team == p.team and o.id ~= p.id and o.id ~= q and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then -- (as the funnel: never a floored man, plan 65, nor a sliding one, plan 77)
			local u = 2 * P.v[o.id] * ahead + slack
			local mx, my = o.x + o.vx * adt, o.y + o.vy * adt
			local could, so = funnel_bound(mx, my, ox, oy, fx, fy, u, share, range, arc, true)
			local found = could and so <= qs
			if not found and q == 0 and wshare ~= nil then
				found = funnel_bound(mx, my, ox, oy, fx, fy, u, wshare, range, nil, true) -- the wide look
			end
			if found and not funnel_bound(mx, my, ox, oy, fx, fy, u, cos, 1e18, nil, false) then
				return false
			end
		end
	end
	return true
end

--- Could the kick along facing d, struck `ahead` ticks from now from (ox,
-- oy), find the giver (c.giver) after all? The man it finds is picked at the
-- strike, from where everybody is then: the giver and q (the man it is
-- judged to go to, 0 = nobody) are taken where their runs take them by
-- then, but either may have turned meanwhile (twice his pace a tick, every
-- tick), and `slack` metres more (the ball's own place). kind "tap": the
-- sought pass's funnel (pass.arc, pass.range: the lowest dist * (1 + off);
-- and, with nobody surely in it, its wide look, pass.arc_wide); "low": the
-- low through ball's, the same funnel with the through ball's keys
-- (through.arc, through.arc_wide, through.range; through.low_target, plan
-- 78); "high": the high ball's (through.arc: the nearest).
-- range: the funnel's reach instead (nil: pass.range or through.range; the
-- high ball's is through.high_range). True when the giver could be in it
-- and could beat q to it.
function M.giver_risk(c, d, ox, oy, ahead, slack, kind, q, range)
	local g = c.giver
	if g == 0 then
		return false
	end
	local state, P = c.state, c.P
	local x = state.players[g]
	local kc = (kind == "tap") and state.cfg.pass or state.cfg.through
	if kc == nil or not (kc.arc > 0) then
		return false
	end
	local seeks = kind ~= "high" -- (the funnel's score and its wide look)
	local karc = kc.arc
	if seeks then
		karc = funnel.arc_of(state, c.p, karc) -- (pass.aim 2: his own funnel)
	end
	local share = 1 - karc
	range = range or kc.range
	local arc = seeks and karc or nil
	local fx, fy = DIR_X[d], DIR_Y[d]
	local adt = ahead * state.dt
	local ux = 2 * P.v[g] * ahead + slack
	local gx, gy = x.x + x.vx * adt, x.y + x.vy * adt
	local inx, sx = funnel_bound(gx, gy, ox, oy, fx, fy, ux, share, range, arc, true)
	if not inx then
		-- THE WIDE LOOK (seek.lua, pass.arc_wide): with nobody surely in the
		-- funnel, a giver in the wider look could still be found
		local wide = seeks and kc.arc_wide or nil
		if wide == nil or not (wide > karc) or not funnel_bound(gx, gy, ox, oy, fx, fy, ux, 1 - wide, range, nil, true) then
			return false
		end
		local mq = q ~= 0 and state.players[q]
		if mq then
			local uq = 2 * P.v[q] * ahead + slack
			if funnel_bound(mq.x + mq.vx * adt, mq.y + mq.vy * adt, ox, oy, fx, fy, uq, share, range, arc, false) then
				return false -- q is surely in the funnel: the wide look never comes
			end
		end
		return true
	end
	local m = q ~= 0 and state.players[q]
	if not m then
		return true -- nobody else is surely in it
	end
	local uq = 2 * P.v[q] * ahead + slack
	local inq, sq = funnel_bound(m.x + m.vx * adt, m.y + m.vy * adt, ox, oy, fx, fy, uq, share, range, arc, false)
	return not inq or sx <= sq
end

--- Would the pass along d, from where it leaves his foot to where the
-- team-mate could first take it, come within keeper.claim_dist of the
-- middle of his own goal? There his own keeper collects a slow ball first:
-- he never plays it across his own goalmouth. (F: the line facts, nil =
-- perception's.)
function M.across_own_goal(c, d, F)
	local state, P = c.state, F or c.P
	local own = state.geom.goals[state.teams[c.team].defends]
	local ax, ay = P.lox[d], P.loy[d]
	local ex, ey = P.lmx[d] - ax, P.lmy[d] - ay
	local qx, qy = own.line_x - ax, -ay
	local len2 = ex * ex + ey * ey
	local t = 0
	if len2 > 0 then
		t = (qx * ex + qy * ey) / len2
		if t < 0 then
			t = 0
		elseif t > 1 then
			t = 1
		end
	end
	local dx, dy = ax + ex * t - own.line_x, ay + ey * t
	local claim = state.cfg.keeper.claim_dist
	return dx * dx + dy * dy < claim * claim
end

-- A pass line's point rel ticks from now (scratch, set before use): where
-- the ball is (rolled: its bottom on the grass), or nowhere yet before it is
-- struck.
local LP = {}
local function line_at(rel)
	local k = rel - LP.lead
	if k < 0 then
		return LP.x, LP.y, 1e18
	end
	if k > LP.n then
		k = LP.n
	end
	local s = LP.tab[LP.base + k] - LP.p0
	return LP.x + LP.ux * s, LP.y + LP.uy * s, 0
end

--- Where the team-mate first to line d would take the pass, as he would
-- choose it himself (go.lua: the best safe point, not the earliest), with
-- `margin` ticks over every opponent (never less than 0: a ball played
-- into a race is reckoned taken no later than they could get there).
-- Returns x, y (the earliest point if the window is empty). (F: the line
-- facts, nil = perception's; the tables are perception's.)
function M.take_point(c, d, margin, F)
	local P, cfg = F or c.P, c.cfg
	local T = c.P
	local lo = P.lmt[d]
	if margin < 0 then
		margin = 0
	end
	local hi = P.lot[d] - margin
	if P.lw[d] - cfg.wall_margin_ticks < hi then
		hi = P.lw[d] - cfg.wall_margin_ticks
	end
	local mate = c.state.players[P.lm[d]]
	if mate == nil or hi < lo then
		return P.lmx[d], P.lmy[d]
	end
	local pc = c.state.cfg.perceive
	LP.x, LP.y, LP.ux, LP.uy = P.lox[d], P.loy[d], P.lux[d], P.luy[d]
	local kb = P.lkb[d]
	if kb >= 0 then
		LP.tab, LP.base, LP.n, LP.p0 = T.ms, kb, T.mn - kb, T.ms[kb] -- a sought pass: the pace table from its pace
	else
		LP.tab, LP.base, LP.n, LP.p0 = T.ps, 0, T.pn, 0 -- into space: the pass table
	end
	LP.lead = math.floor(pc.kick_delay_ticks) - 1
	local early = pc.receive_slack_ticks
	if P.lto[d] ~= 0 then
		early = pc.named_slack_ticks -- a ball to a man: he knows it is his
	end
	local rel, x, y = go.choose(c, mate, lo, hi, math.floor(early), line_at)
	if rel < 0 then
		return P.lmx[d], P.lmy[d]
	end
	return x, y
end

--- Would the ball his tap along facing d really is (perception's lux, luy:
-- to the man it finds, or along d), struck from the ball's place and left
-- alone, roll on into his own goal (cross his own goal line within
-- brain_a.own_goal_margin outside a post)? He never plays that ball. (F:
-- the line facts, nil = perception's.)
function M.into_own_goal(c, d, F)
	local state, b = c.state, c.b
	local geom = state.geom
	local own = geom.goals[state.teams[c.team].defends]
	local P = F or c.P
	local ux, uy = P.lux[d], P.luy[d]
	local toward = own.side * ux
	if not (toward > 0) then
		return false
	end
	local gap = geom.half_length - own.side * b.x
	local y = b.y + uy * gap / toward
	if y < 0 then
		y = -y
	end
	return y <= geom.post_y + c.cfg.own_goal_margin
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

--- The prize of a ball taken at (x, y), 0..1 (THE RISK MARGIN).
function M.prize(c, x, y)
	local cfg, s = c.cfg, c.s
	local along = clamp(s * x / c.hl, 0, 1)
	local share = clamp(cfg.risk_behind, 0, 1)
	local behind = 0
	if s * x > s * c.P.back[3 - c.team] then
		behind = 1
	end
	return (1 - share) * along + share * behind
end

--- The margin in ticks a ball forward first taken at (x, y) must be on by
-- (THE RISK MARGIN): pass_margin_ticks less risk * risk_ticks * its prize.
function M.margin(c, x, y)
	local cfg = c.cfg
	return cfg.pass_margin_ticks - clamp(cfg.risk, 0, 1) * cfg.risk_ticks * M.prize(c, x, y)
end

--- THE BALL ACROSS: from where the ball is, how many metres nearer the
-- middle of their goal a pass first taken at (x, y) brings it, when it is a
-- ball across into their box (see the header), else nil.
function M.across_gain(c, x, y)
	local cfg, b = c.cfg, c.b
	if not (cfg.risk > 0) then
		return nil
	end
	local geom = c.state.geom
	local gs = c.goal.side
	local hw = geom.penalty_area_half_width
	if not (gs * b.x >= geom.penalty_area_x) or not (b.y > hw or b.y < -hw) then
		return nil -- he is not wide of their box, level with it
	end
	if not (gs * x >= geom.penalty_area_x) or not (y <= hw and y >= -hw) then
		return nil -- not taken in their box
	end
	local gx = c.gx
	return sqrt((gx - b.x) * (gx - b.x) + b.y * b.y) - sqrt((gx - x) * (gx - x) + y * y)
end

--- What line d gains, by the line facts F: metres up the pitch to where
-- the team-mate first takes it, or THE BALL ACROSS's gain when that is more.
function M.line_gain(c, F, d)
	local gain = c.s * (F.lmx[d] - c.b.x)
	local ag = M.across_gain(c, F.lmx[d], F.lmy[d])
	if ag ~= nil and ag > gain then
		return ag, true
	end
	return gain, false
end

--- The margin line d is judged with, by the line facts F: back_margin_ticks
-- for a ball toward his own goal line (not a ball across: see the header),
-- else M.margin where the team-mate first takes it.
function M.line_margin(c, F, d)
	if c.s * F.lux[d] < 0 and M.across_gain(c, F.lmx[d], F.lmy[d]) == nil then
		return c.cfg.back_margin_ticks
	end
	return M.margin(c, F.lmx[d], F.lmy[d])
end

--- Would a tap along d be the finish, not a pass (kick.style: facing the
-- goal line he attacks, within kick.finish_range of the middle of its goal)?
function M.finish(c, d)
	local state, p = c.state, c.p
	local fr = state.cfg.kick.finish_range
	local g = c.goal
	if not (fr > 0) or not (g.side * DIR_X[d] > 0) then
		return false
	end
	local gap = state.geom.half_length - g.side * p.x
	return gap >= 0 and gap * gap + p.y * p.y <= fr * fr
end

--- True when an opponent can be on the ball within brain_a.pressure_ticks.
function M.pressed(c)
	return c.P.first_t[3 - c.team] <= c.cfg.pressure_ticks
end

--- Is the tap along facing d safe to play, by the line facts F (perception's,
-- or judged afresh: M.confirm)? Returns ok, the first rule that fails (nil
-- when ok: "nobody", "giver", "turn", "sector", "wall", "margin", "short",
-- "own_goal", "across", "finish", in the order they are tested) and the
-- margin it is judged with.
function M.line_check(c, F, d)
	local cfg, b = c.cfg, c.b
	local mt = F.lmt[d]
	local margin = M.line_margin(c, F, d)
	if F.lm[d] == 0 then
		return false, "nobody", margin
	end
	local giver = c.giver
	if giver ~= 0 then
		-- never straight back to the man who gave him the ball
		if F.lto[d] == giver or F.lm[d] == giver then
			return false, "giver", margin
		end
		local ahead = math.floor(c.state.cfg.perceive.kick_delay_ticks)
		if M.giver_risk(c, d, F.lox[d], F.loy[d], ahead, 0, "tap", F.lto[d]) then
			return false, "giver", margin
		end
	end
	if not c.turn_ok[d] then
		return false, "turn", margin
	end
	if face.first_on(cfg) and not M.sector_ok(c, d, F) then
		return false, "sector", margin -- FACE IT FIRST: it may not leave the way he faces
	end
	if F.lw[d] - mt < cfg.wall_margin_ticks then
		return false, "wall", margin
	end
	if F.lot[d] - mt < margin then
		return false, "margin", margin
	end
	local lx, ly = F.lmx[d] - b.x, F.lmy[d] - b.y
	if lx * lx + ly * ly < cfg.pass_min_length * cfg.pass_min_length then
		return false, "short", margin
	end
	if M.into_own_goal(c, d, F) then
		return false, "own_goal", margin
	end
	if M.across_own_goal(c, d, F) then
		return false, "across", margin
	end
	if M.finish(c, d) then
		return false, "finish", margin
	end
	return true, nil, margin
end

--- THE PASS BACK TO THE KEEPER (see the header): may he play the tap
-- along d, by the line facts F, to his own keeper? Returns ok and the
-- keeper.
function M.keeper_line(c, F, d)
	local state, P, cfg = c.state, c.P, c.cfg
	local fx = state.fixture
	local k = state.players[fx.keepers[c.team] or 0]
	if k == nil or F.lto[d] ~= k.id or k.id == c.giver or not c.turn_ok[d] then
		return false, k
	end
	if face.first_on(cfg) and not M.sector_ok(c, d, F) then
		return false, k
	end
	-- when it gets to him: the pace table from the tap's pace
	local kb = F.lkb[d]
	if not (kb >= 0) then
		return false, k
	end
	local dx, dy = k.x - F.lox[d], k.y - F.loy[d]
	local dist = sqrt(dx * dx + dy * dy)
	local ms, mn = P.ms, P.mn
	local t = -1
	for j = kb, mn do
		if ms[j] - ms[kb] >= dist then
			t = j - kb
			break
		end
	end
	if t < 0 then
		return false, k -- it would stop short of him
	end
	t = t + math.floor(state.cfg.perceive.kick_delay_ticks) - 1
	if F.lw[d] <= t then
		return false, k
	end
	local reach = perceive.contact_reach(state)
	local squad = fx.squads[3 - c.team]
	local players = state.players
	for i = 1, #squad do
		local o = players[squad[i]]
		if not o.out and perceive.time_to(P, o, k.x, k.y, reach) < t + cfg.back_margin_ticks then
			return false, k
		end
	end
	return true, k
end

--- THE PASS BACK TO THE KEEPER (see the header): is it the time for it
-- (the knob, his own third, pressed)?
function M.back_time(c)
	local cfg = c.cfg
	local on = cfg.back_keeper
	if not (type(on) == "number" and on >= 1) then
		return false
	end
	local pc = c.state.cfg.pass
	if pc == nil or not (type(pc.keeper) == "number" and pc.keeper >= 1) then
		return false
	end
	return c.s * c.b.x <= -c.hl / 3 and M.pressed(c)
end

--- Judges all 8 lines into c.lok[d] (1 = on) and c.ls[d]; returns the best
-- score and way (score -1e9, way 0 when no line is on).
function M.score(c)
	local cfg, P, p, b = c.cfg, c.P, c.p, c.b
	local lok, ls = c.lok, c.ls
	for d = 1, 8 do
		lok[d], ls[d] = 0, -1e9
	end
	if P.lc ~= p.id then
		return -1e9, 0
	end
	local pressed = M.pressed(c)
	local best, best_d = -1e9, 0
	for r = 1, 8 do
		local d = c.world_dir[r]
		local ok, _, margin = M.line_check(c, P, d)
		if ok then
			-- whether it is on at all is judged where he could first take it
			-- (as before); what it is worth, where he will really take it
			local gain = M.line_gain(c, P, d)
			local forward = gain >= cfg.pass_min_gain
			if forward or pressed or not c.ahead then
				local tx, ty = M.take_point(c, d, margin)
				c.ltx[d], c.lty[d] = tx, ty
				local worth = c.s * (tx - b.x)
				if worth < gain then
					worth = gain -- never worth less than it was: a team-mate who waits for it must not make him hold the ball
				end
				-- a ball forward is played now, before any run with it; a
				-- ball square or back only to get out of trouble (worth.lua)
				local sc
				if forward then
					sc = worth_of.at(worth_of.FORWARD, cfg.pass_gain * clamp(worth / cfg.gain_scale, 0, 1) + cfg.prize_worth * M.prize(c, tx, ty))
				else
					sc = worth_of.at(worth_of.SAFE, cfg.pass_gain * clamp(worth / cfg.gain_scale, -1, 1))
				end
				lok[d], ls[d] = 1, sc
				if sc > best then
					best, best_d = sc, d
				end
			end
		end
	end
	if best_d == 0 and M.back_time(c) then
		-- THE PASS BACK TO THE KEEPER (see the header): no other pass is on
		for r = 1, 8 do
			local d = c.world_dir[r]
			local ok, k = M.keeper_line(c, P, d)
			if ok and best_d == 0 then
				local sc = worth_of.at(worth_of.SAFE, -worth_of.INNER)
				c.ltx[d], c.lty[d] = k.x, k.y
				lok[d], ls[d] = 1, sc
				best, best_d = sc, d
			end
		end
	end
	return best, best_d
end

-- The facing judged afresh at the moment he commits (M.confirm): arrays
-- written at one index only (scratch, rewritten before every read).
local F = { lm = {}, lmt = {}, lmx = {}, lmy = {}, lo = {}, lot = {}, lw = {}, lox = {}, loy = {}, lto = {}, lux = {}, luy = {}, lsp = {}, lkb = {} }

--- At the look that would commit to the tap along d: judge that one facing
-- afresh from the state as it is now (perceive.tap_line: the man the funnel
-- finds now, the way, the pace), and is it still ON by the same rules
-- (M.line_check, and still a ball forward or a ball he may play square or
-- back)? If so, where the team-mate will take it goes into c.ltx, c.lty.
function M.confirm(c, d)
	local cfg = c.cfg
	local P = c.P
	if P.lt == P.tick then
		return true -- his lines were judged on the tick perception describes: they are the pitch as it is now
	end
	perceive.tap_line(c.state, c.p, d, F)
	local k = c.state.players[c.state.fixture.keepers[c.team] or 0]
	if k ~= nil and F.lto[d] == k.id then
		-- THE PASS BACK TO THE KEEPER (see the header), judged afresh
		if not M.back_time(c) or not M.keeper_line(c, F, d) then
			return false
		end
		c.ltx[d], c.lty[d] = k.x, k.y
		return true
	end
	local ok, _, margin = M.line_check(c, F, d)
	if not ok then
		return false
	end
	local gain = M.line_gain(c, F, d)
	if not (gain >= cfg.pass_min_gain or M.pressed(c) or not c.ahead) then
		return false
	end
	c.ltx[d], c.lty[d] = M.take_point(c, d, margin, F)
	return true
end

--- The tap: one tick of the button (brain.lua starts it only once
-- M.confirm has found the facing still on) (pad.lua runs the press and the
-- follow-through, which keeps the stick on the line so it goes straight).
function M.start(c, d)
	c.pad.kick_start(c.mind, c.i, d, 1, 0)
	local P = c.P
	c.mind.tx[c.i], c.mind.ty[c.i] = c.ltx[d], c.lty[d]
end

--- TURN FIRST (brain.lua): while he turns to the pass before playing it
-- he runs along its way (mind.dir), the stick on it; with c.cfg.carry_look
-- as where he is going.
function M.turning(c, f)
	local mind, i = c.mind, c.i
	if mind.k_phase[i] ~= 0 or mind.kw[i] ~= 1 then
		return false
	end
	local d = mind.dir[i]
	mind.tx[i] = c.b.x + DIR_X[d] * c.cfg.carry_look
	mind.ty[i] = c.b.y + DIR_Y[d] * c.cfg.carry_look
	c.pad.stick(f, d)
	return true
end

function M.act(c, f)
	if M.turning(c, f) then
		return true
	end
	if not c.pad.kick_step(c.state, c.mind, c.i, c.p, f) then
		c.pad.stand(f)
		return false
	end
	return true
end

return M
