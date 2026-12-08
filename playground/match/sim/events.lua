-- match/sim/events.lua
-- Events produced by the current step. state.events is an array that is
-- emptied at the start of every world.step and filled during it, so consumers
-- (view, audio, game shell) read it right after each step.
--
-- Event = { type = "<name>", tick = <state.tick>, ...small number/string fields }
-- The full list of types and their fields is the EVENTS section of
-- match/api.lua (the public contract); each module also documents the
-- events it emits: ball.lua (bounce, post, net, wall, goal), kick.lua (kick,
-- miss), dribble.lua (touch), keeper.lua (dive, save, catch, throw),
-- sandbox.lua (reset).

local M = {}

--- Remove all events (called by world.step before anything else runs).
function M.clear(state)
	local ev = state.events
	for i = #ev, 1, -1 do
		ev[i] = nil
	end
end

--- Append an event and return it so the caller can add fields:
--   local e = events.emit(state, "bounce"); e.x = b.x
function M.emit(state, ev_type)
	local ev = state.events
	local e = { type = ev_type, tick = state.tick }
	ev[#ev + 1] = e
	return e
end

--- Number of events of a type produced by the most recent step.
function M.count(state, ev_type)
	local ev = state.events
	local n = 0
	for i = 1, #ev do
		if ev[i].type == ev_type then
			n = n + 1
		end
	end
	return n
end

--- First event of a type from the most recent step, or nil.
function M.find(state, ev_type)
	local ev = state.events
	for i = 1, #ev do
		if ev[i].type == ev_type then
			return ev[i]
		end
	end
	return nil
end

return M
