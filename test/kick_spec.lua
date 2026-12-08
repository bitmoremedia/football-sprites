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
	local n = 0
	for _, e in ipairs(ev3) do
		n = n + (e.name == "kick" and 1 or 0)
	end
	check(n == 1, "a button kept down kicks once")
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

-- ------------------------------------------------------------------ running about
local D = math.sqrt(0.5)
local WX = { 1, D, 0, -D, -1, -D, 0, D } -- the 8 ways as the stick: up the pitch, and to its left
local WY = { 0, D, 1, D, 0, -D, -1, -D }
-- a pad from a plan: { from this tick, the stick's way (0 = let go), the button }
local function plan_pad(plan)
	return function(S)
		local step = plan[1]
		for i = 1, #plan do
			if S.tick >= plan[i][1] then
				step = plan[i]
			end
		end
		local d = step[2]
		return { kick = step[3] or false, mx = d ~= 0 and WX[d] or 0, my = d ~= 0 and WY[d] or 0 }
	end
end
local function kicks_of(ev)
	local out = {}
	for _, e in ipairs(ev) do
		if e.name == "kick" then
			out[#out + 1] = e
		end
	end
	return out
end
local T = kick.tune

do -- one pace, at once, in 8 ways
	local c = kick.new().c
	check(near(c.run_speed, G.player.top_speed * G.player.pace_5 * K), "his pace is the game's, scaled")
	check(near(c.gather_radius, G.dribble.gather_radius * K), "and how near a ball must be to be his")
	for way = 1, 8 do
		local S = play({ serve = "none" }, plan_pad({ { 0, 0 }, { 5, way } }), 6)
		local a = (way - 1) * math.pi / 4
		local fx, fy = math.sin(a), -math.cos(a) -- up the pitch is -y, its left +x
		check(S.dir == way and near(S.speed, c.run_speed), "way " .. way .. ": on the tick the stick is pushed he faces it and is at his pace")
		check(near(S.x, fx * c.run_speed / 60, 1e-9) and near(S.y, fy * c.run_speed / 60, 1e-9), "way " .. way .. ": and has gone a tick of it")
	end
	local S = play({ serve = "none" }, plan_pad({ { 0, 3 }, { 30, 0 } }), 30 + 13)
	check(S.speed == 0 and S.dir == 3, "the stick let go, he has stopped in a fifth of a second, facing as he was")
	local S2 = play({ serve = "none" }, plan_pad({ { 0, 3 }, { 30, 0 } }), 30 + 6)
	check(S2.speed > 0 and S2.speed < c.run_speed, "and is slowing until then")
end

do -- the ball at his feet
	local S = play(nil, plan_pad({ { 0, 0 }, { 5, 1 } }), 40)
	local b = S.ball
	local ahead = S.y - b.y
	check(S.own and near(b.x, S.x, 1e-9) and ahead >= T.carry - 1e-9 and ahead <= T.carry + T.push + 1e-9 and b.z == R, "his ball goes with him, in front of his feet")
	-- a turn on the run: the ball is in front of him the new way on that tick
	local S2 = play(nil, plan_pad({ { 0, 0 }, { 5, 1 }, { 30, 3 } }), 31)
	check(S2.dir == 3 and near(S2.ball.x, S2.x + T.carry + S2.lead, 1e-9) and S2.lead >= 0 and S2.lead <= T.push and near(S2.ball.y, S2.y, 1e-9), "turning on the run, the ball is in front of him the new way at once")
	-- from standing: the ball stays and he steps round it
	local S0 = kick.new()
	local bx, by = S0.ball.x, S0.ball.y
	local S3 = play(nil, plan_pad({ { 0, 0 }, { 5, 5 } }), 5)
	check(near(S3.ball.x, bx, 1e-9) and near(S3.ball.y, by, 1e-9), "turning from standing, the ball stays where it lies")
	local S4 = play(nil, plan_pad({ { 0, 0 }, { 5, 5 }, { 6, 0 } }), 6)
	check(S4.dir == 5 and S4.y < by and near(S4.ball.y - S4.y, T.carry, 1e-9), "and he has stepped round behind it")
	-- a ball rolled to him is gathered and settled
	local S5 = kick.new({ serve = "roll", seed = 3 })
	local at
	for _ = 1, 400 do
		kick.tick(S5, { kick = false, mx = 0, my = 0 })
		for _, e in ipairs(S5.events) do
			if e.name == "gather" then
				at = S5.tick
				local far = math.sqrt((e.x - S5.x) ^ 2 + (e.y - S5.y) ^ 2)
				check(far <= S5.c.gather_radius + 1e-9 and far > S5.c.gather_radius - 0.2, "a ball rolled to him is his as it comes within reach")
			end
		end
		if at and S5.tick == at + G.dribble.settle_ticks - 1 then
			check(near(S5.ball.x, S5.x, 1e-9) and near(S5.ball.y, S5.y - T.carry, 1e-9), "and is in front of his feet settle_ticks on")
		end
	end
	check(at ~= nil, "a ball rolled to him is gathered")
end

do -- running, he prods the ball on: once a stride, as his right boot comes to it
	local S = play(nil, plan_pad({ { 0, 0 }, { 5, 1 } }), 5)
	local touches, most, least, slowest, at_touch, toe_off = {}, 0, math.huge, math.huge, 0, 0
	for _ = 1, 200 do
		kick.tick(S, { kick = false, mx = 1, my = 0 })
		local ahead = S.y - S.ball.y
		most, least, slowest = math.max(most, ahead), math.min(least, ahead), math.min(slowest, -S.ball.vy)
		for _, e in ipairs(S.events) do
			if e.name == "touch" then
				touches[#touches + 1] = S.tick
				at_touch = math.max(at_touch, S.L0) -- (how far ahead it still was when the boot came to it)
				-- where his right boot's toe is, against the back of the ball
				local p = kick.pose(S, 1)
				local t = rig.transforms(p, false)[14]
				local toe = -math.huge
				for _, q in ipairs(data.probes[data.BONES[14]]) do
					toe = math.max(toe, -(t.m[4] * q[1] + t.m[5] * q[2] + t.m[6] * q[3] + t.y - S.y))
				end
				toe_off = math.max(toe_off, math.abs(toe - (ahead - R)))
			end
		end
	end
	local per = T.stride / (S.c.run_speed * S.c.dt) -- ticks to a stride
	check(#touches >= 7 and touches[1] - 5 < 10, "from standing his first touch comes within his first step")
	local even = true
	for i = 2, #touches do
		even = even and math.abs(touches[i] - touches[i - 1] - per) <= 1
	end
	check(even, "and then one touch to a stride")
	check(near(least, T.carry, 1e-9) and most > T.carry + 0.9 * T.push and most <= T.carry + T.push + 0.005, "each knocks the ball M.tune.push further ahead, and he catches it up")
	check(at_touch < 0.012, "it is back at his feet as the next touch comes")
	check(slowest > 0.7 * S.c.run_speed, "and it is always going his way, at something like his pace")
	check(toe_off < 0.07, "his right boot's toe is at the back of the ball when it is touched")
	-- with the button down for a kick there are no touches: the ball stays at his feet for it
	local n = 0
	for _ = 1, G.kick.hold_ticks - 1 do
		kick.tick(S, { kick = true, mx = 1, my = 0 })
		for _, e in ipairs(S.events) do
			n = n + (e.name == "touch" and 1 or 0)
		end
	end
	check(n == 0, "no touch while the button is down")
	-- from standing he always sets off on the same foot
	local Sa = play(nil, plan_pad({ { 0, 0 }, { 5, 1 }, { 40, 0 }, { 100, 3 } }), 103)
	local Sb = play(nil, plan_pad({ { 0, 0 }, { 5, 5 }, { 71, 0 }, { 140, 3 } }), 143)
	check(near(Sa.dist, Sb.dist, 1e-9), "from standing he always sets off on the same foot")
end

do -- the stick let go: the ball stops in front of his feet as he does, and his foot goes onto it
	local S = play(nil, plan_pad({ { 0, 0 }, { 5, 1 } }), 50)
	local back = 0
	for i = 1, 13 do
		kick.tick(S, { kick = false, mx = 0, my = 0 })
		back = math.max(back, S.ball.vy) -- (he was going up the pitch: -y)
		if i == 1 then
			check(S.trap ~= nil and S.trap.s == -1, "the stick let go with the ball at his feet: his right foot is for the ball")
		end
	end
	check(S.speed == 0 and near(S.y - S.ball.y, T.carry, 1e-9) and near(S.ball.vy, 0, 1e-9), "he has stopped, and the ball in front of his feet")
	check(back < 0.1, "and it never came back at him")
	local left_at
	for i = 14, T.trap_on + T.trap_hold + T.trap_down + 4 do
		kick.tick(S, { kick = false, mx = 0, my = 0 })
		local B = rig.bones((kick.pose(S, 1)))
		if i == T.trap_on + 3 then
			check(near(S.y - B[14].y, T.carry - T.trap_back, 0.012) and near(B[14].x - S.x, -T.trap_side, 0.012) and near(B[14].z, T.trap_up, 0.012), "his right foot is up on the ball's shoulder")
			-- (the boot against the ball: touching it, not in it and not held over it)
			local t, gap = rig.transforms((kick.pose(S, 1)), false)[14], math.huge
			for _, q in ipairs(data.probes[data.BONES[14]]) do
				local x = t.m[1] * q[1] + t.m[2] * q[2] + t.m[3] * q[3] + t.x - S.ball.x
				local y = t.m[4] * q[1] + t.m[5] * q[2] + t.m[6] * q[3] + t.y - S.ball.y
				local z = t.m[7] * q[1] + t.m[8] * q[2] + t.m[9] * q[3] + t.z - S.ball.z
				gap = math.min(gap, math.sqrt(x * x + y * y + z * z) - R)
			end
			check(gap > -0.005 and gap < 0.01, "the boot rests on the ball, not in it or over it")
			-- (and the leg goes straight out in front of its hip, not across him)
			check(math.abs(B[12].x - B[10].x) < 0.03 and math.abs(B[14].x - B[10].x) < 0.05, "his leg straight out in front of its hip")
			left_at = { B[13].x, B[13].y, B[13].z }
		elseif i == T.trap_on + T.trap_hold - 1 then
			check(near(B[14].z, T.trap_up, 0.012) and near(B[13].x, left_at[1], 0.006) and near(B[13].y, left_at[2], 0.006) and near(B[13].z, left_at[3], 0.006), "it rests there, and the foot he stands on does not move")
		end
	end
	local B = rig.bones((kick.pose(S, 1)))
	check(near(B[14].z, T.ankle_z, 0.004) and near(B[14].x - S.x, -T.stance, 0.004) and near(S.y - S.ball.y, T.carry, 1e-9), "and then it is back on the ground, the ball where it was")
	for _ = 1, 8 do
		kick.tick(S, { kick = false, mx = 0, my = 0 })
	end
	check(S.trap == nil, "and that is the end of it")
	-- a short push of the stick is not a run to stop from
	local Sn = play(nil, plan_pad({ { 0, 0 }, { 5, 1 }, { 6, 0 } }), 8)
	check(Sn.trap == nil, "a nudge of the stick is not a run to stop from")
	-- without the ball there is nothing to put a foot on
	local Sw = play({ serve = "none" }, plan_pad({ { 0, 0 }, { 5, 1 }, { 40, 0 } }), 45)
	check(Sw.trap == nil, "without the ball he just stops")
	-- the stick pushed again takes his foot off it, and he is away at once
	local Sg = play(nil, plan_pad({ { 0, 0 }, { 5, 1 }, { 50, 0 }, { 50 + T.trap_on + 4, 7 } }), 50 + T.trap_on + 5)
	check(Sg.trap and Sg.trap.off and Sg.speed == Sg.c.run_speed and Sg.dir == 7, "the stick pushed again: he is away on that tick, and his foot is coming off the ball")
	for _ = 1, 8 do
		kick.tick(Sg, { kick = false, mx = 0, my = -1 })
	end
	check(Sg.trap == nil and Sg.own, "and is off it, the ball still his")
	-- the button with his foot on the ball: the kick is as quick as ever
	local plan = { { 0, 0 }, { 5, 1 }, { 50, 0 }, { 50 + T.trap_on + 4, 0, true }, { 50 + T.trap_on + 6, 0 } }
	local Sk, ev = play(nil, plan_pad(plan), 50 + T.trap_on + 7)
	check(#kicks_of(ev) == 1 and Sk.ball.vy < -5, "a pass asked for with his foot on the ball leaves on the tick the button comes up")
end

do -- the foot he kicks with, and the leg coming across him
	local hold = G.kick.hold_ticks
	local function shot(foot, n)
		return play({ foot = foot }, function(S)
			return { kick = S.tick >= 10 and S.tick < 10 + hold + 2, mx = 0, my = 0 }
		end, n)
	end
	-- right-footed by default; his own ball is kicked with the foot he kicks with
	check(kick.new().foot == -1 and kick.new({ foot = 1 }).foot == 1, "he is right-footed unless told he is left-footed")
	check(shot(-1, 12).act.s == -1 and shot(1, 12).act.s == 1, "a ball at his feet is kicked with the foot he kicks with")
	-- a left-footed kick is a right-footed one in a mirror, all the way through
	local worst = 0
	for _, n in ipairs({ 12, 10 + hold - 1, 10 + hold, 10 + hold + 3, 10 + hold + 7, 10 + hold + 20 }) do
		local Sr, Sl = shot(-1, n), shot(1, n)
		local Br, Bl = rig.bones((kick.pose(Sr, 1))), rig.bones((kick.pose(Sl, 1)))
		for _, pair in ipairs({ { 1, 1 }, { 9, 10 }, { 11, 12 }, { 13, 14 }, { 10, 9 }, { 12, 11 }, { 14, 13 } }) do
			local a, b = Br[pair[1]], Bl[pair[2]]
			worst = math.max(worst, math.abs(a.x + b.x), math.abs(a.y - b.y), math.abs(a.z - b.z))
		end
		worst = math.max(worst, math.abs(Sr.ball.x + Sl.ball.x), math.abs(Sr.ball.y - Sl.ball.y))
	end
	check(worst < 0.004, "a left-footed shot is a right-footed one seen in a mirror")
	-- the leg comes across him: back and out to its own side, then through and up across his front
	for _, foot in ipairs({ -1, 1 }) do
		local name = foot == 1 and "left" or "right"
		local i = foot == 1 and 13 or 14
		local Sb = shot(foot, 10 + math.floor(T.cock_by * (hold - 1) + 0.5))
		local B = rig.bones((kick.pose(Sb, 1)))
		check((B[i].x - Sb.x) * foot > T.stance and Sb.y - B[i].y < -0.1, name .. " foot: drawn back, out to its own side")
		local Sf = shot(foot, 10 + hold + 7)
		B = rig.bones((kick.pose(Sf, 1)))
		check((B[i].x - Sf.x) * foot < -0.03 and Sf.y - B[i].y > 0.2 and B[i].z > 0.2, name .. " foot: its follow-through is up across the front of him")
	end
	-- left-footed, it is his left that prods the ball on and stops it
	local Sl = play({ foot = 1 }, plan_pad({ { 0, 0 }, { 5, 1 } }), 5)
	local Sr = play({ foot = -1 }, plan_pad({ { 0, 0 }, { 5, 1 } }), 5)
	local tl, tr
	for _ = 1, 40 do
		kick.tick(Sl, { kick = false, mx = 1, my = 0 })
		kick.tick(Sr, { kick = false, mx = 1, my = 0 })
		for _, e in ipairs(Sl.events) do
			tl = tl or (e.name == "touch" and Sl.tick)
		end
		for _, e in ipairs(Sr.events) do
			tr = tr or (e.name == "touch" and Sr.tick)
		end
	end
	check(tl and tl == tr, "left-footed he sets off on his left, and his first touch comes as soon")
	local Bl, Br = rig.bones((kick.pose(Sl, 1))), rig.bones((kick.pose(Sr, 1)))
	check(near(Bl[13].x - Sl.x, -(Br[14].x - Sr.x), 0.004) and near(Bl[13].y - Sl.y, Br[14].y - Sr.y, 0.004) and near(Bl[13].z, Br[14].z, 0.004), "his run is the right-footer's in a mirror")
	for _ = 1, T.trap_on + 3 do
		kick.tick(Sl, { kick = false, mx = 0, my = 0 })
	end
	local B = rig.bones((kick.pose(Sl, 1)))
	check(Sl.trap and Sl.trap.s == 1 and near(B[13].x - Sl.x, T.trap_side, 0.012) and near(B[13].z, T.trap_up, 0.012), "and it is his left foot that goes up onto the ball")
	-- the foot can be changed while he plays, and a kick on the run with his own ball uses it
	local Sc = play(nil, plan_pad({ { 0, 0 }, { 5, 1 } }), 40)
	Sc.foot = 1
	local seen = {}
	for i = 1, 60 do
		kick.tick(Sc, { kick = i % 30 >= 28, mx = 1, my = 0 })
		if Sc.act then
			seen[Sc.act.s] = true
		end
	end
	check(seen[1] and not seen[-1], "told he is left-footed as he runs, his kicks are left-footed from then")
	-- a loose ball on the other side of him is kicked with the other foot
	local So = kick.new({ serve = "none" })
	So.ball.x, So.ball.y, So.ball.z, So.ball.px, So.ball.py, So.ball.pz = 0.08, -0.3, R, 0.08, -0.3, R
	So.cool = 999
	kick.tick(So, { kick = true, mx = 0, my = 0 })
	check(So.act and So.act.s == 1, "a loose ball in front of his other foot is kicked with that one")
end

do -- the button locks the run, and the kick goes the way he was facing
	-- running up the pitch; the button down; the stick then pulled left through the hold
	local plan = { { 0, 0 }, { 5, 1 }, { 30, 1, true }, { 32, 3, true }, { 60, 3 } }
	local S, ev = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks - 1)
	check(S.dir == 1 and near(S.speed, S.c.run_speed), "through the hold he runs on as he was, whatever the stick says")
	S, ev = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks)
	local k = kicks_of(ev)
	check(#k == 1 and k[1].style == "shot" and near(S.ball.vx, 0, 0.9) and S.ball.vy < -5, "and the shot leaves the way he was going")
	check(S.speed == 0 and S.dir == 1, "the power kick stops him dead")
	S = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks + 1)
	check(S.ball.at_curl > 0, "and the stick, still held left, bends it left from the next tick")
	S = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks + G.kick.watch_ticks - 1)
	check(S.speed == 0 and S.dir == 1, "he stands and watches it for watch_ticks")
	S = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks + G.kick.watch_ticks + 1)
	check(S.dir == 3 and near(S.speed, S.c.run_speed), "and then the stick is his legs' again")
	-- a pass in stride
	local pass = { { 0, 0 }, { 5, 3 }, { 30, 3, true }, { 33, 3 } }
	S, ev = play(nil, plan_pad(pass), 34)
	k = kicks_of(ev)
	check(#k == 1 and k[1].style == "pass" and S.ball.vx > 5 and near(S.ball.vy, 0, 1e-9), "a pass on the run leaves the way he runs")
	check(near(S.speed, S.c.run_speed) and not S.own, "and he runs on without it")
	-- every way he can face
	for way = 1, 8 do
		local Sw, e = play(nil, plan_pad({ { 0, 0 }, { 5, way }, { 20, way, true }, { 22, way } }), 23)
		local kk = kicks_of(e)[1]
		local a = (way - 1) * math.pi / 4
		local b = Sw.ball
		local sp = math.sqrt(b.vx ^ 2 + b.vy ^ 2)
		check(kk and near(b.vx / sp, math.sin(a), 1e-6) and near(b.vy / sp, -math.cos(a), 1e-6), "way " .. way .. ": the kick goes that way")
	end
end

do -- he is drawn where the game has him: there is nothing else
	local S = play(nil, plan_pad({ { 0, 0 }, { 5, 1 }, { 40, 3 }, { 70, 6 }, { 90, 0 } }), 0)
	local pad = plan_pad({ { 0, 0 }, { 5, 1 }, { 40, 3 }, { 70, 6 }, { 90, 0 } })
	local off = 0
	for _ = 1, 130 do
		kick.tick(S, pad(S))
		local x, y, yaw, vx, vy = kick.place(S, 1)
		local bx, by, bz = kick.ball(S, 1)
		off = math.max(off, math.abs(x - S.x), math.abs(y - S.y), math.abs(yaw - S.yaw), math.abs(vx - S.vx), math.abs(vy - S.vy),
			math.abs(bx - S.ball.x), math.abs(by - S.ball.y), math.abs(bz - S.ball.z))
		local p = kick.pose(S, 1)
		-- (his hips: where the game has him, give or take how a pose carries them over his feet)
		check(math.abs(p.root.x - S.x) < 0.2 and math.abs(p.root.y - S.y) < 0.2, "his hips drawn away from where the game has him")
	end
	check(off < 1e-12, "he and the ball are drawn exactly where the game has them, starting, turning and stopping")
	-- and part of the way through a tick, part of the way from where it had him to where it has him
	local S2 = play(nil, plan_pad({ { 0, 0 }, { 5, 1 } }), 30)
	local x, y = kick.place(S2, 0.5)
	check(near(x, (S2.px + S2.x) / 2, 1e-12) and near(y, (S2.py + S2.y) / 2, 1e-12), "between two ticks he is drawn between the two places the game had him")
	-- a turn is whole on its tick: drawn facing the new way, with nothing in between
	kick.tick(S2, { kick = false, mx = 0, my = 1 })
	local _, _, yaw = kick.place(S2, 1)
	check(S2.dir == 3 and near(yaw, math.pi / 2, 1e-12), "on the tick he turns he is drawn facing the new way")

end

do -- aftertouch is the stick against the kick's own way
	-- a shot up the pitch from standing, then the stick held one way for the whole window
	local function bent(kick_way, stick_way)
		local plan = { { 0, 0 }, { 3, kick_way }, { 4, 0 }, { 30, 0, true }, { 30 + G.kick.hold_ticks, stick_way } }
		local S = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks + G.aftertouch.window_ticks + 2)
		return S.ball.at_curl / S.c.curl_max, S
	end
	check(near(bent(1, 3), 1, 1e-9), "the stick square to the left of it: all the curl, to the left")
	check(near(bent(1, 7), -1, 1e-9), "square to the right: all of it, to the right")
	check(near(bent(1, 2), 1, 1e-9) and near(bent(1, 6), -1, 1e-9), "a diagonal bends it as much, to its own side")
	check(bent(1, 1) == 0 and bent(1, 5) == 0 and bent(1, 0) == 0, "along the kick, straight back, or let go: none")
	check(near(bent(3, 5), 1, 1e-9) and near(bent(3, 1), -1, 1e-9), "it is the kick's left and right, not the pitch's")
	check(near(bent(2, 4), G.aftertouch.diagonal_kick_curl, 1e-9), "a kick struck on a diagonal can be given less")
	local _, S = bent(1, 3)
	check(S.ball.vx > 0.2, "and a ball bent to the left of a kick up the pitch is going left")
end

do -- the view: only his pose eases; his hips keep level as he runs; the boot is on the ball for a shot on the run
	local Se = play({ serve = "none" }, plan_pad({ { 0, 0 }, { 5, 1 } }), 6)
	check(Se.speed == Se.c.run_speed and Se.runs > 0.1 and Se.runs < 0.5, "on his first tick at full pace his legs are only getting into the run")
	local was = Se.runs
	for _ = 1, 12 do
		kick.tick(Se, { kick = false, mx = 1, my = 0 })
		check(Se.runs > was and Se.runs <= 1, "his legs getting into the run, never past it")
		was = Se.runs
	end
	check(Se.runs > 0.95, "and in it a fifth of a second on")
	local Sr = play({ serve = "none" }, plan_pad({ { 0, 0 }, { 5, 1 } }), 60)
	local lo, hi, under = math.huge, -math.huge, 0
	for _ = 1, 120 do
		kick.tick(Sr, { kick = false, mx = 1, my = 0 })
		for _, u in ipairs({ 0.5, 1 }) do
			local p = kick.pose(Sr, u)
			local z = rig.bones(p)[1].z
			lo, hi = math.min(lo, z), math.max(hi, z)
			under = math.min(under, rig.lowest(rig.transforms(p, false)))
		end
	end
	print(("running flat out his hips rise and fall %.0f mm; his lowest point is %.1f mm into the grass"):format((hi - lo) * 1000, -under * 1000))
	check(hi - lo < 0.012, "his hips bob as he runs")
	check(under > -0.008, "running, a boot under the grass")
	-- a shot struck on the run: the boot is on the ball at the strike, as it is standing
	local plan = { { 0, 0 }, { 5, 1 }, { 30, 1, true } }
	local Sk = play(nil, plan_pad(plan), 30 + G.kick.hold_ticks)
	local k = Sk.act.kick
	local B = rig.bones((kick.pose(Sk, 0)))
	local a = B[k and Sk.act.s == 1 and 13 or 14]
	local px, py = kick.place(Sk, 0)
	local ahead = -(a.y - py) -- (he faces up the pitch: -y)
	check(k.run > 0.9 and near(ahead, k.a - R - T.laces_back, 0.004) and near(a.x - px, k.l, 0.004), "a shot on the run: the boot's laces are on the ball's back at the strike")
end

do -- minutes of running about with the ball: sense, and nothing that jumps
	local function roam(seed)
		local s = seed
		local function rnd()
			s = (s * 1103515245 + 12345) % 2147483648
			return s / 2147483648
		end
		local way, way_until, down_until, next_kick = 0, 0, 0, 60
		return function(S)
			if S.tick >= way_until then
				way = rnd() < 0.2 and 0 or (1 + math.floor(rnd() * 8))
				way_until = S.tick + 4 + math.floor(rnd() * 70)
			end
			if S.tick >= next_kick then
				down_until = S.tick + 1 + math.floor(rnd() * 16)
				next_kick = down_until + 20 + math.floor(rnd() * 200)
			end
			return { kick = S.tick < down_until, mx = way ~= 0 and WX[way] or 0, my = way ~= 0 and WY[way] or 0 }
		end
	end
	for seed = 1, 4 do
		local S = kick.new({ seed = seed })
		local pad = roam(seed * 31)
		local bad, low, frames, jump_root, jump_foot, last = 0, 0, 0, 0, 0, nil
		local jump_free, jump_root_free = 0, 0
		local owned, running_kicks, gathers = 0, 0, 0
		for _ = 1, 60 * 180 do
			kick.tick(S, pad(S))
			owned = owned + (S.own and 1 or 0)
			for _, e in ipairs(S.events) do
				if e.name == "kick" and S.act.kick.run > 0 then
					running_kicks = running_kicks + 1
				end
			end
			for _, u in ipairs({ 0.5, 1 }) do
				local p = kick.pose(S, u)
				local x, y, yaw = kick.place(S, u)
				frames = frames + 1
				for _, part in pairs(p) do
					for _, v in pairs(part) do
						if v ~= v or math.abs(v) > 1e4 then
							bad = bad + 1
						end
					end
				end
				local Tr = rig.transforms(p, false)
				-- (running: his studs are 5 mm into the grass, as when he stands. Not looked at
				-- while a boot is swung at the ball: its toe goes through the grass under it.)
				local a = S.act
				local swung = a and (a.kick and a.kick.t or a.miss)
				local swinging = a and not (swung and S.tick - swung > 5)
				if S.speed > 0 and S.pspeed > 0 and not swinging and rig.lowest(Tr) < -0.008 then
					low = low + 1
				end
				-- (his joints from where he is and as he faces: his run and his turns, which are
				-- the game's and whole in a tick, taken out. What is left is his body's.)
				local W = rig.bones(p)
				local B = {}
				local fx, fy = math.sin(yaw), -math.cos(yaw)
				for _, i in ipairs({ 1, 13, 14 }) do
					local rx, ry = W[i].x - x, W[i].y - y
					B[i] = { x = rx * fx + ry * fy, y = rx * fy - ry * fx, z = W[i].z }
				end
				if last then
					for _, i in ipairs({ 13, 14 }) do
						local d = math.sqrt((B[i].x - last[i].x) ^ 2 + (B[i].y - last[i].y) ^ 2 + (B[i].z - last[i].z) ^ 2)
						-- (a swing at a ball that is not his, as he runs past it, is a lunge: counted apart)
						local act = S.act
						if act and ((act.kick and not act.kick.own) or (not act.kick and not S.own)) then
							jump_free = math.max(jump_free, d)
						else
							jump_foot = math.max(jump_foot, d)
						end
					end
					local jr = math.sqrt((B[1].x - last[1].x) ^ 2 + (B[1].y - last[1].y) ^ 2 + (B[1].z - last[1].z) ^ 2)
					-- (and his hips go with a lunge: a turn in the middle of one puts the ball on another side of him)
					local act = S.act
					if act and ((act.kick and not act.kick.own) or (not act.kick and not S.own)) then
						jump_root_free = math.max(jump_root_free, jr)
					else
						jump_root = math.max(jump_root, jr)
					end
					-- he is drawn where the game has him
					if u == 1 then
						check(near(x, S.x, 1e-12) and near(y, S.y, 1e-12) and near(math.sin(yaw), math.sin(S.yaw), 1e-12) and near(math.cos(yaw), math.cos(S.yaw), 1e-12), "drawn somewhere the game does not have him")
					end
				end
				last = B
			end
		end
		print(("roam %d: %d kicks (%d on the run), %d balls gathered, the ball his %d%% of the time; in half a tick, his own run and turns taken out, a foot moves at most %.0f mm (%.0f mm lunging at a loose ball) and his hips %.0f mm (%.0f mm lunging)"):format(
			seed, S.kicks, running_kicks, S.gathers, owned * 100 / (60 * 180), jump_foot * 1000, jump_free * 1000, jump_root * 1000, jump_root_free * 1000))
		check(bad == 0, "roaming: a pose with a number that is not one")
		check(low == 0, "roaming: some of him under the ground (" .. low .. " frames)")
		check(S.kicks > 12 and running_kicks > 5 and S.gathers > 5, "roaming: too little happened")
		-- (a pass in stride gets his boot to a ball that may be a touch ahead of him in two ticks)
		check(jump_foot < 0.25 and jump_free < 0.45 and jump_root < 0.06 and jump_root_free < 0.1, "roaming: a foot or hips that jump")
	end
	-- and drawn the same from a copy of an earlier moment
	local S = kick.new({ seed = 9 })
	local pad = roam(123)
	local kept = {}
	for i = 1, 600 do
		kick.tick(S, pad(S))
		if i % 97 == 0 then
			kept[#kept + 1] = { S = copy(S), pose = flat((kick.pose(S, 0.4))) }
		end
	end
	local same = true
	for _, k in ipairs(kept) do
		same = same and flat((kick.pose(k.S, 0.4))) == k.pose
	end
	check(same, "a running moment wound back to is drawn the same")
end

do -- the spike: a stick that is not snapped to 8 ways
	local c = kick.new().c
	-- the stick at an angle (degrees round to the left of up the pitch) from tick a, let go at tick z
	local function at(deg, a, z, kicks)
		return function(S)
			local r = math.rad(type(deg) == "function" and deg(S) or deg)
			local on = S.tick >= a and S.tick < (z or 1e9)
			return { kick = kicks and kicks(S) or false, mx = on and math.cos(r) or 0, my = on and math.sin(r) or 0 }
		end
	end
	-- snapped, as the game is, a stick at 37 degrees is the diagonal
	local S8 = play(nil, at(37, 5), 20)
	check(S8.dir == 2 and near(S8.yaw, math.pi / 4), "8 ways: a stick at 37 degrees runs him on the diagonal")
	for _, deg in ipairs({ 0, 10, 37, 45, 80, 133, 180, 200, 271, 359 }) do
		local r = math.rad(deg)
		local fx, fy = math.sin(r), -math.cos(r)
		local S = play({ any = true, serve = "none" }, at(deg, 5), 6)
		check(near(S.yaw, r, 1e-9) and near(S.speed, c.run_speed), deg .. " degrees: on the tick the stick is pushed he faces it and is at his pace")
		check(near(S.x, fx * c.run_speed / 60, 1e-9) and near(S.y, fy * c.run_speed / 60, 1e-9), deg .. " degrees: and has gone a tick of it")
		S = play({ any = true }, at(deg, 5), 60)
		local b = S.ball
		local ahead, aside = (b.x - S.x) * fx + (b.y - S.y) * fy, (b.x - S.x) * fy - (b.y - S.y) * fx
		check(S.own and near(aside, 0, 1e-9) and ahead >= T.carry - 1e-9 and ahead <= T.carry + T.push + 1e-9, deg .. " degrees: his ball is in front of him")
	end
	-- a stick swept round: he faces it every tick, at his one pace, the ball always at his front, prodded as on a straight run
	local touches, worst, pace = 0, 0, true
	play({ any = true }, at(function(S) return S.tick * 1.5 end, 5), 400, function(S)
		if S.tick > 6 then
			local r = math.rad((S.tick - 1) * 1.5)
			local fx, fy = math.sin(r), -math.cos(r)
			local b = S.ball
			worst = math.max(worst, math.abs((b.x - S.x) * fy - (b.y - S.y) * fx))
			pace = pace and near(S.speed, c.run_speed) and near(S.vx, fx * c.run_speed, 1e-9) and near(S.vy, fy * c.run_speed, 1e-9)
		end
		for _, e in ipairs(S.events) do
			touches = touches + (e.name == "touch" and 1 or 0)
		end
	end)
	check(pace, "a stick swept round: he goes the way it points on every tick, at his pace")
	check(worst < 1e-9, "and the ball is at his front all the way round")
	local strides = 395 * c.run_speed / 60 / T.stride
	check(math.abs(touches - strides) <= 1.5, ("and he prods it once a stride (%d in %.1f)"):format(touches, strides))
	-- a pass leaves the way he faces
	local S, events = play({ any = true }, at(110, 5, nil, function(S) return S.tick >= 40 and S.tick < 43 end), 50)
	local k
	for _, e in ipairs(events) do
		k = e.name == "kick" and e or k
	end
	local b = S.ball
	local r = math.rad(110)
	local along, across = b.vx * math.sin(r) - b.vy * math.cos(r), b.vx * -math.cos(r) - b.vy * math.sin(r)
	check(k ~= nil and along > 1 and math.abs(across) < 1e-6 * along, "a pass on the run at 110 degrees leaves at 110 degrees")
	-- The stick bends a kicked ball by its angle off the line of the kick, whatever line that
	-- is: not at all near it (ahead or back), more the further round, fully from 45 degrees.
	local function curl(face, stick)
		local S2 = play({ any = true, serve = "none" }, function(S)
			local a = math.rad(S.tick < 4 and face or stick)
			local on = S.tick < 2
			return { kick = S.tick >= 6 and S.tick < 9, mx = on and math.cos(a) or 0, my = on and math.sin(a) or 0 }
		end, 3)
		-- (a ball put at his feet where he now stands and faces)
		local r = S2.yaw
		S2.ball.x, S2.ball.y, S2.ball.z = S2.x + math.sin(r) * T.carry, S2.y - math.cos(r) * T.carry, R
		S2.ball.vx, S2.ball.vy, S2.ball.vz = 0, 0, 0
		for _ = 1, 40 do
			local a = math.rad(stick)
			local on = S2.tick >= 10 and S2.tick < 30 -- (from the tick after the strike: the whole of the time it can be bent in)
			kick.tick(S2, { kick = S2.tick >= 6 and S2.tick < 9, mx = on and math.cos(a) or 0, my = on and math.sin(a) or 0 })
		end
		return S2.kicks == 1 and S2.ball.at_curl / S2.c.curl_max or nil
	end
	for _, face in ipairs({ 0, 37, 45, 200 }) do
		local full = curl(face, face + 90)
		check(full ~= nil and near(full, 1, 1e-6), ("a kick at %d degrees: the stick square to its left bends it left, all it can"):format(face))
		check(near(curl(face, face - 90) or 0, -1, 1e-6), "and square to its right, right")
		check(curl(face, face + 10) == 0 and curl(face, face - 12) == 0 and curl(face, face + 172) == 0, "the stick near its line, ahead or back, does not bend it")
		local some = curl(face, face + 30)
		check(some ~= nil and some > 0.3 and some < 0.7, ("at 30 degrees off its line it bends it part of that (%.2f)"):format(some or 0))
		check(near(curl(face, face + 45) or 0, 1, 1e-6) and near(curl(face, face + 135) or 0, 1, 1e-6) and near(curl(face, face - 60) or 0, -1, 1e-6), "and from 45 degrees off it, all it can")
	end
end

print(("%d checks, %d failed"):format(checks, fails))
print(fails == 0 and "kick: all good" or ("kick: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
