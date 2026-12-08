-- match/sim/brains/b/brain.lua
-- Brain "b" (plan 74): brain a with one thing different, where a man stands
-- when he holds his place. In b the formation's anchors rule and the side
-- keeps its balance: a man's place is his spot (the three-phase blend of his
-- anchors, slid across to the ball and leaned a little, as a does it) plus a
-- shift toward the holes his team-mates leave, cut from the patches of the
-- pitch round them (place.lua, match/sim/cells.lua). Brain a's level back
-- line, compact, line_screen and the men who stay up are not drawn over it.
-- Everything else (on the ball, press, mark, support, runs, restarts, room
-- for our man on the ball, the pitch edge and onside, the kick-off hold) is
-- brain a's own code, shared and not copied, so a v b compares exactly one
-- idea and b gets every later fix to a. A side whose formation has no three
-- phases plays brain a's place.
--
-- Knobs: brain_b (match/config/fixture_defaults.lua): balance, block_room,
-- shift_max, cut_ticks. Everything else is read from brain_a.
--
-- Memory (state.minds[team]): brain a's (brains/a/brain.lua), plus
--   vx[i], vy[i]   his balance shift (attack-relative m: + up the pitch the
--                  way his team attacks, + to its left), by squad index
-- VERSION = 1000 + a's, so it changes whenever a's memory does.
--
-- Probe: brain a's records (brains/a/brain.lua M.pads; tools/session_replay
-- reads them as a's), each with, while b's place is in use: b_sx, b_sy his
-- spot, b_x, b_y his place (spot + shift, kept on the pitch; before any
-- room is made for our man on the ball), b_vx, b_vy his shift, all world m.

local a = require("match.sim.brains.a.brain")
local place = require("match.sim.brains.b.place")

local M = {}

M.VERSION = 1000 + a.VERSION

-- brain a's own pads and setup, taken as this file loads: a tool that wraps
-- every registered brain's pads (tools/brain_bench.lua) then times b once,
-- and b's place is never dropped by a wrapper that knows only four
-- arguments
local a_pads, a_setup = a.pads, a.setup

--- Builds its memory: brain a's, and no shift for anybody.
function M.setup(state, team)
	a_setup(state, team)
	local n = #state.fixture.squads[team]
	local vx, vy = {}, {}
	for i = 1, n do
		vx[i], vy[i] = 0, 0
	end
	local mind = state.minds[team]
	mind.vx, mind.vy = vx, vy
end

--- One frame per player of `team` into out[i]: brain a's, with b's place.
function M.pads(state, team, out, probe)
	local n0 = (probe ~= nil) and #probe or 0
	a_pads(state, team, out, probe, place)
	if probe ~= nil then
		place.note(state, team, probe, n0)
	end
end

return M
