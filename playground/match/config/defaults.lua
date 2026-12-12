-- match/config/defaults.lua
-- Every tuning and format value of the match simulation, as one plain table.
-- The sim never requires this file: a merged copy is passed to world.new and
-- lives in state.cfg, where the debug overlay can tune it between steps.
--
-- Units: metres (m), seconds (s), metres per second (m/s), ticks (1 tick =
-- 1/sim.hz s). "0..1" marks a plain fraction. Directions are indices 1..8
-- (1 = +x, counting toward +y; see match/sim/trig.lua).
-- Coordinates: origin at the centre spot, +x toward the goal the sandbox
-- keeper defends, y across the pitch, z up from the grass.

return {

	sim = {
		hz = 60, -- fixed simulation steps per second
		seed = 20261121, -- default PRNG seed (any non-negative integer below 2^32)
		slots = 4, -- number of input slots read each step
	},

	pitch = {
		-- An even world (plan 10): 1 m is the same across the pitch and along
		-- it, in the sim and on screen. The fake perspective of the drawn
		-- pitch lives only in the markings below, which are laid out
		-- flattened along the pitch: every distance along it is 0.75 of real
		-- football and the circle and arcs are ovals. Widths across are real.
		-- What is drawn is exactly this geometry.
		length = 90.0, -- m, goal line to goal line (along x). 0.75 of the 120 m pitch plan 08 drew squashed, so it looks the same
		width = 68.0, -- m, touchline to touchline (along y)
		-- The goal is bigger than a real one (7.32 x 2.44 m), the owner's
		-- choice (plan 08), and drawn exactly this size and shape.
		goal_width = 11.0, -- m, between the inner faces of the posts
		bar_height = 3.17, -- m, grass to the underside of the crossbar
		goal_depth = 0.9, -- m, goal line to the back net (plan 36, from the owner's drawing: the goal is "a small rectangular physical box"; 1.5 in plan 34, 2.3 in plan 33, 1.425 before). UP: a deeper goal. DOWN: shallower (never under three ball radii)
		post_radius = 0.18, -- m, posts and bar are round, 36 cm across: two thirds of the ball, so the frame reads at any zoom (plan 32; was 0.06, a real 12 cm post beside a ball two and a half times real size). They grow outward: the inner faces stay goal_width apart and the underside of the bar stays bar_height up. UP: a chunkier frame, more shots come back off it
		-- The poles behind a net goal that hold up the back of its roof (plan
		-- 36, from the owner's drawing). Real objects: the ball and players
		-- hit them. They are drawn exactly here, and the owner drew the two
		-- ends differently, so each end has its own numbers: _1 is the -x
		-- goal (the bottom of the screen), _2 the +x goal (the top).
		pole_out = 0.9, -- m, how far outside each post (its middle) a pole stands
		pole_radius = 0.0375, -- m, a pole is round, 7.5 cm across. 0 = no poles
		pole_back_1 = 1.5, -- m behind the goal line, the -x goal's poles
		pole_height_1 = 5.06, -- m tall
		pole_back_2 = 0.75, -- m behind the goal line, the +x goal's poles
		pole_height_2 = 4.61, -- m tall
		margin = 5.0, -- m, run-off beyond the lines out to the walls (see walls)
		-- markings (drawing only, except line_width). Distances along the pitch
		-- are 0.75 of real football; widths across are real.
		line_width = 0.12, -- m. Also the sim's: the whole ball must clear the outer edge of the goal line (half of this beyond its middle) to score
		penalty_area_depth = 12.375, -- m, from the goal line (16.5 x 0.75)
		penalty_area_width = 40.32, -- m
		goal_area_depth = 4.125, -- m, from the goal line (5.5 x 0.75)
		goal_area_width = 18.32, -- m
		penalty_spot = 8.25, -- m, from the goal line (11 x 0.75)
		penalty_arc_radius = 9.15, -- m across the pitch, around the penalty spot (along it: x oval_along)
		centre_circle_radius = 9.15, -- m across the pitch (along it: x oval_along)
		corner_arc_radius = 1.0, -- m across the pitch (along it: x oval_along)
		oval_along = 0.75, -- the centre circle, penalty arcs and corner arcs are ovals: their radius along the pitch is this share of the one across. DOWN: flatter ovals. 1 = round.
	},

	ball = {
		radius = 0.27, -- m. Bigger than a real ball (0.11): sized to the owner's sprite reference (_requirements/sprite.PNG), where the ball is drawn this big against the player. Drawn = collision, so this is the real ball. [size trial, 22 Nov 2026: was 0.175]
		gravity = 25.0, -- [reference baseline, 23 Nov 2026 (plan 21): was 9.81] m/s^2, downward: the ball's weight. 25 (about two and a half times real gravity): in the owner's reference clips a ball that has landed comes back down that fast (a first bounce 0.6 s long and about 1.2 m high); with real gravity every bounce and lob hung in the air ("too floaty, like it weighs nothing"). A shot's own height is not left to this at all (kick.shot_climb_ticks). UP: bounces and lobs are lower and over sooner. DOWN: they hang.
		air_drag = 0.005, -- [reference baseline, 23 Nov 2026 (plan 21): was 0.012] 1/m, quadratic drag: decel = air_drag * speed^2 (0 = none). 0.005: the four reference shots of plan 21 barely slow in the air (about 34 m/s to 31.5 in 0.55 s, which is 0.004); the first clip was read as losing more (0.012), less surely. UP: a struck ball loses more of its pace before it lands.
		max_speed = 60.0, -- m/s, hard safety clamp far above any real kick
		-- bouncing on the grass
		bounce_restitution = 0.65, -- [reference baseline, 23 Nov 2026 (plan 21): was 0.6] 0..1, vertical speed kept by a bounce. 0.65 with gravity 25: each bounce is about two thirds as long as the one before, as in the first reference clip (0.6 s, then 0.4 s). UP: higher, longer bounces.
		bounce_friction = 1.0, -- [shot trial, 22 Nov 2026: was 0.35] (1.0: a power kick loses about a third of its pace each time it lands, comes down three times and is dead about two and a half seconds after the strike, as in the owner's reference clip) grass friction coefficient: horizontal speed lost = this * (1 + restitution) * impact speed
		bounce_grip_max = 0.4, -- 0..1, most horizontal speed one bounce can remove
		bounce_stop_speed = 1.3, -- [shot trial, 22 Nov 2026: was 0.7] (1.3: the power kick's fourth small hop stays down) m/s, a rebound slower than this stays down (ends micro-bounces)
		bounce_spin_loss = 0.3, -- 0..1, fraction of spin lost per bounce
		-- rolling on the grass: decel = roll_decel + roll_drag * speed. Almost all
		-- constant (plan 05): a rolled ball's speed falls in a straight line and it
		-- stops cleanly, a pass in about 2 s, with no long slow crawl at the end.
		roll_decel = 10.0, -- m/s^2, constant part. UP: every rolled ball dies sooner and shorter. DOWN: balls run on further.
		roll_drag = 0.05, -- 1/s, speed-proportional part (fast balls slow a little sooner). UP: fast balls lose more early and the end of the roll gets slower and longer.
		rest_speed = 0.08, -- m/s, a rolling ball slower than this stops dead
		-- spin and curl. spin is in rad/s about the vertical axis; positive spin
		-- bends the ball to the LEFT of its travel (toward (-vy, vx)).
		spin_decay = 8.0, -- [shot trial, 22 Nov 2026: was 0.5] (8: the spin is all but gone a third of a second after the strike, so a curled kick bends early and then runs straight; at 0.5 it went on bending all the way and a fully held curl ended up travelling sideways) 1/s, spin lost per second in the air
		spin_decay_ground = 8.0, -- [shot trial, 22 Nov 2026: was 3.0] (kept no lower than the air's, so a rolled pass bends about as it did) 1/s, spin lost per second while rolling
		curl_strength = 0.05, -- [shot trial, 22 Nov 2026: was 0.016] (0.05 with spin_decay 8: a fully held curl swings a power kick about 37 degrees off its line, nearly all of it in the first 0.3 s, and then it goes straight: struck in line with one post, four player lengths outside the penalty area, it comes in just inside the other post. What follows describes the long steady arc of before the trial.) 1/rad: sideways accel (m/s^2) = curl_strength * spin (rad/s) * horizontal speed (m/s). This is the curl itself: the spin bends the ball at a steady rate for the whole flight, so the path is an arc and most of the bend comes late. 0.016 (the owner, 22 Nov 2026: 0.009 "isn't moving the ball enough"; this is the most curl any player will have, lesser players get a share of it). 0.009 was plan 12 (a turn of about 3.5 degrees every 0.1 s; 0.016 is about 5.5), the owner: plan 10's curl "feels less like curl and more just like a change of direction"; it was 0.002 with aftertouch.curl_turn 0.63 doing the bending): a fully curled power shot turns about 3.5 degrees every 0.1 s all the way. UP: a bigger arc. DOWN: straighter.
		lift_decay = 1.5, -- 1/s, how fast a struck ball's lift fades while it flies (a punt has it: kick.punt_lift; nothing has lift while that is 0). UP: the lift is gone sooner, so a rising kick levels off early and drops more steeply. DOWN: it is carried for longer.
		curl_ground_factor = 0.5, -- 0..1, share of the curl that still acts on a rolling ball
		max_spin = 120.0, -- rad/s, clamp
		-- THE BALL'S TURNING (match/sim/turn.lua, 10 Dec 2026; the owner: "the ball spin throughout the game, it's very basic right now. needs a from scratch rebuild"). How the ball is seen to turn: all of
		-- it is worked out from what the ball does, and none of it moves the ball. Rates are rad/s of the match's own time (it is played at 1.75 times that: 36 here is ten turns a second to the eye).
		turn_grip = 180.0, -- rad/s each second: how fast the grass brings a sliding ball's turning to rolling. 180: a tap struck at 26 m/s (rolling is 68 rad/s) skids for about a quarter of a second and then rolls. UP: it rolls sooner. DOWN: it skids further.
		turn_feet = 3.0, -- times turn_grip: how much faster the turning of a ball at a man's feet closes on rolling (his touches turn it as well as the grass: as he turns with it, it rolls his new way within a few ticks).
		turn_skid = 0.25, -- 0..1, the share of rolling a ball struck along the grass leaves the foot with (struck through its middle it has hardly any: the grass gives it the rest, turn_grip).
		turn_loft = 1.0, -- backspin of a lofted ball: this times its climbing speed over its radius, rad/s. 1.0: a ball that leaves climbing at 10 m/s turns back at 26. UP: lofted balls spin back more.
		turn_plan = 14.0, -- rad/s, the backspin of a shot on a flight plan (a driven ball: a little under four turns a second to the eye).
		turn_chip = 34.0, -- rad/s, the backspin of the chip (plan 67): a lot, as a chip has.
		turn_dip = 30.0, -- rad/s, the topspin of a dipping free kick (plan 69), from the strike on.
		turn_head = 0.3, -- 0..1, a header has this share of the spin a kick like it would.
		turn_bend = 40.0, -- rad/s of spin about the upright for each rad/s the ball's line turns (a kicker's curl, a free kick's bend), and of backspin for each m/s^2 of lift over its speed. UP: a ball that bends a little spins more.
		turn_max = 45.0, -- rad/s, the most spin a strike, a bend or lift gives it (12 turns a second to the eye). Rolling is not held to this.
		turn_ease = 15.0, -- 1/s, how fast it gets up to the spin its bend or its lift says.
		turn_air = 0.25, -- 1/s, the share of its spin a ball in the air loses each second (a ball keeps its spin through a flight).
		turn_ground = 2.5, -- 1/s, and
		turn_scrub = 20.0, -- rad/s each second: how the grass rubs off a ball's spin about the upright.
		turn_bounce = 0.8, -- 0..1, how far toward rolling a bounce takes its turning (at the pace it leaves with): a ball that lands spinning back leaves rolling forward.
		turn_knock = 0.5, -- 0..1, the same for a post, the bar, a wall, a net from outside, a keeper's hands or a body: toward rolling over what it met.
		turn_twist = 0.7, -- 0..1, the share of its spin about the line of such a knock it keeps.
		turn_net = 12.0, -- 1/s, how fast a net's pocket takes its turning to
		turn_net_roll = 0.7, -- 0..1, this share of rolling over the panel it lies in, as it slides down it.
		turn_juggle = 7.0, -- rad/s, the backspin a touch of his keepie-uppies gives it (dribble.lua KEEPIE-UPPIES). UP: it spins back faster off his foot.
		turn_hold = 25.0, -- 1/s, how fast it stops turning in a keeper's hands.
		-- goal frame, net and contact handling
		post_restitution = 0.6, -- 0..1, bounce off posts and bar
		post_friction = 0.1, -- 0..1, sliding speed lost on a post/bar hit
		bar_in_pace = 1.1, -- IN OFF THE BAR (plan 37). A ball that meets the bar from below on its way toward the goal, and would go down and in, is driven into the grass just over the line at this many times the speed it arrived with, then bounces up into the net. 1 = it loses no pace. UP: it picks pace up, slams down harder and bounces higher. 0 = off: the bar is ordinary woodwork (post_restitution, post_friction) and the ball goes in limp
		bar_in_land = 0.15, -- m beyond the goal line: where the middle of that ball meets the grass. Small = it bounces on the line and goes up into the roof of the net. UP: it lands deeper in the goal and its bounce meets the back net lower down; from about 0.4 it reaches the back net before it has bounced
		net_restitution = 0, -- 0..1, share of its pace INTO the net a ball comes back out with (plan 34; was 0.08, which sent a shot hopping most of the way back to the line). 0 = the net takes all of it: the ball stops there and falls to the grass at its foot. UP: it springs back out of the net
		net_friction = 0.2, -- [later the same day: 0.2, the net now holds it along itself all the while it is in the pocket (net_pull); was 0.4] [the owner, 10 Dec 2026, of a ball that "just drops dead as it hits the net": 0.4, and the rest of that pace goes while it is in the pocket, net_drag; was 0.85] 0..1, share of its pace ALONG the net lost when it meets it (plan 34; was 0.6). UP: an angled shot stops where it strikes and drops straight down. DOWN: it slides on along the net as it falls
		net_lift = 0.08, -- [the same day: 0.08, it rides up a little as it goes in and then lies in the net on its way down; was 0.25, which threw a full shot up into the roof] THE BALL CLIMBS THE NET (plan 38). Share of its pace INTO the back or a side of the net that a ball leaves with as rise up the net. 0.25: a full shot goes up into the top corner, where the top goal shows all of it above the bar, hangs and drops; a rolled pass barely lifts. UP: softer shots reach the top too. DOWN: it stays lower, behind the bar. 0 = off: the net is dead and the ball falls where it struck
		-- THE NET BULGES (plan 40, a spike). From inside the goal the net is soft: the ball goes on into it, the net stops it and carries it back, and the dent settles.
		net_give = 0.75, -- [the same day: 0.75, a deeper, softer pocket; was 0.5] [owner, 24 Nov 2026, by playing: 0.5; was 0.7] m. How far out a shot arriving at net_give_speed pushes the net before it is stopped; a slower ball in proportion. UP: a deeper bulge. DOWN: a tighter net. 0 = off: the net is the dead wall it was
		net_give_speed = 30, -- m/s, the pace net_give is for
		net_give_max = 1.0, -- m, the furthest the net can ever be pushed (never less than net_give)
		net_return = 3, -- [the same day: 3, the net eases it back; was 7, which had the net flat again before the ball had begun to fall] How quickly the net brings the ball back once it has stopped it (the pace of a spring: about 1.6 / this many seconds to get it back). UP: it snaps back. DOWN: the bulge hangs there
		net_wobble = 0.7, -- [owner, 24 Nov 2026: 0.7; was 0.6] 0..1. How springy the net is as it comes back and settles. 0 = it comes back and stops dead; UP: it swings in past where it hangs and back a few times before it is still
		net_wobble_hz = 2.2, -- swings a second once it has let go of the ball
		net_sag = 0.3, -- m. THE BALL LIES IN THE NET ON ITS WAY DOWN (the owner, 10 Dec 2026): a back or side net is slack, so while the ball is off the grass the net brings it back only this far from where the panel hangs (never deeper than the strike pushed it), and it slides down the net in that pocket. UP: a deeper pocket on the way down. 0 = the net brings it right back and lets go: it falls free beside a flat net
		net_sag_height = 1.2, -- m. Over this last part of its fall the pocket closes, so the ball comes to the grass where the panel hangs. UP: it closes earlier and more gently
		net_drag = 5, -- a second. IT RUBS DOWN THE NET: this share of its pace down the net goes each second (three times this going up it; across the net it is net_pull and net_slip that slow it). A ball slides down the net slower than it would fall (to about gravity / this, 5 m/s). UP: stickier. 0 = it only loses pace as it meets the net (net_friction)
		net_drag_up = 9, -- (this repo's) times net_drag, going UP the net: a rising shot is held where it goes in (at 3, as it was, a steep one climbed 0.65 m up the back net and an ordinary one 0.2 m; the owner, 12 Dec 2026, wanted the net to hold it). UP: it stops climbing sooner.
		net_pull = 7, -- [7, with net_slip 16, since the owner's second word on it, 10 Dec 2026: "the ball still seems to hit an imaginary blocker of some sort in the net". At 4 and 3 the net was a spring that stiffened: the ball lost its pace across the net at an even rate right down to nothing and stopped short, as at something in its way. At these it is the rub of a net that slips: it loses most of that pace early and eases to rest, about as far across as before] a second (the swing's rate). THE NET HAS HOLD OF IT ALONG ITSELF (the owner, 10 Dec 2026: "in a real net it would take into account the angle of the ball as it arrives and move accordingly across the net"): a ball going on across the net carries the piece of net that has hold of it, and the net pulls it back this hard for each metre it is carried (this, squared, m/s^2). UP: it is stopped sooner and swings back harder. 0 = the net does not hold it across: it runs on to the corner
		net_slip = 16, -- [16 since the same day, see net_pull: at 2 * net_pull and over, nothing swings back at all, and the ball eases to rest] a second. It rolls on through the net: the piece that has hold of it creeps after it at this share of how far it is carried, each second. With net_pull it sets how far across an angled shot ends up: its pace along the net * net_slip / net_pull^2 (a shot arriving at 10 m/s along the net runs out about 2.5 m, swings back and ends about 1.9 m across). UP: it runs further across and swings back less. 0 = it swings back to where it struck
		net_recoil = 0.12, -- 0..1. IT IS STOPPED, NOT SENT BACK (the owner's replay note of 10 Dec 2026, of an angled goal that ran 3.9 m across the net and came 1.3 m back at 3.6 m/s: "the ball seemed to hit an imaginary wall when moving through the net ... it suddenly moves back right again for no reason"): the share of net_pull's pull the net still has once the ball has stopped along it. The net slows a ball going on across it with all of its pull, and then only eases it back. UP: it swings back further and faster. 1 = as it was, a spring both ways. 0 = it stays where it stopped
		net_grip = 1.0, -- The most the net can take from a ball's pace ALONG it, as a multiple of its pace INTO it (net_friction is the share it takes when it can). So a ball that only brushes a panel on its way past keeps going: after in off the bar the bounce brushes the back net and still goes up into the roof. UP: a brush stops it more. DOWN: glancing balls slide on along the net
		net_release_keep = 0, -- [owner, 24 Nov 2026: "the ball needs to settle slightly deeper behind the line / into the net"; was 0.15, which let it drift back toward the line] 0..1. Where the panel hangs the net lets go of the ball: this share of the pace it was bringing it back at is all the ball keeps. 0 = it drops straight down at the foot of the net. UP: it comes back out toward the line
		contact_event_speed = 0.5, -- m/s, slower contacts make no post/net/wall event
		sweep_step = 0.05, -- m, longest move between collision checks near a goal (never more than radius / 2 is used)
	},

	walls = {
		-- Invisible walls pitch.margin outside the lines keep the ball playable
		-- (kick-about). A mode with touchlines switches them off.
		active = 1, -- 1 = the ball bounces off the walls; 0 = no walls for the ball
		restitution = 0.5, -- 0..1, bounce off the walls
		friction = 0.2, -- 0..1, sliding speed lost on a wall hit
	},

	ends = {
		-- What stands at each end of the pitch, by goal index: goal 1 is the -x
		-- end (bottom of the screen), goal 2 the +x end (top).
		--   0 = a goal with posts, bar and net, with run-off behind it out to
		--       the walls above;
		--   1 = a WALL standing on the goal line with the goal painted on it.
		--       The ball comes straight back off the wall. It is a goal when
		--       the ball strikes the wall with its centre inside the painted
		--       frame (between the middles of the painted posts, below the
		--       middle of the painted bar: pitch.goal_width, bar_height and
		--       post_radius place the paint). There is no woodwork and no net.
		--   2 = an iron RAILING on the goal line, up to the crossbar height. The
		--       goal is two real posts in it with the top rail between them as
		--       the bar. The ball comes back off the bars; it is a goal when it
		--       strikes the bars between the posts below the bar. A ball over
		--       the railing is out.
		kind_1 = 0, -- the -x end (bottom of the screen)
		kind_2 = 0, -- the +x end (top of the screen)
		wall_height = 10.0, -- m, height of an end wall. A ball that clears it is out and respawns.
		wall_restitution = 0.65, -- 0..1, how much of its speed into the wall the ball keeps coming back off it. UP: livelier rebounds off the brick. DOWN: deader.
		wall_friction = 0.15, -- 0..1, sliding speed (along the wall and up it) lost in the hit. UP: glancing balls are slowed more.
		wall_spin_loss = 0.5, -- 0..1, share of the ball's spin the wall takes off it. UP: a curled ball comes back straighter.
		-- railing end (kind 2): iron bars on the goal line up to the top rail
		-- (the crossbar height); its goal posts and top rail are round bars and
		-- play like posts (ball.post_restitution, post_friction)
		rail_restitution = 0.4, -- 0..1, how much of its speed into the railing the ball keeps coming back off the bars. UP: livelier. DOWN: the railing swallows it.
		rail_friction = 0.3, -- 0..1, sliding speed lost against the bars. UP: glancing balls are slowed more.
		rail_spin_loss = 0.6, -- 0..1, share of the ball's spin the bars take off it.
		-- a goal at a wall or railing end: so a goal is plain to see, the ball
		-- drops dead off the paint or the bars instead of coming back
		goal_keep = 0.0, -- 0..1, share of its rebound a ball that scores keeps (out from the end, along it, and any rise). 0 = it stops dead against the end and falls straight down at the foot of it. UP: it comes back out further. 1 = it bounces back like any other ball.
	},

	player = {
		-- One pace only: the moment the stick is pushed he is at top_speed, from
		-- standing and through every turn. There is no acceleration and no speed
		-- lost in a turn, by the owner's rule; do not add knobs for either.
		pace_1 = 0.7391304347826086, -- share of top_speed a player rated 1 for pace runs at (10.8 m/s). UP: the slowest player is quicker
		pace_5 = 0.8695652173913043, -- share of top_speed a player rated 5 runs at: exactly 12.7 m/s, the pace the game was tuned with before there were ratings (plan 10: the owner's reference clip, whose player runs about 12.6 m/s across and 12.9 m/s up the pitch). Straight lines from a 1 to a 5 and from a 5 to a 10. UP: the middling player is quicker
		top_speed = 14.605, -- m/s, what a player rated 10 for pace runs at; every lower rating is a share of it (the owner, 28 Nov 2026: "make 10 the base ... anything below 10 is a subset of that"; pace_5 and pace_1 below). Any stick deflection means flat out. A 5 runs at 12.7 (plan 10): the owner's reference clip, whose player runs about 12.6 m/s across and 12.9 m/s up the pitch in its even metres (it was 8)
		decel = 63.5, -- m/s^2 when the stick is released (0.2 s to a stop from top_speed; 40 before plan 10, which was 0.2 s at 8 m/s)
		body_radius = 0.47, -- m [size trial, 22 Nov 2026: was 0.35]
		body_height = 2.4, -- m, a ball whose bottom is above this clears the player [size trial, 22 Nov 2026: was 1.8]
		stick_deadzone = 0.25, -- 0..1, stick length at or below this is neutral
		weave_width = 10, -- m from one side of the aeroplane's S to the other on his run back to halfway after a goal (plan 42): he swings half this toward the middle, all of it across, half back, then runs straight. 0 = he runs straight back
		weave_straight = 7.5, -- m of straight running at each of the S's two bends. 0 = sharp corners; higher = rounder, longer bends
	},

	dribble = {
		-- Close control: a player OWNS the ball or he does not (see
		-- match/sim/dribble.lua). All lengths are measured from the middle of
		-- the player. Nothing here is random. Each comment says what you feel
		-- when the number goes UP; down is the opposite.

		-- picking the ball up
		gather_radius = 1.35, -- m. How near he must get to a free ball for it to become his, from any side. UP: he collects balls from further away, it feels more magnetic. DOWN: he has to run right onto it. It is never smaller than his body (player.body_radius + ball.radius, 0.525 m): a ball he can gather is his the moment it reaches him, it never bounces off him instead. [size trial, 22 Nov 2026: was 1.0]
		gather_height = 0.65, -- m. A ball whose underside is higher than this cannot be gathered (it hits his body or goes over him). UP: he kills bouncing balls out of the air. DOWN: he has to wait for it to drop. [size trial, 22 Nov 2026: was 0.5]
		settle_ticks = 6, -- ticks a gathered ball takes to come to his feet in front of him. UP: a slower, softer first touch you can see. DOWN: it snaps to his feet (1 = at once).

		-- running with it
		carry_distance = 0.86, -- (0.86 in this repo, for its footballer: football-game's 0.3 is inside his boots. The playground's kicking carries it 0.27 of its metres ahead, 0.73 here, and the match's ball here is 0.38 m, play/match.lua BALL, which wants 0.11 more: it must stay over body_radius + that ball's radius, 0.85.) m ahead of him: the closest the ball comes while he runs, and where it rests when he stands. UP: he carries it further from his body. DOWN: tighter to his toes. What football-game said of its own 0.3: (0.3 since plan 91, was 0.54: the owner, 2 Dec 2026, "the ball much closer to the players feet", and after playing it, "this is so much better, klets make it offical". The full model, sticky 0, was built and is tested at 0.54 and is NOT sound this close: a ball run into a post can come back through him, and turn_reach_135 no longer sits inside the band. Re-work it before sticky 0 is ever shipped.) m ahead of him: the closest the ball comes while he runs, and where it rests when he stands. UP: he carries it further from his body. DOWN: tighter to his toes. [size trial, 22 Nov 2026: was 0.5]
		push_distance = 0.33, -- m further ahead that each touch knocks it before he catches it up. The band and the touch rhythm (about 2.4 touches a second) come from this and the grass, not from his pace: plan 10 measured the same at 12.7 m/s as at 8. UP: bigger, rarer touches, the ball runs away from him more, it rolls on faster when he lets go, and fewer sharp turns come off (see turn_reach). DOWN: little pitter-patter touches, close to glued. [size trial, 22 Nov 2026: was 0.25]

		-- turning. The ball runs between carry_distance and carry_distance +
		-- push_distance ahead of him (0.5 to 0.75 m with the values above). A
		-- turn is kept if, when the stick moves, the ball is no further ahead
		-- than the reach for that size of turn. So: a reach ABOVE the far end
		-- keeps every such turn, BELOW the near end loses every one, and in
		-- between it comes off only while the ball is close in its rhythm.
		-- UP always means that turn comes off more often.
		turn_reach_45 = 1.35, -- m. 45 degree turn. 1.0 = always kept. [size trial, 22 Nov 2026: was 1.0]
		turn_reach_90 = 1.35, -- m. 90 degree turn. 1.0 = always kept. [size trial, 22 Nov 2026: was 1.0]
		turn_reach_135 = 0.7, -- m. 135 degree turn. 0.6 = kept only while the ball is close to his feet, just before and just after a touch (about a quarter of the time). [size trial, 22 Nov 2026: was 0.6]
		turn_reach_180 = 0.0, -- m. Straight back the way he came. 0 = always lost.
		turn_control_spread = 0.5, -- how much the dribbling attribute stretches the four reaches: a rating of 5 is exactly the reaches above, a 1 has them times 1 - this / 2, a 10 times 1 + this / 2. UP: good and bad players turn more differently. 0 = everybody turns the same.
		turn_drag_ticks = 5, -- ticks a kept turn takes to bring the ball round in front of him again. UP: the ball swings round slowly behind the turn. DOWN: it whips round with him. (A second turn made while it is still coming round always counts with the first.)
		turn_window_ticks = 8, -- ticks. Turns made this close together count as ONE turn from where he started, so rolling the stick round through the diagonals cannot sneak a 180. UP: he must wait longer between turns for them to be judged one by one. DOWN: quick double turns get away with more.

		-- letting go and losing it
		release_on_stop = 1, -- 1 = letting go of the stick lets go of the ball: he pulls up, it rolls on. 0 = the ball stops with him.
		stop_grace_ticks = 3, -- ticks the stick must stay let go before that counts as stopping. UP: more forgiving of a stick that passes through the middle on a turn, slower to release. 0 = at once.
		regather_lockout_ticks = 20, -- ticks after losing or letting go of the ball before he can gather any ball again. UP: a lost ball really is lost, he cannot snatch it straight back. DOWN: he is on it again almost at once.
		lose_radius = 2.65, -- m. If the ball ever gets further from him than this it is no longer his. UP: he keeps a ball that has got away from him for longer. Keep it above gather_radius. [size trial, 22 Nov 2026: was 2.0]
		pivot = 1, -- (plan 91; only with sticky 1) 1 = when he turns from standing, the ball stays where it lies and he steps round it to stand behind it for his new facing; 2 = the same on every turn, running too; 0 = as before: he turns on the spot and the ball swings round to the front of him
		prod = 1, -- (this repo's; sticky only) 1 = THE PROD (match/sim/dribble.lua): running with the sticky ball he prods it on, once a stride, and catches it up; it is still pinned to him in every other way. 0 = the ball is dead on the carry spot, as football-game ships it.
		prod_distance = 0.1, -- [10 Dec 2026: was 0.38, the playground's kicking's 0.14 of its metres. The owner, since the men were sped up: "the knock ahead looks odd. maybe it should be such a small knock ahead it's not actually noticeable"; of 0.1, 0.19, 0.38 and none on a phone: "SMALL is best"] m further ahead of the carry spot that each prod knocks the ball. UP: bigger touches, the ball gets further from him. DOWN: closer to glued. 0 = no prod.
		prod_stride = 11.1, -- [the owner, 10 Dec 2026, of the men running since they were sped up: "the leg and arm movement ... happen far too frequently"; of five rhythms tried on a phone, "4 A SEC is best"; was 5.67, eight steps a second] m, the ground the two steps of his run cover: four steps a second at 12.7 m/s as the match is played (1.75 times its own clock). His legs are drawn by it (play/match_pose.lua). UP: slower legs at the same pace (football-game's own figure for its sprites was 5.7). The prods are this far apart. A view must run his legs by state.players[i].stride for a boot to be at the ball when it is touched.
		juggle = 1, -- (this repo's; sticky only) 1 = KEEPIE-UPPIES (match/sim/dribble.lua): a person's man stood with a ball that was in play flicks it up and keeps it up, feet, knees and head, until the stick or his button. 0 = it stays dead at his feet.
		steer_radius = 3.0, -- (this repo's; sticky only) m. HE IS RUN ONTO IT (match/sim/dribble.lua; the owner, 10 Dec 2026: "let the computer control my player briefly and move them in line with the ball", then "this is working really nicely. 3m is good"): a person's man with a loose ball this near his centre is run straight at it while his stick is pushed (inside gather_radius, with it let go too), and has it only at his feet. UP: he is helped to balls further off. 0, or no more than gather_radius: off, the gather as it was. FOR LATER (the owner: "keep this up our sleeve for different levels, eg on amateur mode we might increase it to 5m. and on world class we might reduce it further"): the number a difficulty level would change; 2.2, 4 and 5 were also tried on a phone.
		steer_cpu = 1, -- (this repo's; sticky only, the team match) 1 = THE COMPUTER'S MEN TOO (match/sim/dribble.lua; the owner, 12 Dec 2026: "if ball moves even slightly unnaturally I will reject it"): a man the computer runs has a free ball only at his feet, is run straight at one within gather_radius of him, and his foot brings it round (steer_touch_ticks), as a person's man. 0 = the gather as it was: his from gather_radius at any angle and put on his carry spot at once, a skip of up to two metres
		catch_up = 1, -- (this repo's; sticky only, the team match) 1 = IT CATCHES HIM UP (match/sim/dribble.lua; the owner, 12 Dec 2026: "the ball has to stay moving in a natural direction ... if ball moves even slightly unnaturally I will reject it"): a free ball gaining on a running man the computer runs is not his until it is level with his carry spot, where his foot brings it round (steer_touch_ticks): it rolls up to his feet and slows there. 0 = the gather as it was: his from gather_radius behind him and put on his carry spot at once, a skip of up to two metres
		steer_touch_step = 0.35, -- (this repo's) m: the most his foot brings the ball round in its first tick, the longest (more ticks than steer_touch_ticks for a ball further from his feet: the owner, 12 Dec 2026, of a ball taken on the body skipping to the feet). 0 = steer_touch_ticks always.
		steer_touch_ticks = 6, -- ticks his foot takes to bring the ball he has run onto round to the carry spot of the way his stick points. UP: a slower first touch. 1 = at once.
		juggle_after = 105, -- [the owner, 10 Dec 2026: "it needs to happen on a delay. it will be very rare in a game - maybe after 3 seconds of not moving", then "reduce the wait time to 2 seconds", and 11 Dec: "can we reduce keepie uppies wait to 1 second"; was 55, then 315, then 210] ticks he stands with it dead at his feet before he flicks it up: one second as the match is played (1.75 times its clock). UP: he waits longer.
		juggle_volley = 0.5, -- m, the ball's underside as his button volleys a ball he was keeping up that was above his waist at the press: he lets it drop to here (match/sim/head.lua). UP: he strikes it sooner and higher.
		juggle_gravity = 7.0, -- m/s^2 the ball he is keeping up falls at (the ball's own is ball.gravity; its lift holds it up). DOWN: slower touches, a floatier ball.
		juggle_touch = 0.45, -- m, how high the ball's underside is when a foot meets it. UP: he meets it higher.
		juggle_rise = 0.8, -- m, how far above the higher of where it is and where it is going a usual touch sends it (each is a share of this, 0.78 to 1.75: dribble.lua RISES; less to a knee or his head). UP: higher touches, and slower. (0.8: off his foot it mostly stays below his head, where his button volleys it.)
		juggle_foot_side = 0.12, -- m to the side of the carry spot a foot meets it, its own side
		juggle_knee_z = 1.2, -- m, its underside as it sits on a knee brought up under it (the playground's footballer: play/keepy.lua's knee, in the match's metres)
		juggle_knee_lead = 0.5, -- m ahead of his middle it is then
		juggle_knee_side = 0.23, -- m to that knee's side
		juggle_head_z = 2.64, -- m, its underside on the top of his head as he stands under it (play/match_pose.lua's stance for it)
		juggle_head_lead = 0.05, -- m ahead of his middle it is then
		prod_at = 0.66, -- 0..1, how far through his stride the foot he kicks with comes through to the ball: that is when it is prodded
		prod_from = 0.44, -- 0..1, where in his stride he sets off from standing: his kicking foot is the first through, and the first prod comes at once
		sticky = 1, -- 1 = assist mode: the ball is pinned in front of his feet, no turn loses it and stopping keeps it. 0 = everything above applies. 1 since 22 Nov 2026 by the owner's call, to make testing shots easier; the sim tests still run the full model (test/support.lua).

		-- a ball he cannot gather (too high, or one that comes back at him
		-- while he is locked out) hitting his body
		body_restitution = 0.35, -- 0..1, how hard a ball bounces back off a player's body. UP: livelier ricochets.
		body_friction = 0.2, -- 0..1, sliding speed a ball loses on a body hit. UP: glancing balls are slowed more.
	},

	kick = {
		-- One button, two kicks, nothing in between. Tap it for a PASS; keep it
		-- down a moment for the POWER kick (a driven pass or a shot). Each of
		-- the two is always struck exactly as hard: how long the button is held
		-- only picks which one. Each comment says what you feel when the number
		-- goes UP; down is the opposite.

		-- which kick
		hold_ticks = 10, -- ticks (60 = one second) the button must stay down for the power kick. Let go sooner and it is a pass, struck as you let go. Still down at this point and the power kick goes right then, without waiting for you to let go; the rest of that press does nothing. UP: you have longer to get a tap in, but the power kick comes later after the press. DOWN: the power kick is snappier, but a slow tap turns into one by accident. Never below 2.

		-- the pass
		pass_speed = 21.0, -- m/s (with ball.roll_decel 10 a pass stops after about 20 m, in 2 s; kept in plan 10, see _plans/10: at 0.75 of it, to look as it did up the pitch under the old squash, a pass would be barely faster than the 12.7 m/s run and the passer would catch his own pass on the run) the pass leaves the foot at, the same for every player. UP: firmer passes that travel further and are harder to run onto. DOWN: softer, shorter passes.
		pass_loft = 0.0, -- 0..1, how much of the pass's speed goes upward. 0 = rolled along the grass. UP: the pass is chipped off the ground.

		-- the power kick
		shooting_1 = 0.6666666666666667, -- share of power_speed and finish_speed a player rated 1 for shooting strikes it at (26.4 m/s; a pass is not changed). UP: the weakest shot is harder
		shooting_5 = 0.8333333333333333, -- the same at shooting 5: exactly 33 m/s, the shot the game was tuned with before there were ratings. Straight lines from a 1 to a 5 and from a 5 to a 10. UP: the middling shot is harder
		power_speed = 39.6, -- m/s, what a player rated 10 for shooting strikes the power kick at; every lower rating is a share of it (shooting_5, shooting_1), and a 5 strikes it at 33. What follows was written of that 33. [reference baseline, 23 Nov 2026 (plan 21): was 32] (33: the four reference shots of plan 21 travel 31 to 34 m/s along the grass; a shot has all of this along the grass, its height is its flight plan. What follows is from plan 10.) m/s the power kick leaves the foot at, the same for everybody. 32 (plan 10; 43 in plan 09's squashed metres): the owner's second reference clip in its even metres, a shot that leaves at about 31 m/s along the ground and slows to about 27 m/s by 0.5 s with ball.air_drag 0.012 while it curls; from 16.7 m it reaches the goal line in about 0.67 s. UP: harder shots that give the keeper less time. DOWN: tamer shots.

		-- how high it goes: decided for the player by where he stands (plan 19,
		-- the owner, 22 Nov 2026; nothing on the stick lifts the ball)
		punt_short = 5.0, -- m (plan 71; the owner, 29 Nov 2026: a hold "anywhere in opposition half is a shot, anywhere in your own half is a punt - that never gets as far as the opposition goal line"). A punt whose whole run (flight, bounces and roll) would end nearer the goal line he attacks than this is struck softer, so that it stops this far short of it. It goes by where he stands, not by the way he faces. A punt from deeper is not touched. UP: punts from near halfway are shorter. DOWN: they run closer to the line.
		punt_min_pitch = 50.0, -- m of pitch length (plan 22, the owner, 23 Nov 2026: "with a short pitch we probably don't need any punt zone"). A pitch shorter than this has NO punt zone: every power kick on it is a shot. The playground is 33 m long, so it is all shot zone; the stadium (90 m) punts from the whole of his own half (plan 71). It goes by the pitch's length only, never by the venue. UP: bigger pitches lose their punt too. 0 = every pitch punts from its own half.
		punt_loft = 0.28, -- [reference baseline, 23 Nov 2026 (plan 21): was 0.36] 0..1, how much of a punt's speed goes upward. 0.28 with punt_lift 0.8 and ball.gravity 25 (there is no punt in the reference clips: this is the punt the owner liked in plan 20, carried over): it leaves fairly low, climbs to about 3.7 m some 20 m out and first comes down about 37 m away, 1.3 s after the strike. UP: higher and more hang time. DOWN: flatter.
		shot_top = 2.7, -- [reference baseline, 23 Nov 2026 (plan 21): was 2.9] m, how high a shot flies and arrives: the top of the ball at the top of its flight plan (kick.shot_climb_ticks), which it holds as far as the goal (plans 23 and 28; the bar's underside is pitch.bar_height, 3.17). It can never go over the bar. 2.7: the reference shots level off with the ball just clear under the bar. UP: nearer the bar. DOWN: shots arrive lower; about 0.6 skims in along the grass.
		-- Shots made to hit the bar (plan 33): forced from the dev menu, to see
		-- them (bar_shot), and now and then in play (bar_chance, plan 99).
		bar_chance = 0.1, -- 0..1, IN OFF THE BAR NOW AND THEN (plan 99; the owner, 5 Dec 2026: "not too frequently so it feels special"). The chance that a held shot struck toward the goal line, at a goal with a bar and a net, by a shooter of bar_min_shooting or better, is marked to go in off the bar. One roll a shot, drawn only for such a shot. The marked shot leaves the foot as any other; when the stick's moment is over it is flown ahead by itself, as it is and with the rest of its climb taken on up to bar_in_top, and only if it scores both ways (the raised one off the bar) is it raised. So it changes the height and nothing else, and for a ball nobody touches it never takes a goal away and never gives one. The keeper is not in that look ahead: he plays the higher ball as he finds it, and it beats him more often (plan 99: about 1 in 10 of the shots he would have saved, when the roll comes up). Most shots are saved or wide, and one from inside about 9 m has no room left to climb, so it is seen far less often than this. 0 = never. UP: more of them
		bar_min_shooting = 5, -- 1..10, the lowest shooting rating that can strike one. 5 FOR NOW so it can be played (the owner, 5 Dec 2026: "turn it on by default so i can test it"): every player is still a 5, so at the 6 the owner means it to be ("maybe only for players with shooting 6 and up") nobody would strike one. Put it back to 6 when players have ratings of their own. 1 = everybody
		bar_shot = 0, -- 0 = off. 1 = every shot struck toward the goal line goes IN OFF THE BAR. 2 = every one COMES BACK OFF THE BAR. It only changes the height the shot flies at (bar_in_top or bar_out_top instead of shot_top); what the ball does at the bar is the ball's own collision (in off it: ball.bar_in_pace, plan 37)
		bar_in_top = 3.27, -- m, the top of the ball as it reaches the bar with bar_shot 1: it clips the underside (pitch.bar_height 3.17) and goes down and in. UP: a fuller hit, it drops on the line or comes out. DOWN: it only brushes the bar
		bar_out_top = 3.45, -- m, the same with bar_shot 2: it meets the lower face of the bar, is knocked down onto the grass in front of the line and bounces away. UP (3.55 to 3.65): it comes straight back out; higher still it glances up and over. DOWN (under 3.35): it goes in
		-- A shot's flight plan (plan 21, from the owner's four reference shots).
		-- Every hold kick in the shot zone flies one, whichever way he faces,
		-- and it is one idea: up to where the goal is, or would be, and then
		-- it falls and bounces as any ball does.
		-- Struck while he faces the goal line (straight or a forward
		-- diagonal; plans 23 and 26, the owner: "I should be able to shoot
		-- from anywhere in that shot zone... pace coming off the ball if
		-- anything, but never height"): it climbs (quicker from close in, to
		-- be up when it gets there), then flies level just under the bar for
		-- as long as it would take to get to the back of the net flying
		-- straight on. From further out a shot on target only takes longer and has
		-- lost a little pace to the air (ball.air_drag). One that is not
		-- going in comes down from where the goal would have been (plan 28,
		-- the owner: "detect where it would've hit the back of the net and
		-- then start to come down naturally"). It can never go over.
		-- Struck square or back (plan 27, the owner: "it should act like I'm
		-- shooting towards goal from that square"): the same strike, at the
		-- top where the goal line would be (shot_free_rise).
		shot_climb_ticks = 16, -- ticks (60 = one second) a shot takes to climb to shot_top. 16 = a little over a quarter of a second, about 8 m out from the foot. One struck toward the goal line from nearer than that climbs quicker, to fit (shot_climb_min_ticks). Never less than 1. UP: a longer, shallower climb. DOWN: it is up sooner.
		shot_climb_min_ticks = 6, -- ticks, the shortest the climb is made for a shot struck toward the goal line from close in (plan 23). 6 = a tenth of a second, about 3 m: from there out it goes in at full height; from nearer it goes in still rising (from 2 m the top of the ball crosses at about 2.3 m, from 1 m at about 1.4). UP: close-range shots rise less steeply and arrive lower. DOWN: steeper, up sooner; 1 = always up by the line, however close.
		shot_jump = 0.5, -- 0..1, how sharply a shot leaves the foot. 1 = it jumps up at the strike and levels off. 0 = it leaves flat along the grass and curves up. 0.5 (the clips): it comes off the foot rising at a moderate rate, rises quickest just after, and eases out at the top. UP: more of a jump. DOWN: more of a late rise.
		shot_carry = 46.0, -- m (plan 72; the owner, 29 Nov 2026: "long range shots for players with lower shooting ability should just bounce and stop before goal naturally"). How far from the foot of a player rated 10 for shooting a shot is carried before it falls (ball.gravity), bounces and rolls out; every lower rating is a share of it. 46: a 10's shot from halfway is up as far as the goal. UP: everybody's shot carries further.
		shot_carry_5 = 0.4, -- share of shot_carry a player rated 5 gets (18 m: full height from 20 m out, dropping from further, and all but stopped at the line from halfway). Straight lines from a 1 to a 5 and from a 5 to a 10. UP: the middling shot carries further
		shot_carry_1 = 0.2, -- the same at shooting 1 (9 m: lands 20 m out, stops at 32). UP: the weakest shot carries further
		shot_hold_ticks = 80, -- [plan 28: was 70, and was how long past its level time a shot was held up until it was over the goal line] ticks, the LONGEST a shot flies level. A shot struck toward the goal line flies level for as long as it would take to get to the back of the net flying straight on, and then falls as any ball does (ball.gravity): this only stops that being longer than 80 ticks (shot_carry is what normally limits it). DOWN: shots from the far edge of the zone start to fall before the goal line. Never less than 1 (the one fixed shape of plan 21 it once switched to went in plan 31).
		shot_free_rise = 1.0, -- 0..1, how a shot struck square or back gets up (plan 27). Such a kick is the shot at goal from where he stands, turned: it is at shot_top as far from him as the goal line is, when his shot at goal from there would be going in, and then falls as any ball does (ball.gravity). 1 = it keeps rising all the way there: seen from the side, a ball that is always rising or falling. 0 = it climbs as the shot at goal does (shot_climb_ticks) and flies level the rest of the way: the same flight exactly, but seen from the side a level ball hovers (plan 24, the owner: "the ball just seems to float forever"). DOWN: up sooner, with a level stretch before it falls.
		punt_lift = 0.8, -- [reference baseline, 23 Nov 2026 (plan 21): was 0] times gravity: the lift a punt is struck with (ball.lift; it fades by ball.lift_decay). 0 = none: a plain arc. With it a punt struck lower (punt_loft) climbs steadily for longer and then drops steeply once the lift has gone. 1 would cancel gravity at the strike. UP: carried further and higher. DOWN: closer to a plain arc.
		finish_range = 11.0, -- m from the middle of the goal he attacks (11 since plan 67 round 2, the owner, 28 Nov 2026: "we might need to increase the area that we can do this low shot/double tap in"; was 8.25, the penalty spot). Inside this, facing the goal line (straight or a forward diagonal), a TAP is a FINISH: a firm low shot instead of a pass, and a person's double tap there is the chip. Facing square or back it is still a pass. The keeper comes out at a man with the ball inside keeper.rush_zone of this, so it moves with it. UP: tap-ins and chips work from further out, and the keeper comes out sooner. 0 = a tap is always a pass.
		finish_speed = 36.0, -- m/s, what a player rated 10 for shooting strikes the finish at (a 5 at 30, kick.shooting_5). What follows was written of that 30. [plan 23, 23 Nov 2026: was 26, which the owner could not tell from a pass] m/s the finish leaves the foot at (a pass is 21, the power kick 33). 30: from 6 m it is over the line in a fifth of a second, still at 26 m/s (a pass takes half as long again and arrives at 17). UP: a harder tap-in.
		finish_loft = 0.05, -- 0..1, how much of the finish's speed goes upward. 0.05 keeps it skimming just off the grass. UP: it lifts more. 0 = rolled.
		-- THE CHIP (plan 67; the owner, 28 Nov 2026: "if they double tap then it tries a dinky chip over the keeper. It should compare shooting vs agility stats of player and keeper to determine the outcome. And even within that it should have a weighted dice roll"; round 2: "the chip needs to go much higher, much quicker ... a proper like satisfying dink over the keeper"). A person's tap finish waits chip_ticks after he lets go; a second press in that time is the chip, struck from his feet the way he faces (match/sim/chip.lua, kick.lua THE CHIP); the keeper is fooled (goes down sideways, it goes over him) or reads it (stays up and catches it) by a roll of these.
		chip_ticks = 12, -- ticks (60 = one second) the close-range finish waits after you let go of the tap for a second tap; a second tap in that time is the chip, struck from his feet on that press. The press's run lock holds through the wait. UP: a slower double tap still chips, and the plain finish leaves later. DOWN: only a quick double tap, the finish leaves sooner. 0 = no chip: the finish leaves as you let go, the button is as before plan 67
		chip_range = 14.0, -- m from the middle of the goal he attacks, THE CHIP'S OWN ZONE: facing the goal line inside it a person's tap waits kick.chip_ticks for a second tap, as in the finish zone, so the double tap can be begun further out than the finish (the owner, 28 Nov 2026, of a double tap 12 m out: "This should have been a chip but instead was like a weird prod and then low shot"). Between the finish zone and this a lone tap is still the pass, struck as the wait runs out (so that pass is kick.chip_ticks late). UP: chips from further out. 0, or no more than finish_range: the finish zone alone
		chip_top = 4.5, -- m, the height of the ball's middle at the top of a chip struck from the edge of the finish zone (kick.finish_range from the line) or further (the bar is 3.17, a standing keeper 2.55, one lying down 0.94), the same for every player. From closer in it tops out lower, see chip_top_near. UP: a higher loop over the keeper. DOWN: flatter
		chip_top_near = 2.6, -- m, the height of the ball's middle at the top of a chip struck right at the goal line (the owner, 28 Nov 2026: "the closer we are to goal the chip doesn't have to go quite as high", the full height from inside the six-yard box "just really slows down the chip"). In between it goes evenly from this to chip_top with the way to the line, and the climb takes the same share fewer ticks. DOWN: chips from close in are flatter and quicker. UP: higher and slower; the same as chip_top = one height from anywhere, as before
		chip_read_top = 2.7, -- m, the height of the ball's middle at the top of a chip the keeper has READ (the roll went his way, and he was on his feet): under-hit, so that he claims it with a small jump where he stands instead of running back under the full chip (the owner, 28 Nov 2026). A standing keeper holds one whose middle is up to about 2.5; the rest is his jump. UP: he has to jump higher for it. DOWN: he takes it standing
		chip_climb_ticks = 14, -- ticks (60 = one second) the chip takes to climb from his foot to chip_top (its flight plan, ball.fly_*); then gravity has it. DOWN: it pops up quicker and steeper. UP: a slower rise
		chip_jump = 1.0, -- 0..1, how the chip climbs (as kick.shot_jump does a shot's): 1 = it has all its upward speed at the strike and loses it steadily (pops up off the foot); 0 = it leaves flat and curves up. DOWN: a later rise
		chip_drop = 2.0, -- m, the height of the ball's middle as it comes down over the goal line (its middle must be under 2.9 there to pass under the bar). UP: it drops in later, nearer the bar. DOWN: it drops in steeper and lower
		chip_even = 0.5, -- 0..1, the chance the keeper is fooled when the kicker's shooting and the keeper's agility are the same rating. UP: chips come off more often for everybody
		chip_point = 0.05, -- the chance added for each rating point the kicker's shooting is above the keeper's agility (taken off for each point below). UP: the ratings matter more
		chip_least = 0.1, -- 0..1, the smallest chance there ever is of fooling the keeper. UP: the worst chipper still gets one in now and then more often
		chip_most = 0.9, -- 0..1, the biggest chance there ever is of fooling the keeper. DOWN: even the best chipper is read more often
		chip_near = 4.0, -- m, ONLY IN A REAL ONE-ON-ONE (plan 79; the owner, 30 Nov 2026: "dinky chip from too far out should just be caught by the keeper! They should only really be effective in genuine one-on-ones if the keeper is close to the player"): with the keeper this close to the kicker as he chips (he has come out to him) the chance above is had in full. UP: the chip works with the keeper further off
		chip_far = 8.0, -- m: with the keeper this far from the kicker or further he is never fooled: he reads it, stays up and holds it; between chip_near and this the chance falls evenly to nothing. UP: chips come off from further out. DOWN: only right at a keeper who has come out

		loft_max = 0.95, -- 0..1, the steepest any kick or keeper throw can be launched, as the upward share of its speed. A safety limit: leave it alone unless a loft above needs to go higher.

		-- reaching the ball: a ball he does not own is struck inside a circle
		-- in front of his feet (the ball he owns can be struck anywhere in
		-- front of him)
		reach = 1.85, -- m ahead of the middle of the player that his foot still reaches the ball. UP: he connects with balls further in front of him, timing is more forgiving. DOWN: the ball has to be right at his feet. [size trial, 22 Nov 2026: was 1.4]
		reach_back = 0.55, -- m behind the middle of the player that his foot still reaches. UP: he can hook away a ball that has got behind him, and reaches wider to each side too (side reach = sqrt(reach * reach_back)). DOWN: only balls in front of him. [size trial, 22 Nov 2026: was 0.4]
		max_contact_height = 0.8, -- m. A ball whose underside is higher than this cannot be kicked (headers come later). UP: he volleys higher balls. DOWN: he must wait for it to drop. [size trial, 22 Nov 2026: was 0.6]
		swing_window_ticks = 10, -- ticks a kick stays live when the ball was not there to be hit, waiting for it to arrive. UP: swinging early at a ball coming to him is more forgiving. DOWN: the timing must be more exact, or the kick misses.
		watch_ticks = 24, -- ticks (60 = one second) the kicker stands still after a POWER kick (and after a finish, plan 19), on the spot where he struck it, watching it go (plan 14, the owner's rule). He stops dead, keeps his facing, and the stick neither moves nor turns him, so for this long it only bends the ball. 24 is three aftertouch windows (8), so he is still standing when the stick stops counting. A pass never stops him. UP: he stands longer. DOWN: he is off again sooner. 0 = he never stops.
		cooldown_ticks = 14, -- ticks after a kick before the same player can gather a ball again, and before he can strike that same ball again (once it has come back off a post, the net, a wall, a keeper or another player it is a new ball: it hits his body and can be struck at once). UP: he is out of the game for longer after kicking. DOWN: he is back on the ball sooner.

		-- accuracy
		error_base = 0.005, -- how far off line the best player's kick can stray, as a sideways share of its speed (0.005 = about a third of a degree). UP: every kick sprays a little more. 0 = dead straight.
		error_control = 0.027, -- extra stray of a pass or a punt for the worst passer (passing 1), fading to none for the best (passing 10); never a shot or a finish. 0.027 since 28 Nov 2026 (was 0.03, read by the control attribute at 0.5): a passer rated 5 strays as every player did before. UP: poor passers are more wayward, the best are unchanged.
	},

	aftertouch = {
		-- After a kick the kicker's stick bends the ball he has just struck. It
		-- is read against the direction of the kick. Any SIDEWAYS part (square
		-- left or right, and all four diagonals) adds CURL to that side.
		-- Straight forward and straight back do nothing: there is no dip and,
		-- since plan 19, no lift (how high a kick goes is decided by where he
		-- stands, see kick above). Curl grows for as long as a side is held and
		-- stops where it is when the stick leaves it: a short hold bends the
		-- ball a little, a long hold a lot, up to the limit below. Each comment
		-- says what you see when the number goes UP; down is the opposite.
		-- (the owner's replay note of 10 Dec 2026: "the curl is broken with any way directional shooting. It seems really erratic". The two below were the team match's alone (fixture.any_curl_from, any_curl_full), so in the kick-about both read as 0: a stick held dead still on the line he kicked along was, by the last bit of its arithmetic, left or right of it, and bent the ball all it could to that side)
		any_curl_from = 15, -- degrees (ANY WAY only): this near the line he faced as he kicked, ahead or straight back, the stick does not bend the ball; the kick-about's; the team match's is fixture.any_curl_from
		any_curl_full = 45, -- degrees (ANY WAY only): from this far off that line it bends it all it can; between the two, by how far round it is; the kick-about's; the team match's is fixture.any_curl_full
		window_ticks = 8, -- (8 since the curl trial of 22 Nov 2026, was 24: the owner wants the stick to count only in the moment after the strike, not all the way down the flight) ticks (60 = one second) after the kick during which the stick is read. Holding a direction for all of them gives the full limit below, half of them half of it. UP: you have longer to get the stick over, but the same hold bends the ball less and the bend arrives later in its flight. DOWN: the bend comes on sooner and sharper, but you must be quicker on the stick. 0 = no aftertouch at all.
		curl_max = 64.5, -- rad/s of spin, the most curl one kick can be given to either side, the same for every player: curl is not a rating (the owner, 28 Nov 2026: "i dont want curl to be a player attribute any more it should be fixed behind the scenes for all players. at the value of 3"; 64.5 is what a 3 had, three quarters of the 86 a 5 had). What follows was written of that 86. (86 since the curl trial of 22 Nov 2026, was 70: with the 8 tick window, a fully curled power kick struck in line with one post, four player lengths outside the penalty area, comes in just inside the other post; from further out it swings wide, from nearer it has not come round yet) rad/s of spin, the most curl one kick can be given to either side (a whole window of stick to that side). ball.curl_strength turns this spin into the swerve. UP: more swerve, and every tick of stick sideways does more. DOWN: straighter. 0 = no curl. Above ball.max_spin (120) nothing more is gained.
		curl_turn = 0.09, -- (0.09 since 28 Nov 2026, with curl_max 64.5: the turn a player rated 3 for curl had, three quarters of 0.12. What follows was written of 0.12.) 0..1, how far the stick also turns the ball's line directly as curl is added: this share of the ball's speed, sideways, for the whole curl limit (0.12 is about 7 degrees). Only a nudge, so the ball answers the moment the stick goes over; the curl itself is the spin (ball.curl_strength). 0.12 (plan 12; plan 10 had 0.63, about 35 degrees in the first 0.4 s and then nearly straight, which the owner felt as a change of direction, not curl). UP: the ball veers sooner and sharper, more like steering it. DOWN: a purer arc that takes longer to show. 0 = spin only.
		diagonal_kick_curl = 0.7, -- 0..1, the share of the curl limit a kick STRUCK along a diagonal can be given, whatever it is (a pass, a shot, a punt, a finish); one struck straight up, down or across the pitch has all of it. 0.7: the owner, 28 Nov 2026, "30% less curl". UP: diagonal kicks bend more. 1 = the same as a straight one
		diagonal_factor = 1.0, -- 0..1, how much a diagonal stick counts toward curl. 1 = in full: a forward or back diagonal curls as much as square sideways. DOWN: diagonals give less, so the full amount needs the stick square. 0 = diagonals do nothing.
		tap_scale = 1.0, -- 0..1, the share of the curl limit above that a TAP (a pass or a finish) can be given (the power kick always has all of it). 1 = a tap can be given as much curl as a power kick. DOWN: taps bend less for the same hold. 0 = a tap cannot be bent at all.
	},

	head = {
		-- FIRST TIME: headers and volleys (plan 68, match/sim/head.lua): one
		-- press while the ball is in the air and coming within reach; the stick
		-- at the press is the way it goes.
		window = 7, -- THE CONNECTION WINDOW (plan 83; the owner, 1 Dec 2026: "reduce the 'connection window' to make it feel more like I really had to time it well"; the knob a level of difficulty will move, amateur to world-class, not built yet): ticks (60 = one second), for a person and the computer alike. ONE MOMENT (head.lua): a press more than this many ticks before the last press that still gets him to the ball where it comes nearest him (a ball that comes to his head: before it gets there; one passing within the launch's zone: before the last moment a full launch reaches it) is early: he goes and misses. From then until it has gone past him every press meets it, whatever way is still on. A ball he has taken on his body is headed at once only this long after; later the press is no header. 7 (with through.cross_pace 1.15): on a cross the run of presses that meet it is a median 13 ticks, 6 before it gets to its man to 6 after, with no hole in it (plan 83: 26 before). UP: more forgiving. DOWN: the timing must be more exact. Was 14
		-- which one it is: the height of the MIDDLE of the ball where it is met
		low = 1.5, -- m: head height. From here up it is a header (he is 2.4 tall). UP: more balls are dived at or kicked overhead
		waist = 1.05, -- m: from here up to head height it is a diving header in front of him, an overhead kick on top of him or behind. Lower it is a volley
		volley_low = 0.2, -- m, the bottom of the ball: lower than this it is an ordinary kick. UP: only balls well off the grass are volleyed
		near = 1.5, -- m from him that the ball counts as coming onto him (and is a jump, an overhead kick or a volley); further, in front, he lunges for it
		front = 0.45, -- m in front of him a ball must be (or come in to him from) to be a header. Nearer than that it is on him, and it is a volley or an overhead kick, as anything behind him is. UP: more volleys and overhead kicks
		behind = 0.35, -- m: further behind him than this where it is nearest, a ball that came in from in front is behind him all the same
		-- the jump
		jump_height = 0.7, -- m his feet leave the grass at the most. UP: he gets to higher balls
		jump_ticks = 9, -- ticks up, and as many down, at the most. UP: a longer, floatier jump
		jump_speed = 8.0, -- m/s, the fastest he leaps at a ball in front of him. UP: he heads balls further ahead
		jump_carry = 0.5, -- 0..1, share of his pace he carries on with after he has met it, and all through a mistimed jump
		over = 0.5, -- m over the middle of his head the middle of the ball may be. UP: he reaches higher
		land_ticks = 8, -- ticks he stands after a jump or a volley. UP: each costs more
		-- the dive
		reach_side = 0.75, -- HE GOES FOR IT ONLY THE WAY PUSHED (plan 85; the owner, 1 Dec 2026: "players should only ever dive to meet the ball in the direction I am pushing"): m, how far the middle of the ball may be either side of the line he goes along (the way pushed at the press; no push: where he stands) and still be met: his body's half-width (player.body_radius 0.47) and the ball's radius (0.27), so it touches him. UP: balls further off his line are his. DOWN: he must line up more exactly
		dive_reach = 6.5, -- m straight ahead of him that he launches himself at a ball. UP: longer dives
		dive_speed = 20.0, -- m/s, the fastest he throws himself (a 10 runs at 14.6). UP: he gets to further balls sooner
		dive_least = 11.0, -- m/s, the slowest, at a ball near him. UP: every header is more of a launch
		dive_follow = 11.0, -- m/s he flies on at after he has met it. UP: he ends up further on
		dive_min_ticks = 5, -- ticks, the shortest a dive at a ball away from him takes. UP: there is always more of a dive to see
		dive_low = 0.5, -- m, the lowest ball he dives at, when it is too far to volley
		dive_high = 2.8, -- m, the highest ball he launches himself at
		dive_meet = 0.45, -- m ahead of the middle of his head the ball is met
		-- the overhead kick
		over_high = 3.15, -- m: the highest ball he kicks overhead (as high as a jumping header, so a high ball on him is not lost)
		over_speed = 8.0, -- m/s, the fastest he gets back or across to it
		over_lean = 0.3, -- m past his boots the ball is met
		-- the volley
		foot = 0.7, -- m in front of him he volleys the ball
		volley_speed = 10.0, -- m/s, the fastest he steps to it. UP: he volleys balls further ahead
		gravity = 22.0, -- m/s^2 on his body after he has met it. UP: he comes down quicker
		slide_decel = 40.0, -- m/s^2 as he slides on the grass
		down_ticks = 12, -- ticks he lies there. UP: a dive costs more
		rise_ticks = 9, -- ticks getting up
		early_ticks = 24, -- ticks: a press up to this long before the ball is near is mistimed (he goes, and misses). Earlier still it is an ordinary press. DOWN: only just-early presses are punished
		miss_high = 4.5, -- m: a ball whose middle is higher than this as it passes is nobody's header, missed or not
		-- what it does
		power_1 = 0.7, -- share of the speeds below a player rated 1 for heading gives it
		power_5 = 0.86, -- the same at a 5
		accuracy_1 = 0.75, -- share of the ball's own sideways movement a player rated 1 for heading takes out of it (a 10 takes out all of it: it goes exactly where it was aimed). Never a roll. DOWN: a poor header drifts further the way the ball was already going
		accuracy_5 = 0.89, -- the same at a 5
		shot_speed = 32.0, -- m/s, a 10's header at goal from inside the box (his shot is kick.power_speed 39.6)
		shot_drop = 0.5, -- 0..1, how high it comes to the goal line, as a share of the height it was met at. UP: headers stay up. DOWN: they are headed down
		post_room = 0.15, -- m inside the post the rating's drift can take a header that was going in
		down_most = 12.0, -- m/s, the hardest any header goes downward
		pass_speed = 22.0, -- m/s along the grass, a 10's headed pass
		pass_rise = 6.5, -- m/s, the most it is sent up: further than that carries, it drops short and runs on
		clear_speed = 25.0, -- m/s along the grass, a 10's header with nobody there to pass to: about half a kick
		clear_rise = 7.0, -- m/s up. UP: it loops more
		-- with the foot (volley, overhead kick)
		volley_power = 1.0, -- how hard a volley or an overhead kick is struck, as a share of that player's own shot (kick.power_speed at his shooting), in the box or out of it. 1 = exactly his shot (the owner, 29 Nov 2026). Not a pass
		volley_base = 0.5, -- m: how high a volley at goal comes to the line, before volley_share of the height it was met at. UP: higher
		volley_share = 0.7, -- 0..1
		volley_pass_speed = 24.0, -- m/s along the grass, a 10's volleyed pass
		-- curl, once he has struck it
		curl_ticks = 30, -- ticks after the contact that the stick bends it (a kick: aftertouch.window_ticks, 8). UP: later on the stick still counts
		curl_full_ticks = 5, -- ticks of stick to one side that give all of a kick's curl (a kick: 8). DOWN: it answers quicker
	},

	keeper = {
		active = 1, -- 1 = the keeper plays; 0 = he stands still and the ball passes through him (shooting practice)
		-- positioning: on the line from the ball to the middle of his goal
		depth_far = 1.35, -- m off his goal line while the ball is far_dist or more from the goal [size trial, 22 Nov 2026: was 1.0]
		depth_near = 3.0, -- m off his line once the ball is within near_dist (narrows the angle)
		near_dist = 12.0, -- m, ball to goal centre
		far_dist = 35.0, -- m, ball to goal centre
		depth_min = 0.55, -- m, never closer to his own goal line than this [size trial, 22 Nov 2026: was 0.4]
		move_accel = 24.0, -- m/s^2, both speeding up and stopping
		claim_dist = 9.0, -- m from the goal centre: a loose ball inside this may be collected
		claim_speed = 3.0, -- m/s, only a ball slower than this
		claim_height = 0.65, -- m, and no higher than this [size trial, 22 Nov 2026: was 0.5]
		claim_margin = 1.5, -- m he must be nearer to it than any outfield player
		loose_reach = 1.0, -- m beyond his body within which the team match's brains count a loose ball as his (match/sim/race.lua; was catch_reach). UP: the brains leave more loose balls near him to him
		-- body: a capsule from feet to hands
		body_radius = 0.47, -- m [size trial, 22 Nov 2026: was 0.35]
		stand_height = 2.55, -- m, top of the capsule when standing, and his length whatever he is doing: he is one solid piece and never stretches or shrinks (the owner, 28 Nov 2026) [size trial, 22 Nov 2026: was 1.9]
		carry_height = 1.45, -- m, where he holds a caught ball [size trial, 22 Nov 2026: was 1.1]
		-- reading shots
		shot_speed = 12.0, -- m/s: a ball heading for the goal this fast is a shot (a carried ball is slower)
		imminent_ticks = 40, -- ticks; a slower ball is a threat once it will cross the line within this
		alert_margin = 3.0, -- m outside the frame: a goalward ball passing closer than this starts his reaction
		threat_hold_factor = 1.5, -- alert_margin is multiplied by this once he has read a ball as a shot (he gives it up less easily)
		frame_margin = 0.8, -- m outside a post or over the bar, at the goal line, that he still goes for
		wide_margin = 3.5, -- m outside a post, where the ball passes HIM, that he still dives for though it is going wide (3.5 is the side of the six-yard box; the owner, 28 Nov 2026: "if the ball travels through the 6 yard box they should probably do some kind of dive even if it's not on target"). Not higher than frame_margin over the bar. Only for a SHOT (plan 79: a ball struck at goal; a pass, a through ball, a cross, a punt or a clearance going wide is never dived at, and one going in is dived at only when none of their men can get to it before him). UP: he dives at wider balls. 0 = only at shots on target
		predict_ticks = 150, -- ticks he looks ahead
		spin_read_1 = 0.1, -- 0..1, share of the ball's spin he reads, agility 1: below 1 late curl carries it past where he expects (0.1 and 1 put a 5 at 0.5, what every keeper read before 28 Nov 2026). UP: the weakest keeper is fooled less by curl
		spin_read_10 = 1.0, -- the same at agility 10: the best keeper reads all of it
		cover_fraction = 0.6, -- 0..1 of his half width: a ball this close to his middle needs no dive
		-- the three ratings (plan 64): attrs.default.agility, speed and handling,
		-- 0..1 in the sim (rating n of 1..10 is (n - 1) / 9). Each sets HOW MUCH,
		-- in a straight line from the value "at 1" (attr 0) to the value "at 10"
		-- (attr 1). They are read every time they are needed.
		react_ticks_1 = 16, -- ticks from seeing a shot to moving, agility 1. UP: a slow keeper reacts later
		react_ticks_10 = 2, -- the same at agility 10 (2 since 28 Nov 2026, was 8: the owner, "given this goalkeeper is a 10-10-10, I would really be expecting him to be saving almost everything"; with leap_speed_10 12 and spin_read_10 1 the sweep's 10/10/10 keeper is beaten only from about 8 m and nearer, and now and then into a corner from 9 to 12 m). DOWN: the best keeper is off sooner
		getup_ticks_1 = 60, -- ticks lying on the grass after a full-length dive before he stands, agility 1 (a shorter dive less, down to getup_min_ticks). UP: rebounds are open longer
		getup_ticks_10 = 22, -- the same at agility 10 (22 since 29 Nov 2026, was 30: the owner, "the keeper takes too long to get back in to position after making a save"). DOWN: the best keeper is up for the rebound sooner
		getup_min_ticks = 8, -- ticks after the smallest drop, and after a jump before he is set again. UP: every dive costs more
		leap_speed_1 = 5.9, -- m/s, the most take-off speed of his body's middle in a dive or a jump, speed 1. More than a real keeper's leap: his whole solid body has to travel, and it is a game (the owner, 28 Nov 2026: "It's fine if it's like larger than a human would normally dive"). 5.9 and 8.5 save the same share of shots as the stretching body did. UP: he covers more of the goal
		leap_speed_10 = 12.0, -- the same at speed 10 (12 since 28 Nov 2026, was 8.5: see react_ticks_10)
		feet_speed_1 = 3.0, -- m/s on his feet (positioning, stepping across), speed 1. UP: he gets across sooner
		feet_speed_10 = 5.0, -- the same at speed 10
		hold_sure_1 = 22.0, -- [22.0 since the owner, 12 Dec 2026: "they should be catching more often"; was 16.0] m/s, ball against his body: this soft or softer he always holds it, handling 1. A struck shot meets him at about 30 m/s, and the four speeds are set round that: unstretched, a 1 holds about three in ten of them, a 5 seven in ten, a 10 all of them (between sure and never the odds of holding fall in a straight line; one seeded draw). UP: he holds more
		hold_sure_10 = 40.0, -- [40.0 since the owner, 12 Dec 2026: "they should be catching more often"; was 34.0] the same at handling 10
		hold_never_1 = 42.0, -- [42.0 since the owner, 12 Dec 2026: "they should be catching more often"; was 36.0] m/s: this hard or harder he never holds it, it is parried, handling 1. UP: he holds harder shots now and then
		hold_never_10 = 60.0, -- [60.0 since the owner, 12 Dec 2026: "they should be catching more often"; was 54.0] the same at handling 10
		back_hold_speed = 8.0, -- m/s: a ball that meets the back of him (coming out from his own goal, off a post or the bar) slower than this, while he stands on his feet, he turns and picks up. Faster, or while he is diving, jumping or on the grass, it comes off him and is never caught. UP: he gathers harder rebounds behind him. 0 = everything that meets his back comes off him
		-- (HE CATCHES MORE: with these five as they were, keepers in 12 of the computer's matches held 26 in a hundred of the shots they got to, nearly all struck at 30 m/s and stretching for; with the four speeds 6 m/s up and this 0.74, 64)
		hold_stretch_cut = 0.74, -- [0.74 since the owner, 12 Dec 2026: "they should be catching more often"; was 0.68] 0..1: at full stretch both of those speeds are cut to this share (0.68: at full stretch a 10 holds about half of the struck shots he gets to, a 5 none). DOWN: a full-length save is held less often. 1 = stretch makes no difference
		hold_stretch_full = 3.5, -- m his hands are from where he took off, sideways, at which he counts as at full stretch (in proportion nearer). UP: stretch costs him less
		-- the dive and the jump: a thrown body (plan 64)
		spring_min_ticks = 0, -- ticks: the least he gathers himself when a shot leaves no time for all of spring_ticks (he takes only what his quickest flight to the ball can spare). 0 = a point-blank shot gets a dive at once. Set it to spring_ticks and he always gathers in full, as before 28 Nov 2026. UP: slower off the grass at close-range shots
		spring_ticks = 5, -- ticks he stands gathering himself, feet planted, before he leaves the grass (his shape does not change). UP: every dive goes later
		dive_ticks = 12, -- ticks he is in the air from the grass to the ball, the same on every dive: he waits, standing, and goes this late (the owner, 28 Nov 2026: "he should save it but needs to start the dive later", "too much air time", "more air time after the impact"). Never longer than the softest leap that gets him there (99 = always that one: the gentle, early dive of before), and a ball too far for it at his leap speed gets the quickest flight he has. DOWN: later, sharper dives, and he flies on further after the ball. UP: earlier, floatier
		gravity = 14.7, -- m/s^2 on his body in the air (one and a half times real: our goal is one and a half times real size, so his hang time is real). Not the ball's gravity. UP: lower, quicker dives that need more speed
		swing_speed = 8.0, -- m/s: the fastest a part of his body moves against his body's middle (his hands whipping round in a dive). A ball he meets is met at no more than this on top of his middle's own speed, for the catch odds and for the parry, so a parry never leaves faster than a hand can push it. It never limits his reach. UP: a parry off a whipping hand goes harder, and a ball meets his hands harder (fewer held). 0 = no limit
		lean_share = 0.35, -- 0..1: the least share of the way from his standing middle to the ball that his middle travels; a far ball is met by his hands, a near one nearer his middle. UP: he throws his body further at a near ball
		slide_decel = 60.0, -- m/s^2: how quickly his sideways speed dies once he is on the grass after a dive (60 since 29 Nov 2026, was 30, set when his fastest leap was 8.5 m/s: at 12 he slid 2 m, his feet ending nearly 3 m outside his post, part of "the keeper takes too long to get back in to position after making a save"; 60 is about a metre from his fastest dive; at 12 he slid out past his post). UP: he stops where he lands. DOWN: he slides further
		feet_slide_decel = 30.0, -- m/s^2: the same for his slide OUT along the grass in a dive at feet (feet_slide), its own value so that the two can differ. UP: a shorter slide out. DOWN: he slides out further
		out_run_speed = 12.7, -- m/s, OUT OF HIS AREA (plan 82 C; the owner, 1 Dec 2026: "if the keeper is outside of their area, they shouldn't try and do any dives or saves or anything, they should just immediately run back to their normal position as fast as they can"): on his feet outside his penalty area without the ball he runs straight back to his place at this pace, from the first tick, and plays no ball. 12.7 = what a 5 runs at (player.top_speed x pace_5), the pace he has when you run him without the ball. UP: back sooner. 0 = his stepping pace (feet_speed)
		back_run = 1.0, -- 0..1, BACK TO HIS PLACE AT A RUN (the owner, 28 Nov 2026: "the keeper takes too long to get back in to position after making a save"): up off the grass after a dive he runs back to his place, from the first tick, at this share of the way from his stepping pace (feet_speed) to his coming-out pace (rush_speed), until he is there. 0 = he steps back on his feet, as before
		reach_over = 0.0, -- m over the underside of the bar: THE HIGHEST HE GOES FOR, the height above which his hands' end is never thrown (the owner, 28 Nov 2026, of a dropping punt he flew at 3.7 m up with his feet nearly 4 m off the grass: "That was crazy. The keeper should never dive that high or slowly!"). A ball passing him higher is met at this height, and off his line he goes back toward it under the ball first. UP: he goes up higher. Take the row away from a config and there is no limit
		rise_over = 0.3, -- m: NEVER STILL FLYING UP. The most his body may still rise after he gets to the ball: a high ball gets a longer, earlier flight that is at the top of its rise as he arrives, instead of one that throws him on upward. UP: sharper, later dives at high balls that carry him higher. DOWN: he hangs at the ball's height
		rise_ticks = 10, -- ticks, the last of his time down, in which he turns upright about his feet where they lie. UP: a slower getting up (his time down is not changed)
		commit_margin_ticks = 2, -- ticks early he plans his hands to get there. UP: he goes a little sooner
		-- coming out: the dive at feet (plan 64, 28 Nov 2026)
		rush_zone = 1.0, -- [28 Nov 2026, later the same day: 1.0 again, so from 11 m, on the owner's note that he "comes and gets down at my feet too slowly"; it was 0.75 for a few hours in plan 67 round 2, to keep him coming out at 8.25 m when kick.finish_range went to 11; kick.finish_range went from 8.25 to 11 for the finish and the chip, and 0.75 of 11 keeps him coming out where he did, 8.25 m] share of the close-finish zone (kick.finish_range round the middle of his goal: where a tap is a finish) inside which he comes out at an opponent with the ball at his feet, and goes down at it when it comes inside his dive. 1 = the very same zone, so moving kick.finish_range moves this with it (the owner, 28 Nov 2026: "as we tweak that we tweak keeper coming out too"). UP: he comes out sooner. DOWN: only for a man nearer his goal. 0 = he never comes out
		rush_beside = 0.0, -- 0..1, where he stands as he comes out at a man with the ball: the share of his own length he keeps to one side of the way the ball is being taken. 0 = square in its way (the owner, 28 Nov 2026, of a tap on the run past a keeper standing beside it: "Keeper comes and gets down at my feet too slowly here. With a simple short tap quick shot I score everytime easily even on low shooting skill"): a finish struck straight on meets him, and he drops on a ball brought on to him; to beat him the man turns, goes round or chips. 1 = his whole length to the side, as it was until then: his head lands on the ball when he goes down, and the straight finish is open. UP: more of the straight finish is open
		rush_speed_1 = 6.0, -- m/s he runs out at, speed 1, from the first tick like an outfield player (who runs at 12.7). First guess, to be played. UP: the slowest keeper gets to more men before they are round him
		rush_speed_10 = 10.0, -- the same at speed 10
		feet_slide = 1.0, -- 0..1, THE SLIDE OUT: the share of his coming-out pace (rush_speed_1 .. _10) he keeps, out from his goal, as he goes down at feet (the owner, 28 Nov 2026: "dive to the side and slide out whilst still in the horizontal position ... keepers spread themselves and slide into the play rather than just walk up and collapse at their feet"). He goes down sooner, falls sideways as ever and slides out along the grass into the ball until slide_decel has stopped him. UP: a longer slide, begun further from the man. 0 = none: he goes down where he stands, as before
		smother_ticks = 8, -- ticks (60 = one second) his dive at feet takes from standing to lying on the ball, with no wait. It is a SIDEWAYS dive, never forward (the owner, 28 Nov 2026): he runs out to stand beside the ball's way, his own length to one side, and goes down only when the ball is about to come level with him and his head end will land on it. A keeper too slow to get down in this many ticks takes as many more as he needs. UP: he goes down earlier (more time to step round him). DOWN: later and sharper
		floor_ticks = 75, -- ticks (60 = one second) a man lies on the grass after the keeper's dive at feet has taken him out (plan 65): any opponent his body touches from the tick he goes down until his slide stops. If the keeper did not get the ball and the man went down inside the penalty area it is a penalty. UP: the man is out of the game longer. DOWN: he is up sooner. 0 = he takes nobody out (and gives no penalty)
		-- parrying
		take_step = 0.25, -- (this repo's) m, INTO HIS HANDS (match/sim/keeper.lua): the most a ball he has caught is moved in a tick on its way into his hands, beyond how his hands move, and from his hands to his chest (the owner, 12 Dec 2026: it was put there at once, up to 1.3 m). 0 = put there at once
		take_ticks = 3, -- the fewest ticks it takes
		parry_restitution = 0.5, -- 0..1, bounce off hands or body. UP: parries fly back out harder. DOWN: they drop nearer him.
		parry_friction = 0.3, -- 0..1, sliding speed lost
		parry_hand_share = 0.3, -- 0..1, the share of his hands' (or body's) UPWARD movement that goes into a parried ball (plan 06); his movement along the ground always counts in full, so a diving parry is still palmed on to that side. UP: a jumping keeper lifts parries higher (1 = all of it, which pops shots met by rising hands straight up). DOWN: his jump adds nothing to the rebound.
		parry_max_loft = 0.5, -- 0..1, the steepest a parried ball may leave, as the upward share of its speed (0.5 = 30 degrees); a steeper one is turned down to it: a shot faster than he could ever hold there (his hold_never speed) keeps its speed and comes back out (a line that runs on into his goal is turned back out first), a softer ball just rises less (plan 06). UP: more parries loop up high. DOWN: they come back out flatter. 1 = no limit.
		parry_max_speed = 14.0, -- m/s, the fastest a ball can come off him (a parry, or one off the back of him); a faster one is slowed to this, on the same line. Slower ones are untouched. UP: hard shots fly further off him. 0 = no limit
		parry_wide_1 = 0.6, -- (this repo's) 0..1, PUSHED WIDE (match/sim/keeper.lua; the owner, 12 Dec 2026: "real keepers either catch or try and push the ball wide and out of danger"): the share of the way a keeper of handling 1 turns a ball he does not hold toward the side of his goal it is on. 0 = it comes off him as off a wall
		parry_wide_10 = 0.95, -- the same at handling 10
		parry_wide_angle = 80, -- degrees off straight out of his goal that he pushes it (90: along his goal line). In 300 shots at the CONTROL HIM keeper, of those he pushed away the share that came to rest in front of his goal (the six-yard box's width, in the box): 75 in a hundred off him as off a wall, 52 at 60 degrees and 11 m/s, 23 at 80 and 14
		parry_wide_speed = 14, -- m/s along the ground, the least a ball he pushes wide goes at (never more than parry_max_speed)
		parry_wide_from = 10, -- m/s: a ball softer than this against him is not pushed wide (it comes off him as it would)
		parry_round_angle = 112, -- degrees off straight out: ROUND THE POST, one he meets near a post goes back over his line outside it, for a corner. 0 = never
		parry_round_room = 0.3, -- m to spare outside the post, at the least, for him to push it round
		parry_scatter = 0.12, -- sideways fraction: largest seeded turn of a parried ball
		contact_cooldown_ticks = 8, -- ticks after a parry in which he cannot catch that same ball (his body always blocks it; a ball someone else has played since is a new ball)
		sweep_step = 0.08, -- m, longest gap between contact checks along the ball's path
		-- after a catch
		hold_ticks = 60, -- ticks he holds the ball before throwing it out
		throw_speed = 12.0, -- m/s
		throw_loft = 0.2, -- vertical share of the throw speed
		throw_cooldown_ticks = 30, -- ticks after the throw in which he cannot catch his own throw (his body always blocks it; a throw blocked back at him is a new ball)
		throw_clear_range = 10.0, -- m: the first stretch of a throw (about to its first bounce) that must be clear. He never throws where an opposing outfield player, running flat out from the release, could get his body to the ball within this distance: he picks the nearest clear direction instead, and keeps hold of the ball only while none is. 0 = throw at his target regardless
		throw_clear_margin = 0.5, -- m of daylight he wants left between that player and the ball at the end of that range (in proportion nearer: none at his hands); allows for the ball slowing down
	},

	sandbox = {
		ball_spawn_x = 25.5, -- m (19.5 m out from the +x goal line: about four player lengths outside the penalty area, where the reference clips' long shots are struck; a shot from here dips in low (kick.shot_climb_ticks). Plan 21; plan 20 had 21.0, 24 m out, from where the reference shot bounces first. Move it with pitch.length to keep the distance)
		ball_spawn_y = -4.0, -- m (4 m to the right of the middle as the screen shows it, inside the right-hand post: a straight shot goes in near that post)
		ball_spawn_mode = 0, -- 0 = respawn on the point above; 1 = in front of player 1
		ball_spawn_ahead = 2.0, -- m ahead of player 1 along his facing (mode 1) [size trial, 22 Nov 2026: was 1.5]
		spawn_inset = 2.0, -- m inside the pitch lines the respawn point is kept
		player_spawn_x = 24.64, -- (24.64 in this repo, with its carry_distance 0.86; football-game's was 25.2 since plan 91, 24.96 before) m (dribble.carry_distance behind the ball spawn; move the two together: he has the ball at his feet at once and can shoot straight from a reset)
		player_spawn_y = -4.0, -- m (in line with the ball)
		player_spawn_dir = 1, -- direction index 1..8 the player faces at start
		keeper_spawn_depth = 1.6, -- m in front of the +x goal line: his set position at the start and after a respawn [size trial, 22 Nov 2026: was 1.2]
		goal_reset_ticks = 90, -- ticks from a goal to the ball respawning
		goal_reset_player = 1, -- 1 = when the ball respawns after a goal the attacker is stood back on his start too, on the ball and facing the goal (the owner, 28 Nov 2026: "can we reset the player position to be on the ball too"). 0 = he stays at halfway, where his run back left him
		dead_reset_ticks = 45, -- ticks a ball lies still in or on a net before respawning
		behind_reset_ticks = 150, -- ticks a ball lies still behind a goal line before respawning
		dead_speed = 0.3, -- m/s, slower than this counts as lying still
		dead_height = 0.5, -- m, a still ball resting higher than this (on the net) is unreachable
		bounds_slack = 1.0, -- m outside the walls before a ball counts as escaped and respawns
		-- CROSSES (plan 68): header practice
		crosses = 0, -- 1 = the kick-about crosses the ball in to wherever you stand, from each wing in turn, again and again. 0 = off
		cross_wait_ticks = 75, -- ticks between a ball that is finished with and the next cross
		cross_show_ticks = 45, -- ticks before that the ball is put down out wide, so you see where it is coming from
		cross_whip = 0.6, -- 0..1, the share of crosses WHIPPED in across the goal at head height, in front of you, to be run onto. 1 = every one
		cross_driven = 0.15, -- 0..1, the share driven in the same way but low, for a volley or a diving header. The rest come to where you stand (the four below)
		cross_whip_speed = 40.0, -- m/s, how hard a whipped or driven one is struck (the owner's clip of 29 Nov 2026: about 40). UP: less time to meet it
		cross_whip_curl = 36.0, -- rad/s of spin, the most one is bent (a kick's is aftertouch.curl_max, 64.5): most toward the goal, some away. 0 = straight
		cross_speed = 21.0, -- m/s along the grass. UP: flatter, faster crosses
		cross_spread = 3.0, -- m: how far from you a cross may be aimed, either way. 0 = straight at you
		cross_low = 0.5, -- m, the lowest the middle of the ball is when it gets to you
		cross_high = 2.8, -- m, the highest
		any_way = 0, -- ANY WAY in the kick-about (this repo's; the team match's is fixture.any_way). 1 = the stick is not snapped to the 8 ways: he faces and runs exactly where it points (match/sim/input.lua, player.lua). 0 = the 8 ways, as football-game has it
	},

	penalty = {
		-- Penalties (plan 66, match/sim/penalty.lua), in the kick-about and the
		-- team match. The kick: the stick to a side as it leaves sends it to
		-- that side of the goal, none (or straight up or back) to the middle; a
		-- tap is soft and low, a hold high and hard; it flies true, with no
		-- curl. The keeper guesses one of the three ways and goes at once.
		pause_ticks = 60, -- ticks (60 = one second) play stands still after the penalty is given, before the ball is on the spot. UP: a longer look at the foul
		cpu_wait_ticks = 90, -- ticks the computer's taker stands over the ball before he takes it (a person's penalty waits for his press for ever). UP: he takes his time
		side_share = 0.7, -- 0..1, how far from the middle of the goal toward a post a penalty sent to that side goes in (1 = the inside of the post). UP: nearer the post
		high_share = 0.75, -- 0..1, the height of the middle of a held (high) penalty as it crosses the goal line, as a share of the bar's height. UP: nearer the bar
		-- the keeper's guess (the owner, 28 Nov 2026: only when the two are badly mismatched)
		mismatch_from = 4.0, -- rating points (1 to 10) between the keeper's agility and the taker's shooting below which the keeper guesses the way of the kick exactly one time in three. Above 9 = never: always one in three. UP: it takes a bigger mismatch to matter
		guess_most = 0.5, -- 0..1, the chance he guesses the way of the kick when he is 9 rating points better than the taker (in a straight line from 1/3 at mismatch_from). 1/3 = no help for a better keeper
		guess_least = 0.2, -- 0..1, the same when the taker is 9 points better than him. 1/3 = no help for a better taker
	},

	attrs = {
		-- Attributes are 0..1; a rating n of 1..10 is (n - 1) / 9. An outfield
		-- player has pace and shooting (HOW MUCH he has of each, never how well he
		-- aims a shot), dribbling and passing; curl is not a rating. The keeper has agility,
		-- speed and handling (plan 64). There is no "control" any more (the
		-- owner, 28 Nov 2026). See match/sim/attrs.lua.
		default = {
			-- the keeper's ratings (plan 64), 0..1: rating n of 1..10 is (n - 1) / 9, so 0.4444444444444444 is a 5. See keeper.react_ticks_1 and after
			agility = 0.4444444444444444, -- how soon he reacts and how quickly he is up again. UP: quicker
			speed = 0.4444444444444444, -- how fast he goes, on his feet and leaving the grass. UP: he covers more of the goal
			handling = 0.4444444444444444, -- the odds of holding what he gets to rather than parrying it. UP: he holds more
			passing = 0.4444444444444444, -- how little his pass or punt strays (kick.error_control; a shot or a finish never strays). UP: straighter
			dribbling = 0.4444444444444444, -- how far ahead the ball may be and still come round with him on a sharp turn (dribble.turn_control_spread; only with dribble.sticky 0), and in a team match how well he keeps it in a challenge (take.skill_spread). UP: he keeps it more
			-- an outfield player's ratings (28 Nov 2026), the same scale: a 10 has all of player.top_speed and kick.power_speed, a 5 (the player the game was tuned with) player.pace_5 and kick.shooting_5 of them
			pace = 0.4444444444444444, -- how fast he runs. UP: faster
			heading = 0.4444444444444444, -- how hard and how true he heads the ball (head.power_5, head.accuracy_5). UP: harder, truer
			volley = 0.4444444444444444, -- how true he volleys it, and kicks it overhead (head.accuracy_5), and how hard he volleys a pass. How hard he strikes the rest is his shooting. UP: truer
			shooting = 0.4444444444444444, -- how hard he strikes the power kick and the finish. UP: harder
		},
	},
}
