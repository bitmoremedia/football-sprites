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
	local miss, frames, low_ball, low_foot, bad, spell = 0, 0, 0, 0, 0, 0
	S.on_touch = function(St, k)
		-- at a touch the boot is under the ball: the ankle where the touch planned it
		local B = rig.bones(keepy.pose(St))
		local a = B[k.s == 1 and 13 or 14]
		local flat = math.sqrt((a.x - k.bx) ^ 2 + (a.y - k.by) ^ 2)
		local want = k.flick and (R + 0.045) or keepy.tune.instep
		local up = k.flick and 0 or (k.bz - R - a.z)
		miss = math.max(miss, math.abs(flat - want), math.abs(up))
	end
	local dt = 1 / 60
	for _ = 1, 60 * 240 do
		keepy.update(S, dt)
		local p = keepy.pose(S)
		frames = frames + 1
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
	print(("seed %d: %d touches in 4 minutes, %d drops, best spell %d, boot off the ball by at most %.1f mm, %d strained frames"):format(
		seed, S.touches, S.drops, S.best, miss * 1000, S.strained or 0))
	check(bad == 0, "a pose with a number that is not one")
	check(low_ball == 0, "the ball under the ground")
	check(low_foot == 0, "a foot under the ground (" .. low_foot .. " frames)")
	check(S.touches > 200, "too few touches")
	check(S.drops >= 1 and S.best >= 8, "no drop, or no spell worth the name")
	check(miss < 0.02, "the boot not where the ball is at a touch")
	check((S.strained or 0) < frames * 0.02, "a leg stretched past its reach too often")
end
print(fails == 0 and "keepy: all good" or ("keepy: " .. fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
