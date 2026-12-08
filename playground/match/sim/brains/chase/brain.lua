-- match/sim/brains/chase/brain.lua
-- The smoke brain: deliberately dumb. It exists only to exercise the team
-- mode, body contact and fairness, never to look like football.
--
--   * Ball in a keeper's hands: every player jogs back to his home (so the
--     keeper has a clear throw).
--   * The man on the ball turns to the goal his team attacks (the 8-way
--     direction nearest its middle). Facing it, he kicks: a hold (the power
--     kick) when he is within chase.shoot_range of the middle of that goal,
--     else a tap (a pass that way).
--   * Everybody else runs straight at the ball.
--
-- Memory (state.minds[team], plain data): press[i] = ticks the kick button
-- has been held for player i of the team (0 = up), len[i] = how many ticks
-- that press is to last. Probe: one { team, i, act } record per player per
-- tick, act = "home" | "aim" | "tap" | "shoot" | "chase".

local trig = require("match.sim.trig")
local vec = require("match.sim.vec")

local M = {}

M.VERSION = 1

local snap8 = trig.snap8
local dir_vec = trig.dir_vec

--- Builds its memory: no button held for anybody.
function M.setup(state, team)
	local squad = state.fixture.squads[team]
	local press, len = {}, {}
	for i = 1, #squad do
		press[i] = 0
		len[i] = 0
	end
	state.minds[team] = { press = press, len = len }
end

--- One frame per player of `team` into out[i].
function M.pads(state, team, out, probe)
	local mind = state.minds[team]
	local fx = state.fixture
	local squad = fx.squads[team]
	local players = state.players
	local b = state.ball
	local g = state.geom.goals[state.teams[team].attacks]
	local range = state.cfg.chase.shoot_range
	local hold = vec.whole(state.cfg.kick.hold_ticks, 2)
	local press, len = mind.press, mind.len
	for i = 1, #squad do
		local idx = squad[i]
		local p = players[idx]
		local f = out[i]
		local dir = 0
		local kick = false
		local act
		if b.held_by ~= 0 then
			act = "home"
			local dx, dy = fx.home_x[idx] - p.x, fx.home_y[idx] - p.y
			if dx * dx + dy * dy > 1 then
				dir = snap8(dx, dy, 0)
			end
		elseif b.owner == p.id then
			local gx = g.line_x
			local want = snap8(gx - p.x, -p.y, 0)
			dir = want
			act = "aim"
			if press[i] > 0 then
				kick = press[i] < len[i]
			elseif want ~= 0 and p.dir == want and p.kick_cooldown == 0 then
				local dx = gx - p.x
				if dx * dx + p.y * p.y <= range * range then
					len[i] = hold
					act = "shoot"
				else
					len[i] = 1
					act = "tap"
				end
				kick = true
			end
		else
			act = "chase"
			dir = snap8(b.x - p.x, b.y - p.y, 0)
			if press[i] > 0 then
				kick = press[i] < len[i] -- let a press he started run its course
			end
		end
		if kick then
			press[i] = press[i] + 1
		else
			press[i] = 0
		end
		f.mx, f.my = dir_vec(dir)
		f.kick = kick
		if probe ~= nil then
			probe[#probe + 1] = { team = team, i = i, act = act }
		end
	end
end

return M
