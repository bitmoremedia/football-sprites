-- HIS AIM (playground/match/sim/funnel.lua; the owner, 11 Dec 2026: passing "seems to disagree
-- with my direction at the moment (prioritise the player in that direction, even if no pass is
-- 'on' attempt it anyway - within a tolerance level, if multiple players are within a view
-- funnel then pick the best option)"; "maybe this view funnel is the thing that gets wider with
-- a better passing stat?"). In the 11 v 11 match, for the man a person has: a team-mate in his
-- funnel is who a tap is for, the best of several; nobody in it, the ball goes where he points.
-- And his through ball (match/sim/through.lua, HIS AIM: AHEAD OF HIM; the owner, 11 Dec 2026, of
-- a replay note: "Why did this not pass to the player in the blue circle? The throughball at the
-- end of the move"): for a man with room ahead of him it is played ahead of him, never cut back.
--   luajit test/aim_spec.lua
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

-- A match with your man stood at the middle facing +x, the ball at his feet, and everybody
-- else out of the way: his side behind him out of reach, theirs further still.
local function stage(ratings)
	local S = match.new({ about = false, human = true, any = true, seed = 1, ratings = ratings })
	for _ = 1, 3 do
		match.tick(S, nil)
	end
	local st = S.st
	local id = match.driven(S)
	local me = st.players[id]
	local mates, them = {}, {}
	for _, p in ipairs(st.players) do
		if p.id ~= id and p.role == "outfield" then
			p.vx, p.vy, p.speed = 0, 0, 0
			if p.team == me.team then
				mates[#mates + 1] = p
				p.x, p.y = -60 - #mates, 30
			else
				them[#them + 1] = p
				p.x, p.y = -60 - #them, -30
			end
		end
	end
	me.x, me.y, me.fx, me.fy = 0, 0, 1, 0
	return S, st, id, me, mates, them
end
-- p stood d metres from your man, a degrees to the left of the way he faces
local function put(p, d, a)
	p.x, p.y = d * math.cos(math.rad(a)), d * math.sin(math.rad(a))
end
local function who(S, id)
	return (select(7, S.m:pass_look(id)))
end

do
	local S, st, id, me, mates, them = stage()
	local pc = st.cfg.pass
	check(pc.aim == 2 and pc.aim_lo == 18 and pc.aim_hi == 45 and pc.aim_range == 40 and pc.aim_far == 0.25 and pc.aim_block == 12 and pc.aim_lane == 1.2,
		"the numbers: a funnel of 18 degrees either side for a passing of 1 to 45 for a 10, 40 m long")
	local _, _, fx, fy, half, range = S.m:pass_look(id)
	check(fx == 1 and fy == 0 and math.abs(half - 30) < 1e-9 and range == 40, "your man, a 5: 30 degrees either side of the way he faces (" .. tostring(half) .. ")")
	check(who(S, id) == nil, "nobody in it: a tap is for nobody")
	-- the computer's men have a funnel as wide (EVERY MAN'S FUNNEL, below), out to their own 30 m
	check(select(5, S.m:pass_look(mates[1].id)) == half and select(6, S.m:pass_look(them[1].id)) == 30, "the computer's men's funnel is as wide as their passing says too")

	-- one man: in it or not
	put(mates[1], 15, 20)
	check(who(S, id) == mates[1].id, "a team-mate 20 degrees off the stick is who it is for")
	put(mates[1], 15, -29)
	check(who(S, id) == mates[1].id, "and 29 degrees the other way")
	put(mates[1], 15, 32)
	check(who(S, id) == nil, "32 degrees off: outside it, and no wide look finds him")
	put(mates[1], 15, 70)
	check(who(S, id) == nil, "nor 70 degrees off")
	match.set_aim(S) -- (as it was)
	check(S.m:pass_look(id) == nil and S.m:pass_look(them[1].id) == nil, "AS IT WAS: no funnel of his own, nor of theirs")
	match.set_aim(S, 18, 45)
	-- how far
	put(mates[1], 38, 0)
	check(who(S, id) == mates[1].id, "a man 38 m off on the stick's line: his, past the computer's 30 m")
	put(mates[1], 42, 0)
	check(who(S, id) == nil, "42 m: out of reach")

	-- several: the stick's line first
	put(mates[1], 15, 15)
	put(mates[2], 28, -4)
	check(who(S, id) == mates[2].id, "of two, the one nearer the stick's line, though further away")
	-- ... but of two as near the line as each other, the nearer man (he is in the way)
	put(mates[1], 10, 6)
	check(who(S, id) == mates[1].id, "of two near the line, the nearer man")
	-- ... and the one the ball can get to
	put(mates[1], 20, 5)
	put(mates[2], 20, -12)
	check(who(S, id) == mates[1].id, "of two as far, the one nearer the line")
	put(them[1], 10, 5)
	check(who(S, id) == mates[2].id, "unless a man of theirs stands in the way: then the other")
	put(mates[2], -60, 0)
	mates[2].y = 40
	check(who(S, id) == mates[1].id, "but with nobody else in it, he is who it is for all the same (the pass is not on: attempted anyway)")
end

-- wider with a better passing
do
	for _, c in ipairs({ { 1, 18 }, { 5, 30 }, { 10, 45 } }) do
		local r = match.ratings()
		r.you.passing = c[1]
		local S, st, id, me, mates = stage(r)
		local half = select(5, S.m:pass_look(id))
		check(math.abs(half - c[2]) < 1e-9, "a passing of " .. c[1] .. ": " .. c[2] .. " degrees either side (" .. tostring(half) .. ")")
		put(mates[1], 15, c[2] - 2)
		check(who(S, id) == mates[1].id, "... a man just inside it is found")
		put(mates[1], 15, c[2] + 2)
		check(who(S, id) == nil, "... and one just outside it is not")
	end
end

-- Real taps, through a match: at moments your man has the ball, the stick pushed each of 12
-- ways and the button tapped. A ball played to a man leaves inside the funnel; any other
-- leaves exactly where he points; and the same again gives the same.
local function taps(aim, through, line)
	local S = match.new({ about = false, human = true, any = true, seed = 5 })
	if not aim then
		match.set_aim(S)
	end
	if line == false then
		assert(S.m:set_tuning("through.line_look", 0)) -- (THE BALL ALONG HIS LINE, below: as it was)
	end
	local st = S.st
	local function pad()
		local t = st.tick + 1
		local a = t / 60
		return { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false }
	end
	local out = { to = 0, space = 0, wide = 0, astray = 0, worst = 0, sum = 0, ahead = 0, behind = 0, back = 0, thru = 0, thru_sum = 0, thru_wide = 0 }
	local tc = st.cfg.through
	local moments, last = 0, 0
	for t = 1, 12000 do -- (12000: with the low through balls spread over the ticks the match of this seed has fewer such moments in 9000)
		match.tick(S, pad())
		local id = st.control[1].player
		local p = st.players[id]
		if t > 400 and t % 37 == 0 and (t % 150) > 20 and p and p.role == "outfield" and st.ball.owner == id and (p.jug or 0) == 0 and st.ball.z == 0 and t - last > 100 then
			last, moments = t, moments + 1
			local snap = S.m:snapshot()
			for k = 0, 11 do
				S.m:restore(snap)
				st = S.m:state()
				S.st = st
				local a = math.rad(k * 30)
				local mx, my = math.cos(a), math.sin(a)
				for i = 1, 8 do
					match.tick(S, { mx = mx, my = my, kick = not through and i <= 2, through = through and i <= 2 }) -- (a tap: pressed, and let go)
					local q, b = st.players[id], st.ball
					local e
					for _, ev in ipairs(S.m:events()) do
						if ev.type == "kick" and ev.player == id then
							e = ev
						end
					end
					if e and through then
						-- the low through ball: for a man with room ahead of him, where is its point?
						local m = e.to and e.to > 0 and st.players[e.to]
						if m and e.px then
							-- (and how far off the way he faces does it leave?)
							local v = math.sqrt(b.vx * b.vx + b.vy * b.vy)
							local off = math.deg(math.acos(math.max(-1, math.min(1, (b.vx * q.fx + b.vy * q.fy) / v))))
							out.thru, out.thru_sum = out.thru + 1, out.thru_sum + off
							if off > 30.5 then
								out.thru_wide = out.thru_wide + 1
							end
							local side = st.geom.goals[st.teams[m.team].attacks].side
							if st.geom.half_length - tc.edge - side * m.x >= tc.cut_room then
								local by = side * (e.px - m.x)
								if by > 0 then
									out.ahead = out.ahead + 1
								else
									out.behind = out.behind + 1
									out.back = math.max(out.back, -by)
								end
							end
						end
						break
					elseif e and b.owner ~= 0 then
						break -- (taken by a man beside him on the tick it left: its way is not the ball's any more)
					elseif e then
						local v = math.sqrt(b.vx * b.vx + b.vy * b.vy)
						local off = math.deg(math.acos(math.max(-1, math.min(1, (b.vx * q.fx + b.vy * q.fy) / v))))
						if e.sought and e.to then
							out.to = out.to + 1
							out.sum = out.sum + off
							out.worst = math.max(out.worst, off)
							if off > 30.5 then
								out.wide = out.wide + 1
							end
						else
							out.space = out.space + 1
							if off > 0.01 then
								out.astray = out.astray + 1
							end
						end
						break
					end
				end
			end
			S.m:restore(snap)
			st = S.m:state()
			S.st = st
		end
		if t % 1500 == 0 then
			collectgarbage()
		end
	end
	out.moments, out.hash = moments, S.m:hash()
	return out
end
do
	local new, again, old = taps(true), taps(true), taps(false)
	collectgarbage()
	check(new.moments >= 10 and new.to >= 15 and new.space >= 30, ("real taps: %d moments, %d to a man, %d into space"):format(new.moments, new.to, new.space))
	check(new.wide == 0, ("a ball played to a man never leaves outside his funnel (%d did; the worst %.1f degrees off the stick)"):format(new.wide, new.worst))
	check(new.astray == 0, ("and any other leaves exactly where he points (%d did not)"):format(new.astray))
	check(new.hash == again.hash and new.to == again.to and new.space == again.space, "the same again is the same")
	check(old.wide > 0.2 * old.to, ("as it was, many left well off the stick: %d of %d over 30 degrees, the worst %.0f (so the trial's AS IT WAS is still that)"):format(old.wide, old.to, old.worst))
	print(("   a tap to a man leaves %.0f degrees off the stick on average (as it was: %.0f); %d of %d taps find a man (as it was: %d of %d)"):format(
		new.sum / math.max(1, new.to), old.sum / math.max(1, old.to), new.to, new.to + new.space, old.to, old.to + old.space))
end

-- EVERY MAN'S FUNNEL IS AS WIDE AS HIS PASSING SAYS (match/sim/funnel.lua; the owner, 11 Dec
-- 2026: "the wide/narrow pass funnel works really well when linking to the passing stat. can we
-- apply that to CPU players too. i think it will help with making teams feel easier/harder to
-- play against based on their players stats"). One of the computer's men: who is in his
-- funnel, and the sector his brain may play a ball in (FACE IT FIRST, brains/a/face.lua).
do
	local face = require("match.sim.brains.a.face")
	for _, c in ipairs({ { 1, 18 }, { 5, 30 }, { 10, 45 } }) do
		local r = match.ratings()
		r.team_2.passing = c[1]
		local S, st, id, me, mates, them = stage(r)
		local p, q = them[1], them[2]
		p.x, p.y, p.fx, p.fy = 0, -20, 1, 0
		local function at(a)
			q.x, q.y = p.x + 15 * math.cos(math.rad(a)), p.y + 15 * math.sin(math.rad(a))
			return (select(7, S.m:pass_look(p.id)))
		end
		check(math.abs(select(5, S.m:pass_look(p.id)) - c[2]) < 1e-9, "one of theirs with a passing of " .. c[1] .. ": a funnel of " .. c[2] .. " degrees either side")
		check(at(c[2] - 2) == q.id and at(2 - c[2]) == q.id, "... a team-mate just inside it is in his funnel")
		check(at(c[2] + 2) == nil, "... and one just outside it is not")
		check(math.abs(math.deg(math.acos(face.cos_of(st, p))) - c[2]) < 0.01, "... and his brain may play a ball that far off the way he faces, no further")
		match.set_aim(S)
		check(face.cos_of(st, p) == face.COS, "... as it was: 22.5 degrees, whoever he is")
	end
end
-- ... and through a match the computer plays both sides of, one side all 10s and the other all 1s:
-- taps in open play by a man with the ball at his feet, and how far off the way he faced they left
local function sides(aim, t1, t10, ticks)
	local r = match.ratings()
	r.team_1.passing, r.team_2.passing = 10, 1
	local S = match.new({ about = false, human = false, seed = 1, ratings = r })
	if not aim then
		match.set_aim(S)
	end
	if t1 then
		match.set_pass_time(S, t1, t10)
	end
	local st = S.st
	local out = { { n = 0, wide = 0, most = 0, sum = 0, least = 1e9, held = 0 }, { n = 0, wide = 0, most = 0, sum = 0, least = 1e9, held = 0 } }
	local got, prev, dead = {}, 0, 0
	local fxs, fys = {}, {}
	for t = 1, ticks or 12000 do
		for i, p in ipairs(st.players) do
			fxs[i], fys[i] = p.fx, p.fy
		end
		if st.fixture.restart ~= nil then
			dead = t
		end
		match.tick(S, nil)
		local own = st.ball.owner or 0
		if own ~= prev then
			got[own], prev = t, own
		end
		for _, e in ipairs(S.m:events()) do
			if e.type == "kick" and e.kind == "pass" and e.sought and not e.through and (e.to or 0) > 0 and t - dead > 60 and got[e.player] and t - got[e.player] > 4 then
				local p, b = st.players[e.player], st.ball
				local v = math.sqrt(b.vx * b.vx + b.vy * b.vy)
				if p.role == "outfield" and v > 0 then
					local off = math.deg(math.acos(math.max(-1, math.min(1, (b.vx * fxs[e.player] + b.vy * fys[e.player]) / v))))
					local s = out[p.team]
					s.n, s.sum, s.most = s.n + 1, s.sum + off, math.max(s.most, off)
					local had = t - got[e.player] -- (ticks he had had the ball)
					s.least, s.held = math.min(s.least, had), s.held + had
					if off > 22.6 then
						s.wide = s.wide + 1
					end
				end
			end
		end
		if t % 1500 == 0 then
			collectgarbage()
		end
	end
	return out
end
do
	local new, old = sides(true, 0, 0), sides(false, 0, 0) -- (the funnel by itself: no TIME ON THE BALL, below, with which a 1 seldom taps it)
	collectgarbage()
	local a, b = new[1], new[2]
	check(a.n >= 8 and b.n >= 8, ("the computer v the computer, 10s v 1s: %d and %d taps in open play"):format(a.n, b.n))
	check(b.most <= 18.5, ("the 1s never play one more than 18 degrees off the way they face (the most %.1f)"):format(b.most))
	check(a.wide >= 2 and a.most <= 45.5, ("the 10s play some further off it than the old 22.5 (%d of %d), none past 45 (the most %.1f)"):format(a.wide, a.n, a.most))
	check(old[1].wide == 0 and old[2].wide == 0, ("as it was, neither side plays one past 22.5 (%d and %d did)"):format(old[1].wide, old[2].wide))
	print(("   a tap leaves %.0f degrees off the way he faces on average for the 10s, %.0f for the 1s (as it was: %.0f and %.0f)"):format(
		a.sum / math.max(1, a.n), b.sum / math.max(1, b.n), old[1].sum / math.max(1, old[1].n), old[2].sum / math.max(1, old[2].n)))
end

-- TIME ON THE BALL (match/sim/brains/a/face.lua; the owner, 11 Dec 2026: "lets definitely play
-- with the 'time to pass' variable as I think that will really help"; tried from the
-- playground as PASS TIME under MENU, and fixed by the owner on 12 Dec 2026 on its LONG: 80
-- ticks for a passing of 1, 6 for a 10): how long one of the computer's men must have had
-- the ball, facing his pass, before he plays it, by his passing.
do
	local face = require("match.sim.brains.a.face")
	local r = match.ratings()
	r.team_1.passing, r.team_2.passing = 10, 1
	local S, st, id, me, mates, them = stage(r)
	check(st.cfg.pass.face_1 == 80 and st.cfg.pass.face_10 == 6 and face.rated_ticks({ state = st, p = them[1] }) == 80 and face.rated_ticks({ state = st, p = mates[1] }) == 6,
		"the match's own: a 1 needs 80 ticks on the ball, a 10 needs 6 (LONG)")
	match.set_pass_time(S, 50, 4)
	check(face.rated_ticks({ state = st, p = them[1] }) == 50 and face.rated_ticks({ state = st, p = mates[1] }) == 4, "set to 50 and 4: a 1 needs 50 ticks, a 10 needs 4")
	st.players[id].attrs = nil
	check(face.rated_ticks({ state = st, p = st.players[id] }) == 30, "and a 5 needs 30")
	match.set_pass_time(S)
	check(face.rated_ticks({ state = st, p = them[1] }) == nil, "and off again")
	local new = sides(true, 50, 4, 24000) -- (a 1 seldom taps it with 50 ticks to wait: twice the match for two of them)
	collectgarbage()
	local a, b = new[1], new[2]
	check(a.n >= 8 and b.n >= 2, ("through a match, 10s v 1s with it on: %d and %d taps in open play"):format(a.n, b.n))
	check(b.least >= 50, ("no 1 plays a tap before he has had the ball 50 ticks (the least %d)"):format(b.least))
	check(a.least < 25, ("a 10 plays one much sooner (the least %d)"):format(a.least))
	print(("   with it on, a 10 has had the ball %.0f ticks on average when he taps it, a 1 %.0f; the 10s tap it %d times, the 1s %d"):format(
		a.held / math.max(1, a.n), b.held / math.max(1, b.n), a.n, b.n))
end

-- HIS THROUGH BALL IS PLAYED AHEAD OF ITS MAN. The replay note's moment, staged in open play:
-- your man on the ball, a team-mate 21 m off inside his funnel with 30 m of grass ahead of him,
-- and a man of theirs stood in the lane, so that no ball ahead of the team-mate is "on".
local function lane(aim, far, eight)
	-- (eight: the computer's men on the 8 ways, as they were when the first note was made)
	local S = match.new({ about = false, human = true, any = true, any_cpu = not eight, seed = 1 })
	if not aim then
		match.set_aim(S)
	end
	local st = S.st
	local had, by = 0, 0 -- (ticks running the same man of his has had the ball at his feet)
	for t = 1, 4000 do
		local a = t / 60
		match.tick(S, { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false })
		local q = st.players[st.control[1].player]
		if q and st.ball.owner == q.id and q.id == by then
			had = had + 1
		else
			had, by = 0, q and q.id or 0
		end
		-- (his for 20 ticks: a ball he has just taken is still being brought round to his front,
		-- and a press then is no kick)
		if t > 400 and (t % 150) > 20 and had >= 20 and q and q.role == "outfield" and st.ball.owner == q.id and st.ball.z == 0 and (q.jug or 0) == 0 and st.fixture.restart == nil and q.swing_ticks == 0 then
			break
		end
	end
	local id = match.driven(S)
	local me = st.players[id]
	local side = st.geom.goals[st.teams[me.team].attacks].side
	local mates, them = {}, {}
	for _, p in ipairs(st.players) do
		if p.id ~= id and p.role == "outfield" then
			p.vx, p.vy, p.speed = 0, 0, 0
			if p.team == me.team then
				mates[#mates + 1] = p
				p.x, p.y = side * (-60 - #mates), 30
			else
				them[#them + 1] = p
				p.x, p.y = side * (-60 - #them), -30
			end
		end
	end
	local mate = mates[1]
	if far then
		-- (the second note's: the man 37 m up the pitch and sprinting away, nobody near)
		me.x, me.y, me.vx, me.vy, me.fx, me.fy = side * -18.7, 25.2, 0, 0, side * 0.93, -0.36
		mate.x, mate.y, mate.vx, mate.vy = side * 19.4, 18.2, side * 14.3, -2.9
		-- (and the three of theirs who made every ball ahead of him a lost one)
		them[1].x, them[1].y, them[1].vx, them[1].vy = side * 41.7, 23.0, side * 10.2, -3.4
		them[2].x, them[2].y = side * 42.5, -4.4
		them[3].x, them[3].y = side * 11.1, 8.6
	else
		me.x, me.y, me.vx, me.vy, me.fx, me.fy = side * 41.3, 21.4, 0, 0, side * 0.97, -0.25
		mate.x, mate.y = side * 59.6, 9.8
		them[1].x, them[1].y = side * 56.2, 19.8
		them[2].x, them[2].y = side * 64.4, -2.8
	end
	st.ball.x, st.ball.y = me.x + me.fx * 0.9, me.y + me.fy * 0.9
	local ring = select(7, S.m:pass_look(id))
	local out = { ring = ring, mate = mate.id, by = 0 }
	for i = 1, 260 do
		-- (pressed on the first two ticks the ball is at his front and his to strike: staged in
		-- the middle of a turn it is still being brought round, and a press then is no kick)
		if out.at == nil and st.ball.owner == id and require("match.sim.kick").can_reach(st, st.players[id]) then
			out.at = i
		end
		match.tick(S, { mx = out.to and 0 or me.fx, my = out.to and 0 or me.fy, kick = false, through = out.at ~= nil and i <= out.at + 1 })
		for _, e in ipairs(S.m:events()) do
			if e.type == "kick" and e.player == id and out.to == nil then
				local b = st.ball
				out.to, out.through, out.by = e.to, e.through, e.px and side * (e.px - mate.x) or 0
				out.reach = e.px and math.sqrt((e.px - b.x) ^ 2 + (e.py - b.y) ^ 2) or 0
				if not far then
					return out
				end
			elseif e.type == "touch" and e.kind == "gather" and out.to ~= nil then
				out.taken, out.after = e.player, i
				return out
			end
		end
	end
	return out
end
do
	local new, old = lane(true), lane(false, false, true)
	check(new.ring == new.mate, "their man in the lane: the team-mate in his funnel is still who is ringed")
	check(new.through == true and new.to == new.mate, "... and who his through ball is for")
	check(new.by > 2, ("... played ahead of him, attempted anyway (%.1f m ahead)"):format(new.by))
	check(old.to == old.mate and old.by < -2, ("as it was, the same ball was cut back behind him (%.1f m behind: the trial's AS IT WAS is still that)"):format(-old.by))
end
-- THE BALL ALONG HIS LINE (match/sim/through.lua; the owner, 12 Dec 2026, of a replay note:
-- "Throughball player selection should be based on the direction of pass straight ahead rather
-- than standard player in funnel logic ... the throughball should have been played to the
-- player on the right of funnel not the guy on the left"). That replay's moment, staged: the
-- man on the left stands inside his funnel and the ball into his run leaves well outside it; the
-- man on the right stands just outside it and the ball into HIS run leaves well inside.
local function along(line)
	local S = match.new({ about = false, human = true, any = true, any_cpu = true, seed = 1 })
	if not line then
		assert(S.m:set_tuning("through.line_look", 0))
	end
	local st = S.st
	local had, by = 0, 0
	for t = 1, 4000 do
		local a = t / 60
		match.tick(S, { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false })
		local q = st.players[st.control[1].player]
		if q and st.ball.owner == q.id and q.id == by then
			had = had + 1
		else
			had, by = 0, q and q.id or 0
		end
		if t > 400 and (t % 150) > 20 and had >= 20 and q and q.role == "outfield" and st.ball.z == 0 and (q.jug or 0) == 0 and st.fixture.restart == nil then
			break
		end
	end
	local id = match.driven(S)
	local me = st.players[id]
	local side = st.geom.goals[st.teams[me.team].attacks].side
	local mates, them = {}, {}
	for _, p in ipairs(st.players) do
		if p.id ~= id and p.role == "outfield" then
			p.vx, p.vy, p.speed = 0, 0, 0
			if p.team == me.team then
				mates[#mates + 1] = p
				p.x, p.y = side * (-60 - #mates), 30
			else
				them[#them + 1] = p
				p.x, p.y = side * (-60 - #them), -30
			end
		end
	end
	local function set(p, x, y, vx, vy)
		p.x, p.y, p.vx, p.vy = side * x, y, side * (vx or 0), vy or 0
		p.speed = math.sqrt(p.vx ^ 2 + p.vy ^ 2)
	end
	set(me, 33.3, -12.0)
	local n = math.sqrt(12.05 ^ 2 + 4.469 ^ 2)
	me.fx, me.fy = side * 12.05 / n, -4.469 / n
	local left, right = mates[1], mates[2]
	set(left, 55.7, -10.1, 9.9, -5.8)
	set(right, 43.5, -26.2, 14.3, -2.8)
	set(them[1], 60.4, -14.7, -12.7, 0.9)
	set(them[2], 62.7, 6.1, 9.2, -5.3)
	set(them[3], 55.5, -38.1, 9.5, 1.2)
	set(them[4], 58.5, 26.0, 7.8, -10.1)
	st.ball.x, st.ball.y = me.x + me.fx * 0.9, me.y + me.fy * 0.9
	local ring = select(7, S.m:pass_look(id))
	local to, ux, uy = S.m:through_look(id)
	local again = S.m:through_look(id)
	local function off(q)
		local dx, dy = q.x - st.ball.x, q.y - st.ball.y
		return math.deg(math.acos((dx * me.fx + dy * me.fy) / math.sqrt(dx * dx + dy * dy)))
	end
	return { ring = ring, to = to, again = again, left = left.id, right = right.id, stands_left = off(left), stands_right = off(right),
		leaves = to and math.deg(math.acos(math.max(-1, math.min(1, ux * me.fx + uy * me.fy)))) or -1,
		half = require("match.sim.funnel").aim_half(st.cfg, me) }
end
do
	local new, old = along(true), along(false)
	check(new.stands_left < new.half and new.stands_right > new.half, ("the replay's moment: the man on the left stands inside his funnel (%.0f degrees off his way, of %.0f), the man on the right outside it (%.0f)"):format(new.stands_left, new.half, new.stands_right))
	check(new.ring == new.left, "a tap is still for the man who stands in his funnel")
	check(new.to == new.right and new.again == new.right, "but his through ball is for the man on the right")
	check(new.leaves >= 0 and new.leaves < new.half, ("... whose ball leaves inside his funnel (%.0f degrees off the way he faces)"):format(new.leaves))
	check(old.to == old.left and old.leaves > old.half, ("as it was, it was for the man on the left, and left %.0f degrees off"):format(old.leaves))
	print(("   the replay's through ball leaves %.0f degrees off the way he faces (as it was: %.0f)"):format(new.leaves, old.leaves))
end
-- HE CANNOT BE CAUGHT (match/sim/through.lua; the owner, 11 Dec 2026, of a replay note: "Why
-- didn't this throughball make it to my player?"): a man 37 m up the pitch and sprinting away,
-- whom no rolling ball catches. The ball is played to the furthest point of his run it gets to,
-- he is run there, and he has it (it was aimed 87 m off, and stopped 24 m short of him).
do
	local new = lane(true, true)
	check(new.ring == new.mate and new.through == true and new.to == new.mate, "a man far up the pitch and running away, in his funnel: the through ball is his")
	check(new.reach ~= nil and new.reach < 60 and new.by >= 0, ("... aimed where the ball gets to, not past it (%.0f m from the ball, %.1f m ahead of him)"):format(new.reach or 0, new.by))
	print(("   the ball for a man 38 m off and running away is aimed %.0f m from the ball, %.1f m ahead of him; he has it %s ticks on"):format(new.reach or 0, new.by, tostring(new.after)))
	check(new.taken == new.mate and new.after < 150, ("... and he has it (%s ticks on)"):format(tostring(new.after)))
end

-- THE MAN A PASS IS FOR TURNS TO IT AT ONCE (match/sim/thumb.lua; the owner, 11 Dec 2026, of a
-- replay note: "Why did this throughball get to no one even tho there were two players ahead of
-- him?"): with the computer's men running any way their sticks go through THE COMPUTER'S THUMB,
-- which holds a change of mind for a moment; the man a through ball is on its way to is not held.
do
	local thumb = require("match.sim.thumb")
	local S = match.new({ about = false, human = false, any = true, any_cpu = true, seed = 1 })
	for _ = 1, 3 do
		match.tick(S, nil)
	end
	local st = S.st
	local a, b
	for _, p in ipairs(st.players) do
		if p.role == "outfield" and p.team == 1 then
			if a == nil then
				a = p
			elseif b == nil then
				b = p
			end
		end
	end
	local f = { mx = 1, my = 0, kick = false, through = false }
	st.fixture.pass_by, st.fixture.pass_to = 0, 0
	check(thumb.on(st.cfg) and thumb.takes(st, a, f) and thumb.takes(st, b, f), "the computer's men any way: a brain's stick goes through the thumb")
	st.fixture.pass_by, st.fixture.pass_to = a.id, b.id
	check(not thumb.takes(st, b, f) and thumb.takes(st, a, f), "but not the stick of the man a pass is on its way to")
	st.fixture.pass_by, st.fixture.pass_to = 0, 0
end
-- ... and through a match: through balls for a man with room ahead of him are never behind him
do
	local new, old = taps(true, true), taps(false, true)
	collectgarbage()
	check(new.ahead >= 15, ("real through balls: %d for a man with room ahead of him"):format(new.ahead + new.behind))
	check(new.behind == 0, ("none of them is played behind him (%d were, by up to %.1f m)"):format(new.behind, new.back))
	print(("   as it was: %d of %d such through balls were cut back behind their man, by up to %.1f m"):format(old.behind, old.ahead + old.behind, old.back))
	-- ... and they leave no further off the way he faces than when their man was the one standing
	-- in his funnel (the man is another one in few moments of a match: the staged one above is one)
	local was = taps(true, true, false)
	collectgarbage()
	check(new.thru >= 15 and was.thru >= 15, ("real through balls to a man: %d (%d with the man his tap would find)"):format(new.thru, was.thru))
	check(new.thru_sum / math.max(1, new.thru) <= was.thru_sum / math.max(1, was.thru) + 0.5,
		("they leave no further off the way he faces: %.1f degrees off on average (with the man his tap would find: %.1f)"):format(new.thru_sum / math.max(1, new.thru), was.thru_sum / math.max(1, was.thru)))
	check(new.thru_wide <= was.thru_wide, ("and no more leave outside a 30 degree funnel: %d of %d (it was %d of %d)"):format(new.thru_wide, new.thru, was.thru_wide, was.thru))
	print(("   a through ball to a man leaves %.0f degrees off the way he faces on average (it was %.0f); %d of %d leave over 30 off (it was %d of %d)"):format(
		new.thru_sum / math.max(1, new.thru), was.thru_sum / math.max(1, was.thru), new.thru_wide, new.thru, was.thru_wide, was.thru))
end

-- IN HIS STRIDE (match/sim/brains/a/go.lua; the owner, 12 Dec 2026, of a replay note: "It felt
-- weird here that he had to turn to face the ball to control it and then straight back again the
-- way he was facing and running. I'd prefer it if he just carried on running in same direction
-- and takes the ball"). The computer playing itself: of the low through balls their man takes,
-- how many he takes running, and how many facing the ball as it comes.
-- And THE COMPUTER'S MEN TOO, IT CATCHES HIM UP (match/sim/dribble.lua; the owner, the same day:
-- "the ball has to stay moving in a natural direction ... if ball moves even slightly
-- unnaturally I will reject it"): of every take by an outfield man, how many move the ball more
-- than 0.3 m further in that tick than it was rolling (a skip to his feet).
local function strides_in(seed, on, ticks, got)
	local S = match.new({ about = false, human = false, seed = seed, any = true, any_cpu = true })
	S.st.cfg.brain_a.run_stride = on
	S.st.cfg.dribble.steer_cpu, S.st.cfg.dribble.catch_up = on, on
	local live = nil
	local sp, fx, fy = {}, {}, {}
	for t = 1, ticks do
		local st = S.st
		for id, p in ipairs(st.players) do
			sp[id], fx[id], fy[id] = math.sqrt(p.vx * p.vx + p.vy * p.vy), p.fx, p.fy
		end
		local bx, by, bvx, bvy = st.ball.x, st.ball.y, st.ball.vx, st.ball.vy
		match.tick(S, nil)
		local skip = math.sqrt((st.ball.x - bx) ^ 2 + (st.ball.y - by) ^ 2) - math.sqrt(bvx * bvx + bvy * bvy) * st.dt
		for _, e in ipairs(S.events) do
			if e.type == "touch" and e.kind == "gather" and st.players[e.player].role == "outfield" then
				got.takes = got.takes + 1
				got.most = math.max(got.most, skip)
				if skip > 0.3 then
					got.skips = got.skips + 1
				end
			end
			if e.type == "kick" then
				live = nil
				if e.through and e.to and e.to ~= 0 then
					live = e.to
					got.n = got.n + 1
				end
			elseif e.type == "touch" and live then
				if e.player == live and e.kind == "gather" then
					got.his = got.his + 1
					if sp[live] > 10 then
						got.run = got.run + 1
					end
					if fx[live] * bvx + fy[live] * bvy < 0 then
						got.faced = got.faced + 1
					end
				end
				live = nil
			elseif e.type ~= "touch" and live and (e.type == "out" or e.type == "goal") then
				live = nil
			end
		end
		if t % 2000 == 0 then
			collectgarbage()
		end
	end
end
-- (over three matches: one has some forty through balls in it, and two more or fewer of them
-- reaching their man is how that match went)
local function strides(on, ticks)
	local got = { n = 0, his = 0, run = 0, faced = 0, takes = 0, skips = 0, most = 0 }
	for seed = 1, 3 do
		strides_in(seed, on, ticks, got)
		collectgarbage()
	end
	return got
end
do
	local new = strides(1, 16000)
	collectgarbage()
	local was = strides(0, 16000)
	collectgarbage()
	check(new.his >= 25 and was.his >= 25, ("through a match: %d through balls taken by their man (as it was: %d)"):format(new.his, was.his))
	check(new.run * 10 >= new.his * 7, ("he takes it running: %d of %d (as it was: %d of %d)"):format(new.run, new.his, was.run, was.his))
	check(new.faced * 100 <= new.his * 15 and new.faced * was.his < was.faced * new.his, ("and seldom facing the ball as it comes: %d of %d (as it was: %d of %d)"):format(new.faced, new.his, was.faced, was.his))
	check(new.his * was.n >= (was.his * new.n) * 0.95, ("as many reach their man: %d of %d (as it was: %d of %d)"):format(new.his, new.n, was.his, was.n))
	print(("   a through ball's man takes it running %d times in %d (as it was: %d in %d), facing the ball %d (%d); %d of %d reach him (%d of %d)"):format(
		new.run, new.his, was.run, was.his, new.faced, was.faced, new.his, new.n, was.his, was.n))
	check(new.takes >= 80 and new.skips * 20 <= new.takes, ("the ball does not skip to a man's feet as he takes it: %d of %d takes (as it was: %d of %d)"):format(new.skips, new.takes, was.skips, was.takes))
	check(new.most <= 0.8, ("and never far: %.2f m further than it was rolling at the most (as it was: %.2f m)"):format(new.most, was.most))
	print(("   of every take by an outfield man, the ball skips over 0.3 m in %d of %d, %.2f m at the most (as it was: %d of %d, %.2f m)"):format(
		new.skips, new.takes, new.most, was.skips, was.takes, was.most))
end

-- HE DOES NOT LET IT BY (match/sim/dribble.lua; the owner, 12 Dec 2026, of a replay note: "This
-- was an easy through ball it should not have been missed by the player"). Your man's through
-- ball to one team-mate, running or standing anywhere about him, with nobody else near: staged
-- n times from the same moment of open play. How many go by the man within the reach he is
-- played to for (gather_radius), and how many he never has.
local function easy(n, stretch)
	local S = match.new({ about = false, human = true, any = true, any_cpu = true, seed = 1 })
	local had, by = 0, 0
	for t = 1, 4000 do
		local a = t / 60
		match.tick(S, { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false })
		local q = S.st.players[match.driven(S)]
		if q and S.st.ball.owner == q.id and q.id == by then
			had = had + 1
		else
			had, by = 0, q and q.id or 0
		end
		if t > 400 and (t % 150) > 20 and had >= 20 and q and q.role == "outfield" and S.st.ball.z == 0 and (q.jug or 0) == 0 and S.st.fixture.restart == nil then
			break
		end
	end
	local snap = S.m:snapshot()
	local seed = 7
	local function rnd(a, b)
		seed = (seed * 1103515245 + 12345) % 2147483648
		return a + (b - a) * (seed / 2147483648)
	end
	local got = { n = 0, his = 0, past = 0, skips = 0, most = 0 }
	for k = 1, n do
		assert(S.m:restore(snap))
		S.st = S.m:state()
		local st = S.st
		st.cfg.dribble.stretch = stretch
		local id = match.driven(S)
		local me = st.players[id]
		local side = st.geom.goals[st.teams[me.team].attacks].side
		local mate, j = nil, 0
		for _, p in ipairs(st.players) do
			if p.id ~= id and p.role == "outfield" then
				p.vx, p.vy, p.speed = 0, 0, 0
				j = j + 1
				if p.team == me.team and not mate then
					mate = p
				else
					p.x, p.y = side * (-60 - j % 12), p.team == me.team and 30 or -30
				end
			end
		end
		me.x, me.y, me.vx, me.vy = side * rnd(-10, 50), rnd(-30, 30), 0, 0
		local d, a
		repeat -- (somewhere on the pitch, clear of its lines and of the rest)
			d, a = rnd(8, 28), rnd(-math.pi, math.pi)
			mate.x, mate.y = me.x + d * math.cos(a), me.y + d * math.sin(a)
		until math.abs(mate.y) < 44 and side * mate.x > -25 and side * mate.x < 75
		me.fx, me.fy = math.cos(a), math.sin(a)
		local way, pace = rnd(-math.pi, math.pi), rnd(0, 1) < 0.3 and 0 or 12.7
		mate.vx, mate.vy, mate.speed = pace * math.cos(way), pace * math.sin(way), pace
		st.ball.x, st.ball.y = me.x + me.fx * 0.9, me.y + me.fy * 0.9
		local mx, my, press = me.fx, me.fy, math.floor(rnd(4, 22))
		local to, nearest, over = nil, 99, false
		for t = 1, press + 260 do
			local bx, by2, pace_was = st.ball.x, st.ball.y, math.sqrt(st.ball.vx ^ 2 + st.ball.vy ^ 2)
			match.tick(S, { mx = to and 0 or mx, my = to and 0 or my, kick = false, through = t > press and t <= press + 2 })
			for _, e in ipairs(S.events) do
				if not to and e.type == "kick" and e.through and (e.to or 0) > 0 then
					to = e.to
					got.n = got.n + 1
				elseif to and (e.type == "touch" or e.type == "out" or e.type == "kick") then
					if e.type == "touch" and e.player == to then
						got.his = got.his + 1
						local skip = math.sqrt((st.ball.x - bx) ^ 2 + (st.ball.y - by2) ^ 2) - pace_was * st.dt
						got.most = math.max(got.most, skip)
						got.skips = got.skips + (skip > 0.3 and 1 or 0)
					end
					over = true
				end
			end
			if over then
				break
			end
			if to then
				local p = st.players[to]
				local off = math.sqrt((p.x - st.ball.x) ^ 2 + (p.y - st.ball.y) ^ 2)
				if nearest > 0 and nearest < 1.35 and off > 1.6 then
					got.past = got.past + 1
					nearest = -99 -- (counted)
				elseif nearest > 0 then
					nearest = math.min(nearest, off)
				end
			end
		end
		if k % 20 == 0 then
			collectgarbage()
		end
	end
	return got
end
do
	local new, was = easy(240, 1), easy(240, 0)
	check(new.n >= 220 and new.n == was.n, ("easy through balls staged: %d"):format(new.n))
	check(new.past == 0, ("none goes by the man it is for within his reach: %d of %d (as it was: %d)"):format(new.past, new.n, was.past))
	check(was.past > 0, "as it was, some did")
	check(new.his >= new.n - 1, ("he has every one, or all but one: %d of %d (as it was: %d)"):format(new.his, new.n, was.his))
	check(new.skips <= was.skips + 1 and new.most <= 0.5, ("and the ball skips to him no more than it did: over 0.3 m in %d of %d, %.2f m at the most (as it was: %d, %.2f m)"):format(
		new.skips, new.his, new.most, was.skips, was.most))
	print(("   of %d easy through balls %d go by their man within his reach, and he has %d (as it was: %d, %d)"):format(new.n, new.past, new.his, was.past, was.his))
end

print(("aim_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
