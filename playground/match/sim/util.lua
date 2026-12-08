-- match/sim/util.lua
-- Plain-table utilities: deep copy, deep merge and an exact structural hash.
-- These are the only places in the sim allowed to call pairs(); they always
-- go through sorted_keys() so iteration order can never leak into results.
--
-- "Plain" means: numbers, strings, booleans and nested tables with number or
-- string keys. No functions, metatables, cycles or shared sub-tables.

local M = {}

local floor = math.floor
local frexp = math.frexp
local huge = math.huge
local byte = string.byte

-- Strict total order over keys: numbers first (ascending), then strings.
local function key_less(a, b)
	local ta, tb = type(a), type(b)
	if ta == tb then
		return a < b
	end
	return ta == "number"
end

--- Array of the keys of t in a fixed, platform-independent order.
function M.sorted_keys(t)
	local keys = {}
	local n = 0
	for k in pairs(t) do -- purity:sorted
		n = n + 1
		keys[n] = k
	end
	table.sort(keys, key_less)
	return keys
end

local sorted_keys = M.sorted_keys

--- Deep copy of a plain value.
function M.deep_copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	local keys = sorted_keys(v)
	for i = 1, #keys do
		local k = keys[i]
		out[k] = M.deep_copy(v[k])
	end
	return out
end

--- Deep merge: returns a NEW table that is a deep copy of base with every
-- field of over laid on top. Where both sides hold a table the merge recurses;
-- otherwise the value from over replaces the one from base. Neither input is
-- modified and the result shares nothing with them. over may be nil.
function M.deep_merge(base, over)
	local out = M.deep_copy(base)
	if type(over) ~= "table" then
		return out
	end
	if type(out) ~= "table" then
		return M.deep_copy(over)
	end
	local keys = sorted_keys(over)
	for i = 1, #keys do
		local k = keys[i]
		local ov = over[k]
		if type(ov) == "table" and type(out[k]) == "table" then
			out[k] = M.deep_merge(out[k], ov)
		else
			out[k] = M.deep_copy(ov)
		end
	end
	return out
end

----------------------------------------------------------------------------
-- Hash
-- Two modular accumulators (each below 2^31, products below 2^53, so the
-- arithmetic is exact in doubles). Numbers are fed as sign, exponent and two
-- mantissa chunks from math.frexp, so the hash depends on the exact bits of
-- every number and never on how a float prints.
----------------------------------------------------------------------------

local HM1, HA1 = 2147483647, 1048573
local HM2, HA2 = 2147483629, 2097143
local TWO27 = 134217728
local TWO26 = 67108864
local TWO22 = 4194304

local TAG_NUMBER, TAG_STRING, TAG_TRUE, TAG_FALSE = 11, 12, 13, 14
local TAG_OPEN, TAG_CLOSE, TAG_NAN, TAG_INF, TAG_OTHER = 15, 16, 17, 18, 19

local h1, h2 = 0, 0

local function feed(v)
	h1 = (h1 * HA1 + v + 1) % HM1
	h2 = (h2 * HA2 + v + 7) % HM2
end

local function feed_number(x)
	if x ~= x then
		feed(TAG_NAN)
		return
	end
	if x == huge then
		feed(TAG_INF)
		feed(1)
		return
	end
	if x == -huge then
		feed(TAG_INF)
		feed(2)
		return
	end
	feed(TAG_NUMBER)
	if x == 0 then
		feed(0)
		return
	end
	local sign = 1
	if x < 0 then
		sign = 2
		x = -x
	end
	local m, e = frexp(x) -- x = m * 2^e, m in [0.5, 1)
	local scaled = m * TWO27 -- exact (power of two scale)
	local hi = floor(scaled) -- top 27 bits of the mantissa
	local lo = (scaled - hi) * TWO26 -- remaining 26 bits, an exact integer
	feed(sign)
	feed(e + 2048)
	feed(hi)
	feed(lo)
end

local function feed_value(v)
	local tv = type(v)
	if tv == "number" then
		feed_number(v)
	elseif tv == "string" then
		feed(TAG_STRING)
		feed(#v)
		for i = 1, #v do
			feed(byte(v, i))
		end
	elseif tv == "boolean" then
		feed(v and TAG_TRUE or TAG_FALSE)
	elseif tv == "table" then
		feed(TAG_OPEN)
		local keys = sorted_keys(v)
		for i = 1, #keys do
			local k = keys[i]
			feed_value(k)
			feed_value(v[k])
		end
		feed(TAG_CLOSE)
	else
		feed(TAG_OTHER)
	end
end

--- Deterministic hash of a plain value. Returns an integer in [0, 2^53).
-- Equal structures give equal hashes on every platform; any single differing
-- bit in any number almost certainly changes it. (+0 and -0 hash the same.)
function M.hash(v)
	h1, h2 = 0, 0
	feed_value(v)
	return h1 * TWO22 + (h2 % TWO22)
end

return M
