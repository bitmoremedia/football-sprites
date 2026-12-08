-- match/sim/brains/a/restart.lua
-- Intent "restart" (brain a): our throw-in, corner or kick-off, and I am
-- the taker (state.fixture.restart.taker; plan 33, rules 14 to 20; the
-- kick-off: match/sim/restart.lua THE KICK-OFF). The match runs him to the
-- spot (restart.lua; at a kick-off he is stood on it); there he stands with
-- the ball, and his stick only turns him. A kick-off he plays as a corner:
-- the short ball (a tap to a team-mate), never a run with it. Perception judges his 8 ways from where the ball leaves
-- him (perceive.lua, RESTART LINES): the short ball in lm.. (the tapped
-- throw to feet, or the corner's tap pass), the long throw in hm.. He plays
-- it QUICKLY (the owner: no ceremony):
--   * a way is ON when a team-mate gets to the ball first, with
--     brain_a.pass_margin_ticks to spare over every opponent and
--     wall_margin_ticks before it would go out of play, and it neither
--     rolls on into his own goal nor crosses his own goalmouth (pass.lua's
--     tests). Square and back count: from a restart any safe ball will do;
--   * a short ball that is on: at once, the one that gains most ground
--     (pass.lua's worth: pass_gain, up to gain_scale);
--   * no short ball on, at a throw-in: the long throw (the hold) if one is
--     on;
--   * nothing on after brain_a.restart_patience ticks with the ball (his
--     team-mates have had time to offer): the ball a team-mate gets to
--     first with the most to spare, short or long; if no team-mate gets
--     to any first, the one that gives the opponents longest to get to it
--     and stays in play longest. So the match never has to take it for him
--     (fixture.restart_wait_ticks; at a kick-off kickoff_wait_ticks) and he
--     never simply gives it away.
-- THE NEW THROW-IN (fixture.throw_in_new = 1, match/sim/restart.lua; the
-- percept's restart lines then have lq = 2): the short ball of each way is
-- the tap's throw as the sim aims it (to the feet of the man the sought
-- pass's funnel finds), and each way also has Triangle's throw into space
-- ahead of a runner (the through ball's arrays, wt .. ww). A Triangle throw
-- that is on is played instead of the short ball when it is worth more
-- (pass_gain, as above: it gains more ground); then, as above, the long
-- throw, and after restart_patience the ball to fall back on (short or
-- long).
-- The press is the pad's own (pad.lua): the stick on the way and the button
-- on the same tick (restart.lua turns him as the button goes down), one tick
-- for the tap (Triangle for the throw into space), kick.hold_ticks for the
-- long throw, then the stick held on the way.

local trig = require("match.sim.trig")
local kick = require("match.sim.kick")
local pass = require("match.sim.brains.a.pass")
local sim_restart = require("match.sim.restart")
local hide = require("match.sim.hide")

local M = {}

M.NAME = "restart"

local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- Would the ball from (ax, ay) to (ex, ey) cross his own goalmouth (come
-- within keeper.claim_dist of its middle)? (pass.across_own_goal for any
-- line.)
local function across(c, ax, ay, ex, ey)
	local state = c.state
	local own = state.geom.goals[state.teams[c.team].defends]
	local dx, dy = ex - ax, ey - ay
	local qx, qy = own.line_x - ax, -ay
	local len2 = dx * dx + dy * dy
	local t = 0
	if len2 > 0 then
		t = clamp((qx * dx + qy * dy) / len2, 0, 1)
	end
	local px, py = ax + dx * t - own.line_x, ay + dy * t
	local claim = state.cfg.keeper.claim_dist
	return px * px + py * py < claim * claim
end

-- The ways Triangle's throws leave on (THE NEW THROW-IN), as
-- pass.into_own_goal reads a line's way. Scratch: pointed at the percept's
-- arrays before each use.
local tri_ways = { lux = false, luy = false }

-- One set of lines (the short ball: P.lm.., or the long throw: P.hm..;
-- Triangle's throw: P.wm.., with F its ways and `aimed` the man each is
-- for, 0 = no such throw that way): the best way that is on (worth, way)
-- and the best way to fall back on (score, way); 0 = none.
local function best_of(c, m, mt, mx, my, o, ot, w, ox, oy, F, aimed)
	local cfg, s = c.cfg, c.s
	local on_w, on_d = -1e18, 0
	local fb_w, fb_d = -1e18, 0
	for r = 1, 8 do
		local d = c.world_dir[r]
		local wall = w[d]
		if (aimed == nil or aimed[d] ~= 0) and not pass.into_own_goal(c, d, F) and not across(c, ox[d], oy[d], mx[d], my[d]) then
			local soon = ot[d] -- the first of them to it, or it is out
			if wall < soon then
				soon = wall
			end
			if m[d] ~= 0 and mt[d] < soon then
				-- a team-mate is first to it
				local spare = soon - mt[d]
				if ot[d] - mt[d] >= cfg.pass_margin_ticks and wall - mt[d] >= cfg.wall_margin_ticks then
					local gain = s * (mx[d] - ox[d])
					local wv = cfg.pass_gain * clamp(gain / cfg.gain_scale, -1, 1)
					if wv > on_w then
						on_w, on_d = wv, d
					end
				end
				if spare > fb_w then
					fb_w, fb_d = spare, d
				end
			elseif soon - 1e6 > fb_w then
				-- nobody of ours first: give them as long as possible
				fb_w, fb_d = soon - 1e6, d
			end
		end
	end
	return on_w, on_d, fb_w, fb_d
end

--- THE NEW THROW-IN, team-mates come to offer: is player id one of the
-- brain_a.throw_offer men of ours nearest the spot of our pending throw-in
-- (not the taker; ties to the lower id)? Then the spot (x, y), else nil.
-- (support.lua brings such a man's place to within brain_a.throw_offer_dist
-- of the spot, so he offers in short-throw range.)
function M.offers(c, id)
	local state = c.state
	local r = state.fixture.restart
	local n = c.cfg.throw_offer
	if r == nil or r.kind ~= "throw_in" or r.team ~= c.team or id == r.taker or not (n ~= nil and n >= 1) or not sim_restart.new_on(state) then
		return nil
	end
	local players = state.players
	local p = players[id]
	local dx, dy = p.x - r.sx, p.y - r.sy
	local mine = dx * dx + dy * dy
	local squad = hide.squad(state, c.team)
	local ahead = 0
	for k = 1, #squad do
		local q = players[squad[k]]
		if q.id ~= id and q.id ~= r.taker then
			local ex, ey = q.x - r.sx, q.y - r.sy
			local d = ex * ex + ey * ey
			if d < mine or (d == mine and q.id < id) then
				ahead = ahead + 1
			end
		end
	end
	if ahead < n then
		return r.sx, r.sy
	end
	return nil
end

--- Choose and, when it is time, start the press; writes his frame.
function M.act(c, f)
	local state, mind, i, p, P = c.state, c.mind, c.i, c.p, c.P
	local r = state.fixture.restart
	mind.dir[i] = 0
	mind.tx[i], mind.ty[i] = p.x, p.y
	if r == nil or r.taker ~= p.id or r.stage ~= "ready" or P.lc ~= p.id then
		c.pad.stand(f) -- (running to the spot the match drives him)
		return
	end
	local throw = r.kind == "throw_in"
	local on_w, d, fb_s, fb_d = best_of(c, P.lm, P.lmt, P.lmx, P.lmy, P.lo, P.lot, P.lw, P.lox, P.loy)
	local len = 1
	local tri = false
	local tx, ty = P.lmx, P.lmy
	local how = 1 -- (the probe's score: 1 the short ball on, 2 the long throw on, 3 / 4 the short / long ball to fall back on, 5 Triangle's throw on)
	if throw and P.lq == 2 then
		-- THE NEW THROW-IN: Triangle's throw into space, if it is worth more
		tri_ways.lux, tri_ways.luy = P.wux, P.wuy
		local tw, td = best_of(c, P.wm, P.wmt, P.wmx, P.wmy, P.wo, P.wot, P.ww, P.lox, P.loy, tri_ways, P.wt)
		if td ~= 0 and (d == 0 or tw > on_w) then
			d, tri, how = td, true, 5
			tx, ty = P.wmx, P.wmy
		end
	end
	if d == 0 and throw and P.hc == p.id then
		local _, hd, hfb_s, hfb_d = best_of(c, P.hm, P.hmt, P.hmx, P.hmy, P.ho, P.hot, P.hw, P.hox, P.hoy)
		if hd ~= 0 then
			how, tri = 2, false
			d, len, tx, ty = hd, kick.hold_ticks(state.cfg), P.hmx, P.hmy
		elseif hfb_d ~= 0 and (fb_d == 0 or hfb_s > fb_s) then
			fb_s, fb_d = hfb_s, -hfb_d -- (the long throw: marked by its sign)
		end
	end
	-- never so long that the match takes it for him (fixture.restart_wait_ticks;
	-- at a kick-off kickoff_wait_ticks: the patience is the same)
	local patience = c.cfg.restart_patience
	local most = sim_restart.wait_ticks(state, r) - 2
	if patience > most then
		patience = most
	end
	if d == 0 and r.ticks >= patience and fb_d ~= 0 then
		d, how = fb_d, 3
		if d < 0 then
			d, len, tx, ty, how = -d, kick.hold_ticks(state.cfg), P.hmx, P.hmy, 4
		end
	end
	if d == 0 then
		c.pad.stand(f)
		return
	end
	mind.dir[i] = d
	mind.score[i] = how
	mind.tx[i], mind.ty[i] = tx[d], ty[d]
	c.pad.kick_start(mind, i, d, len, 0, tri)
	c.pad.kick_step(state, mind, i, p, f)
end

return M
