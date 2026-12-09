-- A moment at each end of a match with goals of one size, for a picture of that goal with
-- its keeper and men about it (tools/goal_sizes.sh).
--
--   luajit tools/goal_moment.lua GOAL TALL     (from the repository's root)
--
-- It plays the first half of the matches the viewer opens on with human = 0, any_cpu = 1
-- and seed = 1 to SEEDS, the goals GOAL times football-game's and TALL times taller again,
-- and prints "SEED T SEED T": a match and a time in seconds of it for the far end, then
-- for the near end. Each is the tick at which the most outfield men were on their feet in
-- front of that goal (in what a picture of it shows: DEEP m out from its line, WIDE m
-- either side of its middle) with the ball in play among them, under head height, and the
-- keeper on his feet between his posts, within LINE m of his line. The viewer holds that
-- match there with seed and t.
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")

local SEEDS = 12
local DEEP, WIDE, LINE = 15, 19, 1.5 -- m of the match's
local goal, tall = tonumber(arg[1]) or match.GOAL, tonumber(arg[2]) or match.GOAL_TALL
local abs = math.abs

local best = { { n = -1, t = 0, seed = 1 }, { n = -1, t = 0, seed = 1 } } -- the far end (+x), the near end (-x)
for seed = 1, SEEDS do
	local S = match.new({ human = false, seed = seed, goal = goal, tall = tall, any_cpu = true })
	local st = S.st
	local g = st.geom
	local line = abs(g.goals[1].line_x)
	for t = 1, st.cfg.fixture.half_ticks - 60 do
		match.tick(S, nil)
		if t % 500 == 0 then
			collectgarbage() -- (the match's garbage is not collected as fast as it is made: 110 MB for every 1000 ticks)
		end
		local b = st.ball
		if t % 6 == 0 and b.z < 1.5 and abs(b.y) < WIDE and abs(b.x) < line and abs(b.x) > line - DEEP then
			local e = b.x > 0 and 1 or 2
			local n, keeper = 0, false
			for _, p in ipairs(st.players) do
				local out = line - abs(p.x)
				local here = p.x * b.x > 0 and out > 0 and out < DEEP and abs(p.y) < WIDE
				if p.role == "keeper" then
					if here and out < LINE and abs(p.y) < g.goal_half_width and p.k_state ~= "dive" and p.k_state ~= "down" and p.k_state ~= "hold" then
						keeper = true
					end
				elseif here and not p.slide and (p.floored or 0) == 0 then
					n = n + 1
				end
			end
			if keeper and n > best[e].n then
				best[e].n, best[e].t, best[e].seed = n, t, seed
			end
		end
	end
end
io.stderr:write(("goal_moment.lua: goal %s tall %s: far end %d men (match %d, tick %d), near end %d men (match %d, tick %d)\n"):format(
	goal, tall, best[1].n, best[1].seed, best[1].t, best[2].n, best[2].seed, best[2].t))
print(("%d %.4f %d %.4f"):format(best[1].seed, best[1].t / 60, best[2].seed, best[2].t / 60))
