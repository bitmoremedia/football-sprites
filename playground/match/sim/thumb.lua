-- match/sim/thumb.lua
-- THE COMPUTER'S THUMB (this repo's, with ANY WAY; config fixture.any_way_cpu
-- and any_turn_cpu, any_back_cpu, any_flip_cpu, any_gap_cpu; the owner, 9 Dec
-- 2026, of the computer's men any way: "I'm still seeing jitter. Can we
-- throttle the computer's ability to change direction? to a similar limit
-- that I have on the manual controller? EG, if I spin my thumb around as wild
-- as I can on the direction control, I can't achieve the same jitter that I'm
-- seeing from the CPU. I obviously don't want to make the CPU player
-- sluggish, but, like for like, for a human player using a control stick
-- feels right and fair").
--
-- A brain writes a whole new stick every tick, and nothing stopped it from
-- pointing one way on one tick, another on the next and back on the third: no
-- thumb can do that. So while the computer's men run any way, the stick a
-- brain asks for one of its outfield men goes through a thumb first
-- (match/sim/control.lua, step 3), and the thumb can only do what a thumb
-- does:
--
--   1. IT TURNS ONLY SO FAST. A stick that is pushed turns toward the way
--      asked by any_turn_cpu degrees a tick at the most, so a turn is a curve.
--   2. IT CANNOT TURN STRAIGHT BACK. Having turned one way (2 degrees or more
--      in a tick), it does not turn the other way for any_back_cpu ticks: it
--      holds where it is.
--   3. A SHARP TURN GOES THROUGH THE MIDDLE. Asked for a way more than
--      any_flip_cpu degrees round from where it is, it lets go, and any_gap_cpu
--      ticks later pushes the new way straight (he slows for those ticks and
--      sets off again at once: a stop and a turn). Asked back to where it was
--      before then, it just pushes again. Not within any_back_cpu ticks of its
--      last such turn: then it goes round, by 1.
--   4. A CHANGE OF MIND TAKES A MOMENT. A way asked that is more than MIND
--      degrees from where the stick is (a new point, not the old one moving)
--      is not followed until it has been asked any_react_cpu ticks running:
--      until then the stick holds. So a change of mind that is taken back
--      within that is no move at all. A way within MIND degrees is followed
--      at once (by 1), and so is the first push of a stick that was let go.
--   5. LETTING GO IS AT ONCE, always (he has to be able to stop on a spot).
--      Pushing again within any_gap_cpu ticks of letting go is at once only
--      for the way it was on (within one tick's turn of it); any other way
--      waits the gap out. After the gap the stick is pushed any way at once: a
--      standing man sets off the way he means to go.
--
-- What does not go through it, and the thumb just follows (it is where the
-- stick is): a tick with a button down (the press tick's stick is the kick's
-- aim, and a hold's), while his kick's swing is open or its ball is still his
-- to bend (the stick is the curl), in a header, a volley or a slide, and every
-- stick that is not a brain's own (a person's, the match's run to a pass, a
-- restart's, a keeper's). With any_way_cpu or any_turn_cpu 0 there is no
-- thumb and no trace of one in the state.
-- Nor THE MAN A PASS IS FOR, while it is on its way to him (fixture pass_by,
-- pass_to; the owner, 11 Dec 2026, of a replay note: "Why did this
-- throughball get to no one even tho there were two players ahead of him?").
-- A tap's man is run to it by the match, and that stick never came here; but
-- the man a low through ball or a cross is for is run to its point by his
-- brain (brains/a/go.lua), and the ball was weighted for a man who turns to
-- that point at once (match/sim/through.lua WHERE AND HOW HARD: "turning at
-- once"; he is told it is his as it is struck). Through the thumb he held
-- his old run for any_react_cpu ticks and then came round in a curve: in
-- that replay the ball, struck as hard as it goes to a point 10 m off his
-- run, crossed 2 m in front of him, and ran on to the goal line. He turns
-- for his ball at once now, as the ball was weighed; the thumb follows.
--
-- State, on the pad (state.pads[slot]; absent until a thumb has pushed it):
--   th_x, th_y   the unit way the stick was last pushed
--   th_off       ticks it has been let go (0 = it was pushed last tick)
--   th_s         the side it last turned to (+1 left, -1 right, 0 none yet)
--   th_w         ticks since that turn
--   th_f         ticks since it last went through the middle
--   th_n         ticks running the way asked has been more than MIND degrees
--                from where it is (4)
-- Ages stop counting at AGED.

local trig = require("match.sim.trig")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local AGED = 600
local SMALL = 2 -- degrees: a turn of less in a tick is following, not turning (rule 2)
local MIND = 25 -- degrees: a way asked further than this from where the stick is is a change of mind (rule 4)

local function whole(v, least)
	if type(v) ~= "number" or v ~= v then
		return least
	end
	v = floor(v)
	if v < least then
		return least
	end
	return v
end

--- Forget the thumb of this pad.
function M.clear(pad)
	pad.th_x, pad.th_y, pad.th_off, pad.th_s, pad.th_w, pad.th_f, pad.th_n = nil, nil, nil, nil, nil, nil, nil
end

local function aged(v)
	v = (v or AGED) + 1
	if v > AGED then
		v = AGED
	end
	return v
end

--- Is there a thumb in this match (the computer's men any way, and a turn rate)?
function M.on(cfg)
	local fx = cfg.fixture
	local turn = fx.any_turn_cpu
	return whole(fx.any_way_cpu or 0, 0) >= 1 and type(turn) == "number" and turn > 0
end

--- Does this frame of player p's go through the thumb (see the header)?
function M.takes(state, p, f)
	if f.kick == true or f.through == true then
		return false
	end
	-- THE MAN A PASS IS FOR (see the header): while it is on its way to him
	local fx = state.fixture
	if fx ~= nil and fx.pass_by ~= 0 and fx.pass_to == p.id then
		return false
	end
	local b = state.ball
	if p.swing_ticks > 0 or (b.at_player == p.id and b.at_ticks > 0) then
		return false
	end
	return p.role == "outfield" and p.head == nil and p.slide == nil
end

--- The thumb follows a stick that did not go through it (f nil = let go).
function M.follow(pad, f, deadzone)
	pad.th_w, pad.th_f = aged(pad.th_w), aged(pad.th_f)
	local mx, my = 0, 0
	if f ~= nil then
		mx, my = f.mx or 0, f.my or 0
	end
	local l2 = mx * mx + my * my
	if l2 > deadzone * deadzone and l2 > 0 then
		local l = sqrt(l2)
		pad.th_x, pad.th_y, pad.th_off, pad.th_n = mx / l, my / l, 0, 0
	elseif pad.th_x ~= nil then
		pad.th_off = aged(pad.th_off)
	end
end

--- One tick of the thumb on pad `pad`: the stick the brain asks (frame f, no
-- button down) is rewritten in place as the thumb can push it.
function M.step(state, pad, f, deadzone)
	local fx = state.cfg.fixture
	local mx, my = f.mx or 0, f.my or 0
	local l2 = mx * mx + my * my
	if not (l2 > deadzone * deadzone and l2 > 0) or pad.th_x == nil then
		M.follow(pad, f, deadzone) -- (5: letting go is at once; and its first push)
		pad.th_s = pad.th_s or 0
		return
	end
	pad.th_w, pad.th_f = aged(pad.th_w), aged(pad.th_f)
	local l = sqrt(l2)
	local ux, uy = mx / l, my / l
	local hx, hy = pad.th_x, pad.th_y
	local off = pad.th_off
	local gap = whole(fx.any_gap_cpu, 0)
	local back = whole(fx.any_back_cpu, 0)
	local dot = hx * ux + hy * uy
	local side = 1 -- (the way asked is to the left of where it is; dead behind counts as left)
	if hx * uy - hy * ux < 0 then
		side = -1
	end
	if off > 0 and off >= gap then
		-- 5: let go for the gap: it is pushed any way at once
		if dot < 0 then
			pad.th_f = 0
		end
		pad.th_x, pad.th_y, pad.th_off, pad.th_s, pad.th_n = ux, uy, 0, 0, 0
		f.mx, f.my = ux, uy
		return
	end
	local sn, cs = trig.sincos_deg(fx.any_turn_cpu)
	-- 4: a change of mind takes a moment
	local _, mind = trig.sincos_deg(MIND)
	if dot < mind then
		local n = aged(pad.th_n or 0)
		pad.th_n = n
		if n <= whole(fx.any_react_cpu, 0) then
			if off > 0 then
				pad.th_off = aged(off)
				f.mx, f.my = 0, 0
			else
				f.mx, f.my = hx, hy
			end
			return
		end
	else
		pad.th_n = 0
	end
	if dot >= cs then
		-- within a tick's turn of where it is
		local _, small = trig.sincos_deg(SMALL)
		if dot < small then
			if pad.th_s == -side and pad.th_w < back then
				f.mx, f.my = hx, hy -- 2: it holds
				pad.th_off = 0
				return
			end
			pad.th_s, pad.th_w = side, 0
		end
		pad.th_x, pad.th_y, pad.th_off = ux, uy, 0
		f.mx, f.my = ux, uy
		return
	end
	if off > 0 then
		-- 5: let go, and asked another way before the gap is out: it waits
		pad.th_off = aged(off)
		f.mx, f.my = 0, 0
		return
	end
	local _, flip = trig.sincos_deg(fx.any_flip_cpu or 180)
	if gap > 0 and dot < flip and pad.th_f >= back then
		-- 3: a sharp turn goes through the middle
		pad.th_off = 1
		f.mx, f.my = 0, 0
		return
	end
	if pad.th_s == -side and pad.th_w < back then
		f.mx, f.my = hx, hy -- 2: it holds
		return
	end
	-- 1: it turns only so fast
	local nx, ny = hx * cs - side * hy * sn, hy * cs + side * hx * sn
	local nl = sqrt(nx * nx + ny * ny)
	nx, ny = nx / nl, ny / nl
	pad.th_x, pad.th_y, pad.th_s, pad.th_w = nx, ny, side, 0
	f.mx, f.my = nx, ny
end

return M
