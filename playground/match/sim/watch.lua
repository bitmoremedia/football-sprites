-- match/sim/watch.lua
-- EVERYBODY WATCHES THE BALL (plan 45 A; the owner, 25 Nov 2026: "players
-- should be looking at the ball at all times (wherever they are on the
-- pitch)"). Team match only: player.step calls M.face for a player whose
-- stick was let go this tick, and only when the config has a `fixture`
-- section (the kick-about has none, so it never gets here).
--
-- A man who is standing (his stick let go and his speed run down to
-- nothing, after this tick's step) turns to face the ball, snapped to the 8
-- ways. He keeps the way he faces while the ball is still near it
-- (fixture.watch_keep), so a ball on the line between two ways does not
-- flick him from one to the other, and a ball closer than
-- fixture.watch_near does not turn him at all. A running man still faces
-- the way he runs (the 8-direction rule, player.lua): this never touches
-- him, and it never changes how anybody moves (he is standing).
--
-- Left alone, because their facing is somebody's on purpose:
--   * the man a person's pad drives (state.control): his facing is the
--     person's, and his kicks leave along it (but not while a ball to his
--     feet is on its way to him and the game brings him to it, plan 47:
--     match/sim/receive.lua; he faces it);
--   * keepers (keeper.lua drives them);
--   * the man with the ball, or whose kick's aftertouch window is open, or
--     whose kick swing is open, or who is watching his power kick, or who
--     holds a button down (his run is locked: player.lua);
--   * the taker of a throw-in, corner or kick-off (restart.lua turns him);
--   * everybody while the match is stopped (a kick-off pause: they were
--     stood facing up the pitch; half-time; full time);
--   * a scorer running back (player.step never gets here for him).
-- Nothing is drawn at random and the order of players never matters: each
-- man's turn depends only on himself and the ball.

local trig = require("match.sim.trig")

local M = {}

local sqrt = math.sqrt
local snap8 = trig.snap8
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y

--- Turn standing player p (whose stick, pad, was let go this tick) to the
-- ball, if he should (see the header).
function M.face(state, p, pad)
	local fc = state.cfg.fixture
	local on = fc.watch_ball
	if on == nil or not (on > 0) then
		return
	end
	if p.role ~= "outfield" or p.speed ~= 0 or p.move_dir ~= 0 then
		return
	end
	if p.watch_ticks > 0 or p.swing_ticks > 0 or pad.kick or pad.through or pad.kick_released then
		return
	end
	local fx = state.fixture
	if fx == nil or fx.pause > 0 or fx.phase == "half_time" or fx.phase == "full_time" then
		return
	end
	local b = state.ball
	if b.owner == p.id or (b.at_player == p.id and b.at_ticks > 0) then
		return
	end
	local rs = fx.restart
	if rs ~= nil and rs.taker == p.id then
		return
	end
	local control = state.control
	-- (the man a ball to his feet is on its way to is the game's, whoever
	-- drives him: match/sim/receive.lua; he faces it standing)
	local recv = fx.pass_recv == 1 and fx.pass_by ~= 0 and fx.pass_to == p.id and type(fc.receive) == "number" and fc.receive >= 1
	if control ~= nil and not recv then
		for c = 1, #control do
			if control[c].player == p.id then
				return -- a person drives him
			end
		end
	end
	local dx, dy = b.x - p.x, b.y - p.y
	local d2 = dx * dx + dy * dy
	local near = fc.watch_near or 0
	if not (d2 > near * near) or not (d2 > 1e-12) then
		return
	end
	local keep = fc.watch_keep or 1
	local dist = sqrt(d2)
	if (dx * p.fx + dy * p.fy) >= keep * dist then
		return -- the ball is still near enough the way he faces
	end
	local d = snap8(dx, dy, 0)
	if d ~= 0 and d ~= p.dir then
		p.dir = d
		p.fx, p.fy = DIR_X[d], DIR_Y[d]
	end
end

return M
