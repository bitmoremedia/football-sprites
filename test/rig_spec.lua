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

-- WRITTEN INTO LISTS THAT ARE KEPT (bones' and transforms' `out`): the very same numbers
-- as made new, pose after pose into the same lists; his legs alone, the same as his legs
-- of all of him; and one bone's lowest point (low_of), the same as asking every point.
do
	local KB, KL, KT = {}, {}, {}
	local function same(got, exp, what)
		checks = checks + 1
		if got ~= exp then
			fails = fails + 1
			print(("FAIL %s: got %.17g, want %.17g"):format(what, got, exp))
		end
	end
	local data = require("doll.rig_data")
	for round = 1, 2 do
		for _, name in ipairs(poses.ORDER) do
			local p = poses.POSES[name]
			local B, K, L = rig.bones(p), rig.bones(p, KB), rig.bones(p, KL, true)
			same(K, KB, name .. " bones: into the list given")
			for i = 1, #B do
				for k = 1, 9 do
					same(K[i].R[k], B[i].R[k], name .. " kept bone " .. i .. " R" .. k)
				end
				same(K[i].x, B[i].x, name .. " kept bone x") same(K[i].y, B[i].y, name .. " kept bone y") same(K[i].z, B[i].z, name .. " kept bone z")
				if i == 1 or i >= 9 then
					for k = 1, 9 do
						same(L[i].R[k], B[i].R[k], name .. " legs' bone " .. i .. " R" .. k)
					end
					same(L[i].x, B[i].x, name .. " legs' bone x") same(L[i].y, B[i].y, name .. " legs' bone y") same(L[i].z, B[i].z, name .. " legs' bone z")
				end
			end
			for _, ground in ipairs({ false, true }) do
				local T, K2 = rig.transforms(p, ground), rig.transforms(p, ground, KT)
				same(K2, KT, name .. " transforms: into the list given")
				same(K2.drop, T.drop, name .. " kept drop")
				for i = 1, #T do
					for k = 1, 9 do
						same(K2[i].m[k], T[i].m[k], name .. " kept move " .. i .. " m" .. k)
					end
					same(K2[i].x, T[i].x, name .. " kept move x") same(K2[i].y, T[i].y, name .. " kept move y") same(K2[i].z, T[i].z, name .. " kept move z")
				end
			end
			local T = rig.transforms(p, false)
			for i = 1, #T do
				local t, low = T[i], math.huge
				for _, q in ipairs(data.probes[rig.BONES[i]]) do
					low = math.min(low, t.m[7] * q[1] + t.m[8] * q[2] + t.m[9] * q[3] + t.z)
				end
				same(rig.low_of(B, i), low, name .. " low_of bone " .. i)
				-- only what is lower than a height: the same when there is something, the height when not
				for _, d in ipairs({ -0.03, 0.002, 0.05 }) do
					same(rig.low_of(B, i, low + d), math.min(low, low + d), name .. " low_of bone " .. i .. " below " .. d)
				end
			end
		end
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

print(("%d checks, %d failed, largest difference %.2e"):format(checks, fails, worst))
os.exit(fails == 0 and 0 or 1)
