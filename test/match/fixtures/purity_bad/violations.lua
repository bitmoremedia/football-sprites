-- test/fixtures/purity_bad/violations.lua
-- NOT part of the game. Input for test/purity_spec.lua: every line ending in
-- "-- BAD" must be reported by tools/check_sim_purity.sh and no other line may be.
local vec = require("match.sim.vec")
local cfg = require("match.config.defaults") -- BAD
local other = require("shell.something") -- BAD
local name = "match.sim.ball"
local dyn = require(name) -- BAD
local M = {}

function M.engine(self)
	local p = go.get_position() -- BAD
	msg.post(".", "hello") -- BAD
	local v = vmath.vector3(1, 2, 3) -- BAD
	local t = sys.get_sys_info() -- BAD
	local h = hash("ball") -- BAD
	timer.delay(1, false, function() end) -- BAD
	return p, v, t, h
end

function M.maths(x, y)
	local a = math.sin(x) -- BAD
	local b = math.cos(x) + math.sqrt(y) -- BAD
	local c = math.atan2(y, x) -- BAD
	local d = x ^ 2 -- BAD
	local e = math.random() -- BAD
	local f = math.pow(x, 2) -- BAD
	local g = math.exp(x) + math.log(y) -- BAD
	local m = math -- BAD
	local ok = math.sqrt(x) + math.floor(y) + math.abs(x) + math.min(x, y) + math.max(x, y)
	return a, b, c, d, e, f, g, m, ok
end

function M.clock()
	local t = os.time() -- BAD
	local c = os.clock() -- BAD
	local f = io.open("x") -- BAD
	local s = socket.gettime() -- BAD
	return t, c, f, s
end

function M.iteration(t)
	local n = 0
	for k, v in pairs(t) do -- BAD
		n = n + v
	end
	local k = next(t) -- BAD
	for _, v in next, t do -- BAD
		n = n + v
	end
	for _, v in ipairs(t) do
		n = n + v
	end
	for key in pairs(t) do -- purity:sorted
		n = n + 1
	end
	return n, k
end

function M.strings(x)
	local s = tostring(x) -- BAD
	local n = tonumber("12") -- BAD
	local f = string.format("%f", x) -- BAD
	local mt = setmetatable({}, {}) -- BAD
	return s, n, f, mt
end

--[[ a block comment may mention math.sin(1), os.time() and x ^ 2
     across lines without being reported ]]
local after_block = math.tan(1) -- BAD
local long = [[ a long string with go.get() and pairs(t) inside
  still inside os.time() ]] .. tostring(1) -- BAD

return M, vec, cfg, other, dyn, after_block, long
