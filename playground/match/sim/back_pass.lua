-- match/sim/back_pass.lua
-- THE PASS BACK TO THE KEEPER (plan 82 B; the owner, 1 Dec 2026: "we should
-- be able to pass back to our keeper at which point he needs to control it
-- with his feet and play a pass (if it the current players keeper then the
-- player should control him at that point like an onfield player and be
-- able to run with him wherever he likes etc) Unless it was a header back
-- to him then he can pick it up."). Team match only, with config
-- pass.keeper 1 (the kick-about has no such key and never comes here).
--
--   * WHO IS FOUND. A tap (seek.lua) and a header or volley played as a
--     pass (head.lua) may find the passer's own keeper (match/sim/funnel.lua
--     THE KEEPER): only when no outfield team-mate is in the funnel of the
--     way he faces, only by the funnel's own test (within pass.arc of his
--     facing and pass.range of the ball), before the wide look, and only a
--     keeper standing set (not diving, down, holding or reading a chip). So
--     he never takes a pass meant for an outfield man near that line. The
--     through ball never finds him.
--   * KICKED TO HIM (M.rules, world step 8). A "kick" event of a team-mate
--     of his whose `to` is the keeper, struck with the foot (any kick but a
--     header: a tap, a volley or an overhead kick played as a pass), makes
--     the ball his NOT TO HANDLE: state.fixture.no_hands = his id, no_hands_by
--     = the kicker. A ball a team-mate HEADED to him (a header or a diving
--     header played as a pass) is not: he takes it in his hands as ever. It
--     stays not his to handle until somebody else has touched it (the ball's
--     last touch is anybody but him or that kicker; any kick this tick by
--     anybody else), he has kicked it himself, or it is dead (held, in a
--     goal, out or its restart pending, a goal, a kick-off, a pause, a
--     penalty or a free kick given, half time or full time).
--   * HE PLAYS IT WITH HIS FEET (M.on) while it is not his to handle: from
--     the tick after it is struck he is an outfield man for it. world.step
--     moves him by his pad (player.step), and kick.step and dribble.step
--     play the ball for him exactly as for an outfield man (the dribble
--     rules, fixture.carry_pace, tap, hold and Triangle as where he stands);
--     keeper.step only stands his body up (no reading, no dive, no catch, no
--     parry, no walk to a slow ball: he never handles it). His pad (slot =
--     his id, control.lua) is filled by control.lua: THE MAN IT IS FOR
--     (receive.frame) until he has it, then the person's (control.lua; the
--     person is given him the tick he has it: fixture.lua SWITCHING), or
--     the computer's keeper's (match/sim/keeper_feet.lua) on a side no
--     person plays for; neutral on a person's side until the person is on
--     him. Bodies pass through him as through an outfield man
--     (contact.lua), he can be challenged (take.lua) and slid at
--     (slide.lua: through his back it is a foul, as on anybody; he is not
--     floored). When the ball has left him he is keeper.lua's again and
--     goes back to his goal by its own rules.
-- Pure Lua, no requires; plain data in state.fixture (no_hands, no_hands_by:
-- absent reads as 0).

local M = {}

--- Is the pass back on (config pass.keeper 1; team match only)?
function M.enabled(cfg)
	local pc = cfg.pass
	local v = pc and pc.keeper
	return type(v) == "number" and v >= 1
end

--- The id of the keeper the ball is not to be handled by, 0 = none.
function M.keeper(state)
	local fx = state.fixture
	return (fx ~= nil and fx.no_hands) or 0
end

--- Does keeper p play the ball with his feet this tick (see HE PLAYS IT
-- WITH HIS FEET)? Fixed for the whole tick: only M.rules (step 8) changes it.
function M.on(state, p)
	local fx = state.fixture
	return fx ~= nil and p.role == "keeper" and (fx.no_hands or 0) == p.id
end

--- Was a ball kicked to keeper p this very tick (a "kick" event of this
-- step, before M.rules has seen it)? keeper.step leaves it alone too.
function M.kicked_now(state, p)
	if p.role ~= "keeper" or state.fixture == nil or not M.enabled(state.cfg) then
		return false
	end
	local ev = state.events
	local players = state.players
	local hit = false
	for i = 1, #ev do
		local e = ev[i]
		if e.type == "kick" then
			local q = players[e.player]
			hit = e.to == p.id and q ~= nil and q.team == p.team and q.id ~= p.id and M.foot(e)
		end
	end
	return hit
end

--- Is the "kick" event e struck with the foot (not a header)?
function M.foot(e)
	return e.header == nil or e.touch == "volley" or e.touch == "overhead"
end

--- World step 8, after the mode's rules (fixture.lua): KICKED TO HIM, and
-- when it stops being so (see the header).
function M.rules(state)
	local fx = state.fixture
	if fx == nil then
		return
	end
	local players = state.players
	local nh, by = fx.no_hands or 0, fx.no_hands_by or 0
	local on = M.enabled(state.cfg)
	local ev = state.events
	for i = 1, #ev do
		local e = ev[i]
		if e.type == "kick" then
			local p = players[e.player]
			local q = players[e.to or 0]
			if on and p ~= nil and q ~= nil and q.role == "keeper" and q.team == p.team and q.id ~= p.id and M.foot(e) then
				nh, by = q.id, p.id -- kicked to him: not his to handle
			else
				nh, by = 0, 0 -- anybody else's kick, or his own: it has left him
			end
		elseif e.type == "throw" or e.type == "catch" or e.type == "save" or e.type == "reset" or e.type == "goal" or e.type == "out" or e.type == "foul" then
			nh, by = 0, 0
		end
	end
	if nh ~= 0 then
		local b = state.ball
		local lt = b.last_touch
		if not on or (lt ~= nh and lt ~= by) or (b.owner ~= 0 and b.owner ~= nh) or b.held_by ~= 0 or b.in_goal ~= 0
			or fx.restart ~= nil or (fx.out_wait or 0) > 0 or (fx.goal_timer or 0) > 0 or (fx.pause or 0) > 0
			or state.penalty ~= nil or state.free_kick ~= nil or (fx.phase ~= "first_half" and fx.phase ~= "second_half") then
			nh, by = 0, 0
		end
	end
	if nh == 0 then
		if fx.no_hands ~= nil then
			fx.no_hands, fx.no_hands_by = 0, 0
		end
	else
		fx.no_hands, fx.no_hands_by = nh, by
	end
end

--- Is state.fixture's part of this whole (a snapshot about to be
-- restored)? Absent reads as none.
function M.check(s)
	local fx = s.fixture
	local nh, by = fx.no_hands, fx.no_hands_by
	if nh == nil and by == nil then
		return true
	end
	local n = #s.players
	local function id_ok(v)
		return type(v) == "number" and v == math.floor(v) and v >= 0 and v <= n
	end
	if not id_ok(nh) or not id_ok(by) then
		return false
	end
	return nh == 0 or s.players[nh].role == "keeper"
end

return M
