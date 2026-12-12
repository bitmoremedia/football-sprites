-- match/config/tuning.lua
-- What a debug overlay needs to know to edit match/config/defaults.lua live:
-- which values are locked, which are whole numbers, which are fractions, and
-- the few ranges that cannot be guessed from the default. match/api.lua reads
-- this; the simulation never does.
--
-- Paths are "section.key" (or "attrs.default.pace"). Anything numeric that is
-- not mentioned here gets a range guessed from its default: 0 up to about
-- four times the default (see match/api.lua).

return {

	-- Fixed for the life of a match: not tunable.
	locked = {
		"sim.hz", -- the tick length is baked into every tick count
		"sim.seed", -- only read when the match is created
		"sim.slots", -- pads are allocated when the match is created
	},

	-- What a locked value may be when a match is created (api.new overrides):
	-- path = { min, max }, whole numbers. A locked value not listed here cannot
	-- be overridden at all (sim.hz: every *_ticks value assumes 60 Hz).
	create = {
		["sim.seed"] = { 0, 4294967295 },
		["sim.slots"] = { 1, 8 },
	},

	-- Whole numbers besides every key ending in "_ticks" (those are found by name).
	whole = {
		"dribble.release_on_stop",
		"dribble.sticky",
		"dribble.prod",
		"dribble.juggle",
		"dribble.steer_touch_ticks",
		"dribble.juggle_after",
		"pass.aim",
		"pass.face_1",
		"through.line_look",
		"through.line_off",
		"pass.face_10",
		"dribble.pivot", -- (plan 91)
		"kick.bar_min_shooting", -- (plan 99: a rating, 1 to 10)
		"sandbox.player_spawn_dir",
		"sandbox.ball_spawn_mode",
		"sandbox.goal_reset_player",
		"keeper.active",
		"keeper.react_ticks_1", -- (plan 64: whole ticks, though not named *_ticks)
		"keeper.react_ticks_10",
		"keeper.getup_ticks_1",
		"keeper.getup_ticks_10",
		"walls.active",
		"slide.on", -- (plan 77)
		"ends.kind_1",
		"ends.kind_2",
	},

	-- Plain fractions: range 0..1.
	unit = {
		"ball.bounce_restitution",
		"ball.bounce_grip_max",
		"ball.bounce_spin_loss",
		"ball.curl_ground_factor",
		"ball.post_restitution",
		"ball.post_friction",
		"ball.net_restitution",
		"ball.net_friction",
		"dribble.body_restitution",
		"dribble.body_friction",
		"aftertouch.diagonal_factor",
		"aftertouch.diagonal_kick_curl",
		"aftertouch.tap_scale",
		"keeper.spin_read_1",
		"keeper.spin_read_10",
		"keeper.cover_fraction",
		"keeper.lean_share",
		"keeper.hold_stretch_cut",
		"keeper.parry_restitution",
		"keeper.parry_friction",
		"penalty.side_share", -- (plan 66)
		"penalty.high_share",
		"penalty.guess_most",
		"penalty.guess_least",
		"walls.restitution",
		"walls.friction",
		"ends.wall_restitution",
		"ends.wall_friction",
		"ends.wall_spin_loss",
		"ends.rail_restitution",
		"ends.rail_friction",
		"ends.rail_spin_loss",
		"ends.goal_keep",
		"attrs.default.agility", -- the keeper's ratings (plan 64): a rating n of 1..10 is (n - 1) / 9
		"attrs.default.speed",
		"attrs.default.handling",
		"attrs.default.passing",
		"attrs.default.dribbling",
		"attrs.default.pace", -- an outfield player's ratings (28 Nov 2026), the same scale
		"attrs.default.shooting",
		"attrs.default.heading",
		"attrs.default.volley",
		"attrs.default.freekicks", -- (team match only, plan 69)
		"free_kick.red_from",
		"free_kick.dip_at",
		"free_kick.dip_width_1",
		"free_kick.dip_width_10",
		"free_kick.dip_rise",
		"free_kick.curl_late",
		"free_kick.wall_cover",
		"free_kick.keeper_shade",
		"free_kick.cpu_miss",
		"slide.foul_back", -- (plan 77: the chances of a foul through the back)
		"slide.foul_diag",
		"slide.foul_side",
	},

	-- Explicit ranges: path = { min, max, step }.
	ranges = {
		["pitch.length"] = { 20, 220, 1 }, -- m (130 in football-game: this repo's pitch is tried bigger)
		["brain_a.risk"] = { 0, 1, 0.05 }, -- team match only: how close a race a ball forward is played into
		["fixture.receive_meet_ticks"] = { -1, 60, 1 }, -- team match only: ticks before a pass to his feet is on him that its man stops coming to meet it (plan 86); -1 = he waits from the strike, as before
		["pass.run_on"] = { 15, 40, 1 }, -- team match only: m beyond the man a pass to his feet is weighted to run on (the rig's "Pass: weighted to run on past him"; plan 86)
		["through.lead_max"] = { 6, 30, 2 }, -- team match only: m beyond the runner the furthest low through ball is aimed (the rig's "Through ball reach")
		["through.late_ticks"] = { 0, 30, 1 }, -- team match only: ticks a low through ball to a man running away may get to him after he gets to its point (plan 88)
		["through.past"] = { 0, 5, 0.25 }, -- team match only: m a low through ball from straight behind its man goes past him (plan 88); 0 = off
		["brain_a.runners"] = { 0, 3, 1 }, -- team match only: men running in behind, one to a channel
		["brain_a.come_short"] = { 0, 2, 1 }, -- team match only: runners who come short toward a man on the ball who cannot reach them (one always stays high; the rig's "Forwards come short")
		["brain_a.pressers"] = { 1, 2, 1 }, -- team match only: men who go to their man on the ball (2 = a pair)
		["brain_a.second_goes_in"] = { 0, 1, 1 }, -- team match only: 1 = the second of the pair goes in for the ball too (the rig's "Second man goes in")
		["brain_a.free_ball"] = { 0, 1, 1 }, -- team match only: 1 = a free ball always has a man of each side going for it (brains/a/brain.lua SOMEBODY ALWAYS GOES); 0 = as before
		["brain_a.person_close_ticks"] = { 0, 60, 1 }, -- team match only: ticks later than the soonest CPU team-mate a person's man at a loose ball may get to it and still have it left to him
		["brain_a.line_high"] = { 0, 0.8, 0.05 }, -- team match only: share of the ball's distance from the back line it steps up further (the rig's "Line height")
		["brain_a.stay_up"] = { 0, 4, 1 }, -- team match only: forwards left up the pitch while the other side has the ball
		["brain_a.throw_offer"] = { 0, 4, 1 }, -- team match only: men nearest the spot who come to offer at our throw-in (new throw-ins)
		["brain_a.takeon_men"] = { 0, 5, 1 }, -- team match only: their men left between him and goal for him to take them on
		["brain_a.takeon_odds"] = { 0, 1, 1 }, -- team match only: 1 = he takes a man on only as far as a challenge can fail (carry.lua THE ODDS)
		["brain_a.curl_gain"] = { 0, 10, 0.1 }, -- team match only: m further from their keeper a bent shot must cross than the straight one
		["brain_a.clear_path_risk"] = { -12, 12, 0.5 }, -- team match only: ticks of clear path a shot needs at full risk
		["brain_a.shot_time_risk"] = { -12, 12, 0.5 }, -- team match only: ticks of time to shoot at full risk
		["brain_a.freedom"] = { 0, 1, 0.05 }, -- team match only: how far a man may leave his place to get free for a pass (the rig's "Freedom")
		["brain_a.free_lane"] = { 0, 32, 0.5 }, -- team match only: m of worth a man offering gives a spot whose line from the ball is clear of their men (plan 78 THE LANE; 0 = the line is not looked at)
		["brain_a.show_step"] = { 0, 8, 0.5 }, -- team match only: m between the points a man offering tries square to a blocked line from the ball (plan 78 HE SHOWS; 0 = never)
		["brain_a.onside"] = { 0, 1, 1 }, -- team match only: 1 = men keep onside while we have the ball (the rig's "Keep onside")
		["brain_a.onside_gap"] = { 0, 6, 0.25 }, -- team match only: m behind their offside line men hold
		["brain_a.run_gap"] = { 0, 15, 0.5 }, -- team match only: m a runner held on their line stands across from their nearest man
		["brain_a.offside_stray"] = { 0, 100, 1 }, -- team match only: about one run in this many strays offside (the rig's "Stray offside 1 in"); 0 = never
		["brain_a.edge"] = { -1, 5, 0.25 }, -- team match only: m inside the lines every point a man off the ball goes to is kept; below 0 = not kept
		["brain_a.one_shape"] = { 0, 2, 1 }, -- team match only: 1 = the side holds one spread shape with and without the ball (the rig's "Team holds one spread shape"); 2 = and its front men still come level with the ball; 0 = as before
		["brain_a.play_stretch"] = { 1, 2, 0.05 }, -- team match only, with one_shape: how far apart the lines stand (the rig's "Room between the lines")
		["brain_a.play_lift"] = { 0, 0.5, 0.02 }, -- team match only, with one_shape: how high up the pitch the whole side plays
		["brain_a.shape_lean"] = { 0, 0.4, 0.01 }, -- team match only, with one_shape: how far the side leans up with the ball and back without it
		["brain_a.phases"] = { 0, 1, 1 }, -- team match only: 1 = a formation's three phase anchors are blended by where the ball is (the rig's "Formations in three phases")
		["brain_a.phase_def"] = { 0, 0.45, 0.01 }, -- team match only, with phases: the ball this far up the pitch or deeper = the defending anchors
		["brain_a.phase_att"] = { 0.55, 1, 0.01 }, -- team match only, with phases: the ball this far up the pitch or beyond = the attacking anchors
		["brain_a.face_first"] = { 0, 1, 1 }, -- team match only: 1 = the computer's man passes only the way he faces, once he has faced it face_ticks (the rig's "Computer turns before it passes")
		["brain_a.face_ticks"] = { 0, 30, 1 }, -- team match only: ticks the computer's man faces the way of his pass before he presses it
		["brain_a.face_through"] = { 0, 2, 1 }, -- team match only: through balls and the facing: 0 = no check, 1 = turn first and judged at the press, 2 = surely inside the sector
		["brain_a.no_turn_back"] = { 0, 1, 1 }, -- team match only: 1 = the computer's man with the ball never turns more than 90 degrees from any way he faced in the last turn_back_ticks (the rig's "Computer never turns back")
		["brain_a.turn_back_ticks"] = { 0, 240, 5 }, -- team match only: ticks a way the computer's man faced with the ball rules out the way behind it
		["brain_a.free_first_turn"] = { 0, 1, 1 }, -- team match only: 1 = the computer's man's first turn after taking the ball is free
		["brain_a.hopeful"] = { 0, 1, 1 }, -- team match only: 1 = at a dead end the computer's man hits a hopeful ball forward instead of turning back
		["brain_a.hopeful_ticks"] = { 0, 60, 1 }, -- team match only: ticks an opponent must be from the computer's man for a dead end (hopeful ball)
		["brain_a.slide"] = { 0, 1, 1 }, -- team match only: 1 = the computer's men slide in (plan 77)
		["fixture.mates_clear"] = { 0, 1, 1 }, -- team match with a person: 1 = your computer-run team-mates may head or volley a clearance in their own box (plan 82 A); 0 = they never play the ball with a button
		["fixture.cpu_heads"] = { 0, 1, 1 }, -- team match only: 1 = the computer's men head and volley (plan 81); 0 = only a person's press is ever a header
		["brain_a.head_beat"] = { -20, 20, 1 }, -- team match only: ticks our man clearing a ball in the air may meet it after their soonest man and still go (plan 81)
		["brain_a.head_cross"] = { 0, 1, 1 }, -- team match only: 1 = the man our cross is for goes to his point and goes for goal every way a person can (plan 89); 0 = as before
		["brain_a.head_cross_early"] = { 0, 30, 1 }, -- team match only: ticks before the ball is nearest his point our cross's man may meet it (plan 89)
		["brain_a.cross_ready"] = { 0, 6, 0.25 }, -- team match only: how readily the computer crosses (plan 81); 0 = as before
		["brain_a.slide_min"] = { 0, 6, 0.1 }, -- team match only: m the ball must be from him for a slide
		["brain_a.slide_share"] = { 0.1, 1, 0.05 }, -- team match only: share of the slide's length within which it must reach the ball
		["brain_a.slide_patience"] = { 0, 120, 1 }, -- team match only: ticks he would be on the ball on his feet within which he does not slide
		["brain_a.slide_wait"] = { 0, 600, 10 }, -- team match only: ticks between two slides of the same man
		["brain_b.balance"] = { 0, 1, 0.05 }, -- team match only, brain b: share of the move of the middle of his patch a man follows toward a hole (0 = the anchors alone)
		["brain_b.block_room"] = { 0, 30, 0.5 }, -- team match only, brain b: m the box round the side's spots is grown by for the patches
		["brain_b.shift_max"] = { 0, 30, 0.5 }, -- team match only, brain b: m the furthest a man moves off his spot
		["brain_b.cut_ticks"] = { 1, 60, 1 }, -- team match only, brain b: ticks between two cuts of one man's move
		["fixture.keep_in"] = { 0, 1, 1 }, -- team match only: 1 = a CPU man off the ball is never run over a line
		["fixture.watch_ball"] = { 0, 1, 1 }, -- team match only: 1 = a standing CPU man turns to face the ball
		["fixture.watch_keep"] = { 0, 1, 0.01 }, -- team match only: how near his facing the ball must stay for him to keep it
		["pitch.width"] = { 15, 120, 1 }, -- m (100 in football-game)
		["pitch.goal_width"] = { 1, 24, 0.02 }, -- m (to 24: goals up to twice football-game's, play/match.lua GOAL)
		["pitch.bar_height"] = { 0.5, 7, 0.02 }, -- m (to 7: as goal_width)
		["pitch.goal_depth"] = { 0.5, 4, 0.05 }, -- m
		["pitch.post_radius"] = { 0.01, 0.3, 0.005 }, -- m
		["pitch.pole_out"] = { 0, 3, 0.05 }, -- m
		["pitch.pole_radius"] = { 0, 0.2, 0.0025 }, -- m, 0 = no poles
		["pitch.pole_back_1"] = { 0, 4, 0.05 }, -- m
		["pitch.pole_height_1"] = { 0, 8, 0.01 }, -- m
		["pitch.pole_back_2"] = { 0, 4, 0.05 }, -- m
		["pitch.pole_height_2"] = { 0, 8, 0.01 }, -- m
		["pitch.margin"] = { 3, 15, 0.5 }, -- m
		["pitch.oval_along"] = { 0.3, 1, 0.01 }, -- 1 = round circle and arcs
		["ball.radius"] = { 0.05, 0.5, 0.005 }, -- m
		-- gravity has a floor: with none the walls (which have no ceiling) cannot
		-- keep a lofted ball playable
		["ball.gravity"] = { 2, 60, 0.5 }, -- m/s^2
		["ball.max_speed"] = { 20, 100, 1 }, -- m/s
		["ball.sweep_step"] = { 0.01, 0.1, 0.005 }, -- m
		["player.stick_deadzone"] = { 0, 0.9, 0.01 },
		-- not below his body: under player.body_radius + ball.radius (0.74 m)
		-- the sim uses that instead, so smaller values would all feel the same
		["dribble.gather_radius"] = { 0.75, 4, 0.05 }, -- m
		["dribble.gather_height"] = { 0, 2, 0.05 }, -- m
		["dribble.settle_ticks"] = { 1, 30, 1 },
		["dribble.carry_distance"] = { 0.05, 2, 0.01 }, -- m (from 0.05 for the spike of plan 91, was 0.2)
		["dribble.pivot"] = { 0, 2, 1 }, -- (plan 91)
		["dribble.push_distance"] = { 0.05, 2, 0.01 }, -- m
		["dribble.turn_reach_45"] = { 0, 4, 0.01 }, -- m
		["dribble.turn_reach_90"] = { 0, 4, 0.01 }, -- m
		["dribble.turn_reach_135"] = { 0, 4, 0.01 }, -- m
		["dribble.turn_reach_180"] = { 0, 4, 0.01 }, -- m
		["dribble.turn_control_spread"] = { 0, 2, 0.05 },
		["dribble.turn_drag_ticks"] = { 1, 30, 1 },
		["dribble.turn_window_ticks"] = { 0, 30, 1 },
		["dribble.release_on_stop"] = { 0, 1, 1 },
		["dribble.stop_grace_ticks"] = { 0, 30, 1 },
		["dribble.regather_lockout_ticks"] = { 0, 120, 1 },
		["dribble.lose_radius"] = { 0.5, 8, 0.05 }, -- m
		["dribble.sticky"] = { 0, 1, 1 },
		["dribble.prod"] = { 0, 1, 1 },
		["dribble.prod_distance"] = { 0, 2, 0.01 }, -- m
		["dribble.prod_stride"] = { 1, 20, 0.01 }, -- m
		["dribble.prod_at"] = { 0, 1, 0.01 },
		["dribble.juggle"] = { 0, 1, 1 },
		["dribble.juggle_after"] = { 1, 3000, 1 }, -- ticks
		["dribble.juggle_gravity"] = { 1, 40, 0.1 }, -- m/s^2
		["dribble.steer_radius"] = { 0, 8, 0.01 }, -- m
		["dribble.steer_touch_ticks"] = { 1, 60, 1 },
		["dribble.steer_touch_step"] = { 0, 3, 0.01 },
		["ball.net_drag_up"] = { 0, 60, 0.1 },
		["dribble.juggle_touch"] = { 0, 2, 0.01 }, -- m
		["dribble.juggle_volley"] = { 0.2, 2, 0.01 }, -- m
		["dribble.juggle_rise"] = { 0.1, 4, 0.01 }, -- m
		["dribble.juggle_foot_side"] = { 0, 1, 0.01 }, -- m
		["dribble.juggle_knee_z"] = { 0, 3, 0.01 }, -- m
		["dribble.juggle_knee_lead"] = { 0, 2, 0.01 }, -- m
		["dribble.juggle_knee_side"] = { 0, 1, 0.01 }, -- m
		["dribble.juggle_head_z"] = { 0, 4, 0.01 }, -- m
		["dribble.juggle_head_lead"] = { 0, 2, 0.01 }, -- m
		["dribble.prod_from"] = { 0, 1, 0.01 },
		-- not below 2: at 1 the press tick itself is already the power kick, so
		-- no press could be a pass. 30 is half a second, already a slow button
		["kick.hold_ticks"] = { 2, 30, 1 },
		["kick.watch_ticks"] = { 0, 90, 1 }, -- ticks he stands after a power kick (plan 14)
		["fixture.segment_edge"] = { 0, 10, 0.5 }, -- team match with a custom formation: m in from the lines the segments are cut (plan 74)
		["fixture.segment_room"] = { 0, 40, 1 }, -- team match with a custom formation: m outside the box round the ten anchors that a segment stops (plan 74)
		["fixture.segment_use"] = { 0, 1, 0.05 }, -- team match with a custom formation: share of the way to his segment's edge a whole move takes him (plan 74)
		["fixture.no_deflect"] = { 0, 1, 1 }, -- team match: 1 = the ball never bounces off an outfield man (match/sim/dribble.lua THE BALL NEVER HITS A MAN)
		["fixture.intercept_radius"] = { 0, 1.35, 0.05 }, -- team match: m, how near the other side's moving ball must pass for a man to take it (match/sim/dribble.lua A PASS RUNS ON PAST HIM); 0 = the whole gather zone
		["fixture.intercept_speed"] = { 0, 40, 1 }, -- team match: m/s, the other side's ball at least this fast runs on past him unless it is within intercept_radius
		["fixture.no_cut_out"] = { 0, 1, 1 }, -- team match: 1 = nobody of the other side can take or go for a pass on its way (match/sim/fixture.lua A PASS IS NEVER CUT OUT); the rig's "A pass is never cut out"
		["fixture.ball_through_men"] = { 0, 1, 1 }, -- team match, with no_cut_out: 1 = a pass runs on through a man of the other side; 0 = one that comes to his feet is his (match/sim/dribble.lua AT HIS FEET IT IS HIS)
		["fixture.pass_stride_ticks"] = { 0, 60, 1 }, -- team match, with ball_through_men 0: ticks of running that count when the computer asks whether a man is in a pass's way
		["through.high_min"] = { 0, 45, 1 }, -- team match: m, the nearest team-mate (and landing) of the high through ball (match/sim/through.lua THE HIGH BALL IS A LONG BALL FORWARD)
		["through.from_feet"] = { 0, 1, 1 }, -- team match only: 1 = a person's Triangle goes as he lets go (low) or from his feet at the hold (high), never one grown out of the other (the rig's "High through ball struck from his feet"); 0 = the low ball on the press, grown into the high ball
		["through.high_per_m"] = { 0, 0.5, 0.005 }, -- team match: m of top per m of the lofted through ball's length beyond its shortest (high_min; plan 84); 0 = one fixed height
		["through.high_low"] = { 1, 12, 0.05 }, -- team match: m, the top of the shortest lofted through ball (plan 84)
		["through.high_fastest"] = { 0, 60, 1 }, -- team match: m/s, the quickest a lofted through ball is struck over the grass; longer ones go higher (plan 84); 0 = no limit
		["through.high_top"] = { 1, 20, 0.5 }, -- team match: m, the highest top of a high through ball
		["through.high_zone"] = { 0, 90, 1 }, -- team match: m from the goal line, the final third, where the high ball may go any way
		["through.high_forward"] = { -1, 1, 0.05 }, -- team match: share of the high through ball's way that must be up the pitch outside the final third; -1 = any way
		["through.cross"] = { 0, 1, 1 }, -- team match: 1 = in the final third the high ball is the cross to a man in the box (match/sim/through.lua THE CROSS)
		["through.cross_per_m"] = { 0, 0.4, 0.01 }, -- team match: m of height per m of length of the cross; 0 = it flies as the high ball
		["through.cross_low"] = { 1, 10, 0.5 }, -- team match: m, the lowest top of a cross
		["through.cross_top"] = { 1, 12, 0.5 }, -- team match: m, the highest top of a cross
		["through.cross_fastest"] = { 0, 60, 1 }, -- team match: m/s, the quickest a cross goes over the grass; longer ones go higher (plan 83); 0 = no limit
		["through.cross_pace"] = { 1, 2, 0.05 }, -- team match: how many times as quickly as a plain arc the cross flies its arc (plan 83); 1 = a plain arc
		["through.cross_meet"] = { 0, 3, 0.1 }, -- team match: m, the bottom of the ball where the cross meets its man
		["through.cross_off_line"] = { 0, 20, 0.5 }, -- team match: m from their goal line the cross never meets its man nearer than
		["through.cross_margin"] = { 0, 10, 0.5 }, -- team match: m outside the penalty area a man still counts as in the box for the cross
		["through.cross_arc"] = { 0, 1, 0.05 }, -- team match: share, as through.arc, of the cross's look for a man in the box
		["through.cross_back"] = { 0, 90, 1 }, -- team match: m further from their goal than the ball the cross's fallback may go
		["through.cross_front_share"] = { 0, 1, 0.05 }, -- team match: share of crosses to a man put in front of him (plan 87, the roll)
		["through.cross_low_share"] = { 0, 1, 0.05 }, -- team match: share of crosses to a man played low, to be volleyed (plan 87, the roll)
		["through.cross_front_by"] = { 0.5, 6.5, 0.25 }, -- team match: m goal side of him an in-front cross comes down through head height
		["through.cross_low_meet"] = { 0.2, 1.0, 0.05 }, -- team match: m, the bottom of the ball where a low cross gets to him
		["fixture.any_way"] = { 0, 1, 1 }, -- team match only (this repo's spike): 1 = a person's stick is not snapped to the 8 ways
		["fixture.any_way_cpu"] = { 0, 1, 1 }, -- team match only (this repo's spike): 1 = the computer's men run any way at all
		["fixture.any_turn_cpu"] = { 0, 45, 0.5 }, -- team match only: degrees a tick the computer's thumb turns the stick at the most (0 = no thumb)
		["fixture.any_react_cpu"] = { 0, 30, 1 }, -- team match only: ticks a change of mind is asked before the thumb follows it
		["fixture.any_back_cpu"] = { 0, 30, 1 }, -- team match only: ticks before it turns back the other way
		["fixture.any_flip_cpu"] = { 30, 180, 1 }, -- team match only: degrees round beyond which it lets go and pushes again
		["fixture.any_gap_cpu"] = { 0, 20, 1 }, -- team match only: ticks from letting go to pushing another way
		["fixture.any_curl_from"] = { 0, 44, 1 }, -- team match only: degrees off the kick's line within which a stick not snapped bends nothing
		["fixture.any_curl_full"] = { 1, 90, 1 }, -- team match only: degrees off it from which it bends all it can
		["fixture.steady"] = { 0, 0.92, 0.01 }, -- team match only: cosine of the angle within which a computer-run man keeps his direction (the rig's "Computer's men keep their direction"); 0 = the nearest way every tick, as before
		["fixture.out_wait_ticks"] = { 0, 600, 10 }, -- team match only: ticks a ball that has gone out runs on before its restart (the rig's "Ball out: wait before the restart")
		["fixture.switch_their_first"] = { 0, 20, 0.5 }, -- team match: m; a loose ball their man gets first: control goes to your man nearest where he gets it, if this much nearer than the one you have (match/sim/fixture.lua THEIR MAN GETS IT FIRST). 0 = off
		["fixture.switch_route"] = { 0, 40, 1 }, -- team match: m, defending: your man is kept while goal side and this near the line from the ball to your goal (match/sim/fixture.lua THE MAN ON THE WAY TO GOAL)
		["fixture.switch_min_defend_ticks"] = { 0, 300, 5 }, -- team match: ticks between two automatic switches while defending
		["fixture.switch_at_pass"] = { 0, 1, 1 }, -- team match: 1 = you are on the man your pass is for from its strike, the game running him to it until you push the stick a new way (match/sim/fixture.lua ON THE RECEIVER AT THE PASS); 0 = on the passer until he has it
		["fixture.switch_hold_ticks"] = { 0, 120, 5 }, -- team match: ticks at least between two automatic switches, and none for their pass on its way (match/sim/fixture.lua THE HOLD AFTER A SWITCH); 0 = switch_min_ticks / switch_min_defend_ticks as before
		["fixture.switch_tri_best"] = { 0, 1, 1 }, -- team match: 1 = Triangle gives the man best placed for the ball (goal side first while they have it, then soonest to it); 0 = the nearest
		["fixture.switch_tri"] = { 0, 1, 1 }, -- team match: 1 = Triangle without the ball switches your man (plan 80: 0, it does nothing)
		["fixture.switch_best"] = { 0, 1, 1 }, -- team match: 1 = you are always on the best placed man (match/sim/fixture.lua THE BEST PLACED MAN); 0 = the rules of plan 79
		["fixture.switch_behind_ticks"] = { 0, 120, 1 }, -- team match: ticks a man coming at their man from behind is counted later
		["fixture.switch_better_ticks"] = { 0, 120, 1 }, -- team match: ticks better placed another man must be before you are moved to him
		["fixture.switch_closing_ticks"] = { 0, 120, 1 }, -- team match: ticks more while your man is running toward his challenge
		["fixture.switch_sure_ticks"] = { 0, 60, 1 }, -- team match: ticks in a row another man must be clearly better placed before you are moved to him
		["fixture.switch_new_ticks"] = { 0, 60, 1 }, -- team match: ticks within which your man counts as the best placed at a new state of play
		["fixture.switch_new_sure_ticks"] = { 0, 30, 1 }, -- team match: ticks running a man must be the best placed at a new state of play before you are moved to him
		["fixture.loose_speed"] = { 0, 30, 0.5 }, -- team match, with no_cut_out: m/s, a pass on the grass slower than this is a loose ball
		["fixture.celebrate_spread_ticks"] = { 0, 120, 1 }, -- team match: ticks over which the scorer's team-mates start their cheer after a goal (plan 79)
		["fixture.shot_through"] = { 0, 1, 1 }, -- team match: 1 = a shot runs through the shooter's own men (match/sim/dribble.lua A SHOT RUNS THROUGH HIS OWN SIDE, plan 79)
		["fixture.pass_max_ticks"] = { 30, 600, 10 }, -- team match, with no_cut_out: ticks, the longest a pass is on its way
		["fixture.pass_through"] = { 0, 1, 1 }, -- team match: 1 = outfield bodies pass through each other (match/sim/contact.lua PASSING THROUGH)
		["pass.aim"] = { 0, 2, 1 }, -- team match: 1 = a person's man aims by his own funnel (match/sim/funnel.lua HIS AIM); 2 = and the computer's men's funnel is as wide as their passing says
		["through.line_look"] = { 0, 90, 1 }, -- team match only: degrees round the way a person's man faces that a team-mate may stand and be tried for his low through ball (the ball that leaves nearest his line); 0 = the man his tap would find
		["through.line_off"] = { 0, 60, 1 }, -- team match only: degrees a through ball for a man no ball passes for counts as further off his line
		["pass.face_1"] = { 0, 300, 1 }, -- ticks on the ball, facing his pass, before the computer's man of passing 1 plays it (0 with face_10 0 = brain_a.face_ticks for everybody)
		["pass.face_10"] = { 0, 300, 1 }, -- and a 10
		["pass.aim_lo"] = { 1, 89, 1 }, -- degrees either side: the funnel of a passing of 1
		["pass.aim_hi"] = { 1, 89, 1 }, -- and of a 10
		["pass.aim_range"] = { 5, 80, 1 }, -- m: how far it reaches
		["pass.aim_far"] = { 0, 2, 0.05 }, -- degrees a metre
		["pass.aim_block"] = { 0, 45, 1 }, -- degrees a man of theirs in the way counts as
		["pass.aim_lane"] = { 0, 5, 0.1 }, -- m
		["pass.arc"] = { 0, 1, 0.01 }, -- team match: share, the tap's funnel (1 = the front half); the rig's "Pass funnel width"
		["pass.arc_wide"] = { 0, 2, 0.05 }, -- team match: share, the tap's wide look when its funnel is empty (match/sim/seek.lua THE WIDE LOOK); 1 = the front half, 2 = all round
		["pass.keeper"] = { 0, 1, 1 }, -- team match: 1 = a tap finds his own keeper too, who plays a ball kicked to him with his feet (plan 82 B, match/sim/back_pass.lua)
		["brain_a.back_keeper"] = { 0, 1, 1 }, -- team match only: 1 = the computer's man passes back to his keeper, seldom (plan 82 B, brains/a/pass.lua)
		["keeper.out_run_speed"] = { 0, 15, 0.1 }, -- m/s (plan 82 C, a keeper out of his area runs back)
		["keeper.feet_free_ticks"] = { 0, 60, 1 }, -- team match: ticks (plan 82 B, the computer's keeper's pass with his feet)
		["keeper.feet_press_ticks"] = { 0, 120, 1 }, -- team match: ticks (plan 82 B, pressed: the long kick)
		["pass.lead"] = { 0, 1, 1 }, -- team match: 1 = a tap to a man leads him on his run, as before plan 47 (match/sim/seek.lua WHERE)
		["fixture.receive"] = { 0, 1, 1 }, -- team match: 1 = the man a tap to his feet is for is the game's until he has it (match/sim/receive.lua)
		["fixture.receive_line"] = { 0, 1.35, 0.05 }, -- m (never above dribble.gather_radius's 1.35)
		["fixture.throw_in_new"] = { 0, 1, 1 }, -- team match: 1 = the new throw-in (match/sim/restart.lua THE NEW THROW-IN)
		["fixture.keeper_throw_to_man"] = { 0, 1, 1 }, -- team match: 1 = the keeper throws to a man (match/sim/keeper_throw.lua)
		["fixture.keeper_yours"] = { 0, 1, 1 }, -- team match: 1 = your stick and button are your keeper's while he holds the ball (plan 60)
		["fixture.goal_kick_ground"] = { 0, 1, 1 }, -- team match: 1 = a goal kick is taken off the ground from the edge of the goal area (plan 62)
		["fixture.goal_kick_across"] = { 0, 1, 0.1 },
		["free_kick.aim_swing_ticks"] = { 40, 600, 4 },
		["free_kick.aim_swing"] = { 1, 20, 0.5 },
		["free_kick.keeper_shade"] = { -0.5, 0.5, 0.05 },
		["free_kick.sight_past"] = { -10, 8, 0.5 },
		["free_kick.fill_ticks"] = { 15, 120, 1 }, -- (plan 69)
		["fixture.goal_kick_clear"] = { 0, 1, 1 }, -- team match: 1 = the other side is kept out of the penalty area at a goal kick (plan 63)
		["fixture.restart_yours"] = { 0, 1, 1 }, -- team match: 1 = your throw-in and corner are yours to take (plan 61)
		["keeper.throw_yours_speed"] = { 8, 24, 1 },
		["keeper.throw_sharp_range"] = { 0, 60, 1 }, -- team match: m (plan 79, the sharp throw to feet)
		["keeper.throw_man_hang"] = { 0.3, 2, 0.05 }, -- team match: s, the longest a throw to a man stays up before it first lands
		["fixture.switch_closer"] = { 0, 1, 1 }, -- team match with a person: 1 = control only moves to a nearer man (match/sim/fixture.lua SWITCHING rule 6, THE NEARER MAN)
		["fixture.switch_keep"] = { 0, 15, 0.5 }, -- m
		["kick.press_strike"] = { 0, 1, 1 }, -- team match, a person's kick: 1 = the ball leaves on the press (kick.lua THE PRESS STRIKE)
		["kick.shot_from_feet"] = { 0, 2, 1 }, -- team match only: 1 = a press facing goal where a hold is the shot is the kick-about's button (the rig's "Shot struck from his feet"); 2 = every press there; 0 = the ball leaves on the press and grows into the shot
		["kick.hold_from_feet"] = { 0, 2, 1 }, -- team match only: 2 = nothing leaves on the press, a hold is never a pass (plan 73); 1 = a held kick is always struck from his feet the way he faces, and a press is the pass at once only while he faces a team-mate (the rig's "Held kick always from his feet"); 0 = the pass leaves on every press and a hold grows it into the long kick
		["kick.press_aim"] = { 0, 2, 1 }, -- team match, a person's tap where a hold would be the shot: 0 = turned to its man on the release, 1 = on the press unless a shot that way could be on target, 2 = always on the press (kick.lua THE OPEN BALL GOES TO ITS MAN AT ONCE)
		["kick.press_aim_wide"] = { 0, 40, 0.5 }, -- team match, with press_aim 1: m from the goal's middle that still counts as facing the goal
		-- grass friction (plan 05): wide enough to reach the old values (1.5, 0.4)
		["ball.roll_decel"] = { 0, 30, 0.1 }, -- m/s^2
		["ball.roll_drag"] = { 0, 1, 0.01 }, -- 1/s
		["ball.curl_strength"] = { 0, 0.1, 0.001 }, -- the curl itself since plan 12 (0.016)
		["ball.spin_decay"] = { 0, 20, 0.5 }, -- 1/s
		["ball.lift_decay"] = { 0, 10, 0.1 }, -- 1/s
		["kick.pass_speed"] = { 5, 30, 0.5 }, -- m/s
		["kick.pass_loft"] = { 0, 0.9, 0.01 },
		["kick.power_speed"] = { 15, 50, 0.5 }, -- m/s
		["kick.shooting_1"] = { 0.3, 1, 0.01 },
		["kick.shooting_5"] = { 0.3, 1, 0.01 },
		["player.pace_1"] = { 0.3, 1, 0.01 },
		["player.pace_5"] = { 0.3, 1, 0.01 },
		["kick.loft_max"] = { 0.1, 0.99, 0.01 },
		-- how high a kick goes, by where he stands (plan 19)
		["kick.punt_short"] = { 0, 40, 1 }, -- m (plan 71)
		["kick.punt_min_pitch"] = { 0, 150, 1 }, -- m of pitch length (plan 22)
		["kick.punt_loft"] = { 0, 0.9, 0.01 },
		["kick.shot_top"] = { 0.6, 6.5, 0.01 }, -- m (to 6.5, and by 0.01: under a bar up to twice football-game's, play/match.lua GOAL)
		["ball.net_lift"] = { 0, 1, 0.05 }, -- share of the pace into the net that becomes rise (plan 38)
		["ball.net_give"] = { 0, 1, 0.05 }, -- m a full shot pushes the net out (plan 40). 0 = a dead wall
		["ball.net_return"] = { 1, 20, 0.5 }, -- how quickly the net brings the ball back
		["ball.net_wobble"] = { 0, 0.95, 0.05 }, -- how springy it is as it settles
		["ball.net_recoil"] = { 0, 1, 0.01 }, -- share of the net's pull along itself left once the ball has stopped along it. 1 = a spring both ways
		["ball.bar_in_pace"] = { 0, 1.5, 0.05 }, -- 0 off; 1 keeps all its pace (plan 37)
		["ball.bar_in_land"] = { 0, 0.6, 0.05 }, -- m beyond the line
		["kick.bar_shot"] = { 0, 2, 1 }, -- 0 off, 1 in off the bar, 2 back off the bar (plan 33)
		["kick.bar_in_top"] = { 2.8, 7.5, 0.01 }, -- m (to 7.5: as shot_top)
		["kick.bar_chance"] = { 0, 1, 0.01 }, -- 0 never; in off the bar now and then (plan 99)
		["kick.bar_min_shooting"] = { 1, 10, 1 }, -- rating, 1 to 10
		["kick.bar_out_top"] = { 3.2, 8, 0.01 }, -- m (to 8: as shot_top)
		["kick.punt_lift"] = { 0, 3, 0.05 }, -- times gravity
		["kick.shot_climb_ticks"] = { 1, 60, 1 },
		["kick.shot_jump"] = { 0, 1, 0.05 },
		["kick.shot_climb_min_ticks"] = { 1, 60, 1 },
		["kick.shot_free_rise"] = { 0, 1, 0.05 },
		["kick.shot_carry"] = { 5, 100, 1 }, -- m (plan 72)
		["kick.shot_carry_5"] = { 0.1, 1, 0.01 },
		["kick.shot_carry_1"] = { 0.1, 1, 0.01 },
		["kick.shot_hold_ticks"] = { 1, 240, 1 }, -- the longest a shot flies level (plan 28)
		["kick.finish_range"] = { 0, 30, 0.25 }, -- m
		["kick.finish_speed"] = { 5, 50, 0.5 }, -- m/s
		["kick.finish_loft"] = { 0, 0.9, 0.01 },
		-- the chip (plan 67)
		["kick.chip_ticks"] = { 0, 30, 1 }, -- 0 = no chip
		["kick.chip_range"] = { 0, 30, 0.25 }, -- m; 0 = the finish zone alone
		["kick.chip_top"] = { 0.8, 7.0, 0.05 }, -- m, the ball's middle
		["kick.chip_top_near"] = { 0.8, 7.0, 0.05 }, -- m, the ball's middle, struck at the line
		["kick.chip_climb_ticks"] = { 4, 40, 1 }, -- ticks from his foot to the top
		["kick.chip_jump"] = { 0, 1, 0.05 },
		["kick.chip_read_top"] = { 0.8, 7.0, 0.05 }, -- m, the ball's middle
		["kick.chip_drop"] = { 0.3, 2.8, 0.05 }, -- m, the ball's middle at the line
		["kick.chip_even"] = { 0, 1, 0.05 },
		["kick.chip_point"] = { 0, 0.2, 0.005 },
		["kick.chip_least"] = { 0, 1, 0.05 },
		["kick.chip_most"] = { 0, 1, 0.05 },
		["kick.chip_near"] = { 0, 20, 0.5 }, -- m (plan 79)
		["kick.chip_far"] = { 0, 20, 0.5 }, -- m (plan 79)
		-- the sliding tackle (plan 77, team match only)
		["slide.on"] = { 0, 1, 1 },
		["slide.speed_k"] = { 0.5, 2.5, 0.05 },
		["slide.decel"] = { 5, 100, 1 }, -- m/s each second
		["slide.down_ticks"] = { 0, 90, 1 },
		["slide.rise_ticks"] = { 1, 60, 1 },
		["slide.knock_speed"] = { 2, 40, 0.5 }, -- m/s
		["slide.ball_high"] = { 0, 2.5, 0.05 }, -- m
		["slide.floor_ticks"] = { 1, 240, 1 },
		-- headers (plan 68)
		["head.window"] = { 1, 40, 1 },
		["head.low"] = { 0.5, 2.5, 0.05 }, -- m
		["head.waist"] = { 0.3, 2, 0.05 }, -- m
		["head.volley_low"] = { 0, 1, 0.05 }, -- m
		["head.near"] = { 0.3, 3, 0.05 }, -- m
		["head.front"] = { -1, 2, 0.05 }, -- m
		["head.behind"] = { 0, 2, 0.05 }, -- m
		["head.jump_height"] = { 0.3, 3, 0.05 }, -- m
		["head.jump_ticks"] = { 5, 40, 1 },
		["head.jump_speed"] = { 0, 20, 0.5 }, -- m/s
		["head.jump_carry"] = { 0, 1, 0.05 },
		["head.over"] = { 0, 1.5, 0.05 }, -- m
		["head.land_ticks"] = { 0, 60, 1 },
		["head.reach_side"] = { 0, 3, 0.05 }, -- m (plan 85)
		["head.dive_reach"] = { 0, 10, 0.1 }, -- m
		["head.dive_speed"] = { 1, 30, 0.5 }, -- m/s
		["head.dive_min_ticks"] = { 1, 30, 1 },
		["head.dive_least"] = { 0, 30, 0.5 }, -- m/s
		["head.dive_follow"] = { 0, 30, 0.5 }, -- m/s
		["head.dive_low"] = { 0.3, 2, 0.05 }, -- m
		["head.dive_high"] = { 0.5, 3, 0.05 }, -- m
		["head.dive_meet"] = { 0, 1, 0.05 }, -- m
		["head.over_high"] = { 1, 3.5, 0.05 }, -- m
		["head.over_speed"] = { 0, 20, 0.5 }, -- m/s
		["head.over_lean"] = { 0, 1, 0.05 }, -- m
		["head.foot"] = { 0, 2, 0.05 }, -- m
		["head.volley_speed"] = { 0, 20, 0.5 }, -- m/s
		["head.gravity"] = { 5, 60, 1 }, -- m/s^2
		["head.slide_decel"] = { 0, 100, 1 }, -- m/s^2
		["head.down_ticks"] = { 0, 90, 1 },
		["head.rise_ticks"] = { 1, 60, 1 },
		["head.early_ticks"] = { 0, 60, 1 },
		["head.miss_high"] = { 1, 10, 0.1 }, -- m
		["head.power_1"] = { 0.3, 1, 0.01 },
		["head.power_5"] = { 0.3, 1, 0.01 },
		["head.accuracy_1"] = { 0, 1, 0.01 },
		["head.accuracy_5"] = { 0, 1, 0.01 },
		["head.shot_speed"] = { 5, 50, 0.5 }, -- m/s
		["head.shot_drop"] = { 0, 1.2, 0.05 },
		["head.post_room"] = { 0, 2, 0.05 }, -- m
		["head.down_most"] = { 0, 30, 0.5 }, -- m/s
		["head.pass_speed"] = { 5, 40, 0.5 }, -- m/s
		["head.pass_rise"] = { 0, 15, 0.5 }, -- m/s
		["head.clear_speed"] = { 5, 40, 0.5 }, -- m/s
		["head.clear_rise"] = { 0, 20, 0.5 }, -- m/s
		["head.volley_power"] = { 0.3, 1.5, 0.05 },
		["head.volley_base"] = { 0, 2.5, 0.05 }, -- m
		["head.volley_share"] = { 0, 1.5, 0.05 },
		["head.volley_pass_speed"] = { 5, 40, 0.5 }, -- m/s
		["head.curl_ticks"] = { 0, 60, 1 },
		["head.curl_full_ticks"] = { 1, 30, 1 },
		["sandbox.crosses"] = { 0, 1, 1 },
		["sandbox.any_way"] = { 0, 1, 1 }, -- the kick-about only (this repo's): 1 = the stick is not snapped to the 8 ways
		["aftertouch.any_curl_from"] = { 0, 44, 1 }, -- the kick-about (the team match has fixture.any_curl_from): degrees off the kick's line within which a stick not snapped bends nothing
		["aftertouch.any_curl_full"] = { 1, 90, 1 }, -- the kick-about (the team match has fixture.any_curl_full): degrees off it from which it bends all it can
		["sandbox.cross_wait_ticks"] = { 1, 300, 5 },
		["sandbox.cross_show_ticks"] = { 0, 200, 5 },
		["sandbox.cross_whip"] = { 0, 1, 0.1 },
		["sandbox.cross_driven"] = { 0, 1, 0.05 },
		["sandbox.cross_whip_speed"] = { 15, 55, 1 }, -- m/s
		["sandbox.cross_whip_curl"] = { 0, 100, 2 }, -- rad/s
		["sandbox.cross_speed"] = { 8, 40, 0.5 }, -- m/s
		["sandbox.cross_spread"] = { 0, 10, 0.5 }, -- m
		["sandbox.cross_low"] = { 0.3, 4, 0.1 }, -- m
		["sandbox.cross_high"] = { 0.3, 5, 0.1 }, -- m
		-- up to one second; 0 switches aftertouch off
		["aftertouch.window_ticks"] = { 0, 60, 1 },
		["aftertouch.curl_turn"] = { 0, 1, 0.01 }, -- 0.12 since plan 12 (a nudge; the spin does the bending)
		-- not above the default ball.max_spin: more spin than that is cut off
		["aftertouch.curl_max"] = { 0, 120, 1 }, -- rad/s
		["keeper.active"] = { 0, 1, 1 },
		["walls.active"] = { 0, 1, 1 },
		["ends.kind_1"] = { 0, 2, 1 }, -- 0 = net goal, 1 = wall with a painted goal, 2 = railing
		["ends.kind_2"] = { 0, 2, 1 },
		["ends.wall_height"] = { 1, 20, 0.5 }, -- m
		["keeper.body_radius"] = { 0.1, 1.0, 0.01 }, -- m
		["keeper.throw_loft"] = { 0, 0.9, 0.01 },
		["keeper.sweep_step"] = { 0.02, 0.3, 0.01 }, -- m
		["keeper.predict_ticks"] = { 10, 300, 1 },
		["keeper.wide_margin"] = { 0, 10, 0.1 }, -- m
		["keeper.dive_ticks"] = { 1, 99, 1 },
		["keeper.rush_zone"] = { 0, 3, 0.05 },
		["keeper.rush_beside"] = { 0, 1, 0.05 }, -- share of his own length
		["keeper.feet_slide"] = { 0, 1, 0.05 }, -- share of his coming-out pace
		["keeper.smother_ticks"] = { 1, 60, 1 },
		["keeper.floor_ticks"] = { 0, 300, 1 },
		["keeper.rush_speed_1"] = { 0, 15, 0.1 }, -- m/s
		["keeper.rush_speed_10"] = { 0, 15, 0.1 }, -- m/s
		-- the keeper's ratings at 1 and at 10, and his thrown body (plan 64)
		["keeper.react_ticks_1"] = { 0, 40, 1 },
		["keeper.react_ticks_10"] = { 0, 40, 1 },
		["keeper.getup_ticks_1"] = { 0, 180, 1 },
		["keeper.getup_ticks_10"] = { 0, 180, 1 },
		["keeper.getup_min_ticks"] = { 0, 60, 1 },
		["keeper.leap_speed_1"] = { 0, 20, 0.1 }, -- m/s (to 20: a bigger goal to get across)
		["keeper.leap_speed_10"] = { 0, 20, 0.1 },
		["keeper.feet_speed_1"] = { 0, 10, 0.1 }, -- m/s
		["keeper.feet_speed_10"] = { 0, 10, 0.1 },
		["keeper.hold_sure_1"] = { 0, 60, 0.5 }, -- m/s
		["keeper.hold_sure_10"] = { 0, 60, 0.5 },
		["keeper.hold_never_1"] = { 0, 60, 0.5 },
		["keeper.hold_never_10"] = { 0, 60, 0.5 },
		["keeper.hold_stretch_full"] = { 0.5, 8, 0.1 }, -- m
		["keeper.spring_ticks"] = { 0, 20, 1 },
		["keeper.spring_min_ticks"] = { 0, 20, 1 },
		["keeper.parry_max_speed"] = { 0, 50, 0.5 }, -- m/s
		["keeper.parry_wide_1"] = { 0, 1, 0.05 },
		["keeper.parry_wide_10"] = { 0, 1, 0.05 },
		["keeper.parry_wide_angle"] = { 0, 89, 1 }, -- degrees
		["keeper.parry_wide_speed"] = { 0, 30, 0.5 }, -- m/s
		["keeper.parry_wide_from"] = { 0, 60, 0.5 }, -- m/s
		["keeper.take_step"] = { 0, 3, 0.01 }, -- m
		["keeper.parry_round_angle"] = { 0, 170, 1 }, -- degrees
		["keeper.parry_round_room"] = { 0, 3, 0.05 }, -- m
		["keeper.gravity"] = { 1, 40, 0.1 }, -- m/s^2
		["keeper.swing_speed"] = { 0, 30, 0.5 }, -- m/s
		["keeper.slide_decel"] = { 0, 120, 1 }, -- m/s^2
		["keeper.feet_slide_decel"] = { 0, 120, 1 }, -- m/s^2
		["keeper.back_run"] = { 0, 1, 0.05 }, -- share of the way from his stepping pace to his coming-out pace
		["keeper.reach_over"] = { -1, 3, 0.05 }, -- m over the underside of the bar
		["keeper.rise_over"] = { 0, 3, 0.05 }, -- m
		-- spawns reach the walls of the longest pitch (pitch.length 220)
		["sandbox.ball_spawn_x"] = { -115, 115, 0.5 }, -- m
		["sandbox.ball_spawn_y"] = { -65, 65, 0.5 }, -- m
		["sandbox.player_spawn_x"] = { -115, 115, 0.5 }, -- m
		["sandbox.player_spawn_y"] = { -65, 65, 0.5 }, -- m
		["sandbox.player_spawn_dir"] = { 1, 8, 1 },
		["sandbox.ball_spawn_mode"] = { 0, 1, 1 },
		["sandbox.goal_reset_ticks"] = { 1, 600, 1 },
		["sandbox.goal_reset_player"] = { 0, 1, 1 },
	},

	-- Debug flags: whole numbers in the config, path = { min, max }, that
	-- m:set_tuning (and api.new's overrides) take like any value, so a
	-- replay repeats them, but that are not tuning: m:tunables() leaves them
	-- out, so a debug panel never lists them as values, never counts them as
	-- changed and never saves them. (Only in the config of the mode that has
	-- them: the team match's fixture section.)
	debug = {
		["attrs.sides"] = { 0, 1 }, -- the test ratings of a team match (plan 70; match/sim/ratings.lua): 1..10, 0 = none of its own
		["attrs.you.pace"] = { 0, 10 },
		["attrs.you.shooting"] = { 0, 10 },
		["attrs.you.heading"] = { 0, 10 },
		["attrs.you.volley"] = { 0, 10 },
		["attrs.you.freekicks"] = { 0, 10 },
		["attrs.you.passing"] = { 0, 10 },
		["attrs.team_1.pace"] = { 0, 10 },
		["attrs.team_1.shooting"] = { 0, 10 },
		["attrs.team_1.heading"] = { 0, 10 },
		["attrs.team_1.volley"] = { 0, 10 },
		["attrs.team_1.freekicks"] = { 0, 10 },
		["attrs.team_1.passing"] = { 0, 10 },
		["attrs.team_1.agility"] = { 0, 10 },
		["attrs.team_1.speed"] = { 0, 10 },
		["attrs.team_1.handling"] = { 0, 10 },
		["attrs.team_2.pace"] = { 0, 10 },
		["attrs.team_2.shooting"] = { 0, 10 },
		["attrs.team_2.heading"] = { 0, 10 },
		["attrs.team_2.volley"] = { 0, 10 },
		["attrs.team_2.freekicks"] = { 0, 10 },
		["attrs.team_2.passing"] = { 0, 10 },
		["attrs.team_2.agility"] = { 0, 10 },
		["attrs.team_2.speed"] = { 0, 10 },
		["attrs.team_2.handling"] = { 0, 10 },
		["fixture.fk_go"] = { 0, 1000000 }, -- free kick practice (plan 69): any change gives one
		["fixture.fk_out"] = { 3, 30 },
		["fixture.fk_across"] = { -34, 34 },
		["fixture.hide_side"] = { 0, 2 }, -- the rig's "Hide opposition": 0 = off, 1 / 2 = that side's outfield players out of the match (match/sim/fixture.lua HIDE OPPOSITION)
	},
}
