local T = require("test.harness")
local S = require("test.support")
local world = require("match.sim.world")
local trig = require("match.sim.trig")

local NAN = 0 / 0

T.test("no inputs, missing slots and missing fields are neutral", function()
	local st = S.world()
	T.eq(#st.pads, st.cfg.sim.slots)
	for _, inputs in ipairs({ false, {}, { {} }, { [2] = { kick = true } }, { "junk" }, "junk" }) do
		world.step(st, inputs or nil)
		local pad = st.pads[1]
		T.eq(pad.mx, 0)
		T.eq(pad.my, 0)
		T.eq(pad.dir, 0)
		T.eq(pad.kick, false)
		T.eq(pad.through, false)
		T.eq(pad.reset, false)
		T.eq(pad.kick_pressed, false)
		T.eq(pad.kick_ticks, 0)
	end
	T.eq(st.pads[2].kick, false, "released again")
end)

T.test("stick values are clamped and NaN or junk becomes 0", function()
	local st = S.world()
	world.step(st, { { mx = 5, my = -7 } })
	T.eq(st.pads[1].mx, 1)
	T.eq(st.pads[1].my, -1)
	T.eq(st.pads[1].dir, 8)
	world.step(st, { { mx = NAN, my = 1 } })
	T.eq(st.pads[1].mx, 0)
	T.eq(st.pads[1].dir, 3)
	world.step(st, { { mx = math.huge, my = -math.huge } })
	T.eq(st.pads[1].mx, 1)
	T.eq(st.pads[1].my, -1)
	world.step(st, { { mx = "1", my = true } })
	T.eq(st.pads[1].mx, 0)
	T.eq(st.pads[1].my, 0)
	T.eq(st.pads[1].dir, 0)
	local ok, why = S.check_plain(st)
	T.ok(ok, why)
end)

T.test("only a real boolean true counts as a held button", function()
	local st = S.world()
	world.step(st, { { kick = 1, through = "yes", reset = {} } })
	T.eq(st.pads[1].kick, false)
	T.eq(st.pads[1].through, false)
	T.eq(st.pads[1].reset, false)
	world.step(st, { { kick = true, through = true } })
	T.eq(st.pads[1].kick, true)
	T.eq(st.pads[1].through, true)
end)

T.test("keyboard, d-pad, analogue and touch sticks snap to the same 8 directions", function()
	local st = S.world()
	local dz = st.cfg.player.stick_deadzone
	local devices = {
		{ 1, 1 }, -- two keys
		{ 0.7071, 0.7071 }, -- analogue stick at 45 degrees
		{ 0.9, 0.6 }, -- sloppy thumb, still nearer the diagonal
		{ 0.3, 0.25 }, -- light touch-stick deflection
	}
	for _, d in ipairs(devices) do
		world.step(st, { { mx = d[1], my = d[2] } })
		T.eq(st.pads[1].dir, 2)
	end
	world.step(st, { { mx = 0.9, my = 0.3 } })
	T.eq(st.pads[1].dir, 1, "nearer the axis")
	world.step(st, { { mx = dz * 0.9, my = 0 } })
	T.eq(st.pads[1].dir, 0, "inside the deadzone")
	world.step(st, { { mx = -0.1, my = -1 } })
	T.eq(st.pads[1].dir, 7)
end)

T.test("the snapped direction changes on the very tick the stick changes", function()
	local st = S.world()
	local seq = { { 1, 0, 1 }, { 1, 0, 1 }, { -1, 0, 5 }, { 0, 1, 3 }, { 0, 0, 0 }, { -1, -1, 6 }, { 1, 0, 1 } }
	local prev = 0
	for _, s in ipairs(seq) do
		world.step(st, { { mx = s[1], my = s[2] } })
		T.eq(st.pads[1].dir, s[3])
		T.eq(st.pads[1].dir_prev, prev)
		local fx, fy = trig.dir_vec(st.pads[1].dir)
		if s[3] ~= 0 then
			T.eq(fx, trig.DIR_X[s[3]])
			T.eq(fy, trig.DIR_Y[s[3]])
		end
		prev = s[3]
	end
end)

T.test("kick press, hold and release edges, and the running hold count", function()
	local st = S.world()
	local pad = st.pads[1]
	world.step(st, { {} })
	T.eq(pad.kick_pressed, false)
	world.step(st, { { kick = true } })
	T.eq(pad.kick_pressed, true)
	T.eq(pad.kick_released, false)
	T.eq(pad.kick_ticks, 1)
	for i = 2, 7 do
		world.step(st, { { kick = true } })
		T.eq(pad.kick_pressed, false, "pressed is one tick only")
		T.eq(pad.kick_ticks, i)
	end
	world.step(st, { { kick = false } })
	T.eq(pad.kick, false)
	T.eq(pad.kick_released, true)
	T.eq(pad.kick_ticks, 0)
	world.step(st, { {} })
	T.eq(pad.kick_released, false, "released is one tick only")
	-- a one-tick tap
	world.step(st, { { kick = true } })
	T.eq(pad.kick_ticks, 1, "the count starts again with every press")
	world.step(st, {})
	T.eq(pad.kick_released, true)
	T.eq(pad.kick_ticks, 0)
	T.eq(pad.kick_last_ticks, nil, "no finished hold length is kept: nothing reads it")
end)

T.test("through edges, and slots are independent", function()
	local st = S.world()
	world.step(st, { { through = true }, { kick = true, mx = -1 } })
	T.eq(st.pads[1].through_pressed, true)
	T.eq(st.pads[1].kick, false)
	T.eq(st.pads[2].kick_pressed, true)
	T.eq(st.pads[2].dir, 5)
	T.eq(st.pads[1].dir, 0)
	world.step(st, { { through = true }, {} })
	T.eq(st.pads[1].through_pressed, false)
	T.eq(st.pads[1].through, true)
	T.eq(st.pads[2].kick_released, true)
	world.step(st, { {}, {} })
	T.eq(st.pads[1].through_released, true)
	world.step(st, {})
	T.eq(st.pads[1].through_released, false)
end)

T.test("Triangle (through) has no effect on the world in this milestone", function()
	local a, b = S.world(), S.world()
	for i = 1, 60 do
		world.step(a, { { through = (i % 7) < 3 } })
		world.step(b, {})
	end
	T.eq(world.hash(a.ball), world.hash(b.ball))
	T.eq(world.hash(a.players), world.hash(b.players))
	T.eq(world.hash(a.stats), world.hash(b.stats))
end)

T.test("the input frame is read, not kept or changed", function()
	local st = S.world()
	local frame = { { mx = 0.5, my = 2, kick = true, through = false, reset = false } }
	local before = world.hash(frame)
	world.step(st, frame)
	T.eq(world.hash(frame), before)
	local h = world.hash(st)
	frame[1].mx = -1
	frame[1].kick = false
	T.eq(world.hash(st), h, "state holds no reference to the frame")
end)
