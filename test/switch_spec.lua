-- HE KEEPS HIS DEFENDER (playground/match/sim/fixture.lua SWITCHING rule 6, THE BEST PLACED
-- MAN; perceive.placed). The owner's replay note of 12 Dec 2026: "it keeps switching
-- between my two defenders making it impossible to tackle the opposing player". In that
-- replay control went to one centre-back and 46 ticks later back to the other; and as their
-- man's shot came back off the post it went to a man 20 m away for half a second, then
-- back. Three things stop it, each a config value that can be put back as it was:
--   fixture.switch_min_defend_ticks  the wait between two switches while they have the ball
--   fixture.switch_new_sure_ticks    a new state of play moves him only to a man who has
--                                    been the best placed this many ticks running
--   fixture.switch_their_first       a free ball their man gets to first is their pass to him
-- Here a scripted person chases the ball with whichever man he is given, through several
-- matches, with those values as they are and as they were. (He comes away from a keeper
-- who has it: stood on their keeper, as running at the ball leaves him, he keeps the
-- keeper from letting it go and the match stands still.)   luajit test/switch_spec.lua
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

local BACK = 60 -- ticks: given a man, and given back the one before him, within this: a flick
local TICKS = 7200

-- A match with a person who runs his man at the ball, and with it runs up the pitch and
-- plays it now and then. Counted while the other side has the ball: the automatic switches,
-- the flicks (to a man and back within BACK ticks), two switches within BACK ticks of each
-- other, and the shortest time on one man between two switches inside one state of play.
-- (The two matches of a seed part company at the first switch that differs, so the counts
-- are of different matches: several seeds, and limits with room in them.)
local function play(seed, before)
	local every = 36 + 5 * seed -- (how often he plays it: a seed by itself changes little of a match played this way)
	local S = match.new({ about = false, human = true, any = true, any_cpu = true, seed = seed })
	if before then
		assert(S.m:set_tuning("fixture.switch_min_defend_ticks", 0))
		assert(S.m:set_tuning("fixture.switch_new_sure_ticks", 0))
		assert(S.m:set_tuning("fixture.switch_their_first", 0))
	end
	local got = { switches = 0, flicks = 0, short = 0, shortest = math.huge }
	local man, prev, at, state_at, auto_before = 0, 0, 0, 0, false
	local pad = { mx = 0, my = 0, kick = false, through = false }
	for t = 1, TICKS do
		local st = S.st
		local c = st.control[1]
		local p = st.players[c.player]
		local b = st.ball
		pad.mx, pad.my, pad.kick = 0, 0, false
		if p then
			if b.owner == p.id then
				pad.mx, pad.my = (st.geom.goals[st.teams[1].attacks].side), 0
				pad.kick = (t % every) < 3
			elseif b.held_by ~= 0 then
				-- (a keeper has it: he comes away. Stood on their keeper for good, as running
				-- at the ball has him, the keeper never lets it go and the match stands still)
				pad.mx = -(st.geom.goals[st.teams[1].attacks].side)
			else
				local dx, dy = b.x - p.x, b.y - p.y
				local d = math.sqrt(dx * dx + dy * dy)
				if d > 0 then
					pad.mx, pad.my = dx / d, dy / d
				end
			end
		end
		match.tick(S, pad)
		st = S.st
		c = st.control[1]
		local theirs = st.percept.poss == 2
		if c.player ~= man then
			if man ~= 0 and c.how == 2 and theirs then -- (2: control.AUTO, the game's own choice)
				got.switches = got.switches + 1
				if c.player == prev and t - at <= BACK then
					got.flicks = got.flicks + 1
				end
				if c.sp == state_at and t - at < got.shortest then
					got.shortest = t - at
				end
				if t - at < BACK and auto_before then
					got.short = got.short + 1
				end
			end
			prev, man, at, state_at = man, c.player, t, c.sp
			auto_before = c.how == 2 and theirs
		end
		if t % 500 == 0 then
			collectgarbage()
		end
	end
	got.hash = S.m:hash()
	collectgarbage("collect")
	return got
end

local now, was = { switches = 0, flicks = 0, short = 0, shortest = math.huge }, { switches = 0, flicks = 0, short = 0, shortest = math.huge }
local first
for seed = 1, 6 do
	local a, b = play(seed), play(seed, true)
	first = first or a
	for _, k in ipairs({ "switches", "flicks", "short" }) do
		now[k], was[k] = now[k] + a[k], was[k] + b[k]
	end
	now.shortest, was.shortest = math.min(now.shortest, a.shortest), math.min(was.shortest, b.shortest)
	print(("seed %d: %d switches while they have it, %d flicks, %d short stays, shortest %s ticks on a man (as it was: %d, %d, %d, %s)"):format(seed, a.switches, a.flicks, a.short,
		tostring(a.shortest), b.switches, b.flicks, b.short, tostring(b.shortest)))
end
-- (a flick is not always wrong: their man gets it, he is given one man, and their pass to
-- another is struck at once, for which he is given the man nearest where it goes. Counted,
-- and printed above, not held to a number.)
check(now.short * 10 <= was.short * 7, ("two switches within %d ticks while they have the ball: %d, and %d as it was (seven tenths as many at most)"):format(BACK, now.short, was.short))
check(now.shortest >= 90, ("inside one state of play he is on a man %s ticks at least while they have the ball (90: fixture.switch_min_defend_ticks)"):format(tostring(now.shortest)))
check(was.shortest < 90, "and as it was, fewer (or these matches no longer show it)")
check(now.switches > 0, "the game still moves him while they have the ball")
check(play(1).hash == first.hash, "the same seed, the same match")

print(("%d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
