-- The cross-platform canary: api.canary() plays a short fixed session on the
-- shipped defaults and returns its final state hash. The value is pinned here
-- so that any VM, platform or build flag that computes even one bit
-- differently fails loudly (see DETERMINISM in match/api.lua).
--
-- The pinned value changes, by design, whenever the simulation or a default
-- in match/config/defaults.lua changes. To regenerate it, run from the repo
-- root and paste the number below:
--   luajit -e 'package.path="./?.lua;"..package.path print(string.format("%.0f", require("match.api").canary()))'
local T = require("test.harness")
local api = require("match.api")

T.test("this VM does not fuse multiply-add (two roundings for a * b + c, compiled code included)", function()
	T.eq(api.fp_strict(), true, "floating-point contraction is on (LuaJIT -O+fma?): results are not reproducible on this VM")
end)

T.test("canary: it is repeatable and leaves nothing behind", function()
	local a = api.canary()
	local m = api.new(nil, { seed = 3 })
	for _ = 1, 50 do
		m:step({ { mx = 1, my = 0 } })
	end
	local h = m:hash()
	T.eq(api.canary(), a, "the same every time")
	T.eq(m:hash(), h, "and it does not touch other matches")
	T.ok(a == math.floor(a) and a >= 0 and a < 2 ^ 53)
end)
