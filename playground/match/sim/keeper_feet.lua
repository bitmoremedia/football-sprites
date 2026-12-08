-- match/sim/keeper_feet.lua
-- THE KEEPER'S PAD WHILE HE PLAYS THE BALL WITH HIS FEET (plan 82 B;
-- match/sim/back_pass.lua). A keeper is driven by keeper.lua, never by a
-- brain. While a ball a team-mate kicked to him is not his to handle he is
-- an outfield man for it, moved and kicking by his pad, and control.lua
-- fills that pad from here (unless a person drives him):
--
--   * NOT YET HIS (the ball is on its way to him, or loose): THE MAN IT IS
--     FOR's frame (match/sim/receive.lua): he waits for it on its line or
--     comes to meet it, and gathers it with his feet.
--   * AT HIS FEET, on a side a person plays for: nothing pressed, stick let
--     go (he waits for the person, who is given him the tick he has it:
--     fixture.lua SWITCHING; plan 82 A's rule: a man of a person's side
--     never plays the ball by himself).
--   * AT HIS FEET, the computer's keeper (no person on his side): once the
--     ball is settled at his feet (dribble.lua: ctl_ticks 0) and perception
--     has judged his 8 lines (perceive.lua THE CARRIER'S 8 LINES, which a
--     keeper with the ball at his feet has too), he chooses ONCE and plays
--     it through the pad exactly as a man presses it (the stick along the
--     way and the button down on the same tick, then up):
--       - A FREE MAN: of the ways that are not back toward his own goal
--         line (square or forward), the taps that go to a team-mate who
--         takes it himself (lto = lm, not the man who gave him this ball,
--         percept.gv), before it reaches a line, with at least
--         keeper.feet_free_ticks before any of theirs can be on him there
--         (lot - lmt): the one with the most time; ties to the more
--         forward way, then the lower way. A tap (one tick of the button).
--       - Nobody free, or PRESSED (one of theirs can be on the ball within
--         keeper.feet_press_ticks: perception's first of theirs): THE LONG
--         KICK, the hold (the button down kick.hold_ticks: in his own half
--         the punt up the pitch), straight up the pitch.
--     He does not dribble: until it is settled he stands, and he never
--     runs with it except the few steps the press itself carries him.
--     If the swing does not meet the ball he chooses again.
-- His memory is on him (keeper.lua's fields, only while he plays it so):
--   k_fp   0/absent none; 1 the tap's press; 2 the hold's press; 3 the
--          button let go, the swing still to strike it
--   k_fd   the way (1..8) he plays it
--   k_ft   ticks into k_fp
-- Nothing is drawn at random.

local trig = require("match.sim.trig")
local kick = require("match.sim.kick")
local receive = require("match.sim.receive")

local M = {}

local DIR_X = trig.DIR_X
local FOLLOW_MAX = 40 -- ticks the button may be up before a swing that never met the ball is given up

local function stand(f)
	f.mx, f.my = 0, 0
	f.kick, f.through, f.reset = false, false, false
end

local function whole(v, lo)
	if type(v) ~= "number" or v ~= v then
		return lo
	end
	v = math.floor(v)
	if v < lo then
		return lo
	end
	return v
end

-- THE CHOICE (see the header): the way, and true for the hold.
local function choose(state, k)
	local P = state.percept
	local kc = state.cfg.keeper
	local s = state.geom.goals[state.teams[k.team].attacks].side
	local up = trig.snap8(s, 0, 0)
	local pressed = P.first_t[3 - k.team] <= whole(kc.feet_press_ticks, 0)
	if pressed then
		return up, true
	end
	local free = whole(kc.feet_free_ticks, 0)
	local best, bt, bf = 0, -1e18, -2
	for d = 1, 8 do
		local fwd = s * DIR_X[d]
		local q = P.lto[d]
		if fwd >= 0 and q ~= 0 and q ~= P.gv and P.lm[d] == q and P.lw[d] > P.lmt[d] then
			local spare = P.lot[d] - P.lmt[d]
			if spare >= free and (spare > bt or (spare == bt and fwd > bf)) then
				best, bt, bf = d, spare, fwd
			end
		end
	end
	if best == 0 then
		return up, true
	end
	return best, false
end

--- Fill frame f for keeper k, who plays the ball with his feet and whom no
-- person drives (see the header). person_side: a person plays for his side.
function M.frame(state, k, f, person_side)
	stand(f)
	local b = state.ball
	if b.owner ~= k.id then
		k.k_fp, k.k_fd, k.k_ft = nil, nil, nil
		return receive.frame(state, k, f)
	end
	if person_side then
		k.k_fp, k.k_fd, k.k_ft = nil, nil, nil
		return f
	end
	local fp = k.k_fp or 0
	if fp == 0 then
		local P = state.percept
		if k.ctl_ticks > 0 or P.lc ~= k.id or not kick.can_reach(state, k) then
			return f -- settling it: he stands
		end
		local d, hold = choose(state, k)
		fp = hold and 2 or 1
		k.k_fp, k.k_fd, k.k_ft = fp, d, 0
	end
	local d = k.k_fd
	f.mx, f.my = trig.dir_vec(d)
	local t = k.k_ft + 1
	k.k_ft = t
	if fp == 1 or fp == 2 then
		f.kick = true
		local len = (fp == 2) and kick.hold_ticks(state.cfg) or 1
		if t >= len then
			k.k_fp, k.k_ft = 3, 0
		end
		return f
	end
	-- the button let go: the stick along the way until the swing has struck
	if (t > 1 and k.swing_ticks == 0) or t > FOLLOW_MAX then
		k.k_fp, k.k_fd, k.k_ft = nil, nil, nil -- it did not go: he chooses again
		stand(f)
	end
	return f
end

return M
