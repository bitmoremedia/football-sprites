-- match/sim/sandbox.lua
-- The milestone 1 kick-about, as a match MODE. A mode is a module that
-- world.lua drives through four functions and that owns everything specific
-- to one kind of match, so the generic modules (ball, player, dribble, kick,
-- keeper) never read cfg.sandbox:
--   setup(state)             build state.teams, state.players and the mode's
--                            own bookkeeping, and place the ball
--   refresh(state)           the config was tuned between steps: re-derive
--                            whatever the mode keeps in the state
--   reset_ball(state, why)   put the ball back into play
--   rules(state, ball_ok)    world step 8, after the ball has moved
--   check(state)             true if the mode's own tables are intact (used
--                            before a snapshot is restored)
--
-- Sandbox setup: team 1 attacks goal 2 (+x; M.swap_ends turns the kick-about
-- round to goal 1) and has one human outfield
-- player on input slot 1; team 2 defends goal 2 with one AI keeper. There is
-- no referee, only a ball that must always come back into play, and a few
-- counters.
--
--   * GOAL: the ball model emits "goal" when the whole ball is over the line
--     inside the frame (at a wall end: when it strikes the painted goal; it
--     then comes back off the wall, dead). The goal is counted and
--     sandbox.goal_reset_ticks later the ball respawns.
--   * THE SCORER RUNS BACK (plan 41): on the goal's tick the scorer (the
--     last outfield player to touch the ball; a keeper's touch does not
--     count) is taken off the stick (run_back = 1, player.lua runs him back
--     to the halfway line and stops him there). Not after an own goal. The
--     respawn waits for him: it comes once he is standing at halfway, and
--     never sooner than goal_reset_ticks. Every reset gives him back.
--     With sandbox.goal_reset_player 1 that respawn also stands him back
--     on his start, on the ball (the owner, 28 Nov 2026).
--   * RESPAWN (sandbox.reset_ball): the ball is put at rest on its spawn
--     point, every keeper is stood back on his set position and a "reset"
--     event { reason, x, y } is emitted. The spawn point is the fixed point
--     (ball_spawn_x, ball_spawn_y), or with sandbox.ball_spawn_mode = 1 a
--     point ball_spawn_ahead metres in front of player 1 (kept spawn_inset
--     inside the lines) so play restarts at his feet.
--   * DEAD BALL: a ball lying still (slower than dead_speed) where it cannot
--     be played respawns: after dead_reset_ticks in a net or on top of one,
--     after behind_reset_ticks anywhere behind a goal line. A ball in the
--     keeper's hands or at the feet of a player who owns it is never dead.
--   * BOUNDS: a ball that turns non-finite or gets more than
--     sandbox.bounds_slack outside the walls respawns at once. At a wall or
--     railing end: as soon as the whole ball is over it.
--   * A PENALTY (plan 66, match/sim/penalty.lua): given (penalty.award), the
--     ball dead for its pause, then set up on the spot and taken by the
--     person, the keeper guessing. While the ball is dead for it nothing
--     below but the bounds check and the goal count runs (no dead-ball
--     respawn); a goal already given (its respawn pending) or scored on the
--     same tick stands instead. Every respawn forgets it.
--   * DEBUG: any pad pressing `reset` restarts the kick-about (world.step
--     asks): the attacker back on his start (player_spawn_x/y, facing
--     player_spawn_dir, standing), then the ball and keepers as a respawn.
--
-- Counters (state.stats; shots, on target and saves went in plan 31):
--   goals      goals, however the ball got there
--   woodwork   post and bar hits
--   resets     respawns
--
-- Bookkeeping (state.sandbox, plain numbers):
--   reset_timer   ticks until the respawn after a goal, 0 = none pending
--   dead_ticks    ticks the ball has been lying dead
--   toucher       id of the last outfield player to touch the ball, 0 = none
--                 since the last reset (the scorer, if it goes in)

local events = require("match.sim.events")
local vec = require("match.sim.vec")
local trig = require("match.sim.trig")
local ball = require("match.sim.ball")
local rng = require("match.sim.rng")
local pitch = require("match.sim.pitch")
local player = require("match.sim.player")
local kick = require("match.sim.kick")
local keeper = require("match.sim.keeper")
local dribble = require("match.sim.dribble")
local penalty = require("match.sim.penalty")
local cross = require("match.sim.cross")

local M = {}

local floor = math.floor
local clamp = vec.clamp

-- Is the kick-about crossing the ball in (header and volley practice, plan 68)?
local function crossing(state)
	local v = state.cfg.sandbox.crosses
	return type(v) == "number" and v >= 1
end

--- Fresh bookkeeping table for state.sandbox.
function M.new()
	return { reset_timer = 0, dead_ticks = 0, toucher = 0 }
end

--- Fresh counters for state.stats.
function M.new_stats()
	return { goals = 0, woodwork = 0, resets = 0 }
end

-- Which way the attacker plays: 1 while he attacks goal 2 (+x, the top of
-- the screen), -1 once the ends are swapped (M.swap_ends). The spawn points
-- in the config are written for +x; for -x they are turned half a turn
-- about the centre spot.
local function way(state)
	local t = state.teams and state.teams[1]
	if t and t.attacks == 1 then
		return -1
	end
	return 1
end

--- Where the ball respawns right now. Returns x, y.
function M.spawn_point(state)
	local sb = state.cfg.sandbox
	local w = way(state)
	local x, y = w * sb.ball_spawn_x, w * sb.ball_spawn_y
	local p = state.players[1]
	if sb.ball_spawn_mode >= 1 and p ~= nil then
		local ahead = sb.ball_spawn_ahead
		x, y = p.x + p.fx * ahead, p.y + p.fy * ahead
	end
	local geom = state.geom
	local inset = sb.spawn_inset
	if not (inset >= 0) then
		inset = 0
	end
	local lx, ly = geom.half_length - inset, geom.half_width - inset
	if lx < 0 then
		lx = 0
	end
	if ly < 0 then
		ly = 0
	end
	if not (x == x) or not (y == y) then
		x, y = 0, 0
	end
	return clamp(x, -lx, lx), clamp(y, -ly, ly)
end

--- Where keeper p stands when set: keeper_spawn_depth in front of the middle
-- of his goal. Returns x, y.
function M.keeper_point(state, p)
	local g = state.geom.goals[p.k_goal]
	if g == nil then
		return p.x, p.y
	end
	return g.line_x - g.side * state.cfg.sandbox.keeper_spawn_depth, 0
end

local function new_player(id, team, role, slot, x, y, dir)
	local fx, fy = trig.dir_vec(dir)
	return player.init({
		id = id,
		team = team,
		role = role, -- "outfield" or "keeper"
		slot = slot, -- input slot index, 0 = AI
		x = x,
		y = y,
		vx = 0,
		vy = 0,
		fx = fx,
		fy = fy,
		dir = dir,
		-- Per-player attribute OVERRIDES. Empty here: everyone in the sandbox
		-- has the config's default set (attrs.get falls back to it), so tuning
		-- attrs.default.* reaches them without touching the players.
		attrs = {},
	})
end

local function valid_dir(dir)
	if type(dir) ~= "number" or dir ~= dir then
		return 1
	end
	dir = floor(dir)
	if dir < 1 or dir > 8 then
		return 1
	end
	return dir
end

--- Mode setup, called once by world.new on a state that already has its
-- config, geometry, ball and pads: teams, players, bookkeeping, ball spawn.
function M.setup(state)
	local sb = state.cfg.sandbox
	state.teams = {
		{ attacks = 2, defends = 1 },
		{ attacks = 1, defends = 2 },
	}
	state.stats = M.new_stats()
	state.sandbox = M.new()
	state.players[1] = new_player(1, 1, "outfield", 1, sb.player_spawn_x, sb.player_spawn_y, valid_dir(sb.player_spawn_dir))
	-- the keeper stands on his set position in the goal his team defends (+x)
	local g = state.geom.goals[state.teams[2].defends]
	local k = new_player(2, 2, "keeper", 0, g.line_x - g.side * sb.keeper_spawn_depth, 0, (g.side > 0) and 5 or 1)
	state.players[2] = k
	keeper.init(state, k)
	M.refresh(state)
	if crossing(state) then
		M.place_attacker(state)
	end
	local bx, by = M.spawn_point(state)
	ball.place(state.ball, bx, by, 0)
end

--- The config changed between steps (live tuning) and world.refresh has
-- re-derived the geometry: bring what this mode keeps in the state back in
-- line. Keepers throw toward the ball spawn point, and nothing is left
-- outside walls that a pitch resize has moved: a keeper is stood back on his
-- set position, an outfield player and a free ball are brought back to the
-- wall at once (not one step later).
function M.refresh(state)
	local sb = state.cfg.sandbox
	local geom = state.geom
	-- ANY WAY in the kick-about (this repo's; sandbox.any_way): the stick is not snapped
	state.pad_any = (sb.any_way or 0) >= 1
	local players = state.players
	local body = state.cfg.player.body_radius
	if not (body > 0) then
		body = 0
	end
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and vec.finite(p.x) and vec.finite(p.y) then
			local lo, hi = pitch.x_range(geom, body, true)
			p.x = clamp(p.x, lo, hi)
			p.y = clamp(p.y, -(geom.wall_y - body), geom.wall_y - body)
		end
		if p.role == "keeper" and p.k_goal ~= nil then
			local w = way(state)
			p.k_throw_x, p.k_throw_y = w * sb.ball_spawn_x, w * sb.ball_spawn_y
			if p.x > geom.goals[2].stop or p.x < -geom.goals[1].stop or p.y > geom.wall_y or p.y < -geom.wall_y then
				if state.ball.held_by == p.id then
					state.ball.held_by = 0
				end
				local kx, ky = M.keeper_point(state, p)
				keeper.place(state, p, kx, ky)
			end
		end
	end
	local b = state.ball
	if b.held_by == 0 and vec.finite(b.x) and vec.finite(b.y) then
		local r = state.cfg.ball.radius
		local walled = state.cfg.walls.active > 0
		local lo, hi = pitch.x_range(geom, r, walled)
		b.x = clamp(b.x, lo, hi)
		if walled then
			b.y = clamp(b.y, -(geom.wall_y - r), geom.wall_y - r)
		end
	end
end

-- |x| beyond which the ball has left the playing area at end gi: slack
-- outside the run-off wall of a net end; at a wall or railing end as soon as
-- the whole ball is over it (behind the goal line, clear of a railing's
-- top rail), since nothing behind it would ever bring it back.
local function out_x(state, gi, slack)
	local geom = state.geom
	local g = geom.goals[gi]
	if g.kind == pitch.NET then
		return g.stop + slack
	end
	return geom.half_length + state.cfg.ball.radius + geom.post_radius
end

local STATS = { "goals", "woodwork", "resets" }
local BOOKS = { "reset_timer", "dead_ticks", "toucher" }

--- True when the mode's own tables in state `s` (a snapshot about to be
-- restored) have every number the rules read.
function M.check(s)
	for i = 1, #STATS do
		if not vec.finite(s.stats[STATS[i]]) then
			return false
		end
	end
	for i = 1, #BOOKS do
		if not vec.finite(s.sandbox[BOOKS[i]]) then
			return false
		end
	end
	return true
end

--- Stand player 1 (the attacker) back on his start: player_spawn_x/y,
-- facing player_spawn_dir, standing still, with every swing, cooldown and
-- close-control count cleared.
function M.place_attacker(state)
	local sb = state.cfg.sandbox
	local p = state.players[1]
	if p == nil or p.role ~= "outfield" then
		return
	end
	local dir = valid_dir(sb.player_spawn_dir)
	local w = way(state)
	if w < 0 then
		dir = dir + 4 -- half a turn
		if dir > 8 then
			dir = dir - 8
		end
	end
	p.x, p.y = w * sb.player_spawn_x, w * sb.player_spawn_y
	if crossing(state) then
		p.x, p.y = w * (state.geom.half_length - state.cfg.pitch.penalty_area_depth), 0 -- on the edge of the box, to run in at the cross
	end
	p.vx, p.vy = 0, 0
	p.dir = dir
	p.fx, p.fy = trig.dir_vec(dir)
	player.init(p)
end

--- Put the ball back on its spawn point, stand the keepers on their set
-- positions and emit a "reset" event. reason is a short string: "goal",
-- "dead", "debug" or "bounds". The "debug" reset (the reset button) is a
-- full restart of the kick-about: the attacker goes back to his start too,
-- before the spawn point is worked out (it can depend on where he is).
-- With sandbox.goal_reset_player 1 the respawn after a goal does that too:
-- he is back on the ball, ready for the next shot.
function M.reset_ball(state, reason)
	if reason == "debug" or (reason == "goal" and state.cfg.sandbox.goal_reset_player >= 1) then
		M.place_attacker(state)
	end
	local x, y = M.spawn_point(state)
	ball.place(state.ball, x, y, 0)
	kick.cancel_aftertouch(state.ball)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and p.k_goal ~= nil then
			local kx, ky = M.keeper_point(state, p)
			keeper.place(state, p, kx, ky)
		end
	end
	player.end_run_back(state) -- back on the stick (plan 41)
	penalty.clear(state) -- (plan 66: a respawn forgets any penalty)
	state.sandbox.reset_timer = 0
	state.sandbox.dead_ticks = 0
	if state.sandbox.cross_age ~= nil then
		state.sandbox.cross_age, state.sandbox.cross_wait, state.sandbox.cross_set = 1e6, 0, 0 -- (crosses: the next one comes)
	end
	state.sandbox.toucher = 0
	state.stats.resets = state.stats.resets + 1
	local e = events.emit(state, "reset")
	e.reason = reason
	e.x, e.y = state.ball.x, state.ball.y
end

--- Swap ends (the debug "ends" input, plan 39): each team now attacks the
-- goal it defended, every keeper moves to the goal he now defends and faces
-- the pitch, and the kick-about restarts as the reset button does, with
-- the starts turned to the new end.
function M.swap_ends(state)
	local teams = state.teams
	for i = 1, #teams do
		local t = teams[i]
		t.attacks, t.defends = t.defends, t.attacks
	end
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and p.k_goal ~= nil then
			local side = teams[p.team]
			local g = side and state.geom.goals[side.defends]
			if g then
				p.k_goal = side.defends
				p.dir = (g.side > 0) and 5 or 1
				p.fx, p.fy = trig.dir_vec(p.dir)
			end
		end
	end
	M.refresh(state) -- where the keepers throw to
	M.reset_ball(state, "debug")
end

local function player_by_id(state, id)
	local players = state.players
	for i = 1, #players do
		if players[i].id == id then
			return players[i]
		end
	end
	return nil
end

-- The goal in goal gi was given: the scorer is taken off the stick and runs
-- back to halfway (plan 41). Nothing for an own goal or a goal nobody
-- outfield touched.
local function start_run_back(state, gi)
	local p = player_by_id(state, state.sandbox.toucher)
	if p == nil or p.role ~= "outfield" or crossing(state) then
		return -- (header practice: straight back to the next cross)
	end
	local team = state.teams[p.team]
	if team == nil or team.defends == gi then
		return -- an own goal
	end
	player.start_run_back(p, state.stats.goals) -- (the celebrations take turns: see there)
	if state.ball.owner == p.id then
		dribble.release(state, nil)
	end
end

-- CROSSES (plan 68, header practice; sandbox.crosses 1). While nobody has the
-- ball at his feet and it is finished with (slow on the grass, in a keeper's
-- hands, or 6 s old), the next comes sandbox.cross_wait_ticks later, the wings
-- in turn: the ball is put down out wide cross_show_ticks before it is struck
-- (match/sim/cross.lua, where the kinds are). A respawn counts as finished.
-- Bookkeeping, only while it is on: sandbox.cross_wait (ticks waited for the
-- next), cross_age (ticks since the last), cross_side (the wing), cross_set
-- (1: the ball is down out wide, to be struck).
local function crosses(state)
	local sb = state.cfg.sandbox
	local sx = state.sandbox
	if not (sb.crosses and sb.crosses >= 1) then
		sx.cross_wait, sx.cross_age, sx.cross_side, sx.cross_set = nil, nil, nil, nil
		return
	end
	local b = state.ball
	local p = state.players[1]
	if sx.cross_wait == nil then
		sx.cross_wait, sx.cross_age, sx.cross_side, sx.cross_set = 0, 1e6, 1, 0
	end
	sx.cross_age = sx.cross_age + 1
	if sx.reset_timer > 0 or (p ~= nil and p.run_back ~= 0) then
		sx.cross_wait, sx.cross_set = 0, 0
		return
	end
	local speed2 = b.vx * b.vx + b.vy * b.vy
	local over = (b.held_by ~= 0 and sx.cross_age > 60) or (b.owner == 0 and (sx.cross_age > 360 or (b.z <= 0 and speed2 < 9)))
	if b.owner ~= 0 and sx.cross_age > 1e5 then
		over = true -- (the first, or after a respawn at his feet: he is served)
	end
	if not over then
		sx.cross_wait, sx.cross_set = 0, 0
		return
	end
	sx.cross_wait = sx.cross_wait + 1
	local wait = floor(sb.cross_wait_ticks)
	local show = floor(sb.cross_show_ticks)
	if p == nil then
		return
	end
	if sx.cross_set == 0 and sx.cross_wait >= wait - show then
		sx.cross_set = 1
		sx.cross_side = -sx.cross_side
		cross.stand(state, way(state), sx.cross_side)
	end
	if sx.cross_set == 1 and sx.cross_wait >= wait then
		sx.cross_wait, sx.cross_age, sx.cross_set = 0, 0, 0
		cross.strike(state, way(state), sx.cross_side, p)
	end
end

--- World step 8: bookkeeping after the ball has moved. ball_ok is the result
-- of ball.step (false if the ball had to be repaired).
function M.rules(state, ball_ok)
	local sb = state.cfg.sandbox
	local sx = state.sandbox
	local stats = state.stats
	local b = state.ball
	local geom = state.geom
	local ev = state.events

	-- A ball that broke (non-finite) or escaped the walls (or went over an end
	-- wall) comes straight back.
	local slack = sb.bounds_slack
	if not (slack >= 0) then
		slack = 0
	end
	if not ball_ok or b.x > out_x(state, 2, slack) or b.x < -out_x(state, 1, slack) or b.y > geom.wall_y + slack or b.y < -geom.wall_y - slack then
		M.reset_ball(state, "bounds")
		return
	end

	-- The last outfield player to touch the ball (the scorer if it goes in).
	if b.last_touch ~= 0 and b.last_touch ~= sx.toucher then
		local p = player_by_id(state, b.last_touch)
		if p ~= nil and p.role == "outfield" then
			sx.toucher = p.id
		end
	end

	-- Respawn countdown after a goal. On its last tick it waits for the
	-- scorer to be standing at halfway.
	if sx.reset_timer > 0 then
		if sx.reset_timer > 1 then
			sx.reset_timer = sx.reset_timer - 1
		elseif not player.running_back(state) then
			M.reset_ball(state, "goal")
			return
		end
	end

	-- Count what happened this step, in the order it happened.
	for i = 1, #ev do
		local t = ev[i].type
		if t == "goal" then
			stats.goals = stats.goals + 1
			local delay = floor(sb.goal_reset_ticks)
			if not (delay >= 1) then
				delay = 1
			end
			sx.reset_timer = delay -- the ball respawns this many ticks later at the soonest
			start_run_back(state, ev[i].goal)
		elseif t == "post" then
			stats.woodwork = stats.woodwork + 1
		end
	end

	-- A penalty (plan 66): given, its pause and set-up, until it is struck
	if penalty.rules(state, sx.reset_timer > 0) then
		sx.dead_ticks = 0
		return
	end

	crosses(state)

	-- Dead ball: lying still where it cannot be played. After a goal the
	-- countdown above takes care of it.
	local dead = false
	local limit = sb.dead_reset_ticks
	local sp2 = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz
	if b.held_by == 0 and b.owner == 0 and sp2 < sb.dead_speed * sb.dead_speed then
		local g = geom.goals[pitch.goal_index(b.x)]
		local d = g.side * b.x
		if b.z > sb.dead_height then
			dead = true -- on top of a net
		elseif d > g.plane and d < g.back and b.y > -geom.net_y and b.y < geom.net_y then
			dead = true -- in a net
		elseif d > geom.half_length + state.cfg.ball.radius then
			dead = true -- behind the goal line: fetch it for him, but not at once
			limit = sb.behind_reset_ticks
		end
	end
	if dead then
		sx.dead_ticks = sx.dead_ticks + 1
	else
		sx.dead_ticks = 0
	end
	if dead and sx.reset_timer == 0 and sx.dead_ticks >= limit then
		M.reset_ball(state, "dead")
	end
end

return M
