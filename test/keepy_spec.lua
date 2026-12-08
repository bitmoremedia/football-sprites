-- playground/play/keepy.lua: minutes of keepie-uppies under luajit, checked for sense.
-- Run from the repo: luajit test/keepy_spec.lua
package.path = "playground/?.lua;" .. package.path

local rig = require("doll.rig")
local data = require("doll.rig_data")
local keepy = require("play.keepy")

local R = data.ball.radius
local fails = 0
local function check(ok, what)
	if not ok then
		fails = fails + 1
		print("FAIL " .. what)
	end
end

for seed = 1, 6 do
	local S = keepy.new(seed)
	local miss, frames, low_ball, low_foot, bad, spell, head_miss, knee_miss = 0, 0, 0, 0, 0, 0, 0, 0
	S.on_touch = function(St, k)
		if k.head or k.knee then
			-- at a header the top of his head is under the ball; at a knee, the ball sits on that knee
			local x, y, z
			if k.head then
				x, y, z = keepy.top(keepy.pose(St), 2)
				z = z + R
			else
				x, y, z = keepy.on_knee(keepy.pose(St), k.s)
			end
			local off = math.sqrt((x - k.bx) ^ 2 + (y - k.by) ^ 2 + (z - k.bz) ^ 2)
			if k.head then
				head_miss = math.max(head_miss, off)
			else
				knee_miss = math.max(knee_miss, off)
			end
			return
		end
		-- at a touch the boot is under the ball: the ankle where the touch planned it
		local B = rig.bones(keepy.pose(St))
		local a = B[k.s == 1 and 13 or 14]
		local flat = math.sqrt((a.x - k.bx) ^ 2 + (a.y - k.by) ^ 2)
		local want = k.flick and (R + 0.045) or keepy.tune.instep
		local up = k.flick and 0 or (k.bz - R - a.z)
		miss = math.max(miss, math.abs(flat - want), math.abs(up))
	end
	local dt = 1 / 60
	local inside = 0
	for _ = 1, 60 * 240 do
		keepy.update(S, dt)
		local p = keepy.pose(S)
		frames = frames + 1
		-- a ball he is keeping up goes round his head and not through it (his head as a ball)
		if S.next or (S.kick and not S.kick.struck and not S.kick.flick) then
			local t = rig.transforms(p, false)[2]
			local x, y, z = rig.mulv(t.m, 0, -0.011, 0.862)
			local b = S.ball
			local far = math.sqrt((b.x - x - t.x) ^ 2 + (b.y - y - t.y) ^ 2 + (b.z - z - t.z) ^ 2)
			inside = math.max(inside, 0.125 + R - far)
		end
		for _, part in pairs(p) do
			for _, v in pairs(part) do
				if v ~= v or math.abs(v) > 1e4 then
					bad = bad + 1
				end
			end
		end
		if S.ball.z < R - 1e-6 then
			low_ball = low_ball + 1
		end
		local B = rig.bones(p)
		if B[13].z < keepy.tune.ankle_z - 0.004 or B[14].z < keepy.tune.ankle_z - 0.004 then
			low_foot = low_foot + 1
		end
		spell = math.max(spell, S.count)
	end
	print(("seed %d: %d touches in 4 minutes (%d headers, %d knees), %d drops, best spell %d; off the ball by at most: boot %.1f mm, head %.1f mm, knee %.1f mm; the ball at most %.0f mm into his head; %d strained frames"):format(
		seed, S.touches, S.headers, S.kneed, S.drops, S.best, miss * 1000, head_miss * 1000, knee_miss * 1000, inside * 1000, S.strained or 0))
	check(bad == 0, "a pose with a number that is not one")
	check(low_ball == 0, "the ball under the ground")
	check(low_foot == 0, "a foot under the ground (" .. low_foot .. " frames)")
	check(S.touches > 200, "too few touches")
	check(S.drops >= 1 and S.best >= 8, "no drop, or no spell worth the name")
	check(miss < 0.02, "the boot not where the ball is at a touch")
	check(S.headers > 15 and S.kneed > 15, "too few headers or knees")
	check(head_miss < 0.005, "the head not under the ball at a header")
	check(knee_miss < 0.005, "the knee not under the ball at a knee")
	check(inside < 0.05, "the ball through his head")
	check((S.strained or 0) < frames * 0.02, "a leg stretched past its reach too often")
end
print(fails == 0 and "keepy: all good" or ("keepy: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
