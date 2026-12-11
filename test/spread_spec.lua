-- THE LOW THROUGH BALLS ARE SPREAD OVER THE TICKS (playground/match/sim/perceive.lua; the
-- owner, 11 Dec 2026: "we should avoid those spikes ... spreading it out"). The man on the
-- ball's eight low through balls were all judged on one tick, each a search of many lines:
-- the dearest tick of a match by far, and every sixth tick he had the ball. Now a search a
-- tick, the eight one after another.   luajit test/spread_spec.lua
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")

local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

-- a match the computer plays against itself, watched tick by tick
local function watch(spread, seed, ticks)
	local S = match.new({ seed = seed, human = false })
	if spread ~= nil then
		assert(S.m:set_tuning("perceive.through_spread", spread))
	end
	local got = { most = 0, carried = 0, readable = 0, rounds = 0, longest = 0, kicks = 0, bad = nil }
	local began
	for _ = 1, ticks do
		match.tick(S)
		local st = S.st
		local P, t = st.percept, st.tick
		-- the searches of this tick: the facings judged on it for a man no facing before had, with a line aimed
		local seen, n = {}, 0
		for d = 1, 8 do
			if P.wk[d] == t and P.wt[d] ~= 0 and P.wkb[d] >= 0 and not seen[P.wt[d]] then
				seen[P.wt[d]], n = true, n + 1
			end
		end
		got.most = math.max(got.most, n)
		if P.wn < 0 or P.wn > 8 or (P.wn > 0 and P.wr ~= P.lc) then
			got.bad = got.bad or ("tick " .. t .. ": a round at " .. P.wn .. " for " .. P.wr .. ", the carrier " .. P.lc)
		end
		if P.wc ~= 0 then
			-- read by a brain: his, and every facing judged, none before the round's first, none after now
			local lo, hi = math.huge, -math.huge
			for d = 1, 8 do
				lo, hi = math.min(lo, P.wk[d]), math.max(hi, P.wk[d])
			end
			if P.wc ~= P.lc or lo <= 0 or hi > t then
				got.bad = got.bad or ("tick " .. t .. ": read for " .. P.wc .. " with the carrier " .. P.lc .. ", judged " .. lo .. " to " .. hi)
			end
		end
		if P.wn > 0 and not began then
			began = t
		elseif P.wn == 0 and began then
			if P.wr == 0 and P.wc == P.lc and P.lc ~= 0 then
				got.rounds, got.longest = got.rounds + 1, math.max(got.longest, t - began + 1)
			end
			began = nil
		end
		if P.lc ~= 0 and st.fixture.restart == nil then
			got.carried = got.carried + 1
			got.readable = got.readable + (P.wc == P.lc and 1 or 0)
		end
		for _, e in ipairs(S.events) do
			if e.type == "kick" and e.tick == t then
				got.kicks = got.kicks + 1
			end
		end
	end
	got.hash, got.score = S.m:hash(), (match.label(S):gsub("%s+", " "))
	collectgarbage("collect")
	return got
end

local N = 3600
local a = watch(nil, 1, N)
check(match.new({ seed = 1, human = false }).st.cfg.perceive.through_spread == 1, "the match's own setting: a search a tick")
check(a.bad == nil, tostring(a.bad))
check(a.most == 1, "no tick has more than one search: " .. a.most)
check(a.rounds > 20, "rounds of them come to their end: " .. a.rounds)
check(a.longest <= 8, "a round is eight ticks at the most: " .. a.longest)
check(a.readable / a.carried > 0.75, ("a brain has them most of the time he has the ball: %.0f%%"):format(a.readable / a.carried * 100))
check(a.kicks > 10, "and the match is played: " .. a.kicks .. " kicks, " .. a.score)

-- the same seed, the same match
local again = watch(nil, 1, N)
check(again.hash == a.hash and again.kicks == a.kicks, "the same seed the same match")

-- with the spread off: all eight on the tick they fall due, as before
local b = watch(0, 1, N)
check(b.bad == nil, tostring(b.bad))
check(b.most >= 3, "spread 0: several searches on one tick, as before: " .. b.most)
check(b.rounds == 0, "... and no round is ever under way")
check(b.kicks > 10, "and that match is played too: " .. b.kicks .. " kicks")

-- a match taken back to a moment in the middle of a round goes on as it did
do
	local S = match.new({ seed = 2, human = false })
	local snap, at
	for _ = 1, 3000 do
		match.tick(S)
		if S.st.percept.wn > 1 and not snap then
			snap, at = S.m:snapshot(), S.st.tick
		end
		if snap and S.st.tick == at + 300 then
			break
		end
	end
	check(snap ~= nil, "a moment in the middle of a round")
	if snap then
		local want = S.m:hash()
		assert(S.m:restore(snap))
		for _ = 1, 300 do
			S.m:step(S.inputs)
		end
		check(S.m:hash() == want, "from the middle of a round, the same match again")
	end
end

print(("spread_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
