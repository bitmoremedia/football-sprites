local T = require("test.harness")
local rng = require("match.sim.rng")

T.test("same seed gives the same sequence, different seeds differ", function()
	local a, b, c = rng.new(12345), rng.new(12345), rng.new(12346)
	local differs = false
	for _ = 1, 2000 do
		local va, vb, vc = rng.float(a), rng.float(b), rng.float(c)
		T.eq(va, vb)
		if va ~= vc then
			differs = true
		end
	end
	T.ok(differs)
	T.eq(a.s1, b.s1)
	T.eq(a.s2, b.s2)
end)

T.test("the sequence is pinned (identical on every platform)", function()
	local r = rng.new(1)
	T.eq(r.s1, 1414574868)
	T.eq(r.s2, 1097540762)
	T.eq(rng.float(r), 0.77209439519798284)
	T.eq(r.s1, 1574498161)
	T.eq(r.s2, 2063921700)
	T.eq(rng.float(r), 0.96418050067477068)
	T.eq(rng.float(r), 0.63744937294192894)
	r = rng.new(20261121)
	T.eq(rng.float(r), 0.11947755668082734)
	T.eq(rng.float(r), 0.23935843100064669)
end)

T.test("state is two plain integers and can be copied to resume", function()
	local r = rng.new(77)
	for _ = 1, 100 do
		rng.float(r)
	end
	local n = 0
	for k, v in pairs(r) do
		n = n + 1
		T.ok(k == "s1" or k == "s2")
		T.eq(type(v), "number")
		T.eq(v, math.floor(v))
		T.ok(v >= 1 and v < 2147483648)
	end
	T.eq(n, 2)
	T.eq(getmetatable(r), nil)
	local copy = { s1 = r.s1, s2 = r.s2 }
	for _ = 1, 500 do
		T.eq(rng.float(copy), rng.float(r))
	end
end)

T.test("floats are in [0, 1) and roughly uniform", function()
	local r = rng.new(2026)
	local n, sum, buckets = 200000, 0, {}
	for i = 1, 20 do
		buckets[i] = 0
	end
	for _ = 1, n do
		local v = rng.float(r)
		T.ok(v >= 0 and v < 1)
		sum = sum + v
		local bi = math.floor(v * 20) + 1
		buckets[bi] = buckets[bi] + 1
	end
	T.near(sum / n, 0.5, 0.005)
	for i = 1, 20 do
		T.near(buckets[i], n / 20, n / 20 * 0.05, "bucket " .. i)
	end
end)

T.test("consecutive values are not obviously correlated", function()
	local r = rng.new(9)
	local n, sum = 100000, 0
	local prev = rng.float(r)
	for _ = 1, n do
		local v = rng.float(r)
		sum = sum + (prev - 0.5) * (v - 0.5)
		prev = v
	end
	T.near(sum / n, 0, 0.002) -- covariance of independent uniforms is 0 (variance 1/12)
end)

T.test("range, signed, tri, int and chance stay inside their bounds", function()
	local r = rng.new(5)
	local seen = {}
	local tri_sum, heads = 0, 0
	for _ = 1, 20000 do
		local v = rng.range(r, -3, 7)
		T.ok(v >= -3 and v < 7)
		v = rng.signed(r)
		T.ok(v >= -1 and v < 1)
		v = rng.tri(r)
		T.ok(v > -1 and v < 1)
		tri_sum = tri_sum + v
		local i = rng.int(r, 2, 6)
		T.eq(i, math.floor(i))
		T.ok(i >= 2 and i <= 6)
		seen[i] = (seen[i] or 0) + 1
		if rng.chance(r, 0.25) then
			heads = heads + 1
		end
	end
	for i = 2, 6 do
		T.near(seen[i], 4000, 400, "int " .. i)
	end
	T.near(tri_sum / 20000, 0, 0.02)
	T.near(heads / 20000, 0.25, 0.02)
	T.eq(rng.int(r, 4, 4), 4)
end)

T.test("junk and extreme seeds are accepted and deterministic", function()
	local seeds = { 0, -5, 0.75, 1e300, -1e300, 4294967296 * 12345 + 99, 0 / 0, math.huge, "abc", false }
	for i = 1, #seeds do
		local seed = seeds[i]
		local a, b = rng.new(seed), rng.new(seed)
		T.ok(a.s1 >= 1 and a.s1 < 2147483563)
		T.ok(a.s2 >= 1 and a.s2 < 2147483399)
		for _ = 1, 50 do
			local v = rng.float(a)
			T.ok(v >= 0 and v < 1)
			T.eq(v, rng.float(b))
		end
	end
	local a, b = rng.new(nil), rng.new(0)
	T.eq(rng.float(a), rng.float(b))
	a, b = rng.new(-5), rng.new(5)
	T.eq(rng.float(a), rng.float(b))
end)
