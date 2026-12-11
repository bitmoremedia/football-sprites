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
--
-- HIS AIM (this repo's; pass.aim 1; M.aimed, M.aim_half, M.aim_pick). The
-- owner, 11 Dec 2026, of passing in the 11 v 11 match: it "seems to disagree
-- with my direction at the moment (prioritise the player in that direction,
-- even if no pass is 'on' attempt it anyway - within a tolerance level, if
-- multiple players are within a view funnel then pick the best option)";
-- "show the view funnel per player"; "maybe this view funnel is the thing
-- that gets wider with a better passing stat?". Measured that day over a
-- match, with ANY WAY: for 7 stick directions in 10 no team-mate was within
-- 30 degrees of the stick, and more than half of those taps still went to a
-- man, by THE WIDE LOOK, 53 degrees off the stick as often as not and up to
-- 90; and a man on the stick's line past pass.range was passed over for one
-- of those. So, for the man a PERSON has (never the computer's, whose
-- brains aim at a man through the funnel as it was; nor a throw-in, which
-- is always for somebody):
--   * THE FUNNEL IS HIS OWN. Half as wide, either side of the way he faces
--     (his stick), as his passing says: pass.aim_lo degrees for a rating of
--     1 to pass.aim_hi for a 10, in a straight line between (a 5: 30). Out
--     to pass.aim_range metres from the ball.
--   * A MAN IN IT IS WHO IT IS FOR, whether the pass is on or not. Of
--     several, the best: the lowest of
--       how far he is off the stick's line, in degrees
--       + pass.aim_far for every metre he is from the ball
--       + pass.aim_block if a man of theirs stands in the way (within
--         pass.aim_lane of the line to him, between the two)
--     so the stick's line comes first; of two as near it as each other the
--     nearer (who is in the other's way), and the one the ball can get to.
--     Ties: the lowest id. (The angle is the chord between the two unit
--     ways, 2 sin(a / 2), as degrees: only a square root, and within a
--     hundredth of the angle up to 30 degrees.)
--   * NOBODY IN IT: no wide look. The ball goes where he points, into
--     space. THE KEEPER as above: his own, standing set in the funnel, when
--     no outfield team-mate is in it.
-- EVERY MAN'S FUNNEL IS AS WIDE AS HIS PASSING SAYS (pass.aim 2; M.arc_of;
-- the owner, 11 Dec 2026, having played HIS AIM: "the wide/narrow pass
-- funnel works really well when linking to the passing stat. can we apply
-- that to CPU players too. i think it will help with making teams feel
-- easier/harder to play against based on their players stats"). The
-- computer's men keep THE FUNNEL above (its score, its wide look, its range:
-- their brains judge every ball by them, brains/a/pass.lua, through.lua),
-- but in open play its arc, for the tap and the low through ball, is each
-- man's own: as wide as HIS AIM would give him (pass.aim_lo degrees either
-- side for a passing of 1 to pass.aim_hi for a 10). And their brains' FACE
-- IT FIRST (brains/a/face.lua; the owner, 26 Nov 2026: the computer "should
-- need to turn first before playing their pass"), which let a ball leave
-- only within 22.5 degrees of the way he faces whoever he was, lets it
-- leave within that same funnel (face.cos_of): a 10 plays a ball to a man
-- 45 degrees off the way he faces without turning to him first, a 5 one 30
-- degrees off, and a 1 must turn to within 18 degrees of his man (and from
-- where he stands there are men none of his 8 ways finds). Not a throw-in
-- or a keeper's throw, which are as they were. pass.aim 1: a person's man
-- alone has a funnel of his own, the computer's are as they were.
-- pass.aim 0 (or the keys absent): none of it.
-- Pure Lua, no state of its own.

local attrs = require("match.sim.attrs")
local trig = require("match.sim.trig")

local M = {}

local sqrt = math.sqrt
local DEG = 180 / trig.PI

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

--- HIS AIM: is a ball played by p aimed by it? A man a person has (a
-- controller's man now: his keeper too, while he has him), in a match with
-- pass.aim 1.
function M.aimed(state, p)
	local pc = state.cfg.pass
	if pc == nil or not ((pc.aim or 0) >= 1) then
		return false
	end
	local control = state.control
	if control == nil then
		return false
	end
	for c = 1, #control do
		if control[c].player == p.id then
			return true
		end
	end
	return false
end

--- EVERY MAN'S FUNNEL (pass.aim 2; see the header): the arc of THE FUNNEL
-- for a ball played by p in open play, `arc` being the config's (pass.arc,
-- through.arc): his own, from his passing, or `arc` itself with pass.aim
-- below 2 (or arc 0: no funnel).
function M.arc_of(state, p, arc)
	local pc = state.cfg.pass
	if pc == nil or not ((pc.aim or 0) >= 2) or not (arc > 0) then
		return arc
	end
	return 1 - trig.cos_deg(M.aim_half(state.cfg, p))
end

--- HIS AIM: how wide p's funnel is, degrees either side of the way he
-- faces: by his passing, pass.aim_lo (a 1) to pass.aim_hi (a 10).
function M.aim_half(cfg, p)
	local pc = cfg.pass
	local lo, hi = pc.aim_lo or 0, pc.aim_hi or 0
	local half = lo + (hi - lo) * attrs.get(cfg, p.attrs, "passing")
	if half < 1 then
		half = 1
	elseif half > 89 then
		half = 89
	end
	return half
end

-- Does a man of the other side stand in the way of a ball from (bx, by)
-- along the unit way (ux, uy) to a man d metres off? Within `lane` of that
-- line, and more than `lane` from each end of it. Seen adt seconds ahead.
local function blocked(state, p, bx, by, ux, uy, d, lane, adt)
	local players = state.players
	for i = 1, #players do
		local o = players[i]
		if o.team ~= p.team and not o.out then
			local dx, dy = o.x + o.vx * adt - bx, o.y + o.vy * adt - by
			local along = dx * ux + dy * uy
			if along > lane and along < d - lane then
				local side = dx * uy - dy * ux
				if side < 0 then
					side = -side
				end
				if side <= lane then
					return true
				end
			end
		end
	end
	return false
end

--- HIS AIM: the team-mate a ball struck by p from (bx, by) along the unit
-- way (fx, fy) is for, every man seen adt seconds ahead, or nil: nobody in
-- his funnel, and it goes where he points. keeper: his own keeper may be
-- found (THE KEEPER). Also returns the best man's score (degrees; nil for
-- the keeper).
function M.aim_pick(state, p, fx, fy, bx, by, adt, keeper)
	local cfg = state.cfg
	local pc = cfg.pass
	local share = trig.cos_deg(M.aim_half(cfg, p))
	local range = pc.aim_range or pc.range
	local far, block, lane = pc.aim_far or 0, pc.aim_block or 0, pc.aim_lane or 0
	local players = state.players
	local best, q = 1e18, nil
	for i = 1, #players do
		local o = players[i]
		if o.team == p.team and o.id ~= p.id and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then
			local dx, dy = o.x + o.vx * adt - bx, o.y + o.vy * adt - by
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= range * range then
				local d = sqrt(d2)
				local dot = (dx * fx + dy * fy) / d
				if dot >= share then
					local c2 = 2 - 2 * dot
					if c2 < 0 then
						c2 = 0
					end
					local score = sqrt(c2) * DEG + d * far
					if block > 0 and score < best and blocked(state, p, bx, by, dx / d, dy / d, d, lane, adt) then
						score = score + block
					end
					if score < best then
						best, q = score, o
					end
				end
			end
		end
	end
	if q ~= nil then
		return q, best
	end
	if keeper and state.fixture ~= nil and state.fixture.keepers ~= nil then
		local k = players[state.fixture.keepers[p.team] or 0]
		if k ~= nil and k.id ~= p.id and k.k_state == "set" and (state.ball.chip_s or 0) == 0 then
			local dx, dy = k.x + k.vx * adt - bx, k.y + k.vy * adt - by
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= range * range and (dx * fx + dy * fy) / sqrt(d2) >= share then
				return k
			end
		end
	end
	return nil
end

return M
