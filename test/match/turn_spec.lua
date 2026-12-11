-- test/match/turn_spec.lua
-- THE BALL'S TURNING (this repo's; match/sim/turn.lua): the ball's spin about all three
-- axes is the match's own, it is what its flight and its contacts say it must be, and it
-- never moves the ball.
local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")
local util = require("match.sim.util")
local defaults = require("match.config.defaults")

local R = defaults.ball.radius
-- a pitch big enough for a ball a long way from anybody, nobody in goal
local OPEN = { pitch = { length = 1600, width = 1600 }, keeper = { active = 0 } }
local IDLE = { { mx = 0, my = 0, kick = false, through = false, reset = false } }
local X, Y = -300, 200

local function unit(b)
	return b.qx * b.qx + b.qy * b.qy + b.qz * b.qz + b.qw * b.qw
end

T.test("a new ball is not turning, and is turned no way at all", function()
	local b = S.world(OPEN).ball
	T.eq(b.wx, 0)
	T.eq(b.wy, 0)
	T.eq(b.wz, 0)
	T.eq(b.qw, 1)
	T.eq(unit(b), 1)
end)

T.test("on the grass the grass takes hold: it skids, then rolls, about the line across its way", function()
	for _, v in ipairs({ { 8, 0 }, { 0, -6 }, { 3, -4 }, { -5, 5 } }) do
		local st = S.world(OPEN)
		local b = st.ball
		S.shoot(st, X, Y, 0, v[1], v[2], 0, 0)
		T.eq(b.wx, 0, "put down, it is not turning")
		world.step(st, IDLE)
		local roll = math.sqrt(b.vx * b.vx + b.vy * b.vy) / R
		local w = math.sqrt(b.wx * b.wx + b.wy * b.wy)
		T.gt(w, 0, "the grass has begun to turn it")
		T.lt(w, roll, "and it is skidding still")
		-- (the grass turns it turn_grip rad/s faster each second: a fifth of a second is enough)
		for _ = 1, 14 do
			world.step(st, IDLE)
		end
		T.gt(b.vx * b.vx + b.vy * b.vy, 1, "still rolling")
		-- (a ball going +x turns about +y: (-vy, vx) / radius)
		T.near(b.wx, -b.vy / R, 1e-6, "rolling")
		T.near(b.wy, b.vx / R, 1e-6, "rolling")
		T.near(b.wz, 0, 1e-9)
		T.near(unit(b), 1, 1e-9, "turned, and still a turn")
		T.lt(b.qw, 1, "it has turned")
	end
end)

T.test("a ball that stops has stopped turning", function()
	local st = S.world(OPEN)
	local b = st.ball
	S.shoot(st, X, Y, 0, 4, 1, 0, 0)
	local stopped = false
	for _ = 1, 1500 do
		world.step(st, IDLE)
		if b.vx == 0 and b.vy == 0 and b.vz == 0 then
			stopped = true
			break
		end
	end
	T.ok(stopped)
	T.eq(b.wx, 0)
	T.eq(b.wy, 0)
	T.eq(b.wz, 0)
end)

T.test("its turning never moves the ball: with other numbers for it, the same flight, bounce by bounce", function()
	local other = util.deep_merge(OPEN, { ball = { turn_grip = 0, turn_skid = 1, turn_loft = 5, turn_bend = 0, turn_air = 3, turn_bounce = 0, turn_ground = 0, turn_scrub = 0 } })
	local a, b = S.world(OPEN), S.world(other)
	-- (lofted, with curl on it: it bends, comes down, bounces and rolls)
	S.shoot(a, X, Y, 0.3, 14, 5, 9, 20)
	S.shoot(b, X, Y, 0.3, 14, 5, 9, 20)
	local apart, bounced = false, false
	for t = 1, 400 do
		world.step(a, IDLE)
		world.step(b, IDLE)
		local p, q = a.ball, b.ball
		T.eq(q.x, p.x, "tick " .. t)
		T.eq(q.y, p.y)
		T.eq(q.z, p.z)
		T.eq(q.vx, p.vx)
		T.eq(q.vy, p.vy)
		T.eq(q.vz, p.vz)
		T.eq(q.spin, p.spin)
		apart = apart or q.wx ~= p.wx or q.wy ~= p.wy or q.wz ~= p.wz
		bounced = bounced or (t > 10 and p.z == 0)
	end
	T.ok(apart, "and it was turning another way all the while")
	T.ok(bounced, "down on the grass by the end")
end)

T.test("in the air it keeps its spin, and a curling ball spins the way it bends", function()
	local st = S.world(OPEN)
	local b = st.ball
	S.shoot(st, X, Y, 0.3, 16, 0, 10, 25)
	local up = 0
	for _ = 1, 30 do
		world.step(st, IDLE)
		up = math.max(up, b.z)
	end
	T.gt(b.z, 0.5, "in the air")
	T.gt(math.abs(b.wz), 1, "spinning about the upright as its line turns")
	T.le(math.sqrt(b.wx * b.wx + b.wy * b.wy + b.wz * b.wz), defaults.ball.turn_max * 1.75, "no more than a ball can spin")
	T.near(unit(b), 1, 1e-9)
end)

T.test("it is in the state: the same ball twice, and a copy mid-roll goes on the same", function()
	local function play()
		local st = S.world(OPEN)
		S.shoot(st, X, Y, 0.3, 14, 5, 9, 20)
		for _ = 1, 90 do
			world.step(st, IDLE)
		end
		return st
	end
	local a, b = play(), play()
	T.eq(world.hash(a), world.hash(b))
	T.eq(a.ball.qw, b.ball.qw)
	local copy = util.deep_copy(a)
	for _ = 1, 120 do
		world.step(a, IDLE)
		world.step(copy, IDLE)
	end
	T.eq(world.hash(copy), world.hash(a))
	T.eq(copy.ball.qx, a.ball.qx)
	T.eq(copy.ball.wy, a.ball.wy)
	-- and the hash knows a ball turned another way from the same ball
	local was = world.hash(a)
	a.ball.qx, a.ball.qw = a.ball.qw, a.ball.qx
	T.ok(world.hash(a) ~= was, "how it is turned is in the hash")
end)
