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
-- A NOTE is a replay to be kept, or sent to somebody, and shown again somewhere else: the
-- match as it stood before the replay's first tick and the tape from there to its last,
-- as plain data (replay.note), written out as text that is a Lua table (replay.text) and
-- read back without running anything of it (replay.read). replay.open puts a match made
-- the same way (CONTROL HIM or the 11 v 11 match, with or without somebody at the pad)
-- into that replay, at the tick the note was made on.
--   replay.note(S)                 the replay being shown, as a note
--   replay.text(note)              ... as text;  replay.read(text) the note again, or nil and why
--   replay.open(S, note)           S into that replay; true and whether its match is exactly the note's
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
M.GOAL_ON = 120 -- ticks after the goal that its replay runs on, at the most: the ball coming to rest in the net and the fans getting up, not the whole of the wait that was just watched (play/match.lua GOAL_WAIT)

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
local VIEW = { "men", "ball", "net", "goals", "crossed", "crowd" }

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

--- The latest goal again, from GOAL_BEFORE seconds before it to GOAL_ON ticks after it (the
-- match as it was when this was asked for is what is put back at its end, later than that
-- or not). False if there is none on the tape.
function M.begin_goal(S)
	local T = S.tape
	local at = T and T.goal_at
	if not at or at <= T.keys[1].tick then
		return false
	end
	T.goal_shown = true
	return begin(S, at - M.GOAL_BEFORE * M.TICKS, min(S.st.tick, at + M.GOAL_ON), at)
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

--- The replay being shown, as a note: plain data, all of it the match's own and the tape's.
-- at = the tick it stands on (and the match's hash there, to know it again by).
function M.note(S)
	local T = S.tape
	local P = T and T.play
	if not P then
		return nil
	end
	local key
	for _, k in ipairs(T.keys) do
		if k.tick < P.first and (not key or k.tick > key.tick) then
			key = k
		end
	end
	key = key or T.keys[1]
	local note = {
		version = 1, about = S.about == true, human = S.human == true,
		at = S.st.tick, first = P.first, last = P.last, goal = P.goal, hash_at = S.m:hash(),
		key_tick = key.tick, snap = key.snap, mx = {}, my = {}, bits = {}, writes = {},
	}
	for t = key.tick + 1, P.last do
		local i = t - key.tick
		note.mx[i], note.my[i], note.bits[i] = T.mx[t] or 0, T.my[t] or 0, T.bits[t] or 0
	end
	for _, w in ipairs(T.writes) do
		if w.at >= key.tick and w.at < P.last then
			note.writes[#note.writes + 1] = { at = w.at, path = w.path, value = w.value }
		end
	end
	return note
end

-- a value as Lua text: numbers exactly, strings quoted, tables all the way down
local function text(v, out)
	local kind = type(v)
	if kind == "number" then
		if v ~= v then
			out[#out + 1] = "0/0"
		elseif v == math.huge then
			out[#out + 1] = "1/0"
		elseif v == -math.huge then
			out[#out + 1] = "-1/0"
		elseif v == floor(v) and v > -2e9 and v < 2e9 then -- (%d is 32 bits wide in the page's Lua: a bigger whole number goes as %.17g, which is exact to 2^53)
			out[#out + 1] = ("%d"):format(v)
		else
			out[#out + 1] = ("%.17g"):format(v)
		end
	elseif kind == "string" then
		out[#out + 1] = ("%q"):format(v)
	elseif kind == "boolean" then
		out[#out + 1] = v and "true" or "false"
	elseif kind == "table" then
		out[#out + 1] = "{"
		local n = #v
		for i = 1, n do
			text(v[i], out)
			out[#out + 1] = ","
		end
		for k, x in pairs(v) do
			if not (type(k) == "number" and k >= 1 and k <= n and k == floor(k)) then
				out[#out + 1] = "["
				text(k, out)
				out[#out + 1] = "]="
				text(x, out)
				out[#out + 1] = ","
			end
		end
		out[#out + 1] = "}"
	else
		out[#out + 1] = "nil"
	end
end

--- A note as text: a Lua table, and nothing else
function M.text(note)
	local out = {}
	text(note, out)
	return table.concat(out)
end

--- The note that text is, or nil and why. The text is read as a table and nothing of it
-- is run: it is given nothing to call, and compiled code is refused.
function M.read(s)
	if type(s) ~= "string" or s:byte(1) == 27 then
		return nil, "not a note"
	end
	local f, why = loadstring("return " .. s, "=note")
	if not f then
		return nil, why
	end
	setfenv(f, {})
	local ok, note = pcall(f)
	if not ok or type(note) ~= "table" or note.version ~= 1 or type(note.snap) ~= "table" or type(note.bits) ~= "table" then
		return nil, ok and "not a note" or tostring(note)
	end
	return note
end

--- S (a match made as the note's was: play/match.lua's new with its about and human) into
-- the note's replay, at the tick the note was made on. True, and whether the match there
-- is exactly the note's (false: this build's match is not the one the note was made by);
-- or false and why.
function M.open(S, note)
	local T = S.tape
	if not T then
		return false, "no tape"
	end
	if (S.about == true) ~= (note.about == true) or (S.human == true) ~= (note.human == true) then
		return false, "the note is of another kind of match"
	end
	local ok, why = S.m:restore(note.snap)
	if not ok then
		return false, why
	end
	S.st = S.m:state()
	S.events = {}
	S.crowd = nil -- (a note does not say how the fans were: they are sat as it begins, play/crowd.lua)
	T.mx, T.my, T.bits, T.writes, T.goal_at, T.goal_shown = {}, {}, {}, {}, note.goal, true
	for i = 1, #note.bits do
		local t = note.key_tick + i
		T.mx[t], T.my[t], T.bits[t] = note.mx[i], note.my[i], note.bits[i]
	end
	for _, w in ipairs(note.writes or {}) do
		T.writes[#T.writes + 1] = { at = w.at, path = w.path, value = w.value }
	end
	local key = whole(S)
	T.keys = { key }
	T.play = {
		first = note.first, last = note.last, goal = note.goal, live = key, near = {}, fine = {},
		near_every = max(M.NEAR, math.ceil((note.last - note.first) / M.NEAR_MOST)),
	}
	M.seek(S, note.at)
	return true, S.m:hash() == note.hash_at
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
