-- football-game's 11 v 11 match, for the playground's footballers to play.
--
-- The match itself is playground/match/ (from football-game, and this repo's now: see
-- its SOURCE): its rules, its ball, its goals, its keepers, and both teams' brains. This
-- is only the way in and out of it: a pad in, and what it has decided out, in this
-- world's places. Plain Lua, no engine calls (test/match_spec.lua runs it).
--
-- Nothing here writes to the match's state, and nothing it says is smoothed: a man is
-- where the match has him and faces as it has him. Between two of its ticks he is drawn
-- part of the way from one to the other; a jump (a respawn, a catch) is a cut.
--
-- PLACES. The match: metres, the centre spot at 0, 0, +x up the pitch (towards goal 2),
-- +y to its left, z up; a ball's z is its bottom. Here: the figure's axes (doll/rig.lua),
-- x to the pitch's left, -y up it, z up, and everything smaller by this ball's size over
-- that one's (M.scale: 0.37, as play/kick.lua has the game's numbers). So
--   here x = k * y,  here y = -k * x,  here z = k * z   (the ball's middle: + its radius)
-- and a facing (fx, fy) is the rig's yaw atan2(fy, fx): 0 up the pitch, + to his left.
--
--   local match = require("play.match")
--   local S = match.new({ seed = 1, human = true })
--   match.tick(S, { mx = 1, my = 0, kick = false })   -- 60 * match.SPEED times a second; mx up the pitch, my to its left
--   local x, y, yaw = match.place(S, i, part)          -- man i, a part (0 to 1) of the way through the tick
--   local p = match.pose(S, i, part)                   -- his pose, for doll/rig.lua (ground = false)
--   local bx, by, bz, q = match.ball(S, part)
local api = require("match.api")
local defaults = require("match.config.defaults")
local fixture_defaults = require("match.config.fixture_defaults")
local data = require("doll.rig_data")

-- This world's length for one of the match's metres. It is what makes this world's ball
-- model (doll.rig_data's) football-game's ball of 0.27 m, as kicking's scale does.
local METRE = data.ball.radius / defaults.ball.radius
local body = require("play.match_pose")
local net = require("play.net")
local replay = require("play.replay")

local M = {}

local sqrt, sin, cos, atan2, floor, min, max = math.sqrt, math.sin, math.cos, math.atan2, math.floor, math.min, math.max

M.ticks = 60 -- the match's ticks to one of its own seconds

-- HOW FAST IT IS PLAYED. The match's men run and its ball flies exactly as football-game's
-- do, in the match's own metres a second (a man rated 5 runs 12.7, his shot leaves at 33).
-- But this pitch is M.PITCH times as wide and M.LONG times longer again, with the men no
-- bigger, and the one camera draws a metre up the pitch 0.66 as long as football-game's
-- map does: so the same run looked slower, and was slower across the pitch. M.SPEED: the
-- whole match is played that many times as fast: that many of its ticks to a real
-- sixtieth of a second (105 a second), so every man, the ball and the keepers alike, and
-- nothing between them changed. It is the one speed there is (the owner, 9 Dec 2026, after
-- a MENU choice of 1 to 2: "Im playing the game on 1.75 speed. think thats the speed I'm
-- most happy with. so i want that to become our base line").
-- So a second of the match's is 0.57 of a real one, and whatever the match counts in ticks
-- for a person's sake is given that many times the ticks, to be as long in real time as
-- football-game has it: how long the button is held for the power kick (kick.hold_ticks: a
-- thumb's tap is no quicker for the match being), a half (fixture.half_ticks), and the
-- computer's thumb (match/sim/thumb.lua: fixture.any_turn_cpu and the rest are set in the
-- match's config for this speed).
M.SPEED = 1.75
-- THE WAIT AFTER A GOAL: the match's ticks from a goal to the ball being set down again at
-- the soonest, in the 11 v 11 match (its kick-off) and in CONTROL HIM (him back on the
-- ball), about 3 s as it is played. A goal's own replay begins just before it
-- (play/replay.lua GOAL_AFTER), so this is how long the goal's celebration is seen first.
-- The owner, 12 Dec 2026, when the fans had begun to stand for a goal and the replay cut
-- in 0.8 s after it (the match's own 90 ticks; 150 in CONTROL HIM): "can we delay how soon
-- the replay starts? so the player can enjoy seeing the celebrations".
M.GOAL_WAIT = 320

-- THE RATINGS (match/sim/ratings.lua): 1 to 10, of the man the pad drives (you), of the
-- rest of his side and its keeper (team_1) and of the other side (team_2). A 5 is the
-- player football-game was tuned with; a 10 runs 14.6 m/s and strikes at 39.6, a 1 runs
-- 10.8 and strikes at 26.4. (MENU, RATINGS. A free kick's dial is not drawn here, so its
-- rating is not offered.)
M.OUTFIELD = { "pace", "shooting", "heading", "volley", "passing" } -- (passing: how wide your man's passing funnel is, the match's HIS AIM)

-- ANY WAY (the match's fixture.any_way and any_way_cpu, match/sim/player.lua).
-- football-game's stick is snapped to 8 ways, and so every man runs one of 8 ways. With
-- these a man faces and runs exactly where his stick points: yours (M.ANY_YOU), and the
-- men the computer runs (M.ANY_CPU: off the ball they go straight to where they are
-- going; on it they still carry it one of the 8 ways, through THE COMPUTER'S THUMB,
-- match/sim/thumb.lua). Keepers are 8 ways whatever. Both are on for everybody: MENU had
-- the choice until the owner, 11 Dec 2026: "can we drop eight Ways? i'm happy with
-- everywhere direction for all". (new's any and any_cpu still ask for the 8 ways: tests do.)
M.ANY_YOU = true
M.ANY_CPU = true
M.KEEPER = { "agility", "speed", "handling" }

--- A set of ratings with everybody a 5
function M.ratings()
	local out = { you = {}, team_1 = {}, team_2 = {} }
	for who, set in pairs(out) do
		for _, name in ipairs(M.OUTFIELD) do
			set[name] = 5
		end
		if who ~= "you" then
			for _, name in ipairs(M.KEEPER) do
				set[name] = 5
			end
		end
	end
	return out
end

-- a rating as the match takes it: a whole number, 1 to 10
local function rating(n)
	n = tonumber(n) or 5
	return max(1, min(10, floor(n + 0.5)))
end

-- the match's config for a set of ratings (the match's own attrs.you, team_1 and team_2)
local function rated(ratings)
	local d = fixture_defaults.attrs
	local out = { sides = 1, you = {}, team_1 = {}, team_2 = {} }
	for _, who in ipairs({ "you", "team_1", "team_2" }) do
		for name in pairs(d[who]) do
			local set = ratings and ratings[who]
			out[who][name] = (set and set[name]) and rating(set[name]) or d[who][name]
		end
	end
	return out
end

-- The kick-about's ratings from a set of them (the match's attrs.default, 0 to 1): the man
-- is you, and the keeper is the other side's.
local function about_rated(ratings)
	local out = {}
	for _, name in ipairs(M.OUTFIELD) do
		local set = ratings and ratings.you
		out[name] = (rating(set and set[name]) - 1) / 9 -- (one not said is a 5)
	end
	for _, name in ipairs(M.KEEPER) do
		local set = ratings and ratings.team_2
		out[name] = (rating(set and set[name]) - 1) / 9
	end
	return out
end

-- ticks the button is held for the power kick, and of a half, at M.SPEED (18, and 9450)
local function hold_ticks()
	return floor(defaults.kick.hold_ticks * M.SPEED + 0.5)
end
local function half_ticks()
	return floor(fixture_defaults.fixture.half_ticks * M.SPEED / 45 + 0.5) * 45
end

--- Start a match. opts: seed; human = false for the computer against itself (else pad 1
-- drives a man of the home side); home, away: formations ("4-4-2", "4-3-3", "3-5-2").
-- The pitch the match is played on, from football-game's (90 m by 68 m). M.PITCH: that
-- many times it across and along, in its width, its length and every line and area on
-- it. M.LONG: that many times longer again, along the pitch only: its length, how deep
-- the two areas are and how far out the spot is (football-game's pitch is 0.75 of a real
-- one's length for its width, so 1.33 is a real pitch's shape). The centre circle and
-- the arcs are circles on the grass (football-game's are ovals, 0.75 as long as wide: its
-- flat map's stand-in for a camera, and here a camera sees them). The men, the ball, the
-- goals and the run-off are as they were. It is the match's own pitch (its config), so its
-- rules and both brains play on that one.
-- M.LINE: how wide a line is, in the match's metres, whatever the pitch (football-game's
-- is 0.12, a real line's; the owner, 10 Dec 2026, of pictures of several: "twice as thick
-- and painted looks best"). It is the match's own line, not only its picture: a ball is
-- out, or in the goal, when all of it is past the line's outer edge, which is 0.06 m
-- further from the pitch's middle than it was. The spots are as far across as two lines.
-- M.ARC: the arc on each penalty area (the D) that many times bigger again, a circle about
-- the spot still (a deeper area shows less of it). 1: as it is.
-- M.GOAL: the goals' mouths that many times football-game's (11 m between the posts,
-- 3.17 m under the bar) in both; M.GOAL_TALL: that many times taller again, under the bar
-- only. Their posts are as thick as they were (how deep they are: GOAL_DEEP). It is the match's
-- own goal (its config): its ball hits that frame and its keepers and shots are told that
-- mouth. (A footballer is drawn 2.69 m of the match's tall: tools/goal_sizes.sh.)
-- 1.168 and 1.052: 12.85 m between the posts and 3.9 m under the bar, from the owner's
-- drawing of 9 Dec 2026 ("the yellow block is our sprite height with keeper on the line
-- and the red box is the relative goal height to that sprite and then width of posts
-- relative to the bar height"): on the screen the frame is 1.49 times as tall as a man
-- standing on its line, and 4.04 times as wide as that.
-- GOAL_MORE (1.1): that mouth 10% bigger again both ways, 14.13 m between the posts and
-- 4.28 m under the bar (the owner, 10 Dec 2026: "it feels too hard to score right now. I
-- think the goal needs to be slightly bigger (a bit taller and wider) not much but a bit").
-- Why 10 and not 5: the same day the match's ball became the size it had been drawn (BALL,
-- 0.38 m where it played 0.27), and a keeper stops more of a bigger ball. Of held shots
-- straight at a keeper rated 5 from 10 to 28 m (tools/save_map.sh, which draws them): the
-- drawing's mouth and the 0.27 m ball let in 40 in a hundred; the drawing's mouth and this
-- ball 34; 5% more 39, which is no easier than it was; 10% more 46.
-- GOAL_DEEP: how far behind its line the net goes, in the match's metres (a box: its roof
-- at the bar's middle, its back upright), and GOAL_POLE: the two poles its top is hung from
-- (out = m outside each post's middle, back = m behind the net's back, tall, radius: the
-- match's own, its ball and its men meet them). A FIRST PASS, for the owner to look at (10
-- Dec 2026: a goal is only ever seen straight on or from straight behind, where a deep D
-- does not read, so "a look with poles (similar to that in the football-game original)").
-- A real stadium's box net is hung this way, from two poles by its top rear corners, and
-- is about as deep as the bar is high; from this camera a net that deep leaves most of the
-- mouth bare grass, so the first pass was 1.6 m, and the owner asked for
-- "half as deep again": 2.4 (football-game's is 0.9, the least the match
-- allows here 1.14). Both ends are the same (football-game's differ: its drawing's).
-- The goals' models are made for it: luajit tools/export_goal.lua after changing PITCH,
-- LONG, GOAL, GOAL_TALL or GOAL_DEEP.
--
-- WHAT GOES WITH THE BAR (M.sized): everything the match flies at a height set against
-- football-game's bar goes up as far as the bar has (0.73 m): a held shot (kick.shot_top,
-- the top of the ball 0.47 m under the bar as it was), the shot that goes IN OFF THE BAR
-- now and then and the one made to come back off it (kick.bar_in_top, bar_out_top: 0.10
-- and 0.28 m over its underside, as they were), and a free kick's dip (free_kick.dip_top,
-- dip_end). What is already told the bar by the match follows by itself: a free kick's
-- red, a high penalty, how high a keeper goes.
--
-- THE KEEPER FOR THAT GOAL (M.GOAL_KEEPER, the match's keeper.*; the owner, 9 Dec 2026: "lets
-- update everything else. shot height and keeper saves"). A held shot now flies over a
-- standing keeper (he is 2.55 m to his hands, the ball's underside 2.89 m up), where
-- football-game's met the top of him: so he has to jump for one straight at him, and has
-- 0.9 m further to go to a post. leap_speed_1 and _10 (5.9 and 12 in football-game): how
-- hard the weakest and the best keeper can throw himself. rise_over (0.3): how far he may
-- still be going up as he meets the ball, so that a jump at a ball over his head is in
-- time. They are set by a sweep of held shots at a keeper on his line, from 10 to 28 m
-- and all across the mouth: with these a keeper rated 1, 5 and 10 lets in 62, 35 and 4
-- in a hundred, where football-game's goal and keeper let in 56, 27 and 2; with
-- football-game's keeper in this goal it is 77, 51 and 16. They were set for the drawing's
-- mouth (GOAL_MORE 1) and football-game's ball, and are left as they were for GOAL_MORE
-- and the match's ball now, which was to make a goal easier to score.
M.PITCH = 1.5
M.LONG = 1.33
M.GOAL_MORE = 1.1
M.GOAL = 1.168 * M.GOAL_MORE
M.GOAL_TALL = 1.052
M.GOAL_DEEP = 2.4
M.GOAL_POLE = { out = 1.1, back = 0.7, tall = 5.5, radius = 0.07 }
M.ARC = 1
M.LINE = 0.24
M.GOAL_KEEPER = { leap_speed_1 = 8.5, leap_speed_10 = 14.4, rise_over = 1.0 }

-- THE MATCH'S BALL: its radius, in the match's metres (football-game's is 0.27). This is
-- the ball the match plays with, and it is drawn exactly that size: what is seen to touch a
-- post, a boot or a keeper's hands is what the match has touching it. (The owner, 10 Dec
-- 2026: "if we change it we change THE MATCH BALL not our drawing of the ball. our drawing
-- IS THE MATCH as far as the user is concerned". Until then it was football-game's 0.27 m,
-- drawn one and a half times that; he asked for one ever so slightly smaller than he saw.)
-- With a man's body (player.body_radius 0.47) it has to stay under dribble.carry_distance
-- (0.86), or the ball at his feet is inside him.
M.BALL = 0.38

-- HOW BIG A MAN IS, and the ball, and his head: A TRY-OUT (MAN, BALL and HEAD under MENU; the
-- owner, 12 Dec 2026: "I want the main sprite size and the ball to be a bit smaller, with
-- everything else staying exactly the same", and "i also want to independently try different
-- head sizes"). Each is a share of what was approved on 10 Dec 2026, and 1, what it opens at,
-- is that: nothing at all is then written to the match. (M.set_size, and new's man,
-- ball_times and head.)
-- MAN: the match's own man. M.BODY are its numbers that are lengths of his body, and each is
-- that many times what it was: so who a ball meets, who heads it and how far a keeper
-- reaches go with the man who is seen, the keepers' too. Not his: how fast he runs, strikes,
-- jumps and dives, the ground a stride covers, and how near a ball must be for him to go to
-- it or strike it (gather_radius, steer_radius, kick.reach). THE KEEPERS ARE NOT SET AGAIN
-- for it (GOAL_KEEPER): smaller ones, and a smaller ball, in the same goal let in more.
-- BALL: the match's ball's radius. The carry spot goes with both: as much nearer him as his
-- body and the ball are smaller, so the ball is as clear of him as it was.
-- HEAD: is only drawn (doll/rig.lua HEAD), but for where a ball sits on it in his
-- keepie-uppies: the match's man has no head, he is one piece from his feet to his top.
M.BODY = {
	"player.body_radius", "player.body_height",
	"keeper.body_radius", "keeper.stand_height", "keeper.carry_height", "keeper.claim_height",
	"dribble.gather_height", "dribble.juggle_touch", "dribble.juggle_foot_side", "dribble.juggle_knee_z", "dribble.juggle_knee_lead",
	"dribble.juggle_knee_side", "dribble.juggle_head_lead",
	"kick.max_contact_height",
	"head.low", "head.waist", "head.front", "head.over", "head.dive_meet", "head.dive_high", "head.over_high", "head.foot",
	"fixture.throw_height", "through.cross_meet", "through.cross_low_meet", "sandbox.cross_high",
}
local HEAD_M = 0.7 -- m of the match's: his head, from his neck to the top of it (the model's, doll/doll.glb)
local ACROSS = { "width", "penalty_area_width", "goal_area_width", "penalty_arc_radius", "centre_circle_radius", "corner_arc_radius" }
local ALONG = { "length", "penalty_area_depth", "goal_area_depth", "penalty_spot" }

--- The match's config for a pitch that many times football-game's, that many times
-- longer again, its penalty arcs that many times bigger again; its goals that many times
-- football-game's and that many times taller again, and what goes with the bar; its ball
-- of that radius (m)
function M.sized(times, long, arc, goal, tall, ball)
	times, long, arc = times or M.PITCH, long or M.LONG, arc or M.ARC
	goal, tall = goal or M.GOAL, tall or M.GOAL_TALL
	local pitch = { oval_along = 1 }
	for _, key in ipairs(ACROSS) do
		pitch[key] = defaults.pitch[key] * times
	end
	for _, key in ipairs(ALONG) do
		pitch[key] = defaults.pitch[key] * times * long
	end
	pitch.penalty_arc_radius = pitch.penalty_arc_radius * arc
	pitch.line_width = M.LINE
	pitch.goal_width = defaults.pitch.goal_width * goal
	pitch.bar_height = defaults.pitch.bar_height * goal * tall
	pitch.goal_depth = M.GOAL_DEEP
	pitch.pole_out, pitch.pole_radius = M.GOAL_POLE.out, M.GOAL_POLE.radius
	pitch.pole_back_1, pitch.pole_back_2 = M.GOAL_DEEP + M.GOAL_POLE.back, M.GOAL_DEEP + M.GOAL_POLE.back
	pitch.pole_height_1, pitch.pole_height_2 = M.GOAL_POLE.tall, M.GOAL_POLE.tall
	local rise = pitch.bar_height - defaults.pitch.bar_height
	local kick = defaults.kick
	local free = fixture_defaults.free_kick
	return {
		pitch = pitch,
		ball = { radius = ball or M.BALL },
		kick = { shot_top = kick.shot_top + rise, bar_in_top = kick.bar_in_top + rise, bar_out_top = kick.bar_out_top + rise },
		free_kick = { dip_top = free.dip_top + rise, dip_end = free.dip_end + rise },
	}
end

-- THE KICK-ABOUT (opts.about; CONTROL HIM in the playground): the match's own, football-
-- game's kick-about, on the match's pitch: one man, yours, with the match's ball; its two
-- goals; and the match's keeper in the far one. Everything is the match's: the ball and what
-- it does at a post, a net or a keeper's hands, his kicks, the keeper's saves. Its rules
-- are the kick-about's (match/sim/sandbox.lua): there is no clock and no score but the
-- goals; the ball cannot leave (it comes back off a wall nobody sees, the run-off's width
-- outside the lines); after a goal he is put back on the ball where he began, M.ABOUT_OUT
-- m outside the far penalty area and 4 m right of its middle.
-- CROSSES (opts.crosses, M.set_crosses; the match's sandbox.crosses, football-game's header
-- practice, match/sim/cross.lua): the ball is crossed in from each wing in turn, again and
-- again, for him to head or volley (FIRE as it gets to him). It is put down out wide a
-- moment before it is struck; most are whipped in across the goal in front of him, some
-- driven in low, the rest played to where he stands. He begins on the edge of the penalty
-- area, in the middle, and is put back there after a goal.
-- WHICH GOAL (opts.down, M.set_down; the match's own swap of ends, a pad's "ends",
-- match/sim/sandbox.lua): he shoots at the far goal, the top of the screen, or with down at
-- the near one, the bottom, seen from behind. The keeper is in the goal he shoots at, and
-- where he and the ball begin is turned half a turn about the centre spot.
-- Shooting at the near goal he is the AWAY side's man (M.side: his shirt is theirs, the
-- keeper is the home side's, and his goals are the away fans' to stand for): the away
-- fans are the ones behind that goal. The owner, 12 Dec 2026: "when i flip control him to
-- BOTTOM goal can we swap the players shirt to blue and make the away crowd (blue) cheer
-- when he scores". (The match's kick-about has a side that shoots and a side that keeps
-- goal, and no home or away: which is which is said here.)
M.ABOUT_OUT = 3
M.AS_MATCH = { "pass_speed", "error_base", "error_control" }


local step -- (the match on a tick: below)

-- How big the match has its men and its ball now, for the drawing: read off the match's own
-- settings, so a replay from before a change is drawn at the size it was played at
local function measure(S)
	local cfg = S.st.cfg
	local man, r = cfg.player.body_radius / defaults.player.body_radius, METRE * cfg.ball.radius
	if r ~= S.r then
		if S.ball then -- (its bottom is where the match has it)
			S.ball.z, S.ball.pz = S.ball.z + r - S.r, S.ball.pz + r - S.r
		end
		S.r, S.size = r, r / data.ball.radius
	end
	if man ~= S.man then
		local was = S.man
		S.man = man
		if was and S.men[1] and S.men[1].body then
			body.resize(S, was)
		end
	end
end

-- HOW BIG A MAN IS: each of the match's settings that go with those sizes, to write(path,
-- value). Only what is not so already is written: at 1, 1, 1 from the start, nothing.
local function sizes(S, man, ball, head, write)
	local cfg = S.st.cfg
	local function set(path, v)
		local section, key = path:match("^(.-)%.(.+)$")
		local now = cfg[section] and cfg[section][key]
		if now ~= nil and now ~= v then
			write(path, v)
		end
	end
	local function was(path)
		local section, key = path:match("^(.-)%.(.+)$")
		local own = fixture_defaults[section] and not S.about and fixture_defaults[section][key]
		return own or (defaults[section] and defaults[section][key])
	end
	for _, path in ipairs(M.BODY) do
		local v = was(path)
		if v then
			set(path, v * man)
		end
	end
	set("ball.radius", M.BALL * ball)
	set("dribble.juggle_head_z", (defaults.dribble.juggle_head_z + HEAD_M * (head - 1)) * man)
	local nearer = defaults.player.body_radius * (1 - man) + M.BALL * (1 - ball)
	set("dribble.carry_distance", defaults.dribble.carry_distance - nearer)
	if S.about then
		set("sandbox.player_spawn_x", cfg.sandbox.ball_spawn_x - cfg.dribble.carry_distance)
	end
end

--- A new match. opts: seed, human (false: the computer plays both sides), home and away
-- (formations), pitch, long and arc (the pitch's size: M.PITCH, M.LONG, M.ARC), goal and
-- tall (the goals' size: M.GOAL, M.GOAL_TALL), ratings
-- (as M.ratings()), man, ball_times and head (HOW BIG A MAN IS: shares, 1), any and any_cpu (M.ANY_YOU, M.ANY_CPU); about = true for the
-- kick-about instead (seed, ratings, any and the sizes are its too), and with it
-- crosses = true for the ball crossed in to him, down = true for him to shoot at the near goal
function M.new(opts)
	opts = opts or {}
	local about = opts.about == true
	local human = about or opts.human ~= false
	local over = M.sized(opts.pitch, opts.long, opts.arc, opts.goal, opts.tall, opts.ball)
	over.kick.hold_ticks = hold_ticks()
	over.keeper = {}
	for key, v in pairs(M.GOAL_KEEPER) do
		over.keeper[key] = v
	end
	local any, any_cpu = opts.any, opts.any_cpu
	if any == nil then
		any = M.ANY_YOU
	end
	if any_cpu == nil then
		any_cpu = M.ANY_CPU
	end
	local m, err
	if about then
		over.free_kick = nil -- (the team match's)
		-- EXACTLY THE 11 v 11 MATCH (the owner, 10 Dec 2026: "I want what I see here to be exactly
		-- as the game is, that's the whole point in having these test modes"): where the team
		-- match has its own number for something the kick-about has too, the kick-about here
		-- takes the team match's. There are three, all a tap's: how hard it is struck (26 m/s;
		-- football-game's kick-about has 21) and that it does not stray (0 and 0; 0.005 and 0.027).
		for _, key in ipairs(M.AS_MATCH) do
			over.kick[key] = fixture_defaults.kick[key]
		end
		local x = over.pitch.length / 2 - over.pitch.penalty_area_depth - M.ABOUT_OUT
		over.sandbox = { ball_spawn_x = x, player_spawn_x = x - defaults.dribble.carry_distance, any_way = any and 1 or 0, crosses = opts.crosses and 1 or 0,
			goal_reset_ticks = M.GOAL_WAIT } -- (THE WAIT AFTER A GOAL, above; 150 before the fans stood for one, for the ball to come to rest in the net: the match's 90 cut that short)
		-- (EXACTLY THE 11 v 11 MATCH: how far off his line a stick not snapped bends the ball)
		over.aftertouch = over.aftertouch or {}
		over.aftertouch.any_curl_from, over.aftertouch.any_curl_full = fixture_defaults.fixture.any_curl_from, fixture_defaults.fixture.any_curl_full
		over.attrs = { default = about_rated(opts.ratings) }
		m, err = api.new(over, { seed = opts.seed or 1, mode = "sandbox" })
		if m and opts.down then
			m:step({ { mx = 0, my = 0, kick = false, through = false, reset = false, ends = true } }) -- (it begins at the other end)
		end
	else
		over.fixture = { half_ticks = half_ticks(), any_way = any and 1 or 0, any_way_cpu = any_cpu and 1 or 0,
			goal_reset_ticks = M.GOAL_WAIT } -- (THE WAIT AFTER A GOAL: the kick-off is no sooner than this, and still no later than the match's celebrate_max_ticks)
		over.attrs = rated(opts.ratings)
		m, err = api.new(over, {
			seed = opts.seed or 1,
			mode = "fixture",
			players = 10,
			sides = { { brain = "b", formation = opts.home or "4-4-2" }, { brain = "b", formation = opts.away or "4-3-3" } },
			humans = human and { { team = 1, player = 1 } } or nil,
		})
	end
	assert(m, err)
	local st = m:state()
	local S = {
		m = m, st = st, human = human, about = about,
		k = METRE, -- this world's length for one of the match's metres
		-- (and measure's: r, the match's ball's radius, here; size, how many times its own size the
		-- ball's model is drawn, to be the match's; man, how many times his own a man is)
		cut = 3.0, -- m of the match's in one tick that is a jump, not a move (football-game's timing.teleport_m)
		men = {}, events = {}, goals = 0,
		frame = {}, inputs = {},
	}
	net.new(S)
	if (opts.man or 1) ~= 1 or (opts.ball_times or 1) ~= 1 or (opts.head or 1) ~= 1 then
		sizes(S, opts.man or 1, opts.ball_times or 1, opts.head or 1, function(path, v)
			assert(m:set_tuning(path, v))
		end)
	end
	measure(S)
	if about and opts.shot then -- (for pictures of a goal: M.demo shoots, and the keeper lets it by)
		S.shot = opts.shot
		assert(m:set_tuning("keeper.active", 0))
		if opts.shot.stand then
			assert(m:set_tuning("dribble.juggle_after", 40)) -- (for pictures of his keepie-uppies: he need not wait three seconds)
		end
	end
	if about and opts.no_keeper then
		assert(m:set_tuning("keeper.active", 0))
	end
	local b = st.ball
	S.ball = { x = 0, y = 0, z = 0, px = 0, py = 0, pz = 0, vx = 0, vy = 0, wx = 0, wy = 0, wz = 0, q = { 0, 0, 0, 1 }, pq = { 0, 0, 0, 1 } }
	S.ball.x, S.ball.y, S.ball.z = M.world(S, b.x, b.y, b.z + st.cfg.ball.radius)
	S.ball.px, S.ball.py, S.ball.pz = S.ball.x, S.ball.y, S.ball.z
	for i, p in ipairs(st.players) do
		local x, y = M.world(S, p.x, p.y, 0)
		S.men[i] = { id = i, x = x, y = y, px = x, py = y, yaw = atan2(p.fy, p.fx), kick_tick = -1000 }
	end
	body.new(S)
	replay.new(S, step)
	return S
end

-- A setting of the match's written from here on (m:set_tuning): a replay being shown is
-- ended first, and the write goes on the tape (play/replay.lua), to be written again there
local function tune(S, path, value)
	replay.finish(S)
	assert(S.m:set_tuning(path, value))
	replay.wrote(S, path, value)
end

--- HOW BIG A MAN IS from now on, and the ball, and his head: shares of the approved sizes
function M.set_size(S, man, ball, head)
	replay.finish(S)
	sizes(S, man, ball, head, function(path, v)
		tune(S, path, v)
	end)
	measure(S)
end

--- ANY WAY from now on: your stick (any) and the computer's men (any_cpu), each true for
-- any way at all and false for the 8 ways
function M.set_any(S, any, any_cpu)
	if S.about then
		tune(S, "sandbox.any_way", any and 1 or 0)
		return
	end
	tune(S, "fixture.any_way", any and 1 or 0)
	tune(S, "fixture.any_way_cpu", any_cpu and 1 or 0)
end

--- The kick-about's crosses on or off from now on. It is begun again as its own restart
-- has it (the match's "reset" of a pad): him on the edge of the penalty area for the first
-- cross, or back on the ball where he began.
function M.set_crosses(S, on)
	if S.about then
		tune(S, "sandbox.crosses", on and 1 or 0)
		S.restart = true
	end
end

--- Which goal the kick-about's man shoots at from now on: down = true for the near one
-- (the bottom of the screen), else the far one. It is begun again at that end.
function M.set_down(S, down)
	if S.about then
		S.swap = (M.down(S) ~= (down == true)) or nil
	end
end

--- HIS AIM (the match's pass.aim, match/sim/funnel.lua), for the tests (test/aim_spec.lua:
-- the match has its own values, 18 and 45, which the owner fixed on 12 Dec 2026; AIM under
-- MENU tried others until then): your man's funnel is `lo` degrees either side of the stick
-- for a passing of 1 and `hi` for a 10 (a 5 has the middle of them); no numbers, the pass
-- as it was (the old funnel and its wide look).
function M.set_aim(S, lo, hi)
	if S.about then
		return
	end
	tune(S, "pass.aim", lo and 2 or 0) -- (2: and the computer's men's funnels by their passing)
	if lo then
		tune(S, "pass.aim_lo", lo)
		tune(S, "pass.aim_hi", hi)
	end
end

--- TIME ON THE BALL (the match's pass.face_1 and face_10, match/sim/brains/a/face.lua), for
-- the tests (test/aim_spec.lua: the match has its own values, 80 and 6, PASS TIME's LONG,
-- which the owner fixed on 12 Dec 2026): the ticks one of the computer's men must have had
-- the ball, facing his pass, before he plays it: `t1` for a passing of 1, `t10` for a 10. No
-- numbers: as it was (a few ticks of facing it, whoever he is).
function M.set_pass_time(S, t1, t10)
	if S.about then
		return
	end
	tune(S, "pass.face_1", t1 or 0)
	tune(S, "pass.face_10", t10 or 0)
end

--- Your man's funnel as the match has it now (FUNNEL under MENU), or nil when he has none:
-- whether it is measured from the ball (his, at his feet) or from him, the way he faces in
-- this world (x, y: a unit), how wide it is (degrees either side), how far it reaches
-- (this world's units) and the man a tap would be for now (or nil).
function M.funnel(S)
	local id = M.driven(S)
	if not id then
		return nil
	end
	local gx, gy, fx, fy, half, range, to = S.m:pass_look(id)
	if not gx then
		return nil
	end
	local x, y = M.world(S, gx, gy, 0)
	local x2, y2 = M.world(S, gx + fx, gy + fy, 0)
	local dx, dy = x2 - x, y2 - y
	local d = sqrt(dx * dx + dy * dy)
	return S.st.ball.owner == id, dx / d, dy / d, half, range * S.k, to
end

--- (for testing: FUNNEL) The man your man's THRU would go to now, his id, or nil: nobody, the
-- ball is not his, or a match with no through ball (CONTROL HIM). The match's own answer
-- (match/sim/through.lua: THE BALL ALONG HIS LINE), which is not always the tap's man: a
-- through ball is played into a man's run, so it is who that ball would be along your line for.
function M.thru_man(S)
	local id = M.driven(S)
	if not id or S.about or S.st.ball.owner ~= id then
		return nil
	end
	return S.m:through_look(id)
end

--- NO KEEPER (opts.no_keeper, M.set_keeper; the match's keeper.active, its own "shooting
-- practice": at 0 its keeper stands still and the ball passes through him). The kick-about
-- with its keeper stood down, to see the ball go into the net, or playing again.
function M.set_keeper(S, on)
	if S.about then
		tune(S, "keeper.active", on and 1 or 0)
	end
end

--- Is man i a keeper the match has stood down? The ball goes through him: whoever draws
-- the match leaves him out.
function M.stood_down(S, i)
	local p = S.st.players[i]
	return p ~= nil and p.role == "keeper" and S.st.cfg.keeper.active == 0
end

--- Is he shooting at the near goal?
function M.down(S)
	return S.about == true and S.st.teams[1].attacks == 1
end

--- Are they on?
function M.crosses(S)
	return S.about == true and S.st.cfg.sandbox.crosses >= 1
end

--- Give its men those ratings from now on (as M.ratings())
function M.rate(S, ratings)
	if S.about then
		for name, v in pairs(about_rated(ratings)) do
			tune(S, "attrs.default." .. name, v)
		end
		return
	end
	local now = rated(ratings)
	for _, who in ipairs({ "you", "team_1", "team_2" }) do
		for name, n in pairs(now[who]) do
			tune(S, "attrs." .. who .. "." .. name, n)
		end
	end
end

--- A place of the match's (x, y, z) as one of this world's
function M.world(S, gx, gy, gz)
	local k = S.k
	return k * gy, -k * gx, k * (gz or 0)
end

--- The ball's turning: the match's own (match/sim/turn.lua: how it is turning, and how it is
-- turned), in this world's axes. Nothing of it is made up here.
local function ball_turn(b, g)
	local q = b.q
	q[1], q[2], q[3], q[4] = g.qy or 0, -(g.qx or 0), g.qz or 0, g.qw or 1
	b.wx, b.wy, b.wz = g.wy or 0, -(g.wx or 0), g.wz or 0
end

--- One tick of the match. pad: { mx, my, kick, through }, the stick up the pitch and to its left
-- (the match snaps it to its 8 ways itself, unless it is played ANY WAY), or nil with nobody on it.
function M.tick(S, pad)
	if replay.on(S) then
		return -- (a replay is being shown: the match stands where it was)
	end
	local f = S.frame
	f.mx, f.my, f.kick = pad and pad.mx or 0, pad and pad.my or 0, pad and pad.kick or false
	f.through = pad and pad.through or false -- (the pad's second button: the through ball)
	f.reset, S.restart = S.restart == true, nil -- (the kick-about's own restart, for a tick: M.set_crosses)
	f.ends, S.swap = S.swap == true, nil -- (and its swap of ends, for a tick: M.set_down)
	replay.record(S, f)
	step(S)
end

-- the match on a tick, its pad S.frame: a live tick's, and a replay's (play/replay.lua)
step = function(S)
	local st, f = S.st, S.frame
	S.inputs[1] = S.human and f or nil
	S.events = S.m:step(S.inputs) or S.events
	st = S.m:state()
	S.st = st
	measure(S)

	for _, e in ipairs(S.events) do
		-- (a foot's kick: a header is not one, and nor is a ball only aimed as the button comes up)
		if e.type == "kick" and e.player and e.settled ~= true and e.header == nil and S.men[e.player] then
			S.men[e.player].kick_tick = e.tick or st.tick
		elseif e.type == "goal" then
			S.goals = S.goals + 1
			replay.goal(S)
		elseif e.type == "cross" then
			S.crossed = (S.crossed or 0) + 1 -- (the kick-about's crosses)
		end
	end

	local cut2 = (S.cut * S.k) ^ 2
	for i, p in ipairs(st.players) do
		local c = S.men[i]
		c.px, c.py = c.x, c.y
		c.x, c.y = M.world(S, p.x, p.y, 0)
		c.yaw = atan2(p.fy, p.fx)
		local dx, dy = c.x - c.px, c.y - c.py
		c.moved = sqrt(dx * dx + dy * dy)
		c.jumped = dx * dx + dy * dy > cut2
		if c.jumped then
			c.px, c.py, c.moved = c.x, c.y, 0
		end
	end

	local b, g = S.ball, st.ball
	b.px, b.py, b.pz = b.x, b.y, b.z
	b.x, b.y, b.z = M.world(S, g.x, g.y, g.z + st.cfg.ball.radius)
	b.vx, b.vy = S.k * g.vy, -S.k * g.vx
	local dx, dy, dz = b.x - b.px, b.y - b.py, b.z - b.pz
	if dx * dx + dy * dy + dz * dz > cut2 then
		b.px, b.py, b.pz = b.x, b.y, b.z
	end
	ball_turn(b, g)

	body.tick(S)
	net.tick(S, 1 / M.ticks)
end

--- The goals' nets then, for render/net.vp (play/net.lua)
function M.net(S, part)
	return net.look(S, part, 1 / M.ticks)
end

--- A pad that plays by itself, for pictures and tests: what it is doing on the tick
-- after this one. Up the pitch and round a bit, and a tap now and then.
function M.demo(S)
	local t = S.st.tick + 1
	local shot = S.shot
	if shot and shot.loose then
		-- (for pictures of him being run onto a ball: it is put loose ahead of him, that far
		-- to his left, and he runs past it)
		local st = S.st
		local p, b = st.players[1], st.ball
		if t == 3 then
			require("match.sim.dribble").release(st, nil)
			p.touch_cooldown = 0
			b.x, b.y, b.vx, b.vy = p.x + p.fx * 8 - p.fy * shot.loose, p.y + p.fy * 8 + p.fx * shot.loose, 0, 0
		end
		return { mx = M.down(S) and -1 or 1, my = 0, kick = false, through = false }
	end
	if shot and shot.stand then
		-- (for pictures of his keepie-uppies: he runs a little way with it and stands; and, with shot.fire, presses his button on that tick)
		return { mx = (t <= shot.stand) and (M.down(S) and -1 or 1) or 0, my = 0, kick = shot.fire ~= nil and t >= shot.fire and t < shot.fire + 3, through = false }
	end
	if shot then
		-- (for pictures of a goal: the kick-about's man runs at the goal he shoots at and
		-- shoots, the button held shot.hold ticks, the stick shot.my across as he does)
		local on = t >= 40 and t < 40 + shot.hold
		return { mx = (t <= 46 + shot.hold) and (M.down(S) and -1 or 1) or 0, my = (t > 40 and t < 46 + shot.hold) and shot.my or 0, kick = on, through = false }
	end
	local a = t / 60
	return { mx = math.cos(a * 0.25), my = math.sin(a) * 0.6, kick = (t % 150) < 3, through = false }
end

--- Where man i is a part (0 to 1) of the way through the latest tick, and the way he
-- faces (radians, the rig's): x, y, yaw. The match's own, and nothing else.
function M.place(S, i, part)
	local c = S.men[i]
	local v = 1 - (part or 1) -- (at the tick itself, exactly the match's place)
	return c.x - (c.x - c.px) * v, c.y - (c.y - c.py) * v, c.yaw
end

--- The ball then, as the match has it: its middle x, y, z and its turn (a quaternion x, y, z, w).
-- A part of the way through a tick it is turned back from the tick's own turn by the turning
-- the match had for it over that tick, so it turns evenly however slowly it is shown.
function M.ball(S, part)
	local b = S.ball
	local u = part or 1
	local q, pq = b.q, b.pq
	local wx, wy, wz = b.wx, b.wy, b.wz
	local w = sqrt(wx * wx + wy * wy + wz * wz)
	local h = -w * (1 - u) / M.ticks / 2
	if w > 1e-6 and h ~= 0 then
		local s = sin(h) / w
		local ax, ay, az, aw = wx * s, wy * s, wz * s, cos(h)
		local x, y, z, qw = q[1], q[2], q[3], q[4]
		pq[1] = aw * x + ax * qw + ay * z - az * y
		pq[2] = aw * y - ax * z + ay * qw + az * x
		pq[3] = aw * z + ax * y - ay * x + az * qw
		pq[4] = aw * qw - ax * x - ay * y - az * z
		q = pq
	end
	return b.px + (b.x - b.px) * u, b.py + (b.y - b.py) * u, b.pz + (b.z - b.pz) * u, q
end

--- How the ball is turning, as the match has it: about this world's x, y and up, radians to
-- one of the match's own seconds
function M.ball_turning(S)
	local b = S.ball
	return b.wx, b.wy, b.wz
end

--- How fast the ball is going over the grass (m/s here): for a camera to look ahead by
function M.ball_pace(S)
	return S.ball.vx, S.ball.vy
end

--- His pose then, for doll/rig.lua (its root is placed: show it with ground = false)
function M.pose(S, i, part)
	return body.pose(S, i, part or 1)
end

--- How upright he is then: 1 on his feet, 0 laid flat on the grass
function M.upright(S, i, part)
	return body.upright(S, i, part or 1)
end

--- The man the pad drives (his index), or nil
function M.driven(S)
	if S.about then
		return nil -- (the kick-about's one man is the only one there is: no ring to tell him by)
	end
	local c = S.human and S.st.control and S.st.control[1]
	local id = c and c.player
	return (id and id > 0) and id or nil
end

--- The man with the ball at his feet or in his hands, or the nearest to it within reach
-- (m here), or nil: whose picture a ball is drawn in (play/gameview.lua)
function M.nearest(S, reach)
	local g = S.st.ball
	local id = (g.owner or 0) > 0 and g.owner or ((g.held_by or 0) > 0 and g.held_by or nil)
	if id and S.men[id] then
		return id
	end
	local b, best, at = S.ball, reach * reach, nil
	for i, c in ipairs(S.men) do
		local d = (c.x - b.x) ^ 2 + (c.y - b.y) ^ 2
		if d < best then
			best, at = d, i
		end
	end
	return at
end

--- 1 or 2 (home or away): man i's side; and whether he is its keeper. (In the kick-about,
-- shooting at the near goal, the man who shoots is the away side's: WHICH GOAL.)
function M.side(S, i)
	local p = S.st.players[i]
	local side = p.team
	if M.down(S) then
		side = 3 - side
	end
	return side, p.role == "keeper"
end

--- The pitch's half length and half width, and each goal's frame, here: { y = its line,
-- away = -1 or 1 (the way out of the pitch along y), post = the half width between the
-- posts' middles, top = the bar's middle, depth, radius }
function M.pitch(S)
	local g, k = S.st.geom, S.k
	local goals = {}
	for i, G in ipairs(g.goals) do
		goals[i] = { y = -k * G.line_x, away = -G.side, post = k * g.post_y, top = k * g.top, depth = k * g.goal_depth, radius = k * g.post_radius }
	end
	return k * g.half_length, k * g.half_width, goals
end

--- The pitch's lines here, as render/ground.fp takes them: four of four numbers each
-- (half its length, half its width, half a line's width; the penalty area's depth and half
-- width, the goal area's; the spot from the goal line, the arc's radius, the centre
-- circle's, the ovals' share along; the goal's half width and depth, the corner arc's radius)
function M.lines(S)
	local P, k = S.st.cfg.pitch, S.k
	return { P.length / 2 * k, P.width / 2 * k, P.line_width / 2 * k },
		{ P.penalty_area_depth * k, P.penalty_area_width / 2 * k, P.goal_area_depth * k, P.goal_area_width / 2 * k },
		{ P.penalty_spot * k, P.penalty_arc_radius * k, P.centre_circle_radius * k, P.oval_along },
		{ P.goal_width / 2 * k, S.st.geom.goal_depth * k, P.corner_arc_radius * k } -- (the net's depth as the match has it: never less than three of its ball's radii)
end

--- The score and the clock, for the name bar: "2 - 1   37'"
function M.label(S)
	if S.about then
		return ("GOALS  %d"):format(S.st.stats.goals) -- (the kick-about has no clock and no other side)
	end
	local s, c = S.st.fixture.score, S.m:clock()
	local when = ("%d'"):format(c.minute or 0)
	if c.finished then
		when = "FULL TIME"
	elseif c.phase == "half_time" then
		when = "HALF TIME"
	elseif (c.stoppage or 0) > 0 then
		when = ("%d+%d'"):format((c.half or 1) * 45, c.stoppage)
	end
	return ("%d - %d   %s"):format(s[1], s[2], when)
end

--- The ticks from a goal to the match setting the ball down again, at the soonest
function M.goal_wait(S)
	local c = S.st.cfg
	return (S.about and c.sandbox or c.fixture).goal_reset_ticks
end

--- Is it over?
function M.finished(S)
	return not S.about and S.m:clock().finished == true
end

return M
