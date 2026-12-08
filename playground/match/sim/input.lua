-- match/sim/input.lua
-- Turns the raw input frame handed to world.step into sanitised per-slot pad
-- state with the 8-way snapped direction and press/release edges. This is the
-- only place raw inputs are read; everything else looks at state.pads[slot].
-- In the sandbox input.read fills the pads straight from the frame; in the
-- team mode match/sim/control.lua fills each player's pad from a controller
-- or a brain through the same routine, input.apply.
--
-- Input frame (all fields optional, missing = neutral):
--   inputs[slot] = { mx, my, kick, through, reset, ends }
--   mx, my   stick in PITCH coordinates, each in [-1, 1] (clamped; NaN -> 0)
--   kick, through, reset, ends   booleans: button currently held (only `true` counts)
--
-- Pad state (state.pads[slot], plain data, part of the sim state):
--   mx, my             sanitised stick
--   dir                snapped direction 1..8, or 0 inside the deadzone
--   dir_prev           dir on the previous tick
--   dir_age            ticks since dir last changed (0 = this tick)
--   dir_was            the way it was pushed before that (0 = none yet)
--   kick, through, reset, ends           held this tick
--   kick_pressed, kick_released          edges this tick
--   through_pressed, through_released    edges this tick
--   reset_pressed, ends_pressed          edges this tick
--   kick_ticks         ticks the kick has been held so far, counting this one (0 = up)

local trig = require("match.sim.trig")

local M = {}

local snap8 = trig.snap8

function M.new_pad()
	return {
		mx = 0,
		my = 0,
		dir = 0,
		dir_prev = 0,
		dir_age = 0,
		dir_was = 0,
		kick = false,
		through = false,
		reset = false,
		ends = false,
		kick_pressed = false,
		kick_released = false,
		through_pressed = false,
		through_released = false,
		reset_pressed = false,
		ends_pressed = false,
		kick_ticks = 0,
	}
end

--- Array of `count` neutral pads.
function M.new_pads(count)
	local pads = {}
	for i = 1, count do
		pads[i] = M.new_pad()
	end
	return pads
end

local function axis(v)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	if v < -1 then
		return -1
	end
	if v > 1 then
		return 1
	end
	return v
end

--- Put pad back to neutral, as new_pad made it: nothing held, no edges, no
-- hold counted. (match/sim/control.lua clears the two pads of a hand-over.)
function M.clear(pad)
	pad.mx, pad.my = 0, 0
	pad.dir, pad.dir_prev = 0, 0
	pad.dir_age, pad.dir_was = 0, 0
	pad.kick, pad.through, pad.reset = false, false, false
	pad.kick_pressed, pad.kick_released = false, false
	pad.through_pressed, pad.through_released = false, false
	pad.reset_pressed = false
	pad.kick_ticks = 0
end

--- The one pad routine: one tick of frame `f` (a table in the input frame
-- shape, or nil = neutral) into `pad`: sanitise, 8-way snap with `deadzone`,
-- press and release edges, kick hold count. Used by input.read for every
-- slot and by match/sim/control.lua for every player's pad.
function M.apply(pad, f, deadzone)
	if type(f) ~= "table" then
		f = nil
	end
	local mx = f and axis(f.mx) or 0
	local my = f and axis(f.my) or 0
	local kick = (f ~= nil) and f.kick == true
	local through = (f ~= nil) and f.through == true
	local reset = (f ~= nil) and f.reset == true
	local ends = (f ~= nil) and f.ends == true

	pad.mx, pad.my = mx, my
	pad.dir_prev = pad.dir
	pad.dir = snap8(mx, my, deadzone)
	if pad.dir ~= pad.dir_prev then
		pad.dir_age = 0
		if pad.dir_prev ~= 0 then
			pad.dir_was = pad.dir_prev
		end
	else
		pad.dir_age = (pad.dir_age or 0) + 1
	end

	pad.kick_pressed = kick and not pad.kick
	pad.kick_released = pad.kick and not kick
	if kick then
		pad.kick_ticks = pad.kick_ticks + 1
	else
		pad.kick_ticks = 0
	end
	pad.kick = kick

	pad.through_pressed = through and not pad.through
	pad.through_released = pad.through and not through
	pad.through = through

	pad.reset_pressed = reset and not pad.reset
	pad.reset = reset

	pad.ends_pressed = ends and not pad.ends
	pad.ends = ends
end

--- Read one step's input frame into state.pads. `inputs` may be nil.
function M.read(state, inputs)
	local pads = state.pads
	local deadzone = state.cfg.player.stick_deadzone
	if type(inputs) ~= "table" then
		inputs = nil
	end
	local apply = M.apply
	for slot = 1, #pads do
		apply(pads[slot], inputs and inputs[slot], deadzone)
	end
end

return M
