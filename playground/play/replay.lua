-- REPLAYS of a match (play/match.lua's S): the last while of it, played again.
--
-- Nothing is filmed. The match is the same sum every time (match/api.lua: from the same
-- state and the same pads it takes the same step), so what is kept is A TAPE: the pad of
-- every tick, whatever was written to the match's settings and when, and once a second
-- the whole of the match as it stood (its own snapshot, and what play/match.lua keeps of
-- its own to draw it by: where each man was a tick ago, how his body stood, the ball's
-- turn, the net). A replay puts the MATCH ITSELF back to one of those and plays the tape
-- into it, a tick at a time, through the very step a live tick takes: so everything that
-- draws a match draws a replay, from any camera, and a tick of it can be stood on, gone
-- back from or run slowly. The match as it was when the replay began is kept and put
-- back when it ends.
--
--   replay.new(S)                  a match's tape, empty (play/match.lua's new)
--   replay.record(S, f)            before a live tick: its pad f goes on the tape
--   replay.wrote(S, path, value)   a setting of the match's was written now
--   replay.goal(S)                 a goal was scored on the latest tick
--   replay.begin(S, seconds)       the last so many seconds again; false if there is no tape
--   replay.begin_goal(S)           the latest goal again (from GOAL_BEFORE s before it)
--   replay.due(S)                  is the latest goal ready to be shown? (GOAL_AFTER on from it)
--   replay.on(S)                   is a replay being shown?
--   replay.forward(S)              on a tick; false at its end
--   replay.back(S)                 back a tick; false at its start
--   replay.seek(S, tick)           to that tick of it
--   replay.where(S)                the tick it is at, its first, its last, the goal's (or nil)
--   replay.finish(S)               back to the match as it was
--
-- Plain Lua: it runs in the engine and in a test alike.

local M = {}

-- (Seconds here are the MATCH's, 60 ticks of it each: it is played faster than that,
-- play/match.lua SPEED, so whoever asks for the viewer's seconds asks for more of these.)
M.TICKS = 60 -- the match's ticks to one of its seconds (play/match.lua's)
M.KEEP = 42 -- s of tape kept
M.KEY = 60 -- ticks between the moments of the match kept whole while it is played
M.NEAR = 10 -- ... and between those kept as a replay is shown, so that a tick back is near one
M.NEAR_MOST = 64 -- (at most so many of those: a long replay keeps them further apart)
M.FINE = 8 -- going back, every one of the last so many ticks before where it goes to is kept too: the next ticks back are had at once
M.GOAL_BEFORE = 7 -- s before a goal its replay begins
M.GOAL_AFTER = 6 -- ticks before the match would set the ball down again that a goal's replay is due

local floor, max, min = math.floor, math.max, math.min

-- a copy of a plain table, all the way down (a table met twice is copied once)
local function copy(v, seen)
	if type(v) ~= "table" then
		return v
	end
	seen = seen or {}
	if seen[v] then
		return seen[v]
	end
	local out = {}
	seen[v] = out
	for k, x in pairs(v) do
		out[k] = copy(x, seen)
	end
	return out
end

-- what play/match.lua keeps of its own to draw the match by
local VIEW = { "men", "ball", "net", "goals", "crossed" }

-- the whole of the match as it stands
local function whole(S)
	local view = {}
	local seen = {}
	for _, name in ipairs(VIEW) do
		view[name] = copy(S[name], seen)
	end
	return { tick = S.st.tick, snap = S.m:snapshot(), view = view }
end

-- ... and put back as it stood then (the moment kept is left as it was, to be used again)
local function put(S, key)
	assert(S.m:restore(key.snap))
	S.st = S.m:state()
	local seen = {}
	for _, name in ipairs(VIEW) do
		S[name] = copy(key.view[name], seen)
	end
	S.events = {}
end

--- A match's tape, empty. step = play/match.lua's own step of the match with S.frame
function M.new(S, step)
	S.tape = { mx = {}, my = {}, bits = {}, writes = {}, keys = {}, step = step, goal_at = nil, play = nil }
end

--- Before a live tick: its pad f ({ mx, my, kick, through, reset, ends }) goes on the tape
function M.record(S, f)
	local T = S.tape
	if not T or T.play then
		return
	end
	local t = S.st.tick
	local keys = T.keys
	if #keys == 0 or t - keys[#keys].tick >= M.KEY then
		keys[#keys + 1] = whole(S)
	end
	T.mx[t + 1], T.my[t + 1] = f.mx, f.my
	T.bits[t + 1] = (f.kick and 1 or 0) + (f.through and 2 or 0) + (f.reset and 4 or 0) + (f.ends and 8 or 0)
	-- (what is older than KEEP goes, a kept moment and the ticks up to the next at a time)
	local from = t - M.KEEP * M.TICKS
	while #keys > 1 and keys[2].tick <= from do
		local old = table.remove(keys, 1)
		for i = old.tick + 1, keys[1].tick do
			T.mx[i], T.my[i], T.bits[i] = nil, nil, nil
		end
		local w = T.writes
		while w[1] and w[1].at < keys[1].tick do
			table.remove(w, 1)
		end
	end
end

--- A setting of the match's (m:set_tuning's path and value) was written now, between ticks
function M.wrote(S, path, value)
	local T = S.tape
	if T and not T.play then
		T.writes[#T.writes + 1] = { at = S.st.tick, path = path, value = value }
	end
end

--- A goal was scored on the latest tick
function M.goal(S)
	local T = S.tape
	if T and not T.play then
		T.goal_at, T.goal_shown = S.st.tick, false
	end
end

--- Is a replay being shown?
function M.on(S)
	return S.tape ~= nil and S.tape.play ~= nil
end

-- one tick of the tape into the match
local function step(S)
	local T = S.tape
	local t = S.st.tick
	for _, w in ipairs(T.writes) do
		if w.at == t then
			assert(S.m:set_tuning(w.path, w.value))
		end
	end
	local f, bits = S.frame, T.bits[t + 1] or 0
	f.mx, f.my = T.mx[t + 1] or 0, T.my[t + 1] or 0
	f.kick, f.through = bits % 2 >= 1, bits % 4 >= 2
	f.reset, f.ends = bits % 8 >= 4, bits % 16 >= 8
	T.step(S)
	-- (a moment kept near every tick of the replay, so that a tick back is a short way)
	local P = T.play
	t = S.st.tick
	if t % P.near_every == 0 and not P.near[t] then
		P.near[t] = whole(S)
	end
end

--- To that tick of the replay (held to its first and last)
function M.seek(S, tick)
	local T = S.tape
	local P = T and T.play
	if not P then
		return
	end
	tick = max(P.first, min(P.last, floor(tick)))
	local at = S.st.tick
	if tick < at or tick - at > M.NEAR then
		-- the latest moment kept at or before it (or go on from here, if here is later)
		local best
		for _, key in ipairs(T.keys) do
			if key.tick <= tick and (not best or key.tick > best.tick) then
				best = key
			end
		end
		local n = floor(tick / P.near_every) * P.near_every
		while n > (best and best.tick or -1) do
			if P.near[n] then
				best = P.near[n]
				break
			end
			n = n - P.near_every
		end
		-- (going back: one of the ticks kept the last time it went back, if it is nearer)
		local back = tick < at
		if back then
			for n = tick, tick - M.FINE, -1 do
				local key = P.fine[n]
				if key then
					if not best or key.tick > best.tick then
						best = key
					end
					break
				end
			end
		end
		if best and (back or best.tick > at) then
			put(S, best)
		end
		if back and tick - S.st.tick > 1 then
			-- (a way to go: the ticks just before it are kept as it goes, for the next ticks back)
			P.fine = {}
			while S.st.tick < tick do
				if S.st.tick >= tick - M.FINE then
					P.fine[S.st.tick] = whole(S)
				end
				step(S)
			end
		end
	end
	while S.st.tick < tick do
		step(S)
	end
end

-- the ticks from `first` to `last` again; goal = the tick of the goal it shows, or nil
local function begin(S, first, last, goal)
	local T = S.tape
	if not T or T.play or #T.keys == 0 then
		return false
	end
	local now = S.st.tick
	last = min(last, now)
	first = max(first, T.keys[1].tick + 1)
	if last - first < 2 then
		return false
	end
	T.play = {
		first = first, last = last, goal = goal, live = whole(S), near = {}, fine = {},
		near_every = max(M.NEAR, math.ceil((last - first) / M.NEAR_MOST)),
	}
	M.seek(S, first)
	return true
end

--- The last so many seconds again. False if there is no tape to show.
function M.begin(S, seconds)
	return begin(S, S.st.tick - floor(seconds * M.TICKS), S.st.tick)
end

--- The latest goal again, from GOAL_BEFORE seconds before it. False if there is none on the tape.
function M.begin_goal(S)
	local T = S.tape
	local at = T and T.goal_at
	if not at or at <= T.keys[1].tick then
		return false
	end
	T.goal_shown = true
	return begin(S, at - M.GOAL_BEFORE * M.TICKS, S.st.tick, at)
end

--- Is the latest goal ready to be shown, and not shown yet? wait = the ticks from a goal
-- to the match setting the ball down again (its goal_reset_ticks): GOAL_AFTER before that
function M.due(S, wait)
	local T = S.tape
	return T ~= nil and not T.play and T.goal_at ~= nil and T.goal_shown == false and S.st.tick >= T.goal_at + wait - M.GOAL_AFTER
end

--- On a tick. False at its end.
function M.forward(S)
	local P = S.tape and S.tape.play
	if not P or S.st.tick >= P.last then
		return false
	end
	step(S)
	return true
end

--- Back a tick. False at its start.
function M.back(S)
	local P = S.tape and S.tape.play
	if not P or S.st.tick <= P.first then
		return false
	end
	M.seek(S, S.st.tick - 1)
	return true
end

--- The tick it is at, its first, its last, and the tick of the goal it shows (or nil)
function M.where(S)
	local P = S.tape and S.tape.play
	if not P then
		return nil
	end
	return S.st.tick, P.first, P.last, P.goal
end

--- Back to the match as it was when the replay began
function M.finish(S)
	local T = S.tape
	local P = T and T.play
	if not P then
		return
	end
	put(S, P.live)
	T.play = nil
end

return M
