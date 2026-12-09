-- Plan 41: after his goal the scorer runs back to the halfway line on his
-- own and stops there; the respawn waits for him and gives him the stick.
local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")
local ball = require("match.sim.ball")

-- A world with the attacker at (px, py) and a shot by him (or by nobody,
-- who = 0) already on its way into the far corner of goal gi from 10 m.
local function shot(px, py, gi, who)
	local st = S.world()
	local p = st.players[1]
	p.x, p.y = px, py
	local line = st.geom.half_length * (gi == 2 and 1 or -1)
	local bx = line - (gi == 2 and 10 or -10)
	ball.place(st.ball, bx, 0, 0)
	local dx, dy = line - bx, 3.2
	local len = math.sqrt(dx * dx + dy * dy)
	ball.launch(st.ball, dx / len * 31, dy / len * 31, 0, 0, who)
	st.ball.at_ticks = 0
	return st, p
end

T.test("run_back is part of the state: a snapshot with it damaged is refused", function()
	local st = S.world()
	T.eq(st.players[1].run_back, 0)
	T.ok(world.check(world.snapshot(st)))
	local snap = world.snapshot(st)
	snap.players[1].run_back = nil
	T.no(world.check(snap))
end)
