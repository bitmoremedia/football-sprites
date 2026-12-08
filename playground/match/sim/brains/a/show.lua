-- match/sim/brains/a/show.lua
-- Where the next pass is played from, the lane to a man, and HE SHOWS
-- (brain a, plan 78; brain b shares it). Its own file so that shape.lua and
-- support.lua can both use it (support.lua needs shape.lua).
--
-- FROM WHERE (support.lua's header, FROM WHERE): M.from, also support.from.
--
-- THE LANE: the straight line from where the next pass is played to a man
-- (or a spot). Its clearance is how near the line the nearest outfield man
-- of theirs who stands between the two is (along it, past the ball and
-- short of the man), where he is now, up to brain_a.lane_clear (nobody
-- between: fully clear). support.lua's freedom look weighs a spot by it
-- (THE LANE there).
--
-- HE SHOWS (plan 78; the owner, 30 Nov 2026: "we need players to try and
-- make them selves available for a pass when their team are in possession
-- by creating passing angles between the ball (when in possession of a
-- team mate) and the opposition"). On (brain_a.show_step > 0). Every tick,
-- while our man has the ball in open play (an outfield man of ours, not at
-- a restart) or our pass is rolling to one of us, a man of ours who offers
-- (support; not a man holding his place nor one on a run: measured, the
-- men holding their places showing gave less), not the man the pass is
-- going to, whose spot is within brain_a.show_range of the point the next
-- pass is played from, looks at the lane to his spot. When a man of theirs
-- is nearer it than lane_clear (not counting their men within show_near of
-- that point: the man pressing the ball, whom nobody off the ball can open
-- a line past), he tries the spot moved across the lane, square to it,
-- both ways, every show_step out to show_max (the steps ..., -1, 0, +1,
-- ...; + = to the left of the lane looking from the ball, which turns with
-- the lane as the ball moves round him and never jumps, where "up the
-- pitch" jumps from one side to the other whenever the lane runs straight
-- up it), and goes to the one whose lane is clearest, less show_run for
-- each metre it is from where he stands. A tie keeps the smaller step,
-- then the side up the pitch.
--
-- HE HOLDS HIS SIDE (show_hold_ticks > 0; at 0 the above every tick, no
-- memory). The step he takes is kept (mind.sw: the signed step; mind.st:
-- the tick he took it), worked out afresh each tick from the lane as it now
-- is. For show_hold_ticks after he takes it he keeps it, unless one of
-- their men is now nearer its line than lane_block (screened outright):
-- then he chooses again at once. After that he chooses again every tick.
-- Either way he changes only for a step better than his by show_gain (m of
-- clearance, after the show_run term): measured, a man screened who chose
-- afresh with no such margin hopped to the other side about 0.8 times a
-- second of showing (his marker follows him into the new line). So a man who steps out to one side stays there long
-- enough to be passed to. The step is forgotten when he stops offering,
-- when there is nothing to show for (not in open play with our ball, his
-- spot out of range, or its lane clear and his step 0), and at a reset of
-- play (brain.lua).
--
-- His spot stays what it was; only where he is sent this tick moves. Then
-- it is kept on the pitch and onside, and out of our man's way
-- (shape.clear), as before. show_step 0 = never.

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local hide = require("match.sim.hide")

--- Where the next pass will be played from, for player c.p (or the player
-- with roster id `id`; 0 = for the team, nobody in particular): x, y, and
-- true when our man has it (or our restart), false when our pass is
-- rolling to one of us; nil when neither (or he is the one).
function M.from(c, id)
	local P, mind = c.P, c.mind
	id = id or c.p.id
	local rs = c.state.fixture.restart
	if rs ~= nil then
		-- our throw-in or corner: from where the ball leaves the taker
		if rs.team ~= c.team or id == rs.taker then
			return nil
		end
		if rs.kind == "throw_in" then
			return rs.sx, rs.sy, true
		end
		return rs.x, rs.y, true
	end
	if P.owner_team == c.team then
		if P.owner == id or P.lc ~= P.owner then
			return nil
		end
		return c.b.x, c.b.y, true
	end
	if P.loose ~= 1 or P.last_team ~= c.team then
		return nil
	end
	local f = mind.first
	if f == 0 or f == id or not (P.first_t[c.team] < P.first_t[3 - c.team]) then
		return nil
	end
	local squad = c.state.fixture.squads[c.team]
	for j = 1, #squad do
		if squad[j] == f then
			if mind.intent[j] == "go" and mind.rt[j] > 0 then
				return mind.rx[j], mind.ry[j], false
			end
			break
		end
	end
	return P.mx[f], P.my[f], false
end

--- THE LANE: how far from the straight line from (bx, by) along (ux, uy),
-- dist metres, the nearest outfield man of theirs standing between the two
-- is, where he is now; `clear` when nobody is nearer. Their men within
-- `near` of (bx, by) are not looked at (0: all of them).
function M.clearance(c, bx, by, ux, uy, dist, clear, near)
	local squad = hide.squad(c.state, 3 - c.team)
	local players = c.state.players
	local best = clear
	local n2 = near * near
	for j = 1, #squad do
		local o = players[squad[j]]
		if o ~= nil and o.role == "outfield" then
			local ox, oy = o.x - bx, o.y - by
			local a = ox * ux + oy * uy
			if a > 0 and a < dist and not (ox * ox + oy * oy < n2) then
				local e = ox * uy - oy * ux
				if e < 0 then
					e = -e
				end
				if e < best then
					best = e
				end
			end
		end
	end
	return best
end

--- HE HOLDS HIS SIDE: forget the step player c.i took.
function M.forget(mind, i)
	mind.sw[i], mind.st[i] = 0, -1
end

-- HE SHOWS: the clearance of the lane to (tx, ty) moved k steps along
-- (nx, ny), and its worth (less show_run a metre from where he stands); cl
-- is the clearance of step 0.
local function judge(c, k, tx, ty, nx, ny, step, bx, by, clear, near, run, cl)
	local p = c.p
	if k == 0 then
		local mx, my = tx - p.x, ty - p.y
		return cl, cl - run * sqrt(mx * mx + my * my)
	end
	local off = k * step
	local x, y = tx + nx * off, ty + ny * off
	local ex, ey = x - bx, y - by
	local dd = sqrt(ex * ex + ey * ey)
	if not (dd > 0) then
		return 0, -1e18
	end
	local e = M.clearance(c, bx, by, ex / dd, ey / dd, dd, clear, near)
	local rx, ry = x - p.x, y - p.y
	return e, e - run * sqrt(rx * rx + ry * ry)
end

--- HE SHOWS (see the header): where player c.p, sent to (tx, ty) this
-- tick, goes instead (the same point when he does not show).
function M.show(c, tx, ty)
	local cfg = c.cfg
	local step = cfg.show_step
	if step == nil or not (step > 0) then
		return tx, ty
	end
	local mind, i = c.mind, c.i
	local hold = cfg.show_hold_ticks
	if hold == nil or not (hold > 0) then
		hold = 0
	end
	local state = c.state
	if state.fixture.restart ~= nil then
		M.forget(mind, i)
		return tx, ty
	end
	local bx, by, own = M.from(c)
	if bx == nil then
		M.forget(mind, i)
		return tx, ty
	end
	if own then
		local o = state.players[c.P.owner]
		if o == nil or o.role ~= "outfield" then
			M.forget(mind, i)
			return tx, ty -- our keeper's ball: as before
		end
	end
	local dx, dy = tx - bx, ty - by
	local d2 = dx * dx + dy * dy
	local range = cfg.show_range
	local clear, near = cfg.lane_clear, cfg.show_near
	if not (d2 > 0) or d2 > range * range or not (clear > 0) then
		M.forget(mind, i)
		return tx, ty
	end
	if near == nil or not (near > 0) then
		near = 0
	end
	local dist = sqrt(d2)
	local cl = M.clearance(c, bx, by, dx / dist, dy / dist, dist, clear, near)
	local kmax = floor(cfg.show_max / step + 1e-9)
	local held, since = mind.sw[i], mind.st[i]
	local have = hold > 0 and since >= 0 and held >= -kmax and held <= kmax
	if not (cl < clear) and not (have and held ~= 0) then
		M.forget(mind, i)
		return tx, ty -- clear already
	end
	-- square to the lane, + to its left looking from the ball; on a tie
	-- the side up the pitch is tried first (see the header)
	local s = c.s
	local nx, ny = -dy / dist, dx / dist
	local first = 1
	if s * nx < 0 or (s * nx == 0 and s * ny < 0) then
		first = -1
	end
	local run = cfg.show_run
	local tick = state.tick
	local hw = -1e18
	if have then
		local he
		he, hw = judge(c, held, tx, ty, nx, ny, step, bx, by, clear, near, run, cl)
		if tick - since < hold and not (he < cfg.lane_block) then
			local off = held * step
			return tx + nx * off, ty + ny * off -- HE HOLDS HIS SIDE
		end
		-- after the hold, or screened outright (then at once): he chooses
		-- again, and only a step better by show_gain moves him
		hw = hw + cfg.show_gain
	end
	local _, best = judge(c, 0, tx, ty, nx, ny, step, bx, by, clear, near, run, cl)
	local bk = 0
	for k = 1, kmax do
		for side = first, -first, -2 * first do
			local _, w = judge(c, side * k, tx, ty, nx, ny, step, bx, by, clear, near, run, cl)
			if w > best then
				best, bk = w, side * k
			end
		end
	end
	if have and not (best > hw) then
		bk = held -- kept (and his tick with it)
	elseif hold > 0 then
		mind.sw[i], mind.st[i] = bk, tick
	end
	if bk == 0 then
		return tx, ty
	end
	local off = bk * step
	return tx + nx * off, ty + ny * off
end

return M
