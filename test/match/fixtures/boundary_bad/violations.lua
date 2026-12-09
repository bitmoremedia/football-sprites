-- test/fixtures/boundary_bad/violations.lua
-- NOT part of the game. Input for test/purity_spec.lua: what the looser
-- boundary pass of tools/check_sim_purity.sh (match/api.lua, match/config)
-- must still refuse. Every line ending in "-- BAD" must be reported and no
-- other line may be.
local defaults = require("match.config.defaults")
local world = require("match.sim.world")
local shell = require("shell.settings") -- BAD
local view = require("match.view.camera") -- BAD
local name = "match.sim.ball"
local dyn = require(name) -- BAD
local M = {}

function M.fine(t)
	-- plain Lua is fine here: strings, pairs, metatables
	local out = setmetatable({}, { __index = t })
	for k, v in pairs(t) do
		out[k] = tostring(v) .. "!"
	end
	return out, math.floor(1.5), table.concat({}, ","), string.format("%d", 1)
end

function M.engine()
	local p = go.get_position() -- BAD
	msg.post(".", "start") -- BAD
	local now = os.time() -- BAD
	local sys_info = sys.get_sys_info() -- BAD
	print(now) -- BAD
	leaked = 1 -- BAD
	return p, sys_info
end

return M, defaults, world, shell, view, dyn
