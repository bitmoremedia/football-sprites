-- What a frame costs, counted up (playground/play/perf.lua).   luajit test/perf_spec.lua
package.path = "playground/?.lua;" .. package.path
local perf = require("play.perf")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

-- five seconds of frames on time, their work light: one report, nothing late
local p, t, r, reports = perf.new(), 100, nil, 0
for _ = 1, 60 * 6 do
	local got = perf.frame(p, t, 0.004, 0.002, 0.001, 12)
	if got then
		r, reports = r or got, reports + 1
	end
	t = t + 1 / 60
end
check(reports == 1, "one report in six seconds, not " .. reports)
check(r and r.n == 1 and math.abs(r.fps - 60) < 0.5, "60 frames a second")
check(r and r.gaps[2] == r.frames and r.late == 0, "every frame on time")
check(r and r.lua == 4 and r.tick == 2 and r.pose == 1 and r.men == 12, "the averages, in ms")

-- every third frame's work is heavy, and the frame after it is late: all the late ones are the work's
p, t, r = perf.new(), 0, nil
local late_next = false
for i = 1, 400 do
	local heavy = i % 3 == 0
	r = r or perf.frame(p, t, heavy and 0.020 or 0.003, 0, 0, 0)
	t = t + (heavy and 1 / 30 or 1 / 60)
end
check(r and r.late > 50 and r.gaps[3] == r.late, "the late frames are one refresh late")
check(r and r.lua_late == 1, "and each of them after heavy work: " .. tostring(r and r.lua_late))
check(r and r.lua_most == 20 and r.gap_most == 33, "the most of each")

-- late frames with light work: none of them the work's
p, t, r = perf.new(), 0, nil
for _ = 1, 200 do
	r = r or perf.frame(p, t, 0.003, 0, 0, 0)
	t = t + 1 / 30
end
check(r and r.late == r.frames and r.lua_late == 0, "late with light work: the drawing's")

-- the page away for a while: nothing is counted across it
p = perf.new()
perf.frame(p, 0, 0, 0, 0, 0)
perf.frame(p, 1 / 60, 0, 0, 0, 0)
check(perf.frame(p, 30, 0, 0, 0, 0) == nil and p.n == 0 and p.gap_most == 0, "a gap of half a minute starts it again")

-- the world's own work (world/world.lua), averaged to a hundredth of a ms, and its most;
-- left out, nothing
p, t, r = perf.new(), 0, nil
for i = 1, 400 do
	r = r or perf.frame(p, t, 0.004, 0.001, 0.001, 22, i % 10 == 0 and 0.0021 or 0.0001)
	t = t + 1 / 60
end
check(r and math.abs(r.world - 0.3) < 1e-9 and r.world_most == 2.1, "the world's ms: " .. tostring(r and r.world) .. ", most " .. tostring(r and r.world_most))
p, t, r = perf.new(), 0, nil
for _ = 1, 400 do
	r = r or perf.frame(p, t, 0.004, 0.001, 0.001, 22)
	t = t + 1 / 60
end
check(r and r.world == 0 and r.world_most == 0, "no world: none of its ms")

print(("perf: %d checks, %d failed"):format(checks, failed))
print(failed == 0 and "perf: all good" or "perf: FAILED")
os.exit(failed == 0 and 0 or 1)
