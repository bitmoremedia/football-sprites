-- WHAT A FRAME COSTS ON THE DEVICE THAT IS SHOWING IT, counted up to be sent to whoever
-- serves the page.
--
-- The name bar's COST is read by eye, off a number that changes twice a second. This keeps
-- the same things, and how long each frame was on the screen, over a few seconds at a time:
-- main/main.script feeds it every frame of a match with COST on, and posts what it hands
-- back (tools/serve_web.py keeps each as a line of notes/perf.log).
--
-- A frame on time is one refresh of the screen (16.7 ms at 60 a second); a late one is on
-- for two or more. The times in a report are in ms:
--   gaps        how many frames were on for: up to 12 (a 120-a-second screen), 20 (on
--               time), 37 (one refresh late), 54 (two), and longer
--   gap_most    the longest
--   lua, tick, pose   a frame's own work, the match's ticks and the posing: on average
--   world       of that work, the world beyond the stadium's own (world/world.lua)
--   *_most      and the most of each
--   lua_late    the share of the late frames whose own work was over half a refresh: the
--               ones the work itself could have made late (the rest, the drawing did)
-- main.script adds the window's size (w, h), the ground, the match's tick (at) and whether
-- a replay is on; and of the world, whether it is on and drawn, the camera's zoom and span,
-- the levels held, and each level that has arrived since the last report (bytes, and the ms
-- to decode it and to make it a texture). (A browser's clock may only tell whole ms: the averages are still good.)
local M = {}

M.EVERY = 5                    -- seconds a report covers
M.GAPS = { 12, 20, 37, 54 }    -- ms: see above
M.LATE = 20                    -- ms: a frame on for longer is late
M.HEAVY = 8.3                  -- ms: half a refresh

local function fresh(p, t)
	p.from, p.n = t, 0
	p.gaps = { 0, 0, 0, 0, 0 }
	p.gap_most, p.late, p.lua_late = 0, 0, 0
	p.lua, p.lua_most, p.tick, p.tick_most, p.pose, p.pose_most, p.men = 0, 0, 0, 0, 0, 0, 0
	p.world, p.world_most = 0, 0
end

function M.new()
	return { sent = 0 }
end

--- A frame that began at `t` (seconds), of which the frame's own work took `lua`, the
-- match's ticks `tick`, the posing `pose` and the world `world` (seconds; may be left
-- out), with `men` drawn. Every EVERY seconds it returns a report, a table of plain
-- numbers; otherwise nothing.
function M.frame(p, t, lua, tick, pose, men, world)
	world = world or 0
	if not p.last or t - p.last > 1 or t < p.last then
		-- (the first frame, or the page was away: nothing is counted across that)
		fresh(p, t)
		p.last = t
		return nil
	end
	local gap = (t - p.last) * 1000
	p.last = t
	local slot = #M.GAPS + 1
	for i, most in ipairs(M.GAPS) do
		if gap <= most then
			slot = i
			break
		end
	end
	p.gaps[slot] = p.gaps[slot] + 1
	p.gap_most = math.max(p.gap_most, gap)
	-- (a frame is late because of the work before it: the one before's, which this one's gap covers)
	if gap > M.LATE then
		p.late = p.late + 1
		if (p.lua_was or 0) * 1000 > M.HEAVY then
			p.lua_late = p.lua_late + 1
		end
	end
	p.lua_was = lua
	p.n = p.n + 1
	p.lua, p.tick, p.pose, p.men = p.lua + lua, p.tick + tick, p.pose + pose, p.men + men
	p.lua_most, p.tick_most, p.pose_most = math.max(p.lua_most, lua), math.max(p.tick_most, tick), math.max(p.pose_most, pose)
	p.world, p.world_most = p.world + world, math.max(p.world_most, world)
	if t - p.from < M.EVERY then
		return nil
	end
	local function ms(s)
		return math.floor(s * 10000 + 0.5) / 10
	end
	p.sent = p.sent + 1
	local r = {
		n = p.sent, frames = p.n, fps = math.floor(p.n / (t - p.from) * 10 + 0.5) / 10,
		gaps = p.gaps, gap_most = math.floor(p.gap_most + 0.5),
		late = p.late, lua_late = p.late > 0 and math.floor(p.lua_late / p.late * 100 + 0.5) / 100 or 0,
		lua = ms(p.lua / p.n), lua_most = ms(p.lua_most),
		tick = ms(p.tick / p.n), tick_most = ms(p.tick_most),
		pose = ms(p.pose / p.n), pose_most = ms(p.pose_most),
		world = math.floor(p.world / p.n * 100000 + 0.5) / 100, world_most = ms(p.world_most),
		men = math.floor(p.men / p.n * 10 + 0.5) / 10,
	}
	fresh(p, t)
	return r
end

return M
