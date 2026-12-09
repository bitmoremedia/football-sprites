-- test/fixtures/purity_bad/bypasses.lua
-- NOT part of the game. Input for test/purity_spec.lua: ways round a purely
-- textual check (accidental globals, _G, aliases, split statements, number <->
-- string conversion). Every line ending in "-- BAD" must be reported by
-- tools/check_sim_purity.sh and no other line may be.
local M = {}

function M.globals(err)
	touch_memory = (touch_memory or 0) * 0.5 + err -- BAD
	return 0
end

function M.through_g()
	local a = _G.math.sin(1) -- BAD
	local b = _G.os.time() -- BAD
	local c = _G["os"].clock() -- BAD
	local d = rawget(_G, "os").time() -- BAD
	local e = _G.require("socket") -- BAD
	return a, b, c, d, e
end

function M.aliases(t)
	local o = os -- BAD
	local g = go -- BAD
	local iter = pairs -- BAD
	local sm = setmetatable -- BAD
	local ts = tostring -- BAD
	local s = string -- BAD
	local tb = table -- BAD
	local n = 0
	for _, v in iter(t) do
		n = n + v
	end
	return o.time(), g.get_position(), sm({}, {}), ts(1), s.format("%d", 1), tb.concat({}), n
end

function M.split()
	-- (the bytecode check reports a split statement on the line that completes it)
	local t = os
		.time() -- BAD
	return t
end

function M.library(t, f)
	table.foreach(t, f) -- BAD
	local u = unpack(t) -- BAD
	print(u) -- BAD
	local code = loadstring("return os.time()") -- BAD
	local co = coroutine.create(f) -- BAD
	return code, co
end

function M.conversions(x)
	local a = 1.5 .. "" -- BAD
	local b = "10" + 1 -- BAD
	local c = string.rep("1", 2) + 0 -- BAD
	local d = x .. x -- BAD
	local e = 2 * "3" -- BAD
	local f = ("%d"):format(x) -- BAD
	return a, b, c, d, e, f
end

return M
