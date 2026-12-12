-- match/sim/perceive.lua
-- Perception: shared FACTS about the team match, read by every brain (and
-- usable by the mode). Facts only: nothing here chooses anything. Plan 32,
-- Architecture 4.
--
-- It runs as the LAST step of world.step in the team mode (after the mode's
-- rules, while the tick's events are still there) and once at the end of the
-- mode's setup, and writes state.percept. So a brain deciding tick T reads
-- the world as it stood at the end of T-1, as a human reads the screen.
--
-- Time is counted in ticks FROM THE END OF THE TICK THE PERCEPT DESCRIBES
-- (percept.tick). M.NONE (9999) means never / not known.
--
-- THE BODY RULE behind every time here: a player runs at one pace in 8
-- directions and turns instantly (player.lua). Any path he takes toward a
-- point using only the two directions either side of it is the same length,
-- d8 = the longer axis gap + (sqrt 2 - 1) * the shorter one, and a stick
-- snapped toward the point each tick takes exactly such a path. So his time
-- to get within `reach` of a point is (d8 - reach) / (pace per tick), plus
-- any ticks he must still stand (watching his power kick). Exact up to the
-- reach and the tick he arrives in. A keeper moves at his feet speed (keeper.feet_speed_1 to _10 by his speed rating).
--
-- percept (plain data, in the state: snapshotted, hashed, checked by
-- fixture.check through M.check):
--   version          M.FORMAT
--   tick             the tick it describes
--   owner            id of the player who owns the ball (dribble.lua), 0
--   owner_team       his team, 0
--   held_team        team of the keeper holding the ball, 0
--   loose            1 when nobody owns or holds it and it is not in a goal
--   last_team        team of the last player to touch it (kept through
--                    resets that clear ball.last_touch), 0 before anybody has
--   poss             team in possession: owner_team, else held_team, else
--                    last_team
--   kick_by          id of the player who struck the ball this tick, 0
--   gv               THE GIVER: the team-mate who gave the man on the ball
--                    (owner) this ball, 0 = none. When a man comes to own a
--                    ball nobody owned, it is the last player to touch it
--                    before him (gl, or another player's kick or deflection
--                    on the tick he gets it), if that is a team-mate: a tap,
--                    a ball into space, a through ball, a throw-in, a corner,
--                    his keeper's throw. 0 when it came off an opponent, off
--                    himself (he lost it and got it back), from nobody (a
--                    kick-off) or straight off another man's feet (a take).
--                    Kept while he keeps the ball; 0 while nobody owns it.
--                    Brain a never plays it straight back to him
--                    (brains/a/pass.lua, through.lua)
--   gl               the last player to touch the ball (ball.last_touch) at
--                    the end of the last tick nobody owned it, 0
--   reset            1 when a "reset" event (kick-off, keeper given it) came
--                    this tick
--   v[id]            m a tick he runs (keeper: his feet speed; the man
--                    on the ball: his carrying pace, player.pace,
--                    fixture.carry_pace of his full pace)
--   wait[id]         ticks before he can move (watch_ticks; lying floored, plan 65)
--   cool[id]         ticks before he can gather or take a ball (his
--                    touch_cooldown: just kicked, just lost it, take.lua's
--                    no-take-back)
--   meet[id]         ticks until he can first get to the ball: the free
--                    ball's track (below; within dribble.gather_radius), or
--                    for the opponents of its owner the owned ball as it
--                    goes if he runs on the way he is going (his body
--                    touching it, M.contact_reach, challenges for it:
--                    take.lua, counted as having it; a man beaten in a
--                    challenge is not known to be;
--                    one who cannot catch it before
--                    perceive.owned_horizon_ticks,
--                    as a chaser at the same pace cannot, gets the horizon
--                    plus his time to where it is then); 0 for the owner; NONE for the
--                    owner's team-mates, for keepers and while the ball is
--                    held or in a goal
--   mx[id], my[id]   where he meets it
--   first[t], first_t[t], second[t], second_t[t]
--                    each team's first and second man (outfield, lowest meet,
--                    ties to the lower squad index) and their meet ticks
--   back[t]          x of team t's deepest outfield player (nearest its own
--                    goal); a side out of the match: its own goal line
--   off[t]           x of the OFFSIDE LINE for team t as it attacks (plan 46
--                    B; there is no offside law, nobody is flagged: brains
--                    read it to stay onside): the further up the pitch of
--                    the ball and the second-last of the other side (their
--                    keeper counted, a man out of the match not), never
--                    nearer team t's own goal than halfway. With fewer than
--                    two of them left: the goal line team t attacks
--   offm[t]          the same from their men alone (the ball not counted):
--                    where the line will be when the ball is taken behind it
--   HIDE OPPOSITION (fixture.lua): a side whose outfield players are out of
--   the match is counted through hide.squad, as if it had none: they meet
--   nothing (NONE), are nobody's first or second man, take no line, block
--   no shot and press nobody. Its keeper counts as ever.
--   FREE BALL TRACK (only while loose): the real ball model (ball.step) run
--   on a copy of the ball, the keeper's predict pattern (keeper.lua), so it
--   can never disagree with the ball. t0 = the tick it was run from; tx, ty,
--   tz, tvx, tvy [0..tn] the ball at the end of tick t0 + k. It is reused
--   while the real ball is where it said it would be, and run again the
--   moment it is not (a touch, curl, a bounce off a body). tn = 0 when there
--   is none. It stops early once the ball lies still. tw = the first track
--   index at which it meets a wall, the woodwork or a net, goes in, or is
--   wholly over an end line (NONE = not within the track).
--   PASS TABLE: ps[k] (k = 0..pn) = how far a tap pass (kick.pass_speed,
--   rolled) has gone k ticks after it is struck (ball.roll_distance tick by
--   tick); ps[pn] is where it stops (or the horizon). Every tap into space
--   is struck the same, so it serves all 8 lines. Rebuilt when the values it
--   was made from change (pk_*).
--   THE CARRIER'S 8 LINES (lc = the carrier they were judged for, 0 = none;
--   lt = the tick; lbx, lby = the ball then). For each facing d = 1..8,
--   the tap chosen now with the stick on d: pressed on the next tick, struck
--   on the one after (perceive.kick_delay_ticks = 2) from where a turn to d
--   puts the ball (his carry spot after one more tick of running along d).
--   It is the ball that tap would really be (SOUGHT PASSES below): to the
--   team-mate the funnel of d finds, on its own way and at its own pace,
--   rolling as the pace table says from that pace, and then only he counts
--   among us; with nobody in the funnel, along d at kick.pass_speed, rolling
--   as the pass table says, and any of us counts. All ticks count from now,
--   and nobody gathers it before his touch_cooldown is out. A team-mate
--   counts as taking it at a point only if he can be there
--   perceive.receive_slack_ticks before the ball (he only learns of the pass
--   when it is struck, and a ball that crosses in front of a runner who is
--   late runs away from him); the man a ball to a man is for,
--   perceive.named_slack_ticks before it (he is told it is his as it is
--   struck: fixture.lua, THE PASS ON ITS WAY):
--     lm[d]  the team-mate who could take it first (0 = nobody), lmt[d] the
--            tick, lmx[d], lmy[d] where
--     lo[d]  the opponent (outfield or keeper) who could get to it first
--            (0 = nobody), lot[d] the tick
--     lw[d]  the tick it would reach a wall or an end line (NONE = it stops
--            first)
--     lox[d], loy[d]  where it leaves his foot: the line's table (ps[k], or
--            ms[lkb + k] - ms[lkb]) along (lux, luy) from there is where it
--            is k + kick_delay_ticks - 1 ticks from now
--     lto[d] the team-mate the tap is played to (0 = into space)
--     lux[d], luy[d]  the unit way it leaves on (d's own into space)
--     lsp[d] its pace (m/s; kick.pass_speed into space)
--     lkb[d] the pace table's tick it is read from (-1 = the pass table)
--   A PASS RUNS ON PAST HIM (fixture.intercept_radius, dribble.lua): in
--   every line, through ball, high ball, restart ball and shot judged here,
--   and in the free ball's meets for the side that did not touch it last,
--   an outfield opponent gets to a ball going at fixture.intercept_speed or
--   more only within the intercept radius of its path (load_sides,
--   race.cut); with the radius 0, the gather zone as before. With
--   fixture.no_deflect a team-mate is counted as taking a ball in the air
--   up to his height, as an opponent is.
--   A SHOT RUNS THROUGH HIS OWN SIDE (fixture.shot_through, plan 79;
--   dribble.lua): while a shot is on its way (dribble.live_shot) the free
--   ball's meets of the shooter's own side are where it has become a loose
--   ball, as the other side's are for a pass below.
--   A PASS IS NEVER CUT OUT (fixture.no_cut_out, plan 50; dribble.lua,
--   fixture.lua): it replaces the rule above for every ball the match will
--   treat as a pass (the carrier's taps, his low and high through balls,
--   the tap and Triangle throws of THE NEW THROW-IN, a corner's or the
--   kick-off's tap; not the long throw, not the old throw-in's throws, not
--   a shot). An outfield opponent cannot get to such a ball at all while
--   it goes at fixture.loose_speed or more or is in the air, before
--   fixture.pass_max_ticks (race.sk -1; load_sides with as_pass): only
--   where it has become a loose ball (their keeper as ever). And since
--   nobody of theirs goes for a pass on its way, what decides whether it is
--   on is THE ARRIVAL: lo / lot (wo / wot, ho / hot) is the sooner of the
--   man of theirs who gets to it once it is loose and the man who is on our
--   team-mate where he takes it (his body on the ball) counted from the
--   tick he takes it (lmt, wmt, hmt) and from where each of theirs stands
--   now (they hold their places and their men meanwhile): lot - lmt is the
--   time he has on the ball before one of them is on him. The free ball's
--   meets follow the same rule while a pass is alive (fixture.pass_by): the
--   other side meets it only where it is loose (or once its pass_max_ticks
--   are up). The layout is unchanged.
--   THE PASS BACK (plan 82 B): a keeper playing a ball with his feet
--   (back_pass.on) is the carrier as a man on the ball is, and his body is
--   an outfield man's (race.bodies: his pace, reach, wait and cooldown). A
--   tap whose sought man is the carrier's own keeper (funnel.lua THE
--   KEEPER) is judged with nobody of ours taking it (lm 0): brain a judges
--   that ball itself (brains/a/pass.lua THE PASS BACK TO THE KEEPER).
--   SOUGHT PASSES (only when the config has a `pass` section: the team
--   match). A tap is the sought pass of match/sim/seek.lua: perception
--   calls the sim's own seek.aim (who, the way, the pace), from where the
--   ball leaves his foot, with him where his tick of running takes him and
--   every team-mate where his run takes him by the strike
--   (kick_delay_ticks ahead). M.tap_line judges one facing afresh in the
--   same way, for a brain about to commit to a tap.
--   PACE TABLE: ms[k], mv[k] (k = 0..mn) how far a ball struck at
--   pass.speed_max has rolled and how fast it is going k ticks on
--   (seek.pace_table), made again only when what it is made from changes
--   (mkey). A sought pass at pace v is that ball from the tick it goes at v
--   (to the nearest tick: within about 0.1 m/s), so no table is made per
--   line. The restart lines of a corner (its tap) are judged the same way.
--   THE CARRIER'S SHOTS, judged after his lines (sc, below) when he is inside the shot
--   zone (geom.shot_zone: beyond it a hold is a punt), for each facing d
--   that can be on goal (toward the goal line he attacks: straight or a
--   forward diagonal; for the others, and outside the zone, sb = 0,
--   ss = sw = -NONE): a strike chosen now
--   along d. It is a tap within kick.finish_range (the finish: struck 2
--   ticks from now) or else the hold (the power kick, struck
--   kick.hold_ticks from now), sk[d] = that wind-up in ticks; meanwhile he
--   runs on along d with the ball at his feet.
--     sw[d]  WIND-UP: the soonest any opponent can take the ball off him
--            (body on it, his lockout counted) before the strike, in ticks
--            after the ball is there (negative = he gets there first)
--     ss[d]  PATH: along the line from where it is struck to the goal line,
--            at the shot's pace (less the air) and height (kick.lua's
--            climb, and its fall from where his shooting no longer carries
--            it, plan 72; a finish stays low), how soon any outfield opponent can
--            get his body into its path (or, while it is low enough to
--            gather, his gather reach), counted against the moment it passes
--            that point or perceive.block_window_ticks from now, whichever
--            is sooner (checked at every tick of its flight: a body's
--            reach is shorter than three ticks of a shot): a defender who would need longer than the window to
--            step in is not counted as blocking (negative = he is there in
--            time). A ball above a body's height cannot be blocked. The
--            keeper is not counted.
--     sb[d]  who that is (0 = nobody)
--   sc = the carrier they were judged for (0 = none, or not yet: a brain
--   reads them only while sc = lc). Judged two ticks after his lines (the
--   tick after his through balls; with lines_every_ticks 2 the tick after
--   the lines, with 1 the same tick), so lines, through balls and shots
--   never cost the same tick.
--   THE CARRIER'S THROUGH BALLS (the team match's Triangle, through.lua;
--   only when the config has a `through` section). wc = the carrier they
--   were judged for (0 = none, or not yet: a brain reads them only while wc
--   = lc), wtk = the tick. Judged the tick AFTER his lines (with them when
--   perceive.lines_every_ticks is 1), so the two never cost the same tick;
--   the low balls (each a search of many lines: through.aim_for) only at
--   every perceive.through_every_lines-th time, a new carrier's from the
--   second judgement of his lines (lf: the tick they were first judged;
--   a brain's next look at a new man on the ball comes after it), the high
--   balls every time (while wc is not him, neither is read).
--   THE LOW BALLS ARE SPREAD OVER THE TICKS (this repo's, 11 Dec 2026; the
--   owner: "we should avoid those spikes ... spreading it out"; on an older
--   iPad the tick that judged all eight took 20 to 35 ms, two frames gone,
--   every sixth tick a man had the ball). With perceive.through_spread
--   above 0 a round of them is judged a facing after another, no more than
--   that many of their searches in a tick, on the ticks from the one they
--   fall due: wn = the facing the round has come to (0 = no round under
--   way), wr = the carrier it is for. A facing whose ball needs no search
--   (nobody it is for, the same man as a facing before it, only back) costs
--   nothing and is judged with the one before it. wtk is then the tick the
--   round began (the next falls due through_every_lines judgements of his
--   lines after it, or when this one is done if that is later), and each
--   facing has the tick it was judged and the ball's place it was judged
--   from: wk[d], wax[d], way[d] (a brain reads those). A new carrier's are
--   read once his first round is whole (wc is him only then); after that
--   each facing stands as it was judged until the round comes to it again.
--   through_spread 0: all eight on the tick they fall due, as before.
--   For each facing d = 1..8, Triangle tapped now with the stick on d:
--   pressed next tick, struck on the release the tick after (two ticks from
--   now) from where his run has taken the ball by then (wox, woy: the
--   ball's place plus one tick of his running), aimed by the sim's own
--   through.aim_for as the sim will aim it (the line into space ahead of the
--   man it is for, and its pace), rolling as the through table says
--   (THROUGH TABLE: ts[k], tv[k], k = 0..tsn, race.pace_table from
--   through.speed_max, rebuilt when what it is made from changes, tk_*; a
--   ball at pace v is that ball from the tick it goes at v). Two facings
--   that find the same man are the same ball. He is the only one of us who
--   counts: he runs for the point (named_slack_ticks late) and has it where
--   through.aim_for says (race.run_meet); their men as for any line:
--     wt[d]  the team-mate it is aimed for (through.low_target; 0 = nobody: it goes
--            straight along d), wpx[d], wpy[d] the point it is played to
--            (the ball's place when nobody), wux[d], wuy[d] the unit way it
--            leaves on, wsp[d] its pace (m/s; through.speed when nobody),
--            wkb[d] the through table's tick it is read from (-1 = nobody).
--            A man so far back (through.lead_max and more behind the ball)
--            that every point it could be aimed at is behind the ball is
--            not judged (a through ball that only goes back: wm = 0)
--     wm[d], wmt[d], wmx[d], wmy[d]  the man it is for if he gets it
--            (0 = he cannot), the tick, where;
--            for a ball aimed at nobody (wt = 0) these, wo, wot and ww are
--            not judged (0 / NONE)
--     wo[d], wot[d]  the opponent (outfield or keeper) who could get to it
--            first, the tick
--     ww[d]  the tick it would reach a wall or an end line (NONE = it stops
--            first)
--   THE CARRIER'S HIGH BALLS (Triangle held: through.lua's high ball), on
--   the same tick, hc = the carrier, hk = 2 (the arrays the long throw
--   uses at a throw-in, hk = 1): for each facing d, held now with the stick
--   on d, struck by itself kick.hold_ticks from now from where his run has
--   taken the ball by then (hox, hoy), aimed by through.aim_high: ht[d] the
--   team-mate it is for (within through.high_range; 0 = nobody: not judged), hpx, hpy where it comes
--   down (two facings that find the same team-mate are the same ball; the
--   time in the air it is aimed for is the table's, below). Its way there
--   and on, at the pace the table says brings it down there: the table's
--   climb, fall under gravity, bounces and roll. hm, hmt, hmx, hmy, ho, hot,
--   hw as the lines: who of ours and of theirs could first get to it (a
--   team-mate once it is down to where he can control it, an opponent once
--   it is down to his height), and when it would be out.
--   THE HIGH BALL'S TABLE (fkey: what it is made from, rebuilt only when
--   that changes, first at the end of the mode's setup): the real ball
--   model on a copy, the high ball struck off the grass at
--   through.REF_SLOW and at through.REF_FAST (12 and 32 m/s): fs1[k],
--   fs2[k] how far along the grass per m/s of pace and fz1[k], fz2[k] how
--   high, k = 0..fn ticks after the strike (the shorter flight held where
--   it ended); fl1, fl2 where each first comes down, per m/s of pace; fa1,
--   fa2 the tick it lands in. Any other pace is the two mixed in a straight
--   line by pace (how the air slows a ball is very nearly that), so no
--   ball is flown while judging. Against the real flight: within about 2
--   cm in the air and 5 cm in the first second after landing for paces of
--   5 to 35 m/s, carried on in a straight line beyond that (at 50 m/s,
--   a ball over the top from through.high_range away, within about 2 cm
--   of where it first comes down), never above ball.max_speed as the
--   strike is not (it does not change the strike, which flies the real
--   ball: through.aim_high). A ball judged while off the grass is read as
--   if struck from it.
--
--   THE EDGE OF PLAY (M.edges). With fixture.lines live, "a wall or an end
--   line" above means where the match calls the ball out (fixture.lua): the
--   free ball's track ends there (tw is that tick), and every line's lw /
--   ww is when it would be out. The owned ball is kept inside the lines.
--   cool[id] is NONE for the taker of a throw-in or corner while he may not
--   touch the ball again (state.fixture.lock, restart.lua rule 20).
--   RESTART LINES. While a throw-in, corner or kick-off is pending and its
--   taker stands on his place with it (state.fixture.restart, stage
--   "ready"), lc is the taker and the carrier's lines (lm .. loy) are his
--   restart balls instead, judged the same way every lines_every_ticks: lq
--   = 1 at a throw-in (the tapped throw, struck the tick after the press,
--   out of his hands where he stands, flown as THROW TABLE qs / qz says) or
--   0 at a corner or the kick-off (his tap pass from the ball on the spot,
--   the pass table). At a kick-off the other side are timed from where
--   they stand, as if they could run anywhere: the lines do not know they
--   are held out until it is kicked. A
--   ball in the air counts as taken by a team-mate only where its bottom is
--   no higher than dribble.gather_height, by an opponent wherever it is no
--   higher than player.body_height (his body in its way), by a keeper
--   anywhere. No shots are judged (sb = 0) and no through balls (wc = 0).
--   THE NEW THROW-IN (fixture.throw_in_new = 1, match/sim/restart.lua): lq
--   = 2 at a throw-in, and the lines are the throws as the sim aims them
--   (restart.throw_plan), each flown with the real ball from over his head:
--   the tap's throw (to the feet of the man the sought pass's funnel finds,
--   his alone among us; nobody: the old tap throw along d) in lm .. loy,
--   lto, lux, luy, lsp (lkb -1), thrown the tick after the press; and
--   Triangle's throw into space ahead of a runner in the through ball's
--   arrays wt .. ww (wkb -1; wt 0 = no such throw that way: it would be the
--   tap), thrown on the press. wc stays 0 (they are a throw's, not the
--   carrier's). The long throw's table is made from throw_long_speed /
--   throw_long_loft.
--   THE LONG THROW (hc = the taker, hk = 1, at a throw-in only; 0 = none):
--   hm, hmt, hmx, hmy, ho, hot, hw, hox, hoy [8] as the lines, for the held
--   throw (struck when the hold reaches kick.hold_ticks), flown as hs / hz
--   say.
--   THROW TABLES: qs[k], qz[k] (k = 0..qn) and hs[k], hz[k] (k = 0..hn): how
--   far along and how high a tapped / held throw-in is k ticks after it
--   leaves his hands, the real ball model on a copy (fixture.throw_*),
--   rebuilt when anything they are made from changes (qkey).
--
-- Also (functions, computed on the spot, nothing kept):
--   M.d8, M.time_to (a player to a point), M.turn_kept (would the man on
--   the ball keep it through a turn), M.pressure (how soon the nearest
--   opponent of a team can have the ball at a point), M.take_time (one
--   player, his touch_cooldown counted), M.contact_reach, M.side (the +1 / -1 of the goal a
--   team attacks).

local ball = require("match.sim.ball")
local back_pass = require("match.sim.back_pass")
local player = require("match.sim.player")
local dribble = require("match.sim.dribble")
local kick = require("match.sim.kick")
local trig = require("match.sim.trig")
local through = require("match.sim.through")
local seek = require("match.sim.seek")
local pitch = require("match.sim.pitch")
local hide = require("match.sim.hide")
local race = require("match.sim.race")
local restart = require("match.sim.restart")

local M = {}

--- Layout version of state.percept (6 since the lines are live: restart
-- lines, throw tables, the long throw; 7 since the high through ball; 8
-- since the high ball's table; 9 since the sought pass; 10 since the
-- giver, gv and gl; 11 since the low through ball's pace varies: ts is
-- its pace table, tv, wsp, wkb; 12 since the offside line, off).
-- 13 since the low through balls are judged a facing at a time: wn, wr,
-- wk, wax, way.
M.FORMAT = 13

--- Ticks meaning never / not known.
M.NONE = 9999
local NONE = M.NONE

local K8 = math.sqrt(2) - 1
local DIR_X, DIR_Y = trig.DIR_X, trig.DIR_Y
local floor = math.floor
local huge = math.huge

local MAX_PASS_TICKS = 300 -- longest a pass table may run (5 s)
local SAME = 1e-9 -- m and m/s: the real ball is still on the track

-- Scratch, rewritten before every read, never carried between calls.
local scratch = { tick = 0, dt = 0, events = {}, ball = ball.new() }
-- the players of a line or meet scan (sh: the highest a ball can be for him
-- to take it): race.lua's scan arrays
local sid, sx, sy, sv, sw, sr, sc, sh = race.sid, race.sx, race.sy, race.sv, race.sw, race.sr, race.sc, race.sh
local HS = {} -- (scratch: heights put back after a lofted through ball's judge, plan 84)

--- Path length of an 8-way run across the gap (dx, dy) (race.lua).
local d8 = race.d8
M.d8 = d8

--- The +1 / -1 of the goal team t attacks.
function M.side(state, t)
	return state.geom.goals[state.teams[t].attacks].side
end

local function whole(v, lo)
	if not (v >= lo) or v == huge then
		return lo
	end
	return floor(v)
end

--- THE EDGE OF PLAY (race.edges). With fixture.lines live (plan 33) the
-- ball is out the moment the whole of it is over a touchline, or over the
-- goal line outside the goal at a net end, exactly as fixture.lua
-- (out_of_play) calls it. Returns on (false with the lines off), ey, xn, xp.
M.edges = race.edges

-- Where a ball rolling or flying along the pitch stops counting (race.limits).
local limits = race.limits

--- A person's man is AT THE BALL (match/sim/fixture.lua SWITCHING rule 6,
-- THE NEARER MAN): config fixture.switch_closer is on and he is within
-- fixture.switch_keep of the ball (or of the man on it, who has it at his
-- feet). The automatic switch never takes him off it, and brain a's men
-- leave it to him. Both keys are only in a match a person plays (match/
-- api.lua JOIN_KEYS): missing, nobody is ever at the ball by this rule.
function M.at_ball(state, p)
	local fc = state.cfg.fixture
	local on, keep = fc.switch_closer, fc.switch_keep
	if type(on) ~= "number" or not (on >= 1) or type(keep) ~= "number" or not (keep > 0) then
		return false
	end
	local b = state.ball
	local dx, dy = p.x - b.x, p.y - b.y
	return dx * dx + dy * dy <= keep * keep
end

--- Reach (m) within which an opponent's body takes an OWNED ball off its
-- owner (match/sim/take.lua): his body and the ball touching.
function M.contact_reach(state)
	local cfg = state.cfg
	return cfg.player.body_radius + cfg.ball.radius
end

--- THE BEST PLACED MAN (plan 80; match/sim/fixture.lua SWITCHING rule 6
-- with fixture.switch_best): how soon outfield player p of `team` can do
-- the useful thing with the ball, in ticks (NONE = he is not placed), and
-- the point he does it at. Read from the percept; nothing is stored.
--   * The ball at the feet of one of ours: 0 for him, NONE for the rest.
--   * Our pass on its way to a man: 0 for him, NONE for the rest.
--   * The ball at the feet of one of theirs: THE CHALLENGE, his meet (the
--     soonest tick his body can be where their man then is, their man
--     running on the way he is going at his carrying pace).
--   * Their pass on its way to a man: his time to where that man gets it
--     (the receiver's own meet point; standing, where he stands).
--   * Otherwise (a free ball): his meet; but one that a man of theirs gets
--     to before any of ours (fixture.switch_their_first > 0) is as their
--     pass to that man: his time to where that man gets it.
--   * A keeper holding it: NONE for everybody.
-- In the challenges a man who would come at the meeting point from
-- behind (further from his own goal line than it is) is charged
-- fixture.switch_behind_ticks. A man who cannot move yet (perception's
-- wait: on the floor, getting up from a slide, watching his kick) or who is
-- out of the match is not placed.
function M.placed(state, team, p)
	local P = state.percept
	if p == nil or p.out or p.role ~= "outfield" or P.wait[p.id] > 0 then
		return NONE, 0, 0
	end
	local b = state.ball
	local fx = state.fixture
	local players = state.players
	if b.held_by ~= 0 or b.in_goal ~= 0 then
		return NONE, 0, 0
	end
	local fc = state.cfg.fixture
	local behind = whole(fc and fc.switch_behind_ticks or 0, 0)
	local own = state.geom.goals[state.teams[team].defends].side
	if b.owner ~= 0 then
		local o = players[b.owner]
		if o.team == team then
			return (p.id == b.owner) and 0 or NONE, b.x, b.y
		end
		local t = P.meet[p.id]
		if t >= NONE then
			return NONE, 0, 0
		end
		local x, y = P.mx[p.id], P.my[p.id]
		if own * (p.x - x) < 0 then
			t = t + behind -- he would come at him from behind
		end
		return t, x, y
	end
	if fx.pass_by ~= 0 and fx.pass_to ~= 0 then
		local q = players[fx.pass_to]
		if fx.pass_team == team then
			return (p.id == q.id) and 0 or NONE, b.x, b.y
		end
		local x, y = q.x, q.y
		if P.meet[q.id] < NONE then
			x, y = P.mx[q.id], P.my[q.id]
		end
		local t = M.time_to(P, p, x, y, M.contact_reach(state))
		if t >= NONE then
			return NONE, 0, 0
		end
		if own * (p.x - x) < 0 then
			t = t + behind
		end
		return t, x, y
	end
	-- THEIR MAN GETS IT FIRST (fixture.switch_their_first > 0, as rule 6's THE
	-- NEARER MAN has it; the owner's replay note of 12 Dec 2026, "it keeps
	-- switching between my two defenders making it impossible to tackle the
	-- opposing player": their man on the byline knocked it on past the
	-- defender closing on him, and for the half second it ran free the best
	-- placed man was one 20 m off who would have met it had nobody of theirs
	-- been there; then their second man had it and it was the first
	-- defender again). A free ball one of theirs gets to before any of ours
	-- is as good as their pass to him: his time to where that man gets it.
	local o = P.first[3 - team]
	local w = fc and fc.switch_their_first
	if type(w) == "number" and w > 0 and o ~= 0 and P.first_t[3 - team] < P.first_t[team] then
		local x, y = P.mx[o], P.my[o]
		local t = M.time_to(P, p, x, y, M.contact_reach(state))
		if t >= NONE then
			return NONE, 0, 0
		end
		if own * (p.x - x) < 0 then
			t = t + behind
		end
		return t, x, y
	end
	return P.meet[p.id], P.mx[p.id], P.my[p.id]
end

--- A PERSON TAKES HIM TO IT (plan 80; brain a reads it: brains/a/press.lua
-- THE SECOND GOES IN, brain.lua SOMEBODY ALWAYS GOES): with
-- fixture.switch_best on, is the man h (driven by a person) of `team` placed
-- no worse than switch_better_ticks behind the best placed of his
-- team-mates (M.placed), and running toward the point he does it at? Then
-- he is doing the job, and the CPU leaves it to him.
function M.person_goes(state, team, h)
	local fc = state.cfg.fixture
	local on = fc and fc.switch_best
	if h == 0 or type(on) ~= "number" or not (on >= 1) then
		return false
	end
	local p = state.players[h]
	local t, x, y = M.placed(state, team, p)
	if t >= NONE or not M.closing(p, x, y) then
		return false
	end
	local margin = whole(fc.switch_better_ticks or 0, 0)
	local squad = state.fixture.squads[team]
	for i = 1, #squad do
		local q = state.players[squad[i]]
		if q.id ~= h and M.placed(state, team, q) + margin < t then
			return false
		end
	end
	return true
end

--- Is player p running toward (x, y) (his way within 45 degrees of it, at
-- a run)? Plan 80: a man closing on his challenge or on the ball.
function M.closing(p, x, y)
	local dx, dy = x - p.x, y - p.y
	local d2 = dx * dx + dy * dy
	local v2 = p.vx * p.vx + p.vy * p.vy
	if not (d2 > 0) or not (v2 > 1) then
		return false
	end
	local dot = dx * p.vx + dy * p.vy
	return dot > 0 and dot * dot >= 0.5 * d2 * v2
end

-- Reach (m) within which a player gets to a free ball (race.lua).
local reach_of = race.reach_of

--- Ticks player p needs to get within `reach` of (x, y), from the facts of
-- percept P (his pace and wait).
function M.time_to(P, p, x, y, reach)
	local v = P.v[p.id]
	local d = d8(x - p.x, y - p.y) - reach
	local t = P.wait[p.id]
	if d > 0 then
		if not (v > 0) then
			return NONE
		end
		t = t + d / v
	end
	return t
end

--- Ticks until player p can be within `reach` of (x, y) AND allowed to
-- gather or take a ball there (no sooner than his touch_cooldown runs out).
function M.take_time(P, p, x, y, reach)
	local t = M.time_to(P, p, x, y, reach)
	local cool = P.cool[p.id]
	if t < cool then
		return cool
	end
	return t
end

--- Ticks until the first outfield opponent of team `team` can be within
-- `reach` of (x, y) and allowed to have the ball there (M.take_time), and
-- who (id, 0 for none).
function M.pressure(state, team, x, y, reach)
	local P = state.percept
	local squad = hide.squad(state, 3 - team)
	local players = state.players
	local best, who = NONE, 0
	for i = 1, #squad do
		local p = players[squad[i]]
		local t = M.take_time(P, p, x, y, reach)
		if t < best then
			best, who = t, p.id
		end
	end
	return best, who
end

--- Would the man on the ball keep it if he turned to direction d now?
-- dribble.lua's rule, read and not changed: with dribble.sticky, or from
-- standing, always; otherwise the whole turn (with any turn he made within
-- dribble.turn_window_ticks, counted from where that one started) must be
-- no bigger than the ball's lead allows (dribble.turn_reach).
function M.turn_kept(state, p, d)
	local cfg = state.cfg
	if cfg.dribble.sticky >= 1 or p.ctl_run ~= 1 or d == p.ctl_dir or d == 0 then
		return true
	end
	local from, lead = p.turn_from, p.turn_lead
	if not (p.turn_ticks > 0) or from == 0 then
		from = p.ctl_dir
		local ox, oy = trig.dir_vec(from)
		local b = state.ball
		lead = (b.x - p.x) * ox + (b.y - p.y) * oy
	end
	local steps = trig.turn_steps(from, d)
	return steps == 0 or lead <= dribble.turn_reach(cfg, p, steps)
end

local function zeros(n, v)
	local t = {}
	for i = 1, n do
		t[i] = v
	end
	return t
end

--- A fresh percept for the players of `state` (the mode's setup calls it,
-- then M.run).
function M.new(state)
	local n = #state.players
	return {
		version = M.FORMAT,
		tick = state.tick,
		owner = 0,
		owner_team = 0,
		held_team = 0,
		loose = 0,
		last_team = 0,
		poss = 0,
		kick_by = 0,
		reset = 0,
		gv = 0,
		gl = 0,
		v = zeros(n, 0),
		wait = zeros(n, 0),
		cool = zeros(n, 0),
		meet = zeros(n, NONE),
		mx = zeros(n, 0),
		my = zeros(n, 0),
		first = { 0, 0 },
		first_t = { NONE, NONE },
		second = { 0, 0 },
		second_t = { NONE, NONE },
		back = { 0, 0 },
		off = { 0, 0 },
		offm = { 0, 0 },
		t0 = 0,
		tn = 0,
		tw = NONE,
		tx = { [0] = 0 },
		ty = { [0] = 0 },
		tz = { [0] = 0 },
		tvx = { [0] = 0 },
		tvy = { [0] = 0 },
		pn = 0,
		ps = { [0] = 0 },
		pk_speed = -1,
		pk_decel = -1,
		pk_drag = -1,
		pk_rest = -1,
		pk_dt = -1,
		lc = 0,
		lt = 0,
		lf = 0,
		lbx = 0,
		lby = 0,
		lm = zeros(8, 0),
		lmt = zeros(8, NONE),
		lmx = zeros(8, 0),
		lmy = zeros(8, 0),
		lo = zeros(8, 0),
		lot = zeros(8, NONE),
		lw = zeros(8, NONE),
		lox = zeros(8, 0),
		loy = zeros(8, 0),
		lto = zeros(8, 0),
		lux = zeros(8, 0),
		luy = zeros(8, 0),
		lsp = zeros(8, 0),
		lkb = zeros(8, -1),
		mkey = {},
		mn = 0,
		ms = { [0] = 0 },
		mv = { [0] = 0 },
		sb = zeros(8, 0),
		ss = zeros(8, -NONE),
		sw = zeros(8, -NONE),
		sk = zeros(8, 0),
		tsn = 0,
		ts = { [0] = 0 },
		tv = { [0] = 0 },
		tk_speed = -1,
		tk_decel = -1,
		tk_drag = -1,
		tk_rest = -1,
		tk_dt = -1,
		wc = 0,
		wtk = 0,
		wt = zeros(8, 0),
		wpx = zeros(8, 0),
		wpy = zeros(8, 0),
		wux = zeros(8, 0),
		wuy = zeros(8, 0),
		wsp = zeros(8, 0),
		wkb = zeros(8, -1),
		wm = zeros(8, 0),
		wmt = zeros(8, NONE),
		wmx = zeros(8, 0),
		wmy = zeros(8, 0),
		wo = zeros(8, 0),
		wot = zeros(8, NONE),
		ww = zeros(8, NONE),
		sc = 0,
		lq = 0,
		qkey = {},
		qn = 0,
		qs = { [0] = 0 },
		qz = { [0] = 0 },
		fkey = {},
		fn = 0,
		fs1 = { [0] = 0 },
		fz1 = { [0] = 0 },
		fs2 = { [0] = 0 },
		fz2 = { [0] = 0 },
		fl1 = 0,
		fa1 = 0,
		fl2 = 0,
		fa2 = 0,
		hn = 0,
		hs = { [0] = 0 },
		hz = { [0] = 0 },
		hc = 0,
		hk = 0,
		hm = zeros(8, 0),
		hmt = zeros(8, NONE),
		hmx = zeros(8, 0),
		hmy = zeros(8, 0),
		ho = zeros(8, 0),
		hot = zeros(8, NONE),
		hw = zeros(8, NONE),
		hox = zeros(8, 0),
		hoy = zeros(8, 0),
		ht = zeros(8, 0),
		hpx = zeros(8, 0),
		hpy = zeros(8, 0),
		wox = 0,
		woy = 0,
		wn = 0,
		wr = 0,
		wk = zeros(8, 0),
		wax = zeros(8, 0),
		way = zeros(8, 0),
	}
end

-- The pass table (see the header), rebuilt only when what it is made from
-- has changed.
local function pass_table(state, P)
	local cfg = state.cfg
	local bc = cfg.ball
	local speed = cfg.kick.pass_speed
	local dt = state.dt
	if P.pk_speed == speed and P.pk_decel == bc.roll_decel and P.pk_drag == bc.roll_drag and P.pk_rest == bc.rest_speed and P.pk_dt == dt then
		return
	end
	P.pk_speed, P.pk_decel, P.pk_drag, P.pk_rest, P.pk_dt = speed, bc.roll_decel, bc.roll_drag, bc.rest_speed, dt
	local ps = P.ps
	for k = #ps, 1, -1 do
		ps[k] = nil
	end
	ps[0] = 0
	local v, s, n = speed, 0, 0
	if not (v > 0) then
		v = 0
	end
	for k = 1, MAX_PASS_TICKS do
		local step = ball.roll_distance(bc, v, dt)
		if not (step > 0) then
			break
		end
		-- the speed left after the tick, as ball.step slows a rolling ball
		local decel = bc.roll_decel + bc.roll_drag * v
		if decel < 0 then
			decel = 0
		end
		v = v - decel * dt
		s = s + step
		ps[k] = s
		n = k
		if not (v > bc.rest_speed) then
			break
		end
	end
	P.pn = n
end

-- The sought pass's pace table (SOUGHT PASSES in the header), made again
-- only when what it is made from has changed (mkey: dt, the grass, the
-- rest speed, pass.speed_max). None (mn = 0) without a `pass` section.
local function sought_table(state, P)
	local pc = state.cfg.pass
	if pc == nil then
		P.mn = 0
		return
	end
	local bc = state.cfg.ball
	local key = P.mkey
	if key[1] == state.dt and key[2] == bc.roll_decel and key[3] == bc.roll_drag and key[4] == bc.rest_speed and key[5] == pc.speed_max then
		return
	end
	key[1], key[2], key[3], key[4], key[5] = state.dt, bc.roll_decel, bc.roll_drag, bc.rest_speed, pc.speed_max
	P.mn = seek.pace_table(state, P.ms, P.mv)
end

-- Is the real ball where the track said it would be k ticks after t0?
local function on_track(P, b, k)
	if k < 0 or k > P.tn then
		return false
	end
	local function off(a, c)
		local d = a - c
		return d > SAME or d < -SAME
	end
	return not (off(P.tx[k], b.x) or off(P.ty[k], b.y) or off(P.tz[k], b.z) or off(P.tvx[k], b.vx) or off(P.tvy[k], b.vy))
end

-- The free ball's track (see the header).
local function track(state, P)
	local b = state.ball
	if P.loose == 0 then
		P.tn = 0
		return
	end
	if P.tn > 0 and on_track(P, b, state.tick - P.t0) then
		return
	end
	local horizon = whole(state.cfg.perceive.horizon_ticks, 1)
	local sb = scratch.ball
	sb.x, sb.y, sb.z = b.x, b.y, b.z
	sb.vx, sb.vy, sb.vz = b.vx, b.vy, b.vz
	sb.spin = b.spin
	sb.lift = b.lift
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang
	sb.fly_dn, sb.fly_drop = b.fly_dn, b.fly_drop -- (a free kick's dip, plan 69)
	sb.bend, sb.bend_i, sb.bend_n, sb.bend_late = b.bend, b.bend_i, b.bend_n, b.bend_late -- (and its bend)
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by, sb.owner = b.last_touch, b.rebound, 0, 0, 0
	scratch.cfg = state.cfg
	scratch.geom = state.geom
	scratch.dt = state.dt
	scratch.tick = state.tick
	local tx, ty, tz, tvx, tvy = P.tx, P.ty, P.tz, P.tvx, P.tvy
	tx[0], ty[0], tz[0], tvx[0], tvy[0] = b.x, b.y, b.z, b.vx, b.vy
	local n = 0
	local tw = NONE
	local dead = state.geom.half_length + state.cfg.ball.radius
	local lines_on, ey, xn, xp = M.edges(state)
	for k = 1, horizon do
		local evs = scratch.events
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		scratch.tick = state.tick + k
		if not ball.step(scratch) then
			break
		end
		tx[k], ty[k], tz[k], tvx[k], tvy[k] = sb.x, sb.y, sb.z, sb.vx, sb.vy
		n = k
		if tw == NONE then
			-- the first tick it meets a wall, the woodwork or a net, goes in,
			-- or is wholly over an end line (dead)
			local hit = sb.in_goal ~= 0 or sb.x > dead or sb.x < -dead
			for e = 1, #evs do
				local et = evs[e].type
				if et == "wall" or et == "post" or et == "net" or et == "goal" then
					hit = true
				end
			end
			if hit then
				tw = k
			end
		end
		if lines_on and sb.in_goal == 0 and (sb.y > ey or sb.y < -ey or sb.x > xp or sb.x < -xn) then
			-- out of play (the lines live): dead from here, the track ends
			if tw == NONE then
				tw = k
			end
			break
		end
		if sb.in_goal ~= 0 or (sb.vx == 0 and sb.vy == 0 and sb.vz == 0 and sb.z <= 0) then
			break -- in a goal, or lying still: the rest of the track is this point
		end
	end
	for k = #tx, n + 1, -1 do
		tx[k], ty[k], tz[k], tvx[k], tvy[k] = nil, nil, nil, nil, nil
	end
	P.t0 = state.tick
	P.tn = n
	P.tw = tw
end

-- Fill the scan arrays with the players of `squad` (ids), less `skip`
-- (race.load, their bodies from P). Returns the count.
local function load(state, P, squad, skip, n)
	return race.load(state, P, squad, skip, n)
end

-- First tick of the free-ball track at which scan player j can be on it.
-- Returns ticks from now, the track index.
local function meet_track(state, P, j, step, low, cool, cr, cv2, pk, pv2)
	local tx, ty, tz = P.tx, P.ty, P.tz
	local tvx, tvy = P.tvx, P.tvy
	local now = state.tick - P.t0 -- the track index of "now"
	local tn = P.tn
	local x, y, v, w, r = sx[j], sy[j], sv[j], sw[j], sr[j]
	local function can(k)
		local rel = k - now
		if rel < cool or tz[k] > low then
			return false
		end
		if pk ~= nil and k < pk and (tz[k] > 0 or tvx[k] * tvx[k] + tvy[k] * tvy[k] >= pv2) then
			return false -- their pass, still a pass there (A PASS IS NEVER CUT OUT)
		end
		local rr = r
		if cr ~= nil and tvx[k] * tvx[k] + tvy[k] * tvy[k] >= cv2 then
			rr = cr -- their pass running on past him (load_sides)
		end
		local d = d8(tx[k] - x, ty[k] - y) - rr
		return d <= 0 and rel >= w or d <= (rel - w) * v
	end
	local prev = now - 1
	local k = now
	while k <= tn do
		if can(k) then
			-- step back over the ticks the stride skipped
			while k - 1 > prev and can(k - 1) do
				k = k - 1
			end
			return k - now, k
		end
		prev = k
		k = k + step
	end
	if tn > prev and can(tn) then
		k = tn
		while k - 1 > prev and can(k - 1) do
			k = k - 1
		end
		return k - now, k
	end
	-- not on it within the track: where it ends (lying still, or the horizon)
	local d = d8(tx[tn] - x, ty[tn] - y) - r
	local t = w
	if d > 0 then
		if not (v > 0) then
			return NONE, tn
		end
		t = t + d / v
	end
	local rel = tn - now
	if t < rel then
		t = rel
	end
	if t < cool then
		t = cool
	end
	return t, tn
end

-- Every player's meet, and each team's first and second man.
local function meets(state, P)
	local players = state.players
	local fx = state.fixture
	local b = state.ball
	local meet, mx, my = P.meet, P.mx, P.my
	for i = 1, #players do
		meet[i] = NONE
		mx[i], my[i] = b.x, b.y
	end
	local cfg = state.cfg
	if P.loose == 1 and P.tn >= 0 then
		local step = whole(cfg.perceive.sample_ticks, 1)
		local low = cfg.dribble.gather_height
		-- A PASS RUNS ON PAST HIM (load_sides): for the side that did not
		-- touch it last, while it goes at the intercept speed or more
		local cr, cv = race.cut(state)
		local cv2 = cr and cv * cv or 0
		-- A PASS IS NEVER CUT OUT: while a pass of one side is alive (fixture.lua
		-- THE PASS ON ITS WAY), the other side meets it only where it has
		-- become a loose ball (on the grass slower than fixture.loose_speed) or
		-- from the track index its fixture.pass_max_ticks run out
		local pt, pk, pv2 = 0, nil, 0
		if dribble.no_cut(cfg) and fx.pass_by ~= 0 then
			local fc = cfg.fixture
			pt = fx.pass_team
			pk = state.tick - P.t0 + whole(fc.pass_max_ticks, 0) - fx.pass_ticks
			pv2 = fc.loose_speed * fc.loose_speed
		end
		-- A SHOT RUNS THROUGH HIS OWN SIDE (dribble.lua): while a shot is on
		-- its way, the shooter's side meets it only where it has become a
		-- loose ball, as the other side meets a pass
		local st = dribble.live_shot(state)
		local sv2 = 0
		if st ~= 0 then
			sv2 = cfg.fixture.loose_speed * cfg.fixture.loose_speed
		end
		for t = 1, 2 do
			local squad = hide.squad(state, t)
			local n = load(state, P, squad, 0, 0)
			local tcr = nil
			if cr ~= nil and P.last_team ~= 0 and P.last_team ~= t then
				tcr = cr
			end
			local tpk, tpv2 = nil, pv2
			if pt ~= 0 and pt ~= t then
				tpk = pk
			end
			if st ~= 0 and st == t then
				tpk, tpv2 = huge, sv2 -- (the shot's own side: only where it is loose)
			end
			for j = 1, n do
				local p = players[sid[j]]
				local cool = P.cool[p.id]
				local rel, k = meet_track(state, P, j, step, low, cool, tcr, cv2, tpk, tpv2)
				meet[p.id] = rel
				mx[p.id], my[p.id] = P.tx[k], P.ty[k]
			end
		end
	elseif P.owner ~= 0 then
		-- an owned ball goes where its owner runs: the first tick each
		-- opponent's body can be on it if he runs on as he is going (kept
		-- inside the walls), sampled like the free ball's track
		local o = P.owner_team
		local owner = players[P.owner]
		meet[P.owner] = 0
		local squad = hide.squad(state, 3 - o)
		local contact = M.contact_reach(state)
		local horizon = whole(cfg.perceive.owned_horizon_ticks, 1)
		local step = whole(cfg.perceive.sample_ticks, 1)
		local geom = state.geom
		local lim_x, lim_y = geom.half_length, geom.wall_y - cfg.ball.radius
		local lines_on, ey = M.edges(state)
		if lines_on then
			lim_y = ey -- the lines live: it is kept in play
		end
		local vx, vy = owner.vx * state.dt, owner.vy * state.dt
		local function at(k)
			local x, y = b.x + vx * k, b.y + vy * k
			if x > lim_x then
				x = lim_x
			elseif x < -lim_x then
				x = -lim_x
			end
			if y > lim_y then
				y = lim_y
			elseif y < -lim_y then
				y = -lim_y
			end
			return x, y
		end
		for i = 1, #squad do
			local p = players[squad[i]]
			local found = NONE
			local prev = -1
			local k = 0
			while k <= horizon do
				local x, y = at(k)
				if M.take_time(P, p, x, y, contact) <= k then
					while k - 1 > prev do
						local x1, y1 = at(k - 1)
						if M.take_time(P, p, x1, y1, contact) > k - 1 then
							break
						end
						k = k - 1
					end
					found = k
					break
				end
				prev = k
				k = k + step
			end
			local x, y = at(horizon)
			if found == NONE then
				-- not before the horizon (he is chasing it at the same pace):
				-- whenever he gets to where it will be then
				found = horizon + M.take_time(P, p, x, y, contact)
			else
				x, y = at(found)
			end
			meet[p.id] = found
			mx[p.id], my[p.id] = x, y
		end
	end
	for t = 1, 2 do
		local squad = hide.squad(state, t)
		local f, ft, s, st = 0, NONE, 0, NONE
		for i = 1, #squad do
			local id = squad[i]
			local m = meet[id]
			if m < ft then
				s, st = f, ft
				f, ft = id, m
			elseif m < st then
				s, st = id, m
			end
		end
		if ft >= NONE then
			f = 0
		end
		if st >= NONE then
			s = 0
		end
		P.first[t], P.first_t[t], P.second[t], P.second_t[t] = f, ft, s, st
	end
end

local MAX_SHOT_TICKS = 120 -- longest a shot's way to the goal line is followed (2 s)

-- The carrier's shots (see the header): for each facing that can be on goal.
local function shots(state, P, cp)
	local cfg = state.cfg
	local kc = cfg.kick
	local geom = state.geom
	local fx = state.fixture
	local players = state.players
	local team = cp.team
	local g = geom.goals[state.teams[team].attacks]
	local opp = hide.squad(state, 3 - team)
	local dt = state.dt
	local r = cfg.ball.radius
	local contact = M.contact_reach(state)
	local gather_r = cfg.dribble.gather_radius
	local cut_r, cut_v = race.cut(state)
	local low = cfg.dribble.gather_height
	local tall = cfg.player.body_height
	local v = P.v[cp.id]
	local hold = kick.hold_ticks(cfg)
	local climb = whole(kc.shot_climb_ticks, 1)
	local jump = kc.shot_jump
	local top = kc.shot_top - 2 * r -- the ball's bottom when it is up
	local drag = cfg.ball.air_drag
	local carry = cfg.dribble.carry_distance
	local window = whole(cfg.perceive.block_window_ticks, 0)
	-- beyond the shot zone a hold is a punt, not a shot: nothing to judge
	local zone = (geom.half_length - g.side * cp.x) <= geom.shot_zone
	-- how long his shot is up: no further than his shooting carries it (plan
	-- 72, kick.lua's shot_plan); nil = no limit. From there it falls.
	local held = nil
	local far = kick.shot_carry(cfg, cp)
	if far ~= nil and zone then
		held = kick.ticks_to(state, far, kick.launch_speed(cfg, cp, kick.POWER, kick.SHOT), climb + whole(kc.shot_hold_ticks, 1))
		if climb > held then
			climb = held
		end
	end
	for d = 1, 8 do
		P.sb[d], P.ss[d], P.sw[d], P.sk[d] = 0, -NONE, -NONE, 0
		local ux, uy = DIR_X[d], DIR_Y[d]
		local toward = g.side * ux
		if toward > 0 and zone then
			-- which strike it is, as kick.style will see it on the strike
			-- tick (a tap facing the goal line within finish_range is the
			-- finish), and so how long the wind-up is
			local gap = geom.half_length - g.side * cp.x
			local tap = kc.finish_range > 0 and gap * gap + cp.y * cp.y <= kc.finish_range * kc.finish_range
			local wind = tap and 2 or hold -- ticks from now to the strike
			P.sk[d] = wind
			-- 1. the wind-up: he runs on along d, the ball at his feet;
			-- the soonest an opponent can take it, against when it is there
			local slack = NONE
			for k = 1, wind do
				local run = v * k + carry
				local bx, by = cp.x + ux * run, cp.y + uy * run
				for i = 1, #opp do
					local o = players[opp[i]]
					local t = M.take_time(P, o, bx, by, contact) - k
					if t < slack then
						slack = t
					end
				end
			end
			P.sw[d] = slack
			-- 2. the path: from where it is struck to the goal line, at the
			-- shot's pace (less the air) and height
			local run = v * (wind - 1) + carry
			local sx0, sy0 = cp.x + ux * run, cp.y + uy * run
			local len = (geom.half_length - g.side * sx0) / toward
			local speed = kick.launch_speed(cfg, cp, tap and kick.PASS or kick.POWER, tap and kick.FINISH or kick.SHOT)
			local dist, best, who = 0, NONE, 0
			for k = 0, MAX_SHOT_TICKS do
				if dist > len then
					break
				end
				-- how high its bottom is k ticks after the strike (the climb
				-- of kick.lua's flight plan; a finish stays low)
				local z = 0
				if not tap then
					local x = k / climb
					if x > 1 then
						x = 1
					end
					z = top * (2 * jump * (x - 0.5 * x * x) + (1 - jump) * (3 * x * x - 2 * x * x * x))
					if held ~= nil and k > held then
						local t = (k - held) * dt
						z = z - 0.5 * cfg.ball.gravity * t * t
						if not (z > 0) then
							z = 0 -- down: it runs on along the grass (its bounces not counted)
						end
					end
				end
				if z < tall then
					local px, py = sx0 + ux * dist, sy0 + uy * dist
					for i = 1, #opp do
						local o = players[opp[i]]
						local t = M.time_to(P, o, px, py, contact)
						if z <= low then
							local gr = gather_r
							if cut_r ~= nil and speed >= cut_v then
								gr = cut_r -- (a shot running on past him: load_sides)
							end
							local tg = M.take_time(P, o, px, py, gr)
							if tg < t then
								t = tg
							end
						end
						-- he steps into its path only within the block window
						-- (or before it passes, if that is sooner)
						local ball_t = wind + k
						if ball_t > window then
							ball_t = window
						end
						t = t - ball_t
						if t < best then
							best, who = t, o.id
						end
					end
				end
				dist = dist + speed * dt
				speed = speed - drag * speed * speed * dt
			end
			P.ss[d], P.sb[d] = best, who
		end
	end
end

-- A tap struck from (bx, by) along the unit way (ux, uy), rolling as the
-- table ps[0..pn] says (ps[k] = where it is k + lead ticks from now): the
-- first of the loaded team-mates and of the loaded opponents to get to it,
-- and when it reaches a wall or an end line. race.judge: the one
-- implementation, shared with the through ball's aim (through.lua).
local judge = race.judge

-- Load the scan arrays for a ball played by cp: his team-mates first
-- (1..nm), then the opponents and their keeper (nm+1..n). Returns nm, n.
-- (race.load_sides, their bodies from P.) THE BALL NEVER HITS A MAN
-- (fixture.no_deflect, dribble.lua): a ball that meets a man below his
-- height is his, so a team-mate is judged able to take a ball in the air up
-- to player.body_height, as an opponent already is (the same reach), not
-- only below dribble.gather_height. Without the key, as before.
-- A PASS RUNS ON PAST HIM (fixture.intercept_radius, dribble.lua): an
-- outfield man of theirs gets to a ball of ours going at
-- fixture.intercept_speed or more only within the intercept radius of its
-- path, not within the whole gather zone (race.sk, sq). With the radius 0,
-- as before.
-- A PASS IS NEVER CUT OUT (fixture.no_cut_out, dribble.lua): with
-- `as_pass` (a tap, a through ball, a throw to a man or into space: a ball
-- the match will treat as a pass) an outfield man of theirs cannot have it
-- at all while it goes at fixture.loose_speed or more or is in the air,
-- before fixture.pass_max_ticks (race.sk -1); their keeper as ever.
local sk, sq = race.sk, race.sq
local function load_sides(state, P, cp, as_pass)
	local nm, n = race.load_sides(state, P, cp)
	if dribble.no_deflect(state.cfg) then
		local tall = state.cfg.player.body_height
		for j = 1, nm do
			sh[j] = tall
		end
	end
	race.pass_most = NONE
	local fc = state.cfg.fixture
	if as_pass and dribble.no_cut(state.cfg) then
		local players = state.players
		local q = fc.loose_speed * state.dt
		if not (q >= 0) then
			q = 0
		end
		race.pass_most = whole(fc.pass_max_ticks, 0)
		-- (fixture.ball_through_men 0, AT HIS FEET IT IS HIS: he does not go for
		-- it, but a pass that comes to where he stands is his: sk -2)
		local mode = -2
		if type(fc.ball_through_men) == "number" and fc.ball_through_men >= 1 then
			mode = -1
		end
		local cr, cv = race.cut(state)
		race.stand_r, race.stand_q = cr or 0, (cv or 0) * state.dt
		race.stand_back = whole(state.cfg.perceive.sample_ticks, 1)
		race.stand_run = whole(fc.pass_stride_ticks or 0, 0)
		for j = nm + 1, n do
			if players[sid[j]].role == "outfield" then
				sk[j], sq[j] = mode, q
			end
		end
		return nm, n
	end
	local cr, cv = race.cut(state)
	if cr ~= nil then
		local players = state.players
		local q = cv * state.dt
		for j = nm + 1, n do
			if players[sid[j]].role == "outfield" then
				sk[j], sq[j] = cr, q
			end
		end
	end
	return nm, n
end

-- THE ARRIVAL (A PASS IS NEVER CUT OUT): nobody of theirs goes for a pass
-- on its way, so what counts is the man who has it: the ticks after he
-- takes it at (x, y) before the first outfield man of team `them` can be on
-- him there (his body on the ball, M.contact_reach), from where each of
-- them stands now (they hold their places and their men meanwhile).
-- Returns ticks, id (NONE, 0 = nobody).
local function arrival(state, P, them, x, y)
	local squad = hide.squad(state, them)
	local players = state.players
	local reach = M.contact_reach(state)
	local best, who = NONE, 0
	for i = 1, #squad do
		local o = players[squad[i]]
		local t = M.time_to(P, o, x, y, reach)
		if t < best then
			best, who = t, o.id
		end
	end
	return best, who
end

-- A line's first opponent (o at tick ot) under A PASS IS NEVER CUT OUT: the
-- sooner of the man who gets the ball once it is loose (the judge) and the
-- man who is on the team-mate who takes it at (mx, my) at tick mt
-- (arrival, counted from then). Unchanged with the rule off, or for a ball
-- nobody of ours takes. Returns o, ot.
local function on_arrival(state, P, cp, mt, mx, my, o, ot)
	if mt >= NONE or not dribble.no_cut(state.cfg) then
		return o, ot
	end
	local t, who = arrival(state, P, 3 - cp.team, mx, my)
	if t < NONE and mt + t < ot then
		return who, mt + t
	end
	return o, ot
end

-- Judge the 8 lines of one kind of ball played by cp (the scan arrays
-- loaded: load_sides): along each way d it leaves from (ox, oy) + run * d,
-- and tab[k] (k = 0..tn; tz[k] its height, nil = on the grass) is where it
-- is k + lead ticks from now. Fills am..aoy[d] as the carrier's lines are
-- filled (see the header: lm, lmt, lmx, lmy, lo, lot, lw, lox, loy).
local function judge8(state, P, nm, n, ox, oy, run, tab, tn, tz, lead, am, amt, amx, amy, ao, aot, aw, aox, aoy)
	local cfg = state.cfg
	local step = whole(cfg.perceive.sample_ticks, 1)
	local slack = whole(cfg.perceive.receive_slack_ticks, 0)
	local ly, lxn, lxp = limits(state)
	for d = 1, 8 do
		local ux, uy = DIR_X[d], DIR_Y[d]
		local bx, by = ox + ux * run, oy + uy * run
		aox[d], aoy[d] = bx, by
		local bm, bmk, bo, bok, kw = judge(bx, by, ux, uy, tab, tn, lead, step, slack, nm, n, ly, lxn, lxp, tz)
		am[d], ao[d] = bm, bo
		amt[d] = (bmk < NONE) and bmk + lead or NONE
		aot[d] = (bok < NONE) and bok + lead or NONE
		aw[d] = (kw < NONE) and kw + lead or NONE
		if bm ~= 0 then
			local kk = bmk
			if kk > tn then
				kk = tn
			end
			kk = floor(kk)
			amx[d], amy[d] = bx + ux * tab[kk], by + uy * tab[kk]
		else
			amx[d], amy[d] = bx, by
		end
	end
end

-- Judge cp's tap along facing d (the scan arrays loaded: load_sides),
-- struck from (ox, oy) + run * d with him at his place + hrun * d, `ahead`
-- ticks from now (his team-mates taken to be where their runs have taken
-- them by then), its line tick k lead ticks from now: the ball a tap would
-- really be (SOUGHT PASSES in the header: seek.aim, as the sim strikes it).
-- Writes out.lm .. out.loy and out.lto, lux, luy, lsp, lkb at d (out is P
-- for the carrier's lines; the tables read are P's).
local function tap_one(state, P, out, cp, nm, n, ox, oy, run, hrun, lead, ahead, d)
	local cfg = state.cfg
	local step = whole(cfg.perceive.sample_ticks, 1)
	local slack = whole(cfg.perceive.receive_slack_ticks, 0) -- (a ball to a man: named_slack_ticks, below)
	local ly, lxn, lxp = limits(state)
	local ms, mn = P.ms, P.mn
	local fx, fy = DIR_X[d], DIR_Y[d]
	local bx, by = ox + fx * run, oy + fy * run
	out.lox[d], out.loy[d] = bx, by
	local q, ux, uy, sp
	if cfg.pass ~= nil and mn > 0 then
		q, ux, uy, sp = seek.aim(state, kick, cp, cp.x + fx * hrun, cp.y + fy * hrun, fx, fy, bx, by, ms, P.mv, mn, ahead)
	end
	local tab, tn, base, only = P.ps, P.pn, 0, 0
	if q == nil then
		-- into space: along d at kick.pass_speed, the pass table
		ux, uy = fx, fy
		out.lto[d], out.lsp[d], out.lkb[d] = 0, cfg.kick.pass_speed, -1
	else
		-- to him: the pace table from the tick it is that fast (to the
		-- nearest tick), and he is the only one of us who counts
		base = floor(seek.index_of_speed(P.mv, mn, sp) + 0.5)
		if base > mn then
			base = mn
		end
		tab, tn = ms, mn - base
		for j = 1, nm do
			if sid[j] == q.id then
				only = j
			end
		end
		if only == 0 then
			only = -1 -- (his own keeper, plan 82 B: no outfield man of ours takes it; brains/a/pass.lua judges that ball itself)
		end
		slack = whole(cfg.perceive.named_slack_ticks, 0) -- he knows it is his the tick it is struck
		out.lto[d], out.lsp[d], out.lkb[d] = q.id, sp, base
	end
	out.lux[d], out.luy[d] = ux, uy
	local bm, bmk, bo, bok, kw = judge(bx, by, ux, uy, tab, tn, lead, step, slack, nm, n, ly, lxn, lxp, nil, base, only)
	out.lm[d], out.lo[d] = bm, bo
	out.lmt[d] = (bmk < NONE) and bmk + lead or NONE
	out.lot[d] = (bok < NONE) and bok + lead or NONE
	out.lw[d] = (kw < NONE) and kw + lead or NONE
	if bm ~= 0 then
		local kk = bmk
		if kk > tn then
			kk = tn
		end
		kk = floor(kk)
		local at = tab[base + kk] - tab[base]
		out.lmx[d], out.lmy[d] = bx + ux * at, by + uy * at
	else
		out.lmx[d], out.lmy[d] = bx, by
	end
	out.lo[d], out.lot[d] = on_arrival(state, P, cp, out.lmt[d], out.lmx[d], out.lmy[d], out.lo[d], out.lot[d])
end

-- The 8 taps of cp into the carrier's lines (tap_one for every facing).
local function taps8(state, P, cp, nm, n, ox, oy, run, hrun, lead, ahead)
	for d = 1, 8 do
		tap_one(state, P, P, cp, nm, n, ox, oy, run, hrun, lead, ahead, d)
	end
end

-- No shots from here (a restart): every facing marked as none.
local function no_shots(P)
	P.sc = 0
	for d = 1, 8 do
		P.sb[d], P.ss[d], P.sw[d], P.sk[d] = 0, -NONE, -NONE, 0
	end
end

-- What the throw tables are made from (THROW TABLES in the header), in a
-- fixed order: the throws, then every number of the ball model.
local THROW_KEYS = { "throw_tap_speed", "throw_tap_loft", "throw_hold_speed", "throw_hold_loft", "throw_height" }
local BALL_KEYS = { "radius", "gravity", "air_drag", "max_speed", "bounce_restitution", "bounce_friction", "bounce_grip_max", "bounce_stop_speed",
	"bounce_spin_loss", "roll_decel", "roll_drag", "rest_speed", "spin_decay", "spin_decay_ground", "curl_strength", "lift_decay",
	"curl_ground_factor", "max_spin", "sweep_step" }

-- A thrown ball's flight table: the real ball model (ball.step) on a copy,
-- launched as restart.lua throws (from throw_height, at `speed` with `loft`
-- of it upward, along +x). s[k], z[k] (k = 0..n) how far along and how high
-- (its bottom) it is k ticks after it leaves his hands. It ends when the
-- ball lies still, after perceive.horizon_ticks, or at anything it would
-- meet (it is flown from near one end along the pitch: further than that is
-- out of play wherever it is thrown from). Returns n.
local function air_table(state, speed, loft, h0, s, z)
	local sb = scratch.ball
	local geom = state.geom
	local x0 = -geom.half_length + 2
	if not (speed > 0) then
		speed = 0
	end
	loft = loft or 0
	if loft < 0 then
		loft = 0
	elseif loft > kick.loft_max(state.cfg) then
		loft = kick.loft_max(state.cfg)
	end
	if not (h0 > 0) then
		h0 = 0
	end
	ball.place(sb, x0, 0, h0)
	ball.launch(sb, speed * math.sqrt(1 - loft * loft), 0, speed * loft, 0, nil)
	scratch.cfg = state.cfg
	scratch.geom = geom
	scratch.dt = state.dt
	s[0], z[0] = 0, h0
	local n = 0
	local horizon = whole(state.cfg.perceive.horizon_ticks, 1)
	for k = 1, horizon do
		local evs = scratch.events
		for e = #evs, 1, -1 do
			evs[e] = nil
		end
		scratch.tick = state.tick + k
		if not ball.step(scratch) then
			break
		end
		s[k], z[k] = sb.x - x0, sb.z
		n = k
		local hit = sb.in_goal ~= 0
		for e = 1, #evs do
			local et = evs[e].type
			if et == "wall" or et == "post" or et == "net" or et == "goal" then
				hit = true
			end
		end
		if hit or (sb.vx == 0 and sb.vy == 0 and sb.vz == 0 and sb.z <= 0) then
			break
		end
	end
	for k = #s, n + 1, -1 do
		s[k], z[k] = nil, nil
	end
	return n
end

-- The throw tables, rebuilt only when what they are made from has changed.
local function key_of(t, k)
	local v = t[k]
	if type(v) ~= "number" then
		return 0
	end
	return v
end
-- The value of throw key k as the throws use it: the long throw's keys
-- (throw_long_speed, throw_long_loft) for the hold's with THE NEW THROW-IN
-- (restart.hold_speed_loft).
local function throw_key(state, fc, k)
	if fc.throw_long_speed ~= nil and restart.new_on(state) then
		if k == "throw_hold_speed" then
			k = "throw_long_speed"
		elseif k == "throw_hold_loft" then
			k = "throw_long_loft"
		end
	end
	return key_of(fc, k)
end

local function throw_tables(state, P)
	local fc, bc = state.cfg.fixture, state.cfg.ball
	local key = P.qkey
	local same = #key == #THROW_KEYS + #BALL_KEYS + 1 and key[1] == state.dt
	local j = 1
	for i = 1, #THROW_KEYS do
		j = j + 1
		if same and key[j] ~= throw_key(state, fc, THROW_KEYS[i]) then
			same = false
		end
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		if same and key[j] ~= key_of(bc, BALL_KEYS[i]) then
			same = false
		end
	end
	if same then
		return
	end
	key[1] = state.dt
	j = 1
	for i = 1, #THROW_KEYS do
		j = j + 1
		key[j] = throw_key(state, fc, THROW_KEYS[i])
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		key[j] = key_of(bc, BALL_KEYS[i])
	end
	local h0 = key_of(fc, "throw_height")
	P.qn = air_table(state, key_of(fc, "throw_tap_speed"), key_of(fc, "throw_tap_loft"), h0, P.qs, P.qz)
	P.hn = air_table(state, throw_key(state, fc, "throw_hold_speed"), throw_key(state, fc, "throw_hold_loft"), h0, P.hs, P.hz)
end

-- THE NEW THROW-IN's lines (RESTART LINES in the header): scratch,
-- rewritten by every judgement and never carried between calls. Per facing
-- d the tap's throw (aq: the team-mate, 0 = nobody; aux, auy its way; av,
-- al its pace and loft) and Triangle's (bq .. bl as those, bpx, bpy where
-- it comes down; bq 0 = no through throw that way: it would be the tap);
-- the flight table of the line being judged (fs, fz).
local aq, aux, auy, av, al = {}, {}, {}, {}, {}
local bq, bux, buy, bv, bl, bpx, bpy = {}, {}, {}, {}, {}, {}, {}
local fs, fz = { [0] = 0 }, { [0] = 0 }

-- The scan index (1..nm) of team-mate id, or -1 (nobody of ours counts).
local function scan_of(nm, id)
	for j = 1, nm do
		if sid[j] == id then
			return j
		end
	end
	return -1
end

-- THE NEW THROW-IN (match/sim/restart.lua; RESTART LINES in the header):
-- the taker cp's throws judged as the sim will throw them. For each facing
-- d the tap's throw (restart.throw_plan: to the feet of the man the
-- sought pass's funnel finds, or along d at the tapped throw's pace),
-- thrown the tick after the press (lead 1), into the lines lm .. loy, lto,
-- lux, luy, lsp (lkb -1); Triangle's throw (into space ahead of the man the
-- through ball is for), thrown on the press (lead 0), into the through
-- ball's arrays wt .. ww (wkb -1; wt 0: nobody, the tap). Each flown with
-- the real ball from over his head (air_table); a throw to a man is his
-- alone among us (named_slack_ticks). The plans are made first: the
-- through ball's search loads race.lua's scan arrays itself.
local function new_throws(state, P, cp)
	local cfg = state.cfg
	local z0 = key_of(cfg.fixture, "throw_height")
	for d = 1, 8 do
		local fx, fy = DIR_X[d], DIR_Y[d]
		-- (a throw to a man does not depend on the facing that finds him)
		local same = 0
		local q = nil
		if cfg.pass ~= nil then
			q = seek.pick(state, cp, fx, fy, cp.x, cp.y, 0)
		end
		if q ~= nil then
			for e = 1, d - 1 do
				if aq[e] == q.id then
					same = e
				end
			end
		end
		local pl
		if same ~= 0 then
			aq[d], aux[d], auy[d], av[d], al[d] = aq[same], aux[same], auy[same], av[same], al[same]
		else
			pl = restart.throw_plan(state, cp, fx, fy, restart.TAP, cp.x, cp.y, z0, q)
			aq[d], aux[d], auy[d], av[d], al[d] = pl.q, pl.ux, pl.uy, pl.v, pl.loft
		end
		bq[d] = 0
		if cfg.through ~= nil then
			q = through.low_target(state, cp, fx, fy, true)
			same = 0
			if q ~= nil then
				for e = 1, d - 1 do
					if bq[e] == q.id then
						same = e
					end
				end
			end
			if same ~= 0 then
				bq[d], bux[d], buy[d], bv[d], bl[d], bpx[d], bpy[d] = bq[same], bux[same], buy[same], bv[same], bl[same], bpx[same], bpy[same]
			elseif q ~= nil then
				pl = restart.throw_plan(state, cp, fx, fy, restart.THROUGH, cp.x, cp.y, z0)
				if pl.kind == restart.THROUGH then
					bq[d], bux[d], buy[d], bv[d], bl[d], bpx[d], bpy[d] = pl.q, pl.ux, pl.uy, pl.v, pl.loft, pl.px, pl.py
				end
			end
		end
	end
	local nm, n = load_sides(state, P, cp, true) -- (the tap's and Triangle's throws are passes: fixture.lua)
	local step = whole(cfg.perceive.sample_ticks, 1)
	local slack = whole(cfg.perceive.receive_slack_ticks, 0)
	local named = whole(cfg.perceive.named_slack_ticks, 0)
	local ly, lxn, lxp = limits(state)
	local bx, by = cp.x, cp.y
	for d = 1, 8 do
		-- the tap's throw, the tick after the press
		local lead = 1
		local tn = air_table(state, av[d], al[d], z0, fs, fz)
		local only, sl = 0, slack
		if aq[d] ~= 0 then
			only, sl = scan_of(nm, aq[d]), named
		end
		local ux, uy = aux[d], auy[d]
		local bm, bmk, bo, bok, kw = judge(bx, by, ux, uy, fs, tn, lead, step, sl, nm, n, ly, lxn, lxp, fz, 0, only)
		P.lox[d], P.loy[d] = bx, by
		P.lm[d], P.lo[d] = bm, bo
		P.lmt[d] = (bmk < NONE) and bmk + lead or NONE
		P.lot[d] = (bok < NONE) and bok + lead or NONE
		P.lw[d] = (kw < NONE) and kw + lead or NONE
		if bm ~= 0 then
			local kk = bmk
			if kk > tn then
				kk = tn
			end
			kk = floor(kk)
			P.lmx[d], P.lmy[d] = bx + ux * fs[kk], by + uy * fs[kk]
		else
			P.lmx[d], P.lmy[d] = bx, by
		end
		P.lo[d], P.lot[d] = on_arrival(state, P, cp, P.lmt[d], P.lmx[d], P.lmy[d], P.lo[d], P.lot[d])
		P.lto[d], P.lux[d], P.luy[d], P.lsp[d], P.lkb[d] = aq[d], ux, uy, av[d], -1
		-- Triangle's throw, on the press
		P.wt[d], P.wkb[d] = bq[d], -1
		if bq[d] == 0 then
			P.wpx[d], P.wpy[d], P.wux[d], P.wuy[d], P.wsp[d] = bx, by, DIR_X[d], DIR_Y[d], 0
			P.wm[d], P.wmt[d], P.wmx[d], P.wmy[d], P.wo[d], P.wot[d], P.ww[d] = 0, NONE, bx, by, 0, NONE, NONE
		else
			lead = 0
			ux, uy = bux[d], buy[d]
			tn = air_table(state, bv[d], bl[d], z0, fs, fz)
			bm, bmk, bo, bok, kw = judge(bx, by, ux, uy, fs, tn, lead, step, named, nm, n, ly, lxn, lxp, fz, 0, scan_of(nm, bq[d]))
			P.wpx[d], P.wpy[d], P.wux[d], P.wuy[d], P.wsp[d] = bpx[d], bpy[d], ux, uy, bv[d]
			P.wm[d], P.wo[d] = bm, bo
			P.wmt[d] = (bmk < NONE) and bmk + lead or NONE
			P.wot[d] = (bok < NONE) and bok + lead or NONE
			P.ww[d] = (kw < NONE) and kw + lead or NONE
			if bm ~= 0 then
				local kk = bmk
				if kk > tn then
					kk = tn
				end
				kk = floor(kk)
				P.wmx[d], P.wmy[d] = bx + ux * fs[kk], by + uy * fs[kk]
			else
				P.wmx[d], P.wmy[d] = bx, by
			end
			P.wo[d], P.wot[d] = on_arrival(state, P, cp, P.wmt[d], P.wmx[d], P.wmy[d], P.wo[d], P.wot[d])
		end
	end
	return nm, n
end

-- The restart lines (RESTART LINES in the header): the taker of a throw-in,
-- a corner or the kick-off, stood on his place with the ball.
local function restart_lines(state, P, r)
	local cfg = state.cfg
	local c = r.taker
	local cp = state.players[c]
	local throw = r.kind == "throw_in"
	local new = throw and restart.new_on(state)
	local lq = throw and (new and 2 or 1) or 0
	local every = whole(cfg.perceive.lines_every_ticks, 1)
	if P.lc == c and P.lq == lq and state.tick - P.lt < every then
		return
	end
	local b = state.ball
	P.lc, P.lt, P.lbx, P.lby, P.lq = c, state.tick, b.x, b.y, lq
	no_shots(P)
	if new then
		-- THE NEW THROW-IN: his throws as the sim aims them; the long throw
		-- along each way as ever (the new long throw's table)
		throw_tables(state, P)
		local nm, n = new_throws(state, P, cp)
		if dribble.no_cut(cfg) then
			nm, n = load_sides(state, P, cp) -- (the long throw is no pass: A PASS IS NEVER CUT OUT does not hold for it)
		end
		local hold = kick.hold_ticks(cfg)
		judge8(state, P, nm, n, cp.x, cp.y, 0, P.hs, P.hn, P.hz, hold - 1, P.hm, P.hmt, P.hmx, P.hmy, P.ho, P.hot, P.hw, P.hox, P.hoy)
		P.hc, P.hk = c, 1
		return
	end
	local nm, n = load_sides(state, P, cp)
	if throw then
		-- out of his hands where he stands: the tap thrown on the release (the
		-- tick after the press), the long throw when the hold is reached
		throw_tables(state, P)
		judge8(state, P, nm, n, cp.x, cp.y, 0, P.qs, P.qn, P.qz, 1, P.lm, P.lmt, P.lmx, P.lmy, P.lo, P.lot, P.lw, P.lox, P.loy)
		for d = 1, 8 do
			-- thrown along d, never sought
			P.lto[d], P.lux[d], P.luy[d], P.lsp[d], P.lkb[d] = 0, DIR_X[d], DIR_Y[d], 0, -1
		end
		local hold = kick.hold_ticks(cfg)
		judge8(state, P, nm, n, cp.x, cp.y, 0, P.hs, P.hn, P.hz, hold - 1, P.hm, P.hmt, P.hmx, P.hmy, P.ho, P.hot, P.hw, P.hox, P.hoy)
		P.hc, P.hk = c, 1
	else
		-- a corner or the kick-off: his tap pass from the ball on the spot
		-- (turning, he steps round it: it stays there)
		local lead = whole(cfg.perceive.kick_delay_ticks, 1) - 1
		if dribble.no_cut(cfg) then
			nm, n = load_sides(state, P, cp, true) -- (a tap: a pass)
		end
		taps8(state, P, cp, nm, n, b.x, b.y, 0, 0, lead, lead + 1)
		P.hc, P.hk = 0, 0
	end
end

-- The carrier's 8 lines (see the header), or the restart lines while a
-- throw-in or a corner is pending.
local function lines(state, P)
	local fx = state.fixture
	local rs = fx.restart
	if rs ~= nil then
		if rs.stage == "ready" then
			restart_lines(state, P, rs)
		else
			P.lc, P.hc, P.hk = 0, 0, 0
		end
		return
	end
	if P.hk == 1 then
		P.hc, P.hk = 0, 0 -- the long throw has gone
	end
	P.lq = 0
	local c = P.owner
	local players = state.players
	local cp = c ~= 0 and players[c]
	if not cp or (cp.role ~= "outfield" and not back_pass.on(state, cp)) then -- (his keeper with the ball at his feet is a carrier too: plan 82 B)
		P.lc = 0
		return
	end
	local every = whole(state.cfg.perceive.lines_every_ticks, 1)
	if P.lc == c and state.tick - P.lt < every then
		return
	end
	local cfg = state.cfg
	local b = state.ball
	if P.lc ~= c then
		P.lf = state.tick -- (a new man on the ball: his lines first judged now)
	end
	P.lc, P.lt, P.lbx, P.lby = c, state.tick, b.x, b.y
	if P.sc ~= c then
		P.sc = 0 -- his shots are judged two ticks on (shots_due)
	end
	-- The press is on the first tick, the strike on the next (after he has
	-- run on along d): line tick k (the pass table's ps[k]) is lead ticks
	-- from now, and the ball leaves from his carry spot after one tick of
	-- running along d (where a turn to d puts it).
	local lead = whole(cfg.perceive.kick_delay_ticks, 1) - 1
	local run = P.v[c] * lead + cfg.dribble.carry_distance
	local nm, n = load_sides(state, P, cp, true)
	taps8(state, P, cp, nm, n, cp.x, cp.y, run, P.v[c] * lead, lead, lead + 1)
end

--- One facing d of the man on the ball cp judged afresh from the state as
-- it is now, exactly as the carrier's lines judge it (THE CARRIER'S 8
-- LINES): writes out.lm, lmt, lmx, lmy, lo, lot, lw, lox, loy, lto, lux,
-- luy, lsp, lkb at d (tables the caller owns; the percept is read, never
-- written). For a brain about to commit to a tap (brains/a/pass.lua).
function M.tap_line(state, cp, d, out)
	local P = state.percept
	local cfg = state.cfg
	local lead = whole(cfg.perceive.kick_delay_ticks, 1) - 1
	local run = P.v[cp.id] * lead + cfg.dribble.carry_distance
	local nm, n = load_sides(state, P, cp, true)
	tap_one(state, P, out, cp, nm, n, cp.x, cp.y, run, P.v[cp.id] * lead, lead, lead + 1, d)
end

-- The carrier's shots, judged two ticks after his lines (the tick after
-- his through balls), so the three never cost the same tick; with
-- perceive.lines_every_ticks 2 or 1, with the through balls / the lines.
local function shots_due(state, P)
	local c = P.lc
	if c == 0 or state.fixture.restart ~= nil then
		P.sc = 0
		return
	end
	local every = whole(state.cfg.perceive.lines_every_ticks, 1)
	local gap = 2
	if every < 3 then
		gap = every - 1
	end
	if state.tick - P.lt ~= gap then
		return
	end
	P.sc = c
	shots(state, P, state.players[c])
end

-- The carrier's through balls (see the header).
-- Scratch for the high ball's path (rewritten before every read).
local hsx, hsz = { [0] = 0 }, { [0] = 0 }

-- What the high ball's table is made from (THE HIGH BALL'S TABLE in the
-- header), in a fixed order: dt, these, then every number of the ball model.
local FLIGHT_KEYS = { "high_top", "high_up_ticks", "high_jump" }

-- One table of the high ball into F (the percept, or one of HT below): the
-- two reference flights of the plan for `top` (nil: the fixed plan) and
-- where and when each first comes down, in F.fn, fs1, fz1, fs2, fz2, fl1,
-- fa1, fl2, fa2 (see THE HIGH BALL'S TABLE in the header). `meet` (nil:
-- the grass): THE CROSS's tables, where fl1, fa1, fl2, fa2 are where and
-- when it first comes down through that height (through.landing), flown at
-- its own pace (`pace`, through.pace_of: whipped in, plan 83).
local function high_fill(state, F, top, meet, pace)
	local v1, v2 = through.REF_SLOW, through.REF_FAST
	local s1, z1, s2, z2 = F.fs1, F.fz1, F.fs2, F.fz2
	local most = 2 * through.MOST
	local n1 = through.high_path(state, 0, v1, s1, z1, most, top, pace)
	local n2 = through.high_path(state, 0, v2, s2, z2, most, top, pace)
	-- per metre a second of pace; the shorter flight held where it ended
	local n = n1
	if n2 > n then
		n = n2
	end
	local e1, h1, e2, h2 = s1[n1], z1[n1], s2[n2], z2[n2]
	for k = 0, n do
		if k > n1 then
			s1[k], z1[k] = e1, h1
		end
		if k > n2 then
			s2[k], z2[k] = e2, h2
		end
		s1[k], s2[k] = s1[k] / v1, s2[k] / v2
	end
	F.fn = n
	local d1, a1 = through.landing(state, v1, 0, top, meet, pace)
	local d2, a2 = through.landing(state, v2, 0, top, meet, pace)
	F.fl1, F.fa1, F.fl2, F.fa2 = d1 / v1, a1, d2 / v2, a2
end

-- The high ball's table, flown again only when what it is made from has
-- changed (the first time at the end of the mode's setup, not in a tick of
-- play).
local function high_table(state, P)
	local tc, bc = state.cfg.through, state.cfg.ball
	local key = P.fkey
	local same = #key == #FLIGHT_KEYS + #BALL_KEYS + 1 and key[1] == state.dt
	local j = 1
	for i = 1, #FLIGHT_KEYS do
		j = j + 1
		if same and key[j] ~= key_of(tc, FLIGHT_KEYS[i]) then
			same = false
		end
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		if same and key[j] ~= key_of(bc, BALL_KEYS[i]) then
			same = false
		end
	end
	if same then
		return
	end
	key[1] = state.dt
	j = 1
	for i = 1, #FLIGHT_KEYS do
		j = j + 1
		key[j] = key_of(tc, FLIGHT_KEYS[i])
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		key[j] = key_of(bc, BALL_KEYS[i])
	end
	high_fill(state, P, nil)
end

-- THE HIGH BALL'S TABLES BY HEIGHT (plan 78: the high ball's top goes with
-- its length, through.high_top_of). One table a top, made exactly as the
-- percept's own (high_fill) and read through the same field names, kept
-- here and not in the percept: it is worked out from the config alone (dt,
-- TOP_KEYS, the ball model), so it is the same whenever it is made, and a
-- state restored into a fresh process makes it again at its first run. HT[j]
-- is the table of top step j (0 .. HT.n - 1); HT.air the longest time in
-- the air of any of them. None (HT.n 0) with through.high_per_m off: the
-- percept's own table, the one fixed plan, is read then.
-- THE CROSS'S TABLES (plan 79, through.lua THE CROSS): CT, made the same
-- way from the cross's own tops (through.high_tops / high_top_at with
-- cross), with where and when it comes down through through.cross_meet in
-- fl1 .. fa2 (high_fill's meet), so a cross's pace and time are read just
-- as the high ball's. Made with HT, from the same key.
local TOP_KEYS = { "high_per_m", "high_low", "high_top", "high_step", "high_min", "high_fastest", "cross_per_m", "cross_low", "cross_top", "cross_meet", "cross_pace", "cross_fastest" }
local HT = { key = {}, n = 0, air = 0 }
local CT = { n = 0, air = 0 }

-- Fill the tables of family T (HT or CT, cross false / true) afresh.
local function fill_family(state, T, cross)
	local n = through.high_tops(state.cfg, cross)
	local meet = through.meet_of(state.cfg, cross)
	local pace = through.pace_of(state.cfg, cross)
	local air = 0
	for t = 0, n - 1 do
		local F = T[t]
		if F == nil then
			F = { fn = 0, fs1 = { [0] = 0 }, fz1 = { [0] = 0 }, fs2 = { [0] = 0 }, fz2 = { [0] = 0 }, fl1 = 0, fa1 = 0, fl2 = 0, fa2 = 0 }
			T[t] = F
		end
		high_fill(state, F, through.high_top_at(state.cfg, t, cross), meet, pace)
		if F.fa1 > air then
			air = F.fa1
		end
		if F.fa2 > air then
			air = F.fa2
		end
	end
	T.n, T.air = n, air
end

local function high_tables(state)
	local tc, bc = state.cfg.through, state.cfg.ball
	local key = HT.key
	local same = #key == #TOP_KEYS + #BALL_KEYS + 1 and key[1] == state.dt
	local j = 1
	for i = 1, #TOP_KEYS do
		j = j + 1
		if same and key[j] ~= key_of(tc, TOP_KEYS[i]) then
			same = false
		end
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		if same and key[j] ~= key_of(bc, BALL_KEYS[i]) then
			same = false
		end
	end
	if same then
		return
	end
	key[1] = state.dt
	j = 1
	for i = 1, #TOP_KEYS do
		j = j + 1
		key[j] = key_of(tc, TOP_KEYS[i])
	end
	for i = 1, #BALL_KEYS do
		j = j + 1
		key[j] = key_of(bc, BALL_KEYS[i])
	end
	fill_family(state, HT, false)
	fill_family(state, CT, true)
end

-- The table a high ball meant to come down `dist` metres away is read
-- from: the one of its top (HT), or the percept's own (the fixed plan).
-- `cross`: THE CROSS, `dist` to where it meets its man (CT).
local function high_for(state, P, dist, cross)
	local _, j = through.high_top_of(state.cfg, dist, cross)
	if j == nil then
		return P
	end
	high_tables(state)
	if cross then
		return CT[j] or P
	end
	return HT[j] or P
end

--- The longest any high ball is in the air, in ticks (the brain's FACE IT
-- FIRST for the high ball: brains/a/through.lua M.high_sector_ok).
function M.high_air_most(state)
	local P = state.percept
	if through.high_tops(state.cfg) > 0 then
		high_tables(state)
		if CT.air > HT.air then
			return CT.air
		end
		return HT.air
	end

	local air = P.fa1
	if P.fa2 > air then
		air = P.fa2
	end
	return air
end

-- Where pace v (m/s) lies between the table's two flights: 0 at the slow
-- one, 1 at the fast one (beyond them it is carried on in a straight line).
local function high_mix(v)
	return (v - through.REF_SLOW) / (through.REF_FAST - through.REF_SLOW)
end

-- The pace that brings the high ball down `dist` metres away, from the
-- table: its landing distance per metre a second of pace is taken to change
-- in a straight line with the pace, so the pace is a root of a quadratic.
-- Never above `most` (ball.max_speed: the sim strikes it no harder, and a
-- long ball over the top can ask for more).
local function high_pace(P, dist, most)
	if not (dist > 0) then
		return 0
	end
	local v1, v2 = through.REF_SLOW, through.REF_FAST
	local slope = (P.fl2 - P.fl1) / (v2 - v1)
	local base = P.fl1 - slope * v1
	local disc = base * base + 4 * slope * dist
	if not (disc > 0) then
		disc = 0
	end
	local den = base + math.sqrt(disc)
	if not (den > 0) then
		return 0
	end
	local v = 2 * dist / den
	if v > most then
		v = most
	end
	return v
end

-- The high ball's time in the air at pace v, from the table (whole ticks).
local function high_air(P, v)
	return floor(P.fa1 + (P.fa2 - P.fa1) * high_mix(v) + 0.5)
end

-- The high ball's path for judge: hsx[k], hsz[k] (k = 0..n) how far along
-- and how high it is k ticks after the strike at pace v, read from the
-- table (the climb, the fall, the bounces and the roll). Returns n.
local function high_path(P, v)
	local t = high_mix(v)
	local s1, z1, s2, z2 = P.fs1, P.fz1, P.fs2, P.fz2
	local n = P.fn
	for k = 0, n do
		hsx[k] = v * (s1[k] + (s2[k] - s1[k]) * t)
		local z = z1[k] + (z2[k] - z1[k]) * t
		if z < 0 then
			z = 0
		end
		hsz[k] = z
	end
	for k = #hsx, n + 1, -1 do
		hsx[k], hsz[k] = nil, nil
	end
	return n
end

local function throughs(state, P)
	local cfg = state.cfg
	local tc = cfg.through
	local c = P.lc
	if tc == nil or c == 0 or state.fixture.restart ~= nil then
		P.wc = 0 -- (no through ball at a restart)
		P.wn, P.wr = 0, 0
		if P.hk == 2 then
			P.hc, P.hk = 0, 0
		end
		return
	end
	local every = whole(cfg.perceive.lines_every_ticks, 1)
	local due = state.tick - P.lt == 1
	if every <= 1 then
		due = P.lt == state.tick
	end
	-- THE LOW BALLS ARE SPREAD OVER THE TICKS (see the header): a round of
	-- them under way for this carrier goes on, whatever tick it is
	local spread = whole(cfg.perceive.through_spread, 0)
	if P.wr ~= c or spread == 0 then
		P.wn, P.wr = 0, 0 -- (a round for somebody else is dropped)
	end
	local going = P.wn > 0
	if not due then
		if P.wc ~= c then
			P.wc = 0 -- not judged for this carrier yet
			if P.hk == 2 then
				P.hc, P.hk = 0, 0
			end
		end
		if not going then
			return
		end
	end
	-- the through table, rebuilt only when what it is made from changes
	local bc = cfg.ball
	if P.tk_speed ~= tc.speed_max or P.tk_decel ~= bc.roll_decel or P.tk_drag ~= bc.roll_drag or P.tk_rest ~= bc.rest_speed or P.tk_dt ~= state.dt then
		P.tk_speed, P.tk_decel, P.tk_drag, P.tk_rest, P.tk_dt = tc.speed_max, bc.roll_decel, bc.roll_drag, bc.rest_speed, state.dt
		P.tsn = through.pace_table(state, P.ts, P.tv)
	end
	local players = state.players
	local cp = players[c]
	local b = state.ball
	-- A PASS RUNS ON PAST HIM (load_sides): their first man to the low ball
	-- is judged by it, not taken from the sim's aim (which judges by the
	-- gather zone, as a person's Triangle is aimed)
	-- (A PASS IS NEVER CUT OUT: the same, by that rule)
	local cut_on = race.cut(state) ~= nil or dribble.no_cut(cfg)
	-- the low balls only at every through_every_lines-th judgement of his
	-- lines, a new carrier's from his second (by then a brain's next look
	-- at him is due): between them they stand as judged
	local low_due
	if not due or going then
		low_due = false -- (a round under way is finished first)
	elseif P.wc == c then
		low_due = state.tick - P.wtk >= whole(cfg.perceive.through_every_lines, 1) * every
	else
		low_due = state.tick - P.lf > 1
	end
	if low_due then
		P.wtk = state.tick
		if spread > 0 then
			P.wr, P.wn = c, 1 -- (a round begins: he is theirs, wc, once it is whole)
			going = true
		else
			P.wc = c
		end
	end
	if P.wc ~= c then
		P.wc = 0 -- (not judged for him yet)
	end
	if due then
		P.hc, P.hk = c, 2
	end
	local step = whole(cfg.perceive.sample_ticks, 1)
	local slack = whole(cfg.perceive.receive_slack_ticks, 0)
	local named = whole(cfg.perceive.named_slack_ticks, 0) -- (the low ball's man: he is told it is his)
	local ts, tsn = P.ts, P.tsn
	local ly, lxn, lxp = limits(state)
	local nm, n = load_sides(state, P, cp, true)
	-- THE LOW BALL: pressed on the next tick, struck on the release the
	-- tick after (lead 1), from where his run has taken the ball by then,
	-- aimed by the sim's own through.aim_for (its line, its pace)
	local ox, oy = b.x + cp.vx * state.dt, b.y + cp.vy * state.dt
	local side = M.side(state, cp.team)
	if low_due then
		P.wox, P.woy = ox, oy
	end
	-- (all eight at once: from the first on the tick they fall due; spread:
	-- from the facing the round has come to, a search or so a tick)
	local first, searched = 9, 0
	if spread > 0 then
		if going then
			first = P.wn
		end
	elseif low_due then
		first = 1
	end
	for d = first, 8 do
		local q = through.low_target(state, cp, DIR_X[d], DIR_Y[d])
		-- the same team-mate as a facing already judged: the same ball (its
		-- line and pace depend only on him), the same facts
		local same = 0
		for e = 1, d - 1 do
			if same == 0 and q ~= nil and P.wt[e] == q.id then
				same = e
			end
		end
		local ux, uy, px, py, sp, base
		local back = false
		if q ~= nil and same == 0 and side * (q.x - ox) + tc.lead_max > 0 and spread > 0 then
			-- this one is a search: no more of them this tick than the spread
			-- allows; the round goes on from here on the next
			if searched >= spread then
				P.wn = d
				break
			end
			searched = searched + 1
		end
		if spread > 0 then
			P.wn = (d < 8) and d + 1 or 0
			if d == 8 then
				P.wc, P.wr = c, 0 -- (the round is whole: a brain may read them)
			end
		end
		P.wk[d], P.wax[d], P.way[d] = state.tick, ox, oy
		if q ~= nil and same == 0 then
			if side * (q.x - ox) + tc.lead_max <= 0 then
				-- every point it could be aimed at is behind the ball: a ball
				-- that only goes back, never judged (no brain plays a through
				-- ball back)
				back = true
				ux, uy, px, py, sp, base = DIR_X[d], DIR_Y[d], ox, oy, tc.speed, -1
			else
				ux, uy, px, py, sp, base = through.aim_for(state, kick, cp, q, ox, oy, 1, named, ts, P.tv, tsn, P)
				if ux == nil then
					q = nil -- every way to him the finish: not played
				end
			end
		end
		if q == nil then
			-- nobody it is for: straight along d, not judged
			P.wt[d] = 0
			P.wpx[d], P.wpy[d] = ox, oy
			P.wux[d], P.wuy[d] = DIR_X[d], DIR_Y[d]
			P.wsp[d], P.wkb[d] = tc.speed, -1
			P.wm[d], P.wmt[d], P.wo[d], P.wot[d], P.ww[d] = 0, NONE, 0, NONE, NONE
			P.wmx[d], P.wmy[d] = ox, oy
		elseif same ~= 0 then
			P.wt[d] = q.id
			P.wk[d], P.wax[d], P.way[d] = P.wk[same], P.wax[same], P.way[same] -- (judged when that one was, from there)
			P.wpx[d], P.wpy[d] = P.wpx[same], P.wpy[same]
			P.wux[d], P.wuy[d] = P.wux[same], P.wuy[same]
			P.wsp[d], P.wkb[d] = P.wsp[same], P.wkb[same]
			P.wm[d], P.wmt[d], P.wo[d], P.wot[d], P.ww[d] = P.wm[same], P.wmt[same], P.wo[same], P.wot[same], P.ww[same]
			P.wmx[d], P.wmy[d] = P.wmx[same], P.wmy[same]
		elseif back then
			P.wt[d] = q.id
			P.wpx[d], P.wpy[d] = px, py
			P.wux[d], P.wuy[d] = ux, uy
			P.wsp[d], P.wkb[d] = sp, base
			P.wm[d], P.wmt[d], P.wo[d], P.wot[d], P.ww[d] = 0, NONE, 0, NONE, NONE
			P.wmx[d], P.wmy[d] = ox, oy
		else
			P.wt[d] = q.id
			P.wpx[d], P.wpy[d] = px, py
			P.wux[d], P.wuy[d] = ux, uy
			P.wsp[d], P.wkb[d] = sp, base
			-- when he has it, running for the point (through.aim_for's own
			-- verdict), and their first man to it anywhere on its way
			local got = through.got
			local mk = got.mk
			local bo, bok = got.bo, got.bok
			if mk < NONE and (bo == 0 or cut_on) then
				-- nobody of theirs within safe_most_ticks of him (or A PASS
				-- RUNS ON PAST HIM): the first of them anyway
				nm, n = load_sides(state, P, cp, true)
				local _, _, o, ok = judge(ox, oy, ux, uy, ts, tsn - base, 1, step, 0, nm, n, ly, lxn, lxp, nil, base, -1)
				bo, bok = o, ok
			end
			P.wo[d] = bo
			P.wot[d] = (bok < NONE) and bok + 1 or NONE
			P.ww[d] = (got.kw < NONE) and got.kw + 1 or NONE
			if mk < NONE then
				P.wm[d], P.wmt[d] = q.id, mk + 1
				P.wmx[d], P.wmy[d] = got.mx, got.my
			else
				P.wm[d], P.wmt[d] = 0, NONE
				P.wmx[d], P.wmy[d] = ox, oy
			end
			P.wo[d], P.wot[d] = on_arrival(state, P, cp, P.wmt[d], P.wmx[d], P.wmy[d], P.wo[d], P.wot[d])
		end
	end
	if not due then
		return -- (only a round of the low balls going on: the high balls on their own ticks)
	end
	-- THE HIGH BALL: the hold, struck by itself when it reaches
	-- kick.hold_ticks (lead hold - 1), from where his run has taken the
	-- ball by then (the scan loaded afresh: through.aim_for loads its own)
	nm, n = load_sides(state, P, cp, true)
	local hold = kick.hold_ticks(cfg)
	local hx, hy = b.x + cp.vx * state.dt * hold, b.y + cp.vy * state.dt * hold
	for d = 1, 8 do
		-- the same team-mate as a facing already judged: the same ball (the
		-- point it comes down at depends only on him), the same facts
		local q = through.high_target(state, cp, DIR_X[d], DIR_Y[d])
		local same = 0
		for e = 1, d - 1 do
			if same == 0 and q ~= nil and P.ht[e] == q.id then
				same = e
			end
		end
		local ux, uy, px, py
		-- THE CROSS (through.high_kind): its own tables, to where it meets him
		local cross = q ~= nil and through.high_kind(state, cp, q) == through.CROSS
		if q == nil then
			ux, uy, q, px, py = through.high_point(state, cp, DIR_X[d], DIR_Y[d], 0) -- (straight along d, or into the box for nobody: not judged)
		elseif same ~= 0 then
			px, py = P.hpx[same], P.hpy[same]
		else
			-- where he will be when it comes down: the point for the table's
			-- time in the air (the table of the length to where he is now:
			-- its top goes with its length), then once more for the time at
			-- the pace, and on the table, that point needs
			local nx, ny = q.x - b.x, q.y - b.y
			local F = high_for(state, P, math.sqrt(nx * nx + ny * ny), cross)
			local air = F.fa1
			ux, uy, q, px, py = through.high_point(state, cp, DIR_X[d], DIR_Y[d], air)
			local ax, ay = px - b.x, py - b.y
			local al = math.sqrt(ax * ax + ay * ay)
			F = high_for(state, P, al, cross)
			local again = high_air(F, high_pace(F, al, cfg.ball.max_speed))
			if again ~= air then
				ux, uy, q, px, py = through.high_point(state, cp, DIR_X[d], DIR_Y[d], again)
			end
		end
		P.ht[d] = q and q.id or 0
		P.hpx[d], P.hpy[d] = px, py
		P.hox[d], P.hoy[d] = hx, hy
		if q == nil then
			P.hm[d], P.hmt[d], P.ho[d], P.hot[d], P.hw[d] = 0, NONE, 0, NONE, NONE
			P.hmx[d], P.hmy[d] = hx, hy
		elseif same ~= 0 then
			P.hm[d], P.hmt[d], P.ho[d], P.hot[d], P.hw[d] = P.hm[same], P.hmt[same], P.ho[same], P.hot[same], P.hw[same]
			P.hmx[d], P.hmy[d] = P.hmx[same], P.hmy[same]
		else
			-- from where the ball will be to where it comes down
			local ex, ey = px - hx, py - hy
			local dist = math.sqrt(ex * ex + ey * ey)
			local vx, vy = ux, uy
			if dist > 0 then
				vx, vy = ex / dist, ey / dist
			end
			local F = high_for(state, P, dist, cross)
			local hn = high_path(F, high_pace(F, dist, cfg.ball.max_speed))

			-- THE LOFTED THROUGH BALL FLIES ON (plan 84, dribble.lua): above
			-- the height a ball is gathered at only its man takes it on his
			-- body; anybody else, either side, only lower (the cross: as ever)
			local low = state.cfg.dribble.gather_height
			if not cross then
				for j = 1, n do
					if sid[j] ~= q.id and sh[j] > low and state.players[sid[j]].role == "outfield" then
						HS[j] = sh[j]
						sh[j] = low
					end
				end
			end
			local bm, bmk, bo, bok, kw = judge(hx, hy, vx, vy, hsx, hn, hold - 1, step, slack, nm, n, ly, lxn, lxp, hsz)
			for j = 1, n do
				if HS[j] ~= nil then
					sh[j], HS[j] = HS[j], nil
				end
			end
			P.hm[d], P.ho[d] = bm, bo
			P.hmt[d] = (bmk < NONE) and bmk + hold - 1 or NONE
			P.hot[d] = (bok < NONE) and bok + hold - 1 or NONE
			P.hw[d] = (kw < NONE) and kw + hold - 1 or NONE
			if bm ~= 0 then
				local kk = bmk
				if kk > hn then
					kk = hn
				end
				kk = floor(kk)
				P.hmx[d], P.hmy[d] = hx + vx * hsx[kk], hy + vy * hsx[kk]
			else
				P.hmx[d], P.hmy[d] = hx, hy
			end
			P.ho[d], P.hot[d] = on_arrival(state, P, cp, P.hmt[d], P.hmx[d], P.hmy[d], P.ho[d], P.hot[d])
		end
	end
end

--- Forget the carrier's lines, through balls, high balls and shots, so the
-- next M.run judges them afresh whatever their timing says (the match has
-- changed under them between steps: a side taken out of the match or
-- brought back, fixture.lua HIDE OPPOSITION).
function M.forget(state)
	local P = state.percept
	P.lc, P.sc, P.wc, P.hc, P.hk = 0, 0, 0, 0, 0
	P.wn, P.wr = 0, 0 -- (and no round of his low balls is under way)
end

--- World's last step in the team mode (and the end of the mode's setup):
-- the facts of this tick into state.percept.
function M.run(state)
	local P = state.percept
	local b = state.ball
	local players = state.players
	local cfg = state.cfg
	P.tick = state.tick

	-- the ball: who has it
	local was = P.owner
	P.owner, P.owner_team, P.held_team = 0, 0, 0
	if b.owner ~= 0 and players[b.owner] ~= nil then
		P.owner = b.owner
		P.owner_team = players[b.owner].team
	end
	if b.held_by ~= 0 and players[b.held_by] ~= nil then
		P.held_team = players[b.held_by].team
	end
	if b.last_touch ~= 0 and players[b.last_touch] ~= nil then
		P.last_team = players[b.last_touch].team
	end
	P.loose = (P.owner == 0 and P.held_team == 0 and b.in_goal == 0) and 1 or 0
	if state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0 then
		P.loose = 0 -- out of play, its restart waiting: nobody's to go for (fixture.lua THE BALL RUNS ON)
	end
	P.poss = P.last_team
	if P.owner_team ~= 0 then
		P.poss = P.owner_team
	elseif P.held_team ~= 0 then
		P.poss = P.held_team
	end

	-- this tick's events a brain needs (they are cleared before it decides)
	P.kick_by, P.reset = 0, 0
	local other = 0 -- the last kick or deflection this tick by anybody but the owner
	local ev = state.events
	for i = 1, #ev do
		local e = ev[i]
		if e.type == "kick" then
			P.kick_by = e.player
		elseif e.type == "reset" then
			P.reset = 1
		end
		if (e.type == "kick" or (e.type == "touch" and e.kind == "deflect")) and e.player ~= P.owner then
			other = e.player
		end
	end

	-- THE GIVER (see the header)
	if P.owner == 0 then
		P.gv = 0
		P.gl = b.last_touch
		if players[P.gl] == nil then
			P.gl = 0
		end
	elseif P.reset == 1 then
		P.gv = 0 -- the kick-off: the ball is put at the taker's feet, from nobody
	elseif P.owner ~= was then
		local g = 0
		if was == 0 then
			g = (other ~= 0) and other or P.gl
		end
		local gp = players[g]
		if g == P.owner or gp == nil or gp.team ~= P.owner_team then
			g = 0
		end
		P.gv = g
	end

	-- the bodies (race.bodies: the through ball's aim reads them the same way)
	race.bodies(state, P)
	for t = 1, 2 do
		local s = M.side(state, t)
		local squad = hide.squad(state, t)
		local deep = huge
		if #squad == 0 then
			deep = -state.geom.half_length -- a side out of the match (hide.lua): its own goal line
		end
		for i = 1, #squad do
			local a = s * players[squad[i]].x
			if a < deep then
				deep = a
			end
		end
		P.back[t] = s * deep
	end
	-- the offside line of each side as it attacks (see the header)
	local keepers = state.fixture.keepers
	for t = 1, 2 do
		local s = M.side(state, t)
		local o = 3 - t
		local squad = hide.squad(state, o)
		local a1, a2 = -huge, -huge -- the last and the second-last of theirs, attack-relative
		for j = 1, #squad + 1 do
			local q = players[(j <= #squad) and squad[j] or keepers[o]]
			if q ~= nil then
				local a = s * q.x
				if a > a1 then
					a1, a2 = a, a1
				elseif a > a2 then
					a2 = a
				end
			end
		end
		local line = a2
		if line == -huge then
			line = state.geom.half_length
		end
		P.offm[t] = s * ((line < 0) and 0 or line)
		local ba = s * b.x
		if ba > line then
			line = ba
		end
		if line < 0 then
			line = 0
		end
		P.off[t] = s * line
	end

	pass_table(state, P)
	sought_table(state, P)
	track(state, P)
	meets(state, P)
	lines(state, P)
	if cfg.through ~= nil then
		high_table(state, P)
		high_tables(state) -- (made here, at the end of the mode's setup, not at the first high ball judged in play)
	end
	throughs(state, P)
	shots_due(state, P)
end

local function is_num(v)
	return type(v) == "number" and v == v and v ~= huge and v ~= -huge
end

local NUMBERS = { "version", "tick", "owner", "owner_team", "held_team", "loose", "last_team", "poss", "kick_by", "reset", "gv", "gl", "t0", "tn", "tw", "pn", "lc", "lt", "lf", "lbx", "lby", "tsn", "wc", "wtk", "sc", "lq", "qn", "hn", "hc", "hk", "wox", "woy", "wn", "wr", "fn", "fl1", "fa1", "fl2", "fa2", "mn" }
local ARRAYS = { "v", "wait", "cool", "meet", "mx", "my", "first", "first_t", "second", "second_t", "back", "off", "offm", "tx", "ty", "tz", "tvx", "tvy", "ps", "lm", "lmt", "lmx", "lmy", "lo", "lot", "lw", "lox", "loy", "sb", "ss", "sw", "sk", "ts", "tv", "wt", "wpx", "wpy", "wux", "wuy", "wsp", "wkb", "wm", "wmt", "wmx", "wmy", "wo", "wot", "ww",
	"qkey", "qs", "qz", "hs", "hz", "fkey", "fs1", "fz1", "fs2", "fz2", "hm", "hmt", "hmx", "hmy", "ho", "hot", "hw", "hox", "hoy", "ht", "hpx", "hpy", "wk", "wax", "way",
	"lto", "lux", "luy", "lsp", "lkb", "mkey", "ms", "mv" }

--- True when state.percept of snapshot `s` is whole and of this layout.
function M.check(s)
	local P = s.percept
	if type(P) ~= "table" or P.version ~= M.FORMAT then
		return false
	end
	for i = 1, #NUMBERS do
		if not is_num(P[NUMBERS[i]]) then
			return false
		end
	end
	for i = 1, #ARRAYS do
		if type(P[ARRAYS[i]]) ~= "table" then
			return false
		end
	end
	local n = #s.players
	if #P.v ~= n or #P.meet ~= n or #P.lm ~= 8 or #P.ss ~= 8 or #P.wm ~= 8 or #P.hm ~= 8 or P.tn > #P.tx or P.pn > #P.ps or P.tsn > #P.ts or P.tsn > #P.tv or #P.wkb ~= 8 or #P.wk ~= 8 or #P.wax ~= 8 or #P.way ~= 8 or P.wn < 0 or P.wn > 8 or P.qn > #P.qs or P.hn > #P.hs or P.fn > #P.fs1 or P.fn > #P.fz1 or P.fn > #P.fs2 or P.fn > #P.fz2
		or #P.lto ~= 8 or #P.lkb ~= 8 or P.mn > #P.ms or P.mn > #P.mv then
		return false
	end
	return true
end

return M
