-- test/support.lua
-- Shared helpers for the sim specs (test-only code; may use anything).

local defaults = require("match.config.defaults")
local util = require("match.sim.util")
local world = require("match.sim.world")
local ball = require("match.sim.ball")

local S = {}

--- What the sim tests assume under their own overrides: the full dribbling
-- model (the shipped default is sticky = 1 for now, the owner's choice for
-- testing shots; a test of sticky mode asks for it), at the distance it was
-- built with: the ball 0.54 m ahead of him and the kick-about's man that far
-- behind the ball's spawn (the game ships 0.3 and 25.2 since plan 91, which
-- only the sticky model is sound at). What the game ships with is tested in
-- test/feet_spec.lua.
S.BASE = { dribble = { sticky = 0, carry_distance = 0.54 }, sandbox = { player_spawn_x = 24.96 } }

--- Defaults, then S.BASE, then overrides (a fresh table every call).
function S.config(overrides)
	return util.deep_merge(util.deep_merge(defaults, S.BASE), overrides)
end

--- New sandbox world from defaults + overrides.
function S.world(overrides, seed)
	return world.new(S.config(overrides), seed)
end

--- Overrides that switch off everything that bends a pure parabola.
S.VACUUM = { ball = { air_drag = 0, curl_strength = 0 } }

--- Place the ball and give it a velocity (and spin).
function S.shoot(state, x, y, z, vx, vy, vz, spin)
	ball.place(state.ball, x, y, z)
	ball.launch(state.ball, vx, vy, vz, spin or 0, 0)
end

--- Step n times with the same input frame. Returns a log holding a copy of
-- every event produced. on_tick(state, tick_index), if given, runs after each
-- step and may return true to stop early.
function S.step(state, n, inputs, on_tick)
	local log = {}
	for i = 1, n do
		world.step(state, inputs)
		for _, e in ipairs(state.events) do
			log[#log + 1] = util.deep_copy(e)
		end
		if on_tick and on_tick(state, i) then
			break
		end
	end
	return log
end

function S.count(log, ev_type)
	local n = 0
	for _, e in ipairs(log) do
		if e.type == ev_type then
			n = n + 1
		end
	end
	return n
end

function S.find(log, ev_type)
	for _, e in ipairs(log) do
		if e.type == ev_type then
			return e
		end
	end
	return nil
end

function S.all(log, ev_type)
	local out = {}
	for _, e in ipairs(log) do
		if e.type == ev_type then
			out[#out + 1] = e
		end
	end
	return out
end

--- Checks that v is plain data: only finite numbers, strings, booleans and
-- tables with number/string keys, no metatables, no table reachable twice.
-- Returns true, or false plus a description of the first problem.
function S.check_plain(v)
	local seen = {}
	local function walk(x, path)
		local tx = type(x)
		if tx == "number" then
			if x ~= x or x == math.huge or x == -math.huge then
				return false, path .. " is not finite"
			end
			return true
		elseif tx == "string" or tx == "boolean" then
			return true
		elseif tx ~= "table" then
			return false, path .. " is a " .. tx
		end
		if seen[x] then
			return false, path .. " is shared or cyclic"
		end
		seen[x] = true
		if getmetatable(x) ~= nil then
			return false, path .. " has a metatable"
		end
		for k, child in pairs(x) do
			local tk = type(k)
			if tk ~= "number" and tk ~= "string" then
				return false, path .. " has a " .. tk .. " key"
			end
			local ok, why = walk(child, path .. "." .. tostring(k))
			if not ok then
				return false, why
			end
		end
		return true
	end
	return walk(v, "state")
end

return S
