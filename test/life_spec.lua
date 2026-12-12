-- The moving things in the world beyond the stadium (playground/world/life.lua), over the real
-- Carrow Road's life.json, run through time:
--   - every vehicle stays within its road's width of the road's own line, on the left of the
--     way it is going, and off the stadium's cleared forecourt;
--   - fans stay on their walks, and the last of them goes within a few metres of the
--     forecourt's edge (the walk's end);
--   - each train's carriages stay on the rails, and it stops at the terminus;
--   - boats stay within the river's width of its line;
--   - the same seed and clock give the same movers, and every picture is on whole pixels of
--     its level, where its mover is;
--   - the cap on movers holds; nothing goes faster than its kind may between two frames 1/60 s
--     apart (but coming and going); and over thousands of updates no memory is used up;
--   - laid on a ground stretched along the pitch (k other than 1: life.ground_box), a picture
--     is still where its mover is, and 1/k as long on the ground along the pitch.
--   luajit test/life_spec.lua
package.path = "playground/?.lua;" .. package.path
local json = dofile("test/json.lua")
local life = require("world.life")
local sheet = require("world.life_sheet")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		if failed <= 40 then
			print("FAILED: " .. what)
		end
	end
	return ok
end

local function read(name)
	local f = assert(io.open("playground/world/places/carrow_road/" .. name, "rb"))
	local text = f:read("*a")
	f:close()
	return json.decode(text)
end
local place, lj = read("place.json"), read("life.json")

-- how far (u, v) is from a flat polyline, and on which side of it (+: left of its way)
local function from_line(pts, u, v)
	local best, side = math.huge, 0
	for j = 1, #pts - 3, 2 do
		local au, av, bu, bv = pts[j], pts[j + 1], pts[j + 2], pts[j + 3]
		local du, dv = bu - au, bv - av
		local l2 = du * du + dv * dv
		if l2 > 1e-9 then
			local t = math.max(0, math.min(1, ((u - au) * du + (v - av) * dv) / l2))
			local qu, qv = au + du * t, av + dv * t
			local d = math.sqrt((u - qu) ^ 2 + (v - qv) ^ 2)
			if d < best then
				best = d
				side = (du * (v - av) - dv * (u - au)) / math.sqrt(l2)
			end
		end
	end
	return best, side
end

local function reversed(pts)
	local out = {}
	for j = #pts - 1, 1, -2 do
		out[#out + 1], out[#out + 2] = pts[j], pts[j + 1]
	end
	return out
end

local K = life.KIND
local SEED = 7
local L = life.new(lj, place, SEED)
local W = 1e5 -- (a picture with everything in it)

check(L.n <= life.CAP, ("the movers are at most CAP: %d"):format(L.n))
local count = {}
for i = 1, L.n do
	count[L.K[i]] = (count[L.K[i]] or 0) + 1
end
for name, k in pairs(K) do
	if name == "cloud" then
		check((count[k] or 0) == 0, "no clouds (the owner, 12 Dec 2026: not needed over the pitch)")
	else
		check((count[k] or 0) > 0, "there are some of kind " .. name)
	end
end
check(#L.trains == 2, "two trains: " .. #L.trains)
check((count[K.bus] or 0) >= 3, "some buses")

local fp = place.footprint
check(L.box ~= nil, "the forecourt's box, from place.json's footprint")
local two_way, wide = 0, 0

-- through time
local seen_kind, worst_road, worst_side, worst_walk, worst_rail, worst_boat = {}, 0, 0, 0, 0, 0
local stopped = {}
local last_end = {}
local rail_pts = {}
for _, r in ipairs(lj.rail) do
	rail_pts[#rail_pts + 1] = r.pts
end
local pixel_bad = 0
for step = 0, 1200 do
	local t = step * 1.7
	life.update(L, t, -W, -W, W, W, 1, 1, 1)
	for i = 1, L.n do
		if L.ON[i] then
			local k = L.K[i]
			seen_kind[k] = true
			local u, v = L.U[i], L.V[i]
			local ln = L.LN[i] > 0 and L.lanes[L.LN[i]]
			if k == K.car or k == K.van or k == K.bus or k == K.dot or k == K.dot2 then
				local r = ln.road
				local pts = ln.back and reversed(r.pts) or r.pts
				local d, side = from_line(pts, u, v)
				worst_road = math.max(worst_road, d - r.width / 2)
				check(d <= r.width / 2 + 0.05, ("a %s within its road (%.1f m wide): %.2f m off its line at %.1f, %.1f"):format(r.class, r.width, d, u, v))
				worst_side = math.min(worst_side, side)
				check(side >= -0.05, ("a vehicle on the left of its way: %.2f m at %.1f, %.1f (%s, one way %s)"):format(side, u, v, r.class, tostring(r.oneway)))
				if not r.oneway then
					-- (half a lane to the left; but where a corner is tight its line is nearer
					-- the next segment's, and the side measured from that one is less)
					two_way, wide = two_way + 1, wide + (side >= r.width / 4 * 0.5 and 1 or 0)
				end
				check(not (u > fp.u[1] and u < fp.u[2] and v > fp.v[1] and v < fp.v[2]), ("no vehicle on the forecourt: %.1f, %.1f"):format(u, v))
			elseif k == K.fans then
				-- (the walk as life.json has it: its lane is that line)
				local f = {}
				for j = 1, ln.p.n do
					f[#f + 1], f[#f + 2] = ln.p.u[j], ln.p.v[j]
				end
				local d = from_line(f, u, v)
				worst_walk = math.max(worst_walk, d)
				check(d < 0.5, ("fans on their walk: %.2f m off"):format(d))
				local e = ln.p.n
				local de = math.sqrt((u - ln.p.u[e]) ^ 2 + (v - ln.p.v[e]) ^ 2)
				last_end[ln] = math.min(last_end[ln] or math.huge, de)
			elseif k == K.coach or k == K.cab then
				local best = math.huge
				for _, pts in ipairs(rail_pts) do
					best = math.min(best, (from_line(pts, u, v)))
				end
				worst_rail = math.max(worst_rail, best)
				check(best < 1.5, ("a carriage on the rails: %.2f m off at %.1f, %.1f"):format(best, u, v))
			elseif k == K.boat then
				local c = ln.centre
				local f = {}
				for j = 1, #c.u do
					f[#f + 1], f[#f + 2] = c.u[j], c.v[j]
				end
				local d = from_line(f, u, v)
				worst_boat = math.max(worst_boat, d)
				check(d <= ln.width / 2, ("a boat within the river: %.1f m off its line (%.0f wide)"):format(d, ln.width))
			end
			-- on whole pixels of its level, where its mover is
			if L.MD[i] ~= life.CLOUD then
				local gl = L.GL[i]
				local b = (L.FR[i] - 1) * 6
				local pc, pr = u / L.mpp[gl] + L.half, L.half - v / L.mpp[gl]
				if L.COL[i] ~= math.floor(L.COL[i]) or L.ROW[i] ~= math.floor(L.ROW[i])
					or math.abs(L.COL[i] + sheet.F[b + 5] - pc) > 0.5 + 1e-9 or math.abs(L.ROW[i] + sheet.F[b + 6] - pr) > 0.5 + 1e-9 then
					pixel_bad = pixel_bad + 1
				end
			end
		end
	end
	for j, tr in ipairs(L.trains) do
		local d, state = life.train_at(tr, t)
		if state == "waiting" then
			stopped[j] = d
		end
	end
	if step % 200 == 0 then
		collectgarbage()
	end
end
check(wide >= 0.98 * two_way, ("on roads both ways, half a lane to the left of the middle: %d of %d"):format(wide, two_way))
check(pixel_bad == 0, ("every picture on whole pixels where its mover is: %d not"):format(pixel_bad))
for name, k in pairs(K) do
	check(seen_kind[k] or name == "cloud", "some " .. name .. " seen moving")
end
for j, tr in ipairs(L.trains) do
	check(stopped[j] and math.abs(stopped[j] - life.TRAIN.stop) < 1e-9, ("train %d stops %g m from the end of its line"):format(j, life.TRAIN.stop))
	-- (the end is a terminus: no other rail goes on from it)
	local u, v = tr.p.u[1], tr.p.v[1]
	local meets = 0
	for _, pts in ipairs(rail_pts) do
		for _, e in ipairs({ { pts[1], pts[2] }, { pts[#pts - 1], pts[#pts] } }) do
			if (e[1] - u) ^ 2 + (e[2] - v) ^ 2 < 9 then
				meets = meets + 1
			end
		end
	end
	check(meets == 1, ("train %d's line ends where no other rail goes on (%d ends there)"):format(j, meets))
end
for ln, d in pairs(last_end) do
	check(d < 5, ("the fans of a walk go within 5 m of its end, the forecourt's edge: %.1f m"):format(d))
end

-- the same seed and clock: the same movers
local A, B = life.new(lj, place, SEED), life.new(lj, place, SEED)
local same = true
for _, t in ipairs({ 0, 12.5, 333.3, 4000 }) do
	life.update(A, t, -W, -W, W, W, 1, 1, 1)
	life.update(B, 999, -W, -W, W, W, 1, 1, 1) -- (B somewhere else first: where it was must not matter)
	life.update(B, t, -W, -W, W, W, 1, 1, 1)
	for i = 1, A.n do
		if A.ON[i] ~= B.ON[i] or (A.ON[i] and (A.COL[i] ~= B.COL[i] or A.ROW[i] ~= B.ROW[i] or A.FR[i] ~= B.FR[i] or A.AL[i] ~= B.AL[i] or A.TN[i] ~= B.TN[i])) then
			same = false
		end
	end
end
check(same, "the same seed and clock give the same movers")
local C = life.new(lj, place, SEED + 1)
life.update(C, 100, -W, -W, W, W, 1, 1, 1)
life.update(A, 100, -W, -W, W, W, 1, 1, 1)
local differ = false
for i = 1, math.min(A.n, C.n) do
	if A.U[i] ~= C.U[i] then
		differ = true
	end
end
check(differ, "another seed, other movers")

-- nothing faster than its kind, frame to frame
local fast = 0
local PU, PV, PON = {}, {}, {}
for step = 0, 3000 do
	local t = 50 + step / 60
	life.update(L, t, -W, -W, W, W, 1, 1, 1)
	for i = 1, L.n do
		if L.ON[i] and PON[i] then
			local d = math.sqrt((L.U[i] - PU[i]) ^ 2 + (L.V[i] - PV[i]) ^ 2)
			local top = life.TOP[L.K[i]]
			if d > top / 60 * 1.02 + 1e-6 then
				fast = fast + 1
				if fast <= 5 then
					print(("  kind %d moved %.2f m in 1/60 s (at most %.2f)"):format(L.K[i], d, top / 60))
				end
			end
		end
		PU[i], PV[i], PON[i] = L.U[i], L.V[i], L.ON[i]
	end
end
check(fast == 0, ("nothing moves faster than its kind between two frames: %d did"):format(fast))

-- a picture only of what is in it, and of levels that show
local n_all = life.update(L, 100, -W, -W, W, W, 1, 1, 1)
local n_near = life.update(L, 100, -150, -100, 150, 100, 1, 0, 0)
local n_none = life.update(L, 100, -W, -W, W, W, 0, 0, 0)
check(n_near < n_all and n_none == 0, ("fewer in a small picture (%d of %d), none with no level showing (%d)"):format(n_near, n_all, n_none))
for i = 1, L.n do
	if L.ON[i] and L.K[i] ~= K.cloud then
		check(L.GL[i] == 1, "with only L1 showing, only its movers")
	end
end

-- no memory used up, update after update (with LuaJIT's compiler off, as the engine's Lua
-- has none: its compiled traces are counted as memory, and come and go)
if jit then
	jit.off()
end
life.update(L, 0, -W, -W, W, W, 1, 1, 1)
collectgarbage()
collectgarbage()
local before = collectgarbage("count")
for step = 1, 5000 do
	life.update(L, step / 60, -W, -W, W, W, 1, 1, 1)
end
local after = collectgarbage("count")
check(after - before < 1, ("5000 updates use no memory: %.1f kB more"):format(after - before))
if jit then
	jit.on()
end

-- on a ground stretched along the pitch (k other than 1): a picture still where its mover is
-- (to_world: x = -u s, y = -v s / k), and 1/k as long along the pitch as it would be
for _, k in ipairs({ 1, 0.66 }) do
	local s = 0.5741
	local across, along = {}, {}
	for j = 1, 3 do
		across[j] = L.mpp[j] * s
		along[j] = across[j] / k
	end
	life.update(L, 200, -W, -W, W, W, 1, 1, 1)
	local bad, tall = 0, 0
	for i = 1, L.n do
		if L.ON[i] and L.MD[i] == life.SPRITE then
			local x0, y0, x1, y1 = life.ground_box(L, i, across, along)
			local x, y = -L.U[i] * s, -L.V[i] * s / k
			local m = math.max(across[L.GL[i]], along[L.GL[i]]) * 1.01
			if x < x0 - m or x > x1 + m or y < y0 - m or y > y1 + m then
				bad = bad + 1
			end
			local b = (L.FR[i] - 1) * 6
			local w, h = sheet.F[b + 3], sheet.F[b + 4]
			if math.abs((y1 - y0) / (x1 - x0) - (h / w) / k) > 1e-6 then
				tall = tall + 1
			end
		end
	end
	check(bad == 0, ("k = %.2f: every picture on the ground where its mover is (%d not)"):format(k, bad))
	check(tall == 0, ("k = %.2f: every picture 1/k as long along the pitch (%d not)"):format(k, tall))
end

print(("life: %d movers (%d on the ground); worst: a vehicle %.2f m past its road's edge, %.2f m to the right of its way; fans %.2f m off their walk; a carriage %.2f m off the rails; a boat %.1f m off the river's line"):format(
	L.n, L.ground, worst_road, -worst_side, worst_walk, worst_rail, worst_boat))
print(("life: %d checks, %d failed"):format(checks, failed))
print(failed == 0 and "life: all good" or "life: FAILED")
os.exit(failed == 0 and 0 or 1)
