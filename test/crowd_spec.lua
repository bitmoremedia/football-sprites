-- WHAT THE CROWD SEES (playground/play/crowd.lua; the owner, 12 Dec 2026: "when a player shoots
-- on or near goal some of the crowd at the relevant end of the pitch stand up. if it goes in,
-- that then becomes the celebrating scene ... but if they miss then those fans slowly sit down",
-- "a cheer when a goal scored and an 'oooh' when we have this near miss moment"). In matches the
-- computer plays and in CONTROL HIM at both goals: every goal is cheered; nobody is up without a
-- shot, and everybody is down again in the end; nobody jumps up or down; an "oooh" is only ever
-- for a save, the woodwork or a ball just past; and a replay has them as they were.
--   luajit test/crowd_spec.lua [-v]   (-v: every shot, and what they made of it)
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")
local replay = require("play.replay")
local crowd = require("play.crowd")

local verbose = arg and arg[1] == "-v"
local checks, failed = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		failed = failed + 1
		print("FAILED: " .. what)
	end
end

-- how they are, as one line
local function state(S)
	local c, out = S.crowd, {}
	for g = 1, 2 do
		local e = c[g]
		out[g] = e and ("%d %d %d %d %s"):format(e.from, e.team, e.till, e.sat, tostring(e.goal)) or "-"
	end
	return table.concat(out, " | ") .. " ooh " .. tostring(c.ooh) .. " cheer " .. tostring(c.cheer)
end

-- a match watched: pad(S) its pad, or nil
local function watched(name, S, ticks, pad)
	local n = { goals = 0, cheers = 0, oohs = 0, rises = 0, up = 0, jumps = 0, wrong_end = 0, again = 0, stray = 0 }
	local was, ooh, cheer = {}, nil, nil
	local last_kick = ""
	local near -- the tick of the last save, post or ball past the line
	local kept, up_to = {}, nil
	for _ = 1, ticks do
		match.tick(S, pad and pad(S) or nil)
		local t, c = S.st.tick, S.crowd
		local said = {}
		for _, e in ipairs(S.events) do
			if e.type == "goal" then
				n.goals = n.goals + 1
			end
			if e.type == "save" or e.type == "catch" or e.type == "post" then
				near = t
			end
			if e.type == "kick" then
				last_kick = ("%s%s to %s, %d"):format(tostring(e.style), e.cross and " cross" or "", tostring(e.to), t)
			end
			said[#said + 1] = e.type .. (e.style and " " .. e.style or "")
		end
		if math.abs(S.st.ball.x) > S.st.geom.half_length then
			near = t
		end
		if c.cheer ~= cheer then
			cheer, n.cheers = c.cheer, n.cheers + 1
		end
		if c.ooh ~= ooh then
			ooh, n.oohs = c.ooh, n.oohs + 1
			if not near or t - near > crowd.OOH_AFTER then
				n.stray = n.stray + 1
			end
			if verbose then
				print(("  %6d oooh"):format(t))
			end
		end
		for g = 1, 2 do
			local e, w = c[g], was[g]
			if e then
				n.up = n.up + 1
				if not w then
					n.rises = n.rises + 1
					if verbose then
						print(("  %6d up at goal %d for team %d, from %.0f m (%s; the last kick: %s)"):format(t, g, e.team, S.st.geom.half_length - S.st.geom.goals[g].side * S.st.ball.x, table.concat(said, ", "), last_kick))
					end
					if S.about and e.team ~= 3 - g or not S.about and S.st.teams[e.team].attacks ~= g then
						n.wrong_end = n.wrong_end + 1
					end
				elseif w.sat > 0 and e.sat < w.sat then
					n.again = n.again + 1
				end
				if w and (math.abs(e.sat - w.sat) > crowd.AGAIN or e.from ~= w.from) then
					n.jumps = n.jumps + 1
				end
				was[g] = { sat = e.sat, from = e.from, goal = e.goal }
			else
				if w and not w.goal and w.sat < crowd.SIT then
					n.jumps = n.jumps + 1
				end
				was[g] = nil
			end
		end
		kept[t] = state(S)
		up_to = t
		if t % 400 == 0 then
			kept[t - 4000] = nil
			collectgarbage()
		end
	end
	print(("%s: %d ticks, %d goals, %d cheers, up %d times, %d ooohs, up for %d%% of it"):format(name, ticks, n.goals, n.cheers, n.rises, n.oohs, math.floor(n.up / ticks * 100 + 0.5)))
	check(n.cheers == n.goals, ("%s: every goal has its cheer (%d, %d)"):format(name, n.goals, n.cheers))
	check(n.jumps == 0, ("%s: nobody jumps up or down (%d)"):format(name, n.jumps))
	check(n.wrong_end == 0, ("%s: the fans who get up are the shooting side's, at the goal it shoots at (%d are not)"):format(name, n.wrong_end))
	check(n.stray == 0, ("%s: an oooh is for a save, the woodwork or a ball past the line (%d are not)"):format(name, n.stray))

	-- a replay: the fans as they were, forward and back, and the match as it stood after it
	local last = state(S)
	check(replay.begin(S, 25), name .. ": a replay")
	local wrong = 0
	while replay.forward(S) do
		wrong = wrong + (state(S) == kept[S.st.tick] and 0 or 1)
	end
	for i = 1, 40 do
		replay.seek(S, up_to - i * 35)
		wrong = wrong + (state(S) == kept[S.st.tick] and 0 or 1)
	end
	replay.finish(S)
	check(wrong == 0, ("%s: a replay has them as they were (%d ticks do not)"):format(name, wrong))
	check(state(S) == last, name .. ": and they are as they were after it")
	return n
end

local all = { rises = 0, oohs = 0, goals = 0 }
local function add(n)
	for key in pairs(all) do
		all[key] = all[key] + n[key]
	end
end
for seed = 1, 3 do
	add(watched("11 v 11, seed " .. seed, match.new({ human = false, seed = seed }), 8000))
end
check(all.rises > 4 and all.oohs > 0, ("over three matches they get up and there is an oooh (%d, %d)"):format(all.rises, all.oohs))

-- CONTROL HIM: he goes to the ball, runs at the goal with it and shoots, a hold and a tap in
-- turn, some on target and some not, at each end; after a goal he goes back for the next
for _, down in ipairs({ false, true }) do
	local S = match.new({ about = true, seed = 5, down = down })
	local dir, had, shots, wait = down and -1 or 1, 0, 0, 0
	local n = watched("CONTROL HIM" .. (down and ", the near goal" or ""), S, 12000, function(s)
		local p, b = s.st.players[1], s.st.ball
		local function to(x, y, kick)
			local dx, dy = x - p.x, y - p.y
			local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
			return { mx = dx / d, my = dy / d, kick = kick == true, through = false }
		end
		if (s.st.sandbox.reset_timer or 0) > 0 then
			had = 0
			return to(0, 0)
		elseif wait > 0 then
			wait = wait - 1
			return to(p.x, p.y)
		elseif b.held_by ~= 0 then
			return to(dir * 60, 0) -- (he waits for the keeper to let it go)
		elseif b.owner ~= 1 and had == 0 then
			return to(b.x, b.y)
		end
		-- (at one of these places along the goal line, m from its middle: two of them wide)
		local gap = s.st.geom.half_length - dir * p.x
		if had == 0 and gap < 14 then
			return to(dir * 50, 0)
		elseif had == 0 and gap > 22 then
			return to(dir * 90, 0)
		end
		had = had + 1
		local long = shots % 2 == 0
		local aim = ({ 0, 8.5, -5, -9, 4, 9, -2 })[shots % 7 + 1]
		if had > (long and 60 or 5) then
			had, shots, wait = 0, shots + 1, 60
		end
		return to(dir * 89.8, aim, true)
	end)
	check(n.rises > 4 and n.oohs > 1, ("CONTROL HIM: they get up for his shots, and there are ooohs (%d, %d)"):format(n.rises, n.oohs))
end

-- how many, by how far: most of them behind the goal, fewer along the sides, none past halfway or so
check(crowd.share(20) == crowd.MOST and crowd.share(60) < crowd.MOST and crowd.share(60) > 0 and crowd.share(120) == 0, "fewer of them get up the further they are from the goal")

print(("crowd_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
