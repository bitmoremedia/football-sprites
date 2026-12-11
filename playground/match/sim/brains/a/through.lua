-- match/sim/brains/a/through.lua
-- Intent "through" (brain a, on the ball): the low through ball, Triangle
-- (match/sim/through.lua), the same button a human presses. Pressed with
-- the stick on facing d, the sim plays it into the space ahead of the
-- team-mate a tap pass along d would find (through.low_target: the funnel
-- of d, then the wide look; plan 78), toward their goal, at the softest pace
-- that gets it there just before him and that he runs onto in his stride
-- (through.aim_for); perception has
-- judged, for each facing, where that ball would go, how hard, and who
-- gets to it first (perceive.lua: wt, wpx, wpy, wux, wuy, wsp, wkb, wm,
-- wmt, wmx, wmy, wo, wot, ww). He plays it along facing d when:
--   * there is a team-mate it is aimed for, and he can get to it (wm is
--     him: perception judges only him, as for a tap to a man);
--   * it is safe by the same rules as a pass: he takes it the risk margin
--     (pass.margin, judged where he first takes it: smaller the bigger the
--     prize, so a ball in behind near their goal may be a race) before any
--     opponent could get to it, and wall_margin_ticks before it would reach
--     a wall or an end line;
--   * it gains ground (pass_min_gain) and is no shorter than
--     pass_min_length, both where he will take it as he chooses it himself
--     (go.lua: the best safe point on its path): a through ball is only
--     ever a ball forward;
--   * FACE IT FIRST (brain_a.face_first, face.lua), as brain_a.face_through
--     says (M.mode): 1 = he plays it only once he has faced d for
--     face_ticks (brain.lua TURN FIRST) and it would leave within the 8-way
--     sector of d as judged at the press (M.confirm); 2 = and surely does
--     (M.sector_ok, M.hull_ok); 0 = no facing check;
--   * he can turn to d without losing the ball (perceive.turn_kept) and may
--     face that way (face.lua NEVER TURN BACK), and it
--     would not be the finish (within kick.finish_range of the goal a tap
--     toward its goal line is a shot; the sim does not play it there);
--   * it is not for the team-mate who gave him this ball (c.giver,
--     perception's gv), and could not be by the time it is struck (it finds
--     its man then: pass.giver_risk): never straight back to him
--     (pass.lua).
-- Worth: the FORWARD band (worth.lua), with a pass that gains ground:
-- pass_gain * (gain / gain_scale, 0..1) plus prize_worth * its prize
-- (pass.prize), plus brain_a.through_behind when he takes it beyond their
-- back line (their deepest outfield player): a ball that puts a runner in
-- behind is worth more than a ball to feet.
-- THE HIGH BALL (Triangle held: lofted over the top to come down where the
-- team-mate will be): perception judges it the same way for each facing
-- (perceive.lua: ht, hpx, hpy, hm .. hw, hk = 2; the team-mate looked for
-- as far as through.high_range, so it reaches further than the low one)
-- and it is on by the same tests, judged where the team-mate first takes it
-- as it comes down; it is worth what a low ball taken there would be. He plays the better of the
-- two (ties to the low ball). THE CROSS from out wide is judged by whether its
-- man meets it in the air and is free there, not by the ball at his feet
-- (plan 81, cross.lua).
-- Once chosen it is carried out as a pass is (pad.lua: the press, with
-- Triangle, one tick for the low ball or kick.hold_ticks for the high one,
-- and the follow-through that keeps the stick on d, so no curl).

local worth_of = require("match.sim.brains.a.worth")
local go = require("match.sim.brains.a.go")
local kick = require("match.sim.kick")
local pass = require("match.sim.brains.a.pass")
local sim_through = require("match.sim.through")
local perceive = require("match.sim.perceive")
local face = require("match.sim.brains.a.face")
local funnel = require("match.sim.funnel")
local trig = require("match.sim.trig")
local cross = require("match.sim.brains.a.cross")

local M = {}

M.NAME = "through"

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- The low through ball's path rel ticks from now (scratch, set before
-- use): struck on the release, a tick after the press (lead 1), at its own
-- pace: the through table from the tick it goes that fast (TP.base,
-- perception's wkb).
local TP = {}
local function path_at(rel)
	local P = TP.P
	local base = TP.base
	local k = rel - 1
	if k < 0 then
		return TP.x, TP.y, 1e18 -- not struck yet
	end
	if k > P.tsn - base then
		k = P.tsn - base
	end
	local s = P.ts[base + k] - P.ts[base]
	return TP.x + TP.ux * s, TP.y + TP.uy * s, 0
end

--- Where the team-mate first to the through ball along facing d would take
-- it, as he would choose it himself (go.lua: the best safe point, not the
-- earliest), `margin` ticks (never less than 0) before any opponent and
-- wall_margin_ticks before a wall. Returns x, y (the earliest point if
-- there is no window).
function M.take_point(c, d, margin)
	local P, cfg = c.P, c.cfg
	local lo = P.wmt[d]
	if margin < 0 then
		margin = 0
	end
	local hi = P.wot[d] - margin
	if P.ww[d] - cfg.wall_margin_ticks < hi then
		hi = P.ww[d] - cfg.wall_margin_ticks
	end
	local mate = c.state.players[P.wm[d]]
	if mate == nil or hi < lo then
		return P.wmx[d], P.wmy[d]
	end
	local base = P.wkb[d]
	if base < 0 then
		base = 0
	end
	TP.P, TP.x, TP.y, TP.ux, TP.uy, TP.base = P, P.wax[d], P.way[d], P.wux[d], P.wuy[d], base
	local rel, x, y = go.choose(c, mate, lo, hi, math.floor(c.state.cfg.perceive.receive_slack_ticks), path_at)
	if rel < 0 then
		return P.wmx[d], P.wmy[d]
	end
	return x, y
end

local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local sqrt = math.sqrt

--- FACE IT FIRST (face.lua): will the through ball along facing d, aimed
-- for team-mate q at the point (px, py) from (ox, oy), surely leave within
-- d's 8-way sector (q = 0: nobody it is for, straight along d)? The sim aims it at the strike, `ahead` ticks after the
-- facts were judged, from where everybody is then: q, and so the point
-- ahead of him, may be up to twice his pace a tick off where his run was
-- taking him, and the ball a tick or two of the carrier's run (as
-- pass.sector_ok). It does when that point is surely in the sector, and no
-- other team-mate could be the one it is for (in the arc of d and nearer
-- than q could be; arc and range: through.arc and the reach of that ball).
-- reach (nil = 0): metres more the point may be from (px, py) whatever q
-- does (the high ball: M.high_sector_ok). hull true (the low ball): not
-- that one point but every point the low ball could be aimed at for q
-- (M.hull_ok), and the man is the low ball's (through.low_target, plan 78:
-- the funnel's score, dist * (1 + off), not the nearest; and, with q not
-- surely in the funnel, anybody the wide look could find, as
-- pass.sector_ok).
function M.sector_ok(c, d, q, px, py, ox, oy, ahead, range, reach, hull)
	local state, P, p = c.state, c.P, c.p
	local tc = state.cfg.through
	local fx, fy = DIR_X[d], DIR_Y[d]
	local slack = 2 * P.v[p.id]
	local arc = tc.arc
	if hull then
		arc = funnel.arc_of(state, p, arc) -- (the low ball, pass.aim 2: his own funnel)
	end
	local cos = face.cos_of(state, p)
	local share = 1 - arc
	local adt = ahead * state.dt
	local qd = 1e18 -- (nobody it is for: anybody who could come into the arc would be)
	local sarc, wshare = nil, nil -- the low ball: the funnel's score, and its wide look
	if hull then
		sarc = arc
		local wide = tc.arc_wide
		if wide ~= nil and wide > arc then
			wshare = 1 - wide
		end
	end
	local inq = false
	if q ~= 0 then
		local m = state.players[q]
		if m == nil then
			return false
		end
		local u = 2 * P.v[q] * ahead + slack
		if hull then
			if not M.hull_ok(c, d, m.x + m.vx * adt, m.y + m.vy * adt, ox, oy, u) then
				return false
			end
		elseif not pass.funnel_bound(px, py, ox, oy, fx, fy, u + (reach or 0), cos, 1e18, nil, false) then
			return false
		end
		if not (arc > 0) then
			return true
		end
		local md
		inq, md = pass.funnel_bound(m.x + m.vx * adt, m.y + m.vy * adt, ox, oy, fx, fy, u, share, range, sarc, false)
		if inq then
			qd = md -- (else he may drop out of the arc: anybody in it could be the one)
		end
	elseif not (arc > 0) then
		return true -- straight along d
	end
	local players = state.players
	for k = 1, #players do
		local o = players[k]
		if o.team == p.team and o.id ~= p.id and o.id ~= q and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then -- (as the aim: never a floored man, plan 65, nor a sliding one, plan 77)
			local uo = 2 * P.v[o.id] * ahead + slack
			local ox1, oy1 = o.x + o.vx * adt, o.y + o.vy * adt
			local could, od = pass.funnel_bound(ox1, oy1, ox, oy, fx, fy, uo, share, range, sarc, true)
			if could and od <= qd then
				return false
			end
			if wshare ~= nil and not inq and pass.funnel_bound(ox1, oy1, ox, oy, fx, fy, uo, wshare, range, nil, true) then
				return false -- the wide look could find him
			end
		end
	end
	return true
end

local DIAG = math.sqrt(0.5)
local AIR_SLACK = 6 -- ticks: the high ball's time in the air may be this much longer than perception's table says (its pace is read between two flights)
local HX, HY = { 0, 0, 0, 0 }, { 0, 0, 0, 0 } -- (scratch: the ways of M.hull_ok)

--- FACE IT FIRST for the low ball: is every point the sim could aim it at
-- for the team-mate at (qx, qy) (give or take u metres), from (ox, oy),
-- surely in the sector of d? The sim picks one of a set of points ahead of
-- him (match/sim/through.lua WHERE AND HOW HARD: from where he is, straight
-- up, the two forward diagonals and the way to the middle of their goal,
-- lead_min to lead_max beyond him, cut off through.edge inside the lines)
-- by a race with their men, and which one wins can change from one tick to
-- the next. The points of a way lie on a line, and the sector is convex,
-- so it is enough that both ends of every way are in it. A way cut off at
-- a line moves its end further than he moves when it meets the line at a
-- slant (more when it is flatter), and the way to the middle of their goal
-- turns as he moves: both are allowed for.
function M.hull_ok(c, d, qx, qy, ox, oy, u)
	local state = c.state
	local tc = state.cfg.through
	local geom = state.geom
	local side = c.goal.side
	local fx, fy = DIR_X[d], DIR_Y[d]
	local lo, hi = tc.lead_min, tc.lead_max
	if not (lo >= 0) then
		lo = 0
	end
	if not (hi >= lo) then
		hi = lo
	end
	local edge = tc.edge
	HX[1], HY[1] = side, 0
	HX[2], HY[2] = side * DIAG, DIAG
	HX[3], HY[3] = side * DIAG, -DIAG
	local n = 3
	local gdx, gdy = side * geom.half_length - qx, -qy
	local gl = sqrt(gdx * gdx + gdy * gdy)
	if side * gdx > 0 then
		if not (gl > u) then
			return false -- (he may be anywhere about the middle of their goal)
		end
		n = 4
		HX[4], HY[4] = gdx / gl, gdy / gl
	end
	local lx, ly = geom.half_length - edge, geom.half_width - edge
	for w = 1, n do
		local rx, ry = HX[w], HY[w]
		local room = sim_through.room(state, qx, qy, rx, ry, edge)
		local turn = 0
		if w == 4 then
			turn = u / (gl - u) -- (the most the way to goal turns, as a share, for each metre along it)
		end
		for e = 1, 2 do
			local at = (e == 1) and lo or hi
			local uu = u
			if at > room then
				at = room
				-- cut off at a line: by how much does his moving move the end?
				local tg, tt = 1e18, 1e18
				if rx ~= 0 then
					tg = (lx - side * qx) / (rx * side)
				end
				if ry > 0 then
					tt = (ly - qy) / ry
				elseif ry < 0 then
					tt = (ly + qy) / -ry
				end
				local slant = (tg <= tt) and (rx * side) or ((ry > 0) and ry or -ry)
				if not (slant > 0.05) then
					return false
				end
				uu = u + u / slant
			end
			uu = uu + at * turn
			if not pass.funnel_bound(qx + rx * at, qy + ry * at, ox, oy, fx, fy, uu, face.cos_of(state, c.p), 1e18, nil, false) then
				return false
			end
		end
	end
	return true
end

--- FACE IT FIRST for the high ball along facing d (perception's ht, hpx,
-- hpy, hox, hoy): it comes down where the team-mate it is for will be, from
-- the way he is running when it is struck (through.high_point), and he may
-- have turned by then: so the whole disc he could make it come down in (his
-- run at his pace for its time in the air, round where he may be at the
-- strike) must be surely in the sector, and nobody else of ours could be
-- the one it is for. Nobody it is for: straight along d, as long as nobody
-- of ours could come into its arc.
function M.high_sector_ok(c, d)
	local state, P = c.state, c.P
	local q = P.ht[d]
	local cfg = state.cfg
	local ahead = state.tick - P.lt + kick.hold_ticks(cfg)
	local range = sim_through.high_range(cfg)
	if q == 0 then
		return M.sector_ok(c, d, 0, 0, 0, P.hox[d], P.hoy[d], ahead, range)
	end
	local m = state.players[q]
	if m == nil then
		return false
	end
	if sim_through.high_kind(state, c.p, m) == sim_through.CROSS then
		return false -- THE CROSS (plan 79): its man is picked from the box, not the arc this guarantee is made for
	end
	local air = perceive.high_air_most(state) + AIR_SLACK -- (the longest any high ball is up: its top goes with its length, plan 78)
	local lead = cfg.through.high_lead_ticks
	if not (lead >= 0) then
		lead = 0
	end
	local adt = ahead * state.dt
	local reach = P.v[q] * (air + lead)
	return M.sector_ok(c, d, q, m.x + m.vx * adt, m.y + m.vy * adt, P.hox[d], P.hoy[d], ahead, range, reach)
end

--- How FACE IT FIRST holds the through ball (brain_a.face_through, only
-- with face_first on; else 0): 0 = not at all (he may turn to it on the
-- press, as before, within the ways he may face); 1 = he turns to it and
-- faces it face_ticks first, and the point the sim would aim it at, judged
-- afresh at the press, is in his facing's sector (M.confirm; the sim picks
-- again at the strike, so now and then it goes a little off); 2 = as 1,
-- and every point it could be aimed at is surely in the sector (M.hull_ok,
-- M.high_sector_ok: a guarantee, but the low ball is then nearly never on).
function M.mode(c)
	local cfg = c.cfg
	if not face.first_on(cfg) then
		return 0
	end
	local m = cfg.face_through
	if m == nil or m >= 2 then
		return 2
	end
	if m >= 1 then
		return 1
	end
	return 0
end

-- Is the unit-free way (ux, uy) inside facing d's sector (cos: the
-- sector's, face.cos_of; nil = the 8-way sector)?
local function in_sector(d, ux, uy, cos)
	local len = sqrt(ux * ux + uy * uy)
	if not (len > 0) then
		return false
	end
	return (ux * DIR_X[d] + uy * DIR_Y[d]) / len >= (cos or face.COS)
end
M.in_sector = in_sector

--- FACE IT FIRST, at the press of the through ball along d (as
-- pass.confirm), judged afresh from the pitch as it is now (perception's
-- through balls may be some ticks old): the team-mate it finds is still
-- the one judged, and (face_through 1) the point the sim would aim it at
-- now is in the sector, or (face_through 2, the low ball) every point it
-- could be aimed at for him, a tick or two of running from now, surely is
-- (M.hull_ok; the high ball's guarantee is judged when it is chosen).
-- high: the high ball (Triangle held).
function M.confirm(c, d, high)
	local mode = M.mode(c)
	if mode == 0 or (high and mode == 2) then
		return true
	end
	local state, P, p = c.state, c.P, c.p
	local fx, fy = DIR_X[d], DIR_Y[d]
	if high then
		local ux, uy, q = sim_through.aim_high(state, p, fx, fy)
		if (q and q.id or 0) ~= P.ht[d] then
			return false
		end
		return in_sector(d, ux, uy, face.cos_of(state, p))
	end
	local q = sim_through.low_target(state, p, fx, fy)
	if q == nil or q.id ~= P.wt[d] then
		return false
	end
	local dt = state.dt
	local ox, oy = c.b.x + p.vx * dt, c.b.y + p.vy * dt
	if mode == 2 then
		return M.sector_ok(c, d, q.id, 0, 0, ox, oy, 2, state.cfg.through.range, nil, true)
	end
	local named = math.floor(state.cfg.perceive.named_slack_ticks)
	local ux, _, px, py = sim_through.aim_for(state, kick, p, q, ox, oy, 1, named, P.ts, P.tv, P.tsn, P)
	if ux == nil then
		return false
	end
	return in_sector(d, px - ox, py - oy, face.cos_of(state, p))
end

--- The worth of the low through ball along facing d (-1e9 when it is not
-- on), and whether he would take it beyond their back line.
function M.judge(c, d)
	local P = c.P
	if P.wt[d] == 0 or P.wm[d] ~= P.wt[d] or not c.turn_ok[d] or P.wt[d] == c.giver then
		return -1e9, false
	end
	local margin = pass.margin(c, P.wmx[d], P.wmy[d])
	if P.wot[d] - P.wmt[d] < margin or P.ww[d] - P.wmt[d] < c.cfg.wall_margin_ticks then
		return -1e9, false
	end
	local mode = M.mode(c)
	if mode == 2 and not M.sector_ok(c, d, P.wt[d], P.wpx[d], P.wpy[d], P.wax[d], P.way[d], c.state.tick + 1 - P.wk[d], c.state.cfg.through.range, nil, true) then
		return -1e9, false -- FACE IT FIRST: it may not leave the way he faces
	elseif mode == 1 and not in_sector(d, P.wpx[d] - P.wax[d], P.wpy[d] - P.way[d], face.cos_of(c.state, c.p)) then
		return -1e9, false -- (where perception expects it to go: off his facing)
	end
	if c.giver ~= 0 then
		-- struck on the release, two ticks from now, from where the ball is
		-- then (his run is locked along d from the press: up to twice his
		-- pace off the way he runs now)
		local p, dt = c.p, c.state.dt
		if pass.giver_risk(c, d, c.b.x + p.vx * dt, c.b.y + p.vy * dt, 2, 2 * c.P.v[p.id], "low", P.wt[d]) then
			return -1e9, false
		end
	end
	-- a ball into space: judged where he will take it (go.lua's choice)
	local tx, ty = M.take_point(c, d, margin)
	return M.worth(c, d, tx, ty, P.wux[d])
end

--- The worth of the high through ball along facing d (-1e9 when it is not
-- on), and whether he would take it beyond their back line. On when it
-- is for a team-mate and he is the first of us to it where it comes down,
-- the risk margin (pass.margin) before any of them can get under it and
-- wall_margin_ticks before it would be out; judged where he first takes
-- it.
function M.judge_high(c, d)
	local P = c.P
	if P.hk ~= 2 or P.hc ~= c.p.id or P.ht[d] == 0 or P.hm[d] == 0 or not c.turn_ok[d] or P.ht[d] == c.giver then
		return -1e9, false
	end
	local crossing = cross.is(c, d) -- THE CROSS, JUDGED IN THE AIR (plan 81, cross.lua: one of us first to it will do)
	if not crossing and P.hm[d] ~= P.ht[d] then
		return -1e9, false
	end
	if crossing then
		if not cross.ok(c, d) then
			return -1e9, false
		end
	elseif P.hot[d] - P.hmt[d] < pass.margin(c, P.hmx[d], P.hmy[d]) or P.hw[d] - P.hmt[d] < c.cfg.wall_margin_ticks then
		return -1e9, false
	end
	local mode = M.mode(c)
	if mode == 2 and not M.high_sector_ok(c, d) then
		return -1e9, false -- FACE IT FIRST: it may not leave the way he faces
	elseif mode == 1 and not in_sector(d, P.hpx[d] - P.hox[d], P.hpy[d] - P.hoy[d], face.cos_of(c.state, c.p)) then
		return -1e9, false -- (where perception expects it to come down: off his facing)
	end
	if c.giver ~= 0 then
		-- struck by itself kick.hold_ticks from now (as the low ball, above)
		local p, dt = c.p, c.state.dt
		local hold = kick.hold_ticks(c.state.cfg)
		if pass.giver_risk(c, d, c.b.x + p.vx * dt * hold, c.b.y + p.vy * dt * hold, hold, 2 * c.P.v[p.id] * hold, "high", P.ht[d], sim_through.high_range(c.state.cfg)) then
			return -1e9, false
		end
	end
	if crossing then
		return cross.worth(c, d, pass.prize)
	end
	local ux = P.hpx[d] - P.hox[d]
	return M.worth(c, d, P.hmx[d], P.hmy[d], ux)
end

--- What a through ball taken at (tx, ty), leaving along x-way ux, is worth
-- (see the header), and whether it is taken beyond their back line.
function M.worth(c, d, tx, ty, ux)
	local P, cfg, b, s = c.P, c.cfg, c.b, c.s
	local lx, ly = tx - b.x, ty - b.y
	if lx * lx + ly * ly < cfg.pass_min_length * cfg.pass_min_length then
		return -1e9, false
	end
	local gain = s * lx
	if gain < cfg.pass_min_gain then
		return -1e9, false
	end
	-- not the finish: a tap toward the goal line within finish_range
	local state = c.state
	local g = c.goal
	local gap = state.geom.half_length - g.side * b.x
	local fr = state.cfg.kick.finish_range
	if fr > 0 and g.side * ux > 0 and gap >= 0 and gap * gap + b.y * b.y <= fr * fr then
		return -1e9, false
	end
	local behind = s * tx > s * P.back[3 - c.team]
	local part = cfg.pass_gain * clamp(gain / cfg.gain_scale, 0, 1) + cfg.prize_worth * pass.prize(c, tx, ty)
	if behind then
		part = part + cfg.through_behind
	end
	return worth_of.at(worth_of.FORWARD, part), behind
end

--- Returns the best worth and facing (-1e9, 0 when none is on).
function M.score(c)
	local P, p = c.P, c.p
	if c.state.cfg.through == nil or P.lc ~= p.id or P.wc ~= p.id then
		return -1e9, 0
	end
	local best, best_d = -1e9, 0
	c.thr_high = false
	for r = 1, 8 do
		local d = c.world_dir[r]
		local w = M.judge(c, d)
		if w > best then
			best, best_d = w, d
			c.thr_high = false
		end
		w = M.judge_high(c, d)
		if w > best then
			best, best_d = w, d
			c.thr_high = true
		end
	end
	return best, best_d
end

--- The press of Triangle with the stick on d (pad.lua runs it and the
-- follow-through): a tap for the low ball, held kick.hold_ticks for the
-- high one (it goes by itself when the hold is reached).
function M.start(c, d)
	if c.thr_high then
		c.pad.kick_start(c.mind, c.i, d, kick.hold_ticks(c.state.cfg), 0, true)
		c.mind.tx[c.i], c.mind.ty[c.i] = c.P.hpx[d], c.P.hpy[d]
	else
		c.pad.kick_start(c.mind, c.i, d, 1, 0, true)
		c.mind.tx[c.i], c.mind.ty[c.i] = c.P.wpx[d], c.P.wpy[d]
	end
end

function M.act(c, f)
	if pass.turning(c, f) then
		return true -- TURN FIRST (brain.lua): he runs along d until he has faced it long enough
	end
	if not c.pad.kick_step(c.state, c.mind, c.i, c.p, f) then
		c.pad.stand(f)
		return false
	end
	return true
end

return M
