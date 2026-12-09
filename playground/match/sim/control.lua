-- match/sim/control.lua
-- Who drives each player in the team mode (match/sim/fixture.lua), and the
-- one place his pad is filled. World step 2 in that mode: control.read in
-- place of input.read.
--
-- Every outfield player owns a pad of the usual shape (match/sim/input.lua):
-- p.slot is its index in state.pads, so player.step, kick.step and
-- kick.aftertouch read it exactly as they read the sandbox human's. A keeper
-- has a pad too (slot = his id, plan 82 B), but keeper.lua drives him: his
-- pad is read only while he plays a ball with his feet (THE PASS BACK
-- below), and is neutral at every other time but while a person drives him.
--
-- Each tick:
--   1. Hand-overs: a controller whose frame carries `drive` = the id of an
--      outfield team-mate nobody else drives takes him over. Then the mode
--      (M.switcher, set by match/sim/fixture.lua: SWITCHING there) may move
--      it to another team-mate: auto-switch, Triangle without the ball (not
--      while a keeper's dive at feet has his man's run locked, plan 65:
--      player.lua THE KEEPER HAS HIM), the taker of a set piece. On every hand-over both pads (the player he
--      leaves and the one he takes) are cleared, the controller's buttons
--      count as up until it has let go of them, so a held button cannot fire
--      a kick on the hand-over (a press needs a new press), and the stick of
--      the player he leaves stops bending the ball (his aftertouch window is
--      closed: a brain's stick must never curl a human's kick). Under the
--      press strike (kick.press_strike, match/sim/kick.lua) his press on
--      the player he leaves is over: a ball struck on it that has not grown
--      stays the tap, and a swing of it still open closes.
--      One exception, THE REMEMBERED PRESS: a kick press that goes down
--      while his side's pass is on its way (state.fixture.pass_*) is
--      remembered, and when the mode hands him the team-mate who has got
--      the ball at his feet (M.BALL: fixture.lua SWITCHING rule 4) it counts
--      for that man at once, if the button is still down or came up no more
--      than fixture.press_keep_ticks before: still down, it is a press
--      from the hand-over tick (a tap on the release, the power kick at
--      kick.hold_ticks); let go, the tap's swing opens on him at once and
--      strikes the moment the ball can be struck (his first-time pass). The
--      swing it opened on the man he leaves is closed (one press, one
--      kick). A button already down when the pass was struck (the press
--      that made it) never goes down during it, so it is never
--      remembered. A Triangle press during the pass is a switch (rule 5),
--      never remembered. Any other hand-over, a new press after the pass
--      is over, the ball going to anybody but a team-mate's feet, or the
--      button staying up longer forgets it.
--      ON THE RECEIVER AT THE PASS (plan 79, fixture.switch_at_pass; the
--      owner, 30 Nov 2026: "it feels like I'm not in control of the right
--      player soon enough"): the mode hands him the man his side's pass is
--      for on the tick after its strike (M.PASS; ctl.rv 1). The game still
--      runs that man to the ball (THE MAN IT IS FOR's frame; a through
--      ball's or a high ball's man his brain's frame), the controller's
--      buttons held up, while the stick stays the way it was held as he
--      was handed him (rv_dir) or is let go: neutral is "carry on to it".
--      Pushed any other way, or any way once it has been let go, the man
--      is his to steer from that tick (rv 2) for the rest of the pass, and
--      his kick and Triangle are that man's own. A kick pressed while the
--      game runs him is remembered (THE REMEMBERED PRESS, kept the whole
--      pass and not lost to press_keep_ticks) and keeps the stick as its
--      aim rather than a take-over; the tick after the pass ends with that
--      man on the ball it counts for him at once as above (his first-time
--      pass). A header or volley press is that man's as ever (the press
--      below). When the pass ends rv is 0 again. While his stick may
--      still bend the pass he has just struck (its aftertouch window, a
--      through ball), the passer's pad has his stick (no buttons): it
--      bends the ball as it would have, and meanwhile it is not a take-over.
--   2. Every team's brain is asked for its frames (match/sim/brains/
--      registry.lua has the contract), all of them before anybody moves;
--      not the brain of a side out of the match (state.fixture.hide,
--      fixture.lua HIDE OPPOSITION), whose frames stay neutral.
--   3. Each player's pad is filled through input.apply: from the frame of
--      the controller driving him, if one does, else from his brain's frame
--      (a brain's frame never carries the debug reset). During a kick-off
--      pause (state.fixture.pause > 0), a penalty's pause (plan 66,
--      penalty.paused), at half-time and after full time
--      (state.fixture.phase) every pad is neutral: nobody moves. While a
--      throw-in, a corner or a kick-off is pending (after its pause),
--      match/sim/restart.lua has the last word on the frames first (after
--      the brains have decided, so every brain gets restarts without
--      knowing about them): it runs a CPU taker to the spot with the
--      brains' own pad driver, gives the taker on his spot a stick that
--      only turns him, and lets nobody else's kick or Triangle count; after
--      it is taken, the taker's while he may not play the ball again (rule
--      20).
--      THE MAN IT IS FOR (plan 47, fixture.receive 1; match/sim/
--      receive.lua): the man a ball to his feet is on its way to has his
--      frame from receive.frame, in place of his brain's or a person's
--      (a person on him has his buttons held up until he lets go of them,
--      so nothing he held fires when the man is his again). 0 or the key
--      absent: nobody, as before.
--      KEEP IN (plan 46 A; fixture.keep_in 1, with the lines live): before
--      that, a CPU-driven outfield man's stick loses any part of it that
--      would take him over a touchline or a goal line while he could no
--      longer stop short of it (a tick of his running plus his stop from
--      full pace, player.decel): along a line he runs on along it, square
--      to it he lets go and stops. Never the man on the ball, the taker of
--      a pending restart, a man running back after his goal (his pad is
--      not read), a man in his swing or whose stick still bends the ball
--      he struck (his aftertouch: the stick there is his kick's, never
--      cut), nor a man a person drives. A man already over a line may
--      always come back. Brain a aims everybody inside anyway (brains/a/
--      keep.lua): this is the backstop. 0 = as before.
--
--      MY MEN WAIT FOR ME (plan 82 A; the owner, 1 Dec 2026: "players own
--      team player should never shoot or pass autonomously, if they do get
--      the ball before our player controller switches to them they should
--      just be neutral BUT ideally our player would switch to them
--      immediately in that instance"). On a side a person plays for, a man
--      the computer runs (kick.waits) never plays the ball with a button:
--      kick.step lets his press be a sliding tackle or nothing, and
--      head.begin a header or volley only as a clearance met in his own box
--      (fixture.mates_clear). With the ball at his feet his frame is
--      neutral, stick let go, nothing pressed; in practice he never is, as
--      the person is handed him at once (fixture.lua SWITCHING rule 4).
--      A side with no person plays as before.
--      THE KEEPER'S BALL IS YOURS (plan 60; fixture.keeper_yours 1; the
--      owner, 27 Nov 2026: "it needs to be contrilled by the player (we
--      dontrol what directuon they look) and a tap tgeows it to the player
--      in that directuon. a long oress kicks it ip field"). While his
--      side's keeper has the ball in his hands (a catch, a goal kick), the
--      stick and the kick button of the side's first controller are the
--      keeper's (ctl.kp 1; match/sim/keeper.lua carries them out): the
--      stick turns him (kp_dir), a press let go before kick.hold_ticks is
--      the throw to the team-mate that way (kp_cmd 1), one still down
--      then is the kick out of his hands (kp_cmd 2); a Triangle press
--      is the high through ball kicked out of his hands (kp_cmd 3, plan
--      61; it does not switch his man meanwhile). A button already
--      down when he gets it must be let go first (kp_up); a tap or hold
--      made before he is on his feet is kept until he is. After the kick
--      the stick stays his while it bends the ball (ctl.kp 2: his
--      aftertouch, match/sim/kick.lua). All that time the man the
--      controller drives has his brain's frame, and the controller lets
--      go of its buttons before that man is his again. There is no time
--      limit (the owner, 28 Nov 2026: "there sgiukd be no timer on any
--      player controllee kick:throw. if i dont press a button it needs t
--      wait until i do. mever autonticallty do anuthing!"): the keeper
--      waits for the press. 0 or the key absent: nothing, as before.
--      THE BOX IS CLEAR AT A GOAL KICK (plan 63; fixture.goal_kick_clear 1;
--      the owner, 28 Nov 2026: "keep opponemts out of the box on goal
--      kixks!"). From the moment a ball that will be a goal kick is out
--      (state.fixture.out_wait with out_kind 3) until the keeper has
--      kicked it (state.fixture.goal_kick), every outfield man of the
--      other side, a person's or the computer's, has the last word on his
--      stick taken from him: inside that goal's penalty area (by his
--      whole body: player.body_radius beyond its lines) he runs straight
--      out by the nearest of its three lines, his buttons up; outside it,
--      any part of his stick that would take him in while he could no
--      longer stop short of it is cut. Nobody is moved by hand. 0 or the
--      key absent: nothing, as before.
--
-- State (plain data):
--   state.control   array by controller c (c is the index of its frame in
--                   the step's input frame): { team, player (id of the
--                   outfield player he drives; or his keeper, THE PASS
--                   BACK), wait_up (1 = treat its kick
--                   and Triangle as up until both have been let go), since
--                   (ticks since his last hand-over, counted up to
--                   M.SINCE_MAX), how (what made the last one: M.HAND
--                   Triangle or `drive`, M.AUTO the first man, M.BALL a
--                   team-mate got the ball, M.SET a kick-off or a throw-in or
--                   corner taker, M.PASS the man his side's pass is for; 0 = none yet), chain (Triangle presses in a
--                   row, fixture.lua), tri (1 = his Triangle was down in last
--                   tick's frame: a press is its going down), kb (the same
--                   for his kick button), mem (THE REMEMBERED PRESS: 0 =
--                   none, 1 = a kick press is remembered and still down,
--                   2 = remembered and let go), mem_up (ticks since it was
--                   let go, while mem = 2), ps and ps_dir, ps_fx, ps_fy,
--                   ps_hx, ps_hy, ps_bx, ps_by (his press under the press
--                   strike, kick.press_strike: what it is doing, kick.PS_*,
--                   and his facing, his place and the ball's at its strike;
--                   ps_n, a throw's ticks down; ps_rs, 1 = the press took
--                   a restart and goes on over it; tps, tps_q, tps_dir,
--                   tps_fx, tps_fy, the through ball's press and the man
--                   its high ball is for; match/sim/kick.lua THE PRESS
--                   STRIKE, match/sim/through.lua); kp, kp_dir, kp_n,
--                   sp (the state of play the mode last chose his man
--                   in: fixture.lua THE BEST PLACED MAN; absent in a
--                   snapshot from before: 0), cand, cand_n (the man
--                   clearly better placed than his and for how many ticks
--                   in a row; absent: 0);
--                   rv, rv_dir (ON THE RECEIVER AT THE PASS: 0 none, 1
--                   the game runs the man the pass is for, 2 he has taken
--                   him over; the stick's way, 0..8, it was held as he was
--                   handed him; absent in a snapshot from before: 0);
--                   kp_up, kp_cmd, kp_ticks, kp_set (THE KEEPER'S BALL IS
--                   YOURS: what his keeper is to him now, 0 nothing, 1
--                   his while he holds it, 2 his stick bends the kick, 3
--                   his time is up; the stick's way; ticks the button
--                   has been down; 1 = it has been up since he got it;
--                   the command waiting, 0 none, 1 throw, 2 kick, 3 the
--                   through ball; ticks
--                   held; 1 = the keeper has been faced up the pitch) }.
--                   Changed only inside a step (control.assign,
--                   control.switch_to).
--   state.minds     array by team: each brain's memory (the brain owns it)
--   state.fixture.brains, brain_versions   the brain name and its VERSION per
--                   team
--
-- Input frame in the team mode: inputs[c] = the usual { mx, my, kick,
-- through, reset } for controller c, plus optional `drive` (see 1).

local input = require("match.sim.input")
local thumb = require("match.sim.thumb")
local registry = require("match.sim.brains.registry")
local restart = require("match.sim.restart")
local kick = require("match.sim.kick")
local vec = require("match.sim.vec")
local player = require("match.sim.player")
local race = require("match.sim.race")
local receive = require("match.sim.receive")
local trig = require("match.sim.trig")
local penalty = require("match.sim.penalty")
local head = require("match.sim.head")
local slide = require("match.sim.slide")
local free_kick = require("match.sim.free_kick")
local ratings = require("match.sim.ratings")
local back_pass = require("match.sim.back_pass")
local keeper_feet = require("match.sim.keeper_feet")

local M = {}

local whole = vec.whole

--- What made a controller's last hand-over (state.control[c].how).
M.HAND = 1 -- Triangle without the ball, or a frame's `drive`
M.AUTO = 2 -- auto-switch to his side's first man
M.BALL = 3 -- a team-mate took control of the ball
M.SET = 4 -- a kick-off, or his side's throw-in or corner taker
M.PASS = 5 -- the man his side's pass is for, at the strike (ON THE RECEIVER AT THE PASS)

--- ctl.since stops counting here (it only has to outlast every knob).
M.SINCE_MAX = 1000000

--- The mode's switching rule, or nil (none: only `drive` hands over). Set
-- once by match/sim/fixture.lua when it is loaded (code, not state):
--   switcher(state, ctl, raw, press) -> id (0 = stay), how, chain
-- raw = the controller's frame this tick (nil = none), press = true on the
-- tick its Triangle goes down.
M.switcher = nil

-- Scratch, rewritten before every read and never carried between ticks: the
-- frames handed to each team's brain, and a frame with the buttons held up;
-- the frame chosen for each pad slot and whether a controller drives it.
local frames = { {}, {} }
local held_up = { mx = 0, my = 0, kick = false, through = false, reset = false }
local chosen = {}
local human = {}
local free = {} -- by pad slot: ANY WAY, his pad is not snapped this tick (written before it is read)
local brains = {} -- by pad slot: THE COMPUTER'S THUMB (match/sim/thumb.lua), his brain's own frame this tick, or false (written before it is read)
local heading = {} -- by controller: its press this tick is a header (written before it is read)
local recv_frame = { mx = 0, my = 0, kick = false, through = false, reset = false }
local bend_frame = { mx = 0, my = 0, kick = false, through = false, reset = false }
local wait_frame = { mx = 0, my = 0, kick = false, through = false, reset = false } -- (never written)

--- Is the match stopped (every pad neutral)? A kick-off pause, a penalty's
-- pause, half-time, full time.
function M.stopped(state)
	local fx = state.fixture
	return fx.pause > 0 or fx.phase == "half_time" or fx.phase == "full_time" or penalty.paused(state) or free_kick.paused(state)
end

-- out[1..n] neutral frames, nothing beyond n.
local function neutral(out, n)
	for i = 1, n do
		local f = out[i]
		if f == nil then
			f = {}
			out[i] = f
		end
		f.mx, f.my = 0, 0
		f.kick, f.through, f.reset = false, false, false
	end
	for i = #out, n + 1, -1 do
		out[i] = nil
	end
end

--- The controller driving the player with this id, or 0.
function M.driver(state, id)
	local control = state.control
	for c = 1, #control do
		if control[c].player == id then
			return c
		end
	end
	return 0
end

--- Controller c takes over the outfield player `id` of its own team, if
-- nobody else drives him (or its keeper, with a ball a team-mate kicked to
-- him at his feet: THE PASS BACK, M.keeper_his). Clears both pads and makes the controller let go
-- of its buttons first (see the header). Only call it inside a step (or
-- while a match is being set up). Returns true if it switched.
function M.assign(state, c, id, keep_at)
	local ctl = state.control[c]
	local players = state.players
	local p = players[id]
	if ctl == nil or p == nil or p.id ~= id or p.team ~= ctl.team then
		return false
	end
	if p.role ~= "outfield" and not M.keeper_his(state, p) then
		return false -- (his keeper only with the ball at his feet: THE PASS BACK, plan 82 B)
	end
	if ctl.player == id or M.driver(state, id) ~= 0 then
		return false
	end
	local pads = state.pads
	local old = players[ctl.player]
	if old ~= nil and old.slot ~= 0 then -- (an outfield man, or his keeper: THE PASS BACK, plan 82 B)
		kick.press_handover(state, old, ctl) -- his press is over (kick.lua, THE PRESS STRIKE)
	end
	if old ~= nil and old.slot ~= 0 and pads[old.slot] ~= nil then
		input.clear(pads[old.slot])
	end
	local b = state.ball
	if old ~= nil and b.at_ticks > 0 and b.at_player == old.id and not keep_at then
		kick.cancel_aftertouch(b) -- his stick has let go of the ball (not his pass's: ON THE RECEIVER AT THE PASS)
	end
	if pads[p.slot] ~= nil then
		input.clear(pads[p.slot])
	end
	ctl.player = id
	ctl.wait_up = 1
	ctl.mem, ctl.mem_up = 0, 0 -- (M.read carries a remembered press over a rule-4 hand-over itself)
	return true
end

--- Controller c takes over `id` (control.assign) and notes how (M.HAND,
-- M.AUTO, M.BALL or M.SET) and, for Triangle, how far down the list this
-- press went (chain). Returns true if it switched.
function M.switch_to(state, c, id, how, chain)
	if not M.assign(state, c, id, how == M.PASS) then
		return false
	end
	local ctl = state.control[c]
	ctl.since = 0
	ctl.how = how
	ctl.chain = (how == M.HAND) and (chain or 0) or 0
	ctl.rv, ctl.rv_dir = (how == M.PASS) and 1 or 0, 0 -- (M.read sets rv_dir: ON THE RECEIVER AT THE PASS)
	return true
end

--- Give team `team` the brain called `name` and let it build fresh memory.
-- Called by the mode's setup and, between steps, by match/api.lua (a brain
-- swap). Returns true, or false if there is no such brain.
function M.set_brain(state, team, name)
	local brain = registry.get(name)
	if brain == nil or (team ~= 1 and team ~= 2) then
		return false
	end
	local fx = state.fixture
	fx.brains[team] = name
	fx.brain_versions[team] = brain.VERSION
	state.minds[team] = {}
	brain.setup(state, team)
	return true
end

--- Set up the controllers and the brains of a fresh team match.
--   brains   { name of team 1's brain, name of team 2's }
--   humans   array of { team, player = index in that team's squad }; entries
--            that name no such player, or one already driven, are skipped
function M.setup(state, brains, humans)
	local fx = state.fixture
	state.minds = { {}, {} }
	state.control = {}
	fx.brains = { "none", "none" }
	fx.brain_versions = { 0, 0 }
	for team = 1, 2 do
		if not M.set_brain(state, team, brains and brains[team]) then
			M.set_brain(state, team, "none")
		end
	end
	if type(humans) ~= "table" then
		return
	end
	for h = 1, #humans do
		local spec = humans[h]
		local team = type(spec) == "table" and spec.team
		local squad = (team == 1 or team == 2) and fx.squads[team]
		local id = squad and squad[spec.player]
		if id ~= nil and M.driver(state, id) == 0 then
			state.control[#state.control + 1] = kick.init_press({ team = team, player = id, wait_up = 1, since = 0, how = 0, chain = 0, tri = 0, kb = 0, mem = 0, mem_up = 0, kp = 0, kp_dir = 0, kp_n = 0, kp_up = 0, kp_cmd = 0, kp_ticks = 0, kp_set = 0, rv = 0, rv_dir = 0, sp = 0, cand = 0, cand_n = 0 })
		end
	end
end

-- The frame controller ctl sends this tick, with its buttons held up while
-- it still has to let go of them after a hand-over. Under the press strike
-- a press that took a restart goes on over the let-go the taking asks for
-- (kick.lua RESTARTS: ctl.ps_rs while kick.press_live); when it is over
-- the let-go holds as ever.
local function human_frame(ctl, raw)
	if ctl.ps_rs == 1 and not kick.press_live(ctl) then
		ctl.ps_rs = 0
	end
	if type(raw) ~= "table" then
		ctl.wait_up = 0
		return nil
	end
	if ctl.wait_up == 1 then
		if ctl.ps_rs == 1 then
			return raw
		end
		if raw.kick == true or raw.through == true then
			held_up.mx, held_up.my = raw.mx, raw.my
			held_up.reset = raw.reset
			return held_up
		end
		ctl.wait_up = 0
	end
	return raw
end

-- THE REMEMBERED PRESS (see the header), kept up to date before this tick's
-- hand-overs from the controller's frame f (nil = none).
local function remember(state, ctl, f)
	local fx = state.fixture
	local down = f ~= nil and f.kick == true
	local press = down and ctl.kb == 0
	ctl.kb = down and 1 or 0
	if press then
		-- a new press: remembered while his side's pass is on its way (not
		-- once he has taken its man over: then it is that man's own press)
		if fx.pass_by ~= 0 and fx.pass_team == ctl.team and (ctl.rv or 0) ~= 2 then
			ctl.mem, ctl.mem_up = 1, 0
		else
			ctl.mem, ctl.mem_up = 0, 0
		end
		return
	end
	if ctl.mem == 0 then
		return
	end
	if fx.pass_by == 0 then
		-- the pass is over: kept only while a team-mate has it at his feet
		local b = state.ball
		local o = b.owner ~= 0 and state.players[b.owner] or nil
		if o == nil or o.team ~= ctl.team or o.role ~= "outfield" or o.id == ctl.player then
			ctl.mem, ctl.mem_up = 0, 0
			return
		end
	end
	if ctl.mem == 1 then
		if not down then
			ctl.mem, ctl.mem_up = 2, 0 -- let go this tick
		end
	elseif (ctl.rv or 0) == 1 and fx.pass_by ~= 0 and fx.pass_to == ctl.player then
		return -- ON THE RECEIVER AT THE PASS: kept while it is on its way to him
	else
		ctl.mem_up = ctl.mem_up + 1
		if ctl.mem_up > whole(state.cfg.fixture.press_keep_ticks, 0) then
			ctl.mem, ctl.mem_up = 0, 0
		end
	end
end

-- THE KEEPER'S BALL IS YOURS (see the header): what controller c's keeper is
-- to it this tick, and its stick and button for him, from its frame f (nil
-- = none).
local function keeper_yours(state, c, ctl, f, deadzone, tri_press)
	local fx = state.fixture
	local fc = state.cfg.fixture
	local control = state.control
	local b = state.ball
	local was = ctl.kp
	local kp = 0
	local on = fc.keeper_yours
	local kid = fx.keepers and fx.keepers[ctl.team] or 0
	if type(on) == "number" and on >= 1 and kid ~= 0 then
		if b.held_by == kid then
			kp = (was == 3) and 3 or 1
		elseif (was == 1 or was == 2) and b.at_player == kid and b.at_ticks > 0 then
			kp = 2
		end
		for o = 1, c - 1 do
			if control[o].team == ctl.team then
				kp = 0 -- the side's first controller has him
			end
		end
	end
	if kp == 1 and was ~= 1 then
		ctl.kp_n, ctl.kp_up, ctl.kp_cmd, ctl.kp_ticks, ctl.kp_set = 0, 0, 0, 0, 0
	end
	ctl.kp = kp
	ctl.kp_dir = 0
	if kp ~= 1 and kp ~= 2 then
		ctl.kp_n, ctl.kp_cmd = 0, 0
		return
	end
	if f ~= nil and type(f.mx) == "number" and type(f.my) == "number" and f.mx == f.mx and f.my == f.my then
		ctl.kp_dir = trig.snap8(vec.clamp(f.mx, -1, 1), vec.clamp(f.my, -1, 1), deadzone)
	end
	if kp == 2 then
		return
	end
	ctl.kp_ticks = ctl.kp_ticks + 1 -- (counted only: there is no limit, the keeper waits for him)
	if ctl.kp_cmd ~= 0 then
		return -- waiting for the keeper to be on his feet
	end
	local down = f ~= nil and f.kick == true
	if tri_press and not down and ctl.kp_n == 0 then
		ctl.kp_cmd = 3 -- Triangle: the high through ball out of his hands
		return
	end
	if ctl.kp_up == 0 then
		if not down then
			ctl.kp_up = 1
		end
		return
	end
	if down then
		ctl.kp_n = ctl.kp_n + 1
		if ctl.kp_n >= kick.hold_ticks(state.cfg) then
			ctl.kp_cmd, ctl.kp_n, ctl.kp_up = 2, 0, 0 -- the hold: the kick out of his hands
		end
	elseif ctl.kp_n > 0 then
		ctl.kp_cmd, ctl.kp_n = 1, 0 -- the tap: the throw
	end
end

-- A remembered press (mem, as it was before the hand-over) counts for the
-- team-mate ctl has just been handed with the ball (see the header). old_id
-- is the player he left, f his frame this tick.
local function carry(state, ctl, old_id, f, mem)
	local players = state.players
	local old = players[old_id]
	if old ~= nil and old.role == "outfield" then
		old.swing_ticks = 0 -- the swing this press opened on the man he left
	end
	if mem == 1 then
		-- still down: a press from this tick on (lost if Triangle is down too)
		if f ~= nil and f.kick == true and f.through ~= true then
			ctl.wait_up = 0
		end
	else
		kick.swing(state, players[ctl.player], kick.PASS) -- let go: his first-time tap
	end
end

-- KEEP IN (see the header): brain frame f of CPU man p, its stick cut at the
-- lines. hl, hw the lines, reach how far he may still go before he must
-- let go.
local function keep_in(p, f, hl, hw, reach)
	local mx, my = f.mx, f.my
	if mx == 0 and my == 0 then
		return
	end
	local cut = false
	if (mx > 0 and p.x + reach > hl) or (mx < 0 and p.x - reach < -hl) then
		mx, cut = 0, true
	end
	if (my > 0 and p.y + reach > hw) or (my < 0 and p.y - reach < -hw) then
		my, cut = 0, true
	end
	if cut then
		-- what is left is one of the 4 straight ways, or nothing
		f.mx = (mx > 0 and 1) or (mx < 0 and -1) or 0
		f.my = (my > 0 and 1) or (my < 0 and -1) or 0
	end
end

-- THE BOX IS CLEAR AT A GOAL KICK (see the header): the side whose goal
-- kick it is (or is about to be) and the goal it is at; 0 when there is
-- none or the key is off.
local function goal_kick_side(state)
	local fx = state.fixture
	local on = state.cfg.fixture.goal_kick_clear
	if type(on) ~= "number" or on < 1 then
		return 0, nil
	end
	local players = state.players
	local gi = 0
	if fx.goal_kick ~= nil and fx.goal_kick ~= 0 then
		local k = players[fx.goal_kick]
		gi = k and k.k_goal or 0
	elseif fx.out_wait ~= nil and fx.out_wait > 0 and fx.out_kind == 3 then
		gi = fx.out_gi
	end
	local g = state.geom.goals[gi]
	if g == nil or fx.keepers == nil then
		return 0, nil
	end
	for t = 1, 2 do
		local k = players[fx.keepers[t]]
		if k ~= nil and k.k_goal == gi then
			return t, g
		end
	end
	return 0, nil
end

-- Scratch: the frame of a man kept out of the box, by pad slot.
local box_frames = {}

-- Is (x, y) inside goal g's penalty area, grown by m?
local function in_box(geom, g, x, y, m)
	if y < 0 then
		y = -y
	end
	return g.side * x > geom.penalty_area_x - m and y < geom.penalty_area_half_width + m
end

-- The frame of outfield man p of the side that must stay out of goal g's
-- penalty area: f (his controller's or his brain's; nil = none) with its
-- stick overruled as the header says.
local function box_frame(state, p, f, g)
	local geom = state.geom
	local m = state.cfg.player.body_radius
	if not (m > 0) then
		m = 0
	end
	local mx, my = 0, 0
	if f ~= nil and type(f.mx) == "number" and type(f.my) == "number" then
		mx = (f.mx > 0 and 1) or (f.mx < 0 and -1) or 0
		my = (f.my > 0 and 1) or (f.my < 0 and -1) or 0
	end
	local inside = in_box(geom, g, p.x, p.y, m)
	if not inside then
		if mx == 0 and my == 0 then
			return f
		end
		-- would his stick take him in before he could stop?
		local v = player.top_speed(state.cfg, p)
		local dec = state.cfg.player.decel
		local reach = v * state.dt
		if dec > 0 then
			reach = reach + v * v / (2 * dec)
		end
		local nx, ny = p.x + mx * reach, p.y + my * reach
		if not in_box(geom, g, nx, ny, m) then
			return f
		end
		if my ~= 0 and not in_box(geom, g, p.x, ny, m) then
			mx = 0 -- along the box's front line
		elseif mx ~= 0 and not in_box(geom, g, nx, p.y, m) then
			my = 0 -- along its side
		else
			mx, my = 0, 0
		end
	end
	local out = box_frames[p.slot]
	if out == nil then
		out = {}
		box_frames[p.slot] = out
	end
	if inside then
		-- straight out by the nearest line: the front, or the side he is nearer
		local front = g.side * p.x - (geom.penalty_area_x - m)
		local ay = p.y
		if ay < 0 then
			ay = -ay
		end
		local side = geom.penalty_area_half_width + m - ay
		if front <= side then
			mx, my = -g.side, 0
		else
			mx, my = 0, (p.y < 0) and -1 or 1
		end
		out.kick, out.through = false, false
	else
		out.kick = f ~= nil and f.kick == true
		out.through = f ~= nil and f.through == true
	end
	out.mx, out.my = mx, my
	out.reset = f ~= nil and f.reset == true
	return out
end

----------------------------------------------------------------------------
-- THE PASS BACK TO THE KEEPER (plan 82 B; match/sim/back_pass.lua)
--   * A keeper has a pad in the team match (slot = his id, like everybody).
--     It is neutral except while he plays a ball a team-mate kicked to him
--     with his feet (back_pass.on), and while a person drives him.
--   * A PERSON IS GIVEN HIS KEEPER (fixture.lua SWITCHING, THE PASS BACK):
--     the tick his side's keeper has such a ball at his feet, control moves
--     to the keeper (M.keeper_his: control.assign takes a keeper then and
--     only then). The person drives him exactly as an outfield man: his
--     frame is the keeper's pad (with the let-go after a hand-over). He
--     stays on him while the ball is at his feet, while his swing is open
--     and while his stick may still bend the kick he struck (the person's
--     stick goes on into the keeper's pad for it); then the mode gives him
--     an outfield man again and the keeper is keeper.lua's.
--   * Anybody else's keeper playing it with his feet: match/sim/
--     keeper_feet.lua fills his pad (he comes to the ball; the computer's
--     keeper plays it; on a person's side he waits, neutral).
-- (Kept apart here so plan 82 A's switching rules merge round it.)
----------------------------------------------------------------------------

--- May a controller take over keeper p now (THE PASS BACK)? Only with a
-- ball a team-mate kicked to him at his feet.
function M.keeper_his(state, p)
	return p.role == "keeper" and back_pass.on(state, p) and state.ball.owner == p.id
end

local keeper_frame = {}

-- The keepers' pads (see THE PASS BACK above). inputs: this tick's frames;
-- paused: every pad neutral.
local function keeper_pads(state, inputs, paused, deadzone)
	local fx = state.fixture
	local players = state.players
	local pads = state.pads
	local control = state.control
	for t = 1, 2 do
		local k = players[fx.keepers[t] or 0]
		local pd = k ~= nil and pads[k.slot] or nil
		if pd ~= nil then
			local f = nil
			if not paused then
				local c = M.driver(state, k.id)
				if c > 0 then
					f = human_frame(control[c], inputs and inputs[c])
				elseif back_pass.on(state, k) then
					local person_side = false
					for o = 1, #control do
						person_side = person_side or control[o].team == k.team
					end
					f = keeper_feet.frame(state, k, keeper_frame, person_side)
				end
			end
			input.apply(pd, f, deadzone)
		end
	end
end

--- World step 2 in the team mode (see the header). `probe` is handed to the
-- brains untouched (nil in normal play).
function M.read(state, inputs, probe)
	local fx = state.fixture
	local players = state.players
	local pads = state.pads
	local control = state.control
	local deadzone = state.cfg.player.stick_deadzone
	if type(inputs) ~= "table" then
		inputs = nil
	end

	-- 1. hand-overs: a frame's `drive`, then the mode's switching rule
	local switcher = M.switcher
	for c = 1, #control do
		local ctl = control[c]
		local f = inputs and inputs[c]
		if type(f) ~= "table" then
			f = nil
		end
		if ctl.since < M.SINCE_MAX then
			ctl.since = ctl.since + 1
		end
		local tri = (f ~= nil and f.through == true) and 1 or 0
		local press = tri == 1 and ctl.tri == 0
		ctl.tri = tri
		local down = f ~= nil and f.kick == true and ctl.kb == 0 -- (the kick button goes down this tick)
		heading[c] = false
		-- ON THE RECEIVER AT THE PASS (see the header): the pass to the man
		-- he drives is over with that man on the ball, and a press made
		-- while it came counts for him now (as THE REMEMBERED PRESS)
		local arrived = 0
		if (ctl.rv or 0) ~= 0 and (fx.pass_by == 0 or fx.pass_to ~= ctl.player or fx.pass_team ~= ctl.team) then
			if ctl.rv == 1 and fx.pass_by == 0 and ctl.mem ~= 0 and state.ball.owner == ctl.player then
				arrived = ctl.mem
			end
			ctl.rv, ctl.rv_dir = 0, 0
		end
		remember(state, ctl, f)
		if arrived ~= 0 then
			carry(state, ctl, 0, f, arrived)
			ctl.mem, ctl.mem_up = 0, 0
		end
		keeper_yours(state, c, ctl, f, deadzone, press)
		if ctl.kp == 1 then
			press = false -- his Triangle is the keeper's, not a switch
		end
		local cp = players[ctl.player]
		if cp ~= nil and (cp.run_lock or 0) ~= 0 then
			press = false -- the keeper has his man: no switching away (plan 65, player.lua)
		end
		if f ~= nil and type(f.drive) == "number" then
			M.switch_to(state, c, f.drive, M.HAND, 0)
		end
		if switcher ~= nil then
			local id, how, chain = switcher(state, ctl, f, press)
			if id ~= nil and id ~= 0 and id ~= ctl.player then
				local from, mem, mem_up = ctl.player, ctl.mem, ctl.mem_up
				if M.switch_to(state, c, id, how, chain) then
					if how == M.BALL and mem ~= 0 then
						carry(state, ctl, from, f, mem)
					elseif how == M.PASS then
						ctl.mem, ctl.mem_up = mem, mem_up -- (a press as he is handed him is kept for him)
					end
				end
			end
		end
		if ctl.rv == 1 then
			-- ON THE RECEIVER AT THE PASS (see the header): the game runs
			-- him to it until the stick is pushed a way it was not held at
			-- the strike (or any way, once it has been through neutral); a
			-- press waiting for him keeps him the game's, the stick then
			-- its aim
			local d = 0
			if f ~= nil then
				d = trig.snap8(vec.clamp(f.mx or 0, -1, 1), vec.clamp(f.my or 0, -1, 1), deadzone)
			end
			local b = state.ball
			local bending = fx.pass_by ~= 0 and b.at_ticks > 0 and b.at_player == fx.pass_by -- (his stick still bends his pass)
			if ctl.since == 0 or ctl.mem ~= 0 or d == 0 or bending then
				ctl.rv_dir = d -- (handed him this tick: the stick as it is held)
			elseif d ~= ctl.rv_dir then
				ctl.rv = 2 -- he takes him over
			end
		end
		if down and ctl.kp == 0 and not M.stopped(state) and not (cp ~= nil and slide.busy(state, cp)) then -- (not off a man on his way in a sliding tackle, plan 77)
			-- A HEADER OR A VOLLEY (match/sim/head.lua, plan 68): the press is for
			-- the man he drives if that man can get to the ball first time, else for the
			-- team-mate who can, who is his from now; not waiting for any
			-- let-go (it has just gone down), nor remembered
			local dir = trig.snap8(vec.clamp(f.mx or 0, -1, 1), vec.clamp(f.my or 0, -1, 1), deadzone)
			local id = head.who(state, ctl.team, ctl.player, dir)
			if id ~= 0 and (id == ctl.player or M.switch_to(state, c, id, M.AUTO, 0)) then
				heading[c] = true
				ctl.wait_up = 0
				ctl.mem, ctl.mem_up = 0, 0
			end
		end
	end

	-- the test ratings (plan 70): whoever is driven from this tick has the
	-- driven man's
	ratings.apply(state)

	-- 2. every brain decides before anybody moves (not the brain of a side
	-- whose outfield players are out of the match: fixture.lua HIDE
	-- OPPOSITION; their frames stay neutral)
	for team = 1, 2 do
		local out = frames[team]
		neutral(out, #fx.squads[team])
		if fx.hide ~= team then
			registry.get(fx.brains[team]).pads(state, team, out, probe)
		end
	end

	-- 3. the pads
	local paused = M.stopped(state)
	-- ANY WAY (this repo's spike; fixture.any_way, any_way_cpu): is the stick
	-- of a man a person drives snapped to the 8 ways, and a man's the game runs?
	local any_h = whole(state.cfg.fixture.any_way or 0, 0) >= 1
	local any_c = whole(state.cfg.fixture.any_way_cpu or 0, 0) >= 1
	-- THE COMPUTER'S THUMB (match/sim/thumb.lua): what a brain asks of the
	-- stick of an outfield man of its own goes through a thumb first
	local thumbs = thumb.on(state.cfg)
	-- KEEP IN (see the header)
	local kin = whole(state.cfg.fixture.keep_in or 0, 0) >= 1 and race.edges(state) == true
	local hl, hw, reach = 0, 0, 0
	local taker = 0
	if kin then
		hl, hw = state.geom.half_length, state.geom.half_width
		local rs = fx.restart
		taker = (rs ~= nil) and rs.taker or 0
	end
	-- THE MAN IT IS FOR (match/sim/receive.lua, fixture.receive): 0 = nobody
	local recv = receive.receiver(state)
	-- ON THE RECEIVER AT THE PASS: while his stick still bends the pass he
	-- has just struck, the passer's stick is still his (no buttons)
	local bend_id = 0
	do
		local b = state.ball
		local by = fx.pass_by
		if by ~= 0 and b.at_ticks > 0 and b.at_player == by then
			for c = 1, #control do
				local ctl = control[c]
				local raw = inputs and inputs[c]
				if (ctl.rv or 0) ~= 0 and ctl.team == fx.pass_team and type(raw) == "table" and M.driver(state, by) == 0 then
					bend_id = by
					bend_frame.mx, bend_frame.my = raw.mx, raw.my
				end
			end
		end
	end
	-- THE BOX IS CLEAR AT A GOAL KICK (see the header): 0 = no goal kick
	local box_team, box_goal = goal_kick_side(state)
	for team = 1, 2 do
		local squad = fx.squads[team]
		local out = frames[team]
		for i = 1, #squad do
			local p = players[squad[i]]
			local f = out[i]
			f.reset = false
			local c = M.driver(state, p.id)
			if c > 0 and (control[c].kp == 1 or control[c].kp == 2) then
				-- THE KEEPER'S BALL IS YOURS: his stick and button are his
				-- keeper's; this man is his brain's until the keeper is done
				control[c].wait_up = 1
				c = 0
			end
			local own = c > 0 -- (ANY WAY: is his frame a person's stick?)
			if p.id == bend_id then
				f = bend_frame -- (ON THE RECEIVER AT THE PASS: his stick bends his pass)
				own = true
			end
			if p.id == recv and not (c > 0 and (heading[c] or p.head ~= nil or control[c].rv == 2)) then
				-- the game brings him to the ball, whoever drives him (until a
				-- person on him has taken him over: ON THE RECEIVER AT THE
				-- PASS); a person on him lets go of his buttons first when it
				-- is over
				if c > 0 then
					human_frame(control[c], inputs and inputs[c])
					control[c].wait_up = 1
					c = 0
				end
				f = receive.frame(state, p, recv_frame)
				own = false
			elseif c > 0 and control[c].rv == 1 and not (heading[c] or p.head ~= nil) then
				-- ON THE RECEIVER AT THE PASS, a through ball's or a high
				-- ball's man: his brain runs him onto it until the person
				-- takes him over
				human_frame(control[c], inputs and inputs[c])
				control[c].wait_up = 1
				c = 0
				own = false
			end
			if c > 0 then
				f = human_frame(control[c], inputs and inputs[c])
			elseif kin and p.id ~= taker and p.id ~= state.ball.owner and p.run_back == 0 and p.swing_ticks == 0
				and not (state.ball.at_player == p.id and state.ball.at_ticks > 0) then
				local v = player.top_speed(state.cfg, p)
				local dec = state.cfg.player.decel
				reach = v * state.dt
				if dec > 0 then
					reach = reach + v * v / (2 * dec)
				end
				keep_in(p, f, hl, hw, reach)
			end
			if box_team ~= 0 and team ~= box_team and not p.out then
				f = box_frame(state, p, f, box_goal)
			end
			if c == 0 and p.id == state.ball.owner and kick.waits(state, p) then
				f = wait_frame -- MY MEN WAIT FOR ME (see the header)
			end
			if paused then
				f = nil
			end
			chosen[p.slot] = f or false
			human[p.slot] = c > 0
			brains[p.slot] = (thumbs and not own and f == out[i]) and f or false
			if own then
				free[p.slot] = any_h
			else
				free[p.slot] = any_c
			end
		end
	end
	if not paused then
		restart.step(state, chosen, human)
	end
	local apply = input.apply
	for team = 1, 2 do
		local squad = fx.squads[team]
		for i = 1, #squad do
			local p = players[squad[i]]
			local slot = p.slot
			local f = chosen[slot]
			if f == false then
				f = nil
			end
			if thumbs then
				if f ~= nil and f == brains[slot] and thumb.takes(state, p, f) then
					thumb.step(state, pads[slot], f, deadzone)
				else
					thumb.follow(pads[slot], f, deadzone)
				end
			elseif pads[slot].th_x ~= nil then
				thumb.clear(pads[slot])
			end
			apply(pads[slot], f, deadzone, free[slot])
			chosen[slot] = false -- scratch: nothing kept to the next tick
		end
	end
	-- THE PASS BACK (plan 82 B): the keepers' pads
	keeper_pads(state, inputs, paused, deadzone)
end

local function is_num(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

--- True when the control and brain tables of state `s` (a snapshot about to
-- be restored) are whole: every controller drives an outfield player of its
-- team, and each team's brain exists at the version its memory was made by.
function M.check(s)
	local fx = s.fixture
	if type(s.control) ~= "table" or type(s.minds) ~= "table" or type(fx.brains) ~= "table" or type(fx.brain_versions) ~= "table" then
		return false
	end
	for team = 1, 2 do
		local brain = registry.get(fx.brains[team])
		if brain == nil or fx.brain_versions[team] ~= brain.VERSION or type(s.minds[team]) ~= "table" then
			return false
		end
	end
	for c = 1, #s.control do
		local ctl = s.control[c]
		if type(ctl) ~= "table" or not is_num(ctl.team) or not is_num(ctl.player) or not is_num(ctl.wait_up) then
			return false
		end
		if not is_num(ctl.since) or not is_num(ctl.how) or not is_num(ctl.chain) or not is_num(ctl.tri) then
			return false
		end
		if (ctl.kb ~= 0 and ctl.kb ~= 1) or (ctl.mem ~= 0 and ctl.mem ~= 1 and ctl.mem ~= 2) or not is_num(ctl.mem_up) then
			return false
		end
		if (ctl.ps ~= kick.PS_NONE and ctl.ps ~= kick.PS_SWING and ctl.ps ~= kick.PS_PUNT and ctl.ps ~= kick.PS_SHOT and ctl.ps ~= kick.PS_THROW) or not is_num(ctl.ps_dir)
			or not is_num(ctl.ps_fx) or not is_num(ctl.ps_fy) or not is_num(ctl.ps_hx) or not is_num(ctl.ps_hy) or not is_num(ctl.ps_bx) or not is_num(ctl.ps_by) then
			return false
		end
		if not is_num(ctl.ps_n) or (ctl.ps_rs ~= 0 and ctl.ps_rs ~= 1) or (ctl.tps ~= 0 and ctl.tps ~= 1) or not is_num(ctl.tps_q)
			or not is_num(ctl.tps_dir) or not is_num(ctl.tps_fx) or not is_num(ctl.tps_fy) then
			return false
		end
		if (ctl.rv ~= nil and ctl.rv ~= 0 and ctl.rv ~= 1 and ctl.rv ~= 2) or (ctl.rv_dir ~= nil and not is_num(ctl.rv_dir)) or (ctl.sp ~= nil and not is_num(ctl.sp)) or (ctl.cand ~= nil and not is_num(ctl.cand)) or (ctl.cand_n ~= nil and not is_num(ctl.cand_n)) then
			return false -- (absent in a snapshot from before plan 79: none)
		end
		if not is_num(ctl.kp) or not is_num(ctl.kp_dir) or not is_num(ctl.kp_n) or not is_num(ctl.kp_up) or not is_num(ctl.kp_cmd) or not is_num(ctl.kp_ticks) or not is_num(ctl.kp_set) then
			return false
		end
		local p = s.players[ctl.player]
		if type(p) ~= "table" or (p.role ~= "outfield" and p.role ~= "keeper") or p.team ~= ctl.team then
			return false -- (his keeper: THE PASS BACK, plan 82 B)
		end
	end
	return true
end

return M
