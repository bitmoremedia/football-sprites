-- match/sim/brains/a/strike.lua
-- Intent "strike" (brain a, on the ball): shoot. The owner's rule: "players
-- should only look to shoot if there is a clear path to goal and they are
-- unlikely to get blocked in the next couple of ticks", made bolder with
-- risk (plan 44 step 2: shoot on sight). He shoots along a facing d only
-- when all of these hold:
--   * the ball is within brain_a.shoot_range of the middle of the goal he
--     attacks, and no further than geom.shot_zone from its goal line (there
--     the hold is a shot; beyond it, a punt: he never "shoots" from there;
--     perception judges no shot from there either);
--   * the ball goes in: the line from the ball along d crosses the goal
--     line at least shoot_inside inside a post, or a BENT shot does (below);
--     a kick leaves along the facing, so only the straight way and the two
--     forward diagonals can ever be on, and only from some spots;
--   * he can turn to d without losing the ball (perceive.turn_kept);
--   * A CLEAR PATH: no outfield opponent can get his body (or his gather
--     reach while the ball is still low) to the ball on its way from where
--     it is struck to the goal line, with clear_path_ticks to spare
--     (perception's path fact for d, judged on the straight line; the
--     keeper does not count: beating him is the shot's job);
--   * TIME TO SHOOT: over the wind-up (the tap of the finish within
--     kick.finish_range, else the hold of the power kick, his run locked
--     meanwhile) no opponent can take the ball off him, with
--     shot_time_ticks to spare (perception's wind-up fact for d).
--   The time to spare on both comes down with risk (brain_a.risk), in a
--   straight line to clear_path_risk and shot_time_risk at full risk: below
--   0 he shoots when a man could just get in the way, so some shots are
--   blocked and fall loose. At risk 0 it is the old rule.
-- If any fails he does not shoot: he carries or passes as those say.
-- BENT SHOTS. A power shot (not the tap of the finish) may be bent, as a
-- person bends one: after the strike his stick is held square left or
-- right of the kick for a few ticks (brains/pad.lua, k_curl; the same
-- aftertouch as anybody's, kick.lua). Where each hold takes the ball is
-- read from the sim's own flight (bend.lua: the whole window, half of it,
-- a quarter, either way), from where the ball will be struck (perception's
-- wind-up: he runs on along d meanwhile). Of the ways a facing goes in, he
-- takes the one that crosses the goal line furthest from their keeper (as
-- he stands now), but a bent one only when it crosses curl_gain metres
-- further from him than the straight one (or the straight one misses):
-- so he bends one in from an angle where a straight one misses the frame,
-- and bends one away from a keeper who covers the straight one. Ties go to
-- the straight shot, then the longest hold, then left before right. The
-- clear path is still judged on the straight line (a bent shot leaves
-- along it and is pulled off it over the first few metres).
-- HIS OWN MEN. A way, straight or bent, whose ball would meet the body of
-- one of his team-mates on its way to the goal line (the sim's flight,
-- bend.meets: a shot's bottom stays below a body's height all the way, so
-- a man in the line anywhere deflects it; each team-mate where he is now,
-- running on as he is) is not on: he does not shoot into his own runners.
-- Worth: the SHOT band (worth.lua), the top one, so a clear shot beats
-- anything else he could do; within it, how much nearer than the edge of
-- range he is (0..1), plus keeper_worth for each metre the ball crosses
-- the line away from their keeper (counted up to the goal's width).

local trig = require("match.sim.trig")
local worth_of = require("match.sim.brains.a.worth")
local bend = require("match.sim.brains.a.bend")

local M = {}

M.NAME = "strike"

-- Scratch (rewritten before every read): his team-mates ahead of him.
local MX, MY, MVX, MVY = {}, {}, {}, {}

local sqrt = math.sqrt
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y

local function abs(v)
	if v < 0 then
		return -v
	end
	return v
end

--- Returns the best score and way (-1e9, 0 when no shot is on). The hold
-- chosen for each facing that is on goes into c.scurl[d] (k_curl: + left,
-- - right, in ticks; 0 = straight).
function M.score(c)
	local cfg, p, b, P = c.cfg, c.p, c.b, c.P
	local state = c.state
	local geom = state.geom
	local g = c.goal
	local scurl = c.scurl
	for d = 1, 8 do
		scurl[d] = 0
	end
	local gap = geom.half_length - g.side * b.x -- to the goal line he attacks
	local dist = sqrt(gap * gap + b.y * b.y)
	local range = cfg.shoot_range
	if not (gap > 0) or dist > range or gap > geom.shot_zone or P.lc ~= p.id or P.sc ~= p.id then
		return -1e9, 0
	end
	local risk = cfg.risk
	if not (risk > 0) then
		risk = 0
	elseif risk > 1 then
		risk = 1
	end
	local need_path = cfg.clear_path_ticks + risk * (cfg.clear_path_risk - cfg.clear_path_ticks)
	local need_time = cfg.shot_time_ticks + risk * (cfg.shot_time_risk - cfg.shot_time_ticks)
	local inside = geom.post_y - cfg.shoot_inside
	-- their keeper, where he stands now (none: the middle of the goal)
	local ky = 0
	local kid = state.fixture.keepers[3 - c.team]
	local kp = kid and state.players[kid]
	if kp then
		ky = kp.y
	end
	local wide = 2 * geom.post_y
	local gain = cfg.curl_gain
	local lim = geom.half_width
	local v = P.v[p.id]
	local carry_d = state.cfg.dribble.carry_distance
	local nm = -1 -- his team-mates ahead, gathered when first needed
	local tall = state.cfg.player.body_height
	local reach = state.cfg.player.body_radius + state.cfg.ball.radius
	local dt = state.dt
	local line = g.side * g.line_x
	local best, best_d = -1e9, 0
	for r = 1, 8 do
		local d = c.world_dir[r]
		local ux, uy = DIR_X[d], DIR_Y[d]
		local toward = g.side * ux
		if toward > 0 and c.turn_ok[d] and P.ss[d] >= need_path and P.sw[d] >= need_time then
			-- the straight shot, as before
			local y_at = b.y + uy * gap / toward
			local kg, val, hold = -1, -1e9, 0
			local wind = P.sk[d]
			local run = v * (wind - 1) + carry_d
			local sx, sy = p.x + ux * run, p.y + uy * run
			if nm < 0 then
				-- his team-mates ahead of him (outfield, not himself), where
				-- they will be at the strike (the wind-up is the same for
				-- every facing: it goes by where he is)
				nm = 0
				local squad = state.fixture.squads[c.team]
				local players = state.players
				for i = 1, #squad do
					local q = players[squad[i]]
					if q.id ~= p.id and g.side * (q.x - p.x) > -reach then
						nm = nm + 1
						local vx, vy = q.vx * dt, q.vy * dt
						MX[nm], MY[nm], MVX[nm], MVY[nm] = q.x + vx * wind, q.y + vy * wind, vx, vy
					end
				end
				bend.ready(state)
			end
			if abs(y_at) <= inside and not bend.meets(0, 1, sx, sy, ux, uy, line, g.side, nm, MX, MY, MVX, MVY, tall, reach) then
				kg = abs(y_at - ky)
				val = kg
			end
			if wind > 2 then
				-- the power shot: the bent ones, from where it is struck
				for j = 1, 3 do
					local h = bend.HOLDS[j]
					if h > 0 then
						for side = 1, -1, -2 do
							local y = bend.cross(j, side, sx, sy, ux, uy, g.line_x, g.side, lim)
							if y ~= nil and abs(y) <= inside then
								local bg = abs(y - ky)
								if bg - gain > val and not bend.meets(j, side, sx, sy, ux, uy, line, g.side, nm, MX, MY, MVX, MVY, tall, reach) then
									kg, val, hold = bg, bg - gain, side * h
								end
							end
						end
					end
				end
			end
			if kg >= 0 then
				local part = 0
				if range > 0 then
					part = (range - dist) / range
				end
				if kg > wide then
					kg = wide
				end
				local sc = worth_of.at(worth_of.SHOT, part + cfg.keeper_worth * kg)
				scurl[d] = hold
				if sc > best then
					best, best_d = sc, d
				end
			end
		end
	end
	return best, best_d
end

--- The press, held as long as perception's wind-up for d says (a tap for
-- the finish, the hold for the power kick, which fires by itself), and the
-- stick after the strike (the bend M.score chose for d): pad.lua runs it,
-- and the follow-through.
function M.start(c, d)
	local len = c.P.sk[d] -- the hold: kick.hold_ticks
	local curl = c.scurl[d]
	if len <= 2 then
		len = 1 -- the tap (struck on the release, 2 ticks from now)
		curl = 0
	end
	c.pad.kick_start(c.mind, c.i, d, len, curl)
	c.mind.tx[c.i], c.mind.ty[c.i] = c.goal.line_x, 0
end

function M.act(c, f)
	if not c.pad.kick_step(c.state, c.mind, c.i, c.p, f) then
		c.pad.stand(f)
		return false
	end
	return true
end

return M
