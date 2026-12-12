-- THE FANS STAND FOR A GOAL (playground/play/stadium.lua, render/stadium.vp; the owner, 12 Dec
-- 2026: "Fans should celebrate with arms up, and in a non uniform pattern (eventually all
-- stand)"). Every corner of a fan carries, in one number, where it goes when he stands, when
-- he gets up and whose he is. Here every fan of every ground is built and that number read
-- back as the shader reads it: inside its limits, the stands' own corners carrying nothing,
-- nobody reaching above what his block of fans says is its top, every moment to get up used
-- about as often as any other, and both sides' fans there.   luajit test/stadium_spec.lua
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")
local stadium = require("play.stadium")
local grounds = require("play.grounds")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

local S = match.new({ about = false, human = false, seed = 1 })
local g, k = S.st.geom, S.k
local floor = math.floor

-- a corner's number, as render/stadium.vp takes it apart
local function read(v)
	local tail = v % 32
	v = floor(v / 32)
	local qz = v % 128
	v = floor(v / 128)
	local qy = v % 64
	local qx = floor(v / 64)
	return qx, qy, qz, tail % 16, floor(tail / 16)
end

local away = 0
for _, entry in ipairs(grounds.ORDER) do
	local name = entry[1]
	for _, view in ipairs({ "game", "free" }) do
		local sinks = {}
		for i = 1, stadium.CHUNKS do
			sinks[i] = { P = {}, C = {}, Q = {} }
		end
		local st = stadium.build(g, k, { ground = name, view = view, part = "whole", frame = true, sinks = sinks })
		local what = name .. ", the " .. view .. " view"
		local n, bad, high, moved, far, up = 0, 0, 0, 0, 0, 0
		local order, whose = {}, { [0] = 0, [1] = 0 }
		local kinds, odd, right, jumpers, punchers, swayers = {}, 0, 0, 0, 0, 0
		for i = 1, stadium.CHUNKS do
			local m, c = st.crowd[i], st.chunks[i]
			local P, Q, C = sinks[i].P, sinks[i].Q, sinks[i].C
			for j = 1, m.n do
				local v = Q[j]
				local qx, qy, qz, o, w = read(v)
				if v ~= floor(v) or v >= 2 ^ 24 or qx < 1 or qx > 63 or qy < 1 or qy > 63 or qz > 127 then
					bad = bad + 1
				end
				local dx, dy = (qx - 32) / 31 * stadium.STAND_XY * k, (qy - 32) / 31 * stadium.STAND_XY * k
				local dz = qz / 127 * stadium.STAND_Z * k
				far, up = math.max(far, math.sqrt(dx * dx + dy * dy)), math.max(up, dz)
				if qx ~= 32 or qy ~= 32 or qz ~= 0 then
					moved = moved + 1
				end
				-- (stood, and at the top of his jump: render/stadium.vp JUMP, 0.16 of a match's metre)
				if c and P[j * 3] + dz + 0.16 * k > c.top + 1e-6 then
					high = high + 1
				end
				order[o], whose[w] = (order[o] or 0) + 1, whose[w] + 1
				-- (how he celebrates: the thousands of his colour slot, as render/stadium.vp takes them off)
				local kind = floor(C[j] / 1000)
				local slot = C[j] - kind * 1000
				if kind > 127 or slot < 0 or slot >= 44 + 100 * stadium.SHADE_STEPS then
					odd = odd + 1
				end
				local r = floor(kind / 2) % 32
				swayers = swayers + floor(kind / 64)
				kinds[r] = (kinds[r] or 0) + 1
				right = right + kind % 2
				jumpers = jumpers + (r < 3 and 1 or 0)
				punchers = punchers + (r % 4 == 3 and 1 or 0)
				-- (only an arm rises above his body: the shader tells his arms by it)
				if kind % 2 == 1 and dz <= 0.52 * k then
					odd = odd + 1
				end
			end
			n = n + m.n
		end
		check(n > 100000 and bad == 0, ("%s: every corner of its %d carries a whole number inside the limits (%d do not)"):format(what, n, bad))
		-- (his shins stayed where they were until each fan stood in a place of his own in his row: play/stadium.lua WHERE HE STANDS)
		check(moved > n * 0.9, ("%s: nearly every corner moves when he stands, his feet too (%d of %d move)"):format(what, moved, n))
		check(far > 0.5 * k and far <= stadium.STAND_XY * k and up > 1.7 * k and up <= stadium.STAND_Z * k,
			("%s: the furthest a corner goes is %.2f of a match's metre along and %.2f up (his body forward over his feet, his hands above his head)"):format(what, far / k, up / k))
		check(odd == 0, ("%s: every corner's colour slot is one of the slots under its kind of fan, and a right arm's corner rises with his arms (%d are not)"):format(what, odd))
		local few, many = math.huge, 0
		for r = 0, 31 do
			few, many = math.min(few, kinds[r] or 0), math.max(many, kinds[r] or 0)
		end
		check(few * 32 > n * 0.4 and many * 32 < n * 2.2, ("%s: 32 kinds of fan, none rare (%d to %d corners)"):format(what, few, many))
		check(jumpers > n * 0.04 and jumpers < n * 0.16, ("%s: about one in ten jumps (%.0f in a hundred)"):format(what, 100 * jumpers / n))
		check(punchers > n * 0.17 and punchers < n * 0.33, ("%s: about one in four punches the air (%.0f in a hundred)"):format(what, 100 * punchers / n))
		check(swayers > n * 0.38 and swayers < n * 0.6, ("%s: about half of them sway (%.0f in a hundred)"):format(what, 100 * swayers / n))
		check(right > n * 0.05 and right < n * 0.3, ("%s: a right arm's corners are told from the rest (%.0f in a hundred)"):format(what, 100 * right / n))
		check(high == 0, ("%s: no fan stood with his arms up, jumping, is above his block's top (%d corners are)"):format(what, high))
		local least, most = math.huge, 0
		for o = 0, 15 do
			least, most = math.min(least, order[o] or 0), math.max(most, order[o] or 0)
		end
		-- (a small ground has under a thousand fans: sixty or so to a moment, give or take a dozen)
		check(least * 16 > n * 0.5 and most * 16 < n * 2, ("%s: they get up at 16 moments, none with half as many of them as its share or twice (%d to %d corners)"):format(what, least, most))
		check(whose[0] > whose[1], ("%s: more of the home side's fans than the away side's (%d and %d corners)"):format(what, whose[0], whose[1]))
		away = away + whose[1]
		-- the stands themselves carry nothing: the shader leaves a 0 where it is
		local still = true
		for j = 1, st.frame.n do
			still = still and st.frame.Q[j] == 0 and st.frame.C[j] < 1000
		end
		check(st.frame.n > 0 and still, what .. ": no corner of the stands, the boards or the shell moves")
		collectgarbage()
	end
end

check(away > 0, "some ground has the away side's fans, who are told from the home side's")

-- the two parts of a fan are the whole of him, and a count writes nothing
do
	local n = { seen = 0, unseen = 0, whole = 0 }
	for part in pairs(n) do
		local st = stadium.build(g, k, { ground = grounds.ORDER[1][1], view = "game", part = part, sinks = false })
		for i = 1, stadium.CHUNKS do
			n[part] = n[part] + st.crowd[i].n
		end
	end
	check(n.seen + n.unseen == n.whole, ("what the match's camera sees of the fans and what it does not are the whole of them (%d + %d, %d)"):format(n.seen, n.unseen, n.whole))
end

print(("stadium_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
