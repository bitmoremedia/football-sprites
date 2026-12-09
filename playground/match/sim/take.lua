-- match/sim/take.lua
-- The team match's rule for a ball somebody OWNS (dribble.lua): it is never
-- knocked loose (the owner's decision, 23 Nov 2026: "opponents should always
-- take the ball cleanly if they get near enough (it never goes loose)"), and
-- a challenge for it can fail (the owner, 24 Nov 2026: "it's not a given you
-- will win the ball off the man. we need some kind of determinsitcly
-- 'random' setting as to if a defenders block challenge is sucessful or
-- not ... for now kets just assume all platers are equal").
--
-- dribble.step hands an owned ball to M.step for every outfield player who
-- does not own it, but only when the config has a `take` section, which
-- only the team match has (match/config/fixture_defaults.lua). The sandbox
-- never comes here and steps exactly as it always has.
--
--   * A CHALLENGE. An opponent of the owner whose body gets to the ball (his
--     centre within player.body_radius + ball.radius of the ball's, the
--     distance at which a body used to knock it loose), who may touch a ball
--     (touch_cooldown 0) and is not BEATEN (below), challenges for it. Each
--     challenge is decided at once by ONE draw from the sim's PRNG
--     (state.rng; nothing else here ever draws): he wins it with the chance
--     take.win_chance + (his "defending" - the owner's "dribbling") *
--     take.skill_spread (match/sim/attrs.lua; kept within 0..1; everybody
--     is equal for now, so it is win_chance). Who challenges first on a tick
--     two could is decided by the world's fair order (as for the take).
--   * WON: the TAKE. He becomes its owner on that tick, as
--     if he had gathered it: the ball stops dead where it is and comes to
--     his feet over dribble.settle_ticks, facing the way he faces (with
--     dribble.sticky it is pinned in front of him at once, as for any ball he
--     owns). A "touch" event of kind "take" (player = the taker, from = the
--     man who lost it); the loser gets dribble.release's "lose" event with
--     reason "take".
--   * LOST: BEATEN. Nothing happens to the ball: the owner keeps it as if
--     nobody had touched it. The challenger is beaten: he cannot challenge
--     for an owned ball again, anybody's, for take.beaten_ticks
--     (state.fixture.beaten[his id] = the tick he may again; cleared at a
--     kick-off), and meanwhile his body passes the owned ball by, as a
--     team-mate's does. Nothing else about him changes: he runs on at his
--     one pace, and he may gather a FREE ball as ever (a pass, a loose ball:
--     his touch_cooldown is not touched), except under fixture.no_deflect,
--     where a free ball goes through him until beaten_ticks have run. A "beaten" event { player (the
--     challenger), carrier (the owner), x, y, z (the ball) }.
--   * NO TAKE-BACK. The man who lost it cannot take it back, or gather any
--     ball, for take.retake_ticks (his touch_cooldown), so two players
--     standing on each other do not swap it every tick. Who takes first on
--     a tick both could is decided by the world's fair order (the per-player
--     loop runs the other way round on alternate ticks).
--   * A team-mate's body never takes the ball or knocks it off his own man:
--     it passes through.
--   * With fixture.pass_through (match/sim/contact.lua PASSING THROUGH)
--     the owner's body no longer holds a challenger off: one coming from
--     behind or the side runs through him to the ball and challenges as
--     above, with the same one draw. Nobody walks off with it without it.
--   * AT A KICK-OFF, until it is kicked (state.fixture.restart of kind
--     "kick_off", match/sim/restart.lua): nobody challenges for the taker's
--     ball. (The other side is held outside the centre circle meanwhile, so
--     nobody can get to it anyway; this holds whatever the circle is tuned
--     to.)
--   * Nothing else changes: a free ball (a pass, a shot, a loose ball) is
--     gathered or bounces off a body exactly as before (with
--     fixture.no_deflect it never bounces: a body takes it, and a beaten
--     man, like any man who may not play it, is not there for it:
--     dribble.lua THE BALL NEVER HITS A MAN), a kick that reaches
--     an opponent's ball strikes it as before (kick.lua), and keepers are
--     not touched by this.

local ball = require("match.sim.ball")
local events = require("match.sim.events")
local rng = require("match.sim.rng")
local attrs = require("match.sim.attrs")

local M = {}

-- The player with this id, or nil.
local function find(state, id)
	local players = state.players
	local p = players[id]
	if p ~= nil and p.id == id then
		return p
	end
	for i = 1, #players do
		if players[i].id == id then
			return players[i]
		end
	end
	return nil
end

-- A config number, or `default` when it is missing or junk.
local function num(v, default)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return v
end

--- The chance (0..1) that challenger p wins the ball off its owner (see
-- the header).
function M.chance(state, p, owner)
	local cfg = state.cfg
	local tc = cfg.take
	local c = num(tc.win_chance, 1)
	local spread = num(tc.skill_spread, 0)
	if spread ~= 0 then
		c = c + (attrs.get(cfg, p.attrs, "defending") - attrs.get(cfg, owner.attrs, "dribbling")) * spread
	end
	if not (c > 0) then
		return 0
	elseif c > 1 then
		return 1
	end
	return c
end

--- dribble.step for outfield player p while somebody else owns the ball
-- (team match only). Returns true if he took it this tick, false if nothing
-- happens between him and it (his body never moves an owned ball: no
-- challenge, or a challenge he lost).
-- `dribble` is passed in by dribble.lua (it requires this module).
function M.step(state, p, dribble)
	local b = state.ball
	local owner = find(state, b.owner)
	if owner == nil or owner.team == p.team or p.touch_cooldown > 0 then
		return false
	end
	local fx = state.fixture
	if fx ~= nil and fx.restart ~= nil and fx.restart.kind == "kick_off" then
		return false -- the kick-off is not kicked yet
	end
	local cfg = state.cfg
	local reach = cfg.player.body_radius + cfg.ball.radius
	if not (reach > 0) then
		return false
	end
	local rx, ry = b.x - p.x, b.y - p.y
	if not (rx * rx + ry * ry <= reach * reach) or not (b.z < cfg.player.body_height) then
		return false
	end
	local beaten = state.fixture and state.fixture.beaten
	if beaten ~= nil and state.tick < (beaten[p.id] or 0) then
		return false -- beaten: he may not challenge yet
	end

	-- the challenge: one draw
	if not (rng.float(state.rng) < M.chance(state, p, owner)) then
		local wait = num(cfg.take.beaten_ticks, 0)
		if beaten ~= nil and wait >= 1 then
			beaten[p.id] = state.tick + math.floor(wait)
		end
		local e = events.emit(state, "beaten")
		e.player = p.id
		e.carrier = owner.id
		e.x, e.y, e.z = b.x, b.y, b.z
		return false
	end

	-- the owner loses it, and may not take it straight back
	local lose = dribble.release(state, "take")
	if lose ~= nil then
		lose.taker = p.id
	end
	local back = cfg.take.retake_ticks
	if back > 0 then
		back = math.floor(back)
		if owner.touch_cooldown < back then
			owner.touch_cooldown = back
		end
	end

	-- he has it, as if he had gathered it where it is
	b.owner = p.id
	ball.played(b, p.id)
	b.at_ticks = 0
	b.at_aim = 0
	b.vx, b.vy, b.vz = 0, 0, 0
	b.spin = 0
	p.ctl_dir = p.dir
	p.ctl_ax, p.ctl_ay = nil, nil -- (ANY WAY, dribble.lua: the line he carries it along)
	if p.any then
		p.ctl_ax, p.ctl_ay = p.fx, p.fy
	end
	local settle = cfg.dribble.settle_ticks
	if not (settle >= 1) then
		settle = 1
	end
	p.ctl_ticks = math.floor(settle)
	p.ctl_roll = 0
	p.ctl_run = (p.move_dir ~= 0) and 1 or 0
	p.ctl_idle = 0
	p.turn_from, p.turn_ticks, p.turn_lead = 0, 0, 0
	local e = events.emit(state, "touch")
	e.player = p.id
	e.kind = "take"
	e.from = owner.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.speed = 0 -- the ball stops dead
	return true
end

return M
