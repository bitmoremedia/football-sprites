-- HIS AIM (playground/match/sim/funnel.lua; the owner, 11 Dec 2026: passing "seems to disagree
-- with my direction at the moment (prioritise the player in that direction, even if no pass is
-- 'on' attempt it anyway - within a tolerance level, if multiple players are within a view
-- funnel then pick the best option)"; "maybe this view funnel is the thing that gets wider with
-- a better passing stat?"). In the 11 v 11 match, for the man a person has: a team-mate in his
-- funnel is who a tap is for, the best of several; nobody in it, the ball goes where he points.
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
	check(pc.aim == 1 and pc.aim_lo == 18 and pc.aim_hi == 45 and pc.aim_range == 40 and pc.aim_far == 0.25 and pc.aim_block == 12 and pc.aim_lane == 1.2,
		"the numbers: a funnel of 18 degrees either side for a passing of 1 to 45 for a 10, 40 m long")
	local _, _, fx, fy, half, range = S.m:pass_look(id)
	check(fx == 1 and fy == 0 and math.abs(half - 30) < 1e-9 and range == 40, "your man, a 5: 30 degrees either side of the way he faces (" .. tostring(half) .. ")")
	check(who(S, id) == nil, "nobody in it: a tap is for nobody")
	-- the computer's men do not aim by it
	check(S.m:pass_look(mates[1].id) == nil and S.m:pass_look(them[1].id) == nil, "the computer's men have no such funnel")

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
	check(S.m:pass_look(id) == nil, "AS IT WAS: no funnel of his own")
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
local function taps(aim)
	local S = match.new({ about = false, human = true, any = true, seed = 5 })
	if not aim then
		match.set_aim(S)
	end
	local st = S.st
	local function pad()
		local t = st.tick + 1
		local a = t / 60
		return { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false }
	end
	local out = { to = 0, space = 0, wide = 0, astray = 0, worst = 0, sum = 0 }
	local moments, last = 0, 0
	for t = 1, 9000 do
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
					match.tick(S, { mx = mx, my = my, kick = i <= 2, through = false }) -- (a tap: pressed, and let go)
					local q, b = st.players[id], st.ball
					local e
					for _, ev in ipairs(S.m:events()) do
						if ev.type == "kick" and ev.player == id then
							e = ev
						end
					end
					if e then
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
	check(new.moments >= 10 and new.to >= 30 and new.space >= 30, ("real taps: %d moments, %d to a man, %d into space"):format(new.moments, new.to, new.space))
	check(new.wide == 0, ("a ball played to a man never leaves outside his funnel (%d did; the worst %.1f degrees off the stick)"):format(new.wide, new.worst))
	check(new.astray == 0, ("and any other leaves exactly where he points (%d did not)"):format(new.astray))
	check(new.hash == again.hash and new.to == again.to and new.space == again.space, "the same again is the same")
	check(old.wide > 0.2 * old.to, ("as it was, many left well off the stick: %d of %d over 30 degrees, the worst %.0f (so the trial's AS IT WAS is still that)"):format(old.wide, old.to, old.worst))
	print(("   a tap to a man leaves %.0f degrees off the stick on average (as it was: %.0f); %d of %d taps find a man (as it was: %d of %d)"):format(
		new.sum / math.max(1, new.to), old.sum / math.max(1, old.to), new.to, new.to + new.space, old.to, old.to + old.space))
end

print(("aim_spec: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
