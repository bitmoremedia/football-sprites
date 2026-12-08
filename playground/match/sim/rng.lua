-- match/sim/rng.lua
-- Seeded pseudo-random numbers whose whole state is a plain table { s1, s2 }
-- living inside the sim state (so snapshots and rollback carry it along).
--
-- Two multiplicative congruential generators are stepped together and their
-- difference is used. Every intermediate value is an integer far below 2^53,
-- so plain double arithmetic (+ - * and %) is exact and the sequence is
-- identical on every platform. No bit library, no math.random.
--
-- Provenance: the algorithm is the combined multiplicative congruential
-- generator published in the open numerical literature (P. L'Ecuyer,
-- "Efficient and portable combined random number generators", 1988); the
-- moduli 2147483563 / 2147483399 and multipliers 40014 / 40692 are the
-- parameters given there, and 69069 is a well-known multiplier used here only
-- to spread the seed. It is mathematics, not code from any game: this
-- implementation was written from scratch for this project.

local M = {}

local floor = math.floor
local huge = math.huge

local M1, A1 = 2147483563, 40014
local M2, A2 = 2147483399, 40692
local TWO32 = 4294967296

--- Advance and return a float in [0, 1).
function M.float(r)
	local s1 = (r.s1 * A1) % M1
	local s2 = (r.s2 * A2) % M2
	r.s1, r.s2 = s1, s2
	local z = s1 - s2
	if z < 1 then
		z = z + (M1 - 1)
	end
	return (z - 1) / (M1 - 1)
end

--- Create generator state from a numeric seed (any finite number; junk -> 0).
function M.new(seed)
	if type(seed) ~= "number" or seed ~= seed or seed == huge or seed == -huge then
		seed = 0
	end
	if seed < 0 then
		seed = -seed
	end
	seed = floor(seed)
	if seed >= TWO32 then
		seed = seed - floor(seed / TWO32) * TWO32
	end
	local r = {
		s1 = seed % (M1 - 1) + 1,
		s2 = (seed * 69069 + 1234567) % (M2 - 1) + 1,
	}
	for _ = 1, 8 do
		M.float(r)
	end
	return r
end

--- Float in [lo, hi).
function M.range(r, lo, hi)
	return lo + (hi - lo) * M.float(r)
end

--- Float in [-1, 1).
function M.signed(r)
	return M.float(r) * 2 - 1
end

--- Float in (-1, 1) with a triangular distribution peaked at 0
-- (small errors common, large ones rare). Consumes two values.
function M.tri(r)
	return M.float(r) - M.float(r)
end

--- Integer in [lo, hi] inclusive (lo and hi must be integers, lo <= hi).
function M.int(r, lo, hi)
	local v = lo + floor(M.float(r) * (hi - lo + 1))
	if v > hi then
		v = hi
	end
	return v
end

--- True with probability p.
function M.chance(r, p)
	return M.float(r) < p
end

return M
