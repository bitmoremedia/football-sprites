-- match/sim/fixture.lua
-- The team match, as a match MODE beside match/sim/sandbox.lua (same
-- interface: setup, refresh, reset_ball, rules, check; see sandbox.lua). It
-- sets `team = true`, which tells world.step to fill the pads through
-- match/sim/control.lua, to run its per-player loops in the fair order and to
-- keep bodies apart (match/sim/contact.lua).
--
-- Two teams of N outfield players and a keeper each. Team 1 attacks goal 2
-- (+x) and defends goal 1; team 2 the other way round. Every outfield player
-- is driven by a pad (control.lua): his brain's, or a human controller's.
-- The keepers are keeper.lua's, as in the sandbox; the mode only tells each
-- where to throw (k_throw_x, k_throw_y: at the free team-mate, below).
--
--   * ROSTER. state.players holds the outfield players alternating between
--     the teams (team 1's first, team 2's first, team 1's second, ...), then
--     team 1's keeper, then team 2's. A player's id is his index in the
--     array; an outfield player's slot is the same number (his pad,
--     state.pads[slot]); a keeper's slot is his id too (his pad, read only
--     while he plays a ball with his feet: THE PASS BACK, plan 82 B).
--   * HOMES. Each team has a formation: one home { along, across } per
--     outfield player, normalised (match/config/formations.lua; along 0 = own
--     goal line, 1 = the line it attacks; across +1 = its own left
--     touchline). Team 2 is the same shape turned round. The homes in metres
--     (state.fixture.home_x, home_y, by roster index) follow the pitch: they
--     are worked out again whenever the config is tuned.
--   * KICK-OFF (fixture.kickoff, also the mode's reset_ball): every outfield
--     player on his home, standing, facing the goal he attacks, everything
--     about his last kick and touch forgotten; the other team's players no
--     nearer the halfway line than fixture.kickoff_clear; the kicking-off
--     team's most forward player (the first of them on a tie) just behind the
--     ball on the centre spot, facing up the pitch; the keepers on their set
--     positions (fixture.keeper_depth off their lines); every pad cleared.
--     The ball is the taker's at his feet and the kick-off is HELD until it
--     is kicked (match/sim/restart.lua, THE KICK-OFF: a restart of kind
--     "kick_off"): for fixture.kickoff_pause_ticks nobody's pad moves him
--     (control.lua); then the taker turns on the spot and kicks (tap, hold
--     or Triangle), or after fixture.kickoff_wait_ticks the match taps it
--     for him to his nearest team-mate a tap can find, while everybody
--     else may move but only in
--     his place: his team-mates in their own half, the other side in theirs
--     and outside the centre circle, and nobody of theirs can get the ball.
--     The moment it is kicked play is live. The match starts with team 1
--     kicking off; after a goal the team that conceded does. A "reset"
--     event { reason, x, y } announces it (reason "kickoff", "goal",
--     "debug" or "bounds").
--   * GOAL. The ball model's "goal" event scores for the team attacking that
--     goal; fixture.goal_reset_ticks later comes the kick-off.
--   * THE SCORER RUNS BACK, AND EVERYBODY WITH HIM (plan 41; plan 79, the
--     owner, 30 Nov 2026: "after a goal all players should run back to
--     position (and not wait for the celebrating player) players on the
--     scoring team should also celebrate (the one stock celebration with
--     both arms up) and only the scorer gets a random celebration ... each
--     player celebration should start at a slightly staggered time ...
--     players on the conceding team just run back to their positions").
--     On the goal's tick every outfield man of both sides is taken off his
--     pad, a person's stick or his brain's alike, and runs back to the
--     place the kick-off will stand him on (kickoff_spots), at his own pace
--     by the 8 ways, and stops there (player.start_return, player.lua).
--     The scorer (the last to touch the ball, if he is an outfield player
--     of the side that scored, or, when their keeper got a hand to it on
--     its way in, the man who struck it: fx.struck; nobody after an own
--     goal or a goal touched by nobody) celebrates from the goal until he
--     is back, with one of the three (1 cheer, 2 punch, 3 plane: the
--     aeroplane first flies its S, plan 42) picked from the goal's tick and
--     his id, so it looks random and needs no draw. Every other man of the
--     scoring side cheers (both arms up) for fixture.celebrate_ticks as he
--     runs, each from his own tick within fixture.celebrate_spread_ticks of
--     the goal (his squad place shuffled, turned by the goal's tick); the
--     side that conceded only runs. The keepers go back to their set
--     positions (keeper.lua; the one who dived gets up first). Any press of
--     a person's is over. The kick-off waits for them all: it comes once
--     every man is stopped on his place, the cheers are over and both
--     keepers stand on their set positions, never sooner than
--     goal_reset_ticks and never later than fixture.celebrate_max_ticks
--     after the goal. A man within fixture.goal_back_near of his place
--     then stays where he stopped; anybody else (held up, or out of time)
--     is stood on it, as every man was before plan 79. Every kick-off
--     gives them all back.
--   * SHOTS. The mode decides for itself which kicks are shots (the "kick"
--     event no longer says, since plan 31): a kick whose line crosses the
--     goal line of the goal the kicker's side attacks no further than
--     fixture.shot_margin outside a post, struck from no further than
--     fixture.shot_range from that line. Its line is the ball's own as it
--     leaves (at the end of the step, if the ball is still on that kick;
--     else the way he faces). It is counted (state.stats.shots), announced
--     by a "shot" event { player, team } and is on its way (fixture.shot,
--     for the whistle: THE CLOCK) until it is saved, goes in, goes out,
--     stops or anybody else touches it. A person's ball struck on the press
--     where a hold would be the shot (match/sim/kick.lua THE PRESS STRIKE:
--     the "kick" event's `open`) is never counted itself: what it becomes
--     is (the shot it grows into, or the finish or pass it is settled as,
--     each with a "kick" event of its own), and a press strike's pass that
--     grows into the punt is not counted again if the pass was (one press,
--     one shot).
--   * A PENALTY (plan 66, match/sim/penalty.lua): given (penalty.award, from
--     plan 65's foul), the ball dead and every pad neutral for its pause
--     (no switching meanwhile), then set up and a restart of kind "penalty"
--     (restart.lua THE PENALTY: the controller of the side taking it goes
--     to the taker, SWITCHING rule 1). While it is dead the clock holds
--     (M.dead_ball) and nothing else of this mode's rules runs; a goal
--     already given, or scored on the same tick, stands instead. The
--     kick-off, a ball given to a keeper and the whistle forget it.
--   * A FOUL (plan 77, match/sim/slide.lua: a sliding tackle through the
--     back of the man with the ball; its "foul" event). At these rules of
--     that tick, with no goal on it or before and the ball in play (no
--     restart, nothing out, no pause, no penalty or free kick already):
--     inside the penalty area of the goal the fouled man's side attacks a
--     penalty (penalty.award), else in that side's attacking final third
--     the dial free kick (free_kick.award, plan 69), anywhere else the
--     PLAIN FREE KICK: a restart of kind "free" on the spot (restart.lua),
--     begun at once. No advantage, no cards. While a person's man is in
--     the first part of a slide he is not switched off him (SWITCHING;
--     slide.busy).
--   * THE BALL OUT OF PLAY (plan 33, rules 8 to 13), with fixture.lines = 1:
--     the ball is out the tick the whole of it is over a touchline, or over
--     the goal line outside the goal at an end with a net goal (beyond the
--     outer edge of the line: pitch.line_width, and at a goal line the edge
--     a goal is given at, geom.goals[i].plane), on the
--     ground or in the air (an end that is a wall or a railing stays a wall:
--     the ball comes back off it). The run-off walls stay where they are;
--     the ball is dead before it gets to them. It goes to the side that did
--     not touch it last (ball.last_touch; a keeper's save is his side's
--     touch), or, if nobody has touched it since it was last put in play,
--     to the side defending the half it went out in:
--       over a touchline              a throw-in from where it crossed
--       over a goal line, last touched by the side attacking that goal (or
--                                     by nobody): a goal kick, which for now
--                                     is the keeper's: see DEAD BALL
--       over a goal line, last touched by the side defending it: a corner,
--                                     on the side it went out
--     Throw-ins and corners are taken as match/sim/restart.lua says. An
--     "out" event { kind ("throw_in" | "corner" | "goal_kick"), team (the
--     side that gets it), x, y (the spot) } announces each.
--   * DEAD BALL. A goal kick (above); and, whatever fixture.lines says, a
--     ball that goes over an end wall or railing or escapes beyond the
--     run-off wall at an end, or (fixture.lines = 0) whose whole is over a
--     goal line outside the goal for fixture.behind_ticks ticks in a row, is
--     given to that end's keeper: he stands on his set position holding it
--     and throws it out after keeper.hold_ticks, as after a catch ("reset"
--     event with reason "keeper", and an "out" event of kind "goal_kick").
--     With fixture.lines = 0 there are no throw-ins or corners: the ball
--     plays off the walls. A ball that turns non-finite or escapes sideways
--     restarts with a kick-off, no score.
--   * THROW TARGET. While a keeper holds the ball he aims at the outfield
--     team-mate whose nearest opponent is furthest away (the first of them on
--     a tie); with no team-mate in the match (HIDE OPPOSITION) at the centre
--     spot; keeper.lua still never throws into an opponent. With
--     fixture.keeper_throw_to_man 1 he first looks for a team-mate the throw
--     reaches before any opponent (match/sim/keeper_throw.lua) and throws to
--     him instead; that throw ("throw" event with `to`) is a pass on its
--     way to him (pass_by = the keeper, pass_to = him). (With
--     fixture.no_cut_out it is never cut out on its way: A PASS IS NEVER
--     CUT OUT; the other side's keeper still handles it as ever.)
--   * THE CLOCK (plan 33, rules 1 to 7), with fixture.clock = 1. Two halves
--     of fixture.half_ticks each, shown as 45 football minutes (one football
--     minute is half_ticks / 45 ticks). A half's clock starts when its
--     kick-off is kicked and then runs only while the ball is in play: it
--     HOLDS while the ball is dead (a throw-in or corner pending, a goal
--     kick in the keeper's hands until he lets it go, the countdown to a
--     kick-off after a goal, its pause and the wait until it is kicked;
--     M.dead_ball). Every such tick is
--     still counted as lost (fixture.dead), and added time is made from
--     them as before, so a little is added at 45 and 90 too. When the half
--     reaches 45 (90) the added time is announced once: fixture.added_share
--     of the time lost, in whole football minutes (rounded), at least
--     fixture.added_min and at most fixture.added_max ("added_time" event {
--     minutes, half }). When that is played the whistle goes on that tick,
--     unless a shot is on its way (struck as a shot, until it is saved, goes
--     in, goes out, stops or is touched by anybody else), and then no later
--     than fixture.whistle_wait_ticks after. At the whistle play stops: the
--     ball is let go of where it is and stopped, any restart is forgotten,
--     every pad is neutral (control.lua).
--     The first half ends with a "half_time" event { score }: a break of
--     fixture.halftime_ticks, then the teams change ends (state.teams
--     attacks / defends swap, each keeper goes to the other goal, the homes
--     turn round) and the side that did not kick off the match kicks off the
--     second half. The second ends with a "full_time" event { score }: the
--     match is finished and nothing moves again (no extra time). With
--     fixture.clock = 0 there is no clock: the match never ends.
--   * THE PASS ON ITS WAY. A tap pass (style "pass", not the finish) or a
--     through ball, low or high, struck by an outfield player is on its way
--     (state.fixture.pass_*) from the tick it is struck: who struck it, his
--     side, the team-mate it is for (the "kick" event's `to`: the man the
--     sought pass found, match/sim/seek.lua, or the through ball's; 0 = into
--     space; a press strike's open ball counts as one into space until it
--     is settled or grows, except with fixture.no_cut_out: then it is no
--     pass until it is settled as one, since it may yet be the shot) and
--     the ticks since. It ends when anybody else touches the
--     ball (ball.last_touch), anybody has it at his feet or in his hands,
--     anybody kicks it again, it goes in or out (a goal, a throw-in, corner
--     or goal kick, a kick-off, the whistle), it has all but stopped on the
--     grass (slower than fixture.pass_dead_speed) or after
--     fixture.pass_wait_ticks. Brain a sends the man it is for to it
--     (match/sim/brains/a/brain.lua), and a human's control waits for it
--     (SWITCHING rule 6). The kick-off's and a corner's tap are taps; a
--     throw-in's tap throw and Triangle throw (restart.lua THE NEW
--     THROW-IN), a keeper's throw to a man (THROW TARGET) and a keeper's
--     tap or through ball with his feet (THE PASS BACK, plan 82 B) are
--     passes too. A tap to a man's own keeper is a pass to him (he is
--     brought to it). A shot, the finish, a punt and the long throw never are.
--   * A PASS IS NEVER CUT OUT (plan 50, fixture.no_cut_out = 1; the owner,
--     25 Nov 2026: "i dont think any player should cut out or read a ball
--     that has been passed ... I want the game to be an end to end wave of
--     attacks"). The pass on its way above is then the one fact every
--     module asks ("a pass of side T is alive": pass_by ~= 0, pass_team),
--     with its own life: it is over when a man of its side has it at his
--     feet (or anybody else has touched it, which only its side and the
--     keepers can), it has slowed to a LOOSE BALL (on the grass, not in the
--     air, slower than fixture.loose_speed), it has come back off a wall,
--     the woodwork or a net, it is out, in a goal, in a keeper's hands or
--     dead, or after fixture.pass_max_ticks (a backstop); pass_dead_speed
--     and pass_wait_ticks are not used. While it is alive no outfield man
--     of the other side, whoever drives him, can take or strike it: it
--     runs on through him (match/sim/dribble.lua A PASS IS NEVER CUT OUT,
--     kick.lua), and brain a's men of that side do not go for it or move to
--     meet it (brains/a/brain.lua). The keepers handle it as ever.
--     Perception judges every pass of a carrier by the same rule
--     (match/sim/perceive.lua, race.lua). 0 = as before.
--   * THE MAN IT IS FOR (plan 47, fixture.receive 1): a ball played to a
--     man's feet (a sought tap, the kick-off's tap, the throw-in's tap
--     throw: restart.lua; the keeper's throw to a man) has pass_recv = 1,
--     and while it is on its way he is the game's, on either side, whatever
--     his brain or a person's stick says (match/sim/receive.lua, filled in
--     by control.lua): he drops his run, waits for it on its line or comes
--     to meet it, and gathers it. The tick he has it at his feet the pass
--     is over and he is his side's again: a person's control moves to him
--     (SWITCHING rule 4), or his brain has him. A through ball's man is not
--     (pass_recv 0: he runs onto it, brains/a/go.lua).
--   * SWITCHING (plan 32 rung 3, "join in"): which of his side's outfield
--     players a human controller drives (state.control, match/sim/
--     control.lua). Worked out here every tick by M.switch, inside the step
--     before the pads are filled (control.read), and done by
--     control.switch_to, so a replay repeats it. The first rule that applies:
--       1. His side has a throw-in, corner, kick-off or penalty pending: the
--          taker.
--       2. A kick-off: on it, the kicking side's controllers get the taker
--          (M.kickoff; rule 1 keeps him until it is kicked); while the
--          kick-off pause lasts, the other side's get their first man
--          (state.percept.first), and from then until it is kicked each
--          keeps the man he has: no rule 4 or 6 (Triangle, rule 5, still
--          moves him).
--       3. Nothing changes while the match is stopped (half-time, full
--          time) or while the player he drives has the ball at his feet
--          (ball.owner: then Triangle is the through ball).
--       3b. THE PASS BACK (plan 82 B; match/sim/back_pass.lua,
--          control.lua, keeper_switch below): his side's keeper has a ball
--          a team-mate kicked to him at his feet: the keeper, at once (as
--          rule 4). While he drives his keeper he stays on him while the
--          keeper has it at his feet, his swing is open or his stick may
--          still bend the kick he struck; then the man the keeper's pass is
--          on its way to (control.PASS: the game runs that man to it until
--          the person takes him over), else the best placed outfield man
--          (perceive.placed; none: perception's first man; none: the
--          nearest to the ball). The keeper is then keeper.lua's again.
--       4. A team-mate has the ball at his feet (a pass has arrived, a
--          tackle won): that team-mate, at once, whatever the man he
--          drives is doing (a button down, swinging, watching his kick,
--          heading, sliding: that man finishes it under the computer) and
--          whatever fixture.auto_switch is (MY MEN WAIT FOR ME, plan 82 A:
--          the team-mate plays no ball until he is his, kick.waits; a
--          button down across it does nothing on him until it is let go,
--          but THE REMEMBERED PRESS, control.lua). The rules below wait
--          while his man is heading or sliding.
--       5. Only with fixture.switch_tri = 1 (since plan 80, 1 Dec 2026, the
--          default 0: Triangle without the ball does nothing; the owner:
--          "ideally i want this to be fully automatic without ever needing
--          to press triangle to change man"). Triangle pressed (going down
--          this tick): the nearest outfield
--          team-mate to the ball other than the one he drives; pressed
--          again within fixture.switch_chain_ticks of the last such switch,
--          the next nearest after that, and so on round the side. Never the
--          man his side's ball is on its way to while the game brings him to
--          it (THE MAN IT IS FOR): rule 4 gives him once he has it.
--          TRIANGLE'S BEST PLACED MAN (fixture.switch_tri_best = 1, plan 79): in
--          place of the nearest, the order is how well placed a man is for
--          the ball now: while the other side has it (perception's poss)
--          every man goal side of the ball before any man behind it, then
--          the sooner to the ball (percept.meet), then the nearer it, then
--          the lower squad index. 0 = the nearest, as before.
--       6. THE BEST PLACED MAN (fixture.auto_switch = 1 and
--          fixture.switch_best = 1, plan 80; the owner, 1 Dec 2026: "the
--          best placed man (and its critical how we define this) should
--          always be the automatic choice if possible"). He is on the one of
--          his side's outfield men who can soonest do the useful thing with
--          the ball (perceive.placed has the sums):
--            ours at a man's feet: that man (rule 4); our pass on its way to
--            a man: that man from the tick after the strike (ON THE RECEIVER
--            AT THE PASS, below); a free ball (ours or theirs into space,
--            nobody's, a parry, a block): the soonest to it where it can be
--            met (percept.meet); their man with it at his feet: THE
--            CHALLENGE, the soonest to be where their man then is, he
--            running on the way he is going at his carrying pace
--            (percept.meet of an owned ball); their pass on its way to a
--            man: the soonest to where that man gets it, from its strike; a
--            keeper holding it: nobody new.
--          A free ball that one of theirs gets to before any of ours is
--          their pass to him (THEIR MAN GETS IT FIRST, perceive.placed).
--          In the challenges a man who would come at the meeting point
--          from behind (further from his own goal line than it is) is
--          counted fixture.switch_behind_ticks later. A man who cannot
--          move yet (on the floor, getting up, watching his kick) is not
--          placed. Ties go to the lower squad index.
--          So it does not flick: a NEW STATE OF PLAY (ctl.sp: who has it
--          changes, a pass to a man is struck, it runs free, a keeper lets
--          it go) gives the best placed man at once, unless the man he has
--          is within fixture.switch_new_ticks of him: at once, but only a
--          man who has been the best placed fixture.switch_new_sure_ticks
--          ticks running (the tick a ball is struck the sums are of a
--          picture a tick old: a shot that comes back off a post). Within one state of
--          play he is moved only to a man better placed than his by
--          fixture.switch_better_ticks, for fixture.switch_sure_ticks
--          ticks in a row (ctl.cand, cand_n: a sum that jumps as their man
--          turns does not move him), and not within
--          fixture.switch_hold_ticks of his last switch, or while the
--          other side has the ball (perception's poss: at a man's feet, on
--          its way to one, or loose and theirs last) within
--          fixture.switch_min_defend_ticks of it if that is more (the
--          owner, 12 Dec 2026, asked whether to hold a switch 90 ticks, not
--          30, while the other side has it: yes); while his man is
--          running toward the point he does it at (perceive.closing: within
--          45 degrees of it, at a run) the margin is
--          fixture.switch_closing_ticks more. A man not placed at all is
--          left at once. Never off a man at the ball or at the man with it
--          (fixture.switch_keep), and never while his man is in the middle
--          of something (a kick button down, swinging, watching his kick,
--          his kick still bending, a header or volley, a slide): a new
--          state of play then waits until he is free. Brain a agrees (A
--          PERSON TAKES HIM TO IT, brains/a/brain.lua, press.lua).
--          With switch_best 0, the rules of plans 32 to 79 below:
--       6 (with switch_best 0). Auto-switch (fixture.auto_switch = 1), to the man he should have:
--          * Attacking or a loose ball nobody's (perception's poss is his
--            side or nobody): his side's first man to the ball as
--            perception sees it (state.percept.first), and only if the first
--            man gets there at least fixture.switch_margin_ticks sooner than
--            the one he drives.
--          * Defending (poss is the other side: they have it at a man's
--            feet, their keeper holds it, or they touched it last and it is
--            loose; the owner, 23 Nov 2026: "it should pick the man who is
--            goal side when defending rather than always the technically
--            closest man to the ball (within a limit)"): a man is GOAL SIDE
--            when he is at least fixture.switch_goal_side nearer his own
--            goal line, along the pitch, than the ball is, and IN TIME when
--            he gets to the ball (percept.meet) no more than
--            fixture.switch_goal_side_ticks after the first man. The man he
--            drives is kept, whoever else gets nearer, while he is in time
--            and not beaten: not behind the ball (along the pitch he is no
--            further from his own goal line than it is; once picked he need
--            not stay the full switch_goal_side ahead of it, so a man closing
--            in on the ball is not taken off it as he gets level with it).
--            Once he is beaten or out of time he gets
--            the goal-side man in time who gets to the ball soonest (ties to
--            the lowest id), with no margin; if there is none, the first man
--            as above.
--          * THE NEARER MAN (fixture.switch_closer = 1, the default; it
--            replaces both cases above; the owner, 25 Nov 2026: "I should
--            not be numped off to someone miles away from teh ball"): control
--            only ever moves to a man NEARER the ball than the one he
--            drives, never further. The point is the ball (an owned ball:
--            the man on it), or for a loose ball where his side's first man
--            meets it, so a ball played a long way still moves him to the
--            man nearest where it is going. Of the men nearer it than his,
--            the one who gets to the ball soonest (percept.meet; ties to
--            the lower squad index), and only if he gets there at least
--            fixture.switch_margin_ticks sooner than the man he drives.
--            While the man he drives is AT THE BALL (within
--            fixture.switch_keep of it, or of the man on it) he is kept,
--            whoever else is near (and brain a's men leave it to him:
--            brains/a/brain.lua). 0 = the two cases above, as before.
--          * THE MAN ON THE WAY TO GOAL (fixture.switch_route, with
--            switch_closer; the owner, 26 Nov 2026): when defending, the
--            man he drives is kept, whoever is nearer the ball, while he is
--            goal side of it and within switch_route of the straight line
--            from the ball to the middle of his own goal. And when
--            defending two automatic switches are at least
--            fixture.switch_min_defend_ticks apart.
--          Either way only when that is someone else and the one he drives
--          is not in the middle of something: neither button down, not
--          swinging at the ball, not standing watching his kick
--          (watch_ticks), the ball not still bending from his kick
--          (aftertouch); and at least fixture.switch_min_ticks since his
--          last switch (fixture.switch_hand_ticks after a Triangle switch).
--          THE HOLD AFTER A SWITCH (fixture.switch_hold_ticks > 0, plan 79;
--          the owner, 30 Nov 2026: "player changes seem to happen too
--          slowly"): that wait is switch_hold_ticks, attacking or defending
--          (switch_min_ticks and switch_min_defend_ticks are not used), and
--          none for the first switch after the other side's pass is struck,
--          and no other while it is on its way (one switch a pass: no
--          flicking as their man's point moves); meanwhile the place that
--          counts (THE NEARER MAN, THE MAN ON THE WAY TO GOAL) is where
--          their first man gets it, from the tick it is struck. The
--          Triangle wait still holds. 0 = as before.
--          Never while a pass of his own side is on its way (THE PASS ON ITS
--          WAY): he stays on the man he drives and every team-mate, the man
--          it is for among them, is his brain's, until rule 4 gives him the
--          one who gets it at his feet (the owner, 23 Nov 2026: "the
--          receiving player should still go to the ball"). A Triangle switch
--          during it (rule 5) still happens, and rule 6 stays off for the
--          rest of that pass. When the pass ends any other way (the other
--          side gets it, it dies, it goes out, time is up) rule 6 works
--          again on the very next tick without the wait or the margin: the
--          man it picks (defending: kept, or the goal-side man) at once.
--          (fixture.switch_at_pass is 0 since 1 Dec 2026, so the rule
--          below is OFF and every pass to a man is as above: he stays on
--          the passer, the game runs the man it is for to the ball, rule 4
--          gives him that man when he has it, and if the man misses it the
--          pass has ended and rule 6 gives him the best placed man. The
--          owner: "we need that target player to get on the ball first
--          before granting the player control of them (as is too easy to
--          knock them off course otherwise and miss the pass)"; "high
--          throughballs need the same rule actually only give control to
--          player when he receives it or if he misses the pass and is then
--          the best placed man".)
--          ON THE RECEIVER AT THE PASS (fixture.switch_at_pass = 1, plan 79,
--          in place of the above for a pass to a man): on the tick after
--          his side's pass to a team-mate is struck (pass_to: a sought tap,
--          a through ball low or high, a header to a man, a throw to a man)
--          he is on the man it is for (control.PASS), whatever the wait,
--          the margin or a button down (and while his stick still bends the
--          pass it bends it still: control.lua); not if he picked his man
--          with Triangle during this pass.
--          The game still runs that man to it (THE MAN IT IS FOR's frame, or
--          for a through ball's man his brain's) until the person takes him
--          over: control.lua says how. A pass into space (pass_to 0) is as
--          above.
--     Every hand-over clears both pads and makes the controller let go of
--     its buttons first (control.lua), so a held button never fires a kick,
--     with one exception: a kick pressed while his side's pass was on its
--     way counts for the man rule 4 then gives him, if it is still down or
--     was let go no more than fixture.press_keep_ticks before (a first-time
--     pass; control.lua, THE REMEMBERED PRESS). The press that struck the
--     pass itself never fires again.
--   * HIDE OPPOSITION (a debug flag, not tuning: config fixture.hide_side,
--     0 = off, 1 or 2 = the side taken out; the rig's "Hide opposition"
--     row). That side's OUTFIELD players are out of the match: each carries
--     `out = true` (match/sim/hide.lua) and is stood off the pitch, beyond
--     the side wall, still; he is not stepped, kicks nothing, gathers,
--     takes and challenges for nothing, has no body (contact.lua), is not
--     counted by perception (hide.squad: he meets nothing, is nobody's
--     first man, cuts out no line, blocks no shot), by the keepers
--     (keeper.lua's opponents) or by the other side's brain (marking,
--     support), and his side's brain does not run (control.lua). Their
--     keeper plays exactly as ever. A side a controller (a human) plays for
--     is never taken out: the flag then does nothing. To keep the match
--     going without them:
--       - a kick-off that would be theirs is taken by the side that plays
--         (M.kickoff, also after the playing side scores and at the half);
--       - a throw-in that would be theirs is the playing side's, from the
--         same spot; a corner that would be theirs is a goal kick to the
--         playing side's keeper;
--       - a goal kick (the ball given to their keeper) stays his; with no
--         team-mate to aim at he throws toward the centre spot (THROW
--         TARGET), still never into an opponent (keeper.lua).
--     The value is acted on between steps, the moment it is set (the
--     mode's refresh: M.apply_hide), so a replay that sets it at the same
--     tick does the same. Going out: they are stood off the pitch; a
--     restart of theirs that is pending goes over as above (their kick-off
--     is the playing side's kick-off afresh); the ball at one of their feet
--     is left free where it is; their aftertouch ends; their pass on its
--     way, and a taker's lock, are forgotten (the ball runs on). Coming
--     back (0 again): each stands on his home facing the goal he attacks
--     (kept where he may stand while a kick-off is pending; at a throw-in
--     or corner contact.lua moves him out of the clear circle). Either
--     way both brains start again from fresh memory and the shared facts
--     are made again at once.
--
-- State (all plain data):
--   state.fixture   { version (M.FORMAT: this mode's own layout version, so a
--                   snapshot from another build is refused without touching
--                   world.FORMAT; 2 since state.percept, 3 since the clock
--                   and restarts, 4 since the pass on its way, 5 since
--                   beaten, 6 since the kick-off is a restart held until
--                   it is kicked, 7 since hide, 8 since goal_wait, 9 since
--                   pass_aim, 10 since pass_recv; the
--                   remembered press added fields to state.control only,
--                   which control.check asks for, so a snapshot of a match
--                   with a human from before it is refused while a CPU v
--                   CPU state, whose control is empty, is unchanged),
--                   per_side, score = { team 1, team 2 },
--                   pause (ticks of kick-off pause left), goal_timer (ticks
--                   to the kick-off after a goal, 0 = none; it stays 1
--                   while the kick-off waits for everybody), goal_wait
--                   (ticks it has waited for them), behind (ticks the
--                   ball has been dead behind a line), kickoff_team,
--                   first_kickoff (the side that kicked off the match),
--                   phase ("first_half" | "half_time" | "second_half" |
--                   "full_time"), running (1 once this half's clock has
--                   started), clock (ticks of this half played with the
--                   ball in play: what the clock shows), dead (ticks since
--                   it started that the ball was dead: the clock held),
--                   added (ticks of added time),
--                   announced (1 once the added time is announced),
--                   whistle (ticks the whistle has waited for a shot),
--                   break_left (ticks of half-time left), shot (id of the
--                   player whose shot is on its way, 0 = none), shot_by
--                   (id of the man whose shot runs through his own side,
--                   0 = none: dribble.lua A SHOT RUNS THROUGH HIS OWN
--                   SIDE; absent in a snapshot from before plan 79 = 0),
--                   goal_kick
--                   (id of the keeper holding a goal kick, 0 = none),
--                   pass_by, pass_team, pass_to, pass_ticks (the pass on
--                   its way: striker id, his side, the team-mate it is for;
--                   0 = none / into space; ticks since it was struck),
--                   pass_aim, pass_x, pass_y (1 = it is a low through
--                   ball and (pass_x, pass_y) the point it was aimed at,
--                   which its man runs for: through.lua; 0 = none),
--                   pass_recv (1 = it is a ball to its man's feet and the
--                   game brings him to it: THE MAN IT IS FOR; 0 = not, or
--                   none),
--                   pass_thru (plan 84: 1 = the pass on its way is a low
--                   through ball, 2 = a lofted through ball, not a cross;
--                   0 = anything else; absent in a snapshot from before:
--                   0),
--                   pass_free (the side whose pass ended last tick, 0 =
--                   none: SWITCHING rule 6 at once),
--                   hide (the side whose outfield players are out of the
--                   match, 0 = none: HIDE OPPOSITION; its men carry
--                   out = true),
--                   beaten (by roster id: the tick from which he may
--                   challenge for an owned ball again after losing a
--                   challenge, 0 = he may; match/sim/take.lua; cleared at
--                   every kick-off),
--                   restart (a throw-in, corner or kick-off pending), lock
--                   (match/sim/restart.lua),
--                   formations = { name, name }, homes = { team 1's homes,
--                   team 2's } (normalised), squads = { ids of team 1's
--                   outfield players in roster order, team 2's }, keepers =
--                   { id, id }, home_x, home_y (by roster index),
--                   phase_x, phase_y, phased (THREE PHASES), moves (only
--                   when a side has a custom formation: { team 1's, team
--                   2's }, each false or one entry per home, false or { def,
--                   mid, att = { along, across } or nil }: SEGMENTS),
--                   brains, brain_versions (control.lua) }
--   state.control, state.minds   control.lua
--   state.percept   the shared facts the brains read (match/sim/perceive.lua):
--                   made here, written by world.step's last step
--   state.stats     the team match's counters (the sandbox keeps fewer since
--                   plan 31): shots (SHOTS above), on_target (goals + keeper saves and catches), goals,
--                   saves (keeper "save" and "catch" events), woodwork,
--                   resets (kick-offs)
--   state.sandbox   empty (world.new makes it; this mode does not use it)

local events = require("match.sim.events")
local vec = require("match.sim.vec")
local trig = require("match.sim.trig")
local ball = require("match.sim.ball")
local pitch = require("match.sim.pitch")
local player = require("match.sim.player")
local back_pass = require("match.sim.back_pass")
local kick = require("match.sim.kick")
local dribble = require("match.sim.dribble")
local keeper = require("match.sim.keeper")
local input = require("match.sim.input")
local control = require("match.sim.control")
local perceive = require("match.sim.perceive")
local restart = require("match.sim.restart")
local hide = require("match.sim.hide")
local receive = require("match.sim.receive")
local penalty = require("match.sim.penalty")
local head = require("match.sim.head")
local slide = require("match.sim.slide")
local free_kick = require("match.sim.free_kick")
local segments = require("match.sim.segments")

local M = {}

--- Layout version of state.fixture (and of the roster this mode builds).
M.FORMAT = 10

--- The phases of a match (state.fixture.phase).
M.FIRST_HALF = "first_half"
M.HALF_TIME = "half_time"
M.SECOND_HALF = "second_half"
M.FULL_TIME = "full_time"

--- world.step runs this mode with pads from control.lua, the fair order and
-- body contact.
M.team = true

local clamp = vec.clamp
local whole = vec.whole
local finite = vec.finite
local floor = math.floor
local huge = math.huge
local sqrt = math.sqrt
local min = math.min
local max = math.max

-- The side (+1 / -1) of the goal team t attacks.
local function attack_side(state, t)
	return state.geom.goals[state.teams[t].attacks].side
end

local function new_player(id, team, role, slot, x, y, dir)
	local fx, fy = trig.dir_vec(dir)
	return player.init({
		id = id,
		team = team,
		role = role,
		slot = slot,
		x = x,
		y = y,
		vx = 0,
		vy = 0,
		fx = fx,
		fy = fy,
		dir = dir,
		attrs = {},
	})
end

-- Homes when the match was made without any (a plain line-up): spread
-- across the pitch at even depths in the team's own half.
local function fallback_homes(n)
	local homes = {}
	for i = 1, n do
		local across = 0
		if n > 1 then
			across = -0.6 + 1.2 * (i - 1) / (n - 1)
		end
		homes[i] = { 0.2 + 0.2 * (i - 1) / n, across }
	end
	return homes
end

-- THREE PHASES (plan 54; the owner, 27 Nov 2026: "i want a 3 phase
-- formation approach for our built in formations"): a home may carry three
-- anchors, { along, across } each, where the man stands with the ball in his
-- side's own third (def), the middle third (mid) and the final third (att).
-- The mode only carries them and works them out in metres
-- (state.fixture.phase_x[k][id], phase_y[k][id], k = 1 def, 2 mid, 3 att;
-- phased[team] = every home of that side has all three); a brain blends
-- them by where the ball is (brains/a/shape.lua).
--
-- SEGMENTS (plan 74; match/config/formations.lua has the idea): a side with
-- a custom formation carries moves (state.fixture.moves[team], one entry
-- per home: false, or a { along, across } for any of def, mid, att). In
-- each phase every man's segment is his patch of the side's BLOCK round
-- that phase's built-in anchors of his side (match/sim/cells.lua). The
-- block is the box round those ten anchors grown by config
-- fixture.segment_room each way, kept inside the pitch less
-- fixture.segment_edge from every line (the owner, 29 Nov 2026: cap the
-- segments, so an outer man's is not the rest of the pitch; a config
-- without segment_room cuts inside the whole pitch). All of them are cut before
-- any anchor moves, so a move never changes another man's segment. A moved
-- anchor goes the move's way, in metres (along the pitch for along, across
-- it for across; the side's own sense, so both teams are mirror images),
-- min(1, length of the move) x fixture.segment_use x the distance from his
-- built-in anchor to his segment's edge that way. The result is his anchor
-- in phase_x, phase_y: a brain sees nothing else. A side without moves
-- does no arithmetic here, and a match with none has no moves field.
local PHASES = { "def", "mid", "att" }

-- Copy of a list of homes, checked: n entries of two finite numbers (and
-- each one's three phase anchors, when it has all three). nil if it is not
-- that.
local function copy_homes(homes, n)
	if type(homes) ~= "table" or #homes ~= n then
		return nil
	end
	local out = {}
	for i = 1, n do
		local h = homes[i]
		if type(h) ~= "table" or not finite(h[1]) or not finite(h[2]) then
			return nil
		end
		out[i] = { h[1], h[2] }
		-- THREE PHASES (plan 54): his three anchors come with him, when the
		-- formation gives all three
		local ok = true
		for k = 1, 3 do
			local a = h[PHASES[k]]
			if type(a) ~= "table" or not finite(a[1]) or not finite(a[2]) then
				ok = false
			end
		end
		if ok then
			for k = 1, 3 do
				local a = h[PHASES[k]]
				out[i][PHASES[k]] = { a[1], a[2] }
			end
		end
	end
	return out
end

-- SEGMENTS: is v a move, { along, across } with each -1..1?
local function move_ok(v)
	return type(v) == "table" and finite(v[1]) and finite(v[2]) and v[1] >= -1 and v[1] <= 1 and v[2] >= -1 and v[2] <= 1
end

-- SEGMENTS: copy of a side's moves as a custom formation gives them (keyed
-- by the index of a home; match/api.lua has checked them) as one entry per
-- home 1..n: false, or { def, mid, att } with the phases he is moved in.
-- nil when there are none, or they are not that.
local function copy_moves(moves, n)
	if type(moves) ~= "table" then
		return nil
	end
	local out, any = {}, false
	for i = 1, n do
		local m = moves[i]
		out[i] = false
		if m ~= nil then
			if type(m) ~= "table" then
				return nil
			end
			local e = nil
			for k = 1, 3 do
				local v = m[PHASES[k]]
				if v ~= nil then
					if not move_ok(v) then
						return nil
					end
					e = e or {}
					e[PHASES[k]] = { v[1], v[2] }
				end
			end
			if e ~= nil then
				out[i] = e
				any = true
			end
		end
	end
	if not any then
		return nil
	end
	return out
end

-- SEGMENTS: are a side's kept moves (state.fixture.moves[team]) false, or n
-- entries as copy_moves makes them?
local function moves_ok(m, n)
	if m == false then
		return true
	end
	if type(m) ~= "table" or #m ~= n then
		return false
	end
	for i = 1, n do
		local e = m[i]
		if e ~= false then
			if type(e) ~= "table" then
				return false
			end
			for k = 1, 3 do
				local v = e[PHASES[k]]
				if v ~= nil and not move_ok(v) then
					return false
				end
			end
		end
	end
	return true
end

-- SEGMENTS: move the anchors of side t (attacking side s, outfield ids
-- squad), already in metres in phase_x, phase_y, by its moves. Every
-- segment of a phase is cut round that phase's built-in anchors before any
-- of them is moved. The arithmetic of one phase is match/sim/segments.lua,
-- which match/api.lua api.tactic (the formation editor) calls too.
local function move_anchors(state, t, s, squad)
	local fx = state.fixture
	local moves = fx.moves[t]
	local edge, use = state.cfg.fixture.segment_edge, state.cfg.fixture.segment_use
	local room = state.cfg.fixture.segment_room
	if not finite(edge) or not finite(use) then
		return -- (a config without the segment knobs: match/api.lua SEGMENT_KEYS)
	end
	local x1 = state.geom.half_length - edge
	local y1 = state.geom.half_width - edge
	if not (x1 > 0 and y1 > 0) then
		return
	end
	local n = #squad
	local sx, sy, nx, ny = {}, {}, {}, {}
	for k = 1, 3 do
		local px, py = fx.phase_x[k], fx.phase_y[k]
		for i = 1, n do
			sx[i], sy[i] = px[squad[i]], py[squad[i]]
		end
		segments.move(sx, sy, n, moves, PHASES[k], s, x1, y1, room, use, nx, ny)
		for i = 1, n do
			px[squad[i]], py[squad[i]] = nx[i], ny[i]
		end
	end
end

--- Work the homes out in metres for the pitch as it is now
-- (state.fixture.home_x, home_y; with THREE PHASES phase_x, phase_y, moved
-- by a side's SEGMENTS moves).
function M.place_homes(state)
	local fx = state.fixture
	local geom = state.geom
	local hl, hw = geom.half_length, geom.half_width
	for t = 1, 2 do
		local s = attack_side(state, t)
		local squad, homes = fx.squads[t], fx.homes[t]
		for i = 1, #squad do
			local h = homes[i]
			fx.home_x[squad[i]] = s * (2 * h[1] - 1) * hl
			fx.home_y[squad[i]] = s * h[2] * hw
		end
		-- THREE PHASES: the anchors in metres, for a side that has them all
		if type(fx.phased) == "table" and type(fx.phase_x) == "table" and type(fx.phase_y) == "table" then
			local all = #squad > 0
			for i = 1, #squad do
				if homes[i][PHASES[1]] == nil then
					all = false
				end
			end
			fx.phased[t] = all
			if all then
				for k = 1, 3 do
					for i = 1, #squad do
						local a = homes[i][PHASES[k]]
						fx.phase_x[k][squad[i]] = s * (2 * a[1] - 1) * hl
						fx.phase_y[k][squad[i]] = s * a[2] * hw
					end
				end
				-- SEGMENTS: a custom formation's moves
				if fx.moves ~= nil and fx.moves[t] then
					move_anchors(state, t, s, squad)
				end
			end
		end
	end
end

-- Where keeper k stands when set. Returns x, y.
local function keeper_point(state, k)
	local g = state.geom.goals[k.k_goal]
	return g.line_x - g.side * state.cfg.fixture.keeper_depth, 0
end

-- Stand outfield player p at (x, y), still, facing direction dir, with his
-- last kick and touch forgotten.
local function stand(p, x, y, dir)
	p.x, p.y = x, y
	p.vx, p.vy = 0, 0
	p.dir = dir
	p.fx, p.fy = trig.dir_vec(dir)
	player.init(p)
end

-- Where every outfield player stands at the kick-off (KICK-OFF in the
-- header), without moving anybody: SPOT_X, SPOT_Y by roster id (scratch,
-- nothing kept to the next tick), for every man not out of the match.
-- Returns the kick-off taker's id (0 = none) and the way his side faces.
-- The kick-off itself (M.kickoff) and the run back after a goal (THE
-- SCORER RUNS BACK) both use it, so a man runs to the very place he will
-- be stood on.
local SPOT_X, SPOT_Y = {}, {}
local SPOT_R = { team = 0, taker = 0 } -- (the kick-off as restart.kickoff_place reads it)
local STAGGER_STEPS = { 7, 5, 3, 2 } -- (celebrate: the first that does not divide a side's number of men; a prime, so it visits every place once)
local function kickoff_spots(state)
	local fx = state.fixture
	local cfg = state.cfg
	local fc = cfg.fixture
	local players = state.players
	if fx.hide ~= 0 and fx.kickoff_team == fx.hide then
		fx.kickoff_team = 3 - fx.hide -- HIDE OPPOSITION: the side that plays kicks off
	end
	M.place_homes(state)
	local clear = fc.kickoff_clear
	if not (clear >= 0) then
		clear = 0
	end
	local kick_taker, kick_dir = 0, 1
	for t = 1, 2 do
		local s = attack_side(state, t)
		local dir = (s > 0) and 1 or 5
		local squad = fx.squads[t]
		local taker, best = 0, 0
		for i = 1, #squad do
			local idx = squad[i]
			local p = players[idx]
			if not p.out then -- (out of the match: HIDE OPPOSITION)
				local x, y = fx.home_x[idx], fx.home_y[idx]
				if t ~= fx.kickoff_team and s * x > -clear then
					x = -s * clear
				end
				SPOT_X[idx], SPOT_Y[idx] = x, y
				local along = fx.homes[t][i][1]
				if taker == 0 or along > best then
					taker, best = idx, along
				end
			end
		end
		if t == fx.kickoff_team and taker ~= 0 then
			kick_taker, kick_dir = taker, dir
			local gap = cfg.dribble.carry_distance
			if not (gap > 0) then
				gap = 0
			end
			SPOT_X[taker], SPOT_Y[taker] = -s * gap, 0
		end
	end
	if kick_taker ~= 0 then
		-- everybody else where he may stand while it is held (restart.lua)
		SPOT_R.team, SPOT_R.taker = fx.kickoff_team, kick_taker
		for t = 1, 2 do
			local squad = fx.squads[t]
			for i = 1, #squad do
				local idx = squad[i]
				if not players[idx].out then
					SPOT_X[idx], SPOT_Y[idx] = restart.kickoff_place(state, SPOT_R, players[idx], SPOT_X[idx], SPOT_Y[idx])
				end
			end
		end
	end
	return kick_taker, kick_dir
end

--- Kick-off (see the header): everybody to his place, the ball on the centre
-- spot, every pad cleared, the pause started, a "reset" event. reason is
-- the event's reason. After a goal (reason "goal") a man who has run back
-- to within fixture.goal_back_near of his place stays where he stands
-- (THE SCORER RUNS BACK); everybody else, and the taker always, is stood
-- on it.
function M.kickoff(state, reason)
	local fx = state.fixture
	local cfg = state.cfg
	fx.out_wait, fx.out_kind = 0, 0 -- (THE BALL RUNS ON: any wait is over)
	penalty.clear(state) -- (A PENALTY: forgotten)
	free_kick.clear(state) -- (and a free kick)
	local fc = cfg.fixture
	local b = state.ball
	local players = state.players
	dribble.release(state, nil)
	ball.place(b, 0, 0, 0)
	kick.cancel_aftertouch(b)
	local kick_taker, kick_dir = kickoff_spots(state)
	local near = fc.goal_back_near
	if reason ~= "goal" or not (near > 0) then
		near = 0
	end
	for t = 1, 2 do
		local s = attack_side(state, t)
		local dir = (s > 0) and 1 or 5
		local squad = fx.squads[t]
		for i = 1, #squad do
			local idx = squad[i]
			local p = players[idx]
			if not p.out then
				local x, y = SPOT_X[idx], SPOT_Y[idx]
				if near > 0 and idx ~= kick_taker and p.back_x ~= nil then
					local dx, dy = p.x - x, p.y - y
					if dx * dx + dy * dy <= near * near then
						-- back in his place: he stays where he stopped
						-- (where he may stand while it is held)
						x, y = p.x, p.y
						if kick_taker ~= 0 then
							x, y = restart.kickoff_place(state, SPOT_R, p, x, y)
						end
					end
				end
				stand(p, x, y, dir)
			end
		end
	end
	for t = 1, 2 do
		local k = players[fx.keepers[t]]
		local kx, ky = keeper_point(state, k)
		keeper.place(state, k, kx, ky)
	end
	local pads = state.pads
	for i = 1, #pads do
		input.clear(pads[i])
	end
	local ctl = state.control
	for c = 1, #ctl do
		ctl[c].wait_up = 1
		if ctl[c].team == fx.kickoff_team and kick_taker ~= 0 then
			control.switch_to(state, c, kick_taker, control.SET, 0) -- SWITCHING rule 2
		end
	end
	player.end_run_back(state) -- the scorer is given back (THE SCORER RUNS BACK)
	fx.struck = 0
	fx.pause = whole(fc.kickoff_pause_ticks, 0)
	fx.goal_timer = 0
	fx.goal_wait = 0
	fx.behind = 0
	fx.restart = nil
	fx.lock = 0
	fx.goal_kick = 0
	fx.shot = 0
	if kick_taker ~= 0 then
		-- held until it is kicked: the taker on the ball, everybody else in
		-- his place (restart.lua, THE KICK-OFF; kickoff_spots has kept each
		-- where he may stand)
		restart.kickoff(state, fx.kickoff_team, kick_taker, kick_dir)
	end
	local beaten = fx.beaten
	for id = 1, #beaten do
		beaten[id] = 0 -- every man may challenge again
	end
	M.end_pass(state)
	state.stats.resets = state.stats.resets + 1
	local e = events.emit(state, "reset")
	e.reason = reason
	e.x, e.y = b.x, b.y
end

-- Aim every keeper who holds the ball at his free team-mate (see the header).
local function aim_throws(state)
	local fx = state.fixture
	local players = state.players
	local b = state.ball
	for t = 1, 2 do
		local k = players[fx.keepers[t]]
		if b.held_by == k.id then
			local mine, theirs = hide.squad(state, t), hide.squad(state, 3 - t)
			local best, room = 0, -1
			for i = 1, #mine do
				local p = players[mine[i]]
				local near = math.huge
				for j = 1, #theirs do
					local o = players[theirs[j]]
					local dx, dy = o.x - p.x, o.y - p.y
					local d2 = dx * dx + dy * dy
					if d2 < near then
						near = d2
					end
				end
				if near > room then
					best, room = mine[i], near
				end
			end
			if best ~= 0 then
				k.k_throw_x, k.k_throw_y = players[best].x, players[best].y
			elseif #mine == 0 then
				k.k_throw_x, k.k_throw_y = 0, 0 -- nobody of his in the match (HIDE OPPOSITION): toward the centre spot
			end
		end
	end
end

--- Give the ball to the keeper of goal gi: he stands on his set position
-- holding it and throws it out after keeper.hold_ticks (see the header).
function M.give_to_keeper(state, gi)
	local fx = state.fixture
	local players = state.players
	fx.out_wait, fx.out_kind = 0, 0 -- (THE BALL RUNS ON: any wait is over)
	penalty.clear(state) -- (A PENALTY: forgotten)
	free_kick.clear(state) -- (and a free kick)
	local k
	for t = 1, 2 do
		local p = players[fx.keepers[t]]
		if p.k_goal == gi then
			k = p
		end
	end
	if k == nil then
		M.kickoff(state, "bounds")
		return
	end
	local b = state.ball
	dribble.release(state, nil)
	local kx, ky = keeper_point(state, k)
	local ground = state.cfg.fixture.goal_kick_ground
	if type(ground) == "number" and ground >= 1 then
		-- THE GOAL KICK IS OFF THE GROUND (keeper.lua): the ball on the edge
		-- of the goal area, on the side it went out, and him just behind it
		local geom = state.geom
		local g0 = geom.goals[gi]
		local sy = 1
		if finite(b.y) and b.y < 0 then
			sy = -1
		end
		local across = state.cfg.fixture.goal_kick_across
		if type(across) ~= "number" or not (across >= 0) or across > 1 then
			across = 0
		end
		kx = g0.side * geom.goal_area_x + g0.side * state.cfg.keeper.body_radius
		ky = sy * across * geom.goal_area_half_width
	end
	keeper.place(state, k, kx, ky)
	local g = state.geom.goals[gi]
	local dir = (g.side > 0) and 5 or 1
	k.dir = dir
	k.fx, k.fy = trig.dir_vec(dir)
	local kr = state.cfg.keeper.body_radius
	ball.place(b, kx + k.fx * kr, ky, 0)
	kick.cancel_aftertouch(b)
	b.held_by = k.id
	k.k_state = "hold"
	k.k_ticks = whole(state.cfg.keeper.hold_ticks, 1)
	fx.behind = 0
	fx.restart = nil
	fx.lock = 0
	fx.shot = 0
	M.end_pass(state)
	fx.goal_kick = k.id
	aim_throws(state)
	local o = events.emit(state, "out")
	o.kind = restart.GOAL_KICK
	o.team = k.team
	o.x, o.y = b.x, b.y
	local e = events.emit(state, "reset")
	e.reason = "keeper"
	e.x, e.y = b.x, b.y
end

----------------------------------------------------------------------------
-- Hide opposition (see HIDE OPPOSITION in the header)
----------------------------------------------------------------------------

-- m beyond the side wall where a man out of the match is stood (off the
-- pitch, so nothing could meet him even if it looked)
local PARK = 100

-- The side config fixture.hide_side takes out of the match: 0 for none, or
-- when a controller (a human) plays for that side.
local function hide_wanted(state)
	local v = state.cfg.fixture.hide_side
	if v ~= 1 and v ~= 2 then
		return 0
	end
	local ctl = state.control
	for c = 1, #ctl do
		if ctl[c].team == v then
			return 0
		end
	end
	return v
end

-- Side t's outfield players leave the match (see the header).
local function take_out(state, t)
	local fx = state.fixture
	local players = state.players
	local b = state.ball
	local squad = fx.squads[t]
	fx.hide = t
	for i = 1, #squad do
		players[squad[i]].out = true
	end
	-- a restart of theirs goes to the side that plays
	local r = fx.restart
	if r ~= nil and r.team == t then
		if r.kind == restart.KICK_OFF then
			M.kickoff(state, "kickoff")
		elseif r.kind == restart.THROW_IN or r.kind == restart.FREE then
			restart.begin(state, r.kind, 3 - t, r.x, r.y) -- (a plain free kick of theirs: ours, plan 77)
		else
			M.give_to_keeper(state, pitch.goal_index(r.x)) -- their corner: a goal kick
		end
	end
	-- the ball at one of their feet is left free where it is, and the stick
	-- of the one who struck it no longer bends it
	local o = players[b.owner]
	if b.owner ~= 0 and o ~= nil and o.out then
		dribble.release(state, nil)
	end
	local k = players[b.at_player]
	if b.at_ticks > 0 and k ~= nil and k.out then
		kick.cancel_aftertouch(b)
	end
	if fx.pass_team == t then
		M.end_pass(state) -- their pass on its way just runs on
	end
	local lk = players[fx.lock]
	if fx.lock ~= 0 and lk ~= nil and lk.out then
		fx.lock = 0
	end
	local y = state.geom.wall_y + PARK
	for i = 1, #squad do
		local id = squad[i]
		local p = players[id]
		stand(p, 0, y, p.dir)
		input.clear(state.pads[p.slot])
		fx.beaten[id] = 0
	end
end

-- Side t's outfield players come back, each standing on his home facing the
-- goal he attacks (held where he may stand if a kick-off is pending).
local function bring_back(state, t)
	local fx = state.fixture
	local players = state.players
	local squad = fx.squads[t]
	fx.hide = 0
	M.place_homes(state)
	local s = attack_side(state, t)
	local dir = (s > 0) and 1 or 5
	local ko = restart.kickoff_pending(state)
	local clear = state.cfg.fixture.kickoff_clear
	if not (clear >= 0) then
		clear = 0
	end
	for i = 1, #squad do
		local id = squad[i]
		local p = players[id]
		p.out = nil
		local x, y = fx.home_x[id], fx.home_y[id]
		if ko ~= nil then
			if t ~= ko.team and s * x > -clear then
				x = -s * clear
			end
			x, y = restart.kickoff_place(state, ko, p, x, y)
		end
		stand(p, x, y, dir)
		input.clear(state.pads[p.slot])
		fx.beaten[id] = 0
	end
end

--- Bring the match in line with config fixture.hide_side (the mode's
-- refresh calls it, so it happens between steps, the moment the value is
-- set): take a side out of the match or bring it back. On any change both
-- brains start from fresh memory and the shared facts are made again, so
-- the next step sees nobody who has gone. Nothing happens while it agrees.
function M.apply_hide(state)
	local fx = state.fixture
	local want = hide_wanted(state)
	if want == fx.hide then
		return
	end
	if fx.hide ~= 0 then
		bring_back(state, fx.hide)
	end
	if want ~= 0 then
		take_out(state, want)
	end
	for t = 1, 2 do
		control.set_brain(state, t, fx.brains[t])
	end
	aim_throws(state)
	perceive.forget(state)
	perceive.run(state)
end

--- Mode setup (world.new). opts (all optional):
--   sides    { { brain = name, formation = name, homes = { { along,
--            across }, ... } }, { ... } } for team 1 and team 2. Both teams
--            must have the same number of homes; without homes each gets
--            fixture.players players on a plain line-up. A side may also
--            have moves = { [index of a home] = { def, mid, att = { along,
--            across } } } (a custom formation: SEGMENTS).
--   humans   array of { team, player = index in that team's squad }
--            (control.setup)
function M.setup(state, opts)
	local cfg = state.cfg
	local sides = type(opts) == "table" and type(opts.sides) == "table" and opts.sides or {}
	local s1 = type(sides[1]) == "table" and sides[1] or {}
	local s2 = type(sides[2]) == "table" and sides[2] or {}
	local n = 0
	if type(s1.homes) == "table" then
		n = #s1.homes
	end
	local h1, h2 = copy_homes(s1.homes, n), copy_homes(s2.homes, n)
	local m1, m2 = nil, nil
	if n < 1 or h1 == nil or h2 == nil then
		n = whole(cfg.fixture.players, 1)
		h1, h2 = fallback_homes(n), fallback_homes(n)
	else
		m1, m2 = copy_moves(s1.moves, n), copy_moves(s2.moves, n)
	end
	state.teams = {
		{ attacks = 2, defends = 1 },
		{ attacks = 1, defends = 2 },
	}
	state.stats = { shots = 0, on_target = 0, goals = 0, saves = 0, woodwork = 0, resets = 0 }
	local fx = {
		version = M.FORMAT,
		per_side = n,
		score = { 0, 0 },
		pause = 0,
		goal_timer = 0,
		goal_wait = 0,
		shot_by = 0, -- A SHOT RUNS THROUGH HIS OWN SIDE (dribble.lua): id of the man whose shot is on its way, 0 = none
		struck = 0, -- id of the last player to kick the ball since the kick-off (the scorer of a goal their keeper touched last), 0 = nobody
		behind = 0,
		kickoff_team = 1,
		first_kickoff = 1,
		phase = M.FIRST_HALF,
		running = 0,
		clock = 0,
		dead = 0,
		added = 0,
		announced = 0,
		whistle = 0,
		break_left = 0,
		shot = 0,
		goal_kick = 0,
		lock = 0,
		pass_by = 0,
		pass_team = 0,
		pass_to = 0,
		pass_ticks = 0,
		pass_free = 0,
		pass_aim = 0,
		pass_x = 0,
		pass_y = 0,
		pass_recv = 0,
		hide = 0,
		beaten = {},
		formations = { type(s1.formation) == "string" and s1.formation or "", type(s2.formation) == "string" and s2.formation or "" },
		homes = { h1, h2 },
		squads = { {}, {} },
		keepers = { 0, 0 },
		home_x = {},
		home_y = {},
		phase_x = { {}, {}, {} },
		phase_y = { {}, {}, {} },
		phased = { false, false },
		out_wait = 0, -- THE BALL RUNS ON: ticks until the restart of a ball that is out (0 = none waiting)
		out_kind = 0,
		out_team = 0,
		out_x = 0,
		out_y = 0,
		out_gi = 0,
	}
	if m1 ~= nil or m2 ~= nil then
		fx.moves = { m1 or false, m2 or false } -- SEGMENTS (no field at all without a move)
	end
	state.fixture = fx
	-- the roster: outfield players alternating between the teams, then the keepers
	local players = {}
	for i = 1, n do
		for t = 1, 2 do
			local id = #players + 1
			players[id] = new_player(id, t, "outfield", id, 0, 0, (t == 1) and 1 or 5)
			fx.squads[t][i] = id
		end
	end
	for t = 1, 2 do
		local id = #players + 1
		local g = state.geom.goals[state.teams[t].defends]
		local k = new_player(id, t, "keeper", id, g.line_x - g.side * cfg.fixture.keeper_depth, 0, (g.side > 0) and 5 or 1)
		players[id] = k
		keeper.init(state, k)
		fx.keepers[t] = id
	end
	state.players = players
	for id = 1, #players do
		fx.beaten[id] = 0
	end
	state.pads = input.new_pads(2 * n + 2) -- (the keepers' pads too, slot = id: THE PASS BACK, plan 82 B)
	state.percept = perceive.new(state)
	control.setup(state, { s1.brain, s2.brain }, type(opts) == "table" and opts.humans or nil)
	local h = hide_wanted(state)
	if h ~= 0 then
		take_out(state, h) -- (HIDE OPPOSITION from the start: before the first kick-off)
	end
	M.kickoff(state, "kickoff")
	M.refresh(state)
	perceive.run(state)
end

--- The config changed between steps: the homes follow the pitch, and
-- nothing is left outside walls a pitch resize has moved (as the sandbox
-- does it: a keeper back on his set position, an outfield player and a free
-- ball brought back to the wall at once).
function M.refresh(state)
	local fx = state.fixture
	if fx == nil or fx.squads == nil then
		return
	end
	M.place_homes(state)
	local geom = state.geom
	local players = state.players
	local body = state.cfg.player.body_radius
	if not (body > 0) then
		body = 0
	end
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" and not p.out and finite(p.x) and finite(p.y) then
			local lo, hi = pitch.x_range(geom, body, true)
			p.x = clamp(p.x, lo, hi)
			p.y = clamp(p.y, -(geom.wall_y - body), geom.wall_y - body)
		end
		if p.role == "keeper" and p.k_goal ~= nil then
			if p.x > geom.goals[2].stop or p.x < -geom.goals[1].stop or p.y > geom.wall_y or p.y < -geom.wall_y then
				if state.ball.held_by == p.id then
					state.ball.held_by = 0
				end
				local kx, ky = keeper_point(state, p)
				keeper.place(state, p, kx, ky)
			end
		end
	end
	local b = state.ball
	if b.held_by == 0 and finite(b.x) and finite(b.y) then
		local r = state.cfg.ball.radius
		local walled = state.cfg.walls.active > 0
		local lo, hi = pitch.x_range(geom, r, walled)
		b.x = clamp(b.x, lo, hi)
		if walled then
			b.y = clamp(b.y, -(geom.wall_y - r), geom.wall_y - r)
		end
	end
	aim_throws(state)
	M.apply_hide(state)
end

--- world.reset_ball: a kick-off by the team whose turn it is (no score).
-- The debug reset button asks for one with reason "debug".
function M.reset_ball(state, reason)
	M.kickoff(state, reason)
end

-- |x| beyond which the ball has left the playing area at end gi (as the
-- sandbox has it).
local function out_x(state, gi, slack)
	local geom = state.geom
	local g = geom.goals[gi]
	if g.kind == pitch.NET then
		return g.stop + slack
	end
	return geom.half_length + state.cfg.ball.radius + geom.post_radius
end

-- Is a fixture switch on (a whole number, 1 or more)?
local function on(v)
	return whole(v, 0) >= 1
end

-- The side defending goal gi.
local function defender_of(state, gi)
	if state.teams[1].defends == gi then
		return 1
	end
	return 2
end

-- The ball out over a line (fixture.lines = 1; see THE BALL OUT OF PLAY in
-- The restart of a ball that went out: a goal kick is the keeper's of end
-- gi; a throw-in or corner is `team`'s at (x, y).
local function begin_out(state, kind, team, x, y, gi)
	if kind == restart.GOAL_KICK then
		M.give_to_keeper(state, gi)
		return
	end
	local e = events.emit(state, "out")
	e.kind = kind
	e.team = team
	e.x, e.y = x, y
	M.end_pass(state)
	restart.begin(state, kind, team, x, y)
end

-- THE BALL RUNS ON (plan 57; fixture.out_wait_ticks; the owner, 27 Nov
-- 2026, of practice: "let the ball go off the pitch and bounce around a
-- bit, give a delay before it magically appears in the keepers hands
-- again"). With the key above 0 a ball that goes out is not stopped at
-- once: what it is (throw-in, corner, goal kick), whose, and where from
-- are settled as it crosses the line (state.fixture.out_kind 1 throw-in,
-- 2 corner, 3 goal kick; out_team, out_x, out_y, out_gi), and for
-- out_wait_ticks it rolls and bounces on as any ball does (off the run-off
-- walls), dead: nobody can gather, strike, save or challenge for it
-- (dribble.lua, kick.lua, keeper.lua, receive.lua: state.fixture.out_wait),
-- no goal is given, the clock is held (M.dead_ball). Then its restart
-- begins as it would have. A ball that escapes the run-off or breaks in
-- that time is dealt with as ever (and the wait is over). Key absent or 0:
-- as before, the restart on the tick it is out.
local function finish_out(state)
	local fx = state.fixture
	local code, team, x, y, gi = fx.out_kind, fx.out_team, fx.out_x, fx.out_y, fx.out_gi
	fx.out_wait, fx.out_kind = 0, 0
	if gi ~= 1 and gi ~= 2 then
		gi = 1
	end
	local kind = (code == 1 and restart.THROW_IN) or (code == 2 and restart.CORNER) or restart.GOAL_KICK
	local b = state.ball
	dribble.release(state, nil)
	if b.in_goal ~= 0 then
		b.in_goal = 0 -- it rolled into a net while dead: no goal, and it is put back in play
	end
	begin_out(state, kind, team, x, y, gi)
end

-- the header). Returns true if it is out (and its restart has begun).
local function out_of_play(state)
	local fc = state.cfg.fixture
	local b = state.ball
	local geom = state.geom
	local r = state.cfg.ball.radius
	local hl, hw = geom.half_length, geom.half_width
	local gi = pitch.goal_index(b.x)
	local g = geom.goals[gi]
	local ay = b.y
	local vy = b.vy
	if ay < 0 then
		ay, vy = -ay, -vy
	end
	-- over a line = the whole ball beyond its outer edge (at a goal line the
	-- edge a goal is given at, ball.lua: g.plane)
	local edge_x = g.plane + r
	local half_line = geom.line_width * 0.5
	if not (half_line > 0) then
		half_line = 0
	end
	local edge_y = hw + half_line + r
	local over_goal = g.kind == pitch.NET and g.side * b.x > edge_x
	local over_touch = ay > edge_y
	if not over_goal and not over_touch then
		return false
	end
	if over_goal and over_touch then
		-- over both: the line it crossed first (the longer ago)
		local vx = g.side * b.vx
		local tg, tt = huge, huge
		if vx > 0 then
			tg = (g.side * b.x - edge_x) / vx
		end
		if vy > 0 then
			tt = (ay - edge_y) / vy
		end
		if tt > tg then
			over_goal = false
		else
			over_touch = false
		end
	end
	local last = 0
	local lt = state.players[b.last_touch]
	if b.last_touch ~= 0 and lt ~= nil then
		last = lt.team
	end
	local sy = (b.y >= 0) and 1 or -1
	local kind, team, x, y
	if over_touch then
		-- a throw-in from where it crossed, for the side that did not touch it
		-- last (nobody: the side defending that half)
		kind = restart.THROW_IN
		team = (last ~= 0) and (3 - last) or defender_of(state, gi)
		if team == state.fixture.hide then
			team = 3 - team -- HIDE OPPOSITION: the side that plays throws it in
		end
		local back = 0
		if vy > 0 then
			back = (ay - edge_y) / vy
			if back > state.dt then
				back = state.dt
			end
		end
		x = b.x - b.vx * back
		local lim = hl - fc.throw_in_inset
		if not (lim > 0) then
			lim = 0
		end
		x = clamp(x, -lim, lim)
		y = sy * hw
	else
		local attacker = 3 - defender_of(state, gi)
		if last == 0 or last == attacker or attacker == state.fixture.hide then
			-- a goal kick (HIDE OPPOSITION: their corner is a goal kick)
			kind, team, x, y = restart.GOAL_KICK, 0, 0, 0
		else
			kind = restart.CORNER
			team = attacker
			x, y = g.side * hl, sy * hw
		end
	end
	-- THE BALL RUNS ON (fixture.out_wait_ticks): what it is and whose is
	-- settled now, the restart waits
	local wait = whole(fc.out_wait_ticks, 0)
	if wait > 0 then
		local fx = state.fixture
		fx.out_wait = wait
		fx.out_kind = (kind == restart.THROW_IN and 1) or (kind == restart.CORNER and 2) or 3
		fx.out_team, fx.out_x, fx.out_y, fx.out_gi = team, x, y, gi
		M.end_pass(state)
		return true
	end
	begin_out(state, kind, team, x, y, gi)
	return true
end

-- Is the "kick" event e a shot (SHOTS in the header)? The line it left on
-- is the ball's own (the kick's error, a through ball's aim) while the ball
-- is still on that kick at the end of the step; if something has met it
-- already (a keeper's hands, a post, another man), the way the kicker faces.
local function is_shot(state, e)
	return dribble.aimed(state, e) -- (the line, shared with A SHOT RUNS THROUGH HIS OWN SIDE)
end

--- The pass on its way is over (see THE PASS ON ITS WAY in the header):
-- forget it, and let its side's controllers be switched at once on the next
-- tick (SWITCHING rule 6).
function M.end_pass(state)
	local fx = state.fixture
	if fx.pass_by ~= 0 then
		fx.pass_free = fx.pass_team
	end
	fx.pass_by, fx.pass_team, fx.pass_to, fx.pass_ticks = 0, 0, 0, 0
	fx.pass_aim, fx.pass_x, fx.pass_y = 0, 0, 0
	fx.pass_recv = 0
	if fx.pass_thru ~= nil then
		fx.pass_thru = 0
	end
end

-- A "kick" event e: any kick ends the pass on its way (somebody has struck
-- the ball); a tap pass or a through ball by an outfield player starts one.
local function pass_struck(state, e)
	local fx = state.fixture
	M.end_pass(state)
	local p = state.players[e.player]
	if p == nil or (p.role ~= "outfield" and not back_pass.on(state, p)) then -- (his keeper's pass with his feet is a pass too: THE PASS BACK, plan 82 B)
		return
	end
	if dribble.pass_kick(e, state.cfg) then
		fx.pass_by, fx.pass_team, fx.pass_to, fx.pass_ticks = p.id, p.team, 0, 0
		local to = state.players[e.to or 0]
		if to ~= nil and to.team == p.team and to.id ~= p.id then
			fx.pass_to = to.id
			if e.through == true and e.px ~= nil and e.py ~= nil then
				-- the low through ball, or the cross (plan 79): the point its man runs for
				fx.pass_aim, fx.pass_x, fx.pass_y = 1, e.px, e.py
			elseif e.through ~= true then
				fx.pass_recv = 1 -- a ball to his feet: he is brought to it (THE MAN IT IS FOR)
			end
		end
		fx.pass_free = 0
		-- THE THROUGH BALL ON ITS WAY (plan 84): 1 the low one, 2 the lofted
		-- one (not the cross, which is a high ball like any other)
		fx.pass_thru = (e.through == true and e.cross ~= true) and ((e.lofted == true) and 2 or 1) or 0
	end
end

-- A keeper's "throw" event e (keeper.lua): a throw to a man (e.to,
-- fixture.keeper_throw_to_man) is a pass on its way to him, so his side's
-- brain sends him to it. (Any other throw changes nothing here: while he
-- held the ball no pass was on its way.)
local function pass_thrown(state, e)
	local fx = state.fixture
	local p = state.players[e.player]
	local to = state.players[e.to or 0]
	if p ~= nil and to ~= nil and to.team == p.team and to.id ~= p.id then
		M.end_pass(state)
		fx.pass_by, fx.pass_team, fx.pass_to, fx.pass_ticks = p.id, p.team, to.id, 0
		fx.pass_recv = 1 -- thrown to his feet: he is brought to it (THE MAN IT IS FOR)
		fx.pass_free = 0
		if e.through == true then
			-- a person's Triangle (keeper.lua THE KEEPER'S BALL IS YOURS): the
			-- high through ball, played ahead of him, not to his feet
			fx.pass_recv = 0
			fx.pass_thru = 2 -- (plan 84: THE THROUGH BALL ON ITS WAY)
		end
	end
end

-- The pass on its way, at the end of a tick of play: over when anybody
-- else has touched the ball, anybody has it at his feet or in his hands, it
-- is in a goal or out (a restart pending), it has all but stopped on the
-- grass (fixture.pass_dead_speed) or fixture.pass_wait_ticks have passed.
-- With fixture.no_cut_out (A PASS IS NEVER CUT OUT in the header) it lives
-- to fixture.loose_speed and fixture.pass_max_ticks instead, and is also
-- over once it has come back off a wall, the woodwork or a net.
local function pass_on(state)
	local fx = state.fixture
	if fx.pass_by == 0 then
		return
	end
	local fc = state.cfg.fixture
	local b = state.ball
	local dead, most = fc.pass_dead_speed, fc.pass_wait_ticks
	local back = false
	if dribble.no_cut(state.cfg) then
		dead, most = fc.loose_speed, fc.pass_max_ticks
		back = b.rebound ~= 0
	end
	if not (dead >= 0) then
		dead = 0
	end
	local slow = b.z <= 0 and b.vz == 0 and b.vx * b.vx + b.vy * b.vy < dead * dead
	if b.last_touch ~= fx.pass_by or b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 or fx.restart ~= nil or slow or back
		or fx.pass_ticks >= whole(most, 0) then
		M.end_pass(state)
		return
	end
	fx.pass_ticks = fx.pass_ticks + 1
end

-- The goal for side `side` was given (THE SCORER RUNS BACK): every
-- outfield man of both sides runs back to his kick-off place from now; the
-- scorer celebrates with his own, the rest of his side with the stock
-- cheer, each from his own moment; the side that conceded only runs. The
-- scorer is the last to touch the ball, if he is an outfield player of
-- that side, or, when their keeper got a hand to it on its way in, the man
-- who struck it: nobody after an own goal or a goal last touched by a
-- keeper or by nobody (then his whole side cheers).
local function celebrate(state, side)
	local fx = state.fixture
	local fc = state.cfg.fixture
	local b = state.ball
	local players = state.players
	local p = b.last_touch ~= 0 and players[b.last_touch] or nil
	if p ~= nil and p.role == "keeper" and p.team ~= side then
		-- their keeper got a hand to it on its way in: the man who struck it scored
		p = fx.struck ~= 0 and players[fx.struck] or nil
	end
	if p == nil or p.role ~= "outfield" or p.out or p.team ~= side then
		p = nil
	end
	local scorer = p and p.id or 0
	if b.owner ~= 0 then
		dribble.release(state, nil)
	end
	kickoff_spots(state) -- (fx.kickoff_team is the side that conceded: set before this)
	local tick = state.tick
	local spread = whole(fc.celebrate_spread_ticks, 0)
	local long = whole(fc.celebrate_ticks, 0)
	for t = 1, 2 do
		local squad = fx.squads[t]
		local n = #squad
		-- THE STAGGER: each team-mate's cheer starts at his own moment, his
		-- squad place shuffled by a step that visits every place once and
		-- turned by the goal's tick, so it is not the same order every goal
		local step = 1
		for _, k in ipairs(STAGGER_STEPS) do
			if n % k ~= 0 then
				step = k
				break
			end
		end
		for i = 1, n do
			local q = players[squad[i]]
			if not q.out then
				local cel, at, stop = 0, 0, 0
				if q.id == scorer then
					-- his own, as random as it looks: from the goal's tick and his id
					cel = (tick + 2 * q.id) % 3 + 1
					at, stop = tick, 0
				elseif t == side and long > 0 then
					local order = ((i - 1) * step + tick) % n -- 0 .. n - 1, every one once
					cel = 1 -- the stock one: both arms up (anim.lua "cheer")
					at = tick + 1 + floor(spread * (order + 1) / n)
					stop = at + long
				end
				player.start_return(q, SPOT_X[q.id], SPOT_Y[q.id], cel, at, stop)
			end
		end
	end
	-- a person's press on the man he drives is over (kick.lua THE PRESS
	-- STRIKE): nothing of it can go off when he is given back
	local ctl = state.control
	for c = 1, #ctl do
		local q = players[ctl[c].player]
		if q ~= nil and q.role == "outfield" then
			kick.press_handover(state, q, ctl[c])
		end
	end
end

-- Is everybody back for the kick-off after a goal (THE SCORER RUNS BACK)?
-- Every outfield man stopped on his place, no team-mate still celebrating,
-- each keeper standing on his set position.
local function all_back(state)
	if player.running_back(state) then
		return false
	end
	local players = state.players
	local tick = state.tick
	local near = state.cfg.fixture.goal_back_near
	if not (near > 0) then
		near = 0
	end
	for i = 1, #players do
		local p = players[i]
		if p.role == "outfield" then
			if (p.cel_end or 0) > tick and p.run_back ~= 0 then
				return false -- still cheering
			end
		elseif p.role == "keeper" then
			local kx, ky = keeper_point(state, p)
			local dx, dy = p.x - kx, p.y - ky
			if p.k_state ~= "set" or p.speed > 0 or dx * dx + dy * dy > near * near then
				return false
			end
		end
	end
	return true
end

-- FREE KICK PRACTICE (plan 69): a free kick to the side a person plays for
-- (nobody: team 1), config fixture.fk_out m from the goal line it attacks
-- and fk_across m across (+ = the pitch's +y as that side attacks +x), to
-- its man nearest the spot. Whatever was going on is forgotten.
local function practice_free_kick(state)
	local fx = state.fixture
	local fc = state.cfg.fixture
	local team = state.control[1] and state.control[1].team or 1
	if fx.phase == M.HALF_TIME or fx.phase == M.FULL_TIME then
		return
	end
	local gi = state.teams[team].attacks
	local s = state.geom.goals[gi].side
	local x = s * (state.geom.half_length - fc.fk_out)
	local y = s * fc.fk_across
	dribble.release(state, nil)
	fx.out_wait, fx.out_kind = 0, 0
	fx.restart, fx.lock, fx.goal_kick, fx.shot = nil, 0, 0, 0
	fx.goal_timer, fx.goal_wait, fx.pause, fx.behind = 0, 0, 0, 0
	penalty.clear(state)
	free_kick.clear(state)
	player.end_run_back(state)
	M.end_pass(state)
	for t = 1, 2 do
		local k = state.players[fx.keepers[t]]
		local kx, ky = keeper_point(state, k)
		keeper.place(state, k, kx, ky)
	end
	ball.place(state.ball, x, y, 0)
	kick.cancel_aftertouch(state.ball)
	local squad = hide.squad(state, team)
	local on, best = 0, 0
	for i = 1, #squad do
		local p = state.players[squad[i]]
		local dx, dy = p.x - x, p.y - y
		local d2 = dx * dx + dy * dy
		if on == 0 or d2 < best then
			on, best = p.id, d2
		end
	end
	if on ~= 0 then
		free_kick.award(state, gi, 0, on, x, y, 1)
	end
end

-- A FOUL (see the header): the "foul" event e of a sliding tackle (plan 77,
-- match/sim/slide.lua), with the ball still in play. Inside the penalty
-- area of the goal the fouled man's side attacks: a penalty
-- (penalty.award); else in that side's attacking final third: the dial free
-- kick (free_kick.award); anywhere else the plain free kick on the spot
-- (restart.lua THE PLAIN FREE KICK), begun now. Returns true when the plain
-- free kick has begun (the rest of this tick's rules do not run).
local function give_foul(state, e)
	local fx = state.fixture
	local o = state.players[e.on]
	if o == nil or o.id ~= e.on or o.role ~= "outfield" or o.out then
		return false
	end
	local b = state.ball
	if fx.restart ~= nil or fx.out_wait > 0 or fx.pause > 0 or fx.goal_kick ~= 0 or state.penalty ~= nil or free_kick.dead(state)
		or b.in_goal ~= 0 or b.held_by ~= 0 or (fx.phase ~= M.FIRST_HALF and fx.phase ~= M.SECOND_HALF) then
		return false
	end
	local geom = state.geom
	local goal = state.teams[o.team].attacks
	local g = geom.goals[goal]
	local x, y = e.x, e.y
	local ay = (y < 0) and -y or y
	if g.side * x >= geom.penalty_area_x and ay <= geom.penalty_area_half_width then
		penalty.award(state, goal, e.by, e.on)
		return false
	end
	if free_kick.in_zone(state, g, x, y) then
		free_kick.award(state, goal, e.by, e.on, x, y)
		return false
	end
	-- the plain free kick, on the pitch and clear of the lines
	local r = state.cfg.ball.radius
	local hl = geom.half_length - 2 * state.cfg.dribble.carry_distance
	local hw = geom.half_width - r
	x = (x > hl) and hl or ((x < -hl) and -hl or x)
	y = (y > hw) and hw or ((y < -hw) and -hw or y)
	fx.shot = 0
	fx.behind = 0
	M.end_pass(state)
	restart.begin(state, restart.FREE, o.team, x, y)
	return true
end

-- Play in a half: count, score, restart (world step 8 outside the breaks).
local function play(state, ball_ok)
	local fx = state.fixture
	local fc = state.cfg.fixture
	local stats = state.stats
	local b = state.ball
	local geom = state.geom
	local ev = state.events

	local scored = 0
	local foul = nil -- (A FOUL: a sliding tackle's, plan 77)
	fx.pass_free = 0 -- (only for the tick after a pass has ended: SWITCHING rule 6)
	for i = 1, #ev do
		local e = ev[i]
		local t = e.type
		if t == "foul" then
			foul = foul or e
		elseif t == "kick" then
			fx.struck = e.player
			-- A SHOT RUNS THROUGH HIS OWN SIDE (dribble.lua): any kick ends the
			-- shot before it; a shot starts its own
			fx.shot_by = dribble.through_shot(state, e) and e.player or 0
			pass_struck(state, e)
			-- (a press strike, kick.lua: its open ball is not a shot yet, and a
			-- ball that grows when what it grew from was counted is not counted twice)
			if not e.open and e.header ~= head.CLEAR and not (e.grown and fx.shot == e.player) and is_shot(state, e) then
				stats.shots = stats.shots + 1
				fx.shot = e.player
				local s = events.emit(state, "shot") -- (after the events this loop looks at)
				s.player = e.player
				s.team = state.players[e.player].team
			end
			local rs = fx.restart
			if rs ~= nil and e.player == rs.taker then
				restart.kicked(state, state.players[e.player], e.kind) -- his corner has gone
			end
		elseif t == "throw" then
			pass_thrown(state, e)
		elseif t == "post" then
			stats.woodwork = stats.woodwork + 1
		elseif t == "save" or t == "catch" then
			stats.saves = stats.saves + 1
			stats.on_target = stats.on_target + 1
			fx.shot = 0
		elseif t == "goal" and scored == 0 then
			scored = e.goal
		end
	end
	if fx.goal_kick ~= 0 and b.held_by ~= fx.goal_kick then
		fx.goal_kick = 0 -- the keeper has thrown his goal kick
	end
	if (fx.shot_by or 0) ~= 0 and not dribble.shot_alive(state, fx.shot_by) then
		fx.shot_by = 0 -- A SHOT RUNS THROUGH HIS OWN SIDE: that shot is over
	end

	-- A FOUL (see the header): a penalty or a free kick given now; the plain
	-- free kick begins at once (no goal on this tick or before)
	if foul ~= nil and scored == 0 and fx.goal_timer == 0 and give_foul(state, foul) then
		return
	end

	-- A PENALTY (see the header): given, its pause and set-up, until it is
	-- struck (a goal given before or on this tick stands instead)
	local pen_dead, pen_set = penalty.rules(state, fx.goal_timer > 0 or (scored ~= 0 and fx.out_wait == 0))
	if pen_set then
		local pen = penalty.pending(state)
		fx.behind = 0
		restart.penalty(state, pen.team, pen.on, state.players[pen.on].dir)
	end
	if pen_dead then
		fx.shot = 0
		M.end_pass(state)
		return
	end

	-- A FREE KICK (plan 69, match/sim/free_kick.lua): given, its pause and
	-- set-up, until it is struck. Free kick practice asks for one by
	-- changing config fixture.fk_go.
	local go = fc.fk_go
	if type(go) == "number" and go ~= (fx.fk_seen or 0) then
		fx.fk_seen = go
		practice_free_kick(state)
	end
	local fk_dead, fk_set = free_kick.rules(state, fx.goal_timer > 0 or scored ~= 0)
	if fk_set then
		local fk = state.free_kick
		fx.behind = 0
		restart.free_kick(state, fk.team, fk.on, state.players[fk.on].dir)
	end
	if fk_dead then
		fx.shot = 0
		M.end_pass(state)
		return
	end

	-- After a goal: the countdown to the kick-off, nothing else.
	-- On its last tick it waits for everybody to be back in his place
	-- (THE SCORER RUNS BACK), but never past fixture.celebrate_max_ticks
	-- from the goal.
	if fx.goal_timer > 0 then
		if fx.goal_timer > 1 then
			fx.goal_timer = fx.goal_timer - 1
		elseif not all_back(state) and fx.goal_wait < whole(fc.celebrate_max_ticks, 0) - whole(fc.goal_reset_ticks, 1) then
			fx.goal_wait = fx.goal_wait + 1 -- (goal_timer stays 1: the ball is still dead and the clock held)
		else
			M.kickoff(state, "goal")
		end
		return
	end
	if fx.pause > 0 then
		fx.pause = fx.pause - 1
	end

	if scored ~= 0 and fx.out_wait == 0 then -- (a ball that was out already scores nothing: THE BALL RUNS ON)
		local scorer = (state.teams[1].attacks == scored) and 1 or 2
		fx.score[scorer] = fx.score[scorer] + 1
		stats.goals = stats.goals + 1
		stats.on_target = stats.on_target + 1
		fx.kickoff_team = 3 - scorer
		local delay = whole(fc.goal_reset_ticks, 1)
		fx.goal_timer = delay
		fx.goal_wait = 0
		fx.behind = 0
		fx.shot = 0
		fx.lock = 0
		M.end_pass(state)
		celebrate(state, scorer)
		return
	end

	-- broken, or out over an end or sideways
	local slack = fc.bounds_slack
	if not (slack >= 0) then
		slack = 0
	end
	if not ball_ok or not (finite(b.x) and finite(b.y)) or b.y > geom.wall_y + slack or b.y < -geom.wall_y - slack then
		M.kickoff(state, "bounds")
		return
	end
	local lines = on(fc.lines)
	if fx.out_wait > 0 then
		-- THE BALL RUNS ON: out already, its restart waiting
		fx.out_wait = fx.out_wait - 1
		if fx.out_wait == 0 then
			finish_out(state)
			return
		end
	elseif lines and fx.restart == nil and b.held_by == 0 and b.in_goal == 0 and out_of_play(state) then
		return
	end
	if b.x > out_x(state, 2, slack) then
		M.give_to_keeper(state, 2)
		return
	end
	if b.x < -out_x(state, 1, slack) then
		M.give_to_keeper(state, 1)
		return
	end

	-- dead behind a goal line (the lines live: it was out at once)
	if not lines and b.held_by == 0 and b.in_goal == 0 then
		local gi = pitch.goal_index(b.x)
		local g = geom.goals[gi]
		if g.side * b.x > geom.half_length + state.cfg.ball.radius then
			fx.behind = fx.behind + 1
		else
			fx.behind = 0
		end
		if fx.behind >= whole(fc.behind_ticks, 1) then
			M.give_to_keeper(state, gi)
			return
		end
	else
		fx.behind = 0
	end

	-- a shot is on its way until it is saved, goes in, goes dead, stops or
	-- somebody else touches it
	if fx.shot ~= 0 then
		local stopped = b.z <= 0 and b.vz == 0 and b.vx == 0 and b.vy == 0
		if b.last_touch ~= fx.shot or b.held_by ~= 0 or b.owner ~= 0 or b.in_goal ~= 0 or fx.restart ~= nil or stopped then
			fx.shot = 0
		end
	end

	pass_on(state)
	aim_throws(state)
end

-- The whistle: the half is over (see THE CLOCK in the header).
local function whistle(state)
	local fx = state.fixture
	local b = state.ball
	dribble.release(state, nil)
	kick.cancel_aftertouch(b)
	b.held_by = 0
	if b.in_goal == 0 then
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
		ball.end_flight(b)
	end
	fx.restart = nil
	penalty.clear(state) -- (A PENALTY: forgotten)
	free_kick.clear(state) -- (and a free kick)
	fx.lock = 0
	fx.goal_kick = 0
	fx.shot = 0
	fx.goal_timer = 0
	fx.goal_wait = 0
	fx.pause = 0
	fx.behind = 0
	fx.whistle = 0
	M.end_pass(state)
	player.end_run_back(state) -- (nobody is running back: the clock holds until his kick-off; this only makes sure)
	-- nobody's kick goes after the whistle: every swing is over, every pad
	-- starts again from nothing and every controller lets go first
	local players = state.players
	for i = 1, #players do
		if players[i].role == "outfield" then
			players[i].swing_ticks = 0
			players[i].chip_wait = nil -- (plan 67: no finish waits for a second tap)
		end
	end
	local pads = state.pads
	for i = 1, #pads do
		input.clear(pads[i])
	end
	local ctl = state.control
	for c = 1, #ctl do
		ctl[c].wait_up = 1
	end
	local e
	if fx.phase == M.FIRST_HALF then
		fx.phase = M.HALF_TIME
		fx.break_left = whole(state.cfg.fixture.halftime_ticks, 0)
		e = events.emit(state, "half_time")
	else
		fx.phase = M.FULL_TIME
		e = events.emit(state, "full_time")
	end
	e.score = { fx.score[1], fx.score[2] }
end

-- After half-time: the teams change ends and the side that did not kick off
-- the match kicks off the second half.
local function second_half(state)
	local fx = state.fixture
	local teams = state.teams
	for t = 1, 2 do
		teams[t].attacks, teams[t].defends = teams[t].defends, teams[t].attacks
	end
	local players = state.players
	for t = 1, 2 do
		local k = players[fx.keepers[t]]
		k.k_goal = teams[t].defends
		local g = state.geom.goals[k.k_goal]
		local dir = (g.side > 0) and 5 or 1
		k.dir = dir
		k.fx, k.fy = trig.dir_vec(dir)
	end
	fx.phase = M.SECOND_HALF
	fx.kickoff_team = 3 - fx.first_kickoff
	fx.running, fx.clock, fx.dead = 0, 0, 0
	fx.added, fx.announced, fx.whistle, fx.break_left = 0, 0, 0, 0
	M.kickoff(state, "kickoff")
end

--- Is the ball dead (the clock held)? A throw-in, corner or kick-off
-- pending (a kick-off until it is kicked: its pause and the wait after it),
-- a goal kick in the keeper's hands, the countdown to a kick-off after a
-- goal, a penalty given or set up and not yet struck.
function M.dead_ball(state)
	local fx = state.fixture
	return fx.restart ~= nil or fx.goal_kick ~= 0 or fx.goal_timer > 0 or fx.pause > 0 or fx.out_wait > 0 or penalty.dead(state) or free_kick.dead(state)
end

-- One tick of the clock (see THE CLOCK in the header).
local function clock_step(state)
	local fx = state.fixture
	local fc = state.cfg.fixture
	if not on(fc.clock) then
		return
	end
	if fx.running == 0 then
		if fx.pause > 0 or fx.goal_timer > 0 or restart.kickoff_pending(state) ~= nil then
			return -- it starts with the half's kick-off: the moment it is kicked
		end
		fx.running = 1
	end
	if M.dead_ball(state) then
		fx.dead = fx.dead + 1 -- held: lost time, given back as added time
		return
	end
	fx.clock = fx.clock + 1
	local half = whole(fc.half_ticks, 45)
	local minute = half / 45
	if fx.announced == 0 and fx.clock >= half then
		local lo, hi = whole(fc.added_min, 0), whole(fc.added_max, 0)
		if hi < lo then
			hi = lo
		end
		local share = fc.added_share
		if not (share > 0) then
			share = 0
		end
		local minutes = floor(fx.dead * share / minute + 0.5)
		if minutes < lo then
			minutes = lo
		elseif minutes > hi then
			minutes = hi
		end
		fx.added = floor(minutes * minute + 0.5)
		fx.announced = 1
		local e = events.emit(state, "added_time")
		e.minutes = minutes
		e.half = (fx.phase == M.FIRST_HALF) and 1 or 2
	end
	if fx.announced == 1 and fx.clock >= half + fx.added then
		if fx.shot ~= 0 and fx.whistle < whole(fc.whistle_wait_ticks, 0) then
			fx.whistle = fx.whistle + 1 -- a shot is on its way
		else
			whistle(state)
		end
	end
end

--- World step 8: the clock, count, score, restart.
function M.rules(state, ball_ok)
	local fx = state.fixture
	if fx.phase == M.HALF_TIME then
		fx.break_left = fx.break_left - 1
		if fx.break_left <= 0 then
			second_half(state)
		end
	elseif fx.phase ~= M.FULL_TIME then -- (full time: the match is over)
		play(state, ball_ok)
		clock_step(state)
	end
	back_pass.rules(state) -- THE PASS BACK (plan 82 B): is the ball his keeper's not to handle?
end

--- What a scoreboard shows (match/api.lua m:clock()).
function M.clock(state)
	local fx = state.fixture
	local fc = state.cfg.fixture
	local half = whole(fc.half_ticks, 45)
	local minute = half / 45
	local second = (fx.phase == M.SECOND_HALF or fx.phase == M.FULL_TIME) and 2 or 1
	local base = (second == 2) and 45 or 0
	local played = fx.clock
	local m, stoppage = floor(played / minute), 0
	if played >= half then
		m = 45
		if played > half then
			-- the added minute the last tick played fell in: a whistle on
			-- time shows the last one (45+2 for two minutes), not the next
			stoppage = floor((played - 1 - half) / minute) + 1
		end
	end
	local into = played - floor(played / minute) * minute
	local added_minutes = 0
	if fx.announced == 1 then
		added_minutes = floor(fx.added / minute + 0.5)
	end
	return {
		on = on(fc.clock),
		phase = fx.phase,
		half = second,
		running = fx.running == 1 and (fx.phase == M.FIRST_HALF or fx.phase == M.SECOND_HALF) and not M.dead_ball(state),
		minute = base + m,
		second = floor(into * 60 / minute),
		stoppage = stoppage,
		added = added_minutes,
		announced = fx.announced == 1,
		ticks = played,
		break_left = fx.break_left,
		finished = fx.phase == M.FULL_TIME,
	}
end

----------------------------------------------------------------------------
-- Switching (see SWITCHING in the header)
----------------------------------------------------------------------------

-- Triangle: the k-th nearest outfield player of ctl's side to the ball, not
-- counting the one he drives (k = 1 the nearest; ties to the lower squad
-- index). Picked by k passes of a plain scan (no sort). 0 if there is none.
local function nearest_kth(state, ctl, k, skip)
	local fx = state.fixture
	local players = state.players
	local b = state.ball
	local squad = fx.squads[ctl.team]
	local prev_d, prev_i = -1, 0
	local pick = 0
	for _ = 1, k do
		local best, bd, bi = 0, huge, 0
		for i = 1, #squad do
			local id = squad[i]
			if id ~= ctl.player and id ~= skip then
				local p = players[id]
				local dx, dy = p.x - b.x, p.y - b.y
				local d2 = dx * dx + dy * dy
				local after = d2 > prev_d or (d2 == prev_d and i > prev_i)
				if after and (d2 < bd or (d2 == bd and i < bi)) then
					best, bd, bi = id, d2, i
				end
			end
		end
		if best == 0 then
			return 0
		end
		pick, prev_d, prev_i = best, bd, bi
	end
	return pick
end

-- Is an optional switch on? (A key a match's config may not have at all:
-- missing = off, so the rule it guards plays as before.)
local function key_on(v)
	return type(v) == "number" and v >= 1
end

-- TRIANGLE'S BEST PLACED MAN (rule 5 with fixture.switch_tri_best; plan 79): the
-- k-th of ctl's side's outfield players, not counting the one he drives,
-- by how well placed he is to get to the ball now: while the other side
-- has it (perception's poss), every man goal side of the ball (no further
-- from his own goal line than it is) before every man behind it; then the
-- sooner he gets to the ball (percept.meet), then the nearer it, then the
-- lower squad index. Picked by k passes of a plain scan (no sort). 0 if
-- there is none.
local function best_kth(state, ctl, k, skip)
	local fx = state.fixture
	local players = state.players
	local b = state.ball
	local P = state.percept
	local squad = fx.squads[ctl.team]
	local defending = P.poss ~= 0 and P.poss ~= ctl.team
	local own = state.geom.goals[state.teams[ctl.team].defends].side
	-- a man's place in the order: (behind, meet, d2, i), compared in turn
	local function before(bh, m, d2, i, bh2, m2, d22, i2)
		if bh ~= bh2 then
			return bh < bh2
		elseif m ~= m2 then
			return m < m2
		elseif d2 ~= d22 then
			return d2 < d22
		end
		return i < i2
	end
	local pb, pm, pd, pi = -1, -1, -1, 0 -- the last one picked (nothing yet)
	local pick = 0
	for _ = 1, k do
		local best, bb, bm, bd, bi = 0, 0, 0, 0, 0
		for i = 1, #squad do
			local id = squad[i]
			local p = players[id]
			if id ~= ctl.player and id ~= skip and not p.out then
				local bh = (defending and own * (p.x - b.x) < 0) and 1 or 0
				local dx, dy = p.x - b.x, p.y - b.y
				local d2 = dx * dx + dy * dy
				local m = P.meet[id]
				local after = pi == 0 or before(pb, pm, pd, pi, bh, m, d2, i)
				if after and (best == 0 or before(bh, m, d2, i, bb, bm, bd, bi)) then
					best, bb, bm, bd, bi = id, bh, m, d2, i
				end
			end
		end
		if best == 0 then
			return 0
		end
		pick, pb, pm, pd, pi = best, bb, bm, bd, bi
	end
	return pick
end

local on_the_way -- (below: THE MAN ON THE WAY TO GOAL)
local best_placed -- (below: THE BEST PLACED MAN)

-- THE NEARER MAN (rule 6 with fixture.switch_closer; see the header): the
-- team-mate control should move to, or 0 to keep the man he has. The
-- point to be got to is the ball (an owned ball: the man on it is there),
-- or for a loose ball where his side's first man meets it (a ball played a
-- long way: where it is going). Only a man nearer that point than the one
-- he drives counts, and of those the one who gets to the ball soonest
-- (perception's meet; ties to the lower squad index). Nobody while the man
-- he drives is at the ball (perceive.at_ball).
local function nearer_man(state, team, me, P, fc)
	if perceive.at_ball(state, me) then
		return 0
	end
	local b = state.ball
	local rx, ry = b.x, b.y
	local players = state.players
	local squad = state.fixture.squads[team]
	if b.owner == 0 then
		local f = P.first[team]
		-- THEIR MAN GETS IT FIRST (fixture.switch_their_first; the owner, 26
		-- Nov 2026, of their high ball in the air to a forward and control
		-- going to a centre-back 30 m off, the man who would have met the
		-- ball had nobody of theirs touched it: "why on earth woukd it gie
		-- thaht defender that is miles away from teh ball at this
		-- moment"): the ball is loose and one of theirs gets to it before
		-- any of ours. Then the place that counts is where HE gets it, and
		-- control goes to our man nearest that place (a goal-side one
		-- before any other), if he is at least switch_their_first metres
		-- nearer it than the man he drives. Second result true: picked by
		-- distance, so the caller asks for no margin in ticks.
		local o = P.first[3 - team]
		local w = fc.switch_their_first
		if type(w) == "number" and w > 0 and o ~= 0 and (f == 0 or P.first_t[3 - team] < P.first_t[team]) then
			rx, ry = P.mx[o], P.my[o]
			local own = state.geom.goals[state.teams[team].defends].side
			local dx, dy = me.x - rx, me.y - ry
			local mine = math.sqrt(dx * dx + dy * dy) - w
			local pick, pd, side = 0, 0, false
			for i = 1, #squad do
				local p = players[squad[i]]
				if p.id ~= me.id and not p.out then
					local ex, ey = p.x - rx, p.y - ry
					local d = math.sqrt(ex * ex + ey * ey)
					if d < mine then
						local gs = own * (p.x - rx) >= 0
						if pick == 0 or (gs and not side) or (gs == side and d < pd) then
							pick, pd, side = p.id, d, gs
						end
					end
				end
			end
			return pick, true
		end
		if f ~= 0 then
			rx, ry = P.mx[f], P.my[f]
		end
	end
	local dx, dy = me.x - rx, me.y - ry
	local mine = dx * dx + dy * dy
	local meet = P.meet
	local pick, pt = 0, perceive.NONE
	for i = 1, #squad do
		local p = players[squad[i]]
		if p.id ~= me.id then
			local ex, ey = p.x - rx, p.y - ry
			local t = meet[p.id]
			if ex * ex + ey * ey < mine and t < pt then
				pick, pt = p.id, t
			end
		end
	end
	return pick
end

-- THE MAN ON THE WAY TO GOAL (rule 6, defending, with fixture.switch_closer;
-- fixture.switch_route; the owner, 26 Nov 2026: "the current defender in
-- yellow is who it should have stuck with as he is defending the most
-- direct route to goal. So in reality is the most important defender in
-- this situation"): is the man he drives goal side of the ball (no further
-- from his own goal line than it is) and within switch_route metres of the
-- straight line from the ball to the middle of his own goal? Then the
-- automatic switch leaves him there, whoever else is nearer the ball.
-- (Triangle still moves him.) Key absent or 0: never.
function on_the_way(state, team, me, fc, bx, by)
	local w = fc.switch_route
	if type(w) ~= "number" or not (w > 0) then
		return false
	end
	local geom = state.geom
	local own = geom.goals[state.teams[team].defends].side
	if own * (me.x - bx) < 0 then
		return false -- beaten: behind the ball
	end
	local gx = own * geom.half_length
	local lx, ly = gx - bx, -by
	local len2 = lx * lx + ly * ly
	local px, py = me.x - bx, me.y - by
	local t = 0
	if len2 > 0 then
		t = (px * lx + py * ly) / len2
		if t < 0 then
			t = 0
		elseif t > 1 then
			t = 1
		end
	end
	local ex, ey = px - lx * t, py - ly * t
	return ex * ex + ey * ey <= w * w
end

-- THE BEST PLACED MAN (rule 6 with fixture.switch_best; plan 80; see the
-- header). The state of play as one number (ctl.sp): what it is (1 ours at
-- a man's feet, 2 our pass on its way to a man, 3 free, 4 theirs at a
-- man's feet, 5 their pass on its way to a man, 6 a keeper holds it) * 1000
-- + the man it is about (the owner, the man the pass is for; 0 = none).
local function play_state(state, team)
	local b = state.ball
	local fx = state.fixture
	if b.held_by ~= 0 or b.in_goal ~= 0 then
		return 6000
	end
	if b.owner ~= 0 then
		local o = state.players[b.owner]
		return ((o.team == team) and 1000 or 4000) + o.id
	end
	if fx.pass_by ~= 0 and fx.pass_to ~= 0 then
		return ((fx.pass_team == team) and 2000 or 5000) + fx.pass_to
	end
	return 3000
end

-- The id of controller ctl's man to be, 0 = he stays (see THE BEST PLACED
-- MAN in the header). raw is its frame this tick.
function best_placed(state, ctl, raw, me, team, P, fc)
	local fx = state.fixture
	local b = state.ball
	local players = state.players
	local sp = play_state(state, team)
	local changed = sp ~= (ctl.sp or 0)
	local kind = floor(sp / 1000)
	if kind == 6 then
		ctl.sp = sp
		return 0 -- a keeper holds it: nobody new until he lets it go
	end
	if kind == 2 then
		-- ON THE RECEIVER AT THE PASS (see the header)
		ctl.sp = sp
		local to = fx.pass_to
		local q = players[to]
		if key_on(fc.switch_at_pass) and to ~= me.id and q.team == team and q.role == "outfield" and not q.out then
			return to, control.PASS
		end
		return 0
	end
	-- the best placed of ours (ties to the lower squad index)
	local squad = fx.squads[team]
	local best, bt = 0, perceive.NONE
	for i = 1, #squad do
		local t = perceive.placed(state, team, players[squad[i]])
		if t < bt then
			best, bt = squad[i], t
		end
	end
	if best == 0 or best == me.id then
		ctl.sp = sp
		return 0
	end
	-- never off a man at the ball or at the man with it: he is challenging
	if perceive.at_ball(state, me) then
		ctl.sp = sp
		return 0
	end
	-- nor while he is in the middle of something (it waits: a change of the
	-- state of play still counts once he is free)
	if raw ~= nil and raw.kick == true then
		return 0 -- a button is down
	end
	if raw ~= nil and raw.through == true and key_on(fc.switch_tri) then
		return 0
	end
	if me.swing_ticks > 0 or me.watch_ticks > 0 then
		return 0 -- swinging at the ball, or standing watching his kick
	end
	if b.at_ticks > 0 and b.at_player == me.id then
		return 0 -- his stick is still bending his kick
	end
	if changed then
		-- a new state of play: the best placed man at once, unless his own
		-- is within switch_new_ticks of him (as good as the best)
		local mt = perceive.placed(state, team, me)
		if mt < perceive.NONE and mt - bt <= whole(fc.switch_new_ticks or 0, 0) then
			ctl.sp, ctl.cand, ctl.cand_n = sp, 0, 0
			return 0
		end
		-- ... ONCE IT IS SURE (fixture.switch_new_sure_ticks; the owner's
		-- replay note of 12 Dec 2026): the same man the best placed this
		-- many ticks running. Their man's shot came back off the post on
		-- the tick after he struck it; on the tick between, the sums had a
		-- centre-back 20 m off as the first man to it, and control left the
		-- defender who was a stride from the tackle. Until then the state of
		-- play is still new (ctl.sp is left as it was).
		if ctl.cand == best then
			ctl.cand_n = ctl.cand_n + 1
		else
			ctl.cand, ctl.cand_n = best, 1
		end
		if ctl.cand_n < whole(fc.switch_new_sure_ticks or 0, 0) then
			return 0
		end
		ctl.sp, ctl.cand, ctl.cand_n = sp, 0, 0
		return best, control.AUTO
	end
	ctl.sp = sp
	if ctl.how == control.HAND and ctl.since < whole(fc.switch_hand_ticks, 0) then
		return 0 -- (his own pick, with switch_tri 1)
	end
	local hold = whole(fc.switch_hold_ticks, 0)
	if P.poss ~= 0 and P.poss ~= team then
		-- DEFENDING, HE KEEPS HIS MAN LONGER (fixture.switch_min_defend_ticks;
		-- the owner's replay note of 12 Dec 2026: moved to one centre-back
		-- and 46 ticks later back to the other, "it keeps switching between
		-- my two defenders making it impossible to tackle the opposing
		-- player"; and 26 Nov 2026: "a player I'm trying to move in to
		-- position and jumps to some other player loses me precious time")
		local slow = whole(fc.switch_min_defend_ticks or 0, 0)
		if slow > hold then
			hold = slow
		end
	end
	if ctl.since < hold then
		return 0 -- THE HOLD AFTER A SWITCH
	end
	local mt, mx, my = perceive.placed(state, team, me)
	if mt >= perceive.NONE then
		return best, control.AUTO -- his man is not placed at all
	end
	local margin = whole(fc.switch_better_ticks, 0)
	if perceive.closing(me, mx, my) then
		margin = margin + whole(fc.switch_closing_ticks, 0) -- he is taking him to it
	end
	if mt - bt < margin then
		ctl.cand, ctl.cand_n = 0, 0
		return 0 -- not clearly better placed
	end
	-- and clearly better for switch_sure_ticks in a row (not a flicker of
	-- the sums as their man turns)
	if ctl.cand == best then
		ctl.cand_n = ctl.cand_n + 1
	else
		ctl.cand, ctl.cand_n = best, 1
	end
	if ctl.cand_n < whole(fc.switch_sure_ticks or 0, 0) then
		return 0
	end
	return best, control.AUTO
end

-- THE PASS BACK (plan 82 B; match/sim/back_pass.lua, control.lua): kept
-- apart from the outfield rules so that they merge round it. nil = it has
-- nothing to say (the rules below decide); else the id (0 = he stays) and
-- how.
--   * His side's keeper has a ball a team-mate kicked to him at his feet
--     (control.keeper_his): the keeper, at once (control.BALL).
--   * He drives his keeper: he stays on him while the keeper has it at his
--     feet, while his swing is open and while his stick may still bend the
--     kick he struck. Then the keeper is the computer's again: the man the
--     keeper's pass is on its way to (control.PASS: ON THE RECEIVER AT THE
--     PASS, the game runs that man to it until the person takes him over),
--     else the best placed outfield man of his side (perceive.placed; none:
--     perception's first man; none: the nearest to the ball).
local function keeper_switch(state, ctl, me, team, owner)
	local players = state.players
	if me.role == "keeper" then
		local b = state.ball
		if owner == me.id or me.swing_ticks > 0 or (b.at_ticks > 0 and b.at_player == me.id) then
			return 0
		end
		local fx = state.fixture
		local to = fx.pass_to
		local q = to ~= 0 and players[to] or nil
		if fx.pass_by == me.id and q ~= nil and q.team == team and q.role == "outfield" and not q.out then
			ctl.sp = play_state(state, team)
			return to, control.PASS
		end
		local squad = fx.squads[team]
		local best, bt = 0, perceive.NONE
		for i = 1, #squad do
			local t = perceive.placed(state, team, players[squad[i]])
			if t < bt then
				best, bt = squad[i], t
			end
		end
		if best == 0 then
			best = state.percept.first[team]
		end
		if best == 0 then
			local bd = huge
			for i = 1, #squad do
				local o = players[squad[i]]
				local dx, dy = o.x - b.x, o.y - b.y
				local d2 = dx * dx + dy * dy
				if not o.out and d2 < bd then
					best, bd = o.id, d2
				end
			end
		end
		ctl.sp = play_state(state, team)
		return best, control.AUTO
	end
	local op = owner ~= 0 and players[owner] or nil
	if op ~= nil and op.team == team and op.role == "keeper" and control.keeper_his(state, op) then
		return owner, control.BALL
	end
	return nil
end

--- The switching rule (control.switcher; SWITCHING in the header). ctl is
-- the controller, raw its frame this tick (nil = none), press true when its
-- Triangle went down this tick. Returns the id of the player it should
-- drive (0 = stay as he is), what made it (control.HAND, AUTO, BALL, SET)
-- and, for Triangle, how far down the list the press went.
function M.switch(state, ctl, raw, press)
	local fx = state.fixture
	if fx.phase == M.HALF_TIME or fx.phase == M.FULL_TIME or penalty.paused(state) or free_kick.paused(state) then
		return 0 -- (nor during a penalty's pause: A PENALTY)
	end
	local fc = state.cfg.fixture
	local players = state.players
	local b = state.ball
	local team = ctl.team
	local me = players[ctl.player]
	local P = state.percept
	-- 1. his side's throw-in, corner or kick-off: the taker takes it
	local r = fx.restart
	if r ~= nil and r.team == team then
		return r.taker, control.SET
	end
	-- 2. the kick-off pause: the kicking side was given the taker at the
	-- kick-off (and keeps him by rule 1 until it is kicked); the other
	-- side's first man, and after the pause, until the kick, he keeps the
	-- man he has (only Triangle moves him: rule 5)
	if fx.pause > 0 then
		if team ~= fx.kickoff_team then
			return P.first[team], control.SET
		end
		return 0
	end
	local held = r ~= nil and r.kind == restart.KICK_OFF -- (their kick-off: rule 1 took ours)
	-- 3. he has it at his feet: he keeps it (Triangle is his through ball)
	local owner = b.owner
	if owner ~= 0 and owner == me.id then
		return 0
	end
	-- THE PASS BACK (plan 82 B): his keeper with the ball at his feet (at
	-- once, as rule 4), or off him once he is done with it
	local kid, khow = keeper_switch(state, ctl, me, team, owner)
	if kid ~= nil then
		return kid, khow
	end
	-- 4. a team-mate has it: him, at once (MY MEN WAIT FOR ME, plan 82 A:
	-- whatever the man he leaves is doing, and with auto_switch 0 too; the
	-- team-mate plays no ball until he is his, kick.waits)
	local op = owner ~= 0 and players[owner] or nil
	if not held and op ~= nil and op.team == team and op.role == "outfield" then
		return owner, control.BALL
	end
	-- (he is in the air heading it, or still bending what he headed: plan 68;
	-- or on his way in a sliding tackle: plan 77)
	if head.busy(state, me) or slide.busy(state, me) then
		return 0
	end
	local auto = on(fc.auto_switch)
	-- 5. Triangle without the ball: the nearest other, then the next (only
	-- with fixture.switch_tri 1: since plan 80 it does nothing)
	if press and key_on(fc.switch_tri) then
		local n = #fx.squads[team] - 1
		-- never the man his side's ball is on its way to while the game
		-- brings him to it (THE MAN IT IS FOR): he is given him once he has it
		local skip = receive.receiver(state)
		if skip ~= 0 and players[skip].team == team and skip ~= me.id then
			n = n - 1
		else
			skip = 0
		end
		if n < 1 then
			return 0
		end
		local k = 1
		if ctl.how == control.HAND and ctl.chain > 0 and ctl.since <= whole(fc.switch_chain_ticks, 0) then
			k = ctl.chain + 1
		end
		if k > n then
			k = 1
		end
		if key_on(fc.switch_tri_best) then
			return best_kth(state, ctl, k, skip), control.HAND, k -- TRIANGLE'S BEST PLACED MAN
		end
		return nearest_kth(state, ctl, k, skip), control.HAND, k
	end
	-- 6. auto-switch to the first man, unless he is in the middle of something
	if not auto or held then
		return 0
	end
	if key_on(fc.switch_best) then
		return best_placed(state, ctl, raw, me, team, P, fc) -- THE BEST PLACED MAN (plan 80)
	end
	if fx.pass_by ~= 0 and fx.pass_team == team then
		-- ON THE RECEIVER AT THE PASS (fixture.switch_at_pass; see the
		-- header): the man it is for, from the tick after the strike (a
		-- Triangle press of his during it is his own choice: he keeps that
		-- man)
		local to = fx.pass_to
		local q = to ~= 0 and players[to] or nil
		if key_on(fc.switch_at_pass) and q ~= nil and to ~= me.id and q.team == team and q.role == "outfield" and not q.out
			and not (ctl.how == control.HAND and ctl.since <= fx.pass_ticks + 1) then
			return to, control.PASS
		end
		return 0 -- his side's pass is on its way: he stays on his man (rule 4 gives him the one who gets it)
	end
	local first = P.first[team]
	if first == 0 then
		return 0
	end
	local target, margin = first, true
	local nearer = key_on(fc.switch_closer)
	-- THEIR PASS ON ITS WAY (plan 79, with fixture.switch_hold_ticks): the
	-- place that counts is where their man gets it, from the strike
	local their_pass = key_on(fc.switch_hold_ticks) and fx.pass_by ~= 0 and fx.pass_team ~= team and P.first[3 - team] ~= 0
	if nearer then
		-- THE NEARER MAN (rule 6 with fixture.switch_closer; see the header)
		local wx, wy = b.x, b.y
		if their_pass then
			local o = P.first[3 - team]
			wx, wy = P.mx[o], P.my[o]
		end
		if P.poss ~= 0 and P.poss ~= team and on_the_way(state, team, me, fc, wx, wy) then
			return 0 -- THE MAN ON THE WAY TO GOAL: he keeps him, whoever is nearer
		end
		local by_distance
		target, by_distance = nearer_man(state, team, me, P, fc)
		if target == 0 then
			return 0
		end
		if by_distance then
			margin = false -- THEIR MAN GETS IT FIRST: nearer in metres, not sooner in ticks
		end
	elseif P.poss ~= 0 and P.poss ~= team then
		-- defending: the goal-side man (see rule 6 in the header)
		local own = state.geom.goals[state.teams[team].defends].side
		local gap = fc.switch_goal_side
		if not (gap >= 0) then
			gap = 0
		end
		local limit = P.first_t[team] + whole(fc.switch_goal_side_ticks, 0)
		local meet = P.meet
		local m = meet[me.id]
		if own * (me.x - b.x) >= 0 and m < perceive.NONE and m <= limit then
			return 0 -- not beaten (not behind the ball) and in time: he keeps him
		end
		local squad = fx.squads[team]
		local pick, pt = 0, perceive.NONE
		for i = 1, #squad do
			local p = players[squad[i]]
			local t = meet[p.id]
			if t < pt and t <= limit and own * (p.x - b.x) >= gap then
				pick, pt = p.id, t
			end
		end
		if pick ~= 0 then
			target, margin = pick, false
		end
	end
	if target == me.id then
		return 0
	end
	if raw ~= nil and (raw.kick == true or raw.through == true) then
		return 0 -- a button is down
	end
	if me.swing_ticks > 0 or me.watch_ticks > 0 then
		return 0 -- swinging at the ball, or standing watching his kick
	end
	if b.at_ticks > 0 and b.at_player == me.id then
		return 0 -- his stick is still bending his kick
	end
	if fx.pass_free == team then
		return target, control.AUTO -- his side's pass has just ended without reaching a man's feet: at once
	end
	local wait = whole(fc.switch_min_ticks, 0)
	local hold = key_on(fc.switch_hold_ticks) and whole(fc.switch_hold_ticks, 0) or 0
	if hold > 0 then
		-- THE HOLD AFTER A SWITCH (fixture.switch_hold_ticks; plan 79, the
		-- owner, 30 Nov 2026: "player changes seem to happen too slowly"):
		-- this long, attacking or defending, and none for the first switch
		-- after their pass is struck (to the man nearest where it is going),
		-- and that one switch only while it is on its way
		wait = hold
		if their_pass then
			if ctl.since <= fx.pass_ticks then
				return 0 -- (one switch a pass of theirs: he keeps the man it gave him)
			end
			wait = 0
		end
	elseif P.poss ~= 0 and P.poss ~= team then
		-- defending: longer on the man he is moving into place (the owner,
		-- 26 Nov 2026: "if we change too quickly, then a player I'm trying
		-- to move in to position and jumps to some other player loses me
		-- precious time")
		local slow = whole(fc.switch_min_defend_ticks or 0, 0)
		if slow > wait then
			wait = slow
		end
	end
	if ctl.how == control.HAND then
		local hand = whole(fc.switch_hand_ticks, 0)
		if hand > wait then
			wait = hand
		end
	end
	if ctl.since < wait then
		return 0
	end
	if margin and P.meet[me.id] - P.meet[target] < whole(fc.switch_margin_ticks, 0) then
		return 0 -- not clearly sooner there than the one he has
	end
	return target, control.AUTO
end

control.switcher = M.switch

local NUMBERS = { "version", "per_side", "pause", "goal_timer", "goal_wait", "struck", "behind", "kickoff_team", "first_kickoff", "running", "clock", "dead", "added", "announced", "whistle", "break_left", "shot", "goal_kick", "lock",
	"pass_by", "pass_team", "pass_to", "pass_ticks", "pass_free", "pass_aim", "pass_x", "pass_y", "pass_recv", "hide",
	"out_wait", "out_kind", "out_team", "out_x", "out_y", "out_gi" }
local PHASES = { first_half = true, half_time = true, second_half = true, full_time = true }
local STATS = { "shots", "on_target", "goals", "saves", "woodwork", "resets" }

-- Is v a whole number from lo to hi?
local function index_in(v, lo, hi)
	return finite(v) and v == math.floor(v) and v >= lo and v <= hi
end

--- True when this mode's tables in state `s` (a snapshot about to be
-- restored) are whole and of this layout version.
function M.check(s)
	local fx = s.fixture
	if type(fx) ~= "table" or fx.version ~= M.FORMAT or not PHASES[fx.phase] then
		return false
	end
	for i = 1, #NUMBERS do
		if not finite(fx[NUMBERS[i]]) then
			return false
		end
	end
	for i = 1, #STATS do
		if not finite(s.stats[STATS[i]]) then
			return false
		end
	end
	if type(fx.score) ~= "table" or not finite(fx.score[1]) or not finite(fx.score[2]) then
		return false
	end
	if type(fx.squads) ~= "table" or type(fx.homes) ~= "table" or type(fx.keepers) ~= "table" or type(fx.home_x) ~= "table" or type(fx.home_y) ~= "table" then
		return false
	end
	local n = fx.per_side
	local players = s.players
	if not index_in(n, 1, 64) or #players ~= 2 * n + 2 or #s.pads ~= 2 * n + 2 or not back_pass.check(s) then
		return false
	end
	if not index_in(fx.pass_by, 0, #players) or not index_in(fx.pass_to, 0, #players) or not index_in(fx.pass_team, 0, 2)
		or not index_in(fx.pass_free, 0, 2) or not index_in(fx.pass_ticks, 0, huge) or not index_in(fx.pass_aim, 0, 1)
		or not index_in(fx.pass_recv, 0, 1) then
		return false
	end
	if not index_in(fx.hide, 0, 2) or (fx.shot_by ~= nil and not index_in(fx.shot_by, 0, #players)) or (fx.pass_thru ~= nil and not index_in(fx.pass_thru, 0, 2)) then
		return false
	end
	if type(fx.beaten) ~= "table" or #fx.beaten ~= #players then
		return false
	end
	for id = 1, #players do
		if not index_in(fx.beaten[id], 0, huge) then
			return false
		end
	end
	if fx.moves ~= nil and (type(fx.moves) ~= "table" or not moves_ok(fx.moves[1], n) or not moves_ok(fx.moves[2], n)) then
		return false -- SEGMENTS: absent, or a side's moves as setup keeps them
	end
	for t = 1, 2 do
		local squad, homes = fx.squads[t], fx.homes[t]
		if type(squad) ~= "table" or #squad ~= n or copy_homes(homes, n) == nil then
			return false
		end
		for i = 1, n do
			local id = squad[i]
			local p = index_in(id, 1, #players) and players[id]
			if not p or p.id ~= id or p.team ~= t or p.role ~= "outfield" or p.slot ~= id then
				return false
			end
			if (p.out ~= nil and p.out ~= true) or ((p.out == true) ~= (fx.hide == t)) then
				return false -- out of the match exactly while his side is (HIDE OPPOSITION)
			end
			if not finite(fx.home_x[id]) or not finite(fx.home_y[id]) then
				return false
			end
			if type(fx.phased) == "table" and fx.phased[t] == true then
				for k = 1, 3 do
					if type(fx.phase_x) ~= "table" or type(fx.phase_y) ~= "table" or type(fx.phase_x[k]) ~= "table"
						or type(fx.phase_y[k]) ~= "table" or not finite(fx.phase_x[k][id]) or not finite(fx.phase_y[k][id]) then
						return false
					end
				end
			end
		end
		local k = index_in(fx.keepers[t], 1, #players) and players[fx.keepers[t]]
		if not k or k.role ~= "keeper" or k.team ~= t or k.slot ~= k.id then
			return false
		end
	end
	return restart.check(s) and perceive.check(s) and control.check(s)
end

return M
