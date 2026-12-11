-- Replays (playground/play/replay.lua): a replay is the match itself again, from a moment
-- that was kept and the pads that were played since. So it must BE the match again: the same
-- state on every tick, forward, back and wherever it is sought; the live match exactly as it
-- was afterwards, going on as it would have; and a replay sent as a note (its text) opens in
-- another match as the same replay. In CONTROL HIM and in the 11 v 11 match.
--   luajit test/replay_spec.lua
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")
local replay = require("play.replay")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

-- A pad that runs him about, shoots and passes: the same for the same tick.
local function pad(S)
	local t = S.st.tick + 1
	local a = t / 60
	return { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = (t % 400) < 2 }
end

-- The match played `ticks` ticks, its MENU's switches thrown on the way (CONTROL HIM's).
local function played(about, ticks, hashes)
	local S = match.new({ about = about, human = true, seed = 3 })
	for t = 1, ticks do
		if about and t == 1500 then
			match.set_keeper(S, false)
		end
		if about and t == 1640 then
			match.set_crosses(S, true)
		end
		if about and t == 1900 then
			match.set_down(S, true)
		end
		match.tick(S, pad(S))
		if hashes then
			hashes[S.st.tick] = S.m:hash()
		end
	end
	return S
end

for _, about in ipairs({ true, false }) do
	local name = about and "CONTROL HIM" or "11 v 11"
	local hashes = {}
	local S = played(about, 2600, hashes)
	local live, goals, x1, tick = S.m:hash(), S.goals, S.men[1].x, S.st.tick

	-- the last 10 seconds again
	check(not replay.on(S), name .. ": no replay is on while it is played")
	check(replay.begin(S, 10), name .. ": there is a replay to show")
	check(replay.on(S), name .. ": and it is on")
	local at, first, last = replay.where(S)
	check(last == tick and at == first and last - first == 10 * 60, name .. ": the last 10 seconds of the match (60 ticks each), to the tick it was asked on (" .. first .. ".." .. last .. ")")
	local wrong = S.m:hash() == hashes[at] and 0 or 1
	while replay.forward(S) do
		if S.m:hash() ~= hashes[S.st.tick] then
			wrong = wrong + 1
		end
	end
	check(S.st.tick == last and wrong == 0, name .. ": forward, the match's own state on every tick (" .. wrong .. " wrong)")
	-- back a tick at a time, all the way
	local n = 0
	wrong = 0
	while replay.back(S) do
		n = n + 1
		if S.m:hash() ~= hashes[S.st.tick] then
			wrong = wrong + 1
		end
	end
	check(n == last - first and S.st.tick == first and wrong == 0, name .. ": back a tick at a time, the same (" .. wrong .. " wrong of " .. n .. ")")
	-- sought about
	wrong = 0
	for _, to in ipairs({ last - 7, first + 33, last - 200, first + 1, first, last }) do
		replay.seek(S, to)
		if S.st.tick ~= to or S.m:hash() ~= hashes[to] then
			wrong = wrong + 1
		end
	end
	check(wrong == 0, name .. ": sought to any tick of it, the same")
	-- a tick of the match while a replay is on is nothing
	match.tick(S, pad(S))
	check(S.st.tick == last and S.m:hash() == hashes[last], name .. ": the match does not go on under a replay")
	-- and back to the match as it was
	replay.finish(S)
	check(not replay.on(S) and S.m:hash() == live and S.goals == goals and S.men[1].x == x1 and S.st.tick == tick, name .. ": afterwards the live match is exactly as it was")
	-- which goes on as one never replayed does
	local S2 = played(about, 2600)
	for _ = 1, 150 do
		match.tick(S, pad(S))
		match.tick(S2, pad(S2))
	end
	check(S.m:hash() == S2.m:hash(), name .. ": and goes on as a match never replayed does")
	S2 = nil
	collectgarbage()
	collectgarbage()

	-- a note: the replay as text, opened in another match
	check(replay.begin(S, 5), name .. ": a replay for a note")
	for _ = 1, 170 do
		replay.forward(S)
	end
	local at1 = replay.where(S)
	local text = replay.text(replay.note(S))
	check(type(text) == "string" and #text > 1000, name .. ": a note is text")
	local note, why = replay.read(text)
	check(note ~= nil, name .. ": which reads back (" .. tostring(why) .. ")")
	if note then
		local S3 = match.new({ about = about, human = true, seed = 99 }) -- (another match altogether)
		local ok, same = replay.open(S3, note)
		local at3, first3, last3 = replay.where(S3)
		local _, first1, last1 = replay.where(S)
		check(ok and same, name .. ": it opens in another match, and its match is exactly the note's")
		check(at3 == at1 and first3 == first1 and last3 == last1 and S3.m:hash() == S.m:hash(), name .. ": on the tick the note was made on, the same state")
		wrong = 0
		while replay.forward(S) do
			replay.forward(S3)
			if S3.m:hash() ~= S.m:hash() then
				wrong = wrong + 1
			end
		end
		check(wrong == 0 and S3.st.tick == last1, name .. ": and the same to its end (" .. wrong .. " wrong)")
	end
	-- text that is not a note is refused, and never run
	check(replay.read("os.exit()") == nil, name .. ": text that is not a note is refused")
	check(replay.read("{version=1,snap={},bits={},x=os.time()}") == nil, name .. ": and a note that calls anything is refused")
	replay.finish(S)
	check(S.st.tick == tick + 150, name .. ": and the match is where it was left")
	S = nil
	collectgarbage()
	collectgarbage()
end

print(("replay_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
