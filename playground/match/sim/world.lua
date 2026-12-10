-- match/sim/world.lua
-- The simulation state and its one and only mutator, world.step.
--
-- State (plain data only: numbers, strings, booleans, nested tables):
--   format    world.FORMAT, the layout version of this table (checked by
--             world.check before a snapshot is restored)
--   mode      name of the match mode that set the state up and runs its
--             rules ("sandbox"; see MODES below and match/sim/sandbox.lua)
--   tick      integer step counter (0 before the first step)
--   dt        seconds per step (1 / cfg.sim.hz)
--   rng       PRNG state (match/sim/rng.lua)
--   cfg       private deep copy of the merged config; read every step
--   geom      geometry derived from cfg (match/sim/pitch.lua)
--   ball      match/sim/ball.lua (its chip_* fields, plan 67, only while a
--             chip is about: absent otherwise, and optional in a snapshot)
--   teams     array by team number: { attacks = goal index, defends = goal
--             index }. Written by the mode; kick.lua and keeper.lua read it.
--   players   array of { id, team, role, slot, x, y, vx, vy, fx, fy, dir, attrs,
--             speed, move_dir, touch_cooldown, kick_cooldown, kick_spent,
--             watch_ticks, swing_ticks, swing_kind, ctl_dir, ctl_ticks, ctl_roll, ctl_run,
--             ctl_idle, turn_from, turn_ticks, turn_lead, run_back,
--             celebration, weave_from, weave_side, floored, floor_dir,
--             run_lock, back_x, back_y, cel_at, cel_end }
--             dir is the facing direction index 1..8 and (fx, fy) its unit
--             vector; for an outfield player (vx, vy) is speed * (fx, fy)
--             unless a wall holds him up. See player.lua. attrs holds only
--             that player's attribute OVERRIDES (match/sim/attrs.lua falls
--             back to cfg.attrs.default). A keeper (role "keeper") also
--             carries the k_*, hand_* and feet_z fields of keeper.lua.
--             floored and floor_dir (plan 65, player.lua) are only there
--             while a man lies on the grass, run_lock while a keeper's dive
--             at feet has locked his run; absent = on his feet, free.
--             back_x, back_y, cel_at, cel_end (plan 79, player.lua) only
--             while a team match's man runs back after a goal.
--             head (plan 68, head.lua) and slide (plan 77, slide.lua) only
--             while he heads or slides, each with feet_z, hand_x, hand_y,
--             hand_z (his body's two ends); never both.
--   pads      per-slot input state with edges (match/sim/input.lua)
--   events    events of the most recent step (match/sim/events.lua)
--   stats     counters kept by the mode (sandbox: goals, woodwork, resets)
--   sandbox   the sandbox mode's bookkeeping for respawns
--   penalty   only while a penalty is given or being taken, in either mode
--             (match/sim/penalty.lua); absent otherwise, so a snapshot from
--             before penalties restores as it is. Checked by penalty.check.
--   fixture, control, minds, percept   only in a team match (match/sim/fixture.lua,
--             match/sim/control.lua, match/sim/perceive.lua): the mode's
--             bookkeeping, who drives whom, each brain's memory and the
--             shared facts the brains read. Checked by the mode's own check.
--
-- world.step order (fixed; later modules slot into the marked seams):
--   1. tick + 1, events cleared
--   2. input.read: raw frame -> state.pads (sanitise, 8-way snap, edges).
--      In a team match control.read instead: every brain decides, then each
--      player's pad is filled from his controller or his brain (control.lua).
--      In the kick-about penalty.pads then has the last word while a penalty
--      is given or set up (match/sim/penalty.lua; it may strike it)
--   3. debug requests: swap ends (pad.ends_pressed), reset (pad.reset_pressed)
--   4. players: player.step moves every outfield player, in array order
--      (8-direction lock, instant turns), and a keeper only while he plays
--      a ball with his feet (match/sim/back_pass.lua, plan 82 B). A team match's man
--      who is out of the match (p.out, match/sim/hide.lua) is skipped here
--      and in step 5: he does not move, kick or touch. A man in a header
--      (plan 68) is moved by head.move and one in a sliding tackle (plan 77)
--      by slide.move instead (not while floored). In a team match every
--      per-player loop (4, 5, 6) runs backwards on odd ticks (fair order),
--      and after the moves contact.step pushes overlapping bodies apart
--   5. touch: kick.aftertouch lets the kicker's stick curl the ball (and holds a shot's height)
--      he has just struck, then for every outfield
--      player in array order, and a keeper playing a ball with his feet
--      (plan 82 B) (except one running back after his goal, plan
--      41, and one floored by the keeper, plan 65) kick.step (button,
--      swing, strike; in a header or a slide only its touch: head.step,
--      slide.step, and a man sliding or down after one is treated as down
--      wherever a floored man is) and, unless
--      he struck it, dribble.step (gather, settle, carry, turn, stop, body
--      deflection: everything his feet and body do without the button; in
--      the team match with fixture.no_deflect a body never deflects a free
--      ball, it takes it or is not there for it: dribble.lua).
--   6. keepers: keeper.step for every keeper in array order (positioning,
--      reading the shot, dive, catch or parry, hold and throw). It runs after
--      the outfield players so that a kick is seen on the tick it is struck.
--   7. ball.step: flight, bounce, roll, posts, bar, net, walls, goal test;
--      then kick.after_ball ends aftertouch and dribble.after_ball ends
--      ownership if the ball hit something, and keeper.after_ball judges a
--      dive at feet's foul that waited on the floored man's kick (plan 67);
--      then turn.step: the ball's turning, from what steps 4 to 7 did to it
--      (match/sim/turn.lua: it moves nothing)
--   8. the mode's rules (sandbox: goals, shots on target, saves, woodwork,
--      respawn timers, dead-ball check)
--   9. team match only: perceive.run writes the shared facts the brains
--      read next tick into state.percept (match/sim/perceive.lua)
--
-- Live tuning: change state.cfg only between steps, then call world.refresh,
-- because dt, geom and some mode state are derived from it. Games do this
-- through match/api.lua set_tuning, which validates the value first;
-- world.tune is the unvalidated low-level form used by tests.

local util = require("match.sim.util")
local rng = require("match.sim.rng")
local pitch = require("match.sim.pitch")
local input = require("match.sim.input")
local events = require("match.sim.events")
local turn = require("match.sim.turn")
local ball = require("match.sim.ball")
local player = require("match.sim.player")
local dribble = require("match.sim.dribble")
local kick = require("match.sim.kick")
local keeper = require("match.sim.keeper")
local sandbox = require("match.sim.sandbox")
local fixture = require("match.sim.fixture")
local control = require("match.sim.control")
local contact = require("match.sim.contact")
local perceive = require("match.sim.perceive")
local penalty = require("match.sim.penalty")
local head = require("match.sim.head")
local slide = require("match.sim.slide")
local free_kick = require("match.sim.free_kick")
local back_pass = require("match.sim.back_pass")

local M = {}

local floor = math.floor
local huge = math.huge

--- Layout version of the state table. Bump it whenever a field is added,
-- removed or changes meaning, so that a snapshot from another build is
-- refused by world.check instead of failing somewhere inside a step.
M.FORMAT = 12

-- Match modes by name. The state stores only the name (plain data); the
-- module is looked up here. A mode with `team = true` (fixture) is a team
-- match: its pads are filled by control.lua, its per-player loops run in the
-- fair order and bodies are kept apart (contact.lua). The sandbox has none
-- of that and steps exactly as it always has.
local MODES = { sandbox = sandbox, fixture = fixture }

--- Name of the mode used when none is given.
M.DEFAULT_MODE = "sandbox"

--- True when `name` is a match mode world.new accepts.
function M.has_mode(name)
	return type(name) == "string" and MODES[name] ~= nil
end

local function mode_of(state)
	return MODES[state.mode] or sandbox
end

--- Recompute everything derived from state.cfg (dt, geometry, mode state).
-- Call after writing to state.cfg directly; world.tune does it for you.
function M.refresh(state)
	local hz = state.cfg.sim.hz
	if type(hz) ~= "number" or not (hz >= 1) or hz == huge then
		hz = 60
	end
	state.dt = 1 / hz
	state.geom = pitch.derive(state.cfg)
	mode_of(state).refresh(state)
end

--- Low-level tuning, without range checks: world.tune(state, "ball",
-- "gravity", 12). Returns true if the section and key exist and the value
-- has the same type as the one it replaces (numbers must be finite);
-- otherwise nothing changes. Games use match/api.lua set_tuning instead.
function M.tune(state, section, key, value)
	local sec = state.cfg[section]
	if type(sec) ~= "table" then
		return false
	end
	local old = sec[key]
	if old == nil or type(old) == "table" or type(old) ~= type(value) then
		return false
	end
	if type(value) == "number" and (value ~= value or value == huge or value == -huge) then
		return false
	end
	sec[key] = value
	M.refresh(state)
	return true
end

--- Create a match state. cfg is the full merged config (it is deep copied);
-- seed defaults to cfg.sim.seed; mode is the name of the match mode
-- (default "sandbox": one human outfield player on slot 1, the ball and one
-- AI keeper in the +x goal; "fixture": the team match, which needs the
-- config sections of match/config/fixture_defaults.lua). setup is handed to
-- the mode's setup as it is (the sandbox takes none; the fixture's sides and
-- humans, see match/sim/fixture.lua).
function M.new(cfg, seed, mode, setup)
	local c = util.deep_copy(cfg)
	if seed == nil then
		seed = c.sim.seed
	end
	local slots = c.sim.slots
	if type(slots) ~= "number" or not (slots >= 1) or slots == huge then
		slots = 1
	end
	if not M.has_mode(mode) then
		mode = M.DEFAULT_MODE
	end
	local state = {
		format = M.FORMAT,
		mode = mode,
		tick = 0,
		dt = 0,
		rng = rng.new(seed),
		cfg = c,
		geom = {},
		ball = kick.init_ball(ball.new()),
		teams = {},
		players = {},
		pads = input.new_pads(floor(slots)),
		events = {},
		stats = {},
		sandbox = {},
	}
	M.refresh(state)
	-- SEAM: the mode builds the teams, the players and its own bookkeeping.
	MODES[mode].setup(state, setup)
	return state
end

--- Put the ball back into play the way the mode does it and emit a "reset"
-- event. reason is a short string: "goal", "dead", "debug" or "bounds".
function M.reset_ball(state, reason)
	mode_of(state).reset_ball(state, reason)
end

--- Advance the simulation one fixed step. `inputs` is the input frame
-- (see match/sim/input.lua; in a team match match/sim/control.lua); nil
-- means every slot is neutral. `probe` is optional and only handed to the
-- brains of a team match (never stored). Mutates and returns state. This is
-- the only function that changes simulation state during play.
function M.step(state, inputs, probe)
	local mode = mode_of(state)
	local team = mode.team == true

	-- 1.
	state.tick = state.tick + 1
	events.clear(state)
	local sb = state.ball
	local v0x, v0y, v0z, held0 = sb.vx, sb.vy, sb.vz, sb.held_by -- (for match/sim/turn.lua)

	-- 2.
	if team then
		control.read(state, inputs, probe)
	else
		input.read(state, inputs, state.pad_any == true) -- (ANY WAY in the kick-about: its mode says, sandbox.lua)
		penalty.pads(state) -- (plan 66: a penalty's pause, its taker's button and stick)
	end

	-- 3. debug: any slot pressing ends swaps the ends (a restart of the
	-- mode's own); any slot pressing reset respawns the ball
	local pads = state.pads
	for slot = 1, #pads do
		if pads[slot].ends_pressed then
			local swap = mode_of(state).swap_ends
			if swap then
				swap(state)
			end
			break
		end
	end
	for slot = 1, #pads do
		if pads[slot].reset_pressed then
			M.reset_ball(state, "debug")
			break
		end
	end

	-- 4. players run (pad-driven ones; AI modules call player.move themselves)
	-- Fair order (team match only): on odd ticks every per-player loop runs
	-- from the end of the array, so neither team is always first to the ball.
	local players = state.players
	local first, last, inc = 1, #players, 1
	if team and state.tick % 2 == 1 then
		first, last, inc = last, 1, -1
	end
	for i = first, last, inc do
		local p = players[i]
		if not p.out then -- (a man out of the match: match/sim/hide.lua)
			if p.head ~= nil and not ((p.floored or 0) > 0) then
				head.move(state, p) -- in the air or on the grass in a header (plan 68)
			elseif p.slide ~= nil and not ((p.floored or 0) > 0) then
				slide.move(state, p) -- sliding, down or getting up after a sliding tackle (plan 77)
			elseif p.role ~= "keeper" or back_pass.on(state, p) then -- (a keeper only while he plays the ball with his feet: plan 82 B; else keeper.step moves him)
				player.step(state, p)
			end
		end
	end
	if team then
		contact.step(state) -- bodies cannot overlap
	end

	-- 5. touch: aftertouch, then each outfield player's kick or close control
	kick.aftertouch(state)
	for i = first, last, inc do
		local p = players[i]
		if (p.role == "outfield" or back_pass.on(state, p)) and not p.out and p.run_back == 0 and (p.floored or 0) <= 0 then -- (and a keeper playing the ball with his feet: plan 82 B, match/sim/back_pass.lua) not while he runs back after his goal (plan 41) or lies floored (plan 65); never a team match's man out of the match (match/sim/hide.lua)
			local struck, swinging = kick.step(state, p)
			if not struck then
				dribble.step(state, p, swinging)
			end
		end
	end

	-- 6. keepers: position, read the shot, dive, catch or parry, hold, throw
	for i = first, last, inc do
		local p = players[i]
		if p.role == "keeper" then
			keeper.step(state, p)
		end
	end

	-- 7.
	sb = state.ball
	local v1x, v1y, v1z = sb.vx, sb.vy, sb.vz
	local ball_ok = ball.step(state)
	kick.after_ball(state)
	dribble.after_ball(state)
	keeper.after_ball(state)
	turn.step(state, v0x, v0y, v0z, v1x, v1y, v1z, held0) -- (the ball's turning, from what all of that did to it)

	-- 8.
	mode.rules(state, ball_ok)

	-- 9. team match only: what every brain will see next tick, while this
	-- tick's events are still there
	if team then
		perceive.run(state)
	end

	return state
end

--- Independent deep copy of the whole state, suitable for rollback.
function M.snapshot(state)
	return util.deep_copy(state)
end

--- A fresh state equal to the snapshot (the snapshot itself is left untouched
-- and can be restored again). The caller replaces its state reference:
--   state = world.restore(snap)
function M.restore(snapshot)
	return util.deep_copy(snapshot)
end

local function is_num(v)
	return type(v) == "number" and v == v and v ~= huge and v ~= -huge
end

local BALL_NUMBERS = { "x", "y", "z", "vx", "vy", "vz", "spin", "lift", "fly_n", "fly_h", "fly_up", "fly_jump", "fly_hang", "last_touch", "rebound", "in_goal", "held_by", "owner", "at_ticks", "at_player", "at_dir", "at_curl" }
local PLAYER_NUMBERS = { "id", "team", "slot", "x", "y", "vx", "vy", "fx", "fy", "dir", "speed", "move_dir", "touch_cooldown", "kick_cooldown", "kick_spent", "watch_ticks", "swing_ticks", "ctl_dir", "ctl_ticks", "ctl_roll", "ctl_run", "ctl_idle", "turn_from", "turn_ticks", "turn_lead", "run_back", "celebration", "weave_from", "weave_side" }
local KEEPER_NUMBERS = { "k_goal", "k_ticks", "k_threat", "k_ready_tick", "k_tx", "k_ty", "k_tz", "k_ox", "k_oy", "k_travel", "k_throw_x", "k_throw_y", "hand_x", "hand_y", "hand_z", "feet_z",
	"k_phase", "k_n", "k_tot", "k_jump", "k_side", "k_spring", "k_N", "k_g", "k_cy", "k_cz", "k_vy", "k_vz", "k_uy", "k_uz", "k_h", "k_ua_y", "k_ua_z",
	"k_read_tick", "k_read_y", "k_read_ticks", "k_iy", "k_iz" }
local TABLES = { "rng", "cfg", "geom", "ball", "teams", "players", "pads", "events", "stats", "sandbox" }

local function numbers(t, names)
	for i = 1, #names do
		if not is_num(t[names[i]]) then
			return false
		end
	end
	return true
end

-- Fields that may be absent (absent reads as 0), but are numbers when there:
-- plan 65's and plan 67's, so a snapshot from before them still restores.
local MAYBE_PLAYER_NUMBERS = { "floored", "floor_dir", "run_lock", "chip_wait", "back_x", "back_y", "cel_at", "cel_end", "up_t",
	"stride", "stride_step", "ctl_lead", "ctl_l0", "ctl_bump", "ctl_since", "ctl_pace", "ctl_tick", "ctl_ax", "ctl_ay", -- (the prod: absent in a snapshot from before it)
	"jug", "jug_wait", "jug_live", "jug_down", "jug_tick", "jug_n", "jug_by", "jug_foot", "jug_was", "jug_kind",
	"drag", "drag_n", "drag_tick", "drag_foot", "drag_x", "drag_y", "drag_vx", "drag_vy", -- (HIS FOOT BRINGS IT ROUND, dribble.lua)
	"jug_l0", "jug_s0", "jug_z0", "jug_l1", "jug_s1", "jug_z", "jug_lead", "jug_side" } -- (KEEPIE-UPPIES, dribble.lua)
local _ = nil -- (plan 79: back_x .. cel_end only while he runs back after a goal; plan 83: up_t)
local MAYBE_KEEPER_NUMBERS = { "k_take", "k_got", "k_foul", "k_man", "k_owe", "k_vx", "k_back", "k_shot", "k_beat", "k_beat_y", "k_beat_z", "k_fp", "k_fd", "k_ft" } -- (k_fp, k_fd, k_ft: plan 82 B, keeper_feet.lua)
local MAYBE_BALL_NUMBERS = { "wx", "wy", "wz", "qx", "qy", "qz", "qw", "chip_by", "chip_t", "chip_s", "chip_k", "at_long", "at_full", "fly_dn", "fly_drop", "bend", "bend_i", "bend_n", "bend_late", "bar_wait", "at_ux", "at_uy" } -- (plan 67, match/sim/chip.lua; plan 68; plan 69, match/sim/free_kick.lua)

local HEAD_NUMBERS = { "kind", "t", "n", "m", "dir", "hit", "met", "x", "y", "mx", "my", "v", "z", "s", "c", "vz", "ph", "k", "nd", "nk" } -- (plan 68, match/sim/head.lua: only while he is heading)
local MAYBE_HEAD_NUMBERS = { "mu", "jug", "jx", "jy" } -- (plan 82 A: absent in a snapshot from before)
local HEAD_BODY = { "feet_z", "hand_x", "hand_y", "hand_z" }
local SLIDE_NUMBERS = { "dir", "x", "y", "v", "ph", "k", "t", "hit", "foul", "judged" } -- (plan 77, match/sim/slide.lua: only while he slides, lies or gets up; the same body fields)

local function maybe_numbers(t, names)
	for i = 1, #names do
		local v = t[names[i]]
		if v ~= nil and not is_num(v) then
			return false
		end
	end
	return true
end

local function player_ok(p)
	if type(p) ~= "table" or type(p.attrs) ~= "table" or not numbers(p, PLAYER_NUMBERS) then
		return false
	end
	if not kick.is_kind(p.swing_kind) then
		return false
	end
	if not maybe_numbers(p, MAYBE_PLAYER_NUMBERS) then
		return false
	end
	if p.head ~= nil and (type(p.head) ~= "table" or not numbers(p.head, HEAD_NUMBERS) or not maybe_numbers(p.head, MAYBE_HEAD_NUMBERS) or not numbers(p, HEAD_BODY)) then
		return false
	end
	if p.slide ~= nil and (type(p.slide) ~= "table" or p.head ~= nil or not numbers(p.slide, SLIDE_NUMBERS) or not numbers(p, HEAD_BODY)) then
		return false
	end
	if p.role == "keeper" then
		return type(p.k_state) == "string" and numbers(p, KEEPER_NUMBERS) and maybe_numbers(p, MAYBE_KEEPER_NUMBERS)
	end
	return p.role == "outfield"
end

local function pad_ok(pad)
	return type(pad) == "table"
		and is_num(pad.dir)
		and is_num(pad.kick_ticks)
		and type(pad.kick) == "boolean"
		and type(pad.reset) == "boolean"
		and type(pad.ends) == "boolean"
		and type(pad.through) == "boolean"
end

--- Is `s` a table world.restore can turn back into a running state? Checks
-- the format stamp and the shape step() relies on (not the config values:
-- match/api.lua checks those against the shipped defaults). Returns true, or
-- false and a message.
function M.check(s)
	if type(s) ~= "table" then
		return false, "not a snapshot"
	end
	if s.format ~= M.FORMAT then
		return false, "snapshot format mismatch (made by a different build)"
	end
	if not M.has_mode(s.mode) then
		return false, "snapshot has an unknown mode"
	end
	if not is_num(s.tick) or not is_num(s.dt) or not (s.dt > 0) then
		return false, "snapshot tick or dt is damaged"
	end
	for i = 1, #TABLES do
		if type(s[TABLES[i]]) ~= "table" then
			return false, "snapshot is missing a table"
		end
	end
	if not is_num(s.rng.s1) or not is_num(s.rng.s2) then
		return false, "snapshot rng is damaged"
	end
	if not numbers(s.ball, BALL_NUMBERS) or not kick.is_kind(s.ball.at_kind) or not maybe_numbers(s.ball, MAYBE_BALL_NUMBERS) then
		return false, "snapshot ball is damaged"
	end
	if #s.players < 1 or #s.pads < 1 then
		return false, "snapshot has no players or no pads"
	end
	for i = 1, #s.players do
		if not player_ok(s.players[i]) then
			return false, "snapshot player is damaged"
		end
	end
	for i = 1, #s.pads do
		if not pad_ok(s.pads[i]) then
			return false, "snapshot pad is damaged"
		end
	end
	for i = 1, #s.events do
		if type(s.events[i]) ~= "table" then
			return false, "snapshot event is damaged"
		end
	end
	for i = 1, #s.teams do
		local t = s.teams[i]
		if type(t) ~= "table" or not is_num(t.attacks) or not is_num(t.defends) then
			return false, "snapshot team is damaged"
		end
	end
	if not MODES[s.mode].check(s) then
		return false, "snapshot mode state is damaged"
	end
	if not penalty.check(s) then
		return false, "snapshot penalty is damaged"
	end
	if not free_kick.check(s) then
		return false, "snapshot free kick is damaged"
	end
	return true
end

--- Deterministic hash of the whole state (including cfg and rng): an integer
-- in [0, 2^53). Built from the exact bits of every number, with keys sorted.
function M.hash(state)
	return util.hash(state)
end

return M
