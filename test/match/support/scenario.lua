-- test/support/scenario.lua
-- Scripted play for the sim specs (test-only code). Builds a sandbox world,
-- drives input slot 1 with a few verbs and records what happened.
--
--   local Scenario = require("test.support.scenario")
--   local sc = Scenario.new({
--       overrides = { kick = { error_base = 0 } },  -- merged over the defaults
--       seed = 7,
--       player = { x = 0, y = 0, dir = 1 },         -- optional placement
--       ball = { x = 0.6, y = 0 },                  -- optional; also z, vx, vy, vz, spin
--       hashes = true,                              -- record world.hash every tick
--   })
--   sc:run(1, 60)            -- stick toward direction 1 (+x) for 60 ticks
--   sc:pass()                -- tap the kick button: a pass (steps 2 ticks)
--   sc:finish()              -- tap close to goal, and wait out the chip's window
--   sc:power()               -- hold it until the power kick goes, then let go
--   sc:hold_kick(4)          -- keep the stick, hold the kick button for 4 ticks
--   sc:release()             -- let go (steps 1 tick)
--   sc:stick(7)              -- change the stick without stepping (aftertouch)
--   sc:wait(30)              -- step with whatever is held
--   local e = sc:find("kick")
--   local t = sc:touch("gather")  -- first "touch" event of that kind
--
-- Directions are the sim's indices: 0 neutral, 1 = +x, 2 = +x+y, 3 = +y,
-- 4 = -x+y, 5 = -x, 6 = -x-y, 7 = -y, 8 = +x-y.
--
-- Recorded:
--   sc.log     copy of every event of every step, in order
--   sc.trace   one row per tick: { tick, px, py, pvx, pvy, pdir, pspeed,
--              bx, by, bz, bvx, bvy, bvz, spin, gap, hash }
--              gap = distance on the ground between player and ball centres;
--              hash only when opts.hashes is set
--   sc.state, sc.player (players[1]), sc.ball   the live sim tables

local S = require("test.support")
local world = require("match.sim.world")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local chip = require("match.sim.chip")
local trig = require("match.sim.trig")
local util = require("match.sim.util")

local Scenario = {}
Scenario.__index = Scenario

--- New scenario. See the header for opts; all fields are optional.
function Scenario.new(opts)
	opts = opts or {}
	local sc = setmetatable({}, Scenario)
	sc.state = S.world(opts.overrides, opts.seed)
	sc.player = sc.state.players[1]
	sc.ball = sc.state.ball
	sc.log = {}
	sc.trace = {}
	sc.hashes = opts.hashes == true
	sc.input = { mx = 0, my = 0, kick = false, through = false, reset = false }
	if opts.player then
		sc:place_player(opts.player.x, opts.player.y, opts.player.dir)
	end
	if opts.ball then
		local b = opts.ball
		sc:place_ball(b.x, b.y, b.z, b.vx, b.vy, b.vz, b.spin)
	end
	return sc
end

--- Stand the player at (x, y) facing direction dir (default: unchanged).
function Scenario:place_player(x, y, dir)
	local p = self.player
	p.x, p.y = x or p.x, y or p.y
	p.speed, p.vx, p.vy = 0, 0, 0
	if dir then
		p.dir = dir
		p.fx, p.fy = trig.dir_vec(dir)
	end
	return self
end

--- Put the ball at (x, y, z) with a velocity and spin (all default to 0).
function Scenario:place_ball(x, y, z, vx, vy, vz, spin)
	local b = self.ball
	ball.place(b, x or 0, y or 0, z or 0)
	ball.launch(b, vx or 0, vy or 0, vz or 0, spin or 0, 0)
	b.at_ticks = 0
	return self
end

--- Point the stick at direction index dir (0 = let go). Does not step.
function Scenario:stick(dir)
	self.input.mx, self.input.my = trig.dir_vec(dir or 0)
	return self
end

--- Raw stick vector (analogue devices). Does not step.
function Scenario:stick_xy(mx, my)
	self.input.mx, self.input.my = mx, my
	return self
end

--- Step n ticks (default 1) with the inputs currently held.
function Scenario:wait(n)
	local st = self.state
	local p, b = self.player, self.ball
	for _ = 1, n or 1 do
		local i = self.input
		world.step(st, { { mx = i.mx, my = i.my, kick = i.kick, through = i.through, reset = i.reset } })
		for _, e in ipairs(st.events) do
			self.log[#self.log + 1] = util.deep_copy(e)
		end
		local dx, dy = b.x - p.x, b.y - p.y
		self.trace[#self.trace + 1] = {
			tick = st.tick,
			px = p.x,
			py = p.y,
			pvx = p.vx,
			pvy = p.vy,
			pdir = p.dir,
			pspeed = p.speed,
			bx = b.x,
			by = b.y,
			bz = b.z,
			bvx = b.vx,
			bvy = b.vy,
			bvz = b.vz,
			spin = b.spin,
			gap = math.sqrt(dx * dx + dy * dy),
			hash = self.hashes and world.hash(st) or nil,
		}
	end
	return self
end

--- Run toward direction dir for n ticks.
function Scenario:run(dir, n)
	return self:stick(dir):wait(n)
end

--- Let go of the stick for n ticks.
function Scenario:stop(n)
	return self:stick(0):wait(n)
end

--- Hold the kick button for n ticks (the stick stays as it is).
function Scenario:hold_kick(n)
	self.input.kick = true
	return self:wait(n)
end

--- Release the kick button and step n ticks (default 1). If the press was
-- shorter than kick.hold_ticks the pass swing starts on the first of them.
function Scenario:release(n)
	self.input.kick = false
	return self:wait(n or 1)
end

--- Hold the kick for `hold` ticks (default 1) and release it for one tick.
-- Shorter than kick.hold_ticks: a pass, on the release tick. Otherwise the
-- power kick went on tick kick.hold_ticks of the hold and the release does
-- nothing.
function Scenario:kick(hold)
	return self:hold_kick(hold or 1):release(1)
end

--- A pass: tap the button (down for one tick, up on the next, which is the
-- tick the pass is struck; close to goal it waits, see finish below). Steps
-- 2 ticks.
function Scenario:pass()
	return self:hold_kick(1):release(1)
end

--- A tap where it waits for a second tap (kick.lua THE CHIP: facing the goal
-- line within kick.finish_range, or kick.chip_range, of the goal, with his
-- own ball at his feet): the finish, or between the two ranges the pass, is
-- struck kick.chip_ticks after the release. Steps up to and including the
-- tick it is struck.
function Scenario:finish()
	return self:pass():wait(chip.window(self.state.cfg))
end

--- A power kick: hold the button for kick.hold_ticks ticks (the kick goes on
-- the last of them), then let go of it without stepping.
function Scenario:power()
	self:hold_kick(kick.hold_ticks(self.state.cfg))
	self.input.kick = false
	return self
end

--- Hold or release Triangle / the debug reset button. Does not step.
function Scenario:through(held)
	self.input.through = held == true
	return self
end

function Scenario:reset(held)
	self.input.reset = held == true
	return self
end

--- Step until fn(sc) returns true, at most max_ticks ticks. Returns true if
-- it did.
function Scenario:wait_until(fn, max_ticks)
	for _ = 1, max_ticks or 600 do
		self:wait(1)
		if fn(self) then
			return true
		end
	end
	return false
end

--- Step until an event of ev_type is produced (at most max_ticks ticks).
-- Returns that event, or nil.
function Scenario:wait_for(ev_type, max_ticks)
	local seen = #self.log
	for _ = 1, max_ticks or 600 do
		self:wait(1)
		for i = seen + 1, #self.log do
			if self.log[i].type == ev_type then
				return self.log[i]
			end
		end
		seen = #self.log
	end
	return nil
end

--- Event queries over the whole log (see also S.count / S.find / S.all).
function Scenario:count(ev_type)
	return S.count(self.log, ev_type)
end

function Scenario:find(ev_type)
	return S.find(self.log, ev_type)
end

function Scenario:all(ev_type)
	return S.all(self.log, ev_type)
end

--- Every "touch" event of one kind ("gather", "dribble", "turn", "lose",
-- "release", "deflect"), in order. See match/sim/dribble.lua.
function Scenario:touches(kind)
	local out = {}
	for _, e in ipairs(self.log) do
		if e.type == "touch" and e.kind == kind then
			out[#out + 1] = e
		end
	end
	return out
end

--- The first "touch" event of one kind, or nil.
function Scenario:touch(kind)
	return self:touches(kind)[1]
end

--- The most recent event of a type, or nil.
function Scenario:last(ev_type)
	for i = #self.log, 1, -1 do
		if self.log[i].type == ev_type then
			return self.log[i]
		end
	end
	return nil
end

--- The newest trace row.
function Scenario:now()
	return self.trace[#self.trace]
end

return Scenario
