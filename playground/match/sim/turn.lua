-- match/sim/turn.lua
-- THE BALL'S TURNING (10 Dec 2026; the owner: "the ball spin throughout the game, it's very
-- basic right now. needs a from scratch rebuild"). Until now the match knew one number of
-- the ball's spin (ball.spin: the curl that bends it), and the turning that was drawn was
-- made up in the drawing: rolling on the grass, and in the air whatever it left the grass
-- with. Now the ball has all of its turning, and it is the match's: in its state, in a
-- snapshot and so in a replay, the same every time.
--
-- State (state.ball):
--   wx, wy, wz      rad/s, how it is turning, about the pitch's x, y and up. A ball rolling
--                   toward +x turns about +y: (-vy, vx) / radius.
--   qx, qy, qz, qw  how it is turned (a quaternion; the pitch's axes).
--
-- ONE WAY. The ball's turning never moves the ball: its flight, its bounces and its curl
-- are the match's as they were (ball.lua, kick.lua), and nothing here is read by them.
-- Instead its turning is what its flight and its contacts say it must be, so that the
-- spin that is seen is the reason for what the ball is seen to do:
--   * STRUCK (a kick, a header, a throw, a cross; a dead ball played): it leaves with the
--     strike's spin. Along the grass it skids: turn_skid of what rolling would be (or the
--     roll it already had that way, if that is more). Lofted,
--     it has backspin by how steeply it climbs (turn_loft); a shot on a flight plan has a
--     driven ball's backspin (turn_plan), a chip has a lot (turn_chip), a dipping free
--     kick has topspin from the start (turn_dip). A header has turn_head of that.
--   * IN THE AIR it keeps its spin, losing turn_air of it a second. A ball whose line is
--     turning is spinning that way: turn_bend rad/s for each rad/s its line turns, no more
--     than turn_max (the curl a kicker's stick gives it, and a free kick's bend: whatever
--     turns it). A ball with lift is spinning back, and one in the dip of a free kick
--     forward. It gets up to those at turn_ease a second and then keeps what it has.
--   * ON THE GRASS the grass takes hold: its turning closes on rolling by turn_grip rad/s
--     each second, so a struck ball skids and then rolls, and a ball that stops has stopped
--     turning. At a man's feet his touches take hold of it as well (turn_feet times as
--     fast), so it rolls the way he takes it. Spin about the upright is rubbed off
--     (turn_ground a second, and turn_scrub rad/s each second).
--   * A BOUNCE grips it: turn_bounce of the way to rolling at the pace it leaves with, so
--     a ball that lands spinning back leaves rolling forward.
--   * A KNOCK (a post, the bar, a wall, a net from outside, a keeper's hands, a body):
--     turn_knock of the way to rolling over what it met (found from the way its pace
--     changed), and it keeps turn_twist of its spin about the line of the knock.
--   * IN A NET the net has it: its turning closes on turn_net_roll of rolling over the
--     panel it lies in, at turn_net a second (on the grass in a net, the grass has it).
--   * HELD (a keeper's hands; dead under a taker) it stops turning (turn_hold a second).
--
-- Only + - * / and sqrt are used, so it is the same on every machine.
-- The ball never uses the PRNG, and nor does this.

local M = {}

local sqrt = math.sqrt
local ceil = math.ceil

local STRIKES = { kick = true, head = true, throw = true, cross = true }
local KNOCKS = { post = true, net = true, wall = true, save = true }

--- A new ball's turning: none, and turned no way at all.
function M.init(b)
	b.wx, b.wy, b.wz = 0, 0, 0
	b.qx, b.qy, b.qz, b.qw = 0, 0, 0, 1
	return b
end

--- The ball has been put down somewhere (ball.place): it is not turning.
function M.placed(b)
	b.wx, b.wy, b.wz = 0, 0, 0
end

local function clamp(v, lo, hi)
	return (v < lo) and lo or ((v > hi) and hi or v)
end

-- The parts of (wx, wy, wz) across n close on rolling over a surface whose normal is n
-- (out of it, to the ball's middle) at the pace (vx, vy, vz), by `share`; the part about n
-- is kept by `twist`.
local function onto(wx, wy, wz, nx, ny, nz, vx, vy, vz, r, share, twist)
	local wn = wx * nx + wy * ny + wz * nz
	local tx, ty, tz = wx - wn * nx, wy - wn * ny, wz - wn * nz
	local rx, ry, rz = (ny * vz - nz * vy) / r, (nz * vx - nx * vz) / r, (nx * vy - ny * vx) / r
	tx, ty, tz = tx + (rx - tx) * share, ty + (ry - ty) * share, tz + (rz - tz) * share
	wn = wn * twist
	return tx + wn * nx, ty + wn * ny, tz + wn * nz
end

--- One tick of the ball's turning, after everything else has had the ball (world.step).
-- (v0x, v0y, v0z): its pace as the tick began; (v1x, v1y, v1z): as ball.step began, after
-- the men and the keepers had it; held0: ball.held_by as the tick began.
function M.step(state, v0x, v0y, v0z, v1x, v1y, v1z, held0)
	local b = state.ball
	local bc = state.cfg.ball
	local dt = state.dt
	local r = bc.radius
	if b.qw == nil then
		M.init(b) -- (a ball from before it had any)
	end
	local wx, wy, wz = b.wx, b.wy, b.wz
	local vx, vy, vz = b.vx, b.vy, b.vz
	local vh = sqrt(vx * vx + vy * vy)
	local sp = sqrt(vh * vh + vz * vz)
	local most = bc.turn_max

	-- what happened to it this tick
	local struck, header, bounced, knocked = false, false, false, false
	local ev = state.events
	for i = 1, #ev do
		local t = ev[i].type
		if STRIKES[t] then
			struck = true
			header = header or t == "head"
		elseif t == "bounce" then
			bounced = true
		elseif KNOCKS[t] then
			knocked = true
		end
	end
	local px, py, pz = v1x - v0x, v1y - v0y, v1z - v0z -- (what the men did to its pace)
	local played = sqrt(px * px + py * py + pz * pz)
	struck = (struck and played > 0.5) or (held0 ~= 0 and b.held_by == 0 and sp > 1)
	local grassed = b.z <= 0 and vz == 0
	local free = true -- (flying or rolling on untouched: its line says how it spins)

	if b.held_by ~= 0 then
		local keep = clamp(1 - bc.turn_hold * dt, 0, 1)
		wx, wy, wz = wx * keep, wy * keep, wz * keep
		free = false
	elseif struck and b.owner == 0 then
		free = false
		if vh < 0.5 then
			wx, wy, wz = 0, 0, 0 -- (straight up or down, or stopped: no way to say)
		else
			local hx, hy = -vy / vh, vx / vh -- (about this it rolls forward)
			local s
			if b.fly_dn ~= nil then
				s = bc.turn_dip
			elseif b.chip_t ~= nil and b.fly_n > 0 then
				s = -bc.turn_chip
			elseif b.fly_n > 0 then
				s = -bc.turn_plan
			elseif grassed then
				-- (struck through its middle it keeps the roll it had, that way: no less than the skid's share, no more than rolling)
				s = clamp(wx * hx + wy * hy, bc.turn_skid * vh / r, vh / r)
			elseif vz > 0 then
				s = -clamp(bc.turn_loft * vz / r + b.lift * bc.turn_bend / sp, 0, most)
			else
				s = 0
			end
			if header then
				s = s * bc.turn_head
			end
			wx, wy, wz = hx * s, hy * s, 0
		end
	else
		-- a knock from a man (a keeper's hands, a body in its way): by the way its pace changed
		if played > 1.5 and b.owner == 0 then
			free = false
			wx, wy, wz = onto(wx, wy, wz, px / played, py / played, pz / played, v1x, v1y, v1z, r, bc.turn_knock, bc.turn_twist)
		end
		if b.owner ~= 0 or knocked then
			free = false
		end
		if bounced then
			free = false
			local share = bc.turn_bounce
			wx, wy = wx + (-vy / r - wx) * share, wy + (vx / r - wy) * share
			wz = wz * clamp(1 - bc.bounce_spin_loss, 0, 1)
		elseif knocked and b.net_held == 0 then -- (a net's pocket is not a knock: it has the ball, below)
			free = false
			-- (what ball.step did to its pace, less what gravity did)
			local kx, ky, kz = vx - v1x, vy - v1y, vz - v1z + bc.gravity * dt
			local k = sqrt(kx * kx + ky * ky + kz * kz)
			if k > 3 then
				wx, wy, wz = onto(wx, wy, wz, kx / k, ky / k, kz / k, vx, vy, vz, r, bc.turn_knock, bc.turn_twist)
			end
		end

		if b.net_held ~= 0 and b.net_goal ~= 0 and not grassed then
			-- in a net's pocket: it rolls over the panel as it slides, and the net has the rest
			free = false
			local g = state.geom.goals[b.net_goal]
			local nx, ny, nz = 0, 0, 0
			local panel = b.net_panel
			if panel == 1 then
				nx = -g.side
			elseif panel == 2 then
				ny = 1
			elseif panel == 3 then
				ny = -1
			else
				nz = -1
			end
			local share = clamp(bc.turn_net * dt, 0, 1)
			local roll = bc.turn_net_roll
			wx, wy, wz = onto(wx, wy, wz, nx, ny, nz, vx * roll, vy * roll, vz * roll, r, share, 1 - share)
		elseif grassed then
			-- the grass takes hold of it
			local dx, dy = -vy / r - wx, vx / r - wy
			local d = sqrt(dx * dx + dy * dy)
			local step = bc.turn_grip * dt * ((b.owner ~= 0) and bc.turn_feet or 1) -- (at a man's feet his touches have it too)
			if d <= step then
				wx, wy = -vy / r, vx / r
			else
				wx, wy = wx + dx / d * step, wy + dy / d * step
			end
			local rub = bc.turn_scrub * dt
			wz = wz * clamp(1 - bc.turn_ground * dt, 0, 1)
			wz = (wz > rub) and (wz - rub) or ((wz < -rub) and (wz + rub) or 0)
		else
			-- in the air it keeps what it has
			local keep = clamp(1 - bc.turn_air * dt, 0, 1)
			wx, wy, wz = wx * keep, wy * keep, wz * keep
			if free and vh > 0.5 then
				-- lift is backspin, and the dip of a free kick is topspin
				local s = 0
				if b.fly_dn ~= nil then
					if b.fly_n - 1 > b.fly_up + b.fly_hang then
						s = bc.turn_dip
					end
				elseif b.lift > 0.5 then
					s = -clamp(b.lift * bc.turn_bend / sp, 0, most)
				end
				if s ~= 0 then
					local hx, hy = -vy / vh, vx / vh
					local c = wx * hx + wy * hy
					if (s < 0 and c > s) or (s > 0 and c < s) then
						local d = (s - c) * clamp(bc.turn_ease * dt, 0, 1)
						wx, wy = wx + hx * d, wy + hy * d
					end
				end
			end
		end

		-- a ball whose line is turning is spinning that way
		if free then
			local v0h = sqrt(v0x * v0x + v0y * v0y)
			if v0h > 3 and vh > 3 then
				local bend = (v0x * vy - v0y * vx) / (v0h * vh) / dt -- (rad/s, + = to its left)
				local s = clamp(bc.turn_bend * bend, -most, most)
				if (s > 1 and wz < s) or (s < -1 and wz > s) then
					wz = wz + (s - wz) * clamp(bc.turn_ease * dt, 0, 1)
				end
			end
		end
	end

	-- KEEPIE-UPPIES (dribble.lua): the foot that comes up under it sets it spinning
	-- back toward him, each touch
	if b.owner ~= 0 then
		local o = state.players[b.owner]
		if o ~= nil and o.id == b.owner and (o.jug or 0) > 0 and o.jug_tick == state.tick then
			local s = bc.turn_juggle or 0
			wx, wy, wz = o.fy * s, -o.fx * s, wz * 0.5
		end
	end

	-- (nothing mad, whatever was handed in)
	local w = sqrt(wx * wx + wy * wy + wz * wz)
	if not (w < 400) then
		if w ~= w or w == math.huge then
			wx, wy, wz, w = 0, 0, 0, 0
		else
			wx, wy, wz, w = wx * 400 / w, wy * 400 / w, wz * 400 / w, 400
		end
	end
	b.wx, b.wy, b.wz = wx, wy, wz

	-- turned on by that, in steps of no more than a quarter of a radian (each exactly a
	-- turn about that axis, of 2 atan(angle / 2): within a part in 190 of the angle)
	if w > 1e-9 then
		local n = ceil(w * dt / 0.25)
		local h = dt / n / 2
		local ax, ay, az = wx * h, wy * h, wz * h
		local qx, qy, qz, qw = b.qx, b.qy, b.qz, b.qw
		for _ = 1, n do
			local x = qx + ax * qw + ay * qz - az * qy
			local y = qy - ax * qz + ay * qw + az * qx
			local z = qz + ax * qy - ay * qx + az * qw
			local ww = qw - ax * qx - ay * qy - az * qz
			qx, qy, qz, qw = x, y, z, ww
		end
		local len = sqrt(qx * qx + qy * qy + qz * qz + qw * qw)
		if len > 0 and len == len and len ~= math.huge then
			b.qx, b.qy, b.qz, b.qw = qx / len, qy / len, qz / len, qw / len
		else
			b.qx, b.qy, b.qz, b.qw = 0, 0, 0, 1
		end
	end
end

--- The whole of how it is turning, rad/s: its turning about the upright is wz, the spin
-- that is seen (ball.spin is the curl that bends it, and its own).
function M.rate(b)
	local wx, wy, wz = b.wx or 0, b.wy or 0, b.wz or 0
	return sqrt(wx * wx + wy * wy + wz * wz)
end

return M
