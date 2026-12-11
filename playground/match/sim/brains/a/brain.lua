-- match/sim/brains/a/brain.lua
-- Brain "a": the baseline brain (plan 32, Architecture 5), FIRST CUT.
-- Decide slowly, act every tick.
--
-- DECIDE. Each player takes a look every brain_a.think_ticks (his reaction
-- time), the man on the ball every carrier_think_ticks, staggered by squad
-- index so a team never all looks on one tick. Opposite numbers of the two
-- teams look on the same tick: staggered by roster id instead (which
-- alternates the teams), team 1 always looked a tick or two before team 2
-- and had most of the ball. He also looks at once when he
-- has just won or lost the ball, or when his kick has gone, or when the
-- team has just given him a channel to run in or taken it away (run.lua:
-- the runs start on the tick the ball is won). At a look he
-- scores the intents open to him and keeps the best, but drops the one he
-- has only for one better by brain_a.switch_margin, so he does not dither.
-- A player the team has just made its first man looks at once too (the
-- receiver of a pass sets off as it is struck), and so does the one it
-- has just stopped being.
-- Ties go to the first in the list below (and to the lower roster index).
--   off the ball: shape (hold your place; the default), go (the ball is
--                 loose and you are our first man), press (they have it and
--                 you are our first man, or with brain_a.pressers 2 the
--                 second of the pair: press.lua THE PAIR), support (we have it: offer on one
--                 of the carrier's 8 lines), run (we have it: up to
--                 brain_a.runners front men run in behind their back line,
--                 one to a channel, then on into the box), mark (their
--                 restart, or their ball in open play: pick up a man near
--                 the spot / in your area), block (they have it: step into
--                 one of their carrier's pass lines that is on), cover
--                 (they have it, and only one presses: our second man goes
--                 goal side of the presser)
--   restart:      the taker of our throw-in, corner or kick-off chooses
--                 every tick (restart.lua), whatever else is going on
--   on the ball:  carry (one of 8 ways), pass (one of 8 lines), through (the
--                 through ball, Triangle, along one of 8 facings), strike
--                 (one of 8 facings that gives a line on goal, struck straight or bent: bend.lua), in the fixed order
--                 of worth.lua (a clear shot, a ball forward, a run ahead, a
--                 safe ball, any run): the knobs only order choices within
--                 one step; and hopeful (the hopeful ball at a dead end,
--                 hopeful.lua)
-- A pass or a strike, once chosen, is carried out to the end (the press,
-- then the follow-through that keeps the line: pad.lua).
-- THE COMPUTER FACES IT FIRST (plan 52, face.lua): on the ball he chooses
-- only from the ways he may face (never more than 90 degrees from a way he
-- faced with this ball in the last turn_back_ticks), a backstop where his
-- pad is written makes a forbidden stick push impossible, and a pass or
-- through ball is pressed only along the way he has faced for face_ticks
-- (TURN FIRST, in look_on).
-- AT A KICK-OFF, until it is kicked (match/sim/restart.lua, THE KICK-OFF):
-- the taker plays it as he plays a corner (restart.lua here: a ball to a
-- team-mate, never a run with it). Everybody else stands on his kick-off
-- spot, in formation, until it is kicked (the owner, 29 Nov 2026, of both
-- sides walking up to the halfway line while the kick-off waited: "they
-- should just stay in formation"): his intent is kept but does not move
-- him, and the spot is only moved if the match would not let him stand
-- there (restart.kickoff_place: ours in our half, theirs in their half
-- outside the centre circle). Before, wherever an intent would take him
-- was moved to the nearest place he may stand, which with the ball on the
-- centre spot put half of each side on the halfway line.
-- ACT. Between looks the kept intent drives his pad every tick (the shared
-- pad driver, match/sim/brains/pad.lua), with its target worked out afresh
-- from the latest facts (perception, match/sim/perceive.lua).
-- ON THE PITCH AND ONSIDE (plan 46, keep.lua): a man off the ball drives
-- through keep.pad, so every point any intent sends him to is kept
-- brain_a.edge inside the lines and, holding shape, offering or running
-- while our man has the ball, onside by brain_a.onside_gap (and his kept
-- target, mind.tx / ty, with it). The man on the ball and the taker of our
-- restart drive the shared pad driver as before.
--
-- TEAM AWARENESS. Who is our first man (the one who goes for a loose ball
-- or presses) is read from perception and kept in the team's memory: it is
-- handed to a team-mate only when he can get to the ball first_margin_ticks
-- sooner, and taken afresh whenever the ball has just been struck, has a
-- new owner, is ours, or the play restarted. While a pass of ours is on
-- its way to a named man (a sought tap or a through ball: fixture.lua THE
-- PASS ON ITS WAY) he is our first man, unless he clearly cannot get it. A man who has just had the
-- ball taken off him (still locked out of taking it back, take.lua) is not
-- made first man while another of us can go: he does not chase his robber.
-- TWO GO IN (brain_a.second_goes_in 1, press.lua THE SECOND GOES IN):
-- while their man has the ball, a person's man of ours within press_stay of
-- it is our first man, one further away never is (the soonest CPU man is),
-- and a man beaten in a challenge is not (the soonest of the rest is).
-- SOMEBODY ALWAYS GOES (brain_a.free_ball 1, plan 79; the owner, 30 Nov
-- 2026: "i've seen moments when the ball is in space on the pitch and no
-- opposition player (or my own team player) is moving towards it. That
-- should never happen"): while the ball is loose one man of each side goes
-- for it, the first man. A person's man is our first man only while he is
-- at it (A PERSON AT THE BALL) and gets there no more than
-- brain_a.person_close_ticks after the soonest CPU man of ours; when
-- perception's first is a person's man who is not, the soonest CPU man of
-- ours goes instead (kept while no other is first_margin_ticks sooner;
-- not while our pass is on its way to that person's man: it is his), and
-- so he does when our first man cannot move yet (watching his kick, on
-- the floor, getting up from a slide: perception's wait). A PERSON TAKES
-- HIM TO IT (plan 80, with fixture.switch_best): a person's man who is the
-- best placed for a loose ball, or for their man on the ball (press.lua),
-- or nearly (fixture.switch_better_ticks), and is running at it, is our
-- first man however far off: the CPU does not send another to the same
-- job (with Pressers 2 the pair's second still goes in on their man). A
-- pass of theirs played into space (to nobody) is a free ball too: THEIR
-- PASS ON ITS WAY below keeps us back only from one played to a man.
-- 0 = as before.
-- THEIR PASS ON ITS WAY (fixture.no_cut_out, plan 50; the owner, 25 Nov
-- 2026: "they should just respond to where it ends up"): while a pass of
-- theirs is alive (fixture.lua A PASS IS NEVER CUT OUT: we could not take
-- it anyway) we have no first man and no pair: nobody of ours goes for the
-- ball, moves to meet its path or steps into its line (go and press are
-- for our first man and the pair only, cover for a man pressing, and
-- under this rule nobody blocks a line at all, block.lua: a pass runs on
-- through a man in it). Everybody keeps his place or his man (shape,
-- mark: a marker stays with his man, so he may be near the receiver when
-- it arrives). The tick it is over the team reacts: their man has it (our
-- first man and the pair go in, as ever) or it is a loose ball (our first
-- man goes for it, as ever).
-- OUR SHOT ON ITS WAY: while a shot one of us struck (his strike, not a
-- pass the match happens to count as a shot) is on its way (fixture.shot:
-- until it is saved, goes in or out, stops or anybody touches it) we have
-- no first man: nobody of ours runs onto our own shot to take it. Never
-- while that kick is our pass on its way (fixture.pass_by: a tap or a
-- through ball, a person's too, whose line happens to be on goal; plan 88:
-- a person's through ball toward goal was taken for our shot because the
-- brain had meant his man to shoot, and the man it was for never went).
-- NEVER STRAIGHT BACK: the man on the ball never passes, taps or plays a
-- through ball to the team-mate who gave him this ball (perception's giver,
-- percept.gv; pass.lua, through.lua), however good it is: he does the best
-- of the rest. It ends when the ball leaves him.
-- The team's memory also holds who is making the runs in behind and in
-- which channel (run.assign, once a tick before anybody looks) and where
-- everybody is going (mind.tx, ty), so two men do not offer at the same
-- spot. No orders, no set plays, nothing
-- formation-specific: a player's place in the formation only moves where
-- his home is.
--
-- Everything is worked out in attack-relative terms (s = the side of the
-- goal the team attacks; the 8 ways are tried in an order turned round with
-- it), so both teams and both halves play as mirror images.
--
-- Memory (state.minds[team], plain data; arrays by squad index i):
--   first       id of our first man (0 = none)
--   pair        id of the second of our pair going to their man on the
--               ball (press.lua THE PAIR; 0 = none), as of the last tick
--   pair_of     the man on the ball he was picked for (0 = none; a new
--               man on the ball: the second is picked afresh, press.lua
--               THE SECOND GOES IN)
--   shot        id of our man whose strike is on its way (0 = none; OUR
--               SHOT ON ITS WAY)
--   seen_owner  the ball's owner when first was last settled
--   intent[i]   "shape" | "go" | "press" | "support" | "run" | "mark" |
--               "block" | "cover" | "restart" | "carry" | "pass" |
--               "through" | "strike" | "hopeful"
--   score[i]    worth of the kept intent at his last look
--   dir[i]      the way of an on-ball intent (carry, pass, strike), 0
--   tx[i], ty[i]   where the kept intent was taking him this tick
--   had[i]      1 when he owned the ball at his last tick
--   looked[i]   tick of his last look
--   w_*[i]      what each intent was worth at his last look (-1e9 = not
--               open to him): w_shape, w_go, w_press, w_support, w_run,
--               w_mark, w_cover, w_block, w_carry, w_pass, w_through,
--               w_strike
--   mk[i]       the man of theirs he marks (id, 0 = none; mark.lua)
--   bl[i]       the line of their carrier he blocks (direction, 0 = none;
--               block.lua)
--   sox[i], soy[i]  the man offering: where his spot is from the ball the
--               next pass is played from (m; support.lua)
--   rw[i]       the channel he runs in (1 right, 2 middle, 3 left as the
--               team attacks; 0 = not a runner), rs[i] 1 = he comes short
--               (run.lua COMING SHORT), rc[i] 1 = he has a spot to come
--               short to (mind.sox, soy: from the ball), short 1 = the
--               team's front men are coming short; rph[i] where his run was
--               taking him at his last tick of it (1 in behind their back
--               line, 2 arriving in the box, 3 coming short) (run.lua)
--   k_phase, k_dir, k_len, k_t, k_curl, k_tri   the kick sequence (pad.lua;
--               k_curl the ticks the stick is held left (+) or right (-)
--               of a shot after the strike, strike.lua; k_tri 1 =
--               Triangle, the through ball)
--   rlo[i], rhi[i]  the man going for a loose ball: his safe window, as
--               percept ticks (0 = none), from his last look (go.lua)
--   rt[i]       the percept tick he chose to take it at (0 = the earliest
--               point), rx[i], ry[i] where
--   ro[i]       1 = the run he was given strays offside (run.lua, keep.lua;
--               about one in brain_a.offside_stray), 0
--   fd, fs, fh, ff, f0, kw, kh   the way he faces and has faced with the
--               ball, and the pass he is turning to (face.lua)
--   sl[i]       the tick he last pressed for a sliding tackle (slide.lua
--               SLIDE IN; slide.NEVER = never)
--   sw[i], st[i]  the man offering who shows (show.lua HE HOLDS HIS SIDE):
--               the step across his lane he took (signed, 0 = none) and
--               the tick he took it (-1 = none)
--   air         id of our man going to meet the ball in the air (head.lua
--               FIRST TIME, plan 81; 0 = none)
--   hw[i]       the way our man in a header pushes by the contact, when he
--               went for it another way (head.lua GO ONE WAY, SEND IT
--               ANOTHER, plan 85; 0 = none)
--
-- Probe (when given): one record per player per tick, see M.pads.

local perceive = require("match.sim.perceive")
local dribble = require("match.sim.dribble")
local trig = require("match.sim.trig")
local sim_restart = require("match.sim.restart")
local pad = require("match.sim.brains.pad")
local shape = require("match.sim.brains.a.shape")
local go = require("match.sim.brains.a.go")
local press = require("match.sim.brains.a.press")
local carry = require("match.sim.brains.a.carry")
local pass = require("match.sim.brains.a.pass")
local strike = require("match.sim.brains.a.strike")
local support = require("match.sim.brains.a.support")
local run = require("match.sim.brains.a.run")
local through = require("match.sim.brains.a.through")
local restart = require("match.sim.brains.a.restart")
local mark = require("match.sim.brains.a.mark")
local cover = require("match.sim.brains.a.cover")
local block = require("match.sim.brains.a.block")
local worth_of = require("match.sim.brains.a.worth")
local bend = require("match.sim.brains.a.bend")
local keep = require("match.sim.brains.a.keep")
local face = require("match.sim.brains.a.face")
local hopeful = require("match.sim.brains.a.hopeful")
local slide_in = require("match.sim.brains.a.slide")
local show = require("match.sim.brains.a.show")
local aerial = require("match.sim.brains.a.head")
local cross = require("match.sim.brains.a.cross") -- (THE CROSS, plan 81: ready_of) -- (FIRST TIME, plan 81: below, at the end of M.pads)

local M = {}

M.VERSION = 33 -- (33: mind.ft, the tick he took this ball, face.lua TIME ON THE BALL, 11 Dec 2026; 29: mind.air, plan 81; 30: mind.hw, plan 85; 31: our cross to him, plan 89; 32: our pass is never our shot, plan 88)

local NONE = -1e9
local floor = math.floor

-- Intents by name (looked up, never iterated).
local INTENTS = {
	shape = shape,
	go = go,
	press = press,
	carry = carry,
	pass = pass,
	strike = strike,
	support = support,
	run = run,
	through = through,
	restart = restart,
	mark = mark,
	cover = cover,
	block = block,
	hopeful = hopeful,
}
local ON_BALL = { carry = true, pass = true, strike = true, through = true, hopeful = true }

-- Scratch context, rewritten at the start of every call (never carried
-- between ticks): what every intent reads.
local c = {
	pad = pad, -- the pad driver an intent drives with: keep.pad for a man off the ball (ON THE PITCH AND ONSIDE, below)
	cap = nil, -- ONSIDE: the attack-relative depth he keeps behind while our man has the ball (keep.cap), nil = none
	cs = {}, -- carry: the worth of each of the 8 ways
	lok = {}, -- pass: 1 for each line that is on
	ls = {}, -- pass: the worth of each line
	scurl = {}, -- strike: the bend chosen for each facing (pad.lua k_curl: + left, - right, ticks; 0 = straight)
	tko = {}, -- carry: true for each way that is a take-on (AHEAD with no room: carry.lua)
	croom = {}, -- carry: the room part of each way (carry.lua; above 0: he gets there first)
	ltx = {}, -- pass: where the team-mate would take it on each line
	lty = {},
	world_dir = {}, -- the 8 ways in attack-relative order, as world directions
	turn_ok = {}, -- on the ball: true for each way he can turn to and keep it
	ahead = false, -- on the ball: a run ahead is open (carry.lua's AHEAD band)
	giver = 0, -- on the ball: the team-mate who gave him this ball (percept.gv), 0; never played to (pass.lua, through.lua)
	relook = {}, -- by squad index: true when the team gave him a channel to run in this tick or took it away (run.assign): he looks at once
	run_on = false, -- the runs are on for the team this tick (run.assign)
	run_arrive = false, -- and the runners are arriving in the box (run.assign)
	at_ball = 0, -- the man of ours a person drives, when he is at a ball that is not ours (person_at_ball), 0
	pair = 0, -- the second of our pair going to their man on the ball this tick (press.pair), 0
	place = nil, -- a brain built on this one: where a man holds his place (M.pads `place`; nil = brain a's own)
	was_first = 0, -- our first man as of the last tick (press.lua THE SECOND GOES IN)
	face_ok = {}, -- on the ball: true for each way he may face (face.lua NEVER TURN BACK)
	bit = {}, -- by squad index: 1 when the backstop (face.backstop) moved his stick this tick (for the probe)
	hop = {}, -- by squad index: 1 when he started a hopeful ball this tick (for the probe)
}

local function fill(n, v)
	local t = {}
	for i = 1, n do
		t[i] = v
	end
	return t
end

--- Builds its memory (see the header), and the bent shot's table for this
-- config (bend.lua; built again in play only if a number it is made from
-- is tuned).
function M.setup(state, team)
	bend.ready(state)
	local n = #state.fixture.squads[team]
	state.minds[team] = {
		first = 0,
		pair = 0,
		pair_of = 0,
		shot = 0,
		seen_owner = 0,
		intent = fill(n, "shape"),
		score = fill(n, 0),
		dir = fill(n, 0),
		tx = fill(n, 0),
		ty = fill(n, 0),
		had = fill(n, 0),
		looked = fill(n, 0),
		w_shape = fill(n, NONE),
		w_go = fill(n, NONE),
		w_press = fill(n, NONE),
		w_carry = fill(n, NONE),
		w_pass = fill(n, NONE),
		w_strike = fill(n, NONE),
		w_support = fill(n, NONE),
		w_run = fill(n, NONE),
		w_through = fill(n, NONE),
		w_mark = fill(n, NONE),
		w_cover = fill(n, NONE),
		w_block = fill(n, NONE),
		mk = fill(n, 0),
		bl = fill(n, 0),
		sox = fill(n, 0),
		soy = fill(n, 0),
		rw = fill(n, 0),
		rph = fill(n, 0),
		rs = fill(n, 0),
		rc = fill(n, 0),
		short = 0,
		k_phase = fill(n, 0),
		k_dir = fill(n, 0),
		k_len = fill(n, 0),
		k_t = fill(n, 0),
		k_curl = fill(n, 0),
		k_tri = fill(n, 0),
		rt = fill(n, 0),
		rlo = fill(n, 0),
		rhi = fill(n, 0),
		rx = fill(n, 0),
		ry = fill(n, 0),
		ro = fill(n, 0),
		fd = fill(n, 0),
		fs = fill(n, 0),
		fh = fill(8 * n, face.NEVER),
		ff = fill(n, 0),
		ft = fill(n, 0), -- (TIME ON THE BALL: brains/a/face.lua)
		f0 = fill(n, 0),
		kw = fill(n, 0),
		kh = fill(n, 0),
		sl = fill(n, slide_in.NEVER),
		sw = fill(n, 0),
		st = fill(n, -1),
		air = 0, -- (FIRST TIME, plan 81: brains/a/head.lua)
		hw = fill(n, 0), -- (GO ONE WAY, SEND IT ANOTHER, plan 85: brains/a/head.lua)
	}
end

-- Our first man by perception, kept with a margin (see the header).
local function first_by_meet(state, team, mind, P, cfg)
	local pf = P.first[team]
	if pf ~= 0 and P.cool[pf] > 0 and P.second[team] ~= 0 and P.owner_team ~= 0 and P.owner_team ~= team then
		-- a man who has just been robbed does not chase his robber (he may
		-- not take it back yet): the next of us goes
		pf = P.second[team]
	end
	local cur = mind.first
	if pf == 0 then
		mind.first = 0
		return
	end
	local cp = cur ~= 0 and state.players[cur]
	local owner_changed = P.owner ~= mind.seen_owner
	mind.seen_owner = P.owner
	if not cp or cp.team ~= team or P.kick_by ~= 0 or P.reset == 1 or owner_changed or P.owner_team == team then
		mind.first = pf
		return
	end
	if pf ~= cur and (P.meet[pf] + cfg.first_margin_ticks <= P.meet[cur] or P.cool[cur] > 0) then
		mind.first = pf
	end
end

--- SOMEBODY ALWAYS GOES (brain_a.free_ball; see the header): on?
local function free_ball(cfg)
	local v = cfg.free_ball
	return type(v) == "number" and v >= 1
end

--- THEIR PASS ON ITS WAY (see the header): is a pass of the other side
-- alive and may nobody of ours go for it (fixture.no_cut_out)?
local function their_pass(state, team)
	local fx = state.fixture
	return fx.pass_by ~= 0 and fx.pass_team ~= team and dribble.no_cut(state.cfg)
end
M.their_pass = their_pass

-- Our first man (see the header): while a pass of ours is on its way to a
-- named man (state.fixture.pass_to, fixture.lua THE PASS ON ITS WAY) he is
-- the one who goes, whoever perception says is first to it, unless he
-- clearly cannot get it: he cannot get to it at all, or one of theirs gets
-- there no later than he does while another of us would beat them to it.
local function first_man(state, team, mind, P, cfg)
	first_by_meet(state, team, mind, P, cfg)
	local fx = state.fixture
	if their_pass(state, team) and not (free_ball(cfg) and fx.pass_to == 0) then
		mind.first = 0 -- THEIR PASS ON ITS WAY (see the header): nobody goes for it
		return
	end
	-- our shot on its way (see the header): latched on the tick after the
	-- strike, while the striker is still following it through
	local sh = fx.shot
	if sh == 0 then
		mind.shot = 0
	elseif mind.shot ~= sh then
		mind.shot = 0
		local squad = fx.squads[team]
		for i = 1, #squad do
			if squad[i] == sh and mind.intent[i] == strike.NAME and fx.pass_by ~= sh then
				mind.shot = sh
			end
		end
	end
	if mind.shot ~= 0 then
		mind.first = 0
		return
	end
	local to = fx.pass_to
	if to == 0 or fx.pass_by == 0 or fx.pass_team ~= team or P.loose ~= 1 then
		return
	end
	if state.players[to].role == "keeper" then
		mind.first = 0 -- THE PASS BACK (plan 82 B): our pass to our keeper is his; nobody of ours goes for it
		return
	end
	local m = P.meet[to]
	local opp = P.first_t[3 - team]
	if m < perceive.NONE and not (m >= opp and P.first_t[team] < opp) then
		mind.first = to
	end
end

-- A PERSON AT THE BALL (the owner, 25 Nov 2026: the man he drives should
-- not have the challenge taken off him): the man of ours a person drives
-- (state.control), when he is at the ball (perceive.at_ball: the join-in
-- key fixture.switch_closer, within fixture.switch_keep of it) and it is
-- not ours (nobody of ours has it at his feet or in his hands) and no
-- restart is pending; else 0. He is then our first man, so nobody else of
-- ours goes for it or presses (go.lua, press.lua), not even a man who was
-- pressing close by (press.lua's stay). A CPU match has no controllers.
-- Not while our low through ball is on its way to another man of ours
-- (fixture pass_aim; plan 78): that ball is his, and a person running on
-- behind it does not stop him going for it (go.lua THE RUN ONTO IT).
local cpu_soonest_t, control_of -- (below)
local function person_at_ball(state, team)
	local control = state.control
	if control == nil or #control == 0 or state.fixture.restart ~= nil then
		return 0
	end
	local b = state.ball
	local players = state.players
	if b.held_by ~= 0 or (b.owner ~= 0 and players[b.owner].team == team) then
		return 0
	end
	local fx = state.fixture
	local through_to = 0 -- (plan 78: our low through ball on its way to a man is his, not the challenge of a person running on behind it)
	if fx.pass_aim == 1 and fx.pass_by ~= 0 and fx.pass_team == team then
		through_to = fx.pass_to
	end
	local P = state.percept
	local close = -1 -- SOMEBODY ALWAYS GOES: ticks he may be behind the soonest CPU man of ours
	local cfg = state.cfg.brain_a
	if free_ball(cfg) and b.owner == 0 then
		close = cfg.person_close_ticks
		if not (type(close) == "number" and close >= 0) then
			close = 0
		end
	end
	for k = 1, #control do
		local ctl = control[k]
		if ctl.team == team then
			local p = players[ctl.player]
			if p ~= nil and (through_to == 0 or through_to == p.id) and perceive.at_ball(state, p)
				and (close < 0 or P.meet[p.id] <= cpu_soonest_t(state, team, P) + close) then
				return p.id
			end
		end
	end
	return 0
end

-- The ticks to the ball of the soonest CPU-driven man of ours (perception's
-- meet), NONE if there is none.
function cpu_soonest_t(state, team, P)
	local squad = state.fixture.squads[team]
	local best = perceive.NONE
	for i = 1, #squad do
		local id = squad[i]
		local m = P.meet[id]
		if m < best and control_of(state, id) == 0 then
			best = m
		end
	end
	return best
end

-- The controller driving player id, 0 = none (the brain's own).
function control_of(state, id)
	local control = state.control
	if control == nil then
		return 0
	end
	for k = 1, #control do
		if control[k].player == id then
			return k
		end
	end
	return 0
end

-- A PERSON TAKES HIM TO IT (plan 80, with fixture.switch_best; see the
-- header): the ball is loose and the man a person drives is the best
-- placed for it (or nearly) and running at it (perceive.person_goes): he is
-- our first man, and no CPU man goes for it too. Not while our pass is on
-- its way to another man of ours: that ball is his.
local function person_job(state, team, mind, P, cfg)
	if not free_ball(cfg) or P.loose ~= 1 or mind.first == 0 then
		return
	end
	local fx = state.fixture
	if fx.pass_by ~= 0 and fx.pass_team == team and fx.pass_to ~= 0 then
		return
	end
	local control = state.control or {}
	for k = 1, #control do
		local h = control[k].player
		if control[k].team == team and h ~= mind.first and perceive.person_goes(state, team, h) then
			mind.first = h
			return
		end
	end
end

-- SOMEBODY ALWAYS GOES (brain_a.free_ball; see the header): the ball is
-- loose and our first man is a man a person drives who is not at it
-- (person_at_ball), or one who cannot move yet (watching his kick, on the
-- floor, getting up from a slide: perception's wait): the soonest CPU man
-- of ours who can move goes instead (the one we had, while no other gets
-- there first_margin_ticks sooner), and the person's man is left to the
-- person.
local function cpu_goes(state, team, mind, P, cfg, was)
	if not free_ball(cfg) or P.loose ~= 1 or mind.first == 0 or (control_of(state, mind.first) == 0 and P.wait[mind.first] == 0) then
		return
	end
	local fx = state.fixture
	if fx.pass_by ~= 0 and fx.pass_team == team and fx.pass_to == mind.first then
		return -- our pass on its way to him: it is his (and the person's)
	end
	if P.wait[mind.first] == 0 and perceive.person_goes(state, team, mind.first) then
		return -- the best placed, and the person is taking him to it (plan 80)
	end
	local squad = state.fixture.squads[team]
	local best, bt = 0, perceive.NONE
	local kept = false
	for i = 1, #squad do
		local id = squad[i]
		local m = P.meet[id]
		if control_of(state, id) == 0 and m < perceive.NONE and P.cool[id] == 0 and P.wait[id] == 0 then
			if m < bt then
				best, bt = id, m
			end
			if id == was then
				kept = true
			end
		end
	end
	if kept and best ~= was and not (bt + cfg.first_margin_ticks <= P.meet[was]) then
		best = was
	end
	if best ~= 0 then
		mind.first = best
	end
end

-- A look off the ball: score, keep the best with the margin.
local function look_off(mind, i, margin)
	local ws, wg, wp = shape.score(c), go.score(c), press.score(c)
	local wsu, wr = support.score(c), run.score(c)
	local wm, wc, wb = mark.score(c), cover.score(c), block.score(c)
	mind.w_shape[i], mind.w_go[i], mind.w_press[i] = ws, wg, wp
	mind.w_support[i], mind.w_run[i] = wsu, wr
	mind.w_mark[i], mind.w_cover[i], mind.w_block[i] = wm, wc, wb
	mind.w_carry[i], mind.w_pass[i], mind.w_strike[i] = NONE, NONE, NONE
	mind.w_through[i] = NONE
	-- the best, ties to the first in OFF_BALL order
	local best, name = ws, shape.NAME
	if wg > best then
		best, name = wg, go.NAME
	end
	if wp > best then
		best, name = wp, press.NAME
	end
	if wsu > best then
		best, name = wsu, support.NAME
	end
	if wr > best then
		best, name = wr, run.NAME
	end
	if wm > best then
		best, name = wm, mark.NAME
	end
	if wb > best then
		best, name = wb, block.NAME
	end
	if wc > best then
		best, name = wc, cover.NAME
	end
	local cur = mind.intent[i]
	local cur_w = NONE
	if cur == shape.NAME then
		cur_w = ws
	elseif cur == go.NAME then
		cur_w = wg
	elseif cur == press.NAME then
		cur_w = wp
	elseif cur == support.NAME then
		cur_w = wsu
	elseif cur == run.NAME then
		cur_w = wr
	elseif cur == mark.NAME then
		cur_w = wm
	elseif cur == block.NAME then
		cur_w = wb
	elseif cur == cover.NAME then
		cur_w = wc
	end
	if name ~= cur and (cur_w == NONE or best > cur_w + margin) then
		mind.intent[i] = name
		mind.score[i] = best
	else
		mind.score[i] = cur_w
	end
	mind.dir[i] = 0
	mind.kw[i] = 0
	if mind.intent[i] == go.NAME then
		go.decide(c) -- where he takes it (go.lua)
	else
		mind.rt[i], mind.rlo[i], mind.rhi[i] = 0, 0, 0
	end
end

-- The best of the on-ball choices, ties to the first: carry, pass, through,
-- strike.
local function pick(wc, dc, wp, dp, wt, dt, wk, dk)
	local name, best, d = "carry", wc, dc
	if wp > best then
		name, best, d = "pass", wp, dp
	end
	if wt > best then
		name, best, d = "through", wt, dt
	end
	if wk > best then
		name, best, d = "strike", wk, dk
	end
	return name, best, d
end

-- A look on the ball: carry, pass or strike, the best kept with the margin.
-- A pass is judged afresh before he commits to it (pass.confirm).
-- Starts the kick when it is a pass or a strike.
-- NEVER TURN BACK (face.lua): every choice is made from the ways he may
-- face (folded into c.turn_ok, which carry, pass, through and strike all
-- read).
-- TURN FIRST (face.lua FACE IT FIRST): a pass or through ball along a way
-- he has not yet faced for face_ticks is not pressed: he runs along it
-- (mind.kw = 1; pass.turning) and looks every tick, keeping it while it is
-- still on and nothing beats it by the margin, and presses it once he has
-- faced it long enough (a tap judged afresh first, as ever).
-- THE HOPEFUL BALL (brain_a.hopeful, hopeful.lua): at a dead end (nothing
-- better than the lowest band, worth.lua CARRY: no shot, no ball forward,
-- no run ahead, no safe ball; an opponent can be on him within
-- hopeful_ticks; and no way he may face has room while a way behind him
-- he may not take does: face.dead_end) he hits a hopeful ball forward
-- along a way he may face, when there is one.
-- May the choice `name` along d be pressed now (TURN FIRST)? A pass when
-- he has faced d long enough (face.ready); a through ball the same unless
-- brain_a.face_through is 0 (through.mode); anything else at once.
local function ready_of(name, d)
	if name == "pass" then
		return face.ready(c, d)
	elseif name == "through" then
		return through.mode(c) == 0 or face.ready(c, d) or (c.thr_high and cross.ready(c, d)) -- (THE CROSS, plan 81: cross.lua M.ready)
	end
	return true
end

local function look_on(mind, i, margin)
	local face_ok = c.face_ok
	face.allow(c, face_ok)
	for d = 1, 8 do
		c.turn_ok[d] = face_ok[d] and perceive.turn_kept(c.state, c.p, d)
	end
	local wc, dc = carry.score(c)
	c.ahead = wc >= worth_of.AHEAD -- a run ahead is open (pass.lua reads it)
	local wp, dp = pass.score(c)
	local wt, dt = through.score(c)
	local wk, dk = strike.score(c)
	mind.w_shape[i], mind.w_go[i], mind.w_press[i] = NONE, NONE, NONE
	mind.w_support[i], mind.w_run[i] = NONE, NONE
	mind.w_mark[i], mind.mk[i] = NONE, 0
	mind.w_cover[i], mind.w_block[i], mind.bl[i] = NONE, NONE, 0
	mind.w_carry[i], mind.w_pass[i], mind.w_strike[i] = wc, wp, wk
	mind.w_through[i] = wt
	local name, best, d = pick(wc, dc, wp, dp, wt, dt, wk, dk)
	local cur = mind.intent[i]
	if mind.kw[i] == 1 and (cur == "pass" or cur == "through") then
		-- TURN FIRST: the pass he is turning to, while it is still on and
		-- nothing beats it by the margin
		local wd = mind.dir[i]
		local cur_w = NONE
		if cur == "pass" then
			if c.lok[wd] == 1 then
				cur_w = c.ls[wd]
			end
		elseif c.state.cfg.through ~= nil and c.P.lc == c.p.id then
			if mind.kh[i] == 1 then
				cur_w = through.judge_high(c, wd)
			elseif c.P.wc == c.p.id then
				cur_w = through.judge(c, wd)
			end
		end
		if cur_w > NONE and not (best > cur_w + margin) then
			name, best, d = cur, cur_w, wd
			c.thr_high = mind.kh[i] == 1
		end
	end
	mind.kw[i] = 0
	local ready = ready_of(name, d)
	if name == "pass" and ready and not (cur == "carry" and mind.dir[i] ~= 0 and not (best > c.cs[mind.dir[i]] + margin)) and not pass.confirm(c, d) then
		-- the tap he would commit to, judged afresh now, is no longer on:
		-- the best of the rest
		wp = NONE
		mind.w_pass[i] = NONE
		name, best, d = pick(wc, dc, wp, dp, wt, dt, wk, dk)
		ready = ready_of(name, d)
	end
	if name == "through" and ready and not through.confirm(c, d, c.thr_high) then
		-- the through ball judged afresh now would not leave the way he
		-- faces (face.lua, through.confirm): the best of the rest
		wt = NONE
		mind.w_through[i] = NONE
		name, best, d = pick(wc, dc, wp, dp, wt, dt, wk, dk)
		ready = ready_of(name, d)
		if name == "pass" and ready and not pass.confirm(c, d) then
			wp = NONE
			mind.w_pass[i] = NONE
			name, best, d = pick(wc, dc, wp, dp, wt, dt, wk, dk)
			ready = ready_of(name, d)
		end
	end
	c.hop[i] = 0
	if c.cfg.hopeful ~= nil and c.cfg.hopeful >= 1 and best < worth_of.SAFE - worth_of.INNER and c.P.first_t[3 - c.team] <= c.cfg.hopeful_ticks and face.dead_end(c) then
		-- THE HOPEFUL BALL: a dead end
		local hd = face.hopeful_way(c)
		local how = hd ~= 0 and hopeful.how(c, hd) or nil
		if how ~= nil then
			mind.intent[i] = hopeful.NAME
			mind.score[i] = best
			mind.dir[i] = hd
			hopeful.start(c, hd, how)
			c.hop[i] = 1
			return
		end
	end
	-- what he is doing now is worth, by today's look:
	if cur == "carry" and mind.dir[i] ~= 0 then
		local cur_w = c.cs[mind.dir[i]]
		if not (best > cur_w + margin) then
			mind.score[i] = cur_w
			return
		end
	end
	mind.intent[i] = name
	mind.score[i] = best
	mind.dir[i] = d
	if (name == "pass" or name == "through") and not ready then
		-- TURN FIRST: he turns to it and runs along it until he has faced it
		-- long enough (pass.turning)
		mind.kw[i] = 1
		mind.kh[i] = (name == "through" and c.thr_high) and 1 or 0
		return
	end
	if name == "pass" then
		pass.start(c, d)
	elseif name == "through" then
		through.start(c, d)
	elseif name == "strike" then
		strike.start(c, d)
	end
end

-- The probe record of squad player i (literal tags and numbers only).
local function record(probe, team, mind, i, p, looked, P)
	local rec = {
		team = team,
		i = i,
		id = p.id,
		intent = mind.intent[i],
		tx = mind.tx[i],
		ty = mind.ty[i],
		score = mind.score[i],
		dir = mind.dir[i],
		looked = looked and 1 or 0,
		last_look = mind.looked[i],
		first = mind.first,
		kick = mind.k_phase[i],
		w_shape = mind.w_shape[i],
		w_go = mind.w_go[i],
		w_press = mind.w_press[i],
		w_carry = mind.w_carry[i],
		w_pass = mind.w_pass[i],
		w_strike = mind.w_strike[i],
		w_support = mind.w_support[i],
		w_run = mind.w_run[i],
		w_through = mind.w_through[i],
		lofted = (mind.intent[i] == "through" and mind.k_len[i] > 1) and 1 or 0,
		w_mark = mind.w_mark[i],
		mark_man = mind.intent[i] == "mark" and mind.mk[i] or 0,
		w_cover = mind.w_cover[i],
		w_block = mind.w_block[i],
		block_line = mind.intent[i] == "block" and mind.bl[i] or 0,
		support_dx = mind.intent[i] == "support" and mind.sox[i] or 0,
		support_dy = mind.intent[i] == "support" and mind.soy[i] or 0,
		run_way = mind.intent[i] == "run" and mind.rw[i] or 0,
		run_phase = mind.intent[i] == "run" and mind.rph[i] or 0,
		take_lo = mind.rlo[i],
		take_hi = mind.rhi[i],
		take_tick = mind.rt[i],
		take_x = mind.rx[i],
		take_y = mind.ry[i],
		face_bit = c.bit[i] or 0,
		face_wait = ((mind.intent[i] == "pass" or mind.intent[i] == "through") and mind.kw[i] == 1) and 1 or 0,
		hopeful = (mind.intent[i] == hopeful.NAME) and 1 or 0,
		hopeful_start = c.hop[i] or 0,
	}
	if P.lc == p.id then
		local lines = {}
		for d = 1, 8 do
			local mt = P.lmt[d]
			local ok = 0
			if P.lm[d] ~= 0 and P.lw[d] > mt and P.lot[d] - mt >= pass.line_margin(c, P, d) then
				ok = 1
			end
			lines[d] = {
				d = d,
				mate = P.lm[d],
				mate_t = mt,
				x = P.lmx[d],
				y = P.lmy[d],
				opp = P.lo[d],
				opp_t = P.lot[d],
				wall_t = P.lw[d],
				margin = P.lot[d] - mt,
				ok = ok,
				to = P.lto[d],
				speed = P.lsp[d],
				shot_path = P.ss[d],
				shot_windup = P.sw[d],
				shot_blocker = P.sb[d],
			}
			if P.wc == p.id then
				-- the through ball along facing d (perception) and his verdict
				local tw, behind = through.judge(c, d)
				local ln = lines[d]
				ln.thr_for = P.wt[d]
				ln.thr_x, ln.thr_y = P.wpx[d], P.wpy[d]
				ln.thr_mate, ln.thr_mate_t = P.wm[d], P.wmt[d]
				ln.thr_opp, ln.thr_opp_t = P.wo[d], P.wot[d]
				ln.thr_wall_t = P.ww[d]
				ln.thr_margin = P.wot[d] - P.wmt[d]
				ln.thr_ok = (tw > NONE) and 1 or 0
				ln.thr_behind = behind and 1 or 0
			end
		end
		rec.lines = lines
	end
	probe[#probe + 1] = rec
end

--- One frame per player of `team` into out[i] (see the header).
-- Probe: one record per player per tick { team, i, id, intent, tx, ty,
-- score, dir, looked (1 = he looked this tick), last_look (tick), first
-- (our first man's id), kick (0 none, 1 pressing, 2 following through),
-- w_shape, w_go, w_press, w_carry, w_pass, w_strike (what each intent was
-- worth at his last look; -1e9 = not open to him), take_lo, take_hi (the
-- safe window on the loose ball's path, as percept ticks, from his last
-- look; 0 = none), take_tick (the percept tick he chose to take it at, 0 =
-- he goes to the earliest point), take_x, take_y (where), w_support, w_run,
-- support_dx, support_dy (where a man offering stands from the ball the
-- next pass is played from, 0 when he is not offering), run_way, run_phase (the runner's channel,
-- 1 right, 2 middle, 3 left as his team attacks, 0 = not running; 1 in behind, 2 arriving in the box), w_through }, and for the man on the
-- ball `lines` = 8 records { d, mate, mate_t, x, y, opp, opp_t, wall_t,
-- margin, ok, to, speed, shot_path, shot_windup, shot_blocker }
-- (perception's verdict on the tap along that facing: to = the team-mate
-- it is played to, 0 = into space, speed its pace, ok = 1 when it passes
-- the risk margin (pass.line_margin) and wall test; and on
-- a shot along that facing: ticks to spare on its path to goal and over the
-- wind-up, -1e9 style values (-9999) for a facing that cannot be on goal,
-- and who would block it). While perception has judged his through balls
-- (percept.wc = him) each line record also has thr_for (the team-mate the
-- through ball along that facing is aimed for, 0 = nobody: straight),
-- thr_x, thr_y (the point it is played to), thr_mate, thr_mate_t (the first
-- of us to it, when), thr_opp, thr_opp_t (the first of them, when),
-- thr_wall_t, thr_margin (thr_opp_t - thr_mate_t), thr_ok (1 = on by his
-- rules, through.lua), thr_behind (1 = taken beyond their back line).
-- Also lofted (1 = his through ball is the high one), w_mark, mark_man (the
-- man he marks, 0 = none), w_cover, w_block, block_line (the line of their
-- carrier he blocks, 0 = none), face_bit (1 = the backstop moved his
-- stick this tick: face.lua NEVER TURN BACK), face_wait (1 = he is turning
-- to his pass before pressing it: TURN FIRST), hopeful (1 = his intent is
-- the hopeful ball), hopeful_start (1 = he started it this tick).
-- `place` (optional; nil for brain a itself) lets a brain built on this one
-- change where a man holds his place and nothing else (brain b, plan 74):
-- an object with tick(c), called once a call after the context is filled
-- in and a reset has been handled, before anybody looks (it may write only
-- its own fields of c.mind), and at(c), asked by shape.place for the man
-- c.p (squad index c.i), which returns his place (world x, y) or nil for
-- brain a's own. It is kept in the scratch context as c.place.
function M.pads(state, team, out, probe, place)
	local mind = state.minds[team]
	local fx = state.fixture
	local P = state.percept
	local cfg = state.cfg.brain_a
	-- HE KEEPS HIS DIRECTION (brains/pad.lua): set afresh every call from
	-- this match's config, so nothing is carried between matches
	local steady = state.cfg.fixture.steady
	pad.steady = (type(steady) == "number" and steady > 0) and steady or 0
	local any = state.cfg.fixture.any_way_cpu
	pad.any = type(any) == "number" and any >= 1 -- (ANY WAY: brains/pad.lua)
	local turn = state.cfg.fixture.any_turn_cpu
	pad.turn = (type(turn) == "number" and turn > 0) and turn or 0 -- (A POINT HE CAN ONLY RUN ROUND: brains/pad.lua; the thumb's turn, match/sim/thumb.lua)
	pad.dt = state.dt
	local squad = fx.squads[team]
	local players = state.players
	local b = state.ball
	local s = perceive.side(state, team)
	local tick = state.tick

	c.state, c.team, c.mind, c.cfg, c.P, c.b, c.s = state, team, mind, cfg, P, b, s
	c.place = place -- (nil for brain a itself: see above)
	c.hl, c.hw = state.geom.half_length, state.geom.half_width
	c.goal = state.geom.goals[state.teams[team].attacks]
	c.gx = c.goal.line_x
	for r = 1, 8 do
		c.world_dir[r] = (s > 0) and r or trig.turn(r, 4)
	end
	keep.tick(c)
	c.pad, c.cap = pad, nil
	-- ONSIDE: while our pass rolls to one of us, where he will take it
	local pass_x = nil
	do
		local fbx, _, fown = support.from(c, 0)
		if fbx ~= nil and fown == false then
			pass_x = fbx
		end
	end

	local stopped = fx.pause > 0 or fx.goal_timer > 0
	local rs = fx.restart
	local ko = sim_restart.kickoff_pending(state)
	-- a throw-in or corner has just been given: everybody looks at once
	local restart_began = P.reset == 1 and rs ~= nil
	if stopped or P.reset == 1 then
		for i = 1, #squad do
			pad.kick_clear(mind, i)
			mind.kw[i] = 0
			show.forget(mind, i) -- (HE HOLDS HIS SIDE: a reset of play)
		end
	end
	if P.reset == 1 and P.held_team == 0 then
		-- a kick-off: everybody starts from his place again
		for i = 1, #squad do
			mind.intent[i], mind.dir[i], mind.score[i] = "shape", 0, shape.DEFAULT
			mind.rt[i], mind.rlo[i], mind.rhi[i] = 0, 0, 0
			mind.rw[i], mind.rs[i], mind.rc[i] = 0, 0, 0
		end
		mind.short = 0
	end
	if place ~= nil then
		place.tick(c) -- (a brain built on this one: see above)
	end
	local was_first = mind.first
	first_man(state, team, mind, P, cfg)
	c.at_ball = person_at_ball(state, team)
	if c.at_ball ~= 0 then
		mind.first = c.at_ball -- (a person at the ball: see person_at_ball)
	else
		cpu_goes(state, team, mind, P, cfg, was_first) -- SOMEBODY ALWAYS GOES
		person_job(state, team, mind, P, cfg) -- A PERSON TAKES HIM TO IT
	end
	-- two men go in (press.lua THE SECOND GOES IN): a person's man near the
	-- ball is the first, one far from it is not; a beaten first man is not
	c.was_first = was_first
	press.first(c, was_first)
	local new_first, old_first = 0, 0
	if mind.first ~= was_first then
		-- both look at once: the team has just handed the job over
		new_first, old_first = mind.first, was_first
	end
	-- the second man of the pair (press.lua, THE PAIR): a man made it, or
	-- relieved of it, looks at once
	local was_pair = mind.pair
	c.pair = 0
	if not stopped then
		c.pair = press.pair(c)
	end
	mind.pair = c.pair
	mind.pair_of = (c.pair ~= 0) and P.owner or 0
	local new_pair, old_pair = 0, 0
	if c.pair ~= was_pair then
		new_pair, old_pair = c.pair, was_pair
	end
	-- who runs in behind, and in which channel (run.lua): a man given a
	-- channel or relieved of one looks at once
	local relook = c.relook
	for i = 1, #squad do
		relook[i] = false
	end
	if not stopped then
		run.assign(c)
	end

	local every = floor(cfg.think_ticks)
	if not (every >= 1) then
		every = 1
	end
	local every_ball = floor(cfg.carrier_think_ticks)
	if not (every_ball >= 1) then
		every_ball = 1
	end
	local margin = cfg.switch_margin

	for i = 1, #squad do
		local p = players[squad[i]]
		local f = out[i]
		c.i, c.p = i, p
		c.giver = (P.owner == p.id) and P.gv or 0
		c.pad, c.cap = pad, nil
		local looked = false
		c.bit[i], c.hop[i] = 0, 0
		if not stopped then
			local owns = b.owner == p.id
			face.note(c, i, p, owns, mind.had[i] == 1)
			if mind.k_phase[i] ~= 0 and control_of(state, p.id) ~= 0 then
				-- MY MEN WAIT FOR ME (plan 82 A): a kick we had in mind for a man a
				-- person drives is forgotten, so none is left to run on when he is
				-- ours again
				pad.kick_clear(mind, i)
			end
			local kicking = mind.k_phase[i] ~= 0
			if kicking then
				kicking = pad.kick_step(state, mind, i, p, f)
			end
			if not kicking and rs ~= nil and rs.taker == p.id then
				-- our throw-in or corner and he takes it (restart.lua): he
				-- chooses every tick until it has gone
				looked = true
				mind.looked[i] = tick
				if mind.intent[i] ~= restart.NAME then
					mind.intent[i], mind.score[i] = restart.NAME, 0
					mind.w_shape[i], mind.w_go[i], mind.w_press[i] = NONE, NONE, NONE
					mind.w_support[i], mind.w_run[i], mind.w_mark[i] = NONE, NONE, NONE
					mind.w_cover[i], mind.w_block[i], mind.bl[i] = NONE, NONE, 0
					mind.w_carry[i], mind.w_pass[i], mind.w_strike[i], mind.w_through[i] = NONE, NONE, NONE, NONE
					mind.rt[i], mind.rlo[i], mind.rhi[i], mind.mk[i] = 0, 0, 0, 0
				end
				restart.act(c, f)
			elseif not kicking then
				-- staggered by squad index, the same for both teams: opposite
				-- numbers look on the same tick, so neither side reacts first
				local off = floor((i - 1) * every / #squad)
				local due = (tick + off) % every == 0
				if owns then
					due = (tick + off) % every_ball == 0
				end
				local was = mind.had[i] == 1
				local on_intent = ON_BALL[mind.intent[i]] == true
				c.cap = keep.cap(c, pass_x)
				if due or restart_began or relook[i] or mind.intent[i] == restart.NAME or p.id == new_first or p.id == old_first or p.id == new_pair or p.id == old_pair or owns ~= was or owns ~= on_intent or (on_intent and (mind.intent[i] == "pass" or mind.intent[i] == "strike" or mind.intent[i] == "through" or mind.intent[i] == hopeful.NAME)) then
					looked = true
					mind.looked[i] = tick
					if owns then
						look_on(mind, i, margin)
					else
						look_off(mind, i, margin)
					end
				end
				local name = mind.intent[i]
				local off_ball = not owns and ON_BALL[name] ~= true and name ~= restart.NAME
				if off_ball then
					c.pad = keep.pad -- (ON THE PITCH AND ONSIDE, see the header)
					keep.man(c, name)
				end
				local it = INTENTS[name]
				if it.act(c, f) == false then
					-- a kick that could not run (it had already ended): stand
					pad.stand(f)
				end
				if off_ball then
					mind.tx[i], mind.ty[i] = keep.point(mind.tx[i], mind.ty[i])
					c.pad = pad
				end
				if mind.intent[i] ~= support.NAME then
					show.forget(mind, i) -- (HE HOLDS HIS SIDE: he no longer offers)
				end
				if ko ~= nil then
					-- the kick-off is held: he stands on his kick-off spot, in
					-- formation, whatever his intent (see the header)
					local hx, hy = sim_restart.kickoff_place(state, ko, p, fx.home_x[p.id], fx.home_y[p.id])
					mind.tx[i], mind.ty[i] = hx, hy
					pad.go(f, p, hx, hy, cfg.arrive_band, cfg.arrive_band)
				end
			end
			if owns and rs == nil and ko == nil and p.role == "outfield" and face.backstop(c, i, p, f) then
				c.bit[i] = 1 -- NEVER TURN BACK: his stick was on a way he may not face (face.lua)
			end
			mind.had[i] = owns and 1 or 0
		else
			mind.had[i] = (b.owner == p.id) and 1 or 0
		end
		if probe ~= nil then
			record(probe, team, mind, i, p, looked, P)
		end
	end

	-- FIRST TIME (plan 81, brains/a/head.lua): a ball in the air one of us
	-- heads or volleys, and when he presses; it has the last word on the
	-- frame of the one man it picks, and of a man in a header
	c.pad = pad
	aerial.tick(c, out)
end

return M
