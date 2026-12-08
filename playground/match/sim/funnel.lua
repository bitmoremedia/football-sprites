-- match/sim/funnel.lua
-- THE FUNNEL: which team-mate a ball played the way a man faces is for.
-- One pick, shared by the tap pass (match/sim/seek.lua, with the pass's
-- keys) and the low through ball (match/sim/through.lua, with its own;
-- plan 78, the owner, 30 Nov 2026: "if a player points in a direction (much
-- like a short pass) it should pick that player out").
--
--   * THE FUNNEL. His outfield team-mates whose unit way from the ball,
--     dotted with the way he faces, is at least 1 - arc, and who are within
--     range of the ball. Of several, the one with the lowest
--     dist * (1 + off), off = (1 - dot) / arc (0 dead in line, 1 at the
--     funnel's edge): the nearest, but a man off to the side counts as
--     further. Ties: the lowest id. arc 0: no funnel (and no wide look).
--   * THE WIDE LOOK. Nobody in the funnel: of the team-mates within range
--     whose dot is at least 1 - wide, the one nearest his facing by angle;
--     ties the nearer, then the lowest id. wide nil, 0 or no wider than arc:
--     no wide look.
--   * THE KEEPER (plan 82 B, match/sim/back_pass.lua; only when the
--     caller asks: the tap pass and the header or volley played as a pass
--     with pass.keeper 1, never the through ball). Nobody of his outfield
--     team-mates in the funnel: his own keeper, if he is in the funnel by
--     the same test (dot at least 1 - arc, within range of the ball) and
--     stands set (k_state "set", not reading a chip: plan 67), before the
--     wide look. So he never takes a ball an outfield man near that line is
--     in the funnel for.
--   * Never found: a man of the other side, himself, a keeper (but THE
--     KEEPER above), a man out of the match (hide.lua), one lying floored
--     by the keeper (plan 65) or one in a sliding tackle (plan 77).
-- Pure Lua, no state of its own.

local M = {}

local sqrt = math.sqrt

--- The team-mate of player p a ball struck from (bx, by) along the unit way
-- (fx, fy) is for, every team-mate seen adt seconds ahead (0 = where he
-- is), or nil. arc, wide, range: the funnel's keys (see the header).
-- narrow: the funnel only, never the wide look. keeper: THE KEEPER may be
-- found (plan 82 B).
function M.pick(state, p, fx, fy, bx, by, adt, arc, wide, range, narrow, keeper)
	if not (arc > 0) then
		return nil
	end
	local share = 1 - arc
	local wshare = 2 -- (none)
	if wide ~= nil and wide > arc then
		wshare = 1 - wide
	end
	local players = state.players
	local best, q = 1e18, nil
	local wdot, wd, wq = -2, 0, nil
	for i = 1, #players do
		local o = players[i]
		if o.team == p.team and o.id ~= p.id and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then -- (floored: plan 65; nor in a sliding tackle, plan 77)
			local dx, dy = o.x + o.vx * adt - bx, o.y + o.vy * adt - by
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= range * range then
				local d = sqrt(d2)
				local dot = (dx * fx + dy * fy) / d
				if dot >= share then
					local score = d * (1 + (1 - dot) / arc)
					if score < best then
						best, q = score, o
					end
				elseif dot >= wshare and (dot > wdot or (dot == wdot and d < wd)) then
					-- THE WIDE LOOK: the man nearest his facing by angle
					wdot, wd, wq = dot, d, o
				end
			end
		end
	end
	if q == nil and keeper and state.fixture ~= nil and state.fixture.keepers ~= nil then
		-- THE KEEPER (plan 82 B): nobody of his outfield team-mates in the funnel
		local k = players[state.fixture.keepers[p.team] or 0]
		if k ~= nil and k.id ~= p.id and k.k_state == "set" and (state.ball.chip_s or 0) == 0 then
			local dx, dy = k.x + k.vx * adt - bx, k.y + k.vy * adt - by
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= range * range and (dx * fx + dy * fy) / sqrt(d2) >= share then
				return k
			end
		end
	end
	if q == nil and not narrow then
		return wq
	end
	return q
end

return M
