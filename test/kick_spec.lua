-- playground/play/kick.lua: the game's kicking rules and the footballer acting them out.
-- Run from the repo: luajit test/kick_spec.lua
package.path = "playground/?.lua;" .. package.path

local rig = require("doll.rig")
local data = require("doll.rig_data")
local kick = require("play.kick")

local R = data.ball.radius
local G = kick.game
local K = R / G.ball.radius -- this ball's size over the game's
local fails, checks = 0, 0
local function check(ok, what)
	checks = checks + 1
	if not ok then
		fails = fails + 1
		print("FAIL " .. what)
	end
end
local function near(a, b, tol)
	return math.abs(a - b) <= (tol or 1e-9)
end

-- a session played by pad(S) for n ticks; returns it and every event, each with its name
local function play(opts, pad, n, each)
	local S = kick.new(opts)
	local events = {}
	for _ = 1, n do
		kick.tick(S, pad(S))
		for _, e in ipairs(S.events) do
			events[#events + 1] = e
		end
		if each then
			each(S)
		end
	end
	return S, events
end

-- the button down from tick a for n ticks, the stick at `side` from tick s0 for sn ticks
local function pad_of(a, n, side, s0, sn)
	return function(S)
		local on = side and S.tick >= (s0 or 0) and S.tick < (s0 or 0) + (sn or 1e9)
		return { kick = S.tick >= a and S.tick < a + n, side = on and side or 0 }
	end
end

-- everything in a session as one string, to see that nothing in it has changed
local function dump(v, seen)
	if type(v) ~= "table" then
		return tostring(v)
	end
	local keys = {}
	for k in pairs(v) do
		keys[#keys + 1] = tostring(k)
	end
	table.sort(keys)
	local out = {}
	for _, k in ipairs(keys) do
		local x = v[k]
		if x == nil then
			x = v[tonumber(k)]
		end
		out[#out + 1] = k .. "=" .. dump(x)
	end
	return "{" .. table.concat(out, ",") .. "}"
end

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = copy(x)
	end
	return out
end

local function flat(p)
	local keys, out = {}, {}
	for part, t in pairs(p) do
		for k, v in pairs(t) do
			keys[#keys + 1] = part .. "." .. k
			out[part .. "." .. k] = v
		end
	end
	table.sort(keys)
	local s = {}
	for _, k in ipairs(keys) do
		s[#s + 1] = ("%s=%.12g"):format(k, out[k])
	end
	return table.concat(s, " ")
end

-- ------------------------------------------------------------ the game's numbers, scaled
do
	local S = kick.new()
	local c = S.c
	check(near(c.pass_speed, G.kick.pass_speed * K), "the pass's speed is the game's, scaled")
	check(near(c.power_speed, G.kick.power_speed * G.kick.shooting_5 * K), "a 5's power kick is the game's, scaled")
	check(near(c.gravity, G.ball.gravity * K) and near(c.reach, G.kick.reach * K), "gravity and reach are the game's, scaled")
	check(c.hold_ticks == G.kick.hold_ticks and c.window == G.aftertouch.window_ticks, "the ticks are the game's own")
	check(near(R / 0.9, G.ball.radius / 2.4, 0.01), "the ball is as big against him as the game's is against its player")
end

-- ----------------------------------------------------------------- the button
local PRESS = 20
do -- a tap: the pass, struck on the tick the button comes up
	local S, ev = play(nil, pad_of(PRESS, 3), 60)
	check(#ev == 1 and ev[1].name == "kick" and ev[1].style == "pass" and ev[1].tick == PRESS + 3, "a tap is a pass, struck as it is let go")
	check(not ev[1].volley, "a ball lying still is not a volley")
	local b = S.ball
	check(b.vx == 0 and b.vy < 0 and b.z == R, "a pass leaves along the grass the way he faces")
end
do -- a hold: the power kick on the tick it has been down hold_ticks
	local S, ev = play(nil, pad_of(PRESS, 40), 34)
	check(#ev == 1 and ev[1].kind == "power" and ev[1].style == "shot" and ev[1].tick == PRESS + G.kick.hold_ticks - 1,
		"a hold is the shot, struck hold_ticks after the press")
	check(near(ev[1].speed, S.c.power_speed), "at the power kick's speed")
	local _, ev2 = play({ punt = true }, pad_of(PRESS, 40), 34)
	check(ev2[1].style == "punt", "in his own half a hold is the punt")
	local _, ev3 = play(nil, pad_of(PRESS, 400), 400)
	check(#ev3 == 1, "a button kept down kicks once")
end
do -- he cannot kick again at once
	local n = 0
	local _, ev = play({ serve = "feet" }, function(S)
		return { kick = (S.tick >= PRESS and S.tick < PRESS + 2) or (S.tick >= PRESS + 6 and S.tick < PRESS + 8) }
	end, 60)
	for _, e in ipairs(ev) do
		n = n + (e.name == "kick" and 1 or 0)
	end
	check(n == 1 and #ev == 1, "a press inside the cooldown does nothing")
end
do -- nothing to kick: the swing stays open, then it is a miss
	local _, ev = play({ serve = "none" }, pad_of(PRESS, 40), 80)
	check(#ev == 1 and ev[1].name == "miss" and ev[1].tick == PRESS + G.kick.hold_ticks - 1 + G.kick.swing_window_ticks,
		"with no ball a held kick is a miss when its swing runs out")
end
do -- a ball on its way: the open swing strikes it the moment it is in his zone
	local found
	for seed = 1, 40 do
		local S = kick.new({ serve = "roll", seed = seed })
		local first -- the first tick it is in his zone
		for _ = 1, 300 do
			kick.tick(S, { kick = false })
			local dx, dy = S.ball.x - S.x, S.ball.y - S.y
			local mid, rho = (S.c.reach - S.c.reach_back) / 2, (S.c.reach + S.c.reach_back) / 2
			if not first and (-dy - mid) ^ 2 + dx ^ 2 <= rho ^ 2 then
				first = S.tick
			end
		end
		if first and first > 16 then
			-- a tap let go five ticks before it arrives
			local _, ev = play({ serve = "roll", seed = seed }, pad_of(first - 8, 3), first + 20)
			found = ev[1] and ev[1].name == "kick" and ev[1].tick == first
			break
		end
	end
	check(found, "a swing waiting for a rolling ball strikes it on the tick it comes into his zone")
end

-- ----------------------------------------------------------------- aftertouch
do
	local at = PRESS + G.kick.hold_ticks -- the first tick after the strike
	local straight = play(nil, pad_of(PRESS, 40), 120)
	local left = play(nil, pad_of(PRESS, 40, 1, at), 120)
	local right = play(nil, pad_of(PRESS, 40, -1, at), 120)
	local half = play(nil, pad_of(PRESS, 40, 1, at, 4), 120)
	local late = play(nil, pad_of(PRESS, 40, 1, at + G.aftertouch.window_ticks), 120)
	local x0 = straight.ball.x
	check(straight.ball.at_curl == 0 and near(straight.ball.x, x0, 1e-12), "no stick: no curl, and it flies dead straight")
	check(near(left.ball.at_curl, G.aftertouch.curl_max, 1e-9), "a whole window of the stick is the whole curl")
	check(near(half.ball.at_curl, G.aftertouch.curl_max / 2, 1e-9), "half a window is half of it")
	check(left.ball.x > x0 + 1 and near(left.ball.x - x0, x0 - right.ball.x, 1e-6), "left bends it to his left, right as far to his right")
	check(half.ball.x > x0 + 0.3 and half.ball.x < left.ball.x, "half the curl bends it less")
	check(late.ball.at_curl == 0 and near(late.ball.x, x0, 1e-12), "the stick after the window does nothing")
	-- the bend is early: by the time the spin has died it is on a new straight line
	local turned = math.deg(math.atan2(left.ball.vx, -left.ball.vy))
	check(turned > 15 and turned < 50, ("a full curl turns a shot's line by about what the game's does (%.0f degrees)"):format(turned))
end

-- ------------------------------------------------------------------- the ball
do
	local top, landed = 0, nil
	local S = play(nil, pad_of(PRESS, 40), 200, function(St)
		top = math.max(top, St.ball.z + R)
		if not landed and St.ball.struck and St.ball.z <= R and St.tick > PRESS + 12 then
			landed = math.sqrt(St.ball.x ^ 2 + St.ball.y ^ 2)
		end
	end)
	check(near(top, S.c.shot_top, 0.01), ("a shot climbs to the game's shot_top, scaled (%.3f m)"):format(top))
	check(landed and landed > S.c.shot_carry, "and comes down past where he can carry it")
	local high = 0
	local P = play({ punt = true }, pad_of(PRESS, 40), 400, function(St)
		high = math.max(high, St.ball.z)
	end)
	check(high > top * 1.3, "a punt goes higher than a shot")
	local roll = play(nil, pad_of(PRESS, 3), 90)
	local far = -roll.ball.y - 0.27
	local want = roll.c.pass_speed ^ 2 / (2 * roll.c.roll_decel)
	check(roll.serves == 1 and roll.ball.vy < 0 and far < want, "a pass rolls, slowing")
	check(P.ball.z >= R, "nothing ends up under the grass")
end

-- -------------------------------------------------------------------- the view
do -- the boot is on the ball on the tick a held kick strikes it
	for _, d in ipairs({ { "shot", "feet" }, { "volley", "lob" } }) do
		local pad = kick.demo(d[1])
		local seen = false
		play({ serve = d[2] }, pad, 200, function(S)
			local k = S.act and S.act.kick
			if k and S.tick == k.t + 1 and not seen then
				seen = true
				local B = rig.bones((kick.pose(S, 0)))
				local a = B[S.act.s == 1 and 13 or 14]
				local b = S.ball
				local behind = (a.y - b.py) -- (he faces -y: behind the ball is +y)
				check(near(a.x, b.px, 0.002), d[1] .. ": the ankle is straight behind the ball")
				check(near(behind, R + kick.tune.laces_back, 0.003), d[1] .. ": the boot's laces are on its back")
				check(near(a.z, math.max(kick.tune.ankle_z + 0.015, b.pz - 0.03), 0.003), d[1] .. ": at its height")
				check(d[1] ~= "volley" or (k.volley and b.pz > R + 0.03), "the volley meets a ball off the ground")
			end
		end)
		check(seen, d[1] .. ": struck")
	end
end

do -- a ball at his feet: the foot he stands on stays where it is, all through the kick
	local pad = kick.demo("shot", -1)
	local moved, at = 0, nil
	play(nil, pad, 80, function(S)
		local B = rig.bones((kick.pose(S, 1)))
		local a = B[13] -- (the first ball is to his right foot: he stands on his left)
		at = at or { a.x, a.y }
		moved = math.max(moved, math.sqrt((a.x - at[1]) ^ 2 + (a.y - at[2]) ^ 2))
	end)
	check(moved < 0.001, ("the standing foot does not slide (%.1f mm)"):format(moved * 1000))
end

do -- his eyes: level while a ball lies at his feet, down at it from the press, after it once it has gone
	local pad = kick.demo("shot")
	local level, down, after = nil, nil, nil
	play(nil, pad, 60, function(S)
		local p = kick.pose(S, 1)
		local nod = p.head.nod + p.root.pitch * 0.6 -- (the head's own nod, the trunk's lean taken out)
		if S.tick == 20 then
			level = math.abs(nod) < 0.5 and math.abs(p.head.turn) < 0.5
		elseif S.tick == 24 + 7 then
			down = nod > 20
		elseif S.act and S.act.kick and S.tick == S.act.kick.t + 20 then
			after = nod < 12 and nod > -30 and S.ball.struck ~= nil
		end
	end)
	check(level, "with the ball still at his feet he looks straight ahead")
	check(down, "he looks down at it as he goes to kick it")
	check(after, "and up after it once it has gone")
	local gone = play(nil, kick.demo("shot", 1), 100) -- (bent away to his left: his head turns after it)
	check(gone.act == nil and kick.pose(gone, 1).head.turn > 5, "he goes on watching it when the kick is over")
	-- a ball rolling to him is watched in, and then he looks up
	local S = kick.new({ serve = "roll", seed = 2 })
	local watched, up = false, false
	for _ = 1, 400 do
		kick.tick(S, { kick = false })
		local p = kick.pose(S, 1)
		local nod = p.head.nod + p.root.pitch * 0.6
		if not S.ball.rest and S.tick > 20 and nod > 5 then
			watched = true
		end
		up = S.ball.rest ~= nil and S.tick > S.ball.rest + 30 and math.abs(nod) < 0.5
	end
	check(watched and up, "a ball on its way is watched in; once it has stopped he looks up")
end

do -- the pose is the game's state and nothing else: it changes nothing, and a rewind draws the same
	local pad = kick.demo("shot", 1)
	local S = kick.new()
	local kept = {}
	for i = 1, 90 do
		kick.tick(S, pad(S))
		local before = dump(S)
		local p = kick.pose(S, 0.4)
		check(i % 10 ~= 0 or dump(S) == before, "posing him changes nothing in the session")
		if i % 9 == 0 then
			kept[#kept + 1] = { S = copy(S), pose = flat(p) }
		end
	end
	local same = true
	for _, k in ipairs(kept) do
		same = same and flat((kick.pose(k.S, 0.4))) == k.pose
	end
	check(same and #kept == 10, "a session wound back to an earlier tick is drawn exactly as it was")
end

-- minutes of it with a pad pressed at random: he keeps his shape
local function random_pad(seed)
	local s = seed
	local function rnd()
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
	local next_at, down_until, side, side_until = 30, 0, 0, 0
	return function(S)
		if S.tick >= next_at then
			down_until = S.tick + 1 + math.floor(rnd() * 16)
			next_at = down_until + 5 + math.floor(rnd() * 150)
			side = math.floor(rnd() * 3) - 1
			side_until = down_until + math.floor(rnd() * 14)
		end
		return { kick = S.tick < down_until, side = S.tick < side_until and side or 0 }
	end
end

for seed = 1, 6 do
	local S = kick.new({ seed = seed, punt = seed % 2 == 0 })
	local pad = random_pad(seed * 77)
	local bad, low_ball, low_foot, short, frames = 0, 0, 0, 0, 0
	local jump_foot, jump_root = 0, 0
	local styles, volleys, last = {}, 0, nil
	for _ = 1, 60 * 180 do
		kick.tick(S, pad(S))
		for _, e in ipairs(S.events) do
			local name = e.style or e.name
			styles[name] = (styles[name] or 0) + 1
			volleys = volleys + (e.volley and 1 or 0)
		end
		for _, u in ipairs({ 0.5, 1 }) do
			local p, n = kick.pose(S, u)
			frames, short = frames + 1, short + n
			for _, part in pairs(p) do
				for _, v in pairs(part) do
					if v ~= v or math.abs(v) > 1e4 then
						bad = bad + 1
					end
				end
			end
			local B = rig.bones(p)
			if B[13].z < kick.tune.ankle_z - 0.004 or B[14].z < kick.tune.ankle_z - 0.004 then
				low_foot = low_foot + 1
			end
			if last then
				for _, i in ipairs({ 13, 14 }) do
					local d = math.sqrt((B[i].x - last[i].x) ^ 2 + (B[i].y - last[i].y) ^ 2 + (B[i].z - last[i].z) ^ 2)
					jump_foot = math.max(jump_foot, d)
				end
				jump_root = math.max(jump_root, math.sqrt((B[1].x - last[1].x) ^ 2 + (B[1].y - last[1].y) ^ 2 + (B[1].z - last[1].z) ^ 2))
			end
			last = B
		end
		if S.ball.z < R - 1e-9 then
			low_ball = low_ball + 1
		end
	end
	print(("seed %d: %d kicks (%d pass, %d shot, %d punt, %d on the volley), %d misses, %d serves; in half a tick a foot moves at most %.0f mm, his hips %.1f mm; %d legs short of their foot"):format(
		seed, S.kicks, styles.pass or 0, styles.shot or 0, styles.punt or 0, volleys, S.misses, S.serves, jump_foot * 1000, jump_root * 1000, short))
	check(bad == 0, "a pose with a number that is not one")
	check(low_ball == 0, "the ball under the ground")
	check(low_foot == 0, "a foot under the ground (" .. low_foot .. " frames)")
	check(S.kicks > 40 and (styles.pass or 0) > 5 and (styles.shot or 0) + (styles.punt or 0) > 5, "too few kicks of each kind")
	check(volleys > 0, "no volley in three minutes")
	-- (the quickest a foot goes is a tap's boot getting to the ball in two ticks: under 0.2 m in half a tick)
	check(jump_foot < 0.22, "a foot that jumps")
	check(jump_root < 0.04, "hips that jump")
	check(short < frames * 0.03, "legs stretched past their reach too often")
end

print(("%d checks, %d failed"):format(checks, fails))
print(fails == 0 and "kick: all good" or ("kick: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
