-- Moving between poses. Plain Lua, no engine calls.
--
-- A pose is a table of joint angles (doll/rig.lua), so the in-between of two poses is the
-- in-between of their angles: nothing here knows about the mesh.
local M = {}

local floor = math.floor

function M.copy(p)
	local out = {}
	for part, t in pairs(p) do
		local c = {}
		for k, v in pairs(t) do
			c[k] = v
		end
		out[part] = c
	end
	return out
end

--- Slow out of a pose and slow into the next: u from 0 to 1
function M.ease(u)
	u = u < 0 and 0 or (u > 1 and 1 or u)
	return u * u * (3 - 2 * u)
end

--- The pose a fraction u of the way from a to b, written into out (or a new table).
-- Every angle goes the direct way, except the root's yaw, which turns the short way round.
function M.mix(a, b, u, out)
	out = out or {}
	for part, ta in pairs(a) do
		local tb, to = b[part], out[part] or {}
		for k, v in pairs(ta) do
			local w = tb[k] or 0
			if part == "root" and k == "yaw" then
				to[k] = v + ((w - v + 180) % 360 - 180) * u
			else
				to[k] = v + (w - v) * u
			end
		end
		out[part] = to
	end
	return out
end

--- A closed cycle through keys (a list of poses, evenly spaced in time): the pose at
-- phase (0 to 1, wrapping), on a smooth curve through every key (Catmull-Rom).
function M.cycle(keys, phase, out)
	out = out or {}
	local n = #keys
	local f = (phase % 1) * n
	local i = floor(f)
	local u = f - i
	local k0, k1, k2, k3 = keys[(i - 1) % n + 1], keys[i % n + 1], keys[(i + 1) % n + 1], keys[(i + 2) % n + 1]
	local u2, u3 = u * u, u * u * u
	for part, t1 in pairs(k1) do
		local to = out[part] or {}
		for k, p1 in pairs(t1) do
			local p0, p2, p3 = k0[part][k], k2[part][k], k3[part][k]
			to[k] = 0.5 * (2 * p1 + (p2 - p0) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 + (3 * p1 - p0 - 3 * p2 + p3) * u3)
		end
		out[part] = to
	end
	return out
end

--- The key a cycle shows at phase when it steps from key to key instead (1 to #keys)
function M.step(keys, phase)
	return floor((phase % 1) * #keys) + 1
end

return M
