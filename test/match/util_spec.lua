local T = require("test.harness")
local util = require("match.sim.util")

T.test("sorted_keys: numbers ascending, then strings ascending", function()
	local keys = util.sorted_keys({ b = 1, a = 2, [3] = "x", [1] = "y", [2.5] = "z", ["10"] = 0 })
	T.eq(#keys, 6)
	T.eq(keys[1], 1)
	T.eq(keys[2], 2.5)
	T.eq(keys[3], 3)
	T.eq(keys[4], "10")
	T.eq(keys[5], "a")
	T.eq(keys[6], "b")
	T.eq(#util.sorted_keys({}), 0)
end)

T.test("deep_copy is equal but fully independent", function()
	local src = { a = 1, list = { 1, 2, { deep = true } }, name = "ball" }
	local copy = util.deep_copy(src)
	T.ne(copy, src)
	T.ne(copy.list, src.list)
	T.ne(copy.list[3], src.list[3])
	T.eq(copy.a, 1)
	T.eq(copy.name, "ball")
	T.eq(#copy.list, 3)
	T.eq(copy.list[3].deep, true)
	T.eq(util.hash(copy), util.hash(src))
	copy.list[3].deep = false
	copy.list[1] = 99
	T.eq(src.list[3].deep, true)
	T.eq(src.list[1], 1)
	T.eq(util.deep_copy(5), 5)
	T.eq(util.deep_copy("s"), "s")
	T.eq(util.deep_copy(nil), nil)
end)

T.test("deep_merge overlays leaves, recurses into tables, leaves inputs alone", function()
	local base = { ball = { radius = 0.11, gravity = 9.81 }, sim = { hz = 60 }, list = { 1, 2, 3 } }
	local over = { ball = { gravity = 1.62 }, extra = { on = true }, sim = { hz = 30, seed = 4 } }
	local base_hash, over_hash = util.hash(base), util.hash(over)
	local out = util.deep_merge(base, over)
	T.eq(out.ball.radius, 0.11)
	T.eq(out.ball.gravity, 1.62)
	T.eq(out.sim.hz, 30)
	T.eq(out.sim.seed, 4)
	T.eq(out.extra.on, true)
	T.eq(#out.list, 3)
	T.eq(util.hash(base), base_hash)
	T.eq(util.hash(over), over_hash)
	T.ne(out.ball, base.ball)
	T.ne(out.extra, over.extra)
	T.ne(out.list, base.list)
	-- no override: a plain deep copy
	local same = util.deep_merge(base, nil)
	T.eq(util.hash(same), base_hash)
	T.ne(same, base)
	-- a leaf replaces a table and a table replaces a leaf
	out = util.deep_merge({ a = { 1, 2 }, b = 3 }, { a = 7, b = { c = 1 } })
	T.eq(out.a, 7)
	T.eq(out.b.c, 1)
end)

T.test("hash ignores insertion order and returns an exact integer below 2^53", function()
	local a = {}
	a.x, a.y, a.name, a.list = 1.5, -2.25, "p", { 1, 2, 3 }
	local b = {}
	b.list = { 1, 2 }
	b.name, b.y, b.x = "p", -2.25, 1.5
	b.list[3] = 3
	T.eq(util.hash(a), util.hash(b))
	local h = util.hash(a)
	T.eq(type(h), "number")
	T.eq(h, math.floor(h))
	T.ok(h >= 0 and h < 9007199254740992)
	T.eq(util.hash(a), h, "repeatable")
end)

T.test("hash is pinned (identical on every platform)", function()
	T.eq(util.hash({ a = 1, b = { 0.1, -2.5, "x", true }, c = "ball", [3] = 1e-300 }), 4537014855251861)
	T.eq(util.hash({}), 70368618348369)
end)

T.test("hash changes with any single difference", function()
	local function make()
		return { tick = 10, ball = { x = 0.1, y = 2, vx = -3.5 }, on = true, name = "a", list = { 1, 2 } }
	end
	local base = util.hash(make())
	local variants = {
		function(t)
			t.tick = 11
		end,
		function(t)
			t.ball.x = 0.1 + 2.7755575615628914e-17 -- one unit in the last place
		end,
		function(t)
			t.ball.x = -0.1
		end,
		function(t)
			t.ball.y = 2.0000000000000004
		end,
		function(t)
			t.on = false
		end,
		function(t)
			t.name = "b"
		end,
		function(t)
			t.name = "aa"
		end,
		function(t)
			t.list[3] = 0
		end,
		function(t)
			t.list[1], t.list[2] = 2, 1
		end,
		function(t)
			t.ball.vz = 0
		end,
		function(t)
			t.ball.vx, t.ball.y = 2, -3.5
		end,
		function(t)
			t.tick = "10"
		end,
		function(t)
			t.ball.x = 0.2
			t.ball.y = 1.9
		end,
	}
	local seen = { [base] = true }
	for i, change in ipairs(variants) do
		local t = make()
		change(t)
		local h = util.hash(t)
		T.ok(not seen[h], "variant " .. i .. " collides")
		seen[h] = true
	end
	-- structure matters, not just the flattened values
	T.ne(util.hash({ a = { b = 1 } }), util.hash({ a = {}, b = 1 }))
	T.ne(util.hash({ { 1 }, 2 }), util.hash({ { 1, 2 } }))
	T.ne(util.hash({ 0 }), util.hash({ false }))
	T.ne(util.hash({ 1 }), util.hash({ "1" }))
end)

T.test("hash distinguishes powers of two, tiny and huge numbers, and survives junk", function()
	local seen = {}
	local values = { 0, 1, 2, 4, 0.5, 0.25, 3, 1e-300, 1e300, 5e-324, 2 ^ 52, 2 ^ 52 + 1, 2 ^ 53, -1, -2, 1 / 3, 2 / 3, math.huge, -math.huge }
	for _, v in ipairs(values) do
		local h = util.hash({ v })
		T.ok(not seen[h], "collision for " .. tostring(v))
		seen[h] = true
	end
	T.eq(util.hash({ 0 }), util.hash({ -0 }))
	local nan_hash = util.hash({ 0 / 0 })
	T.eq(nan_hash, util.hash({ 0 / 0 }))
	T.ok(not seen[nan_hash])
	T.eq(type(util.hash({ f = print })), "number") -- not plain, but must not crash
end)
