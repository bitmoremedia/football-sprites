-- match/sim/through.lua
-- The team match's through ball: Triangle pressed by the man on the ball
-- (the owner, 23 Nov 2026: "when tapped it does a low through ball (played
-- in front of a team mate for them to run on to, for the closest team mate
-- in the direction the player is facing, within a range)").
--
-- kick.step hands every outfield player to M.step, but only when the config
-- has a `through` section, which only the team match has
-- (match/config/fixture_defaults.lua). The sandbox never comes here and
-- steps exactly as it always has (there Triangle with the ball does
-- nothing, as before).
--
--   * WHEN. Triangle has the kick button's two presses (the owner, 23 Nov
--     2026: "if they hold the through ball it does a high through ball,
--     over the top and in to space for the player to let get beyond them and
--     latch on to"): let go before kick.hold_ticks and the LOW ball is struck
--     on the release, as the kick's tap is; still down when the hold reaches
--     kick.hold_ticks and the HIGH ball goes on that tick by itself (the rest
--     of that press does nothing). Either only by the man who owns the ball
--     then, with his foot free (no kick swing open) and the ball where his
--     foot can strike it (kick.can_reach); one press, one ball. The hold is
--     counted on the player (p.tri_hold: ticks Triangle has been down in
--     this press; p.tri_spent: 1 once this press has struck), team-match
--     state only: the pad and input.lua are the sandbox's and do not change.
--   * WHO IT IS FOR (M.aim, M.low_target; plan 78, the owner, 30 Nov
--     2026: "if a player points in a direction (much like a short pass) it
--     should pick that player out by passing it in front of them, a nicely
--     weighted pass so they can perfectly run on to it"). Exactly the man a
--     tap pass struck the same way would find (match/sim/funnel.lua), with
--     the through ball's own keys: of his outfield team-mates within
--     through.range of the ball whose unit way from it, dotted with the way
--     he faces, is at least 1 - through.arc (0.15: about 32 degrees either
--     side), the lowest dist * (1 + off), off = (1 - dot) / arc; nobody in
--     that funnel: THE WIDE LOOK, of those within range whose dot is at
--     least 1 - through.arc_wide, the one nearest his facing by angle. Ties:
--     the nearer, then the lowest id. Any way: the man need not be ahead of
--     him. through.arc 0 turns the help off.
--   * WHERE AND HOW HARD (M.aim_for; the owner, 25 Nov 2026: "it needs to be
--     played in to the space in front of the player so he can run on to it,
--     preferably towards goal or in to a space between opposition players
--     (never straight to an opposition player) ... it needs to be a pass
--     that 'breaks the lines'"; 30 Nov 2026, above; and plan 88, 2 Dec
--     2026: "Effectively it is an attacking pass so should prioritise
--     moving the target player up the field ... it needs to do what someone
--     with a football brain would do"). Into the grass AHEAD of that
--     team-mate, toward the goal he attacks, UP THE PITCH FIRST:
--       - CANDIDATES. From where he is, four ways: straight up the pitch,
--         the two forward diagonals and the way to the middle of the goal
--         he attacks; along each, points through.lead_min,
--         lead_min + lead_step, .. through.lead_max metres beyond him, cut
--         off through.edge inside the lines (a way cut short stops there).
--         Never a way that would make the tap the finish (kick.style).
--       - UP THE PITCH FIRST (plan 88). Straight up the pitch from him is a
--         rank of its own, whichever way he is running when it is struck
--         (the pass turns him up the pitch): a ball straight up that passes
--         everything below in his stride is played before any other way.
--         Only when none is on are the two forward diagonals and the way to
--         the middle of the goal looked at, and only when none of those is
--         on, the cut-backs. With less than through.cut_room metres ahead
--         of him up the pitch (by their goal line) straight up is one of the
--         forward ways and the cut-backs are looked at with them, by worth,
--         from the start (as before plan 88).
--       - A BALL FROM STRAIGHT BEHIND HIM GOES PAST HIM (plan 88,
--         through.past; the owner's drawing: "the ball passing just inside
--         him"). A forward way's point whose line from the ball would pass
--         nearer him than through.past on its way there is moved across the
--         way until the line passes that far from him, on the side it passes
--         already (exactly through him: the side nearer the middle of the
--         pitch), kept through.edge inside the lines: the ball goes by him
--         for him to run onto, not into his heels. Never moved more than
--         about 22 degrees off the way (PAST_MOST): a point that would need
--         more (a short one, the passer close behind him) is not tried; a
--         longer one along that way is.
--       - THE CUT-BACKS (the owner, 30 Nov 2026: "if the player has no
--         space in front of them (eg if they are close to the far end touch
--         line where the goal is) then its fine to cut it back slightly
--         behind them for them to peel back on to"). Square across the
--         pitch both ways and the two back diagonals, through.cut_min to
--         through.cut_max beyond him (every lead_step, cut off as the
--         others). A square one costs through.w_back in its worth, a back
--         diagonal w_back x (1 + sqrt 0.5).
--       - PACE. A rolling ball does not stop at the point: it is a line and
--         a pace. For each point the pace (through.speed_min to
--         through.speed_max) at which the ball gets there through.lead_ticks
--         before he does, running at his own pace from where he is and
--         turning at once (an 8-way run): the softest such pace, but never
--         so soft that it gets to the point slower than through.arrive_min
--         (it is then struck firmer, and gets there a little earlier). The
--         pace is read from THE PACE TABLE (race.lua, from speed_max:
--         M.pace_table) at a whole tick, so the ball is exactly the table's
--         ball from there.
--       - HE IS THERE A MOMENT BEFORE IT (plan 88, through.late_ticks). A
--         man already running flat out up the pitch ahead of the ball gets
--         to a point a few metres ahead of him before any ball can, so no
--         pace gets it there first. Such a point is struck as hard as it
--         goes and is in time when he has it (THE RUN ONTO IT) no more than
--         late_ticks after he gets there: it comes to him as he arrives,
--         from behind and beside him, and he runs on with it. None in time
--         even so: the point is not played (only judged, for the last
--         resorts below).
--       - IN HIS STRIDE. He runs for the point and has it where it first
--         comes within his reach (THE RUN ONTO IT, below): no more than
--         through.chase_max ticks after he gets to the point (waiting for it
--         or chasing it). A ball he would chase is not a weighted ball.
--         (Until plan 88 it also had to be going no more than
--         through.take_over m/s faster than he runs when he has it: no ball
--         straight ahead of a man sprinting away could pass that.)
--       - HIS, NOBODY ELSE'S. Not a ball the passer would have again,
--         running on straight after it at his own pace once he may touch a
--         ball again (kick.cooldown_ticks: a ball softer than he runs is
--         his own again), nor one that comes within the reach of another of
--         ours, each running on as he is now, before the man has it.
--       - NEVER TO AN OPPONENT. For that line and pace: where he has it
--         must be at least through.safe_ticks before any opponent (outfield
--         or their keeper) can get to the ball anywhere on its way (THE
--         RACE, race.judge: the same rules perception judges every pass by).
--       - WHICH. Of the points of a rank that pass, the best by w_run (when
--         its way is the way he is running now) + w_lines * (their outfield
--         men taken out: between the ball and their goal line as it is
--         struck, and further from their goal line than where he has it) -
--         w_lead * (metres the point is ahead of him) - w_goal * (metres
--         from where he has it to the middle of their goal) - w_chase *
--         (ticks he has it after he gets to the point) - the cut-back's cost
--         + w_safe * (ticks he is there before the first opponent, counted
--         up to safe_most_ticks). So straight up: the nearest ball he runs
--         onto, longer only when it takes a man out; among the other ways
--         his own run counts. Fixed order (the ways as above, nearest point
--         first), the first wins a tie. (The search judges the best worth
--         first and stops when no point left could beat the best found: the
--         same choice, at less cost.)
--       - NOT IN HIS STRIDE: of the points that pass everything but the
--         stride, the best by the same worth (the chase counts against it),
--         in the same order of ranks.
--       - NONE PASSES (got.ok false): THE SUREST BALL, UP THE PITCH: to where
--         he will be running straight up the pitch from the strike (he turns
--         at once, after any wait; cut off through.edge inside their goal
--         line), struck so that it gets there as a tap pass would
--         (pass.run_on), when no opponent wins it; otherwise the least bad,
--         up the pitch first: of the points straight up the ball gets to in
--         time and that ball, the one with the biggest margin over their
--         first man (that ball on a tie) while he is there first; else the
--         same over every way. Never a ball their keeper has before him (his
--         margin over their keeper 0 or less). Only when every way to where
--         he will be is the finish (or their keeper first to all): of the
--         rest, struck as hard as it goes, their keeper first to none;
--         none at all: the surest ball.
--     The ball leaves his foot toward the point: this is the one kick that
--     does not leave exactly along one of his 8 facings.
--   * HE CANNOT BE CAUGHT (the owner, 11 Dec 2026, of a replay note: "Why
--     didn't this throughball make it to my player?"). In that replay the
--     man was 37 m up the pitch and sprinting away: a rolling ball, however
--     hard, closes on him only while it is faster than he is, and never got
--     within 13 m. No point ahead of him was in time, so the ball was THE
--     SUREST BALL: to where he "will be" when it gets there, which for a
--     ball that never gets there was a point 87 m off, past anything it
--     rolls to; it stopped 24 m short and he stood waiting at the point.
--     When the surest ball's point is further than the hardest ball gets to
--     (arriving as a tap pass does), it is the furthest point of his run up
--     the pitch that ball still gets to instead: he is run there (the
--     event's px, py), pulls up, and it comes to him. When none of his run
--     ahead of him is in reach, not even where he stands, the surest ball's
--     point is kept (it was his feet: never a ball ahead of him, 12 Dec 2026).
--   * HIS AIM: AHEAD OF HIM (funnel.lua's HIS AIM, a person's man only; the
--     owner, 11 Dec 2026, of a replay note: "Why did this not pass to the
--     player in the blue circle? The throughball at the end of the move";
--     and of passing that day: "prioritise the player in that direction,
--     even if no pass is 'on' attempt it anyway"). In that replay their man
--     stood in the lane, every ball ahead of the ringed man was judged cut
--     out, and the ball was a back-diagonal cut-back struck as hard as it
--     goes, 4 m behind a man sprinting away up the pitch: it went nowhere
--     near him. For the man a person has, the ball for a man with
--     through.cut_room or more ahead of him is never a cut-back: it is the
--     best ball ahead of him that passes, as ever, and when none passes THE
--     LAST RESORTS over the ways ahead of him alone (the surest ball up the
--     pitch, else the least bad of them: attempted anyway). With less room
--     than that ahead of him the cut-backs are his as anybody's (the owner,
--     30 Nov 2026, above). pass.aim 0, a computer's man: as it was.
--   * HIS AIM: THE BALL ALONG HIS LINE (through.line_look; a person's man
--     only; the owner, 12 Dec 2026, of a replay note: "Throughball player
--     selection should be based on the direction of pass straight ahead
--     rather than standard player in funnel logic ... We should try and play
--     the ball along the line they are facing if we can. In this case the
--     throughball should have been played to the player on the right of
--     funnel not the guy on the left"). In that replay the man on the left
--     stood 25 degrees off the way he faced, inside his funnel, and the ball
--     into that man's run left 37 degrees off it; the man on the right
--     stood 34 degrees off, outside the funnel, and a ball into HIS run
--     would have left about 15 off. A through ball is not played to where
--     its man stands, so where he stands is not what the stick is pointing
--     at. For the man a person has: every team-mate within pass.aim_range
--     of the ball who stands within through.line_look degrees of the way he
--     faces is given his own ball (M.aim_for, as above), and the ball is
--     the one that leaves nearest the way he faces, of those that leave
--     inside his funnel (funnel.aim_half: as wide as his passing says).
--     Scored as HIS AIM scores a tap: the degrees its way is off his, plus
--     pass.aim_far for every metre its man is from the ball, plus
--     through.line_off when no ball to that man passes (it is a last
--     resort: attempted anyway, but a ball that is on is worth that much
--     of the line). None leaves inside his funnel: the man his tap would
--     find, as it was. line_look 0 or absent, a computer's man, a throw-in:
--     as it was.
--   * THE RUN ONTO IT. He runs for the point it is aimed at and has it where
--     it first comes within his reach (race.run_meet): going past him in
--     his stride as he gets there, or after it from there. The event
--     carries the point (px, py), the pass on its way keeps it
--     (fixture.lua: pass_aim, pass_x, pass_y) and his brain runs him there
--     (brain a: go.lua), so the ball he is given is the ball he goes for.
--   * Nobody found (nobody in the funnel or the wide look, or arc 0):
--     straight along the way he faces, at through.speed.
--   * THE STRIKE is kick.strike's own tap, with his facing turned for that
--     one call to the way the ball must go (the kick's error, the release
--     of the ball, aftertouch, his cooldowns and the "kick" event are all
--     kick.lua's), then the ball's pace (loft kept) set to the pace M.aim
--     found. It is a pass: it does not stop him. The event gets `through =
--     true`, `speed`, `to` (the team-mate it is for, 0 = nobody) and, for a
--     man, `px`, `py`. His real facing is put back at once, so aftertouch
--     reads the stick against it, as for any tap.
--   * Within kick.finish_range of the goal he attacks, a tap toward its goal
--     line is the finish (kick.style); a through ball that would be struck
--     that way is not played there (the press does nothing).
--   * THE HIGH BALL (M.aim_high, M.high_flight). The closest team-mate in
--     the arc (M.target; not the low ball's funnel), looked for as far as
--     through.high_range (through.range
--     when the config has none): a lofted ball reaches further. It is lofted over everybody's head to come down beyond
--     him along his run (toward the goal he attacks if he stands): where he
--     will be when it lands, worked out from his own pace, plus
--     through.high_lead_ticks of his running, so he lets it drop and runs on
--     to it. Kept through.edge inside the lines (his run is cut off there).
--     It flies the ball model's own flight plan (ball.fly_*, as kick.lua's
--     shot): it climbs to through.high_top in through.high_up_ticks
--     (through.high_jump shapes the climb), and then the plan ends and it
--     falls as any ball does (ball.gravity). Its pace along the grass, and
--     with it how long it is in the air and where it comes down, are found
--     by flying the real ball (ball.step on a copy, a few tries) so that it
--     first comes down exactly that far away; the point he is led to is
--     worked out again from that time until the two agree. Nobody in the
--     arc: straight along his facing, as far as through.range. The strike
--     is kick.strike's tap with his facing turned, as for the low ball,
--     then the ball given that pace and plan; the "kick" event gets through
--     = true, lofted = true, speed and to. It is a pass: he does not stop.
--     Never nearer than through.high_min (plan 79, THE SHORTEST LOFTED
--     BALL at M.high_target, M.high_point). In the final third it is THE
--     CROSS (plan 79, M.high_target): to a man in their box, flatter and
--     quicker, met at head height ahead of his run; the event then has
--     cross = true and, for a man, px, py (the point he runs for).
--     THE DELIVERY (plan 87; the owner, 2 Dec 2026: "for the crosses can we
--     mix up if they go to the player or just in front of the player so
--     that we get a mix of headers, volleys and overhead kicks naturally (if
--     the player times it well)"; asked what should decide it, he chose
--     chance): every cross to a man, a person's or the computer's, is one of
--     three, ROLLED ONCE AS IT IS STRUCK (M.delivery: one rng.float from the
--     match's PRNG, in M.step's high ball only, after the finish check;
--     never in a preview, the press strike's growing, perception or a
--     brain, and no draw at all when both shares are 0). ON HIM (as
--     before): down through cross_meet where he will be. IN FRONT
--     (through.cross_front_share): down through cross_meet
--     through.cross_front_by metres goal side of where he will be, along
--     the one of his 8 ways nearest his way to the middle of their goal
--     (held inside head.front .. head.dive_reach, the launch's strip), so a
--     push that way puts his line through it: a diving header. He is still
--     run to HIS point (the event's px, py), never onto the ball's; the
--     ball's point is never nearer their goal line than cross_off_line (he
--     is met further out instead). LOW (through.cross_low_share): to where
--     he will be, coming down through through.cross_low_meet (below the
--     waist): a volley. The same arc as ever (its top from its length, so
--     it clears the men near the crosser as the others do), only aimed to
--     a lower height, so a little longer in the air and slower, never
--     quicker than cross_fastest. The roll decides only where the ball is
--     put: whether a header or volley connects is head.lua's, as ever. The
--     event carries deliver (M.ON_HIM, M.IN_FRONT, M.LOW). The ball into
--     the box for nobody is not rolled.
--   * THE PRESS STRIKE (kick.press_strike = 1, a man a person drives only;
--     the owner, 25 Nov 2026: "needs to be a bit snappier still in the
--     pass"; match/sim/kick.lua). Triangle pressed with the ball strikes
--     the LOW ball on the press tick (the man the high ball would be for
--     judged then too: M.target within M.high_range, from his facing and
--     the ball's place). Still down at kick.hold_ticks and the ball still
--     his kick (kick.still_his): that same ball GROWS into the HIGH ball
--     from where it is, for that man (nobody: straight along his facing at
--     the strike, as far as through.range), led and paced from where the
--     ball and he are now (M.aim_high with the man fixed); a "kick" event
--     with through, lofted and grown = true, its aftertouch from then. Let
--     go before: it stays the low ball. One press, one ball: a hand-over
--     (kick.press_handover) or anybody else's touch ends the press. A
--     press that could not strike on its tick (no ball, a swing open, the
--     way would be the finish) is today's for the rest of it. Its state is
--     the controller's (ctl.tps, tps_q, tps_dir, tps_fx, tps_fy:
--     control.lua), so a CPU v CPU match carries none, and the brains'
--     pads are today's.
--   * THE HIGH BALL IS STRUCK FROM HIS FEET (through.from_feet = 1; plan
--     59, the owner, 27 Nov 2026, of a rig flag: "this was a long press high
--     throughball. seems to have the weird issue of starting as a low pass
--     in a different direction before morphing in to the high throughball.
--     not good!!"). The press strike's low ball is aimed into the grass
--     ahead of the man, the high ball at where he will be when it comes
--     down, so a held Triangle sent a low ball one way and ten ticks later
--     turned it, metres from his foot, into a high ball going another. With
--     the key Triangle is the release rule again for a person too (M.step's
--     own code, as the brains' pads and as before the press strike): let go
--     before kick.hold_ticks and the low ball is struck as he lets go; still
--     down at kick.hold_ticks and the high ball is struck from his feet.
--     One press, one ball, and never one grown out of the other. 0 or
--     absent: THE PRESS STRIKE above.

local ball = require("match.sim.ball")
local player = require("match.sim.player")
local events = require("match.sim.events")
local race = require("match.sim.race")
local hide = require("match.sim.hide")
local funnel = require("match.sim.funnel")
local trig = require("match.sim.trig")
local rng = require("match.sim.rng")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local TRIES = 6 -- tries at the high ball's pace (M.high_flight)
local CLOSE = 0.01 -- m: near enough to where the high ball is meant to come down (M.high_flight)
local ROUNDS = 3 -- times the high ball's point is worked out again from its real time in the air (M.aim_high)

-- Scratch, rewritten before every read (M.step): the through ball's pace
-- table and the bodies the low ball is judged against; a ball and a state
-- to fly the high ball on.
local ps, pv = { [0] = 0 }, { [0] = 0 }
local body = { v = {}, wait = {}, cool = {} }
local fly = { tick = 0, dt = 0, events = {}, ball = ball.new() }
-- A stand-in for the striker with his facing turned (kick.style reads team,
-- x, y and fx only).
local proxy = { team = 0, x = 0, y = 0, fx = 0, fy = 0 }

--- The longest roll looked at, in ticks (4 s); also the longest a high
-- ball is flown on the copy waiting for it to come down.
M.MOST = 240

--- The longest the low ball's pace table runs, in ticks (a ball from
-- through.speed_max has stopped well before).
M.ROLL_MOST = 400

--- The low ball's pace table (race.pace_table from through.speed_max):
-- s[k] how far it has rolled and v[k] its pace k ticks after the strike.
-- Returns n. (Perception keeps one made the same way: perceive.lua.)
function M.pace_table(state, s, v)
	return race.pace_table(state, state.cfg.through.speed_max, M.ROLL_MOST, s, v)
end

--- The furthest team-mate the high ball looks for: through.high_range, or
-- through.range when the config has no high_range.
function M.high_range(cfg)
	local tc = cfg.through
	return tc.high_range or tc.range
end

--- THE LOW BALL'S MAN (plan 78; see WHO IT IS FOR in the header): the
-- team-mate a low through ball by player p facing the unit way (fx, fy) is
-- for, or nil. Exactly the man a tap pass struck the same way would find
-- (match/sim/funnel.lua: the funnel, then the wide look), from the ball, with
-- the through ball's own keys: through.arc, through.arc_wide (nil: no wide
-- look) and through.range.
-- `throw`: a throw-in's (restart.lua), whose funnel is as it was whoever
-- throws it (funnel.lua EVERY MAN'S FUNNEL: open play only).
function M.low_target(state, p, fx, fy, throw)
	local tc = state.cfg.through
	local b = state.ball
	if funnel.aimed(state, p) then
		-- HIS AIM (funnel.lua): a person's man, exactly the man his tap would
		-- find (never the keeper)
		return (funnel.aim_pick(state, p, fx, fy, b.x, b.y, 0, false))
	end
	local arc = tc.arc
	if not throw then
		arc = funnel.arc_of(state, p, arc) -- (pass.aim 2: as wide as his passing says)
	end
	return funnel.pick(state, p, fx, fy, b.x, b.y, 0, arc, tc.arc_wide, tc.range)
end

--- The team-mate the HIGH through ball's look finds for player p facing
-- (fx, fy) (M.high_target): the closest in the arc within `range` (nil:
-- through.range; the high ball passes M.high_range), or nil.
-- `near` (nil: none): nobody nearer than this counts. `ax`, `up` (nil:
-- none): only a man whose way from the ball is at least the share `up` up
-- the pitch counts, ax = +1 / -1 the end his side attacks (M.high_target).
-- `back` (nil: none; needs ax): only a man no more than this many metres
-- further from the goal his side attacks than the ball counts (THE CROSS's
-- fallback). `box` (nil: any): false = never a man in their penalty area
-- (M.in_box, ax's end).
function M.target(state, p, fx, fy, range, near, ax, up, back, box)
	local tc = state.cfg.through
	local arc = tc.arc
	if not (arc > 0) then
		return nil
	end
	local b = state.ball
	local share = 1 - arc
	range = range or tc.range
	local players = state.players
	local best, who = range * range, nil
	local least = near and near * near or 0
	for i = 1, #players do
		local q = players[i]
		if q.team == p.team and q.id ~= p.id and q.role == "outfield" and (q.floored or 0) <= 0 and q.slide == nil then -- (never a man the keeper has floored: plan 65; nor one in a sliding tackle, plan 77)
			local dx, dy = q.x - b.x, q.y - b.y
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= best and d2 >= least then
				local dot = dx * fx + dy * fy
				if dot >= share * sqrt(d2) and (d2 < best or who == nil) and (ax == nil or up == nil or dx * ax >= up * sqrt(d2))
					and (back == nil or dx * ax >= -back) and (box ~= false or not M.in_box(state, ax, q.x, q.y)) then
					best, who = d2, q
				end
			end
		end
	end
	return who
end

--- THE HIGH BALL IS A LONG BALL FORWARD (team match: through.high_min,
-- through.high_forward; the owner, 26 Nov 2026: "there are some really
-- short in length higher through balls that look silly that should never
-- be possible. The higher through balls should always be a minimum distance
-- and generally in attacking direction unless you're in the final third of
-- the pitch and are centering the ball to a player"). The nearest man a
-- high ball could find is often a few metres away. With the keys: nobody
-- nearer than high_min is looked at, and outside the final third
-- (through.high_zone from the goal line his side attacks) only a man whose
-- way from the ball is at least the share high_forward up the pitch. In
-- the final third any way is allowed (the ball into the middle). Keys
-- absent (the kick-about): none of this.
-- Returns near (m, nil = none) and ax, up (nil = none) for M.target.
function M.high_limits(state, p)
	local tc = state.cfg.through
	local near = tc.high_min
	if not (type(near) == "number" and near > 0) then
		near = nil
	end
	local up = tc.high_forward
	if type(up) ~= "number" or not (up > -1) or state.fixture == nil then
		return near, nil, nil
	end
	local geom = state.geom
	local ax = geom.goals[state.teams[p.team].attacks].side
	if geom.half_length - ax * state.ball.x <= (tc.high_zone or geom.shot_zone) then -- (or: a session saved before plan 71)
		return near, nil, nil -- the final third: any way
	end
	return near, ax, up
end

-- Is THE CROSS on (through.cross 1)?
local function cross_on(tc)
	return type(tc.cross) == "number" and tc.cross >= 1
end

-- through.cross_off_line, never below 0.
local function off_line(tc)
	local o = tc.cross_off_line
	if not (type(o) == "number" and o >= 0) then
		return 0
	end
	return o
end

--- Is the ball in the final third of the side of player p (team match:
-- within through.high_zone of the goal line his side attacks)? Second, that
-- end's side (+1 / -1; nil outside a team match).
function M.final_third(state, p)
	if state.fixture == nil then
		return false, nil
	end
	local geom = state.geom
	local ax = geom.goals[state.teams[p.team].attacks].side
	return geom.half_length - ax * state.ball.x <= (state.cfg.through.high_zone or geom.shot_zone), ax -- (or: a session saved before plan 71)
end

--- Is (x, y) in the penalty area at the end ax (+1 / -1), or no more than
-- through.cross_margin outside it (a man arriving at its edge)?
function M.in_box(state, ax, x, y)
	local geom = state.geom
	local m = state.cfg.through.cross_margin
	if not (type(m) == "number" and m >= 0) then
		m = 0
	end
	local ay = y < 0 and -y or y
	return ax * x >= geom.penalty_area_x - m and ay <= geom.penalty_area_half_width + m
end

-- THE CROSS'S MAN: of the outfield team-mates of p in their box (M.in_box,
-- the end ax) within M.high_range of the ball, whose way from the ball
-- dotted with his facing (fx, fy) is at least 1 - through.cross_arc of its
-- length, the one nearest his facing by angle; ties the nearer, then the
-- first in state.players. `near` (nil: none): nobody nearer than this.
local function cross_target(state, p, fx, fy, ax, near)
	local tc = state.cfg.through
	local arc = tc.cross_arc
	if not (type(arc) == "number" and arc > 0) then
		return nil
	end
	local share = 1 - arc
	local b = state.ball
	local range = M.high_range(state.cfg)
	local most, least = range * range, near and near * near or 0
	local players = state.players
	local who, bc, bd = nil, 0, 0
	for i = 1, #players do
		local q = players[i]
		if q.team == p.team and q.id ~= p.id and q.role == "outfield" and (q.floored or 0) <= 0 and q.slide == nil then -- (as M.target)
			local dx, dy = q.x - b.x, q.y - b.y
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= most and d2 >= least and M.in_box(state, ax, q.x, q.y) then
				local c = (dx * fx + dy * fy) / sqrt(d2)
				if c >= share and (who == nil or c > bc or (c == bc and d2 < bd)) then
					who, bc, bd = q, c, d2
				end
			end
		end
	end
	return who
end

-- THE BALL INTO THE BOX (THE CROSS, nobody in the box): the point along his
-- facing (fx, fy) nearest the penalty spot of the goal his side attacks
-- (but no nearer their goal line than through.cross_off_line, and never
-- nearer the ball than through.high_min), if it is in their box
-- (M.in_box) no nearer their goal line than through.cross_off_line and
-- within M.high_range of the ball. Returns px, py or nil.
local function box_point(state, p, fx, fy)
	local tc = state.cfg.through
	if not cross_on(tc) then
		return nil
	end
	local third, side = M.final_third(state, p)
	if not third then
		return nil
	end
	local geom = state.geom
	local b = state.ball
	local t = (side * geom.penalty_spot_x - b.x) * fx - b.y * fy
	local lim = geom.half_length - off_line(tc)
	if side * fx > 0 and side * (b.x + fx * t) > lim then
		t = (lim - side * b.x) / (side * fx) -- (no nearer their goal line than cross_off_line)
	end
	local near = tc.high_min
	if type(near) == "number" and t < near then
		t = near
	end
	if not (t > 0) or t > M.high_range(state.cfg) then
		return nil
	end
	local px, py = b.x + fx * t, b.y + fy * t
	if not M.in_box(state, side, px, py) or side * px > geom.half_length - off_line(tc) then
		return nil
	end
	return px, py
end

--- THE CROSS (plan 79; the owner, 30 Nov 2026: "when in the final third
-- the high through ball should always try and find a man in the box, and
-- whip it in. sometime it seems to find a player not in the box and way
-- back down the pitch"). With through.cross 1, when the ball is in his
-- side's final third (M.final_third) the high ball looks FIRST for a
-- team-mate in their box (M.in_box: the penalty area and through.cross_margin
-- round it): of those whose way from the ball is within through.cross_arc
-- of his facing (1.0: anywhere in the half in front of him), the one
-- nearest his facing by angle, so the way he points picks the near post,
-- the far post or the spot; one at least through.high_min away before a
-- nearer one. Nobody there: whoever he faces (M.target, no man in the box)
-- but not a man more than through.cross_back further from their goal than
-- the ball; nobody that way either: THE BALL INTO THE BOX for a runner
-- (box_point; for nobody) if his facing points into it; and only when it
-- does not, whoever he faces, back down the pitch too. A man found in the
-- box gets the cross (M.high_kind), every other ball is the ordinary high
-- ball.
-- THE SHORTEST LOFTED BALL (plan 79; the owner, 30 Nov 2026: "there needs
-- to be min distance for a high throughball, and if the player that is
-- being aimed at is too close, and there is no one in that direction ahead
-- of them, then just play the ball the min distance (that we pick) in the
-- direction of the closest player"): a man at least through.high_min away
-- first (THE HIGH BALL IS A LONG BALL FORWARD); nobody that far in the arc:
-- the closest nearer one, and M.high_point plays it high_min toward where
-- he is going.
-- The team-mate the high through ball by player p facing (fx, fy) is for,
-- or nil.
function M.high_target(state, p, fx, fy)
	local tc = state.cfg.through
	local near, ax, up = M.high_limits(state, p)
	local range = M.high_range(state.cfg)
	local box = nil
	if cross_on(tc) then
		local third, side = M.final_third(state, p)
		if third then
			local q = cross_target(state, p, fx, fy, side, near) or (near and cross_target(state, p, fx, fy, side, nil))
			if q ~= nil then
				return q
			end
			local back = tc.cross_back
			if not (type(back) == "number") then
				back = 0
			end
			q = M.target(state, p, fx, fy, range, near, side, nil, back, false) or (near and M.target(state, p, fx, fy, range, nil, side, nil, back, false))
			if q ~= nil or box_point(state, p, fx, fy) ~= nil then
				return q or nil
			end
			box = false -- (a man in the box is only ever crossed to)
			ax = side
		end
	end
	local q = M.target(state, p, fx, fy, range, near, ax, up, nil, box)
	if q == nil and near ~= nil then
		q = M.target(state, p, fx, fy, range, nil, ax, up, nil, box)
	end
	return q
end

--- What the high ball to team-mate q by player p is (q nil: nil): M.CROSS
-- when THE CROSS is on, the ball in his side's final third and q in their
-- box, else M.MAN.
M.MAN, M.CROSS = 1, 2
function M.high_kind(state, p, q)
	if q == nil then
		return nil
	end
	if cross_on(state.cfg.through) then
		local third, side = M.final_third(state, p)
		if third and M.in_box(state, side, q.x, q.y) then
			return M.CROSS
		end
	end
	return M.MAN
end

--- THE DELIVERY (plan 87, see the header): which of the three a cross to a
-- man is. M.ON_HIM, M.IN_FRONT, M.LOW.
M.ON_HIM, M.IN_FRONT, M.LOW = 1, 2, 3

-- A share key of the config: 0 to 1 (anything else: 0).
local function share_of(v)
	if not (type(v) == "number" and v > 0) then
		return 0
	end
	if v > 1 then
		return 1
	end
	return v
end

--- THE ROLL (plan 87; AGENTS.md section 2: asked for by the owner, 2 Dec
-- 2026): the delivery of a cross to a man, drawn once from the match's PRNG
-- as it is struck: IN FRONT with the share through.cross_front_share, LOW
-- with through.cross_low_share, else ON HIM. Both shares 0: ON HIM and no
-- draw at all. Only M.step's strike calls this: never a preview or a brain.
function M.delivery(state)
	local tc = state.cfg.through
	local front, low = share_of(tc.cross_front_share), share_of(tc.cross_low_share)
	if not (front + low > 0) then
		return M.ON_HIM
	end
	local u = rng.float(state.rng) -- (the roll: the one draw)
	if u < front then
		return M.IN_FRONT
	elseif u < front + low then
		return M.LOW
	end
	return M.ON_HIM
end

--- How far from (x, y) along the unit way (rx, ry) before `edge` metres
-- inside a touchline or a goal line (never below 0). (Also the sought
-- pass's, match/sim/seek.lua.)
function M.room(state, x, y, rx, ry, edge)
	if not (edge >= 0) then
		edge = 0
	end
	local lim_x, lim_y = state.geom.half_length - edge, state.geom.half_width - edge
	local room = 1e18
	if rx > 0 then
		room = (lim_x - x) / rx
	elseif rx < 0 then
		room = (-lim_x - x) / rx
	end
	if ry > 0 then
		local w = (lim_y - y) / ry
		if w < room then
			room = w
		end
	elseif ry < 0 then
		local w = (-lim_y - y) / ry
		if w < room then
			room = w
		end
	end
	if room < 0 then
		room = 0
	end
	return room
end

-- How far from (x, y) along the unit way (rx, ry) before through.edge
-- inside a touchline or a goal line (never below 0).
local function room_along(state, x, y, rx, ry)
	return M.room(state, x, y, rx, ry, state.cfg.through.edge)
end

-- Team-mate q's run: the unit way he is running (toward the goal he
-- attacks if he stands), his pace (m a tick) and how far he can run that
-- way before through.edge inside the lines.
local function run_of(state, q)
	local rx, ry = q.vx, q.vy
	local rv = sqrt(rx * rx + ry * ry)
	if rv > 0 then
		rx, ry = rx / rv, ry / rv
	else
		local side = state.teams[q.team]
		local g = side and state.geom.goals[side.attacks]
		rx, ry = (g and g.side or 1), 0
	end
	local pace = player.top_speed(state.cfg, q) * state.dt
	return rx, ry, pace, room_along(state, q.x, q.y, rx, ry)
end

local NONE = race.NONE
local LINE_DEG = 180 / trig.PI -- (a chord of the unit circle, as degrees: funnel.lua's own measure)
local hide_squad = hide.squad
-- The race at the strike: the outfield players have moved this tick and
-- the ball rolls its first tick of the table on it, so at table tick k they
-- have had k - 1 more ticks (race.judge's lead).
local STRIKE_LEAD = -1
M.STRIKE_LEAD = STRIKE_LEAD -- (the view's lines ask M.aim as the strike does: match/view/pass_funnel_model.lua)
local DIAG = sqrt(0.5) -- the forward diagonals' parts

-- Scratch for M.aim_for (rebuilt every call): the forward ways, and per
-- candidate its way, point, pace's table tick, wall tick, when and where he
-- has it, the men it takes out, its worth before the margin, whether the
-- ball gets there in time and its margin (nil: not judged yet); how far
-- ahead of him the point is, the table tick he gets to it, whether its way
-- is his own run, whether he has it in his stride, and what its way costs
-- (a cut-back's w_back).
local way_x, way_y = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local c_ux, c_uy, c_px, c_py, c_base, c_kw = {}, {}, {}, {}, {}, {}
local c_mk, c_mx, c_my, c_lines, c_part, c_timely, c_margin = {}, {}, {}, {}, {}, {}, {}
local c_bo, c_bok = {}, {} -- their first man and his tick, as far as he was looked for
local c_at, c_tq, c_run, c_stride, c_pen, c_rank, c_late = {}, {}, {}, {}, {}, {}, {}
local RUN_DOT = 0.99 -- a way is his own run when his unit run dotted with it is at least this (he runs in 8 ways)
local FEET_ROUNDS = 3 -- times THE SUREST BALL's point is worked out again from the ball's time to the last one
local PAST_ROUNDS = 3 -- times A BALL FROM STRAIGHT BEHIND HIM's point is moved again (each move is a straight-line guess)
local PAST_MOST = 0.4142 -- (tan 22.5 degrees) the most A BALL FROM STRAIGHT BEHIND HIM's point is moved, as a share of how far ahead of him it is: more and it is no longer a ball along that way
-- the ranks of the ways (UP THE PITCH FIRST): straight up, the other
-- forward ways, the cut-backs
local UP, FORWARD, CUT = 1, 2, 3

-- Does the table's ball, read from whole tick `base`, roll `dist` metres
-- by table tick `by` (from base)? (The ball's way is the table's, its
-- in-between ticks a straight line, as race.dist_at reads it.)
local function in_time(s, n, base, dist, by)
	return race.dist_at(s, n, base + by) - s[base] >= dist
end

-- The softest whole-tick start in the pace table (the biggest base in 0 ..
-- most) at which its ball rolls `dist` metres by table tick `by`; -1 if
-- even the hardest (base 0) does not.
local function softest(s, n, most, dist, by)
	if not (by >= 0) or not in_time(s, n, 0, dist, by) then
		return -1
	end
	local lo, hi = 0, most + 1 -- in time at lo, not at hi (or past the end)
	while hi - lo > 1 do
		local mid = floor((lo + hi) / 2)
		if in_time(s, n, mid, dist, by) then
			lo = mid
		else
			hi = mid
		end
	end
	return lo
end

-- The whole-tick start in the pace table (0 .. most) at which its ball
-- gets `dist` metres on going no slower than the pace whose distance in the
-- table is `sa` (dist_at of that pace's tick; the hardest, 0, if none does).
local function arriving(s, n, most, dist, sa)
	local gone = sa - dist -- the furthest the table's ball may have rolled at the strike's pace
	local cap = 0
	if gone > 0 then
		cap = floor(race.index_of_dist(s, n, gone))
	end
	if cap > most then
		cap = most
	end
	return cap
end

--- What M.aim_for chose, beyond what it returns (scratch, rewritten by
-- every call): ok (it passed the race: false for a last resort), lines
-- (their men taken out), margin (ticks he is on it before their first
-- man), mk (the table tick he has it, from base; NONE: never), mx, my
-- (where), kw (the table tick it would reach a wall or an end line; NONE:
-- it stops first), bo, bok (their first man to it and his table tick,
-- looked for only up to through.safe_most_ticks after mk: beyond that bo =
-- 0, bok = NONE).
M.got = { ok = false, lines = 0, margin = 0, mk = 0, mx = 0, my = 0, kw = 0, bo = 0, bok = 0 }
local got = M.got

-- A knob read with a fallback (a session saved before the knob was made).
local function knob(tc, key, def)
	local x = tc[key]
	if type(x) ~= "number" then
		return def
	end
	return x
end

-- THE CALL (M.aim_for): what every call sets before its helpers below run,
-- so they need no closures (the view asks it every frame: nothing is made
-- per call). Never read outside one call. K: its knobs, as read.
local A_state, A_kick, A_tc, A_p, A_q, A_bx, A_by, A_lead, A_s, A_v, A_n
local A_team, A_side, A_gx, A_step, A_nm, A_nn, A_ly, A_lxn, A_lxp
local A_qv, A_qw, A_qr, A_qc, A_pv, A_pr, A_rux, A_ruy, A_rul, A_opp, A_mates
local A_nc, A_cut = 0, false
local K = {
	most = 0, sa = -1, arrive = 0, lead_ticks = 0, lo_lead = 0, hi_lead = 0, by_lead = 1, sure = 0, safe = 0, w_safe = 0,
	chase_max = 0, w_run = 0, w_lead = 0, w_chase = 0, w_lines = 0, w_goal = 0,
	cut_on = false, cut_min = 0, cut_max = 0, w_back = 0, cut_room = 0, pcool = 0, late = 0, past = 0, keeper = 0,
}

-- Read the call's facts and knobs (see THE CALL above).
local function begin(state, kick, p, q, bx, by, lead, slack, s, v, n, B)
	local cfg = state.cfg
	local tc = cfg.through
	local geom = state.geom
	local team = p.team
	local side = geom.goals[state.teams[team].attacks].side
	A_state, A_kick, A_tc, A_p, A_q, A_bx, A_by, A_lead, A_s, A_v, A_n = state, kick, tc, p, q, bx, by, lead, s, v, n
	A_team, A_side, A_gx = team, side, side * geom.half_length -- (the middle of their goal, y 0)
	A_nc, A_cut = 0, false
	-- the race: the bodies, the scan (their men), the table's ticks
	A_nm, A_nn = race.load_sides(state, B, p)
	local step = cfg.perceive.sample_ticks
	if not (step >= 1) then
		step = 1
	end
	A_step = floor(step)
	A_ly, A_lxn, A_lxp = race.limits(state)
	A_qv, A_qw, A_qr, A_qc = B.v[q.id], B.wait[q.id] + slack, race.reach_of(state, q), B.cool[q.id]
	-- the softest the pace may be: the table's last whole tick still at
	-- speed_min or above
	local most = floor(race.index_of_speed(v, n, tc.speed_min))
	if most > n then
		most = n
	end
	if most < 0 then
		most = 0
	end
	K.most = most
	-- how far the table's ball has rolled when it has slowed to
	-- through.arrive_min: a ball must get to its point no slower than that
	-- (-1: any pace)
	local arrive = knob(tc, "arrive_min", 0)
	K.arrive, K.sa = arrive, -1
	if arrive > 0 then
		K.sa = race.dist_at(s, n, race.index_of_speed(v, n, arrive))
	end
	local lead_ticks = tc.lead_ticks
	if not (lead_ticks >= 0) then
		lead_ticks = 0
	end
	K.lead_ticks = lead_ticks
	local lo_lead, hi_lead, by_lead = tc.lead_min, tc.lead_max, tc.lead_step
	if not (lo_lead >= 0) then
		lo_lead = 0
	end
	if not (by_lead > 0) then
		by_lead = hi_lead - lo_lead + 1 -- (one point a way)
	end
	K.lo_lead, K.hi_lead, K.by_lead = lo_lead, hi_lead, by_lead
	local sure = tc.safe_most_ticks
	if not (sure >= 0) then
		sure = 0
	end
	K.sure, K.safe, K.w_safe = sure, tc.safe_ticks, tc.w_safe
	K.chase_max = knob(tc, "chase_max", NONE)
	K.w_run, K.w_lead, K.w_chase = knob(tc, "w_run", 0), knob(tc, "w_lead", 0), knob(tc, "w_chase", 0)
	K.w_lines, K.w_goal = tc.w_lines, tc.w_goal
	-- the cut-backs (none without the keys)
	local cut_min, cut_max = knob(tc, "cut_min", 0), knob(tc, "cut_max", 0)
	K.cut_min, K.cut_max = cut_min, cut_max
	K.cut_on = cut_max > 0 and cut_max >= cut_min
	K.w_back, K.cut_room = knob(tc, "w_back", 0), knob(tc, "cut_room", 0)
	-- HE IS THERE A MOMENT BEFORE IT, A BALL FROM STRAIGHT BEHIND HIM GOES
	-- PAST HIM (0: neither)
	K.late, K.past = knob(tc, "late_ticks", 0), knob(tc, "past", 0)
	-- their keeper (THE LAST RESORT never gives him the ball first)
	local ks = state.fixture and state.fixture.keepers
	K.keeper = ks and ks[3 - team] or 0
	-- THE PASSER RUNS ON: p, from where he strikes it, at his own pace, and
	-- free to gather a ball again kick.cooldown_ticks after the strike
	A_pv, A_pr = B.v[p.id] or 0, race.reach_of(state, p)
	local pcool = floor(knob(cfg.kick, "cooldown_ticks", 0)) - lead
	if pcool < 0 then
		pcool = 0
	end
	K.pcool = pcool
	-- his own run now (a standing man has none)
	local rux, ruy = q.vx, q.vy
	local rul = sqrt(rux * rux + ruy * ruy)
	if rul > 0 then
		rux, ruy = rux / rul, ruy / rul
	end
	A_rux, A_ruy, A_rul = rux, ruy, rul
	-- their outfield men, and ours
	A_opp = hide_squad(state, 3 - team)
	A_mates = hide_squad(state, team)
end

-- he gets to the point (px, py) at this table tick
local function arrival(px, py)
	if A_qv > 0 then
		return race.d8(px - A_q.x, py - A_q.y) / A_qv + A_qw - A_lead
	end
	return NONE
end

-- the unit way from the ball to (px, py) and its length, or nil when it
-- would be the finish (or he is on the ball)
local function line_to(px, py)
	local dx, dy = px - A_bx, py - A_by
	local dist = sqrt(dx * dx + dy * dy)
	if not (dist > 0) then
		return nil
	end
	local ux, uy = dx / dist, dy / dist
	local p = A_p
	proxy.team, proxy.x, proxy.y, proxy.fx, proxy.fy = A_team, p.x, p.y, ux, uy
	if A_kick.style(A_state, proxy, A_kick.PASS) ~= A_kick.PASS then
		return nil
	end
	return ux, uy, dist
end

-- A BALL FROM STRAIGHT BEHIND HIM GOES PAST HIM (through.past; see the
-- header): when the line from the ball to (px, py) would pass within
-- through.past of where he is, on its way there, the point is moved across
-- the way (rx, ry) until the line passes that far from him, on the side it
-- passes already (exactly through him: the side nearer the middle of the
-- pitch), and kept through.edge inside the lines. Returns the point, or
-- nil when it would have to move more than PAST_MOST of `at` (its metres
-- ahead of him) across: that way has no ball past him there.
local function past_point(px, py, rx, ry, at)
	local past = K.past
	local q = A_q
	local bx, by = A_bx, A_by
	local nx, ny = -ry, rx -- across the way
	local moved = false
	local x0, y0 = px, py
	for _ = 1, PAST_ROUNDS do
		local dx, dy = px - bx, py - by
		local len = sqrt(dx * dx + dy * dy)
		if not (len > 0) then
			break
		end
		local ux, uy = dx / len, dy / len
		local tx, ty = q.x - bx, q.y - by
		local along = tx * ux + ty * uy
		if not (along > 0 and along < len) then
			break -- he is not on its way
		end
		local off = ux * ty - uy * tx -- where he is from the line: + to its left (-uy, ux)
		local aoff = off < 0 and -off or off
		if aoff >= past then
			break
		end
		-- which way the line moves, away from him (+1: to its left)
		local sgn = 1
		if off > 0 then
			sgn = -1
		elseif off == 0 then
			local mid = -q.y -- (the left of the line is toward the middle when its y part, ux, points there)
			if ux * mid < 0 then
				sgn = -1
			end
		end
		-- moving the point t along (nx, ny) moves the line where he is by
		-- about along / len * t across it
		local k = along / len * (ux * ny - uy * nx)
		if k == 0 then
			break
		end
		local t = sgn * (past - aoff) / k
		px, py = px + nx * t, py + ny * t
		moved = true
	end
	if moved then
		local mx, my = px - x0, py - y0
		if mx * mx + my * my > PAST_MOST * PAST_MOST * at * at then
			return nil
		end
		local edge = A_tc.edge
		if not (edge >= 0) then
			edge = 0
		end
		local geom = A_state.geom
		local lx, ly = geom.half_length - edge, geom.half_width - edge
		if px > lx then
			px = lx
		elseif px < -lx then
			px = -lx
		end
		if py > ly then
			py = ly
		elseif py < -ly then
			py = -ly
		end
	end
	return px, py
end

-- the candidates along the unit way (rx, ry) from him, lo to hi metres
-- beyond him every lead_step, its way costing `pen` and of rank `rank`:
-- each at the softest pace that has it at the point lead_ticks before him,
-- but never so soft that it gets there slower than arrive_min; a point it
-- cannot beat him to, as hard as it goes, in time only if he has it no
-- more than late_ticks after he gets there (HE IS THERE A MOMENT BEFORE
-- IT: settle decides). A forward way's points go past him (past_point).
local function add_way(rx, ry, lo, hi, pen, rank)
	local q = A_q
	local s, n = A_s, A_n
	local most, sa, lead_ticks, by_lead, late = K.most, K.sa, K.lead_ticks, K.by_lead, K.late
	local past = K.past > 0 and rank ~= CUT
	local room = M.room(A_state, q.x, q.y, rx, ry, A_tc.edge)
	local own = A_rul > 0 and A_rux * rx + A_ruy * ry >= RUN_DOT
	local prev = -1
	local ahead = lo
	while ahead <= hi do
		local at = ahead
		if at > room then
			at = room
		end
		if not (at > prev) or not (at > 0) then
			break -- cut off at the line: the rest of this way is the same point
		end
		prev = at
		local px, py = q.x + rx * at, q.y + ry * at
		local ux, uy, dist
		if past then
			px, py = past_point(px, py, rx, ry, at)
		end
		if px ~= nil then
			ux, uy, dist = line_to(px, py)
		end
		if ux ~= nil then
			local tq = arrival(px, py)
			local soft = most
			if sa >= 0 then
				soft = arriving(s, n, most, dist, sa)
			end
			local base = softest(s, n, soft, dist, tq - lead_ticks)
			local timely = base >= 0
			local late_one = false
			if not timely then
				base = 0 -- as hard as it goes (if it is not in time even so, only for the last resort)
				timely = late > 0
				late_one = timely
			end
			local nc = A_nc + 1
			A_nc = nc
			c_ux[nc], c_uy[nc], c_px[nc], c_py[nc], c_base[nc] = ux, uy, px, py, base
			c_timely[nc], c_margin[nc], c_mk[nc], c_bo[nc], c_bok[nc] = timely, nil, nil, 0, NONE
			c_at[nc], c_tq[nc], c_run[nc], c_pen[nc], c_rank[nc], c_late[nc] = at, tq, own, pen, rank, late_one
		end
		ahead = ahead + by_lead
	end
end

-- Would p, running on straight after the ball of candidate i (the worst
-- case: a person keeps the stick the way he played it), have it back
-- before q has it (table tick mk)? A ball softer than he runs, or not
-- far enough clear of him by the time he may touch a ball again, is his
-- own again.
local function own_again(i, mk)
	local pv = A_pv
	if not (pv > 0) then
		return false
	end
	local s, n, p, lead, pr, step = A_s, A_n, A_p, A_lead, A_pr, A_step
	local base = c_base[i]
	local p0 = s[base]
	local ux, uy = c_ux[i], c_uy[i]
	local d0 = (p.x - A_bx) * ux + (p.y - A_by) * uy -- (where he is along its line)
	local last = mk
	if last > n - base then
		last = n - base
	end
	local k = K.pcool
	while k <= last do
		if s[base + floor(k)] - p0 - (d0 + pv * (k + lead)) <= pr then
			return true
		end
		k = k + step
	end
	return false
end

-- Would another of ours have candidate i's ball before q has it (table
-- tick mk)? Each runs on as he is running now, and has a ball that comes
-- within his reach (a ball in a man's path is his).
local function mate_first(i, mk)
	local s, n = A_s, A_n
	local bx, by, lead = A_bx, A_by, A_lead
	local base = c_base[i]
	local p0 = s[base]
	local ux, uy = c_ux[i], c_uy[i]
	local last = floor(mk)
	if last > n - base then
		last = n - base
	end
	local seg = s[base + last] - p0
	local state = A_state
	local players = state.players
	local dt = state.dt
	local mates = A_mates
	local pid, qid = A_p.id, A_q.id
	for j = 1, #mates do
		local o = players[mates[j]]
		if o.id ~= pid and o.id ~= qid and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then
			local r = race.reach_of(state, o)
			local ovx, ovy = o.vx * dt, o.vy * dt
			-- (too far off its way to get to it in the time: not looked at)
			local rx, ry = o.x - bx, o.y - by
			local al = rx * ux + ry * uy
			if al < 0 then
				al = 0
			elseif al > seg then
				al = seg
			end
			local ex, ey = rx - ux * al, ry - uy * al
			local travel = sqrt(ovx * ovx + ovy * ovy) * (last + lead + 1)
			if ex * ex + ey * ey <= (r + travel) * (r + travel) then
				for k = 0, last do
					local t = k + lead
					if t < 0 then
						t = 0
					end
					local at = s[base + k] - p0
					local dx, dy = bx + ux * at - (o.x + ovx * t), by + uy * at - (o.y + ovy * t)
					if dx * dx + dy * dy <= r * r then
						return true
					end
				end
			end
		end
	end
	return false
end

-- candidate i's wall tick, when and where he has it, whether in his
-- stride, the men it takes out and its worth before the margin (only for
-- those that may be played: the others are never looked at)
local function settle(i)
	local s, n, q = A_s, A_n, A_q
	local bx, by = A_bx, A_by
	local ux, uy, base = c_ux[i], c_uy[i], c_base[i]
	local tn = n - base
	local p0 = s[base]
	local kw = race.wall_tick(bx, by, ux, uy, s, tn, A_ly, A_lxn, A_lxp, base, p0)
	-- when he has it, running for the point
	local mk = race.run_meet(bx, by, ux, uy, s, tn, A_lead, base, kw, q.x, q.y, A_qv, A_qw, A_qr, A_qc, c_px[i], c_py[i], A_step)
	local lines, mx, my = 0, bx, by
	local part = -NONE
	local stride = false
	if mk < NONE then
		local kk = floor(mk)
		if kk > tn then
			kk = tn
		end
		local r = s[base + kk] - p0
		mx, my = bx + ux * r, by + uy * r
		local side = A_side
		local players = A_state.players
		local opp = A_opp
		for j = 1, #opp do
			local a = side * players[opp[j]].x
			if a > side * bx and a < side * mx then
				lines = lines + 1
			end
		end
		local ex, ey = mx - A_gx, my
		-- the ticks he has it after he gets to the point (waiting for it,
		-- or chasing it)
		local chase = mk - c_tq[i]
		if not (chase > 0) then
			chase = 0
		end
		stride = chase <= K.chase_max
		if c_late[i] and chase > K.late then
			c_timely[i] = false -- (HE IS THERE A MOMENT BEFORE IT: he would wait too long)
		end
		part = K.w_lines * lines - K.w_goal * sqrt(ex * ex + ey * ey) - K.w_lead * c_at[i] - K.w_chase * chase - c_pen[i]
		if c_run[i] then
			part = part + K.w_run
		end
	end
	c_kw[i], c_mk[i], c_mx[i], c_my[i], c_lines[i], c_part[i], c_stride[i] = kw, mk, mx, my, lines, part, stride
end

local function settle_from(i0)
	for i = i0, A_nc do
		if c_timely[i] then
			settle(i)
		end
	end
end

-- THE CUT-BACKS: square across the pitch both ways and the two back
-- diagonals, cut_min to cut_max beyond him; square costs w_back, a back
-- diagonal more (w_back x (1 + its share back down the pitch))
local function add_cut(rank)
	A_cut = true
	local i0 = A_nc + 1
	local side, lo, hi, w = A_side, K.cut_min, K.cut_max, K.w_back
	add_way(0, 1, lo, hi, w, rank)
	add_way(0, -1, lo, hi, w, rank)
	add_way(-side * DIAG, DIAG, lo, hi, w * (1 + DIAG), rank)
	add_way(-side * DIAG, -DIAG, lo, hi, w * (1 + DIAG), rank)
	settle_from(i0)
end

-- their first man to it, anywhere on its way: the ticks he has it
-- before him (looked for only as far as the margin can count, `upto`
-- ticks: a margin beyond it comes back as more than upto)
local function margin_of(i, upto)
	local mk = c_mk[i]
	if not (mk < NONE) then
		return -NONE
	end
	local base = c_base[i]
	local _, _, bo, bok = race.judge(A_bx, A_by, c_ux[i], c_uy[i], A_s, A_n - base, A_lead, A_step, 0, A_nm, A_nn, A_ly, A_lxn, A_lxp, nil, base, -1, mk + upto + 1)
	c_bo[i], c_bok[i] = bo, bok
	return bok - mk
end

-- the best that passes of the timely candidates of rank `rank` whose
-- stride test came out `stride`, judged best worth first: the margin can
-- add at most w_safe * sure, so once no candidate left could beat the best
-- found the rest are not judged (ties to the first in the fixed order). 0:
-- none passes.
local function search(stride, rank)
	local w_safe, sure, safe = K.w_safe, K.sure, K.safe
	local best, bscore = 0, 0
	while true do
		local pick, pb = 0, 0
		for i = 1, A_nc do
			if c_timely[i] and c_margin[i] == nil and c_mk[i] < NONE and c_stride[i] == stride and c_rank[i] == rank then
				local bound = c_part[i] + w_safe * sure
				if pick == 0 or bound > pb then
					pick, pb = i, bound
				end
			end
		end
		if pick == 0 or (best ~= 0 and (pb < bscore or (pb == bscore and pick > best))) then
			break
		end
		-- not if he would not have it first of us (the passer running on,
		-- or another of ours on its way); then first only whether it
		-- passes (a short look: a margin below safe_ticks comes back
		-- exact), then, if it does, as far as counts
		local margin
		if own_again(pick, c_mk[pick]) or mate_first(pick, c_mk[pick]) then
			margin = -NONE
		else
			margin = margin_of(pick, safe - 1)
			if margin >= safe and safe - 1 < sure then
				margin = margin_of(pick, sure)
			end
		end
		c_margin[pick] = margin
		if margin >= safe then
			local m = margin
			if m > sure then
				m = sure
			end
			local score = c_part[pick] + w_safe * m
			if best == 0 or score > bscore or (score == bscore and pick < best) then
				best, bscore = pick, score
			end
		end
	end
	return best
end

-- Would their keeper have candidate j's ball before its man (judged: its
-- first man of theirs is their keeper, no later than him)?
local function keeper_first(j)
	local m = c_margin[j]
	return m ~= nil and m <= 0 and K.keeper ~= 0 and c_bo[j] == K.keeper
end

-- Of the judged candidates the ball gets to in time (of rank `rank`; 0:
-- any) and the surest ball f (0: none; it wins a tie), the one with the
-- biggest margin, never one their keeper has first; first in the fixed
-- order on a tie. Returns it and its margin (0: none).
local function least_bad(rank, f)
	local i, lm = 0, 0
	for j = 1, A_nc do
		local m = c_margin[j]
		if j ~= f and c_timely[j] and m ~= nil and (rank == 0 or c_rank[j] == rank) and not keeper_first(j) and (i == 0 or m > lm) then
			i, lm = j, m
		end
	end
	if f ~= 0 and not keeper_first(f) and (i == 0 or c_margin[f] >= lm) then
		i, lm = f, c_margin[f]
	end
	return i, lm
end

-- NONE PASSES: the last resorts (see the header). Returns the candidate
-- (0: none at all).
local function last_resort()
	local state, q, s, v, n = A_state, A_q, A_s, A_v, A_n
	local tc = A_tc
	local safe, sure, most = K.safe, K.sure, K.most
	-- THE SUREST BALL, UP THE PITCH: to where he will be running straight up
	-- the pitch from now (he turns at once; at him with no room ahead),
	-- struck to get there at the pace a tap pass arrives at
	local f = 0
	-- (plan 86: the tap pass's pace is pass.run_on, the metres it still
	-- has to roll when it gets to him; without it, through.arrive_min)
	local fa, fsa = K.arrive, -1
	local pc = state.cfg.pass
	local ro = pc and pc.run_on
	if type(ro) == "number" then
		if not (ro > 0) then
			ro = 0
		end
		fa, fsa = 1, s[n] - ro
	elseif fa > 0 then
		fsa = race.dist_at(s, n, race.index_of_speed(v, n, fa))
	end
	if fa > 0 then
		local side = A_side
		local px, py = q.x, q.y
		local ux, uy, dist = line_to(px, py)
		local base = 0
		local froom = M.room(state, q.x, q.y, side, 0, tc.edge)
		local t = -1
		for _ = 1, FEET_ROUNDS do
			if ux == nil then
				break
			end
			base = arriving(s, n, most, dist, fsa)
			local ticks = race.index_of_dist(s, n, s[base] + dist) - base + A_lead
			if not (ticks > 0) or ticks == t or not (A_qv > 0) then
				break
			end
			t = ticks
			local run = A_qv * (ticks - A_qw)
			if run > froom then
				run = froom
			end
			if run < 0 then
				run = 0
			end
			px, py = q.x + side * run, q.y
			ux, uy, dist = line_to(px, py)
		end
		-- HE CANNOT BE CAUGHT (see the header): a man running away up the pitch
		-- faster than a rolling ball can close on him is never where the ball
		-- is, and the point above is past anything it rolls to. The furthest
		-- point of his run the hardest ball still gets to (arriving as above)
		-- instead: he is run there and it comes to him.
		if ux ~= nil and A_qv > 0 then
			local reach = fsa >= 0 and fsa or s[n]
			if dist > reach then
				local dx, dy = q.x - A_bx, q.y - A_by
				local h2 = reach * reach - dy * dy
				-- (none of his run ahead of him in reach, not even where he stands: the
				-- point above, ahead of him, is kept. It was his feet, and his own aim
				-- is never at him, only ahead: test/aim_spec.lua, 12 Dec 2026)
				local run = -1
				if h2 > 0 then
					run = sqrt(h2) - side * dx
				end
				if run > froom then
					run = froom
				end
				if run > 0 then
					local x2, y2 = q.x + side * run, q.y
					local ux2, uy2, dist2 = line_to(x2, y2)
					if ux2 ~= nil then
						px, py, ux, uy, dist = x2, y2, ux2, uy2, dist2
					end
				end
			end
		end
		if ux ~= nil then
			base = arriving(s, n, most, dist, fsa)
			f = A_nc + 1
			A_nc = f
			c_ux[f], c_uy[f], c_px[f], c_py[f], c_base[f] = ux, uy, px, py, base
			c_timely[f], c_margin[f], c_mk[f], c_bo[f], c_bok[f] = false, nil, nil, 0, NONE
			c_at[f], c_tq[f], c_run[f], c_pen[f], c_rank[f], c_late[f] = 0, arrival(px, py), false, 0, UP, false
			settle(f)
			c_margin[f] = margin_of(f, sure)
		end
	end
	local nc = A_nc
	local i, lm = 0, 0
	if f ~= 0 and c_margin[f] >= safe then
		i, lm = f, c_margin[f] -- nobody of theirs wins it
	else
		-- the least bad, up the pitch first: of the points straight up and
		-- the surest ball, the biggest margin, while he is there first; else
		-- of all the points the ball gets to in time and the surest ball
		i, lm = least_bad(UP, f)
		if i == 0 or lm < 0 then
			local j, jm = least_bad(0, f)
			if j ~= 0 and (i == 0 or jm > lm) then
				i, lm = j, jm
			end
		end
	end
	if i == 0 then
		-- (every way to where he will be the finish, or their keeper first
		-- to all of them) of the rest, struck as hard as it goes
		for j = 1, nc do
			if c_mk[j] == nil then
				settle(j)
			end
			if c_mk[j] < NONE then
				-- only how it compares with the least bad so far: looked
				-- for only that far, and again in full if it is better
				local m
				if i ~= 0 and lm < sure then
					m = margin_of(j, lm)
					if m > lm then
						m = margin_of(j, sure)
					end
				else
					m = margin_of(j, sure)
				end
				c_margin[j] = m
				if not keeper_first(j) and (i == 0 or m > lm) then
					i, lm = j, m
				end
			end
		end
	end
	if i == 0 and nc > 0 then
		-- none of them: the surest ball, or the first
		i = f
		if i == 0 then
			i = 1
			c_margin[1] = -NONE
		end
	end
	return i
end

--- The low through ball by player p for team-mate q (see WHERE AND HOW HARD
-- in the header), struck from (bx, by). The race is judged as perception
-- judges a line: the table's tick k is where the ball is k + lead ticks
-- from now (the strike itself: lead -1, as the outfield players have
-- moved this tick; perception, two ticks ahead of the strike: 1), and q
-- sets off `slack` ticks late (he is told it is his as it is struck). He
-- runs for the point it is aimed at and has it where it first comes
-- within his reach (race.run_meet: in his stride, or after it from the
-- point); their men may go anywhere (race.judge). s, v, n: the pace table
-- (M.pace_table); B: the bodies (race.bodies; perception's percept has
-- them). `kick` is kick.lua. Returns the unit way it leaves on (ux, uy),
-- the point it is aimed at (px, py), its pace (m/s) and the pace table's
-- tick it is read from (base), and fills M.got. Nil when every way to him
-- would be the finish. Makes nothing (no tables, no closures) and changes
-- only this module's scratch and race.lua's scan.
function M.aim_for(state, kick, p, q, bx, by, lead, slack, s, v, n, B)
	begin(state, kick, p, q, bx, by, lead, slack, s, v, n, B)
	local side = A_side
	-- UP THE PITCH FIRST: straight up is a rank of its own, unless he has
	-- little room ahead of him (then it is one of the forward ways, and the
	-- cut-backs are looked at with them from the start)
	local cut_on = K.cut_on
	local little = M.room(state, q.x, q.y, side, 0, A_tc.edge) < K.cut_room
	-- HIS AIM: AHEAD OF HIM (see the header): a person's man's ball for a
	-- man with room ahead of him is never a cut-back
	if cut_on and not little and funnel.aimed(state, p) then
		cut_on = false
	end
	-- the ways: straight up, the two forward diagonals, to the middle of
	-- their goal
	way_x[1], way_y[1] = side, 0
	way_x[2], way_y[2] = side * DIAG, DIAG
	way_x[3], way_y[3] = side * DIAG, -DIAG
	local gdx, gdy = A_gx - q.x, -q.y
	local gl = sqrt(gdx * gdx + gdy * gdy)
	local nway = 3
	if gl > 0 and side * gdx > 0 then
		nway = 4
		way_x[4], way_y[4] = gdx / gl, gdy / gl
	end
	for w = 1, nway do
		local rank = FORWARD
		if w == 1 and not little then
			rank = UP
		end
		add_way(way_x[w], way_y[w], K.lo_lead, K.hi_lead, 0, rank)
	end
	settle_from(1)
	if cut_on and little then
		add_cut(FORWARD) -- little room ahead of him: looked at from the start
	end
	-- in his stride first: straight up, else another way forward, else (when
	-- none forward is on) a cut-back; none: a safe ball he has to chase, in
	-- the same order (the chase counts against its worth)
	local best = search(true, UP)
	if best == 0 then
		best = search(true, FORWARD)
	end
	if best == 0 and cut_on and not A_cut then
		add_cut(CUT)
	end
	if best == 0 then
		best = search(true, CUT)
	end
	for rank = UP, CUT do
		if best == 0 then
			best = search(false, rank)
		end
	end
	got.ok = best ~= 0
	local i = best
	if i == 0 then
		i = last_resort()
	end
	A_state, A_p, A_q, A_s, A_v = nil, nil, nil, nil, nil -- (nothing kept past the call)
	if i == 0 then
		return nil
	end
	got.lines, got.margin, got.mk, got.mx, got.my, got.kw = c_lines[i], c_margin[i], c_mk[i], c_mx[i], c_my[i], c_kw[i]
	got.bo, got.bok = 0, NONE -- (not looked for: he never has it)
	if c_mk[i] < NONE then
		got.bo, got.bok = c_bo[i], c_bok[i]
	end
	return c_ux[i], c_uy[i], c_px[i], c_py[i], v[c_base[i]], c_base[i]
end

--- HIS AIM: THE BALL ALONG HIS LINE (see the header): the team-mate whose
-- own ball (M.aim_for) leaves nearest the way (fx, fy) a person's man p
-- faces, inside his funnel, or nil: none does, the key is off, or p is not
-- a person's man. Arguments as M.aim. M.got is left as the last man looked
-- at left it: M.aim_for is called again for the man that is returned.
function M.line_man(state, kick, p, fx, fy, bx, by, lead, slack, s, v, n, B)
	local cfg = state.cfg
	local tc, pc = cfg.through, cfg.pass
	local look = tc.line_look or 0
	if not (look > 0) or not funnel.aimed(state, p) then
		return nil
	end
	local inside = trig.cos_deg(funnel.aim_half(cfg, p))
	local ahead = trig.cos_deg(look)
	local range = pc.aim_range or pc.range
	local far, off = pc.aim_far or 0, tc.line_off or 0
	local players = state.players
	local best, who = 1e18, nil
	for i = 1, #players do
		local o = players[i]
		if o.team == p.team and o.id ~= p.id and o.role == "outfield" and not o.out and (o.floored or 0) <= 0 and o.slide == nil then
			local dx, dy = o.x - bx, o.y - by
			local d2 = dx * dx + dy * dy
			if d2 > 0 and d2 <= range * range then
				local d = sqrt(d2)
				if dx * fx + dy * fy >= ahead * d then
					local ux, uy = M.aim_for(state, kick, p, o, bx, by, lead, slack, s, v, n, B)
					if ux ~= nil then
						local dot = ux * fx + uy * fy
						if dot >= inside then
							local c2 = 2 - 2 * dot
							if c2 < 0 then
								c2 = 0
							end
							local score = sqrt(c2) * LINE_DEG + d * far
							if not got.ok then
								score = score + off
							end
							if score < best then
								best, who = score, o
							end
						end
					end
				end
			end
		end
	end
	return who
end

--- Where a low through ball by player p facing (fx, fy) is played, struck
-- from (bx, by): the unit way it leaves on (ux, uy), the team-mate it is
-- for (nil: nobody in the arc, straight along the facing at
-- through.speed, the point the ball's own place), the point (px, py), its
-- pace (m/s) and the pace table's tick it is read from (-1: nobody; M.got
-- has the rest of M.aim_for's verdict when there is a man). Every way to him
-- the finish: straight along the facing (the strike then sees the finish
-- and does not play it). lead, slack, s, v, n, B, kick: as M.aim_for.
function M.aim(state, kick, p, fx, fy, bx, by, lead, slack, s, v, n, B)
	local q = M.line_man(state, kick, p, fx, fy, bx, by, lead, slack, s, v, n, B)
	if q == nil then
		q = M.low_target(state, p, fx, fy)
	end
	if q == nil then
		return fx, fy, nil, bx, by, state.cfg.through.speed, -1
	end
	local ux, uy, px, py, sp, base = M.aim_for(state, kick, p, q, bx, by, lead, slack, s, v, n, B)
	if ux == nil then
		return fx, fy, q, bx, by, state.cfg.through.speed, -1
	end
	return ux, uy, q, px, py, sp, base
end

local function whole(v, lo)
	if not (v >= lo) or v == math.huge then
		return lo
	end
	return floor(v)
end

--- THE HIGH BALL'S HEIGHT GOES WITH ITS LENGTH (plan 78; the owner, 30 Nov
-- 2026: "the fixed height throughballs are ridiculous ... they MUST take
-- in to account distance too. BEHAVIOURAL REALISM"). With
-- through.high_per_m above 0, a high ball meant to come down `dist` metres
-- away has its top (the ball's bottom at the top of its flight) at
-- high_low + high_per_m x (dist - through.high_min) (THE LOFTED THROUGH
-- BALL FLIES LOW, plan 84: high_low at the shortest, a little more for
-- every metre longer; until plan 84 high_per_m x dist), never below
-- through.high_low nor above through.high_top (and raised a step at a
-- time while it would be struck quicker than through.high_fastest: NO
-- CROSS QUICKER below), taken to the nearest through.high_step from high_low
-- (whole steps, so perception can keep one table a height: perceive.lua THE
-- HIGH BALL'S TABLE), and it flies one even arc: the climb is the one a
-- ball thrown that high makes under the ball's own gravity. So a short
-- ball is low and a long one high, as a lofted pass is. Returns the top (m)
-- and its step (0 = high_low), or nil with high_per_m off or absent (one
-- fixed plan for every length: high_top, high_up_ticks, high_jump) or with
-- no `dist`.
-- `cross` true: THE CROSS'S FLIGHT (plan 79: "whip it in"): the same, with
-- its own keys, through.cross_per_m between cross_low and cross_top (the
-- same high_step): flatter for its length, so quicker over the grass.
-- Without cross_per_m above 0 a cross flies as the high ball.
-- NO CROSS QUICKER THAN THROUGH.CROSS_FASTEST (plan 83; behavioural
-- realism: a longer cross goes higher, it does not just fly faster): a
-- cross that would have to be struck at more than cross_fastest m/s over
-- the grass to get to its man (M.pace_for, worked out from the
-- config alone, so perception's tables read the same top) goes up a step
-- at a time until it need not (or it is at cross_top).
function M.high_top_of(cfg, dist, cross)
	local per = M.high_keys(cfg, cross)
	if dist == nil or per == nil then
		return nil
	end
	local most = M.high_tops(cfg, cross) - 1
	local lo, by = M.high_top_at(cfg, 0, cross), M.high_top_at(cfg, 1, cross) - M.high_top_at(cfg, 0, cross)
	local raw = per * dist
	if not cross then
		-- THE LOFTED THROUGH BALL FLIES LOW (plan 84): high_low at its
		-- shortest (through.high_min), high_per_m more for every metre longer
		local near = cfg.through.high_min
		if not (type(near) == "number" and near > 0) then
			near = 0
		end
		raw = lo + per * (dist - near)
	end
	local j = floor((raw - lo) / by + 0.5)
	if not (j >= 0) then
		j = 0
	elseif j > most then
		j = most
	end
	local fastest = cfg.through.high_fastest -- (plan 84: the lofted through ball's)
	if cross then
		fastest = cfg.through.cross_fastest
	end
	if type(fastest) == "number" and fastest > 0 then
		while j < most and M.pace_for(cfg, dist, M.high_top_at(cfg, j, cross), cross) > fastest do
			j = j + 1
		end
	end
	return M.high_top_at(cfg, j, cross), j
end

--- The pace (m/s over the grass) a cross (`cross` true; else the lofted
-- through ball) `dist` m long with top `top` is struck at: its length in
-- its time in the air (M.air_for), with what
-- the air takes off it on the way (ball.air_drag: a ball slowed by the air
-- goes ln(1 + k v t) / k, here its series to the third term).
function M.pace_for(cfg, dist, top, cross)
	local t = M.air_for(cfg, top, cross)
	if not (t > 0) then
		return 0
	end
	local k = cfg.ball.air_drag
	if not (k > 0) then
		k = 0
	end
	local x = k * dist
	return dist * (1 + x / 2 + x * x / 6) / t
end

--- The time (s) from the grass up to `top` and down to its man's head
-- height (the cross: through.cross_meet; the lofted through ball: the
-- grass), at its own pace (M.pace_of): the climb
-- in whole ticks as M.high_plan flies it, the fall at the same pull. From
-- the config alone (the air's drag left out).
function M.air_for(cfg, top, cross)
	local g = cfg.ball.gravity * M.quick(M.pace_of(cfg, cross))
	local hz = cfg.sim.hz
	if not (g > 0) or not (top > 0) or not (hz > 0) then
		return 0
	end
	local up = whole(sqrt(2 * top / g) * hz + 0.5, 1)
	local drop = top - (M.meet_of(cfg, cross) or 0)
	local fall = 0
	if drop > 0 then
		fall = sqrt(2 * drop / g) * hz
	end
	return (up + fall) / hz
end

--- The keys of the high ball's height (cross: the cross's, when it has
-- them): per metre (nil: off, one fixed plan), lowest top, highest top.
function M.high_keys(cfg, cross)
	local tc = cfg.through
	if cross then
		local per = tc.cross_per_m
		if type(per) == "number" and per > 0 then
			return per, tc.cross_low, tc.cross_top
		end
	end
	local per = tc.high_per_m
	if type(per) ~= "number" or not (per > 0) then
		per = nil
	end
	return per, tc.high_low, tc.high_top
end

--- How many tops the high ball has (steps 0 .. this - 1: M.high_top_at);
-- 0 with through.high_per_m off or absent. `cross`: the cross's.
function M.high_tops(cfg, cross)
	local per, _, hi = M.high_keys(cfg, cross)
	if per == nil then
		return 0
	end
	local lo = M.high_top_at(cfg, 0, cross)
	local by = M.high_top_at(cfg, 1, cross) - lo
	if not (hi > lo) then
		return 1
	end
	return floor((hi - lo) / by + 0.001) + 1
end

--- The height (m, the ball's bottom) at which THE CROSS is aimed to reach
-- its man, coming down (through.cross_meet; `cross` M.LOW, THE DELIVERY's
-- low one: through.cross_low_meet), or nil (not a cross, or no such key:
-- aimed to come down at the grass). (Wherever a `cross` argument is taken,
-- M.LOW is a cross too.)
function M.meet_of(cfg, cross)
	if not cross then
		return nil
	end
	local h = cfg.through.cross_meet
	if cross == M.LOW then
		h = cfg.through.cross_low_meet -- THE DELIVERY (plan 87): LOW, below the waist
	end
	if type(h) == "number" and h > 0 then
		return h
	end
	return nil
end

--- The high ball's top at step j (m; see M.high_top_of): through.high_low
-- (high_top when the config has none) + j x through.high_step (0.5 when
-- the config has none). `cross`: from the cross's lowest.
function M.high_top_at(cfg, j, cross)
	local tc = cfg.through
	local _, lo, hi = M.high_keys(cfg, cross)
	if type(lo) ~= "number" or not (lo > 0) then
		lo = hi
	end
	local by = tc.high_step
	if type(by) ~= "number" or not (by > 0) then
		by = 0.5
	end
	return lo + j * by
end

--- The high ball's flight plan (ball.fly_*), struck with the ball's bottom
-- z0 above the grass: climb ticks, how far it climbs (m) and the climb's
-- jump share. After the climb the plan ends and gravity has it (it flies no
-- level part: fly_hang 0). `top` (M.high_top_of; nil: the one fixed plan of
-- through.high_top, high_up_ticks and high_jump): the plan that climbs to
-- it in the time a ball thrown that high takes (one even arc). `pace`
-- (M.pace_of; nil or 1: as that): THE CROSS IS WHIPPED IN, the same arc
-- flown `pace` times as quickly (M.quick).
function M.high_plan(state, z0, top, pace)
	local cfg = state.cfg
	local tc = cfg.through
	if top ~= nil then
		local h = top - z0
		if not (h > 0) then
			h = 0
		end
		local g = cfg.ball.gravity * M.quick(pace)
		local up = 1
		if g > 0 and h > 0 then
			up = whole(sqrt(2 * h / g) / state.dt + 0.5, 1)
		end
		return up, h, 1
	end
	local up = whole(tc.high_up_ticks, 1)
	local h = tc.high_top - z0
	if not (h > 0) then
		h = 0
	end
	local jump = tc.high_jump
	if not (jump >= 0) then
		jump = 0
	elseif jump > 1 then
		jump = 1
	end
	return up, h, jump
end

--- Give ball b the high ball's flight from where it is, its bottom z0 above
-- the grass: pace v along the grass on the unit way (ux, uy), no lift, and
-- the plan of M.high_plan for `top` (none when there is nothing to climb:
-- it falls from where it is).
function M.loft(state, b, ux, uy, v, z0, top, pace)
	local up, h, jump = M.high_plan(state, z0, top, pace)
	b.vx, b.vy = ux * v, uy * v
	b.vz = 2 * jump * h / (up * state.dt) -- as ball.step will fly it
	b.lift = 0
	b.fly_dn, b.fly_drop = nil, nil
	if h > 0 then
		b.fly_n = 1
		b.fly_h, b.fly_up, b.fly_jump, b.fly_hang = h, up, jump, 0
		-- WHIPPED IN: down as quickly as it went up (the plan's dip, all the
		-- way to the grass: ball.fly_dn, fly_drop), not under the ball's own
		-- gravity
		local g = state.cfg.ball.gravity * M.quick(pace)
		local dn = z0 + h
		if top ~= nil and M.quick(pace) > 1 and g > 0 and dn > 0 then
			b.fly_dn = dn
			b.fly_drop = whole(sqrt(2 * dn / g) / state.dt + 0.5, 1)
		end
	end
end

--- THE CROSS IS WHIPPED IN (plan 83; the owner, 1 Dec 2026: "increase the
-- velocity of the cross to make it harder to get the timing right ... not
-- the speed of cross as that is just feel of the game - which should be
-- consistent"): through.cross_pace, how many times as quickly as a plain
-- arc of the same height a cross flies that arc, up and down (1: a plain
-- arc, as before). Its height still goes with its length (cross_per_m),
-- it still comes down through cross_meet where its man will be; it gets
-- there sooner, quicker over the grass, and drops through heading height
-- more steeply. The pace a cross flies at (1 for every other ball):
function M.pace_of(cfg, cross)
	if not cross then
		return 1
	end
	local p = cfg.through.cross_pace
	if type(p) == "number" and p > 1 then
		return p
	end
	return 1
end

--- The pull down on a ball flown at `pace` (nil: 1), as a share of the
-- ball's own gravity: the same arc in 1 / pace of the time takes pace^2.
function M.quick(pace)
	if type(pace) == "number" and pace > 1 then
		return pace * pace
	end
	return 1
end

-- Strike the scratch ball as the high ball, at pace v along +x from near one
-- end of the pitch (its bottom at z0), on the plan for `top`. Returns the
-- x it leaves from.
local function fly_from(state, v, z0, top, pace)
	local x0 = -state.geom.half_length + 2
	ball.place(fly.ball, x0, 0, z0)
	M.loft(state, fly.ball, 1, 0, v, z0, top, pace)
	fly.cfg, fly.geom, fly.dt = state.cfg, state.geom, state.dt
	return x0
end

-- The scratch flight's k-th tick after the strike (the strike's own tick
-- is the first: ball.step flies it on that tick). False if the model
-- refused it.
local function fly_tick(state, k)
	local evs = fly.events
	for e = #evs, 1, -1 do
		evs[e] = nil
	end
	fly.tick = state.tick + k
	return ball.step(fly)
end

-- The high ball struck at pace v from z0, flown on the copy until it first
-- comes down: how far along the grass it lands (where its "bounce" is) and
-- the tick it lands in (counted as fly_tick counts). If it meets anything
-- else first, or the model refuses a tick, as far as it had got; if it is
-- still up after M.MOST ticks, as far as it has got then. `meet` (nil:
-- the grass): THE CROSS, where it first comes down through that height
-- (its bottom) after being above it, found between the two ticks either
-- side, and the tick it does.
local function flown(state, v, z0, top, meet, pace)
	local sb = fly.ball
	local x0 = fly_from(state, v, z0, top, pace)
	local x, z = x0, z0
	local above = false
	for k = 1, M.MOST do
		if not fly_tick(state, k) then
			return x - x0, k
		end
		if meet ~= nil then
			if sb.z > meet then
				above = true
			elseif above and z > sb.z then
				return x + (sb.x - x) * (z - meet) / (z - sb.z) - x0, k
			end
		end
		local evs = fly.events
		for e = 1, #evs do
			if evs[e].type == "bounce" then
				return evs[e].x - x0, k
			end
		end
		x, z = sb.x, sb.z
		if #evs > 0 or (sb.z <= 0 and sb.vz == 0) then
			return x - x0, k -- it met something, or it is down without a bounce
		end
	end
	return x - x0, M.MOST
end

--- Where the high ball struck at pace v from z0 first comes down if nothing
-- meets it: the distance along the grass and the tick it lands in (counted
-- from the strike's own tick), one flight of the real model on a copy.
-- `top`: as M.high_plan. `meet` (nil: the grass): where it first comes down
-- through that height (THE CROSS, M.meet_of).
function M.landing(state, v, z0, top, meet, pace)
	return flown(state, v, z0, top, meet, pace)
end

--- The two paces (m/s) at which perception flies the high ball once for its
-- table (perceive.lua, THE HIGH BALL'S TABLE): every other pace is read as
-- a mix of these two flights. They bracket the paces a high ball within
-- through.range is struck at.
M.REF_SLOW, M.REF_FAST = 12, 32

-- A first guess at the high ball's time in the air from z0, in ticks: the
-- climb, then a plain fall from the top (the air slows it a little); to
-- `meet` (nil: the grass).
local function air_guess(state, z0, top, meet, pace)
	local up, h = M.high_plan(state, z0, top, pace)
	local g = state.cfg.ball.gravity * M.quick(pace)
	local fall = 0
	local drop = z0 + h - (meet or 0)
	if g > 0 and drop > 0 then
		fall = sqrt(2 * drop / g) / state.dt
	end
	return up + floor(fall + 0.5)
end

--- The high ball struck from z0 to come down `dist` metres away along the
-- grass: its pace (m/s), the ticks it is in the air (from the strike to the
-- tick it lands in, the strike's own tick counted), both from a real
-- flight, and that flight's pace per metre it carried. Tries on a copy of
-- the ball (the air takes a little off it, more the faster it goes), the
-- first at `per_m` m/s a metre if given (an earlier flight's, for a spot
-- close by) or from a plain fall, then each scaled by how far the last one
-- came up short or went long, until one lands within CLOSE of the spot (or
-- after TRIES: the last one flown). The plan is the one for that length
-- (M.high_top_of), returned fourth (nil: the fixed plan).
-- `cross` true: THE CROSS, on its own flight (M.high_top_of), `dist` and the
-- time to where it comes down through through.cross_meet (M.meet_of), not
-- to the grass.
function M.high_flight(state, z0, dist, per_m, cross)
	local top = M.high_top_of(state.cfg, dist, cross)
	local meet = M.meet_of(state.cfg, cross)
	local pace = M.pace_of(state.cfg, cross)
	local v
	if per_m ~= nil and per_m > 0 then
		v = dist * per_m
	else
		v = dist / (air_guess(state, z0, top, meet, pace) * state.dt)
	end
	if not (v > 0) then
		local _, n = flown(state, 0, z0, top, meet, pace)
		return 0, n, 0, top
	end
	local most = state.cfg.ball.max_speed
	local air, ratio
	for i = 1, TRIES do
		local got
		got, air = flown(state, v, z0, top, meet, pace)
		if not (got > 0) then
			ratio = 0
			break
		end
		ratio = v / got
		local miss = got - dist
		if i == TRIES or (miss < CLOSE and miss > -CLOSE) then
			break
		end
		v = dist * ratio
		if v > most then
			v = most -- (ball.step holds it to this anyway)
		end
	end
	return v, air, ratio, top
end

-- THE CROSS'S POINT: where the cross to team-mate q by p meets him, `air`
-- ticks after the strike: his run toward the middle of their goal at his
-- own pace for that long (he is run there: fixture pass_aim, as the low
-- through ball's man), so it is ahead of him as he attacks it; never nearer
-- their goal line than through.cross_off_line, the keeper's ground (a man
-- already nearer is met level with him at that distance).
-- THE DELIVERY (plan 87, see the header) `deliver` M.IN_FRONT: the ball's
-- point is through.cross_front_by (held inside head.front ..
-- head.dive_reach) beyond his along the one of his 8 ways nearest his run,
-- and his is cut short so that the ball's is still no nearer the goal line
-- than cross_off_line. Returns the ball's point, then his (the same but
-- for IN FRONT).
local function cross_point(state, p, q, air, deliver)
	local geom = state.geom
	local side = geom.goals[state.teams[p.team].attacks].side
	local lim = geom.half_length - off_line(state.cfg.through)
	local ahead, wx, wy = 0, 0, 0
	if deliver == M.IN_FRONT then
		local _, ox, oy = trig.snap8(side * geom.half_length - q.x, -q.y, 0)
		ahead, wx, wy = M.front_by(state.cfg), ox, oy
		lim = lim - ahead * side * wx -- (side * wx >= 0: his way is toward their goal line or square)
	end
	if not (side * q.x < lim) then
		return side * lim + wx * ahead, q.y + wy * ahead, side * lim, q.y
	end
	local rx, ry = side * geom.half_length - q.x, -q.y
	local rl = sqrt(rx * rx + ry * ry)
	if not (rl > 0) then
		return q.x, q.y, q.x, q.y
	end
	rx, ry = rx / rl, ry / rl
	local run = player.top_speed(state.cfg, q) * state.dt * air
	local most = (lim - side * q.x) / (side * rx) -- (side * rx > 0: their goal line is beyond him)
	if run > most then
		run = most
	end
	if not (run > 0) then
		run = 0
	end
	local mx, my = q.x + rx * run, q.y + ry * run
	return mx + wx * ahead, my + wy * ahead, mx, my
end

--- THE DELIVERY's IN FRONT (plan 87): how far beyond where its man will be
-- the cross comes down through cross_meet (through.cross_front_by), held
-- inside the launch's strip, head.front .. head.dive_reach.
function M.front_by(cfg)
	local d = cfg.through.cross_front_by
	if not (type(d) == "number" and d > 0) then
		d = 0
	end
	local hc = cfg.head
	if hc ~= nil then
		if type(hc.front) == "number" and d < hc.front then
			d = hc.front
		end
		if type(hc.dive_reach) == "number" and d > hc.dive_reach then
			d = hc.dive_reach
		end
	end
	return d
end

--- Where the high through ball by player p facing (fx, fy) is played if it
-- is in the air `air` ticks: the unit way it leaves on (ux, uy), the
-- team-mate it is for (nil: straight along the facing, as far as
-- through.range, whatever `air` is) and the point it comes down at (px,
-- py). `fixed` (nil: look for him now) is the team-mate it is for, or false
-- for nobody (the press strike's high ball, judged at its strike).
-- Sixth, true when it is THE CROSS (M.high_kind, or the ball into the box
-- for nobody): then (px, py) is where it is to come down through
-- through.cross_meet (M.meet_of), and `air` the ticks until it does.
-- Never nearer the ball than through.high_min (THE SHORTEST LOFTED BALL).
-- `deliver` (nil: M.ON_HIM; M.delivery, only for a cross to a man being
-- struck): THE DELIVERY (plan 87). Then the sixth is M.LOW for the low one
-- (aimed through through.cross_low_meet: M.meet_of), and seventh and eighth
-- the point the man runs for (for IN FRONT short of the ball's; nil but
-- for a cross to a man).
function M.high_point(state, p, fx, fy, air, fixed, deliver)
	local tc = state.cfg.through
	local b = state.ball
	local q
	if fixed == nil then
		q = M.high_target(state, p, fx, fy)
	elseif fixed ~= false then
		q = fixed -- (the press strike's: the man judged at the strike)
	end
	local px, py, mx, my
	local cross = false
	if q ~= nil and M.high_kind(state, p, q) == M.CROSS then
		px, py, mx, my = cross_point(state, p, q, air, deliver)
		cross = true
		if deliver == M.LOW then
			cross = M.LOW
		end
	elseif q ~= nil then
		-- where he will be when it has come down, and a little further
		local rx, ry, pace, room = run_of(state, q)
		local lead = tc.high_lead_ticks
		if not (lead >= 0) then
			lead = 0
		end
		local run = pace * (air + lead)
		if run > room then
			run = room
		end
		px, py = q.x + rx * run, q.y + ry * run
	else
		if fixed == nil then
			px, py = box_point(state, p, fx, fy)
		end
		if px ~= nil then
			cross = true -- THE BALL INTO THE BOX: crossed, for nobody
		else
			local far = tc.range
			local room = room_along(state, b.x, b.y, fx, fy)
			if not (far <= room) then
				far = room
			end
			px, py = b.x + fx * far, b.y + fy * far
		end
	end
	local dx, dy = px - b.x, py - b.y
	local len = sqrt(dx * dx + dy * dy)
	-- THE SHORTEST LOFTED BALL (plan 79, M.high_target): never nearer than
	-- through.high_min, whoever it is for: the same way, out to high_min,
	-- even if that is well beyond him or off the pitch (toward him when
	-- the point is on the ball, along his facing when he is too)
	local near = tc.high_min
	if type(near) == "number" and near > 0 and len < near then
		local ux, uy = fx, fy
		if len > 1e-6 then
			ux, uy = dx / len, dy / len
		elseif q ~= nil then
			local qx, qy = q.x - b.x, q.y - b.y
			local ql = sqrt(qx * qx + qy * qy)
			if ql > 1e-6 then
				ux, uy = qx / ql, qy / ql
			end
		end
		px, py = b.x + ux * near, b.y + uy * near
		return ux, uy, q, px, py, cross, mx, my
	end
	if not (len > 0) then
		return fx, fy, q, px, py, cross, mx, my
	end
	return dx / len, dy / len, q, px, py, cross, mx, my
end

--- Where the high through ball by player p facing (fx, fy) is played: the
-- unit way it leaves on (ux, uy), the team-mate it is for (nil: straight
-- along the facing, as far as through.range), the point it comes down at
-- (px, py), the ticks it is in the air and its pace along the grass (m/s).
-- The point is found for a time in the air, the pace and the real time for
-- that point (M.high_flight), and the point again for that time, until the
-- two agree (at most ROUNDS times: then the point is the last but one's,
-- and the pace and time are the real ones for it). `fixed`: as M.high_point.
-- Its top goes with its length (M.high_top_of), returned eighth for M.loft
-- (nil: the fixed plan); the first time in the air tried is the one for
-- the length to where he is now. `deliver`: THE DELIVERY (plan 87), as
-- M.high_point; tenth and eleventh the point its man runs for (a cross to
-- a man; else nil).
function M.aim_high(state, p, fx, fy, fixed, deliver)
	local b = state.ball
	local ux, uy, q, px, py, cross, mx, my = M.high_point(state, p, fx, fy, 0, fixed, deliver)
	local dx, dy = px - b.x, py - b.y
	local top = M.high_top_of(state.cfg, sqrt(dx * dx + dy * dy), cross)
	local air = air_guess(state, b.z, top, M.meet_of(state.cfg, cross), M.pace_of(state.cfg, cross))
	local v
	local per_m
	for _ = 1, ROUNDS do
		ux, uy, q, px, py, cross, mx, my = M.high_point(state, p, fx, fy, air, fixed, deliver)
		dx, dy = px - b.x, py - b.y
		local got
		v, got, per_m, top = M.high_flight(state, b.z, sqrt(dx * dx + dy * dy), per_m, cross)
		local same = got == air
		air = got
		if same or q == nil then
			break
		end
	end
	return ux, uy, q, px, py, air, v, top, cross, mx, my
end

--- The whole way of the high ball struck at pace v from z0, flown on the
-- copy (from near one end of the pitch along it): s[k] how far along the
-- grass and z[k] how high its bottom is k ticks after the strike (counted
-- as M.high_flight counts; s[0] = 0, z[0] = z0), through its landing, its
-- bounces and its roll, until it lies still, meets a wall, the woodwork or
-- a net, the model refuses a tick, or `most` ticks. Clears what lies
-- beyond. Returns n, the last k. `top`: as M.high_plan.
function M.high_path(state, z0, v, s, z, most, top, pace)
	local sb = fly.ball
	local x0 = fly_from(state, v, z0, top, pace)
	s[0], z[0] = 0, z0
	local n = 0
	for k = 1, most do
		if not fly_tick(state, k) then
			break
		end
		s[k], z[k] = sb.x - x0, sb.z
		n = k
		local hit = sb.in_goal ~= 0
		local evs = fly.events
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

--- THE KEEPER'S THROUGH BALL (team match, plan 61; the owner, 28 Nov 2026:
-- "keeper should also supoer theoighball"; match/sim/keeper.lua THE
-- KEEPER'S BALL IS YOURS). Keeper p, who has just let go of the ball (it is
-- placed in front of him, in nobody's hands), kicks the high through ball
-- out of his hands: for the team-mate the high ball finds the way he faces
-- (M.aim_high: within through.high_range, by THE HIGH BALL IS A LONG BALL
-- FORWARD), to come down ahead of him on his run; nobody: straight along
-- his facing, as far as through.range. No error, no draw, no aftertouch.
-- Returns the man (nil = nobody) and its pace along the grass. The caller
-- emits the event.
function M.from_hands(state, p)
	local b = state.ball
	local z0 = b.z
	local ux, uy, q, _, _, _, v, top, cross = M.aim_high(state, p, p.fx, p.fy)
	ball.launch(b, ux * v, uy * v, 0, 0, p.id)
	M.loft(state, b, ux, uy, v, z0, top, M.pace_of(state.cfg, cross))
	b.at_player, b.at_ticks = p.id, 0 -- his kick (the plan lasts while it flies untouched from it), no aftertouch
	return q, v
end

-- Can player p strike a through ball now (he owns it, his foot is free
-- and it is where his foot can strike it)?
local function can_strike(state, p, kick)
	local b = state.ball
	return b.owner == p.id and p.swing_ticks == 0 and kick.can_reach(state, p)
end

--- For whoever draws the match (Match:through_look): the team-mate a low
-- through ball by p would be for if he let it go now, the way he faces,
-- from the ball when it is his (else from where he stands), or nil; and
-- the unit way it would leave on. Exactly the strike's own look (low,
-- below). Changes only this module's scratch and race.lua's scan.
function M.look(state, p, kick)
	local b = state.ball
	local bx, by = p.x, p.y
	if b.owner == p.id then
		bx, by = b.x, b.y
	end
	local n = M.pace_table(state, ps, pv)
	race.bodies(state, body)
	local ux, uy, q = M.aim(state, kick, p, p.fx, p.fy, bx, by, STRIKE_LEAD, 0, ps, pv, n, body)
	return q, ux, uy
end

-- The low ball, on the release (see the header).
local function low(state, p, kick)
	local b = state.ball
	local fx, fy = p.fx, p.fy
	local n = M.pace_table(state, ps, pv)
	race.bodies(state, body)
	local ux, uy, q, px, py, speed = M.aim(state, kick, p, fx, fy, b.x, b.y, STRIKE_LEAD, 0, ps, pv, n, body)
	p.fx, p.fy = ux, uy
	if kick.style(state, p, kick.PASS) ~= kick.PASS then
		p.fx, p.fy = fx, fy
		return false -- that way it would be the finish
	end
	local e = kick.strike(state, p, kick.PASS)
	p.fx, p.fy = fx, fy
	kick.at_line(b, p, fx, fy) -- (ANY WAY, kick.lua: his stick bends it against the way he faces)
	local cfg = state.cfg
	local base = kick.launch_speed(cfg, p, kick.PASS, kick.PASS)
	if base > 0 and speed >= 0 then
		local k = speed / base
		b.vx, b.vy, b.vz = b.vx * k, b.vy * k, b.vz * k
		e.speed = speed
	end
	e.through = true
	e.to = q and q.id or 0
	if q ~= nil then
		e.px, e.py = px, py -- the point he runs for (fixture.lua: pass_aim)
	end
	return true
end

-- The high ball, when the hold is reached (see the header).
local function high(state, p, kick)
	local b = state.ball
	local fx, fy = p.fx, p.fy
	local ux, uy, q, px, py, _, v, top, cross = M.aim_high(state, p, fx, fy)
	p.fx, p.fy = ux, uy
	if kick.style(state, p, kick.PASS) ~= kick.PASS then
		p.fx, p.fy = fx, fy
		return false -- that way it would be the finish
	end
	-- THE DELIVERY (plan 87, see the header): a cross to a man is struck
	-- now, so it is rolled for now, once; IN FRONT and LOW are aimed again
	-- for it (should that way be the finish, it goes ON HIM after all)
	local deliver = nil
	if cross and q ~= nil then
		deliver = M.delivery(state)
		if deliver ~= M.ON_HIM then
			local ux2, uy2, _, px2, py2, _, v2, top2, cross2, mx, my = M.aim_high(state, p, fx, fy, q, deliver)
			p.fx, p.fy = ux2, uy2
			if kick.style(state, p, kick.PASS) == kick.PASS then
				ux, uy, px, py, v, top, cross = ux2, uy2, px2, py2, v2, top2, cross2
				if deliver == M.IN_FRONT then
					px, py = mx, my -- he is run to HIS point, short of the ball's
				end
			else
				deliver = M.ON_HIM
				p.fx, p.fy = ux, uy
			end
		end
	end
	local z0 = b.z
	local e = kick.strike(state, p, kick.PASS)
	p.fx, p.fy = fx, fy
	kick.at_line(b, p, fx, fy) -- (ANY WAY, kick.lua: his stick bends it against the way he faces)
	-- on the line it left on (the kick's error has nudged it), at the pace
	-- and on the plan that bring it down where it was aimed
	local vh = sqrt(b.vx * b.vx + b.vy * b.vy)
	local dx, dy = ux, uy
	if vh > 0 then
		dx, dy = b.vx / vh, b.vy / vh
	end
	M.loft(state, b, dx, dy, v, z0, top, M.pace_of(state.cfg, cross))
	e.speed = v
	e.through = true
	e.lofted = true
	e.to = q and q.id or 0
	if cross then
		e.cross = true
		if q ~= nil then
			e.px, e.py = px, py -- THE CROSS: the point its man runs for, to meet it (fixture.lua: pass_aim)
			e.deliver = deliver -- THE DELIVERY (plan 87): M.ON_HIM, M.IN_FRONT, M.LOW
		end
	end
	return true
end

-- THE PRESS STRIKE: the low ball grown into the high ball from where it is,
-- for the team-mate judged at the strike (ctl.tps_q), on the plan and at
-- the pace that bring it down where he is led to from where it is now.
-- Returns true if it grew (it stays the low ball if that way would be the
-- finish).
local function grow_high(state, p, kick, ctl)
	local b = state.ball
	local fixed = false
	if ctl.tps_q ~= 0 then
		fixed = state.players[ctl.tps_q] or false
	end
	local ux, uy, q, _, _, _, v, top, cross = M.aim_high(state, p, ctl.tps_fx, ctl.tps_fy, fixed)
	local fx, fy = p.fx, p.fy
	p.fx, p.fy = ux, uy
	local finish = kick.style(state, p, kick.PASS) ~= kick.PASS
	p.fx, p.fy = fx, fy
	if finish then
		return false -- that way it would be the finish: it stays the low ball
	end
	local z0 = b.z
	ball.launch(b, b.vx, b.vy, b.vz, 0, p.id) -- (a new kick of it: no spin, its last flight over)
	M.loft(state, b, ux, uy, v, z0, top, M.pace_of(state.cfg, cross))
	kick.open_aftertouch(state, p, ctl.tps_dir, kick.PASS, ctl.tps_fx, ctl.tps_fy)
	local e = events.emit(state, "kick")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = ctl.tps_dir
	e.kind = kick.PASS
	e.style = kick.PASS
	e.speed = v
	e.volley = z0 > 0
	e.through = true
	e.lofted = true
	e.grown = true
	e.to = q and q.id or 0
	return true
end

-- M.step under the press strike for a man a person drives (ctl: his
-- controller; see THE PRESS STRIKE in the header). Where the press strike
-- has nothing to do it is the code of M.step below, line for line.
local function press_step(state, p, kick, pad, ctl)
	local hold = kick.hold_ticks(state.cfg)
	if pad.through then
		if pad.through_pressed or p.tri_hold == nil then
			p.tri_hold, p.tri_spent = 0, 0
			ctl.tps = 0 -- (a new press: the last one's ball stays what it is)
		end
		p.tri_hold = p.tri_hold + 1
		if ctl.tps == 1 then
			-- the low ball struck on this press, waiting on the hold timer
			if not kick.still_his(state, p) then
				ctl.tps = 0 -- touched, out, in or back off something: it stays the low ball
			elseif p.tri_hold >= hold then
				ctl.tps = 0
				return grow_high(state, p, kick, ctl)
			end
			return false
		end
		if pad.through_pressed and p.tri_spent == 0 and can_strike(state, p, kick) then
			-- the low ball on the press; the high ball's man judged now
			local fx, fy, dir = p.fx, p.fy, p.dir
			local hq = M.high_target(state, p, fx, fy)
			if low(state, p, kick) then
				p.tri_spent = 1
				ctl.tps = 1
				ctl.tps_q = hq and hq.id or 0
				ctl.tps_dir, ctl.tps_fx, ctl.tps_fy = dir, fx, fy
				ctl.ps_rs = (state.fixture ~= nil and state.fixture.restart ~= nil) and 1 or 0
				return true
			end
		end
		-- not struck on the press: today's high ball when the hold is reached
		if p.tri_spent == 0 and p.tri_hold >= hold then
			p.tri_spent = 1
			if can_strike(state, p, kick) then
				return high(state, p, kick)
			end
		end
		return false
	end
	ctl.tps = 0 -- let go: a ball struck on the press stays the low ball
	local fire = pad.through_released and p.tri_spent == 0
	p.tri_hold, p.tri_spent = 0, 0
	if fire and can_strike(state, p, kick) then
		return low(state, p, kick)
	end
	return false
end

--- kick.step for outfield player p in the team match (see the header).
-- Returns true if he struck a through ball this tick. `kick` is passed in
-- by kick.lua (it requires this module).
function M.step(state, p, kick)
	local pad = state.pads[p.slot]
	if pad == nil then
		return false
	end
	local ctl = kick.person_ctl(state, p)
	if ctl ~= nil then
		local feet = state.cfg.through.from_feet
		if not (type(feet) == "number" and feet >= 1) then
			return press_step(state, p, kick, pad, ctl)
		end
		ctl.tps = 0 -- THE HIGH BALL IS STRUCK FROM HIS FEET: the release rule below
	end
	if pad.through then
		-- down: count the hold; the high ball goes when it is reached
		if pad.through_pressed or p.tri_hold == nil then
			p.tri_hold, p.tri_spent = 0, 0
		end
		p.tri_hold = p.tri_hold + 1
		if p.tri_spent == 0 and p.tri_hold >= kick.hold_ticks(state.cfg) then
			p.tri_spent = 1
			if can_strike(state, p, kick) then
				return high(state, p, kick)
			end
		end
		return false
	end
	-- up: let go before the hold was reached, the low ball
	local fire = pad.through_released and p.tri_spent == 0
	p.tri_hold, p.tri_spent = 0, 0
	if fire and can_strike(state, p, kick) then
		return low(state, p, kick)
	end
	return false
end

return M
