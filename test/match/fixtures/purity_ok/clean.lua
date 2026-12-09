-- test/fixtures/purity_ok/clean.lua
-- NOT part of the game. Input for test/purity_spec.lua: tricky but legal sim
-- code that tools/check_sim_purity.sh must accept without any report.
-- Comments may say math.sin, os.time(), go.get, x ^ 2, pairs(t) and require("x").
local vec = require("match.sim.vec")
local trig = require "match.sim.trig"

local M = {}

local sqrt, floor, huge = math.sqrt, math.floor, math.huge

--[==[ block comment with ]] inside and math.cos(1)
still a comment: io.open("x") ]==]

M.text = "strings may contain math.sin(1), os.time(), x ^ 2 and go.get()"
M.other = 'single quotes too: pairs(t) and \'escaped\' quotes, msg.post'
M.long = [[ long strings as well: vmath.vector3() ^ ]]

function M.next_dir(dir)
	return trig.turn(dir, 1)
end

function M.work(state, list, message)
	local total = 0
	for i, v in ipairs(list) do
		total = total + v * i
	end
	for i = 1, #list do
		total = total + sqrt(math.abs(list[i]))
	end
	local label = message -- (no ".." here: the sim never builds strings)
	local timer_left = state.sandbox.reset_timer -- a field, not the engine timer
	local window_ticks = state.cfg.aftertouch.window_ticks
	-- locals may be called anything, even the name of an engine namespace or
	-- of a banned function: only GLOBAL names are checked
	local window = { ticks = 3 }
	local timer, model, buffer, sound = { left = 1 }, { n = 2 }, { size = 3 }, { on = 0 }
	total = total + window.ticks + timer.left + model.n + buffer.size + sound.on
	local link = { next = 2, pairs = 3, os = 4 } -- field names are not globals
	total = total + link.next + link.pairs + link.os
	local function hash(v)
		return v * 2
	end
	local function tostring(v)
		return v
	end
	total = total + hash(1) + tostring(1)
	local go_on, msg_count, mathx = 1, 2, { sin = 3 }
	total = total + go_on + msg_count + mathx.sin + total % 7
	local d = floor(total) % 8
	if total == huge then
		total = 0
	end
	return total - d, label, timer_left, window_ticks, vec.len(1, 2), math.min(1, 2), math.max(1, 2)
end

function M.keys(t)
	local keys = {}
	for k in pairs(t) do -- purity:sorted
		keys[#keys + 1] = k
	end
	table.sort(keys)
	return keys
end

return M
