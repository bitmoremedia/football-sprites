-- playground/doll/rig.lua against models/player_sculta/rig.py: every bone of every pose in
-- the same place, and the same lowest point. Run from the repo: luajit test/rig_spec.lua
-- (test/rig_fixtures.lua is written by tools/export_engine.py.)
package.path = "playground/?.lua;test/?.lua;" .. package.path

local rig = require("doll.rig")
local anim = require("doll.anim")
local poses = require("doll.poses")
local want = require("rig_fixtures")

local worst, checks, fails = 0, 0, 0
local function near(got, exp, what, tol)
	checks = checks + 1
	local d = math.abs(got - exp)
	worst = math.max(worst, d)
	if d > (tol or 1e-6) then
		fails = fails + 1
		print(("FAIL %s: got %.8f, want %.8f"):format(what, got, exp))
	end
end

for _, name in ipairs(poses.ORDER) do
	local p, w = poses.POSES[name], want[name]
	local B = rig.bones(p)
	for i, bone in ipairs(rig.BONES) do
		local b, e = B[i], w.bones[bone]
		for k = 1, 9 do
			near(b.R[k], e.R[k], name .. " " .. bone .. " R" .. k)
		end
		near(b.x, e.at[1], name .. " " .. bone .. " x")
		near(b.y, e.at[2], name .. " " .. bone .. " y")
		near(b.z, e.at[3], name .. " " .. bone .. " z")
	end
	local T = rig.transforms(p, false)
	near(rig.lowest(T) - p.root.lift, w.lowest, name .. " lowest")
	-- grounded: the lowest point is root.lift above the ground
	near(rig.lowest(rig.transforms(p)), p.root.lift, name .. " grounded")
	-- each turn is a rotation, and its quaternion is that rotation
	for i = 1, #T do
		local x, y, z, q = rig.quat(T[i].m)
		near(x * x + y * y + z * z + q * q, 1, name .. " quat length")
		near(1 - 2 * (y * y + z * z), T[i].m[1], name .. " quat m11")
		near(2 * (x * y - z * q), T[i].m[2], name .. " quat m12")
		near(2 * (y * z + x * q), T[i].m[8], name .. " quat m32")
	end
end

-- standing moves nothing
for i, t in ipairs(rig.transforms(rig.pose(), false)) do
	near(t.m[1] + t.m[5] + t.m[9], 3, "stand turn " .. i)
	near(math.abs(t.x) + math.abs(t.y) + math.abs(t.z), 0, "stand move " .. i)
end

-- in-betweens: the ends are the poses, a cycle passes through its keys
local a, b = poses.POSES.stand, poses.POSES.kick_2
near(anim.mix(a, b, 0).leg_r.flex, a.leg_r.flex, "mix 0")
near(anim.mix(a, b, 1).leg_r.flex, b.leg_r.flex, "mix 1")
near(anim.mix({ root = { yaw = 350 } }, { root = { yaw = 10 } }, 0.5).root.yaw, 360, "yaw the short way")
local keys = {}
for i, n in ipairs(poses.RUN) do
	keys[i] = poses.POSES[n]
end
for i = 1, #keys do
	near(anim.cycle(keys, (i - 1) / #keys).leg_l.flex, keys[i].leg_l.flex, "cycle key " .. i)
end

-- another body to try beside his own: it stands on the ground too, its legs are his, and his own comes back as it was
do
	local data = require("doll.rig_data")
	local stand = rig.pose()
	local ours = rig.transforms(stand)
	local own_low, own_neck = rig.lowest(rig.transforms(stand, false)), data.NECK[3]
	rig.body("golden")
	local T = rig.transforms(stand)
	near(rig.lowest(T), 0, "golden: stands on the ground")
	near(rig.lowest(rig.transforms(stand, false)), own_low, "golden: on the feet he had")
	checks = checks + 1
	if not (data.NECK[3] < own_neck - 0.01) then
		fails = fails + 1
		print("FAIL golden: the head sits lower on a shorter shirt")
	end
	for _, name in ipairs(poses.ORDER) do
		local t = rig.transforms(poses.POSES[name])
		near(rig.lowest(t), poses.POSES[name].root.lift or 0, "golden " .. name .. ": rests on the ground")
	end
	rig.body("ours")
	local back = rig.transforms(stand)
	for i = 1, #ours do
		near(back[i].z, ours[i].z, "his own body back: bone " .. i)
	end
	near(data.NECK[3], own_neck, "his own body back: the neck")
end

print(("%d checks, %d failed, largest difference %.2e"):format(checks, fails, worst))
os.exit(fails == 0 and 0 or 1)
