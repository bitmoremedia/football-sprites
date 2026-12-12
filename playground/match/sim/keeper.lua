-- match/sim/keeper.lua
-- The goalkeeper: an AI player (role "keeper", no input slot). Everything he
-- does follows from geometry, timing, a thrown body's physics and his three
-- ratings (agility, speed, handling: match/sim/attrs.lua). Whether he gets
-- to a ball is never rolled: the ball is stopped only if his body is
-- physically in its way when it arrives. Only whether he HOLDS what he gets
-- to is a seeded chance, set by his handling (see SAVES).
--
-- RATINGS (plan 64). Each keeper has agility, speed and handling, 0..1
-- (attrs.get: his own override, else cfg.attrs.default; a rating n of 1..10
-- is (n - 1) / 9), read every time they are needed (never cached), each in
-- a straight line between a knob for a 1 and a knob for a 10 (his passing
-- is the same one an outfield player has: how far his kick strays, kick.lua):
--   agility   reaction (keeper.react_ticks_1 .. _10, whole ticks) and the
--             time on the grass after a full-length dive (getup_ticks_1 ..
--             _10; a shorter one less, down to getup_min_ticks)
--   speed     the most take-off speed of his body's middle (leap_speed_1 ..
--             _10) and his pace on his feet (feet_speed_1 .. _10)
--   handling  the ball speeds he always holds (hold_sure_1 .. _10) and never
--             holds (hold_never_1 .. _10)
--
-- BODY. One capsule of radius keeper.body_radius running from his feet
-- (p.x, p.y, height p.feet_z) to his hands (p.hand_x, p.hand_y, p.hand_z;
-- these are the centres of the two end spheres). Standing, it is vertical and
-- keeper.stand_height tall. In the air it is described on his own plane
-- (x = p.x, coordinates y and z) by its middle c, a unit axis u from feet to
-- hands and a half-length h: feet end c - u h, hands end c + u h. HE IS ONE
-- SOLID PIECE (the owner, 28 Nov 2026: "physical little football dolls ...
-- picking them up and throwing them across the room ... they wouldn't
-- stretch"): h never changes, standing, in the air or on the grass. His
-- whole body is thrown and turns as it flies. No end centre is ever below
-- the grass (z = body_radius): a diving body comes down flatter over an end
-- that reaches it.
--
-- HE PLAYS IT WITH HIS FEET (team match, plan 82 B; match/sim/back_pass.lua).
-- While a ball a team-mate KICKED to him is not his to handle
-- (back_pass.on: from the tick after it is struck until somebody else has
-- touched it, he has kicked it himself or it is dead) none of EACH TICK
-- below runs: he is an outfield man for that ball, moved by his pad
-- (world step 4) and playing it with kick.step and dribble.step (step 5),
-- and here his body only stands up where his feet are (no reading, no dive,
-- no catch, no parry, no walk to a slow ball), also on the tick it is
-- struck. His pad is filled by control.lua (match/sim/keeper_feet.lua for
-- the computer's). A ball a team-mate headed to him is his to handle as
-- ever. When it has left him, everything below runs again: he goes back to
-- his place by his own rules.
--
-- OUT OF HIS AREA (plan 82 C; the owner, 1 Dec 2026: "if the keeper is
-- outside of their area, they shouldn't try and do any dives or saves or
-- anything, they should just immediately run back to their normal position
-- as fast as they can if they no longer have the ball. And only when back in
-- the penalty area should they consider doing any dives or saves"). OUTSIDE
-- is his centre (p.x, p.y) not in his own penalty area (in_area: in front
-- of the area's front line and between its side lines, its lines counting
-- as in). Whenever he is outside and has no ball (not holding it, not
-- playing it with his feet above), however he came to be there: on his
-- feet, none of EACH TICK below runs (no read, no coming out, no chip, no
-- late attempt, no walk to a slow ball); he runs straight (not by the 8
-- ways: his own move_toward, a straight line) to his place for the ball as
-- it is now (guard_point without the claim; after a goal his set
-- position) at keeper.out_run_speed from the first tick, slowing only to
-- arrive at rest, facing the way he runs (one of the 8); and k_back is set,
-- so once inside BACK TO HIS PLACE AT A RUN (below) takes him on to it. A
-- dive or a slide already begun runs its course, and he gets up and runs.
-- His hands are not there: a ball that meets his body comes off it as off
-- an outfield man's (dribble.body_restitution, body_friction; a "touch"
-- deflect event), never caught or parried, with no draw. Once his centre
-- is inside his area he is the keeper below again. For a person's keeper
-- the run starts the tick the ball has left his feet (while the person's
-- stick may still bend his kick).
--
-- EACH TICK (keeper.step, after the outfield players have played the ball):
--   set   Standing. With no threat he takes up a POSITION on the line from
--         the ball to the centre of his goal, keeper.depth_far off his line
--         when the ball is far away, sliding out to keeper.depth_near as it
--         comes within keeper.near_dist (narrowing the angle), moving at his
--         feet speed with keeper.move_accel and facing the ball (snapped to
--         the 8 directions like every player). A slow loose ball close to
--         goal that he is nearest to is walked to and collected.
--         READING A SHOT: he runs the real ball model forward (ball.step on a
--         scratch copy, seeing keeper.spin_read_1 to _10 of the spin, by his agility) to where the ball
--         will cross his own depth and then the goal line. A ball that will
--         cross the line within keeper.alert_margin of the frame, or pass
--         him no further outside a post than keeper.wide_margin (and no
--         higher over the bar than keeper.frame_margin), is a THREAT
--         if it is travelling at keeper.shot_speed or more, or will be there
--         within keeper.imminent_ticks. k_read_tick, k_read_y and
--         k_read_ticks remember when he first read it, where he stood and
--         how long it then had to his plane; k_iy, k_iz are the latest
--         predicted crossing (ball centre).
--         REACTION: from the tick a threat is first seen he plants his feet
--         and does nothing for his reaction ticks. A new kick, a deflection
--         or a ball killed dead by a gather is a new ball to read and starts
--         the delay again; the touches of a player carrying the ball are not.
--         Then, while the ball is predicted inside keeper.frame_margin of the
--         frame, or to pass him inside keeper.wide_margin of a post: a ball
--         going wide through that zone is dived for like a shot on target
--         (crossing his plane at iy, iz in `ticks` ticks):
--           * straight at him (within the cover of his standing body): he
--             stands and takes it;
--           * in line with him but over his standing hands: a JUMP straight
--             up; one too high for his best jump sends him back-pedalling
--             toward his line under it (a lob beats him only if he was too
--             far out to get back);
--           * anything else: a DIVE, to his left or right only (along y). He
--             never dives forward, back or at an angle: his x never changes
--             in a dive or a jump.
--         NOT EVERY BALL IS A SHOT (plan 79, item 11; the owner, 30 Nov
--         2026: "some throughballs seem to make the keeper dive! ... if the
--         ball is not going to reach the goal do not dive!"). He sees how
--         each ball was struck (shot_kick: k_shot 1 a shot at goal, 0 a pass,
--         a through ball, a punt, a cross, a corner, a throw-in, a header or
--         volley that is a pass or a clearance, a throw, a deflection;
--         absent reads as a shot). The wide_margin zone is for shots only.
--         A ball that is not a shot is read as ever (his reaction runs), but
--         is dived at only while it is heading for the frame (frame_margin)
--         and none of the men attacking his goal could get to it, on the
--         path he reads, before it gets to him (met_first: each at his pace
--         from now, low enough to play, the striker himself left out); until
--         then he keeps his place for the ball as it is, on his feet, ready
--         for the man who meets it.
--         BEATEN, HE STILL GOES (plan 79, item 7; beaten): a ball he reads
--         as going in (between the posts, under the bar: k_beat) that is past
--         his plane before he went for it (he is off his line, or it was
--         struck from beside him) is read all the same (his reaction runs),
--         and one that goes in while he is still reacting is remembered; the
--         moment his reaction is over he makes his attempt, late: a short
--         dive, nearly a collapse, toward the ball's side (in line and over
--         his head, a jump). Never at a ball not going in; what he can reach
--         is not changed (the ball is past him, and in the net it is never
--         touched).
--         COMING OUT (come_out; the owner, 28 Nov 2026). Before any of the
--         above: while an opponent has the ball at his feet inside the
--         close-finish zone (kick.finish_range round the middle of his goal,
--         times keeper.rush_zone) he runs out, at keeper.rush_speed_1 to
--         _10 by his speed, from the first tick like an outfield player, to
--         get IN THE BALL'S WAY: level with where the man is taking it
--         (keeper.rush_beside 0; at 1 he stands his own length to one side
--         of it, as he did until the owner's note of 28 Nov 2026: a tap on
--         the run rolled past him every time). Going down he SLIDES OUT
--         (keeper.feet_slide): he keeps his pace out from his goal, falls
--         sideways and slides along the grass into the ball, lying across
--         its way (k_vx; the one time his x changes off his feet, asked
--         for by the owner). He stays on his feet until the ball
--         is about to come level with him; then, if a short dive
--         (keeper.smother_ticks, no wait) lands his head end on it, he goes
--         down: a DIVE AT FEET (k_feet 1). It is the same sideways dive as
--         for a shot, never forward. Nothing is rolled: the man keeps the
--         ball by not being where the keeper lands. A ball still at a
--         man's feet when the keeper meets it is always held.
--         HE TAKES THE MAN (plan 65; the owner, 28 Nov 2026: "whenever he
--         dives at feet he needs to take out the player. If he gets the
--         ball its fine, if he doesn't it would be a penalty"). From the
--         tick he goes down at feet until he has landed and his slide has
--         stopped (k_take 1), every opponent outfield player whose body his
--         body touches (seen from above, as match/sim/contact.lua sees
--         them: the man's circle of player.body_radius against the segment
--         from his feet to his hands, keeper.body_radius thick) is FLOORED
--         for keeper.floor_ticks (player.lua: p.floored). Nothing is rolled
--         and nothing about the dive changes. THE MAN WITH THE BALL CANNOT
--         TURN AWAY (the owner, 28 Nov 2026: "it shouuldn't be possible to
--         tiurn away, if the keeper commits he needs to take down then
--         man"): at the commit the keeper marks him (k_man) and locks his
--         run (his p.run_lock = the keeper's id, player.lua THE KEEPER HAS
--         HIM): he runs on exactly as he was, into the keeper. He may still
--         strike the ball, and is not stopped to watch it. If the keeper's
--         body has still not touched him when the dive is judged, he is
--         floored then anyway, wherever he is (the "floored" event has
--         backstop = true). He GOT THE BALL if he touched it (claimed, held
--         or parried) at any time in that dive. It is judged once, when his
--         slide has stopped (k_take 2), not at the touch of the man (his
--         head end can reach the ball a tick or two after his body reaches
--         the man):
--           * got it: play on;
--           * not, and the first man he floored was inside his own penalty
--             area: a foul, penalty.award(state, k_goal, his id, that man's
--             id) (match/sim/penalty.lua, plan 66), once for the dive;
--           * not, outside the area: the man is floored and play goes on
--             (there are no free kicks yet);
--           * the ball went into his goal before then: the goal stands, no
--             penalty.
--         THE JUDGING WAITS FOR HIS KICK (plan 67). If at that judging the
--         ball is still the floored man's own kick on its way (nobody else
--         has touched it, it is moving, it has not come back off anything,
--         is not in a goal or in hands and is not over a goal line or a
--         touchline: his finish, or his chip, still going), the award waits
--         (k_owe, which outlives the dive): it goes in, and the goal stands
--         and there is no penalty; the keeper touches it (he got the ball:
--         no penalty); anything else (touched by anybody else, stopped, out,
--         back off the frame or a wall) and it is judged then, as above
--         (M.after_ball, world step 7, after the ball has moved, so a ball
--         going out wide is judged on the tick it goes out). Without this a
--         penalty was given and the ball frozen while a chip was dropping
--         into the goal.
--         Only the dive at feet does this; his dive for a shot floors
--         nobody.
--         THE TAKE-OFF IS WORKED OUT (leap_plan, one pure sum shared with
--         M.can_reach): from his standing middle c0 to the point T the ball
--         will be at (no lower than the grass allows). T is met by his
--         hands' end when it is far and nearer his middle when it is near
--         (his middle travels at least lean_share of the way). For T above
--         his middle he arrives along the line from c0 to T; for T below it
--         he arrives lying level at T's height. The flight of n ticks that
--         moves his middle there under keeper.gravity
--         needs one take-off velocity (exact for the discrete steps he
--         flies); the softest is near t* = sqrt(2 d / g). He flies for
--         keeper.dive_ticks from the grass to the ball, the same on every
--         dive (never longer than the softest leap; a ball too far for that
--         many ticks at his leap speed gets the quickest flight he has), so
--         he is still travelling as he meets it and flies on after. With
--         more time than that (after keeper.spring_ticks of wait and
--         commit_margin_ticks to spare) he WAITS, standing, and goes late.
--         With less he goes now; a leap that needs more
--         than his leap speed goes at his leap speed along the same line and
--         comes up short. A ball beyond any leap from where he stands, with
--         time in hand, is stepped toward on his feet only until it comes
--         inside his leap or the last moment to go arrives. With no time
--         even to crouch and leave the grass (not one flight tick left) he
--         stays on his feet: it is his standing body or nothing. A ball in
--         line over his best jump's hands is still jumped for, at the top of
--         his best jump, while his body can get to it there.
--   dive  k_phase 1, SPRING: keeper.spring_ticks standing with his feet
--         planted (his shape does not change). At the end of it he reads
--         the ball again and decides again (pushoff): he goes, to either
--         side or straight up, on the ball as it is now; or stays gathered
--         while there is time in hand; or stands, set, if it is coming at
--         him after all. k_phase 2, FLIGHT: his
--         middle is a projectile (y at the take-off speed, z under
--         keeper.gravity) and his whole body goes with it; over the planned
--         flight, however short, his axis turns smoothly from upright to the
--         arrival axis about his middle, so his feet leave where they stood.
--         Then he flies on, turning toward level, until his lowest end
--         reaches the grass (his body comes down flatter over it). Once
--         he has left the grass the dive is never steered or re-planned: late
--         curl can beat a keeper who has already gone.
--   down  k_phase 3, a dive: he lands on his side, his body settles level on
--         the grass, his sideways speed dies at keeper.slide_decel, and after
--         his get-up ticks (grown with how far his middle travelled, up to
--         his own height) he is standing where his feet lie: over the last
--         keeper.rise_ticks of them he turns upright about his feet.
--         k_phase 4, a
--         jump: he lands on his feet and is set again after
--         keeper.getup_min_ticks. Rebounds are a real chance.
--   hold  After a catch he holds the ball for keeper.hold_ticks, then throws
--         it out along the direction (one of the 8) nearest to his throw
--         target (k_throw_x, k_throw_y: set by the match mode; the sandbox
--         points it at the ball spawn point).
--         He never throws it INTO an opponent. A throw is at body height for
--         its first metres, so an outfield opponent who can get his body in
--         its way would knock it straight back past him before he has had
--         time to react. A direction is CLEAR when no opposing outfield
--         player, running flat out from the moment of release, could get
--         his body to the ball anywhere in the first
--         keeper.throw_clear_range metres of the throw, with
--         keeper.throw_clear_margin of daylight to spare at the end of that
--         range and in proportion nearer (pure geometry from positions and
--         top speeds: see lane_clearance). He throws along the clear
--         direction nearest to the one he wants (the clearer of two equally
--         near; never one that heads back toward his own goal line). An
--         opponent standing right in front of him therefore sees the ball
--         go out to the side. Only while no direction is clear (an
--         opponent standing inside him, where the ball would leave his
--         hands) does he keep hold of it (k_ticks stays 0), and he throws on
--         the first tick one opens. keeper.throw_clear_range = 0 switches
--         the check off.
--         TEAM MATCH (config fixture.keeper_throw_to_man 1, which the
--         kick-about does not have): first he looks for a team-mate the
--         throw will reach before any opponent (match/sim/keeper_throw.lua)
--         and throws to him, at the true angle and the pace and rise that
--         get it to his feet;
--         only with nobody free does he throw as above.
--         THE GOAL KICK IS OFF THE GROUND (team match, plan 62; the
--         owner, 28 Nov 2026: "we need to hsndke gosl libks as well as
--         ball from keepers hands"). With fixture.goal_kick_ground 1,
--         while he has his goal kick (state.fixture.goal_kick is him) the
--         ball is on the grass at his feet, on the spot the match put it
--         (match/sim/fixture.lua give_to_keeper), not in his hands: he
--         steps round it as he turns, and everything he does with it
--         starts from the grass. The computer's keeper, turned toward
--         his free team-mate (one of the 8), plays the tap pass to the
--         man that way (seek.from_spot: the sought pass's own look and
--         pace), and with nobody that way in range kicks it long
--         (kick.punt_from_hands); a person's keeper, below, the same
--         three presses, the tap being that pass. It is still
--         held (ball.held_by), so nobody can play it before he does. 0
--         or the key absent: in his hands, as before.
--         THE KEEPER'S BALL IS YOURS (team match, plan 60; the owner, 27
--         Nov 2026: "it needs to be contrilled by the player (we dontrol
--         what directuon they look) and a tap tgeows it to the player in
--         that directuon. a long oress kicks it ip field in the genesl
--         directikn (with curl like a nornsl kick) so not directed to a
--         player"). While a person's controller has him (ctl.kp 1, set by
--         match/sim/control.lua with fixture.keeper_yours 1) none of the
--         above runs: he stands, starts facing straight up the pitch, and
--         the person's stick turns him (ctl.kp_dir). A tap (ctl.kp_cmd 1)
--         throws it to the team-mate that way (keeper_throw.to; a pass on
--         its way to him, as above), or with nobody that way along his
--         facing at keeper.throw_speed. To a man within
--         keeper.throw_sharp_range it is THE SHARP THROW (plan 79,
--         keeper_throw.lua): bowled out along the grass to his feet at a tap
--         pass's pace; the computer's keeper throws it too, to such a man,
--         when it is good for him. A hold (ctl.kp_cmd 2) kicks it out
--         of his hands, the punt, exactly along his facing
--         (kick.punt_from_hands), and the person's stick then bends it.
--         That "throw" event has punt = true. Triangle (ctl.kp_cmd 3,
--         plan 61) kicks the high through ball out of his hands for the
--         runner that way (through.from_hands; nobody: straight along his
--         facing): the event has punt, through and lofted = true and to
--         (0 = nobody), and it is a pass on its way to its man. There is
--         no time limit: he waits for the person's press.
--
-- SAVES. Every tick the ball's path over the tick is swept against the
-- capsule as it moves (samples no further apart than keeper.sweep_step and
-- never more than half the contact radius, so a hard shot cannot tunnel
-- through). His body is ALWAYS solid: there is no tick on which a ball moving
-- into him passes through. On contact:
--   * The velocity of the point of his body the ball met counts at most
--     keeper.swing_speed on top of his middle's own (capped_swing): a hand
--     whipping round in a dive palms the ball no harder, and meets it no
--     harder for the odds below, than a hand can move.
--   * CATCH OR PARRY, a seeded chance (the owner, 28 Nov 2026). rel is the
--     ball's speed against the point of his body it met; stretch is how far
--     his hands are sideways from where he took off, over
--     keeper.hold_stretch_full (0 standing or in a jump, at most 1). His
--     handling gives the speed he always holds (hold_sure) and the speed he
--     never holds (hold_never), both cut toward keeper.hold_stretch_cut of
--     themselves at full stretch. The odds of holding fall in a straight
--     line from 1 at sure to 0 at never; between the two ONE number is drawn
--     from state.rng, and none at all when the odds are 0 or 1 (all four
--     speeds 6 m/s higher, and stretch costing less, since the owner, 12 Dec
--     2026: "they should be catching more often": in the computer's matches
--     keepers held 26 in a hundred of the shots they got to, now 64). One rule for
--     the kick-about and the team match. When held, ball.held_by
--     becomes his id: from then until the throw the ball's position is
--     written from the keeper each tick and its velocity is zero. This is the
--     ONLY case in the game where the ball follows a player.
--     A ball still at an opponent's feet when he meets it (not yet struck)
--     is always held, with no draw: he claims it.
--   * otherwise PARRY: the ball bounces off the capsule (keeper.
--     parry_restitution along the contact normal, parry_friction across it),
--     picks up the velocity of the hands, and its direction is nudged by a
--     small seeded scatter (keeper.parry_scatter). Where it goes follows from
--     where it struck him: off his chest it comes back out, off his
--     fingertips it may still creep in. Then, a shot (keeper.parry_wide_from
--     and harder) is PUSHED WIDE (the owner, 12 Dec 2026: "real keepers either
--     catch or try and push the ball wide and out of danger"): turned his
--     handling's share (parry_wide_1 to _10) of the way toward
--     parry_wide_angle off straight out, to the side of his goal it is on,
--     at parry_wide_speed at least; met near a post, ROUND THE POST
--     (parry_round_angle) for a corner. Of 300 shots at the CONTROL HIM
--     keeper, the share of those he pushed away that came to rest in front
--     of his goal fell from 75 in a hundred to 24.
--   * touch_cooldown (keeper.contact_cooldown_ticks after a parry,
--     throw_cooldown_ticks after a throw) covers only the ball he has just
--     parried or thrown himself (ball.last_touch is him and ball.rebound is
--     0): he does not catch THAT ball again while it runs. If it still meets
--     him (it drops back onto him) it is parried again, or, when the contact
--     is softer than ball.contact_event_speed, simply stopped against him
--     with no event and no scatter, so a ball lying on a keeper who is down
--     rests there instead of chattering. The moment anyone else has touched
--     it, or it has come back off the frame or a wall, it is a new ball: a
--     throw blocked straight back at him by an attacker is caught or parried
--     like any shot.
--   * Any contact takes the ball off an outfield player who owned it
--     (dribble.lua): the keeper never has to win it twice.
--   * The goal frame comes first. A contact is refused when the netting, a
--     post or the bar lies between him and the ball, when the ball would
--     have to pass through the netting to reach the point of contact, or when
--     it meets a post or the bar on the way there: ball.lua then deals with
--     the net or the woodwork
--     and he gets the ball afterwards if it still comes to him. He can
--     never knock a ball into his goal through the side net, roof or back:
--     the ball's centre is never moved across a panel here, and a ball he
--     leaves pressed against the outside of the netting or a post (and
--     parried on toward the goal) is put right by ball.step before it moves,
--     so it comes back off the net instead of going through it.
--
-- Per-keeper fields (all plain data, added by keeper.init):
--   k_goal        index of the goal he defends (state.geom.goals)
--   k_state       "set" | "dive" | "down" | "hold"
--   k_phase       0 standing; 1 spring, 2 flight (k_state "dive"); 3 lying
--                 after a dive, 4 landed on his feet after a jump ("down")
--   k_n           ticks into the present phase
--   k_ticks       ticks left on the grass ("down") or of the hold ("hold";
--                 0 while he holds on because no throw is clear)
--   k_tot         ticks he had on his feet after a jump (phase 4)
--   k_threat      1 while he has read the ball as a shot, else 0
--   k_ready_tick  tick from which he may act on the current threat
--   k_read_tick, k_read_y, k_read_ticks   when he first read the present
--                 threat, his y then, and the ticks it then had to his plane
--   k_iy, k_iz    the latest predicted crossing of his plane (ball centre)
--   k_tx, k_ty, k_tz   where the hands' end was sent (fixed at the commit)
--   k_ox, k_oy    take-off point (his feet at the commit)
--   k_jump, k_side     1 for a jump; -1 / +1 the way he dives (0 a jump)
--   k_feet        1 for a dive at feet (come_out): short, with no wait
--   k_vx          his speed along the pitch in a dive at feet that SLIDES
--                 OUT (come_out, keeper.feet_slide): out from his goal,
--                 kept while he falls and dying on the grass. Absent reads
--                 as 0: every other dive, and he then never moves along x
--   k_shot        1 when the ball he is reading was struck as a shot, 0 when
--                 it was not (NOT EVERY BALL IS A SHOT, plan 79); absent
--                 reads as a shot. Set by every kick, throw or deflection not
--                 his own; M.place clears it
--   k_beat, k_beat_y, k_beat_z   1 while the ball he reads is going in and
--                 he has not gone for it, and where it crosses his goal line
--                 (BEATEN, HE STILL GOES, plan 79); absent otherwise. Cleared
--                 by any dive, a catch or a parry, a new ball and M.place
--   k_owe         a judged dive at feet's foul waiting on the floored man's
--                 own kick (THE JUDGING WAITS FOR HIS KICK, plan 67): that
--                 man's id. Absent reads as none; M.place clears it
--   k_in, k_in_n, k_in_mode, k_in_x/y/z   INTO HIS HANDS: ticks left of
--                 bringing a ball he holds to his hands (mode 2) or his
--                 chest (mode 1), of k_in_n, from k_in_x/y/z off them.
--                 Cleared by a catch and by M.place
--   k_take, k_got, k_foul, k_man   a dive at feet taking the man (plan 65): k_take
--                 1 while it can floor a man, 2 once judged; k_got 1 once
--                 he has touched the ball in it; k_foul the id of the first
--                 man he floored inside his penalty area (0 none); k_man
--                 the id of the man he went down at (marked: his run is
--                 locked, and he always goes down). Only there during a
--                 dive at feet: absent reads as 0
--   k_spring, k_N, k_g  spring ticks, planned flight ticks, gravity (as at
--                 the commit)
--   k_cy, k_cz, k_vy, k_vz   his middle and its velocity
--   k_uy, k_uz, k_h    his axis and his half-length (fixed)
--   k_ua_y, k_ua_z     the arrival axis
--   k_travel      m his middle travelled (sets the time on the grass)
--   k_throw_x, k_throw_y   where he aims his throw (set by the match mode)
--   k_fp, k_fd, k_ft   the computer's kick with his feet (plan 82 B,
--                 match/sim/keeper_feet.lua); only while he plays the ball
--                 with his feet, absent otherwise
--   hand_x, hand_y, hand_z   hands (centre of the leading end of the capsule)
--   feet_z        m, height of the feet above the grass (non-zero mid-dive)
--   x, y, vx, vy, speed      feet position and actual velocity. Unlike an
--                 outfield player a keeper sidesteps: his velocity is NOT tied
--                 to his facing. dir, fx, fy is the facing (toward the ball).
--   touch_cooldown   ticks before he can catch again the ball he has just
--                    parried or thrown
--
-- Events (all carry type and tick):
--   "dive"   { player, x, y, tx, ty, tz, side, jump, feet }  he committed: the
--                                               (late = true: BEATEN, HE STILL
--                                               GOES, plan 79)
--                                               hands' target; side -1 / +1
--                                               (0 a jump), jump = true for
--                                               a jump straight up; feet =
--                                               true for a dive at feet;
--                                               chip = true for his dive or
--                                               jump at a chip (plan 67)
--   "save"   { player, x, y, z, speed, out }    parry; speed in, speed out (m/s)
--   "catch"  { player, x, y, z, speed }
--   "throw"  { player, x, y, z, dir, speed }    release after a hold; dir is
--                                               the way it went (see hold);
--                                               a throw to a man adds to (his id)
--   "floored" { player, by, x, y, dir, area }   his dive at feet took a man
--                                               down (plan 65): player the
--                                               man, by the keeper, dir the
--                                               way he lies (one of the 8),
--                                               area = true inside the
--                                               keeper's penalty area;
--                                               backstop = true when the
--                                               marked man was floored at
--                                               the judging, untouched
-- Uses the PRNG for the parry scatter (one rng.tri per parry) and for the
-- catch-or-parry chance (one rng.float, only when the odds are strictly
-- between 0 and 1).
--
-- THE CHIP (plan 67; match/sim/chip.lua, kick.lua THE CHIP). On the tick a
-- person's second tap strikes the chip from his feet, the roll (kick.lua)
-- has decided whether the keeper of that goal is fooled, and kick.lua has
-- marked the ball (ball.chip_s, chip_k) when he was on his feet then
-- (chip.on_feet):
--   * FOOLED: he goes down at once, at his own step that tick, SIDEWAYS
--     (never forward) as he goes down at feet (feet_plan, feet_ticks:
--     keeper.smother_ticks from standing to lying), his head toward the
--     ball's line where it passes his plane (the ball's side of him; level,
--     the side of the middle of his goal), no further than his dive at feet
--     reaches. He marks nobody: no man floored, no run locked, no penalty.
--     The "dive" event has feet = true and chip = true. Then he is himself,
--     save that while the chip climbs (its flight plan, ball.fly_n > 0) his
--     body is not there for it (contact): he has gone down under it, and a
--     chip struck right at him, a metre off or less, would otherwise meet
--     him before he is down (round 2: "fooled" is the owner's "dive under it
--     (and the player scores)").
--   * READ: he stays on his feet and stands tall, and until the ball is no
--     longer that kick he does nothing else (no dive, no coming out, no
--     reading it as a shot). Each tick he RUNS, at his coming-out pace
--     (keeper.rush_speed_1 .. _10), toward the point of the ball's path (the
--     real ball model, its flight plan too, flown on a copy) where he can
--     meet it: of the points he can be at before the ball (never nearer his
--     goal line than keeper.depth_min) the one where the ball is lowest over
--     his standing reach (none over: within it), and of those the nearest;
--     none he can reach in time: the one he gets least late to. So against
--     a high chip he goes to where it comes down to him (or where it leaves
--     the foot, if he is that close), not to where it flies over him. Only
--     when even that point is over his standing hands, and he is there, is
--     it jumped for straight up (decide's jump, timed; "dive" event jump =
--     true, chip = true); never a dive. When it reaches him he HOLDS it: a
--     catch whatever its speed, no draw (contact).
--   Off his feet at the chip's tick there is nothing for him here: fooled,
--   the chip has come off and he goes on as he was; read, it never came off
--   (the plain finish was struck).
--
-- THE PENALTY (plan 66): while a penalty at his goal is set up he is held
-- where he was put; on the tick it is struck he guesses and goes at once
-- (penalty_turn below, match/sim/penalty.lua: the guess and its two draws
-- are penalty.lua's). His "dive" event then has penalty = true and guess.

local trig = require("match.sim.trig")
local vec = require("match.sim.vec")
local pitch = require("match.sim.pitch")
local rng = require("match.sim.rng")
local events = require("match.sim.events")
local ball = require("match.sim.ball")
local kick = require("match.sim.kick")
local dribble = require("match.sim.dribble")
local player = require("match.sim.player")
local keeper_throw = require("match.sim.keeper_throw")
local through = require("match.sim.through")
local seek = require("match.sim.seek")
local attrs = require("match.sim.attrs")
local penalty = require("match.sim.penalty")
local free_kick = require("match.sim.free_kick")
local chip = require("match.sim.chip")
local back_pass = require("match.sim.back_pass")

local M = {}

local sqrt = math.sqrt
local floor = math.floor
local ceil = math.ceil
local huge = math.huge
local abs = math.abs

local MAX_SAMPLES = 64 -- hard cap on sweep samples per tick
local BROAD_PAD = 1 -- m of slack on the "too far away to matter" early-out
local SLIDE_MEET = 6 -- ticks of his slide along the grass, after he is down, within which a ball must come level for him to go down sliding out
local BACK_SLOP = 0.05 -- m further out than keeper.depth_min before he counts as off his line (THE HIGHEST HE GOES FOR)
local BACK_NEAR = 0.5 -- m from his place inside which his run back after a dive is over (keeper.back_run)
local RUSH_TICKS = 90 -- how far ahead (ticks) he looks along a carried ball's way when coming out to cut it off

local function finite(v)
	return v == v and v ~= huge and v ~= -huge
end

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

-- A config number that must not be negative (junk -> 0).
local function pos(v)
	if not (v > 0) or v == huge then
		return 0
	end
	return v
end

local whole = vec.whole

local function body_radius(kc)
	local r = kc.body_radius
	if not (r > 0.05) or r == huge then
		return 0.05
	end
	return r
end

-- Height of the hands (top end sphere centre) of a standing keeper.
local function rest_hand_z(kc)
	local r = body_radius(kc)
	local z = kc.stand_height - r
	if not (z > r) or z == huge then
		return r
	end
	return z
end

-- Upright on his feet: the capsule is vertical above (p.x, p.y).
local function stand(p, kc)
	p.hand_x, p.hand_y, p.hand_z = p.x, p.y, rest_hand_z(kc)
	p.feet_z = 0
end

--- True when the keeper AI is switched on (cfg.keeper.active).
function M.active(cfg)
	return cfg.keeper.active > 0
end

----------------------------------------------------------------------------
-- Ratings (see RATINGS in the header). `a` is a keeper's attrs table (his
-- overrides; nil = the config defaults). Read every time, never cached.
----------------------------------------------------------------------------

local function react_of(cfg, a)
	local kc = cfg.keeper
	return whole(attrs.rated(cfg, a, "agility", kc.react_ticks_1, kc.react_ticks_10) + 0.5, 0)
end

-- Most take-off speed of his body's middle, m/s.
local function leap_of(cfg, a)
	local kc = cfg.keeper
	return pos(attrs.rated(cfg, a, "speed", kc.leap_speed_1, kc.leap_speed_10))
end

-- Pace on his feet, m/s.
local function feet_of(cfg, a)
	local kc = cfg.keeper
	return pos(attrs.rated(cfg, a, "speed", kc.feet_speed_1, kc.feet_speed_10))
end

-- Ticks on the grass after a full-length dive.
local function getup_of(cfg, a)
	local kc = cfg.keeper
	return whole(attrs.rated(cfg, a, "agility", kc.getup_ticks_1, kc.getup_ticks_10) + 0.5, 0)
end

-- The ball speeds (m/s, against his body) he always holds and never holds,
-- at stretch s (0..1, see SAVES).
local function hold_speeds(cfg, a, s)
	local kc = cfg.keeper
	local cut = 1 - (1 - clamp(kc.hold_stretch_cut, 0, 1)) * s
	local sure = pos(attrs.rated(cfg, a, "handling", kc.hold_sure_1, kc.hold_sure_10)) * cut
	local never = pos(attrs.rated(cfg, a, "handling", kc.hold_never_1, kc.hold_never_10)) * cut
	return sure, never
end

--- Reaction delay of keeper p in ticks (his agility).
function M.reaction_ticks(cfg, p)
	return react_of(cfg, p and p.attrs)
end

--- His pace on his feet in m/s (his speed rating).
function M.feet_speed(cfg, p)
	return feet_of(cfg, p and p.attrs)
end

--- The ball speeds (m/s, against his body) keeper p always holds and never
-- holds, at stretch s (0 standing .. 1 full stretch): see SAVES.
function M.hold_speeds(cfg, p, s)
	return hold_speeds(cfg, p and p.attrs, clamp(s or 0, 0, 1))
end

--- The most take-off speed of his body's middle in m/s (his speed rating).
function M.leap_speed(cfg, p)
	return leap_of(cfg, p and p.attrs)
end

-- Forget any dive: every dive field back to rest.
local function clear_dive(p)
	p.k_phase, p.k_n, p.k_tot = 0, 0, 0
	p.k_tx, p.k_ty, p.k_tz = 0, 0, 0
	p.k_jump, p.k_side = 0, 0
	p.k_feet = 0
	p.k_vx = nil
	p.k_take, p.k_got, p.k_foul, p.k_man = nil, nil, nil, nil -- (plan 65: only there during a dive at feet)
	p.k_spring, p.k_N, p.k_g = 0, 0, 0
	p.k_cy, p.k_cz, p.k_vy, p.k_vz = 0, 0, 0, 0
	p.k_uy, p.k_uz, p.k_h = 0, 1, 0
	p.k_ua_y, p.k_ua_z = 0, 1
	p.k_travel = 0
end

-- Forget the threat he was reading.
local function clear_read(p)
	p.k_threat = 0
	p.k_ready_tick = 0
	p.k_read_tick, p.k_read_y, p.k_read_ticks = 0, 0, 0
	p.k_iy, p.k_iz = 0, 0
end

--- Add the keeper fields to player p, standing where he is and defending
-- goal `goal_index` (default: the goal his team defends, state.teams).
function M.init(state, p, goal_index)
	if goal_index == nil then
		local side = state.teams and state.teams[p.team]
		goal_index = side and side.defends or 2
	end
	p.k_goal = goal_index
	p.k_state = "set"
	p.k_ticks = 0
	p.k_back = nil
	clear_read(p)
	clear_dive(p)
	p.k_ox, p.k_oy = p.x, p.y
	p.k_throw_x, p.k_throw_y = 0, 0 -- the centre spot, until the mode says otherwise
	p.hand_x, p.hand_y, p.hand_z = 0, 0, 0
	p.feet_z = 0
	stand(p, state.cfg.keeper)
	return p
end

--- Stand keeper p at (x, y), set and still, forgetting any dive, threat or
-- hold. If he was holding the ball it is NOT released here: the caller places
-- the ball (ball.place clears held_by).
function M.place(state, p, x, y)
	p.x, p.y = x, y
	p.vx, p.vy, p.speed = 0, 0, 0
	p.move_dir = 0
	p.touch_cooldown = 0
	p.k_state = "set"
	p.k_ticks = 0
	p.k_owe = nil -- (plan 67: nothing is owed after a reset)
	p.k_shot = nil -- (plan 79: the next ball is read afresh)
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
	p.k_back = nil
	p.k_in, p.k_in_mode = nil, nil -- (INTO HIS HANDS: a ball put by him is brought in afresh)
	clear_read(p)
	clear_dive(p)
	stand(p, state.cfg.keeper)
end

----------------------------------------------------------------------------
-- Movement on his feet
----------------------------------------------------------------------------

-- Slow to a stop where he is.
local function brake(state, p, kc)
	local dt = state.dt
	local sp = sqrt(p.vx * p.vx + p.vy * p.vy)
	local dv = pos(kc.move_accel) * dt
	if sp <= dv or not finite(sp) then
		p.vx, p.vy, p.speed = 0, 0, 0
	else
		local k = (sp - dv) / sp
		p.vx, p.vy = p.vx * k, p.vy * k
		p.speed = sp - dv
		p.x = p.x + p.vx * dt
		p.y = p.y + p.vy * dt
	end
	stand(p, kc)
end

-- Shuffle toward (tx, ty): accelerate to his feet speed, brake to arrive at
-- rest.
local function move_toward(state, p, kc, tx, ty, run)
	local dt = state.dt
	local accel = pos(kc.move_accel)
	local top = feet_of(state.cfg, p.attrs)
	if run ~= nil then
		top = run -- (running back to his place after a dive: think)
	end
	local dx, dy = tx - p.x, ty - p.y
	local dist = sqrt(dx * dx + dy * dy)
	local dv = accel * dt
	local sp = sqrt(p.vx * p.vx + p.vy * p.vy)
	if dist <= dv * dt and sp <= dv then
		-- close enough to step onto the spot and stand still
		p.x, p.y = tx, ty
		p.vx, p.vy, p.speed = 0, 0, 0
		stand(p, kc)
		return
	end
	-- the speed he wants: flat out, but no faster than he can still stop from
	local want = sqrt(2 * accel * dist)
	if want > top then
		want = top
	end
	local wx, wy = 0, 0
	if dist > 0 then
		wx, wy = dx / dist * want, dy / dist * want
	end
	local ax, ay = wx - p.vx, wy - p.vy
	local al = sqrt(ax * ax + ay * ay)
	if run == nil and al > dv and al > 0 then
		-- (a run is at his pace from the first tick, as his coming out is;
		-- it still slows to arrive at rest: want, above)
		ax, ay = ax * dv / al, ay * dv / al
	end
	p.vx, p.vy = p.vx + ax, p.vy + ay
	p.speed = sqrt(p.vx * p.vx + p.vy * p.vy)
	p.x = p.x + p.vx * dt
	p.y = p.y + p.vy * dt
	stand(p, kc)
end

-- Where he wants to stand for the ball as it is now. Returns x, y.
-- no_claim: never the slow loose ball he would go and get (OUT OF HIS
-- AREA: his place alone).
local function guard_point(state, p, kc, g, no_claim)
	local b = state.ball
	local geom = state.geom
	local side = g.side
	local gx = g.line_x
	local depth_min = pos(kc.depth_min)
	local dx, dy = b.x - gx, b.y
	local dist = sqrt(dx * dx + dy * dy)
	local out = -side * dx -- how far the ball is in front of the goal line

	-- A slow loose ball close to goal that he is clearly nearer to than any
	-- opponent: go and get it.
	if not no_claim and out > 0 and dist < kc.claim_dist and b.z <= kc.claim_height then
		local sp2 = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz
		if sp2 <= kc.claim_speed * kc.claim_speed then
			local kx, ky = b.x - p.x, b.y - p.y
			local mine = sqrt(kx * kx + ky * ky) + kc.claim_margin
			local nearest = true
			local players = state.players
			for i = 1, #players do
				local o = players[i]
				if o.role == "outfield" and o.team ~= p.team and not o.out then -- (out: a team match's man out of the match, match/sim/hide.lua)
					local ox, oy = b.x - o.x, b.y - o.y
					if ox * ox + oy * oy <= mine * mine then
						nearest = false
						break
					end
				end
			end
			if nearest then
				return b.x, b.y
			end
		end
	end

	-- On the ball-to-goal-centre line: near his line for a distant ball,
	-- further out to narrow the angle as it comes close.
	local span = kc.far_dist - kc.near_dist
	local t = 1
	if span > 0 then
		t = clamp((dist - kc.near_dist) / span, 0, 1)
	elseif dist < kc.near_dist then
		t = 0
	end
	local depth = kc.depth_near + (kc.depth_far - kc.depth_near) * t
	if depth > dist then
		depth = dist -- never beyond the ball
	end
	local tx, ty = gx - side * depth_min, 0
	if dist > 1e-6 then
		local ux, uy = dx / dist, dy / dist
		local fwd = -side * ux * depth -- distance off his line
		if fwd < depth_min then
			fwd = depth_min
		end
		tx = gx - side * fwd
		ty = clamp(uy * depth, -geom.goal_half_width, geom.goal_half_width)
	end
	return tx, ty
end

----------------------------------------------------------------------------
-- Reading the ball
----------------------------------------------------------------------------

-- A stand-in state for ball.step: the ball model is run on this copy, so the
-- real state is never touched and no event leaks out. Every field is
-- rewritten before use; nothing is carried from one call to the next.
local scratch = { tick = 0, dt = 0, events = {}, ball = ball.new() }
-- The ball's place (bottom of it) after each tick predict flew, 1 .. RN, up
-- to the tick it crossed his plane (scratch, rewritten by every predict).
local RX, RY, RZ = {}, {}, {}
local RN = 0

-- Run the ball forward from where it is. Returns
--   reaches   true if it gets to the keeper's depth (the plane x = p.x)
--   iy, iz    where the ball's centre crosses that plane (y, height)
--   ticks     ticks until it does (fractional)
--   miss      m by which it then crosses the goal line outside the frame
--             (at a wall end: by which it meets the wall outside the paint)
--             (0 = between the posts and under the bar, or onto the woodwork;
--             math.huge = it never gets to the line)
--   goal_ticks  ticks until it crosses the goal line
--   line_y, line_z   where its centre then crosses the goal line (or meets
--             the wall), y signed; 0, 0 when it never gets there
local function predict(state, p, kc, g)
	local b = state.ball
	local geom = state.geom
	local sb = scratch.ball
	sb.x, sb.y, sb.z = b.x, b.y, b.z
	sb.vx, sb.vy, sb.vz = b.vx, b.vy, b.vz
	sb.spin = b.spin * clamp(attrs.rated(state.cfg, p.attrs, "agility", kc.spin_read_1, kc.spin_read_10), 0, 1) -- (how much of the curl he reads is his agility)
	-- the lift and flight plan its kick gave it: he reads the flight it is on
	sb.lift = b.lift
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang
	sb.fly_dn, sb.fly_drop = b.fly_dn, b.fly_drop -- (a free kick's dip, plan 69)
	sb.bend, sb.bend_i, sb.bend_n, sb.bend_late = b.bend, b.bend_i, b.bend_n, b.bend_late -- (and its bend)
	if b.bend ~= nil then
		sb.bend = b.bend * clamp(attrs.rated(state.cfg, p.attrs, "agility", kc.spin_read_1, kc.spin_read_10), 0, 1) -- (he reads a free kick's bend as he reads curl)
	end
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by = 0, 0, 0, 0
	scratch.cfg = state.cfg
	scratch.geom = geom
	scratch.dt = state.dt
	scratch.tick = state.tick

	local side = g.side
	local r = state.cfg.ball.radius
	local plane = side * p.x
	local line = geom.half_length
	local wall_end = g.kind ~= pitch.NET -- a wall or a railing
	if wall_end then
		line = line - r -- where the ball meets the wall
	end
	local limit = whole(kc.predict_ticks, 1)
	local reaches = false
	RN = 0
	local miss = huge
	local iy, iz, ticks, goal_ticks = 0, 0, 0, 0
	local line_y, line_z = 0, 0
	local d0 = side * sb.x
	for i = 1, limit do
		local y0, z0 = sb.y, sb.z
		events.clear(scratch)
		if not ball.step(scratch) then
			break
		end
		if reaches and events.count(scratch, "post") > 0 then
			-- heading for the woodwork: as good as on target to him
			miss = 0
			goal_ticks = i
			break
		end
		local pe = not reaches and events.find(scratch, "post")
		if pe and side * pe.x >= plane and side * pe.x > d0 then
			-- it meets the woodwork on the very tick it passes him (he is deep,
			-- near his line): it passed him on its way there, and is as good
			-- as on target. (Without this it was no shot at all to him: it had
			-- bounced back out past his plane by the end of the tick.)
			local f = clamp((plane - d0) / (side * pe.x - d0), 0, 1)
			iy = y0 + (pe.y - y0) * f
			iz = z0 + (pe.z - z0) * f + r
			ticks = i - 1 + f
			reaches = true
			miss = 0
			goal_ticks = i
			break
		end
		local d1 = side * sb.x
		local span = d1 - d0
		if not reaches then
			RN = i
			RX[i], RY[i], RZ[i] = sb.x, sb.y, sb.z
		end
		if not reaches and d1 >= plane and span > 0 then
			local f = clamp((plane - d0) / span, 0, 1)
			iy = y0 + (sb.y - y0) * f
			iz = z0 + (sb.z - z0) * f + r
			ticks = i - 1 + f
			reaches = true
		end
		local w = wall_end and events.find(scratch, "wall")
		if w and w.goal == p.k_goal then
			-- it met the wall (and may already be on its way back out): judge
			-- it where it met it, against the painted frame
			local gy, gz = w.y, w.z + r
			line_y, line_z = gy, gz
			goal_ticks = i
			if gy < 0 then
				gy = -gy
			end
			miss = 0
			if gy - geom.post_y > miss then
				miss = gy - geom.post_y
			end
			if gz - geom.top > miss then
				miss = gz - geom.top
			end
			break
		end
		if d1 >= line and span > 0 then
			local f = clamp((line - d0) / span, 0, 1)
			local gy = y0 + (sb.y - y0) * f
			local gz = z0 + (sb.z - z0) * f + r
			line_y, line_z = gy, gz
			goal_ticks = i - 1 + f
			if gy < 0 then
				gy = -gy
			end
			miss = 0
			if gy - geom.post_y > miss then
				miss = gy - geom.post_y
			end
			if gz - geom.top > miss then
				miss = gz - geom.top
			end
			break
		end
		if sb.in_goal ~= 0 then
			miss = 0
			goal_ticks = i
			line_y, line_z = sb.y, sb.z + r
			break
		end
		if side * sb.vx <= 0 then
			break -- stopped, or turned back by a post
		end
		d0 = d1
	end
	events.clear(scratch)
	scratch.cfg, scratch.geom = nil, nil
	return reaches, iy, iz, ticks, miss, goal_ticks, line_y, line_z
end

-- IS IT A SHOT (plan 79, item 11; the owner, 30 Nov 2026: "some
-- throughballs seem to make the keeper dive! so when they get to my player
-- he has an empty goal to kick the ball in to! That should never happen
-- ... if the ball is not going to reach the goal do not dive!"). A keeper
-- sees how a ball was struck: the "kick" event e (not his own) is a shot
-- when it was struck at goal (the shot, the close finish, the chip, a free
-- kick or a penalty) or headed or volleyed at goal (head.lua's "shot").
-- A pass, a through ball, a punt, a header or volley that is a pass or a
-- clearance, a throw, or a deflection is not.
local function shot_kick(e)
	if e.header ~= nil then
		return e.header == "shot"
	end
	if e.penalty then
		return true
	end
	local s = e.style
	return s == kick.SHOT or s == kick.FINISH or s == kick.CHIP
end

-- MET SHORT OF HIM (plan 79, item 11): could one of the men attacking his
-- goal (an outfield opponent in the match, not the man who struck it, not
-- floored or down in a slide) get to the ball on the path predict has just
-- flown (RX .. RZ, 1 .. n ticks, to his plane), low enough to play it (no
-- higher than he stands plus his header's jump, head.jump_height), before
-- it gets to him? Every man runs at his pace from now, the way he likes
-- (players turn at once), after any ticks he is still watching his own kick
-- or lying floored; he has it within dribble.gather_radius. Pure.
local function met_first(state, p, n)
	local cfg = state.cfg
	local players = state.players
	local dt = state.dt
	local rr = cfg.dribble.gather_radius
	local r = cfg.ball.radius
	local high = cfg.player.body_height + ((cfg.head ~= nil and cfg.head.jump_height) or 0)
	local striker = state.ball.last_touch
	if n > RN then
		n = RN
	end
	for k = 1, #players do
		local o = players[k]
		if o.role == "outfield" and o.team ~= p.team and not o.out and o.id ~= striker and o.slide == nil then
			local v = player.pace(state, o) * dt
			local w = (o.watch_ticks or 0) + (o.floored or 0)
			for i = 1, n do
				if RZ[i] + r <= high then
					local run = (i - w) * v + rr
					if run > 0 then
						local dx, dy = RX[i] - o.x, RY[i] - o.y
						if dx * dx + dy * dy <= run * run then
							return true
						end
					end
				end
			end
		end
	end
	return false
end

----------------------------------------------------------------------------
-- The thrown body: planning the leap (pure; shared with M.can_reach)
----------------------------------------------------------------------------

-- His gravity in the air, m/s^2 (never zero: a flight must come down).
local function body_gravity(kc)
	local g = kc.gravity
	if not (g > 0.01) or g == huge then
		return 0.01
	end
	return g
end

-- The body's sizes on his plane: body radius r, standing hands height and
-- his half-length h (end centre to middle). He is one solid piece: h is the
-- same standing, in the air and on the grass.
local function body_dims(kc)
	local r = body_radius(kc)
	local rest = rest_hand_z(kc)
	return r, rest, (rest - r) / 2
end

-- The throw of his body that puts it in the ball's way at (ty, tz), from
-- standing with his feet at y0 (a jump: straight up above y0, ty ignored).
-- His middle starts at c0 = (y0, r + h). The point T = (ty, max(tz, r)) is
-- met by his hands' end when it is far, and nearer his middle when it is
-- near: of the way to it his middle travels at least lean_share.
--   * T above his middle's height: he arrives along the line from c0 to T
--     (distance L), his middle having travelled d = max(L - h, lean_share L).
--   * T below it: he arrives lying level at T's height, his middle having
--     come down to it and gone across by |ly| - min(h, (1 - lean_share) |ly|)
--     (the same sum at the height of his middle, so nothing jumps there).
-- Returns the arrival axis (uy, uz) and the middle's displacement (Dy, Dz).
local function leap_plan(kc, y0, ty, tz, jump)
	local r, _, h = body_dims(kc)
	if tz < r then
		tz = r -- no part of him goes into the grass
	end
	if jump then
		ty = y0
	end
	local ly, lz = ty - y0, tz - (r + h)
	local lean = clamp(kc.lean_share, 0, 1)
	if lz < 0 and not jump then
		local al = ly
		local side = 1
		if al < 0 then
			al, side = -al, -1
		end
		local a = (1 - lean) * al
		if a > h then
			a = h
		end
		return side, 0, side * (al - a), lz
	end
	local L = sqrt(ly * ly + lz * lz)
	local uy, uz = 0, 1
	if L > 1e-9 and not jump then
		uy, uz = ly / L, lz / L
	end
	if jump and lz < 0 then
		L = 0
	end
	local d = L - h
	if d < lean * L then
		d = lean * L
	end
	return uy, uz, uy * d, uz * d
end

-- Take-off velocity of his middle for a flight of n ticks that moves it by
-- (Dy, Dz), flown as M.step flies it (each tick vz -= g dt, then the middle
-- moves by v dt): after n ticks it has moved n vz dt - g dt^2 n (n + 1) / 2
-- up. Returns vy, vz and the speed squared.
local function launch(Dy, Dz, n, dt, g)
	local t = n * dt
	local vy = Dy / t
	local vz = Dz / t + g * (t + dt) / 2
	return vy, vz, vy * vy + vz * vz
end

-- The softest flight for (Dy, Dz): its ticks (at least 1) and speed squared.
-- Continuous, the softest is at t* = sqrt(2 |D| / g) with speed squared
-- g (|D| + Dz); the whole ticks around it are tried in the discrete sum.
local function softest(Dy, Dz, dt, g)
	local D = sqrt(Dy * Dy + Dz * Dz)
	local n0 = floor(sqrt(2 * D / g) / dt)
	if not (n0 < 100000) then
		n0 = 100000
	end
	local best_n, best = 1, huge
	for n = n0 - 1, n0 + 2 do
		if n >= 1 then
			local _, _, s2 = launch(Dy, Dz, n, dt, g)
			if s2 < best then
				best, best_n = s2, n
			end
		end
	end
	return best_n, best
end

-- THE HIGHEST HE GOES FOR (keeper.reach_over; the owner, 28 Nov 2026, of a
-- dropping punt he flew at 3.7 m up, a metre and a half off his line, his
-- feet nearly 4 m off the grass and over a second in the air: "That was
-- crazy. The keeper should never dive that high or slowly!"). The height
-- above which his hands' end is never thrown: the underside of the bar plus
-- keeper.reach_over. A ball that will pass him higher than that is met at
-- that height, and when he is off his line he goes back toward it under the
-- ball first (think), where a dropping ball is lower. Absent: no limit.
local function ceiling(cfg, kc)
	local over = kc.reach_over
	if type(over) ~= "number" then
		return huge
	end
	local bar = cfg.pitch.bar_height
	if bar < 0.5 then
		bar = 0.5 -- (as pitch.derive has it)
	end
	return bar + over
end

-- NEVER STILL FLYING UP (keeper.rise_over; the same note). The most upward
-- speed his middle may still have as he gets to the ball: what would carry
-- it keeper.rise_over metres higher. A high ball asks for a longer, earlier
-- flight that gets him there at the top of his rise (decide), and with no
-- time for that he leaves the grass no faster and is short. Absent: no
-- limit (nil).
local function rise_most(kc, g)
	local over = kc.rise_over
	if type(over) ~= "number" then
		return nil
	end
	return sqrt(2 * g * pos(over))
end

-- What a keeper with attributes `a`, standing set with his feet at y, does
-- this tick about a ball whose centre will cross his plane at (iy, iz)
-- `ticks` ticks from now (his reaction already over). The one rule for him
-- (think) and for M.can_reach. Returns the action:
--   "stand"  it is straight at him: he stands and takes it
--   "wait"   there is time in hand: he waits to go late (keeper.dive_ticks)
--   "step"   it is beyond any leap from here: a step toward it on his feet
--   "back"   in line, and his body cannot get to it even at the top of his
--            best jump: back toward his line under it
--   "go"     take off now (with no time left to get there he still goes: the
--            dive he would have made, late, and the ball is past him)
-- and for "go": n (flight ticks), jump (boolean), the arrival axis uy, uz,
-- the take-off velocity vy, vz, reached (true when that flight gets him
-- there in time) and, for a dive, the ticks he gathers himself first (his
-- spring: keeper.spring_ticks, less when there is no time for it). His body turns over the flight he has, however short.
local function decide(cfg, kc, a, dt, y, iy, iz, ticks, cover, rest_z, gathered)
	local off = iy - y
	if off < 0 then
		off = -off
	end
	if off <= cover and iz <= rest_z + cover then
		return "stand"
	end
	local jump = off <= cover
	local g = body_gravity(kc)
	local leap = leap_of(cfg, a)
	local leap2 = leap * leap * (1 + 1e-9)
	local uy, uz, Dy, Dz = leap_plan(kc, y, iy, iz, jump)
	local ns, s2 = softest(Dy, Dz, dt, g)
	local fits = s2 <= leap2
	local up_most = rise_most(kc, g) -- (NEVER STILL FLYING UP)
	-- (gathered: he has had his spring already and is asked again at his
	-- push-off, so none of the time left goes on it)
	local spring = whole(kc.spring_ticks, 0)
	if gathered then
		spring = 0
	end
	local nav = floor(ticks - spring - pos(kc.commit_margin_ticks))
	if jump and not fits then
		-- over his best jump's hands: can his body still get to it at the top
		-- of his best jump? Then that jump, timed to be at the top as it
		-- comes; if not even that, back toward his line under it.
		local r, _, h = body_dims(kc)
		if iz > r + h + leap * leap / (2 * g) + h + r + cfg.ball.radius then
			return "back"
		end
		local na = floor(leap / (g * dt) + 0.5)
		if na < 1 then
			na = 1
		end
		if nav > na then
			return "wait"
		end
		if nav < 1 then
			nav = na -- no time left: his best jump all the same, late
		end
		local w = leap
		if up_most ~= nil and w > up_most + g * nav * dt then
			w = up_most + g * nav * dt
		end
		return "go", nav, true, 0, 1, 0, w, false, spring
	end
	-- The flight he waits for: keeper.dive_ticks from the grass to the ball,
	-- the same on every dive (the owner, 28 Nov 2026: he "needs to start the
	-- dive later", "too much air time"). Never longer than the softest leap,
	-- and a ball too far for that many ticks at his leap speed gets the
	-- quickest flight he has (the speed a flight needs falls as it lengthens
	-- toward the softest).
	local ng = ns
	if fits then
		ng = whole(kc.dive_ticks, 1)
		if ng > ns then
			ng = ns
		end
		while ng < ns do
			local _, _, q2 = launch(Dy, Dz, ng, dt, g)
			if q2 <= leap2 then
				break
			end
			ng = ng + 1
		end
		if up_most ~= nil and Dz > 0 then
			-- a high one: the flight is lengthened (toward the softest, which
			-- is at or past its top on arrival) until he is no longer flying
			-- up as he gets there
			while ng < ns do
				local _, w = launch(Dy, Dz, ng, dt, g)
				if w - g * ng * dt <= up_most then
					break
				end
				ng = ng + 1
			end
		end
	end
	-- NO TIME TO GATHER. The spring is his when there is time for it. With the
	-- ball nearly on him (less time left than the flight he waits for,
	-- keeper.dive_ticks) and less than the quickest flight his leap can make
	-- of it (the softest, when even that is beyond him), he takes the time
	-- out of the spring instead, down to keeper.spring_min_ticks: a shot from
	-- close in gets a reflex dive, not a keeper still gathering himself as it
	-- goes past (the owner, 28 Nov 2026: "Why is the keeper getting nowhere
	-- near this shot!"). ONLY then. A shot from further out always gets his
	-- full spring, however far across it is going, because a dive with no
	-- spring has no push-off and so no second look at the ball (pushoff): he
	-- flew at once for the far post on his first read while the stick curled
	-- it back into the middle (the owner: "this goal was just silly").
	local least = whole(kc.spring_min_ticks, 0)
	if least < spring then
		local nq = ns
		if fits then
			nq = 1
			while nq < ns do
				local _, _, q2 = launch(Dy, Dz, nq, dt, g)
				if q2 <= leap2 then
					break
				end
				nq = nq + 1
			end
		end
		local near = whole(kc.dive_ticks, 1)
		if nq > near then
			nq = near
		end
		if nav < nq then
			local cut = nq - nav
			if cut > spring - least then
				cut = spring - least
			end
			spring = spring - cut
			nav = nav + cut
		end
	end
	if nav > ng then
		if fits then
			return "wait"
		end
		return "step"
	end
	local n = nav
	if n < 1 then
		-- no time even to crouch and leave the grass before it is on him: he
		-- dives all the same (anything not straight at him is a dive), the
		-- softest leap to where it went, and is still in his crouch as it
		-- passes: it is his crouching body or nothing
		n = ns
	end
	local vy, vz, need2 = launch(Dy, Dz, n, dt, g)
	local reached = nav >= 1 and need2 <= leap2
	if need2 > leap2 then
		-- more than he has: his best, along the same line, and short
		local k = 0
		if need2 > 0 then
			k = leap / sqrt(need2)
		end
		vy, vz = vy * k, vz * k
	end
	if up_most ~= nil and vz > up_most + g * n * dt then
		-- no time for the longer flight a ball this high asks for: he
		-- leaves the grass no faster than that flight would, and is short
		vz = up_most + g * n * dt
		reached = false
	end
	return "go", n, jump, uy, uz, vy, vz, reached, spring
end


-- Start keeper p's dive or jump from where he stands: the plan decide gave
-- (n flight ticks, the arrival axis uy, uz, the take-off velocity vy, vz),
-- at the ball crossing at (iy, iz). Writes only p: the real keeper (think)
-- and M.can_reach's stand-in start the same way.
local function begin_dive(p, kc, jump, iy, iz, n, uy, uz, vy, vz, spring)
	local r, _, h = body_dims(kc)
	p.k_state = "dive"
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil -- (he has gone: BEATEN, HE STILL GOES is over)
	p.vx, p.vy, p.speed = 0, 0, 0 -- feet planted: no run carries into it
	stand(p, kc)
	p.k_ox, p.k_oy = p.x, p.y
	p.k_vx = nil -- (only come_out's slide sets it, after this)
	p.k_back = nil
	p.k_jump = jump and 1 or 0
	p.k_side = 0
	if not jump then
		p.k_side = (iy >= p.y) and 1 or -1
	end
	p.k_tx, p.k_ty, p.k_tz = p.x, jump and p.y or iy, iz
	if p.k_tz < r then
		p.k_tz = r
	end
	p.k_spring = spring or whole(kc.spring_ticks, 0)
	p.k_N = n -- his body turns to the arrival axis over the flight he has
	if p.k_N < 1 then
		p.k_N = 1
	end
	p.k_g = body_gravity(kc)
	p.k_vy, p.k_vz = vy, vz
	p.k_ua_y, p.k_ua_z = uy, uz
	p.k_h = h
	p.k_cy, p.k_cz = p.y, r + h
	p.k_uy, p.k_uz = 0, 1
	p.k_travel = 0
	p.k_n = 0
	p.k_tot = 0
	p.k_phase = 1
	if p.k_spring == 0 then
		p.k_phase = 2 -- no wait: he leaves the grass next tick
	end
end

----------------------------------------------------------------------------
-- Coming out: the dive at feet
----------------------------------------------------------------------------

-- The opponent who has the ball at his feet inside the keeper's coming-out
-- zone, or nil. The zone is the close-finish zone (kick.finish_range round
-- the middle of his goal, in front of the goal line: where a tap is a
-- finish, kick.lua), times keeper.rush_zone.
local function carrier(state, p, kc, g)
	local zone = pos(kc.rush_zone) * pos(state.cfg.kick.finish_range)
	if not (zone > 0) then
		return nil
	end
	local b = state.ball
	local o = b.owner ~= 0 and state.players[b.owner] or nil
	if o == nil or o.role ~= "outfield" or o.team == p.team or o.out then
		return nil
	end
	local gap = -g.side * (o.x - g.line_x)
	if gap < 0 or gap * gap + o.y * o.y > zone * zone then
		return nil
	end
	return o
end

-- The short low dive, SIDEWAYS, that lands his HEAD end on a ball `dist`
-- metres to his side in n ticks, with no wait (the owner, 28 Nov 2026: "it
-- is the top of his body, so his head rather, that would be in line with
-- the ball"): his middle comes down to the grass and goes dist less his
-- half-length along his line, so he lies level with the centre of his
-- hands' end over the ball. A ball nearer than his half-length he drops on
-- where he stands. Returns the take-off speed sideways and upward, and the
-- speed squared.
local function feet_plan(state, kc, dist, n)
	local _, _, h = body_dims(kc)
	local Ds = dist - h
	if Ds < 0 then
		Ds = 0
	end
	return launch(Ds, -h, n, state.dt, body_gravity(kc))
end

-- How far to his side he wants the ball when he goes down: his own length
-- between the middles of his two ends, so he drops over sideways about his
-- feet and his head lands on it.
local function feet_side(kc)
	local _, _, h = body_dims(kc)
	return 2 * h
end

-- How much of that he stands to the side of the ball's way as he comes out
-- (keeper.rush_beside, 0..1): 1 = his whole length to one side, the ball's
-- way left open; 0 = square in its way, so a finish struck straight on
-- meets him and he drops on a ball brought on to him. (A state from before
-- the knob: 1, as it was then.)
local function rush_beside(kc)
	local v = kc.rush_beside
	if type(v) ~= "number" then
		return 1
	end
	if v < 0 then
		return 0
	elseif v > 1 then
		return 1
	end
	return v
end

-- THE SLIDE OUT (the owner, 28 Nov 2026: "they should sort of dive to the
-- side and slide out whilst still in the horizontal position ... keepers
-- spread themselves and slide into the play rather than just walk up and
-- collapse at their feet"). The share of his coming-out pace he keeps, out
-- from his goal, as he goes down at feet (keeper.feet_slide, 0..1): he
-- falls sideways as ever, and his whole body goes out along the pitch with
-- it, on along the grass until keeper.slide_decel has stopped it. 0, or a
-- state from before the knob: none, he goes down where he stands.
local function feet_slide(kc)
	local v = kc.feet_slide
	if type(v) ~= "number" or not (v > 0) then
		return 0
	elseif v > 1 then
		return 1
	end
	return v
end

-- keeper.back_run as a share 0..1 (absent or below 0: none): how much of
-- the way from his stepping pace to his coming-out pace he gets back to his
-- place at after a dive (think: BACK TO HIS PLACE AT A RUN).
local function back_run(kc)
	local v = kc.back_run
	if type(v) ~= "number" or not (v > 0) then
		return 0
	end
	if v > 1 then
		return 1
	end
	return v
end

-- How quickly his slide OUT along the grass (a dive at feet, p.k_vx) dies,
-- m/s^2: keeper.feet_slide_decel, or keeper.slide_decel where a config from
-- before it has none.
local function out_decel(kc)
	local d = kc.feet_slide_decel
	if type(d) ~= "number" then
		d = kc.slide_decel
	end
	return pos(d)
end


-- The ticks his dive at feet takes: keeper.smother_ticks, or as many more
-- as his leap speed needs to get down that way.
local function feet_ticks(state, kc, leap)
	local n = whole(kc.smother_ticks, 1)
	if n < 1 then
		n = 1
	end
	local leap2 = leap * leap
	local L = feet_side(kc)
	while n < 120 do
		local _, _, q2 = feet_plan(state, kc, L, n)
		if q2 <= leap2 then
			break
		end
		n = n + 1
	end
	return n
end

-- Where the ball at o's feet will be `ticks` from now if he runs on as he
-- is: it goes with him.
local function carried_to(state, o, ticks)
	local b = state.ball
	local t = ticks * state.dt
	return b.x + o.vx * t, b.y + o.vy * t
end

-- COMING OUT (the owner, 28 Nov 2026: "for the keeper to come out and dive
-- at a players feet when they get too close to goal / close down the
-- angle"; after playing it: "he should only dive directly at their feet if
-- they're close enough to get the ball ... like a real goalkeeper would
-- dive at the player's feet to effectively do a tackle but catch the
-- ball"; and: "He should never dive forwards, that's ridiculously
-- dangerous. He should only ever dive sideways at a player's feet").
-- While an opponent has the ball at his feet inside the zone (carrier) the
-- keeper leaves his position and RUNS, at keeper.rush_speed_1 to _10 by his
-- speed, to get BESIDE the ball: to the spot level with where the man is
-- taking it and his own length (feet_side) to one side of it, the side he
-- is already on. He stays on his feet until the ball is about to come level
-- with him: when a short dive begun this tick (feet_plan, feet_ticks long,
-- at no more than his leap speed) would land his head end on the ball, he
-- goes down. It is the dive he makes for a shot, to his left or right
-- along his line and never forward: only shorter, with no wait, and never
-- steered. Nothing is rolled: the man keeps the ball by not being where
-- the keeper lands (he turns, or he has already struck it). Returns true
-- when it has moved him this tick.
local function come_out(state, p, kc, g)
	local o = carrier(state, p, kc, g)
	if o == nil then
		return false
	end
	local cfg = state.cfg
	local b = state.ball
	local dt = state.dt
	p.k_threat = 0
	local most = leap_of(cfg, p.attrs)
	local n = feet_ticks(state, kc, most)
	-- Go down? Only when the ball will then be level with him (within half
	-- his body's radius of his line across the pitch) and near enough to
	-- his side for his head to land on it. SLIDING OUT (feet_slide) he goes
	-- down sooner: when the ball will come level with him once he is down
	-- or in the first SLIDE_MEET ticks of his slide along the grass, so he
	-- meets it lying down and still going out.
	local top = pos(attrs.rated(cfg, p.attrs, "speed", kc.rush_speed_1, kc.rush_speed_10))
	local out = -g.side -- (the way out from his goal, along x)
	local slide = top * feet_slide(kc)
	local half = 0.5 * body_radius(kc)
	local bx, by = carried_to(state, o, n)
	local xk = p.x + out * slide * n * dt -- where he is as he comes down
	local ahead = (bx - xk) * out -- how far out from him the ball then is
	local go = ahead <= half and ahead >= -half
	if not go and slide > 0 and ahead > half then
		local v = slide
		local dv = out_decel(kc) * dt
		for i = n + 1, n + SLIDE_MEET do
			v = v - dv
			if v < 0 then
				v = 0
			end
			xk = xk + out * v * dt
			bx, by = carried_to(state, o, i)
			if (bx - xk) * out <= half then
				go = true
				break
			end
		end
	end
	if go then
		local side = 1
		if by < p.y then
			side = -1
		end
		local dist = (by - p.y) * side
		local vs, vz, need2 = feet_plan(state, kc, dist, n)
		if need2 <= most * most then
			begin_dive(p, kc, false, by, cfg.ball.radius, n, side, 0, side * vs, vz)
			p.k_side = side
			p.k_spring, p.k_phase = 0, 2 -- no wait: he is going down from this tick
			p.k_feet = 1
			if slide > 0 then
				p.k_vx = out * slide
			end
			if whole(kc.floor_ticks, 0) > 0 then
				-- he takes the man (takes_man): marked, his run locked
				-- from now (player.lua THE KEEPER HAS HIM)
				p.k_take, p.k_got, p.k_foul, p.k_man = 1, 0, 0, o.id
				o.run_lock = p.id
			end
			local e = events.emit(state, "dive")
			e.player = p.id
			e.x, e.y = p.x, p.y
			e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
			e.side = side
			e.feet = true
			return true
		end
	end
	-- Not yet: on his feet, to get beside it. The side he is on now (level
	-- on both: the side of the middle of his goal).
	local way = 1
	if p.y < b.y or (p.y == b.y and b.y > 0) then
		way = -1
	end
	local L = feet_side(kc) * rush_beside(kc)
	-- The first spot beside the ball's way (carried on as it is going) that
	-- he can be standing at in time to go down there; with none, the one he
	-- gets nearest to in time. Never back past his own line.
	local line = g.line_x - g.side * pos(kc.depth_min)
	local tx, ty = b.x, b.y + way * L
	local best = huge
	for i = n, RUSH_TICKS do
		local qx, qy = carried_to(state, o, i)
		if g.side * (qx - line) > 0 then
			break -- it would be over his line by then
		end
		qy = qy + way * L
		local ex, ey = qx - p.x, qy - p.y
		local short = sqrt(ex * ex + ey * ey) - top * (i - n) * dt
		if short < best then
			best, tx, ty = short, qx, qy
		end
		if short <= 0 then
			break
		end
	end
	if g.side * (tx - line) > 0 then
		tx = line
	end
	-- He RUNS out, as an outfield player runs: at his coming-out pace from
	-- the first tick (his shuffle on his feet, feet_speed, would never get
	-- him there), and stands when he is there.
	local ex, ey = tx - p.x, ty - p.y
	local d = sqrt(ex * ex + ey * ey)
	if d <= top * dt or not (d > 0) then
		p.x, p.y = tx, ty
		p.vx, p.vy, p.speed = 0, 0, 0
	else
		p.vx, p.vy, p.speed = ex / d * top, ey / d * top, top
		p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
	end
	stand(p, kc)
	return true
end

-- BEATEN, HE STILL GOES (plan 79, item 7; the owner, 30 Nov 2026: "keepers
-- should always dive when there is a shot on target, even if it is just
-- small dive / bordering on a collapse. I seem to score some goals where the
-- keeper just watches it go in - which just looks odd / like a bug"). A ball
-- he has read as going in (between the posts and under the bar: k_beat,
-- crossing the line at k_beat_y, k_beat_z) that has got past him before he
-- went for it (it is behind his plane, or in the net, before his reaction
-- was over) still gets his attempt the moment his reaction is over: a short
-- dive that is nearly a collapse, sideways toward the ball's side, no
-- further than his dive at feet goes (feet_plan, feet_ticks: no wait), his
-- head end down to the grass. Over his head and in line with him it is a
-- jump straight up instead, at his best (decide's jump with no time left).
-- Nothing about what he can reach changes: the ball is already past him
-- (contact refuses a ball in the net), so it is an attempt, never a save
-- by magic. Never at a ball that is not going in. Returns true when he
-- has gone (a "dive" event with late = true).
local function beaten(state, p, kc, ly, lz)
	if ly == nil or lz == nil then
		return false
	end
	local cfg = state.cfg
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
	local cover = (body_radius(kc) + cfg.ball.radius) * clamp(kc.cover_fraction, 0, 1)
	local rest_z = rest_hand_z(kc)
	local off = ly - p.y
	local side = 1
	if off < 0 or (off == 0 and p.y > 0) then
		side = -1 -- (level: toward the middle of his goal)
	end
	local dist = off * side
	if dist <= cover then
		if lz <= rest_z + cover then
			dist = 0 -- (by his feet: he drops where he stands)
		else
			-- over his head: up after it, his best jump, late
			local act, n, jump, uy, uz, vy, vz = decide(cfg, kc, p.attrs, state.dt, p.y, p.y, lz, 0, cover, rest_z, true)
			if act ~= "go" or not jump then
				return false
			end
			begin_dive(p, kc, true, p.y, lz, n, uy, uz, vy, vz, 0)
			local e = events.emit(state, "dive")
			e.player = p.id
			e.x, e.y = p.x, p.y
			e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
			e.side = 0
			e.jump = true
			e.late = true
			return true
		end
	end
	local most = feet_side(kc)
	if dist > most then
		dist = most
	end
	local n = feet_ticks(state, kc, leap_of(cfg, p.attrs))
	local vs, vz = feet_plan(state, kc, dist, n)
	begin_dive(p, kc, false, p.y + side * dist, cfg.ball.radius, n, side, 0, side * vs, vz, 0)
	p.k_side = side
	p.k_phase = 2 -- (no wait: he is going down from this tick)
	local e = events.emit(state, "dive")
	e.player = p.id
	e.x, e.y = p.x, p.y
	e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
	e.side = side
	e.late = true
	return true
end

-- Standing: position, read the ball, react, then stand, wait, step or go.
local function think(state, p, kc, g)
	local cfg = state.cfg
	local b = state.ball

	-- A new strike, deflection or gather (not his own; not the touches of a
	-- player carrying the ball) is a new ball to read: the reaction delay
	-- starts again.
	local ev = state.events
	for i = 1, #ev do
		local e = ev[i]
		if e.player ~= p.id and (e.type == "kick" or (e.type == "touch" and (e.kind == "deflect" or e.kind == "gather"))) then
			p.k_threat = 0
			p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil -- (BEATEN, HE STILL GOES: a new ball)
		end
	end

	-- BEATEN, HE STILL GOES (plan 79, item 7): it has gone in while he was
	-- still reading it; his reaction over, he goes after it all the same
	if b.in_goal == p.k_goal and p.k_beat == 1 and b.held_by == 0 then
		p.k_threat = 0
		if state.tick >= p.k_ready_tick and beaten(state, p, kc, p.k_beat_y, p.k_beat_z) then
			return
		end
		brake(state, p, kc)
		return
	end

	-- AFTER A GOAL (the team match, plan 79; fixture.lua THE SCORER RUNS
	-- BACK): back to his set position for the kick-off, as everybody runs
	-- back to his (up off the grass first, if he dived: down_move)
	local fx = state.fixture
	if fx ~= nil and (fx.goal_timer or 0) > 0 and b.held_by == 0 then
		p.k_threat = 0
		local tx = g.line_x - g.side * cfg.fixture.keeper_depth
		local dx, dy = tx - p.x, -p.y
		local run = nil
		if dx * dx + dy * dy > BACK_NEAR * BACK_NEAR then
			local feet = feet_of(cfg, p.attrs)
			local rush = pos(attrs.rated(cfg, p.attrs, "speed", kc.rush_speed_1, kc.rush_speed_10))
			if rush > feet then
				run = rush -- (as at his coming out: from the first tick)
			end
		end
		move_toward(state, p, kc, tx, 0, run)
		return
	end

	-- (out of play, its restart waiting: no threat; fixture.lua THE BALL RUNS ON)
	if b.held_by ~= 0 or b.in_goal ~= 0 or (state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0) then
		p.k_threat = 0
		p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
		brake(state, p, kc)
		return
	end

	if come_out(state, p, kc, g) then
		return
	end

	local side = g.side
	local toward = side * b.vx
	local threat, on_frame = false, false
	local iy, iz, ticks = 0, 0, 0
	local gap = side * (p.x - b.x) -- how far the ball still is from his depth
	local horizon = whole(kc.predict_ticks, 1)
	-- (A ball a player has at his feet is no shot, however fast he runs with
	-- it: the owner, 28 Nov 2026, of a man dribbling in from the side at pace
	-- 10, "the keeper dived before I even shot ... why did he dive? he
	-- shouldn't have". keeper.shot_speed was set when a carried ball was the
	-- slower one; a player now runs faster than it. A carried ball is for
	-- his position and his coming out, above.)
	-- (Nor is a chip that is going wide of his goal, chip.WIDE: the owner,
	-- 29 Nov 2026, "No need to dive if someone chips it off the pitch!" The
	-- dive at a ball passing wide of a post, keeper.wide_margin, is for
	-- shots.)
	local chipped_wide = b.chip_s == chip.WIDE and b.chip_k == p.id
	local behind = false -- (BEATEN, HE STILL GOES: past his plane and going in)
	local going_in, line_y, line_z = false, 0, 0
	if b.owner == 0 and not chipped_wide and toward > 0 and gap <= 0 then
		-- Past him already (he is off his line, or it was struck from beside
		-- him), on its way into his goal by his read: read like a shot (his
		-- reaction runs from now if it has not already), then BEATEN.
		local reaches, _, _, _, miss, goal_ticks, ly, lz = predict(state, p, kc, g)
		line_y, line_z = ly, lz
		if reaches and miss == 0 then
			-- (one he could still run to before it crosses the line, a slow
			-- ball rolling in behind him, is his to go and get as ever: his
			-- place, a loose ball he claims)
			local run = pos(attrs.rated(cfg, p.attrs, "speed", kc.rush_speed_1, kc.rush_speed_10))
			local ex, ey = g.line_x - p.x, ly - p.y
			if ex * ex + ey * ey > (run * goal_ticks * state.dt) * (run * goal_ticks * state.dt) then
				threat, behind, going_in = true, true, true
			end
		end
	elseif b.owner == 0 and not chipped_wide and toward > 0 and gap > 0 and toward * horizon * state.dt >= gap then
		local reaches, miss, goal_ticks
		reaches, iy, iz, ticks, miss, goal_ticks, line_y, line_z = predict(state, p, kc, g)
		local slack = 1
		if p.k_threat == 1 then
			slack = pos(kc.threat_hold_factor) -- once read as a shot, give it up less easily
		end
		-- Going wide, but passing him close enough to his goal to go for (the
		-- owner, 28 Nov 2026: "the keeper should dive if shots are within a
		-- certain zone either side of the post"): judged where it passes him.
		local wide = false
		local zone = pos(kc.wide_margin) -- (0: no zone, only what is heading for the frame)
		local shot = p.k_shot ~= 0 -- (IS IT A SHOT; absent: a shot, as before plan 79)
		if zone > 0 and shot and reaches and miss < huge then -- (one that dies before the line is no shot; and the zone is for shots only)
			local ay = iy
			if ay < 0 then
				ay = -ay
			end
			wide = ay <= state.geom.post_y + zone and iz <= state.geom.top + pos(kc.frame_margin)
		end
		if reaches and (wide or miss <= pos(kc.alert_margin) * slack) then
			local sp2 = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz
			threat = p.k_threat == 1 or sp2 >= kc.shot_speed * kc.shot_speed or goal_ticks <= kc.imminent_ticks
			on_frame = threat and (wide or miss <= pos(kc.frame_margin))
			if on_frame and not shot and met_first(state, p, ticks) then
				-- NOT A SHOT, AND ONE OF THEIRS WILL GET TO IT FIRST (plan 79,
				-- item 11): a pass, a through ball or a cross that a man can
				-- meet short of him is no ball to dive at. He has read it (his
				-- reaction runs) but stays on his feet, in his place for the
				-- ball as it is, ready for the man who meets it; if nobody
				-- does, it is dived at once nobody can.
				on_frame = false
			end
			going_in = on_frame and miss == 0
		end
	end
	if going_in then
		p.k_beat, p.k_beat_y, p.k_beat_z = 1, line_y, line_z
	else
		p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
	end

	if threat then
		if p.k_threat == 0 then
			p.k_threat = 1
			p.k_ready_tick = state.tick + M.reaction_ticks(cfg, p)
			p.k_read_tick, p.k_read_y, p.k_read_ticks = state.tick, p.y, ticks
		end
		p.k_iy, p.k_iz = iy, iz
		if state.tick < p.k_ready_tick then
			brake(state, p, kc) -- still reading it: feet planted
			return
		end
	else
		p.k_threat = 0
	end
	if behind and beaten(state, p, kc, line_y, line_z) then
		return
	end
	if not on_frame then
		-- nothing to save: take up his position for the ball as it is
		local tx, ty = guard_point(state, p, kc, g)
		-- BACK TO HIS PLACE AT A RUN (keeper.back_run; the owner, 28 Nov
		-- 2026: "the keeper takes too long to get back in to position after
		-- making a save"). Up off the grass after a dive (p.k_back, set as he
		-- stands, down_move) he runs to his place at his coming-out pace,
		-- from the first tick, until he is within BACK_NEAR of it; from
		-- there, and at every other time, he steps on his feet as ever.
		local run = nil
		if p.k_back ~= nil then
			local share = back_run(kc)
			local dx, dy = tx - p.x, ty - p.y
			if share > 0 and dx * dx + dy * dy > BACK_NEAR * BACK_NEAR then
				local feet = feet_of(cfg, p.attrs)
				local rush = pos(attrs.rated(cfg, p.attrs, "speed", kc.rush_speed_1, kc.rush_speed_10))
				if rush > feet then
					run = feet + (rush - feet) * share
				end
			else
				p.k_back = nil
			end
		end
		move_toward(state, p, kc, tx, ty, run)
		return
	end

	local cover = (body_radius(kc) + cfg.ball.radius) * clamp(kc.cover_fraction, 0, 1)
	local rest_z = rest_hand_z(kc)
	-- THE HIGHEST HE GOES FOR: he goes up no higher than this, and while
	-- there is time in hand and he is off his line he goes back toward it
	-- under the ball, on his feet, where a dropping ball is lower
	local top = ceiling(cfg, kc)
	local high = iz > top
	if high then
		iz = top
	end
	local act, n, jump, uy, uz, vy, vz, _, spring = decide(cfg, kc, p.attrs, state.dt, p.y, iy, iz, ticks, cover, rest_z)
	if high and act == "wait" and side * (g.line_x - p.x) > pos(kc.depth_min) + BACK_SLOP then
		act = "back"
	end
	if act == "stand" or act == "wait" then
		brake(state, p, kc)
		return
	elseif act == "back" then
		-- Dropping over his head where he stands (he is off his line and it
		-- is a lob): back-pedal toward the line, staying under it. Whether he
		-- gets far enough back in time is what decides a lob.
		move_toward(state, p, kc, g.line_x - side * pos(kc.depth_min), iy)
		return
	elseif act == "step" then
		move_toward(state, p, kc, p.x, iy) -- along his line, toward it
		return
	end

	-- Go. He decides again at his push-off (pushoff); from there the dive is
	-- never steered or re-planned.
	begin_dive(p, kc, jump, iy, iz, n, uy, uz, vy, vz, spring)
	local e = events.emit(state, "dive")
	e.player = p.id
	e.x, e.y = p.x, p.y
	e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
	e.side = p.k_side
	if jump then
		e.jump = true
	end
end

----------------------------------------------------------------------------
-- Dive, jump, on the grass
----------------------------------------------------------------------------

-- 0..1 -> 0..1, smooth at both ends.
local function smooth(q)
	if not (q > 0) then
		return 0
	end
	if q >= 1 then
		return 1
	end
	return q * q * (3 - 2 * q)
end

-- How quickly his axis goes on turning toward level once the planned flight
-- is over: the share of the way per tick (from his planned flight ticks).
local function level_rate(p)
	local w = 0.5
	if p.k_N > 2 then
		w = 1 / p.k_N
	end
	if w < 0.05 then
		w = 0.05
	end
	return w
end

-- Write his pose from his middle (cy, cz) and axis (uy, uz). He is one
-- solid piece of half-length p.k_h, so an end that would be below the grass
-- is not shortened: in a jump (upright) he is standing on it, his middle no
-- lower than his standing middle; in a dive his body comes down flatter over
-- that end. Returns the middle's height and the axis as written, and true
-- when an end is on the grass.
local function pose(p, kc, cy, cz, uy, uz)
	local r = body_radius(kc)
	local h = p.k_h
	local planted = false
	if p.k_jump == 1 then
		uy, uz = 0, 1
		if cz <= r + h then
			cz = r + h
			planted = true
		end
	else
		if cz < r then
			cz = r
		end
		local low = cz - r -- how far his middle is above the lowest it can be
		local m = uz
		if m < 0 then
			m = -m
		end
		if m * h > low then
			planted = true
			local nz = 0
			if h > 1e-9 then
				nz = low / h
			end
			local side = 1
			if uy < 0 or (uy == 0 and p.k_side < 0) then
				side = -1
			end
			if uz < 0 then
				uz = -nz
			else
				uz = nz
			end
			uy = side * sqrt(1 - nz * nz)
		end
	end
	p.y = cy - uy * h
	p.feet_z = cz - uz * h - r
	if p.feet_z < 0 then
		p.feet_z = 0
	end
	p.hand_x = p.x
	p.hand_y = cy + uy * h
	p.hand_z = cz + uz * h
	if p.hand_z < r then
		p.hand_z = r
	end
	return cz, uy, uz, planted
end

-- Down on the grass: after a dive he lies there for his get-up ticks (more
-- the further his middle travelled, up to his own height); after a jump he
-- is on his feet and set again after keeper.getup_min_ticks.
local function land(state, p, kc)
	p.k_state = "down"
	p.k_n = 0
	local lo = whole(kc.getup_min_ticks, 0)
	if p.k_jump == 1 then
		p.k_phase = 4
		p.k_ticks = lo
		p.k_tot = lo
		p.k_vy, p.k_vz = 0, 0
		return
	end
	p.k_phase = 3
	local r = body_radius(kc)
	local dy, dz = p.k_cy - p.k_oy, p.k_cz - (r + p.k_h)
	p.k_travel = sqrt(dy * dy + dz * dz)
	local full = pos(kc.stand_height)
	local frac = 1
	if full > 0 then
		frac = clamp(p.k_travel / full, 0, 1)
	end
	local hi = getup_of(state.cfg, p.attrs)
	if hi < lo then
		hi = lo
	end
	p.k_ticks = lo + floor((hi - lo) * frac + 0.5)
	p.k_tot = p.k_ticks
end

-- THE PUSH-OFF, at the end of his spring. His feet are still on the grass,
-- so nothing is settled yet: he reads the ball again and decides again, by
-- the same rule that started him (decide, with his spring already had). The
-- stick may have curled it since he first read it (the owner, 28 Nov 2026:
-- "the keeper shouldn't be so easily tricked by the curl", "I'm happy for
-- them to dive later but quicker"; and of one curled back over the spot he
-- had just dived away from: "this should hit the keepers body and not go
-- in"). Returns
--   "go"    he leaves the grass now, on the plan for the ball as it is now:
--           either side, a dive or a jump, the flight its time now asks for
--   "hold"  there is time in hand: he stays gathered and is asked again next
--           tick, so he goes late on his latest read
--   "set"   it is coming straight at him after all (or over him, beyond any
--           jump): no dive, he is on his feet and set again
-- From "go" the dive is never steered. (Only the real keeper: M.can_reach's
-- stand-in has a fixed ball and no state.ball, and goes as it was started.)
local function pushoff(state, p, kc)
	local b = state.ball
	if b == nil or p.k_threat ~= 1 or b.held_by ~= 0 then
		return "go"
	end
	local cfg = state.cfg
	local g = state.geom.goals[p.k_goal]
	local reaches, iy, iz, ticks = predict(state, p, kc, g)
	if not reaches then
		return "go"
	end
	local cover = (body_radius(kc) + cfg.ball.radius) * clamp(kc.cover_fraction, 0, 1)
	local top = ceiling(cfg, kc)
	if iz > top then
		iz = top -- (THE HIGHEST HE GOES FOR)
	end
	local act, n, jump, uy, uz, vy, vz = decide(cfg, kc, p.attrs, state.dt, p.k_oy, iy, iz, ticks, cover, rest_hand_z(kc), true)
	if act == "wait" or act == "step" then
		return "hold" -- ("step": beyond any leap from here; gathered, he waits for his longest one)
	elseif act ~= "go" then
		return "set"
	end
	begin_dive(p, kc, jump, iy, iz, n, uy, uz, vy, vz, 0)
	p.k_iy, p.k_iz = iy, iz
	return "go"
end

local function dive_move(state, p, kc)
	local r = body_radius(kc)
	local dt = state.dt
	p.k_n = p.k_n + 1
	if p.k_phase == 1 then
		-- SPRING: he gathers himself, standing, feet planted
		p.k_cy, p.k_cz = p.k_oy, r + p.k_h
		p.k_uy, p.k_uz = 0, 1
		stand(p, kc)
		if p.k_n >= p.k_spring then
			local act = pushoff(state, p, kc)
			if act == "set" then
				clear_dive(p)
				p.k_state = "set"
				stand(p, kc)
			elseif act == "go" then
				p.k_phase = 2
				p.k_n = 0
			end
		end
		return
	end

	-- FLIGHT: his middle is a projectile, his whole body goes with it
	-- (and out along the pitch with it when he is sliding out at feet)
	if p.k_vx ~= nil then
		p.x = p.x + p.k_vx * dt
	end
	p.k_vz = p.k_vz - p.k_g * dt
	p.k_cy = p.k_cy + p.k_vy * dt
	p.k_cz = p.k_cz + p.k_vz * dt
	local N = p.k_N
	local uy, uz
	if p.k_n <= N then
		-- the planned flight: upright to the arrival axis
		local s = smooth(p.k_n / N)
		uy, uz = p.k_ua_y * s, (1 - s) + p.k_ua_z * s
	else
		-- flying on: turning toward level (a jump stays upright)
		local w = level_rate(p)
		local ty, tz = p.k_side, 0
		if p.k_jump == 1 then
			ty, tz = 0, 1
		end
		uy, uz = p.k_uy + (ty - p.k_uy) * w, p.k_uz + (tz - p.k_uz) * w
	end
	local len = sqrt(uy * uy + uz * uz)
	if len > 1e-9 then
		uy, uz = uy / len, uz / len
	elseif p.k_jump == 1 then
		uy, uz = 0, 1
	else
		uy, uz = p.k_side, 0
	end
	local grounded = p.k_jump == 0 and p.k_cz <= r
	local planted
	p.k_cz, p.k_uy, p.k_uz, planted = pose(p, kc, p.k_cy, p.k_cz, uy, uz)
	-- a jump is over when his feet are back on the grass; a dive when his
	-- middle is on it, or (after the planned arrival) his lowest end is
	local over
	if p.k_jump == 1 then
		over = planted and p.k_vz <= 0
	else
		over = grounded or (p.k_n >= N and planted and p.k_vz <= 0)
	end
	if over or p.k_n > N + 600 then
		land(state, p, kc)
	end
end

-- Lying after a dive (phase 3): his body settles level on the grass and his
-- sideways speed dies; over the last keeper.rise_ticks of his time down he
-- gets up, turning about his feet where they lie. Or on his feet after a
-- jump (phase 4). Then he stands where his feet are.
local function down_move(state, p, kc)
	local r = body_radius(kc)
	local dt = state.dt
	p.k_n = p.k_n + 1
	if p.k_phase == 4 then
		p.k_cy, p.k_cz = p.y, r + p.k_h
		stand(p, kc)
	elseif p.k_phase == 3 then
		local h = p.k_h
		-- sideways speed dies
		local vy = p.k_vy
		local dv = pos(kc.slide_decel) * dt
		if vy > dv then
			vy = vy - dv
		elseif vy < -dv then
			vy = vy + dv
		else
			vy = 0
		end
		p.k_vy = vy
		-- and so does his slide out along the pitch (a dive at feet)
		local vx = p.k_vx
		if vx ~= nil then
			local dvx = out_decel(kc) * dt
			if vx > dvx then
				vx = vx - dvx
			elseif vx < -dvx then
				vx = vx + dvx
			else
				vx = 0
			end
			p.x = p.x + vx * dt
			if vx == 0 then
				vx = nil
			end
			p.k_vx = vx
		end
		local side = p.k_side
		if side == 0 then
			side = 1
		end
		local rise = whole(kc.rise_ticks, 0)
		if p.k_ticks <= rise then
			-- GETTING UP: about his feet end, which stays on the grass (and
			-- slides on with what speed he has left); upright on his last tick
			local fy = p.y + vy * dt
			local uy = p.k_uy + (0 - p.k_uy) / p.k_ticks
			local uz = p.k_uz
			if uz < 0 then
				uz = 0
			end
			uz = uz + (1 - uz) / p.k_ticks
			local len = sqrt(uy * uy + uz * uz)
			if len > 1e-9 then
				uy, uz = uy / len, uz / len
			else
				uy, uz = 0, 1
			end
			p.k_vz = 0
			p.k_cy, p.k_cz = fy + uy * h, r + uz * h
			p.k_cz, p.k_uy, p.k_uz = pose(p, kc, p.k_cy, p.k_cz, uy, uz)
		else
			p.k_cy = p.k_cy + vy * dt
			-- the axis settles level
			local w = level_rate(p)
			local uz = p.k_uz * (1 - w)
			if uz < 0.02 and uz > -0.02 then
				uz = 0
			end
			local uy = side * sqrt(1 - uz * uz)
			-- he falls until his lowest end rests on the grass
			local rest = r + uz * h
			if uz < 0 then
				rest = r - uz * h
			end
			p.k_vz = p.k_vz - p.k_g * dt
			local cz = p.k_cz + p.k_vz * dt
			if cz < rest then
				cz = rest
				p.k_vz = 0
			end
			p.k_cz, p.k_uy, p.k_uz = pose(p, kc, p.k_cy, cz, uy, uz)
		end
	end
	p.k_ticks = p.k_ticks - 1
	if p.k_ticks <= 0 then
		local dived = p.k_phase == 3
		-- a dive at feet not judged yet (he is up before his slide has
		-- stopped): its record is kept for takes_man, which judges it this tick
		local take, got, foul, man = p.k_take, p.k_got, p.k_foul, p.k_man
		p.k_ticks = 0
		p.k_state = "set"
		clear_dive(p)
		stand(p, kc)
		if take == 1 then
			p.k_take, p.k_got, p.k_foul, p.k_man = take, got, foul, man
		end
		if dived then
			p.k_back = 1 -- up off the grass: he runs back to his place (think, keeper.back_run)
		end
	end
end

-- A stand-in keeper and state for M.can_reach (every field it reads is
-- written before use; nothing is carried from one call to the next: no
-- events, no PRNG, no match state).
local reach_p = { x = 0, y = 0, vx = 0, vy = 0, speed = 0, hand_x = 0, hand_y = 0, hand_z = 0, feet_z = 0, k_state = "set" }
local reach_state = { dt = 0 }

-- How far (m) the point (y, z) is from his body's axis, the segment from the
-- feet end centre to the hands end centre, on his plane.
local function segment_gap(ay, az, by, bz, y, z)
	local sy, sz = by - ay, bz - az
	local ss = sy * sy + sz * sz
	local t = 0
	if ss > 1e-12 then
		t = clamp(((y - ay) * sy + (z - az) * sz) / ss, 0, 1)
	end
	local dy, dz = y - (ay + sy * t), z - (az + sz * t)
	return sqrt(dy * dy + dz * dz)
end

local function axis_gap(p, kc, y, z)
	local r = body_radius(kc)
	return segment_gap(p.y, p.feet_z + r, p.hand_y, p.hand_z, y, z)
end

-- M.can_reach's touch: within body radius + ball radius (the contact
-- distance itself, no margin either way) of his body's axis, with his body as
-- it is at the moment the ball crosses his plane (part way through its tick,
-- as the contact sweep moves him), or as it was at the end of the tick
-- before (a ball that meets him just before his plane). Not the tick after:
-- by then the ball is half a metre past his plane, and the point it crossed
-- at would count bodies the ball has already gone by.

--- Could a keeper with attributes `a` (a player's attrs table; nil = the
-- config's defaults), standing set with his feet at from_y, get any part of
-- his body to a ball whose centre crosses his plane at (y, z), when the ball
-- arrives there `ticks` ticks after he first reads it? His reaction comes
-- out of `ticks`; then the same rules as he plays by (decide): straight at
-- him is true, over his best jump false; he waits or steps on his feet as he
-- would, and when he goes the dive is flown on a stand-in by the very code
-- that flies him (begin_dive, dive_move, down_move). True when, as the ball
-- crosses his plane (or at the end of the tick before), the ball centre is
-- within keeper.body_radius + ball radius of his body's axis.
-- Pure: reads only cfg.
function M.can_reach(cfg, a, from_y, y, z, ticks)
	local kc = cfg.keeper
	local dt = 1 / cfg.sim.hz
	local cover = (body_radius(kc) + cfg.ball.radius) * clamp(kc.cover_fraction, 0, 1)
	local rest_z = rest_hand_z(kc)
	local touch = body_radius(kc) + cfg.ball.radius
	local left = ticks - react_of(cfg, a)
	local az = z -- where he throws himself: no higher than THE HIGHEST HE GOES FOR
	if az > ceiling(cfg, kc) then
		az = ceiling(cfg, kc)
	end
	local q = reach_p
	q.x, q.y, q.vx, q.vy, q.speed = 0, from_y, 0, 0, 0
	q.k_state, q.k_ticks = "set", 0
	q.attrs = a
	clear_dive(q)
	stand(q, kc)
	reach_state.dt = dt
	reach_state.cfg = cfg
	local result = false
	for _ = 1, 100000 do
		local act, n, jump, uy, uz, vy, vz, _, spring = decide(cfg, kc, a, dt, q.y, y, az, left, cover, rest_z)
		if act == "stand" then
			result = true
			break
		elseif act == "back" then
			break
		elseif act == "go" then
			-- fly it: after m moves he is where the real one is on the m-th
			-- tick after the commit; the ball crosses on tick floor(left)
			local arrive = floor(left)
			if arrive >= 0 then
				begin_dive(q, kc, jump, y, az, n, uy, uz, vy, vz, spring)
				local f = left - arrive -- how far into its tick the ball crosses
				local r = body_radius(kc)
				local fy, fz, hy, hz = q.y, q.feet_z + r, q.hand_y, q.hand_z
				for m = 0, arrive do
					if m > 0 then
						fy, fz, hy, hz = q.y, q.feet_z + r, q.hand_y, q.hand_z
						if q.k_state == "dive" then
							dive_move(reach_state, q, kc)
						elseif q.k_state == "down" then
							down_move(reach_state, q, kc)
						end
					end
					if m == arrive - 1 and axis_gap(q, kc, y, z) <= touch then
						result = true -- (a ball that meets him just before his plane)
						break
					end
					if m == arrive then
						-- his body as it is when the ball crosses, part way through
						-- the tick (the contact sweep moves him as a straight line
						-- through the tick)
						local cfy, cfz = fy + (q.y - fy) * f, fz + (q.feet_z + r - fz) * f
						local chy, chz = hy + (q.hand_y - hy) * f, hz + (q.hand_z - hz) * f
						if arrive == 0 then
							cfy, cfz, chy, chz = q.y, q.feet_z + r, q.hand_y, q.hand_z
						end
						result = segment_gap(cfy, cfz, chy, chz, y, z) <= touch
					end
				end
			end
			break
		elseif act == "step" then
			move_toward(reach_state, q, kc, q.x, y)
		else
			brake(reach_state, q, kc)
		end
		left = left - 1
	end
	q.attrs = nil
	reach_state.cfg = nil
	return result
end

-- Direction (1..8) he wants to throw the ball: toward his throw target.
local function throw_dir(p, g)
	local dir = trig.snap8(p.k_throw_x - p.x, p.k_throw_y - p.y, 0)
	if dir == 0 then
		dir = (g.side > 0) and 5 or 1 -- straight up the pitch
	end
	return dir
end

-- How clear a throw along direction dir at ground speed vh is of the other
-- team's outfield players over its first `range` metres: the smallest gap in
-- metres (surface to surface) any of them could close to with the ball if he
-- ran flat out to cut it off from the moment of release, less the daylight
-- the keeper wants. Zero or less = blocked. math.huge = there is nobody.
--
-- For one player at `a` along the throw (measured from the point of release)
-- and `l` off its line, with k = his top speed / vh: when the ball is s along
-- its line he can be k * s from where he started, and the keeper wants
-- margin * s / range of daylight on top (nothing at his hands, where the
-- ball is at full speed and already leaving; the whole margin at the end of
-- the range, where drag and the first bounce have slowed it). With
-- K = k + margin / range the gap to spare is
--   gap(s) = sqrt((a - s)^2 + l^2) - K * s - (body radius + ball radius).
-- This is convex in s. For K < 1 its minimum is where he runs to meet the
-- ball further along, at s = a + K * l / sqrt(1 - K * K); for a throw no
-- faster than he runs it only gets smaller, so the end of the range decides.
local function lane_clearance(state, p, dir, vh, range, margin)
	local cfg = state.cfg
	local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
	local body = pos(cfg.player.body_radius) + pos(cfg.ball.radius)
	-- where the ball leaves his hands (see hold)
	local kr = body_radius(cfg.keeper)
	local x0, y0 = p.x + fx * kr, p.y + fy * kr
	local clear = huge
	local players = state.players
	for i = 1, #players do
		local o = players[i]
		if o.role == "outfield" and o.team ~= p.team and not o.out then -- (out: match/sim/hide.lua)
			local rx, ry = o.x - x0, o.y - y0
			local a = rx * fx + ry * fy
			local l = fx * ry - fy * rx
			if l < 0 then
				l = -l
			end
			local k = player.top_speed(cfg, o) / vh + margin / range
			local s = range
			local w = 1 - k * k
			if w > 1e-9 then
				s = a + k * l / sqrt(w)
				if not (s < range) then
					s = range
				elseif s < 0 then
					s = 0
				end
			end
			local da = a - s
			local c = sqrt(da * da + l * l) - k * s - body
			if c < clear then
				clear = c
			end
		end
	end
	return clear
end

-- Turns away from the wanted direction, nearest first (45 degree steps).
local THROW_TURNS = { 0, 1, -1, 2, -2, 3, -3, 4 }

-- Direction (1..8) to throw along: the clear direction nearest to `want`
-- (see hold in the header), or 0 when every direction is blocked.
local function clear_throw_dir(state, p, kc, g, want, vh)
	local range = kc.throw_clear_range
	if not (range > 0) or range == huge or not (vh > 0) then
		return want -- check switched off, or a throw that goes nowhere
	end
	local margin = pos(kc.throw_clear_margin)
	local best, best_clear, best_turn = 0, 0, 0
	for i = 1, #THROW_TURNS do
		local turn = THROW_TURNS[i]
		local size = turn
		if size < 0 then
			size = -size
		end
		if best ~= 0 and size > best_turn then
			break -- a nearer direction is clear
		end
		local dir = trig.turn(want, turn)
		-- the wanted direction itself, or one that does not head back toward
		-- his own goal line
		if turn == 0 or g.side * trig.DIR_X[dir] <= 0 then
			local c = lane_clearance(state, p, dir, vh, range, margin)
			if c > 0 and (best == 0 or c > best_clear) then
				best, best_clear, best_turn = dir, c, size
			end
		end
	end
	return best
end

local function face(p, dir)
	if dir >= 1 and dir <= 8 then
		p.dir = dir
		p.fx, p.fy = trig.DIR_X[dir], trig.DIR_Y[dir]
	end
end

-- THE GOAL KICK IS OFF THE GROUND (see the header): is keeper p taking his
-- goal kick with the ball on the grass at his feet?
local function on_ground(state, p)
	local fx = state.fixture
	if fx == nil or fx.goal_kick ~= p.id then
		return false
	end
	local v = state.cfg.fixture.goal_kick_ground
	return type(v) == "number" and v >= 1
end

-- How high he has the ball: in his hands, or on the grass at a goal kick.
local function carry_z(state, p, kc)
	if on_ground(state, p) then
		return 0
	end
	return pos(kc.carry_height)
end

-- Turn him to direction d (1..8), the ball going along the unit way (ux,
-- uy). In his hands the ball turns with him; at a goal kick off the ground
-- the ball stays on its spot and he steps round it.
local function turn(state, p, kc, d, ux, uy)
	if d < 1 or d > 8 then
		return
	end
	if not on_ground(state, p) then
		face(p, d)
		return
	end
	local r = body_radius(kc)
	local bx, by = p.x + p.fx * r, p.y + p.fy * r
	face(p, d)
	p.x, p.y = bx - ux * r, by - uy * r
	stand(p, kc)
end

-- The "throw" event of a ball that has just left his hands.
local function thrown(state, p, dir, speed)
	local b = state.ball
	local e = events.emit(state, "throw")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = dir
	e.speed = speed
	return e
end

-- THE KEEPER'S BALL IS YOURS (see the header): the controller whose stick
-- and button are keeper p's while he holds the ball, or nil.
local function yours(state, p)
	local control = state.control
	if control == nil then
		return nil
	end
	for c = 1, #control do
		local ctl = control[c]
		if ctl.team == p.team and ctl.kp == 1 then
			return ctl
		end
	end
	return nil
end

-- One tick of a hold under a person (ctl): the stick turns him, a tap
-- throws it to the team-mate that way, a hold kicks it out of his hands.
local function hold_yours(state, p, kc, g, ctl)
	local b = state.ball
	if ctl.kp_set == 0 then
		ctl.kp_set = 1
		local up = (g.side > 0) and 5 or 1
		turn(state, p, kc, up, trig.DIR_X[up], trig.DIR_Y[up]) -- he starts facing straight up the pitch
	end
	local kd = ctl.kp_dir -- (0, no stick: he stays as he is)
	if kd >= 1 and kd <= 8 and kd ~= p.dir then
		turn(state, p, kc, kd, trig.DIR_X[kd], trig.DIR_Y[kd])
	end
	local cmd = ctl.kp_cmd
	if cmd == 0 then
		return
	end
	ctl.kp_cmd = 0
	local r = body_radius(kc)
	local z0 = carry_z(state, p, kc) -- (a goal kick: off the grass)
	p.k_state = "set"
	p.k_ticks = 0
	p.touch_cooldown = whole(kc.throw_cooldown_ticks, 0)
	if cmd == 2 then
		-- the hold: kicked out of his hands along his facing, to nobody
		b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
		b.z = z0
		b.held_by = 0
		local speed = kick.punt_from_hands(state, p)
		thrown(state, p, p.dir, speed).punt = true
		return
	end
	if cmd == 3 then
		-- Triangle: the high through ball kicked out of his hands, for the
		-- runner that way (nobody: straight along his facing)
		b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
		b.z = z0
		b.held_by = 0
		local q, v = through.from_hands(state, p)
		local e = thrown(state, p, p.dir, v)
		e.punt = true
		e.through = true
		e.lofted = true
		e.to = q and q.id or 0
		return
	end
	-- the tap: to the team-mate that way (a goal kick: the pass along the grass)
	local ground = on_ground(state, p)
	local q, ux, uy, vh, vz, low
	if ground then
		q, ux, uy, vh, vz = seek.from_spot(state, kick, p, p.fx, p.fy)
	else
		q, ux, uy, vh, vz, low = keeper_throw.to(state, p, g.side, r, z0, p.fx, p.fy)
	end
	if q ~= nil then
		turn(state, p, kc, trig.snap8(ux, uy, 0), ux, uy)
		b.x, b.y = p.x + ux * r, p.y + uy * r
		b.z = z0
		if low then
			b.z = 0 -- (THE SHARP THROW, plan 79: bowled out along the grass)
		end
		b.held_by = 0
		ball.launch(b, ux * vh, uy * vh, vz, 0, p.id)
		thrown(state, p, p.dir, sqrt(vh * vh + vz * vz)).to = q.id
		return
	end
	if ground and vh ~= nil then
		-- a goal kick with nobody that way: the pass into space along his facing
		b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
		b.z = z0
		b.held_by = 0
		ball.launch(b, p.fx * vh, p.fy * vh, vz, 0, p.id)
		thrown(state, p, p.dir, sqrt(vh * vh + vz * vz))
		return
	end
	-- nobody that way: the plain throw along his facing
	local speed = pos(kc.throw_speed)
	local loft = clamp(kc.throw_loft, 0, kick.loft_max(state.cfg))
	b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
	b.z = z0
	b.held_by = 0
	ball.launch(b, p.fx * speed * sqrt(1 - loft * loft), p.fy * speed * sqrt(1 - loft * loft), speed * loft, 0, p.id)
	thrown(state, p, p.dir, speed)
end

local function hold(state, p, kc, g)
	local b = state.ball
	brake(state, p, kc)
	local ctl = yours(state, p)
	if ctl ~= nil then
		hold_yours(state, p, kc, g, ctl)
		return
	end
	local dir = throw_dir(p, g)
	if dir ~= p.dir then
		turn(state, p, kc, dir, trig.DIR_X[dir], trig.DIR_Y[dir])
	end
	if p.k_ticks > 0 then
		p.k_ticks = p.k_ticks - 1
	end
	if p.k_ticks > 0 then
		return
	end
	p.k_ticks = 0
	local grounded = on_ground(state, p)
	if grounded then
		-- THE GOAL KICK IS OFF THE GROUND: the pass along the grass to the
		-- team-mate the way he faces (toward his free man, one of the 8)
		local q, ux, uy, vh, vz = seek.from_spot(state, kick, p, p.fx, p.fy)
		if q ~= nil then
			local r = body_radius(kc)
			turn(state, p, kc, trig.snap8(ux, uy, 0), ux, uy)
			p.k_state = "set"
			b.x, b.y = p.x + ux * r, p.y + uy * r
			b.z = 0
			b.held_by = 0
			ball.launch(b, ux * vh, uy * vh, vz, 0, p.id)
			p.touch_cooldown = whole(kc.throw_cooldown_ticks, 0)
			thrown(state, p, p.dir, sqrt(vh * vh + vz * vz)).to = q.id
			return
		end
	end
	-- Team match (fixture.keeper_throw_to_man 1): to a team-mate who will
	-- get it first, if there is one (keeper_throw.lua).
	local fc = state.cfg.fixture
	if not grounded and fc ~= nil and fc.keeper_throw_to_man ~= nil and fc.keeper_throw_to_man > 0 then
		local r = body_radius(kc)
		local z0 = pos(kc.carry_height)
		local q, ux, uy, vh, vz, low = keeper_throw.pick(state, p, g.side, r, z0)
		if q ~= nil then
			local d = trig.snap8(ux, uy, 0)
			turn(state, p, kc, d, ux, uy)
			p.k_state = "set"
			b.x, b.y = p.x + ux * r, p.y + uy * r
			b.z = z0
			if low then
				b.z = 0 -- (THE SHARP THROW, plan 79: bowled out along the grass)
			end
			b.held_by = 0
			ball.launch(b, ux * vh, uy * vh, vz, 0, p.id)
			p.touch_cooldown = whole(kc.throw_cooldown_ticks, 0)
			local e = events.emit(state, "throw")
			e.player = p.id
			e.x, e.y, e.z = b.x, b.y, b.z
			e.dir = d
			e.speed = sqrt(vh * vh + vz * vz)
			e.to = q.id
			return
		end
	end
	if grounded then
		-- THE GOAL KICK IS OFF THE GROUND, nobody that way to pass to: kicked
		-- long, the way he faces (toward his free team-mate, one of the 8)
		local r = body_radius(kc)
		p.k_state = "set"
		b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
		b.z = 0
		b.held_by = 0
		p.touch_cooldown = whole(kc.throw_cooldown_ticks, 0)
		local sp = kick.punt_from_hands(state, p)
		kick.cancel_aftertouch(b) -- nobody's stick bends it
		thrown(state, p, p.dir, sp).punt = true
		return
	end
	local speed = pos(kc.throw_speed)
	local loft = clamp(kc.throw_loft, 0, kick.loft_max(state.cfg))
	local vh = speed * sqrt(1 - loft * loft)
	-- Never into an opponent: the nearest clear direction, or keep hold of it.
	dir = clear_throw_dir(state, p, kc, g, dir, vh)
	if dir == 0 then
		return
	end
	face(p, dir)
	-- Throw it out: from here it is a free ball again.
	p.k_state = "set"
	local r = body_radius(kc)
	b.x, b.y = p.x + p.fx * r, p.y + p.fy * r
	b.z = pos(kc.carry_height)
	b.held_by = 0
	ball.launch(b, p.fx * vh, p.fy * vh, speed * loft, 0, p.id)
	p.touch_cooldown = whole(kc.throw_cooldown_ticks, 0)
	local e = events.emit(state, "throw")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.dir = dir
	e.speed = speed
end

----------------------------------------------------------------------------
-- Contact with the ball
----------------------------------------------------------------------------

-- He holds it.
local function catch(state, p, kc, b, speed_in)
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil -- (he got to it: plan 79's BEATEN is over)
	b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
	b.held_by = p.id
	p.k_in, p.k_in_mode = nil, nil -- (INTO HIS HANDS: brought there from where it met him, below)
	if p.k_state == "set" then
		p.k_state = "hold"
		p.k_ticks = whole(kc.hold_ticks, 1)
	end
	local e = events.emit(state, "catch")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.speed = speed_in
end

-- It bounces off him. (ux, uy, uz) is the velocity of the point of his body
-- it met, (wx, wy, wz) the ball's velocity relative to it, wn < 0 the closing
-- part of that along the contact normal n. (ox, oy) is level and points out
-- of his goal: the way a parry turned down from too steep goes when it has no
-- line of its own across the pitch.
--
-- Only parry_hand_share of his hands' (or body's) upward movement goes into
-- the ball: a jumping keeper's rising hands do not lift a shot the way a bat
-- would (his movement along the ground still pushes it, so a diving parry is
-- still palmed on toward the side he dived). A ball leaving steeper than
-- parry_max_loft (the upward share of its speed) is turned down to it: a shot
-- faster than `limit` (his never speed there: the hardest he could ever
-- have held it, see SAVES) keeps its speed and comes back out instead of
-- ballooning up and hanging in the air, a softer ball just rises less (plan
-- 06). Both at 1: the plain bounce off a moving body. A hard shot turned
-- down keeps its own line across the pitch, except the part of that line
-- that runs on into his goal, which is turned back out: a ball skimming up
-- off the top of his hands must not be flattened into the net behind him
-- (plan 18; a glancing touch that is not too steep still carries on).
local function parry(state, p, kc, b, speed_in, nx, ny, nz, ux, uy, uz, wx, wy, wz, wn, ox, oy, limit, back, g)
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil -- (he got to it: plan 79's BEATEN is over)
	local keep = 1 - clamp(kc.parry_friction, 0, 1)
	local bounce = clamp(kc.parry_restitution, 0, 1)
	local hand = clamp(kc.parry_hand_share, 0, 1)
	local tx, ty, tz = wx - wn * nx, wy - wn * ny, wz - wn * nz
	if uz > 0 then
		uz = uz * hand
	end
	local vx = ux + tx * keep - bounce * wn * nx
	local vy = uy + ty * keep - bounce * wn * ny
	local vz = uz + tz * keep - bounce * wn * nz
	local loft = clamp(kc.parry_max_loft, 0, 1)
	local level = sqrt(vx * vx + vy * vy)
	local speed = sqrt(level * level + vz * vz)
	if loft < 1 and vz > loft * speed and speed > 1e-9 then
		if speed_in > limit then
			-- a shot too hard to hold: turned down to that slope, keeping its
			-- speed, along its own line (straight out of the goal if it has none).
			-- A line that runs on into his goal is turned back out first (the
			-- part of it along the pitch; what it has across stays): the speed
			-- he takes off its rise must not carry it on over the line. A ball
			-- skimming up off the top of his hands is palmed back out, not
			-- flattened into the net behind him.
			local across = sqrt(1 - loft * loft) * speed
			if level > 1e-9 then
				local on = vx * ox + vy * oy
				if on < 0 then
					vx, vy = vx - 2 * on * ox, vy - 2 * on * oy
				end
				vx, vy = vx * across / level, vy * across / level
			else
				vx, vy = ox * across, oy * across
			end
			vz = loft * speed
		else
			-- a soft ball (one dropped on him as he lies there, say): the rise is
			-- taken down to that slope over its pace across, so it settles
			vz = level * loft / sqrt(1 - loft * loft)
		end
	end
	-- small seeded scatter: turn it a little about the vertical
	local tan = kc.parry_scatter * rng.tri(state.rng)
	local c = 1 / sqrt(1 + tan * tan)
	local sn = tan * c
	vx, vy = vx * c - vy * sn, vx * sn + vy * c
	if not (finite(vx) and finite(vy) and finite(vz)) then
		vx, vy, vz = 0, 0, 0
	end
	-- PUSHED WIDE (the owner, 12 Dec 2026: "they need to push more of the saves they don't
	-- hold away from goal. too many just drop in the centre of the goal and give the
	-- opposition a tap in. real keepers either catch or try and push the ball wide and out of
	-- danger"; off him as off a wall, 88 in a hundred of them came to rest in front of his
	-- goal). He pushes it toward the side of his goal it is on (in the middle, the way it
	-- was going across, or the way he dived), parry_wide_angle off straight out: his share
	-- of the way there is his handling's (parry_wide_1 to _10), and it goes at least
	-- parry_wide_speed along the ground. ROUND THE POST: one he meets so near a post that,
	-- pushed parry_round_angle off straight out (back over his line), it passes outside
	-- the post with room to spare, goes round it, for a corner. Not a ball that came off
	-- the back of him, nor a soft one (under parry_wide_from: one dropping back onto him
	-- as he lies there is no shot to push away).
	local wide = (back or speed_in < (kc.parry_wide_from or 0)) and 0 or clamp(attrs.rated(state.cfg, p.attrs, "handling", kc.parry_wide_1 or 0, kc.parry_wide_10 or 0), 0, 1)
	if wide > 0 then
		local s = b.y > 0.25 and 1 or (b.y < -0.25 and -1 or 0)
		if s == 0 then
			s = (b.vy > 0.5 and 1) or (b.vy < -0.5 and -1) or ((p.k_vy or 0) < 0 and -1) or 1
		end
		local ax, ay = -oy, ox -- (across his goal, toward that side)
		if ay * s < 0 then
			ax, ay = -ax, -ay
		end
		local angle = kc.parry_wide_angle or 60
		local round = kc.parry_round_angle or 0
		if round > 90 and g then
			local geom = state.geom
			local ahead = (b.x - g.line_x) * ox + b.y * oy -- (how far in front of his line it is)
			local rs, rc = trig.sincos_deg(round)
			local over = abs(b.y) + (ahead > 0 and ahead or 0) * rs / -rc -- (how far across it is as it crosses his line)
			if rc < 0 and over > geom.post_y + geom.post_radius + state.cfg.ball.radius + (kc.parry_round_room or 0) then
				angle = round
			end
		end
		local sn, cs = trig.sincos_deg(angle)
		local dx, dy = ox * cs + ax * sn, oy * cs + ay * sn
		local level = sqrt(vx * vx + vy * vy)
		local hx, hy = dx, dy
		if level > 1e-9 then
			hx, hy = (1 - wide) * vx / level + wide * dx, (1 - wide) * vy / level + wide * dy
		end
		local hl = sqrt(hx * hx + hy * hy)
		if hl < 1e-9 then
			hx, hy, hl = dx, dy, 1
		end
		hx, hy = hx / hl, hy / hl
		if angle <= 90 and hx * ox + hy * oy < 0.1 then
			hx, hy = dx, dy -- (never back toward his goal, but round the post)
		end
		local pace = math.max(level, kc.parry_wide_speed or 0)
		vx, vy = hx * pace, hy * pace
	end
	-- A SPEED LIMIT on what comes off him, the way it was going: he takes
	-- the sting out of the hard ones, and the rest are as they were (the
	-- owner, 28 Nov 2026: "The ball should never bounce like that off the
	-- keeper ... we should put a speed limit on it / rather than blanket
	-- reducing for all"). 0 = no limit.
	local most = kc.parry_max_speed
	if most > 0 and most < huge then
		local s2 = vx * vx + vy * vy + vz * vz
		if s2 > most * most then
			local k = most / sqrt(s2)
			vx, vy, vz = vx * k, vy * k, vz * k
		end
	end
	b.vx, b.vy, b.vz = vx, vy, vz
	b.spin = 0
	local e = events.emit(state, "save")
	e.player = p.id
	e.x, e.y, e.z = b.x, b.y, b.z
	e.speed = speed_in
	e.out = sqrt(vx * vx + vy * vy + vz * vz)
	return e
end

-- The velocity of the point of his body the ball met, (ux, uy, uz), with
-- its part against his body's middle held to keeper.swing_speed: a hand
-- whipping round in a dive never meets the ball faster than a hand can move,
-- for the catch odds or the parry. His middle moves at (0, k_vy, k_vz) in
-- the air and sliding on the grass; otherwise (standing, crouching, on his
-- feet after a jump) with his feet, (fx, fy, fz).
local function capped_swing(p, kc, ux, uy, uz, fx, fy, fz)
	local swing = kc.swing_speed
	if not (swing > 0) or swing == huge then
		return ux, uy, uz -- no limit
	end
	local mx, my, mz = fx, fy, fz
	if (p.k_state == "dive" and p.k_phase == 2) or (p.k_state == "down" and p.k_phase == 3) then
		mx, my, mz = 0, p.k_vy, p.k_vz
	end
	local rx, ry, rz = ux - mx, uy - my, uz - mz
	local rl = sqrt(rx * rx + ry * ry + rz * rz)
	if rl > swing then
		local k = swing / rl
		return mx + rx * k, my + ry * k, mz + rz * k
	end
	return ux, uy, uz
end
-- Sweep the ball's path over this tick against the capsule as it moved from
-- its previous pose (the arguments) to the current one. On the first sample
-- where the ball is moving into him: catch, parry or (his own ball, softly)
-- block. The goal frame has priority: see SAVES in the header.
local function contact(state, p, kc, g, ax0, ay0, fz0, hx0, hy0, hz0, body_only)
	local b = state.ball
	if b.held_by ~= 0 or b.in_goal ~= 0 then
		return
	end
	if (state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0) then
		return -- out of play, its restart waiting (fixture.lua THE BALL RUNS ON)
	end
	if b.chip_s == chip.FOOLED and b.chip_k == p.id and b.fly_n > 0 then
		return -- THE CHIP: fooled, he has gone down under it; it climbs over him
	end
	local cfg = state.cfg
	local geom = state.geom
	local dt = state.dt
	local r = cfg.ball.radius
	local kr = body_radius(kc)
	local rr = kr + r
	local az0 = fz0 + kr
	local ax1, ay1, az1 = p.x, p.y, p.feet_z + kr
	local hx1, hy1, hz1 = p.hand_x, p.hand_y, p.hand_z
	local cx0, cy0, cz0 = b.x, b.y, b.z + r
	local mx, my, mz = b.vx * dt, b.vy * dt, b.vz * dt
	local ball_move = sqrt(mx * mx + my * my + mz * mz)
	local dax, day, daz = ax1 - ax0, ay1 - ay0, az1 - az0
	local dhx, dhy, dhz = hx1 - hx0, hy1 - hy0, hz1 - hz0
	local body_move = sqrt(dax * dax + day * day + daz * daz) + sqrt(dhx * dhx + dhy * dhy + dhz * dhz)

	-- out of range for anything to happen this tick? (BROAD_PAD is only slack
	-- on this cheap early-out test)
	local far = pos(kc.stand_height) + rr + ball_move + body_move + BROAD_PAD
	local ex, ey = cx0 - ax1, cy0 - ay1
	if not (ex * ex + ey * ey <= far * far) then
		return
	end

	-- Samples no further apart than sweep_step, and never more than half the
	-- contact radius: the first sample inside him is then always on the near
	-- side of his axis, where the ball is still moving into him.
	local piece = kc.sweep_step
	if not (piece <= 0.5 * rr) then
		piece = 0.5 * rr
	end
	if not (piece > 0.01) then
		piece = 0.01
	end
	local n = ceil((ball_move + body_move) / piece)
	if n < 1 then
		n = 1
	elseif n > MAX_SAMPLES then
		n = MAX_SAMPLES
	end

	-- The goal frame near the ball, and whether the ball starts clear of the
	-- woodwork (a ball already resting against a post may be picked up).
	local fg = geom.goals[pitch.goal_index(cx0)]
	local wood = r + geom.post_radius
	local wood_first = not pitch.touches_frame(geom, fg, cx0, cy0, cz0, wood)

	for i = 0, n do
		local s = i / n
		local cx, cy, cz = cx0 + mx * s, cy0 + my * s, cz0 + mz * s
		if cz < r then
			cz = r -- the grass is in the way
		end
		if i > 0 and ((wood_first and pitch.touches_frame(geom, fg, cx, cy, cz, wood)) or pitch.net_between(geom, fg, cx0, cy0, cz0, cx, cy, cz)) then
			return -- the frame or the net gets the ball before he does
		end
		local ax, ay, az = ax0 + dax * s, ay0 + day * s, az0 + daz * s
		local sx, sy, sz = (hx0 + dhx * s) - ax, (hy0 + dhy * s) - ay, (hz0 + dhz * s) - az
		-- nearest point of the segment feet -> hands to the ball's centre
		local ss = sx * sx + sy * sy + sz * sz
		local t = 0
		if ss > 1e-12 then
			t = clamp(((cx - ax) * sx + (cy - ay) * sy + (cz - az) * sz) / ss, 0, 1)
		end
		local qx, qy, qz = ax + sx * t, ay + sy * t, az + sz * t
		local nx, ny, nz = cx - qx, cy - qy, cz - qz
		local d2 = nx * nx + ny * ny + nz * nz
		if d2 < rr * rr then
			-- velocity of that point of his body, and of the ball relative to it
			local ux = (dax + (dhx - dax) * t) / dt
			local uy = (day + (dhy - day) * t) / dt
			local uz = (daz + (dhz - daz) * t) / dt
			local wx, wy, wz = b.vx - ux, b.vy - uy, b.vz - uz
			local rel = sqrt(wx * wx + wy * wy + wz * wz)
			if nz < 0 and cz <= 2 * r then
				-- A ball on the grass meets him below his middle. He reaches
				-- down to the grass, so he is a wall to it: the push is level,
				-- not down into the turf.
				nz = 0
				qz = cz
				d2 = nx * nx + ny * ny
			end
			if d2 > 1e-12 then
				local d = sqrt(d2)
				nx, ny, nz = nx / d, ny / d, nz / d
			elseif rel > 1e-9 then
				nx, ny, nz = -wx / rel, -wy / rel, -wz / rel
			else
				nx, ny, nz = -g.side, 0, 0
			end
			local wn = wx * nx + wy * ny + wz * nz
			if wn < 0 then
				-- (whether they meet is the bodies' real movement; how hard,
				-- for the odds and the parry, is with his body's point held to
				-- keeper.swing_speed against his middle: capped_swing)
				ux, uy, uz = capped_swing(p, kc, ux, uy, uz, dax / dt, day / dt, daz / dt)
				wx, wy, wz = b.vx - ux, b.vy - uy, b.vz - uz
				rel = sqrt(wx * wx + wy * wy + wz * wz)
				wn = wx * nx + wy * ny + wz * nz
				if wn > -1e-9 then
					wn = -1e-9 -- (met by a part of him that is quicker than a hand: no bounce off it)
				end
				-- where the ball is when it rests against him
				local px, py, pz = qx + nx * rr, qy + ny * rr, qz + nz * rr
				if pitch.net_between(geom, fg, qx, qy, qz, px, py, pz) or pitch.wood_between(geom, fg, qx, qy, qz, px, py, pz) then
					return -- the netting or the woodwork is between him and the ball
				end
				if body_only then
					-- OUT OF HIS AREA (see the header): no hands. It comes off
					-- his body as off any man's (dribble.lua BODY CONTACT:
					-- dribble.body_restitution, body_friction), with no draw
					-- and no scatter
					if b.owner ~= 0 then
						dribble.release(state, "contact")
					end
					local dc = cfg.dribble
					local keep = clamp(1 - dc.body_friction, 0, 1)
					local bounce = clamp(dc.body_restitution, 0, 1)
					local tx, ty, tz = wx - wn * nx, wy - wn * ny, wz - wn * nz
					b.x, b.y = px, py
					b.z = pz - r
					if b.z < 0 then
						b.z = 0
					end
					b.vx = ux + tx * keep - bounce * wn * nx
					b.vy = uy + ty * keep - bounce * wn * ny
					b.vz = uz + tz * keep - bounce * wn * nz
					ball.played(b, p.id)
					kick.cancel_aftertouch(b)
					if -wn >= cfg.ball.contact_event_speed then
						local e = events.emit(state, "touch")
						e.player = p.id
						e.kind = "deflect"
						e.x, e.y, e.z = b.x, b.y, b.z
						e.speed = sqrt(b.vx * b.vx + b.vy * b.vy)
					end
					return
				end
				-- A ball still at an opponent's feet (he has not struck it) is
				-- always CLAIMED: it never comes off the keeper (the owner, 28
				-- Nov 2026: "if the player hasn't shot, the ball shouldn't fire
				-- off to the side, it should just be claimed by the keeper").
				local carried = false
				if b.owner ~= 0 then
					local o = state.players[b.owner]
					carried = o ~= nil and o.role == "outfield" and o.team ~= p.team
				end
				-- THE CHIP he has read (plan 67): he holds it, whatever its speed
				local read = b.chip_s == chip.READ and b.chip_k == p.id
				-- he has it now, whoever was carrying it
				dribble.release(state, "contact")
				if p.k_take == 1 then
					p.k_got = 1 -- his dive at feet got the ball (takes_man)
				end
				if p.k_owe ~= nil then
					p.k_owe = nil -- (plan 67: the judging waited, and he got the ball)
				end
				-- still the ball he has just parried or thrown himself?
				local own =p.touch_cooldown > 0 and b.last_touch == p.id and b.rebound == 0
				b.x, b.y = px, py
				b.z = pz - r
				if b.z < 0 then
					b.z = 0
				end
				if own and -wn < cfg.ball.contact_event_speed then
					-- his own ball settling against him: his body simply stops it
					b.vx, b.vy, b.vz = b.vx - wn * nx, b.vy - wn * ny, b.vz - wn * nz
					b.last_touch = p.id
					return
				end
				local speed_in = sqrt(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz)
				-- how far the hands are from where he took off, sideways, as a
				-- share of full stretch (standing or in a jump: none)
				local stretch = 0
				if (p.k_state == "dive" or p.k_state == "down") and p.k_jump ~= 1 and p.k_feet ~= 1 then -- (going down on a ball at feet is not a stretch)
					local ly = (hy0 + dhy * s) - p.k_oy
					if ly < 0 then
						ly = -ly
					end
					local full = kc.hold_stretch_full
					if full > 1e-9 and full ~= huge then
						stretch = clamp(ly / full, 0, 1)
					elseif ly > 0 then
						stretch = 1
					end
				end
				ball.played(b, p.id)
				kick.cancel_aftertouch(b)
				p.k_threat = 0
				if not own then
					p.touch_cooldown = whole(kc.contact_cooldown_ticks, 0)
				end
				-- CATCH OR PARRY: the odds of holding it fall in a straight
				-- line from his sure speed to his never speed (his handling,
				-- cut by his stretch). One seeded draw, and only when the
				-- odds are strictly between 0 and 1.
				local sure, never = hold_speeds(cfg, p.attrs, stretch)
				local chance = 0
				if rel <= sure then
					chance = 1
				elseif rel < never then
					chance = (never - rel) / (never - sure)
				end
				-- THE BACK OF HIM. A ball that meets the side of him toward
				-- his own goal, coming out from it (off a post, off the bar),
				-- is one he is not facing: it comes off him, never into his
				-- hands, and no draw is made (the owner, 28 Nov 2026: "He
				-- should never catch the ball if he is not facing it / and mid
				-- dive he should never turn"). Only on his feet, and only a
				-- slow one (keeper.back_hold_speed), does he turn and take it.
				local back = false
				if g.side * nx > 0 and g.side * wx < 0 and not carried and not own and not read then
					back = not (p.k_state == "set" and rel <= pos(kc.back_hold_speed))
				end
				local held = carried or (read and not own)
				if not own and not held and not back then
					if chance >= 1 then
						held = true
					elseif chance > 0 then
						held = rng.float(state.rng) < chance
					end
				end
				if held then
					catch(state, p, kc, b, speed_in)
				else
					local e = parry(state, p, kc, b, speed_in, nx, ny, nz, ux, uy, uz, wx, wy, wz, wn, -g.side, 0, never, back, g)
					if back then
						e.back = true -- (it came off the back of him: not a save he made)
					end
				end
				return
			end
		end
	end
end

----------------------------------------------------------------------------
-- He takes the man (plan 65)
----------------------------------------------------------------------------

local TOUCH_SLOP = 0.01 -- m: a body that contact.lua has pushed out against him rests exactly touching him, and still counts

-- Is (x, y) inside the penalty area in front of goal g?
local function in_area(geom, g, x, y)
	local hw = geom.penalty_area_half_width
	return g.side * x >= geom.penalty_area_x and y <= hw and y >= -hw
end

-- Does his body touch outfield player o's? Seen from above: o's circle
-- against the segment from his feet to his hands, keeper.body_radius thick.
local function touches(p, kc, cfg, o)
	local ax, ay = p.x, p.y
	local dx, dy = p.hand_x - ax, p.hand_y - ay
	local l2 = dx * dx + dy * dy
	local f = 0
	if l2 > 1e-12 then
		f = clamp(((o.x - ax) * dx + (o.y - ay) * dy) / l2, 0, 1)
	end
	local ex, ey = o.x - (ax + dx * f), o.y - (ay + dy * f)
	local reach = body_radius(kc) + pos(cfg.player.body_radius) + TOUCH_SLOP
	return ex * ex + ey * ey <= reach * reach
end

-- Man o goes down (see HE TAKES THE MAN): where he stands, lying the way
-- the keeper was travelling. He loses the ball if he had it, and whatever
-- he was doing with his feet is over.
local function floor_man(state, p, kc, g, o, backstop)
	local b = state.ball
	if b.owner == o.id then
		dribble.release(state, "contact")
	end
	o.run_lock = nil
	o.speed, o.vx, o.vy = 0, 0, 0
	o.move_dir = 0
	o.swing_ticks = 0
	o.chip_wait = nil -- (plan 67: his finish's wait for a second tap is over)
	o.watch_ticks = 0
	local dir = 3 -- (+y)
	if p.k_side < 0 then
		dir = 7 -- (-y)
	end
	o.floored = whole(kc.floor_ticks, 1)
	o.floor_dir = dir
	local area = in_area(state.geom, g, o.x, o.y)
	local e = events.emit(state, "floored")
	e.player = o.id
	e.by = p.id
	e.x, e.y = o.x, o.y
	e.dir = dir
	e.area = area
	if backstop then
		e.backstop = true -- (his body never touched the marked man: floored at the judging)
	end
	return area
end

-- Is man o, floored at goal g, a foul: inside its area (a penalty), or in
-- the team match anywhere a free kick is given (plan 69)?
local function foul(state, g, o, area)
	return area or free_kick.in_zone(state, g, o.x, o.y)
end

-- Is the ball still man `id`'s own kick on its way (THE JUDGING WAITS FOR
-- HIS KICK in the header): nobody else has touched it, it is moving, it has
-- not come back off anything, is in no goal and no hands, and is not over a
-- goal line or a touchline?
local function on_its_way(state, id)
	local b = state.ball
	if b.last_touch ~= id or b.rebound ~= 0 or b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 then
		return false
	end
	if b.vx == 0 and b.vy == 0 and b.vz == 0 then
		return false
	end
	local fx = state.fixture
	if fx ~= nil and fx.out_wait ~= nil and fx.out_wait > 0 then
		return false -- out already (fixture.lua THE BALL RUNS ON)
	end
	local geom = state.geom
	local r = state.cfg.ball.radius
	local g = geom.goals[pitch.goal_index(b.x)]
	if g ~= nil and g.side * b.x > g.plane + r then
		return false -- the whole ball over a goal line, and not in the goal
	end
	local half_line = geom.line_width * 0.5
	if not (half_line > 0) then
		half_line = 0
	end
	local ay = b.y
	if ay < 0 then
		ay = -ay
	end
	return not (ay > geom.half_width + half_line + r)
end

-- The foul of keeper p's judged dive at feet, waiting on the floored man's
-- kick (p.k_owe): the goal stands (no penalty), it waits on, or it is given
-- now (penalty.award).
local function owed(state, p)
	local id = p.k_owe
	if id == nil then
		return
	end
	local b = state.ball
	if b.in_goal ~= 0 and b.in_goal == p.k_goal then
		p.k_owe = nil -- in his goal: the goal stands, no penalty
		return
	end
	if on_its_way(state, id) then
		return -- his kick is still going: wait
	end
	p.k_owe = nil
	local o = state.players[id]
	local g = state.geom.goals[p.k_goal]
	if o ~= nil and o.id == id and state.cfg.free_kick ~= nil and not in_area(state.geom, g, o.x, o.y) then
		free_kick.award(state, p.k_goal, p.id, id, o.x, o.y) -- (outside the area: a free kick, plan 69)
		return
	end
	penalty.award(state, p.k_goal, p.id, id)
end

--- World step 7, right after ball.step: every keeper's foul that waits on
-- the floored man's kick (THE JUDGING WAITS FOR HIS KICK in the header) is
-- judged again, with the ball where it has now got to.
function M.after_ball(state)
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		if p.role == "keeper" and p.k_owe ~= nil then
			owed(state, p)
		end
	end
end

-- Each tick of his dive at feet, after his contact with the ball: floor
-- every opponent his body touches, and once his slide has stopped judge
-- the dive (see HE TAKES THE MAN in the header).
local function takes_man(state, p, kc, g)
	if p.k_take ~= 1 then
		return
	end
	local b = state.ball
	local up = p.k_state == "set" -- up on this tick, his slide not over: judged now
	if b.in_goal == p.k_goal then
		p.k_take = 2 -- in his goal first: the goal stands, no penalty
		if up then
			p.k_take, p.k_got, p.k_foul, p.k_man = nil, nil, nil, nil
		end
		return
	end
	local cfg = state.cfg
	local players = state.players
	for i = 1, #players do
		local o = players[i]
		if o.role == "outfield" and o.team ~= p.team and not o.out and (o.floored or 0) <= 0 and touches(p, kc, cfg, o) then
			if foul(state, g, o, floor_man(state, p, kc, g, o)) and p.k_foul == 0 then
				p.k_foul = o.id
			end
		end
	end
	if b.held_by == p.id then
		p.k_got = 1
	end
	local live = p.k_state == "dive" or (p.k_state == "down" and p.k_phase == 3 and (p.k_vy ~= 0 or p.k_vx ~= nil))
	if live then
		return
	end
	-- THE MARKED MAN ALWAYS GOES DOWN (the owner, 28 Nov 2026): if his
	-- body never touched him, he is floored now, wherever he is
	local o = players[p.k_man or 0]
	if o == nil or o.id ~= p.k_man then
		o = nil
		for i = 1, #players do
			if players[i].id == p.k_man then
				o = players[i]
				break
			end
		end
	end
	if o ~= nil and o.run_lock == p.id and (o.floored or 0) <= 0 and not o.out then
		if foul(state, g, o, floor_man(state, p, kc, g, o, true)) and p.k_foul == 0 then
			p.k_foul = o.id
		end
	end
	p.k_take = 2 -- landed and stopped (or up): judged, once
	if p.k_got ~= 1 and p.k_foul ~= 0 then
		-- given now, unless that man's own kick is still on its way (THE
		-- JUDGING WAITS FOR HIS KICK, plan 67)
		p.k_owe = p.k_foul
		owed(state, p)
	end
	if up then
		p.k_take, p.k_got, p.k_foul, p.k_man = nil, nil, nil, nil
	end
end

----------------------------------------------------------------------------
-- The penalty (plan 66, match/sim/penalty.lua THE KEEPER GUESSES)
----------------------------------------------------------------------------

-- Keeper p on his feet ("set") at a penalty at his goal. Held (penalty
-- "hold"): he stands where he was put and does nothing else. On the tick it
-- is struck (penalty "guess"): he goes the way he guesses at once, no read
-- and no reaction wait, to meet the ball as it crosses his plane (predict,
-- the real ball model: its time and height there), on that side's line of
-- the kick (penalty.aim_y) unless he guessed its own way (then exactly
-- where it crosses). A side guess is the sideways dive (begin_dive, no
-- spring), a centre guess his standing body, or for a ball over his
-- standing hands a jump straight up; the flight is the one that time asks
-- for, however hard (no leap-speed limit: his ratings do not cap it).
-- Returns true when the penalty has him this tick.
local function penalty_turn(state, p, kc, g)
	local what, guess, side = penalty.keeper(state, p)
	if what == nil then
		return false
	end
	brake(state, p, kc)
	if what ~= "guess" then
		return true
	end
	local reaches, iy, iz, ticks = predict(state, p, kc, g)
	if not reaches then
		return true
	end
	local n = floor(ticks)
	if n < 1 then
		n = 1
	end
	local ty = iy
	if guess ~= side then
		ty = penalty.aim_y(state, state.penalty, guess, p.x)
	end
	local cover = (body_radius(kc) + state.cfg.ball.radius) * clamp(kc.cover_fraction, 0, 1)
	local jump = guess == 0
	if jump and iz <= rest_hand_z(kc) + cover then
		return true -- the middle, low: his standing body
	end
	local uy, uz, Dy, Dz = leap_plan(kc, p.y, ty, iz, jump)
	local vy, vz = launch(Dy, Dz, n, state.dt, body_gravity(kc))
	begin_dive(p, kc, jump, ty, iz, n, uy, uz, vy, vz, 0)
	local e = events.emit(state, "dive")
	e.player = p.id
	e.x, e.y = p.x, p.y
	e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
	e.side = p.k_side
	if jump then
		e.jump = true
	end
	e.penalty = true
	e.guess = guess
	return true
end

----------------------------------------------------------------------------
-- The chip (plan 67: THE CHIP in the header)
----------------------------------------------------------------------------

-- The little state ball.step needs, to fly the chip's path on (its own, so
-- the shot read's copy is never disturbed; its ball is a fresh copy of the
-- real one for each look).
local path_scratch = { tick = 0, dt = 0, events = {}, ball = nil }
local PATH_X, PATH_Y, PATH_Z = {}, {}, {} -- the ball's place after each tick flown, 1..n (scratch)

-- The ball's path from where it is, tick by tick, until it reaches his goal
-- line, meets anything (the grass, the frame) or keeper.predict_ticks have
-- gone. Returns the ticks flown (PATH_X, PATH_Y hold it).
local function chip_path(state, kc, g)
	local b = state.ball
	local sb = ball.new() -- (a fresh copy every time: no dent of a net left from the last)
	path_scratch.ball = sb
	sb.x, sb.y, sb.z = b.x, b.y, b.z
	sb.vx, sb.vy, sb.vz = b.vx, b.vy, b.vz
	sb.spin = b.spin
	sb.lift = b.lift
	sb.fly_n, sb.fly_h, sb.fly_up, sb.fly_jump, sb.fly_hang = b.fly_n, b.fly_h, b.fly_up, b.fly_jump, b.fly_hang
	sb.fly_dn, sb.fly_drop = b.fly_dn, b.fly_drop -- (a free kick's dip, plan 69)
	sb.bend, sb.bend_i, sb.bend_n, sb.bend_late = b.bend, b.bend_i, b.bend_n, b.bend_late -- (and its bend)
	sb.last_touch, sb.rebound, sb.in_goal, sb.held_by, sb.owner = 0, 0, 0, 0, 0
	path_scratch.cfg = state.cfg
	path_scratch.geom = state.geom
	path_scratch.dt = state.dt
	path_scratch.tick = state.tick
	local line = state.geom.half_length
	local n = 0
	for i = 1, whole(kc.predict_ticks, 1) do
		events.clear(path_scratch)
		path_scratch.tick = state.tick + i
		if not ball.step(path_scratch) then
			break
		end
		n = i
		PATH_X[i], PATH_Y[i], PATH_Z[i] = sb.x, sb.y, sb.z
		if g.side * sb.x >= line or #path_scratch.events > 0 or sb.in_goal ~= 0 or not (g.side * sb.vx > 0) then
			break
		end
	end
	events.clear(path_scratch)
	path_scratch.cfg, path_scratch.geom = nil, nil
	return n
end

-- The "dive" event of a dive or jump at the chip.
local function chip_dive_event(state, p, feet)
	local e = events.emit(state, "dive")
	e.player = p.id
	e.x, e.y = p.x, p.y
	e.tx, e.ty, e.tz = p.k_tx, p.k_ty, p.k_tz
	e.side = p.k_side
	if p.k_jump == 1 then
		e.jump = true
	end
	if feet then
		e.feet = true
	end
	e.chip = true
end

-- FOOLED (THE CHIP in the header): he goes down now, sideways, as he goes
-- down at feet, his head toward the ball's line where it passes his plane.
local function chip_fooled(state, p, kc, g)
	local cfg = state.cfg
	local b = state.ball
	local ly = b.y
	if b.vx ~= 0 and g.side * (p.x - b.x) > 0 then
		ly = b.y + b.vy * (p.x - b.x) / b.vx -- where its line passes his plane
	end
	local side = 1
	if ly < p.y or (ly == p.y and p.y > 0) then
		side = -1 -- (level: the side of the middle of his goal)
	end
	local dist = (ly - p.y) * side
	local most = feet_side(kc)
	if dist > most then
		dist = most -- no further than his dive at feet goes
	end
	local n = feet_ticks(state, kc, leap_of(cfg, p.attrs))
	local vs, vz = feet_plan(state, kc, dist, n)
	clear_read(p)
	begin_dive(p, kc, false, p.y + side * dist, cfg.ball.radius, n, side, 0, side * vs, vz)
	p.k_side = side
	p.k_spring, p.k_phase = 0, 2 -- no wait: he is going down from this tick
	p.k_feet = 1 -- (the dive at feet's own motion; nobody is marked: no k_take)
	chip_dive_event(state, p, true)
end

-- READ (THE CHIP in the header), on his feet: he claims it where he stands
-- (the owner, 28 Nov 2026: "he walks backwards really quickly to claim it.
-- That looks very silly. He should instead jump up where he is to claim
-- it"). He keeps his depth: he steps only sideways, on his feet at his
-- coming-out pace, to where the ball's path crosses his plane, and there
-- stands for it, or jumps straight up, timed, when it will be over his
-- standing hands. The read chip is under-hit for this (kick.chip_read_top,
-- kick.lua), so the jump is a small one. A ball already past his plane is
-- not his.
local function chip_read(state, p, kc, g)
	local cfg = state.cfg
	local dt = state.dt
	local r = cfg.ball.radius
	local cover = (body_radius(kc) + r) * clamp(kc.cover_fraction, 0, 1)
	local rest_z = rest_hand_z(kc)
	local reach = rest_z + cover -- the highest the ball's middle is his, standing
	local top = pos(attrs.rated(cfg, p.attrs, "speed", kc.rush_speed_1, kc.rush_speed_10))
	local n = chip_path(state, kc, g)
	local ty, tz, found, ti = p.y, 0, false, 0
	local x0, y0, z0 = state.ball.x, state.ball.y, state.ball.z
	if g.side * (p.x - x0) > 0 then
		for i = 1, n do
			local qx, qy, qz = PATH_X[i], PATH_Y[i], PATH_Z[i]
			if g.side * (qx - p.x) >= 0 then
				local span = qx - x0
				local f = 1
				if span ~= 0 then
					f = clamp((p.x - x0) / span, 0, 1)
				end
				ty, tz, found, ti = y0 + (qy - y0) * f, z0 + (qz - z0) * f, true, i
				break
			end
			x0, y0, z0 = qx, qy, qz
		end
	end
	local ey = ty - p.y
	local d = ey
	if d < 0 then
		d = -d
	end
	if not found or d <= top * dt or d <= 0.5 * cover then
		if found and d <= top * dt then
			p.y = ty
		end
		p.vx, p.vy, p.speed = 0, 0, 0
		if found and tz + r > reach then
			-- there, and it will be over his standing hands: THE HOP. Straight
			-- up, his hands to the ball's middle as it gets to him, and at the
			-- top of the hop right then: he does not go on up with it (the
			-- owner, 28 Nov 2026: "the keeper seemed to jump ridiculously high
			-- to catch that chip"). He leaves the grass as late as his body's
			-- own fall would have him rise that far; with less time than that
			-- he gets up quicker, never higher.
			local h = tz + r - rest_z
			local G = body_gravity(kc)
			local nat = 2
			if G > 0 then
				nat = floor(sqrt(2 * h / G) / dt + 0.5)
			end
			if nat < 2 then
				nat = 2
			end
			if ti <= nat then
				local fn = ti
				if fn < 2 then
					fn = 2
				end
				local vz = 2 * h / ((fn - 1) * dt)
				begin_dive(p, kc, true, p.y, tz + r, fn, 0, 1, 0, vz, 0)
				p.k_g = vz / (fn * dt) -- (so he is at the top as it arrives)
				chip_dive_event(state, p, false)
				return
			end
		end
	else
		if d - top * dt * ti > 0.5 * cover then
			-- too far along his plane to step to in time: his sideways dive
			-- at it (his own, decide: when it is time to go), and he holds it
			local act, fn, jump, uy, uz, vy, vz = decide(cfg, kc, p.attrs, dt, p.y, ty, tz + r, ti, cover, rest_z, true)
			if act == "go" and not jump then
				begin_dive(p, kc, false, ty, tz + r, fn, uy, uz, vy, vz, 0)
				chip_dive_event(state, p, false)
				return
			end
		end
		local vy = top
		if ey < 0 then
			vy = -top
		end
		p.vx, p.vy, p.speed = 0, vy, top
		p.y = p.y + vy * dt
	end
	stand(p, kc)
end

-- Does the chip have keeper p this tick (THE CHIP in the header)? Fooled,
-- on its tick: he goes down. Read, while the ball is still that kick: on his
-- feet he does nothing but chip_read (in the air in his jump, or landing,
-- his own step runs). Returns true when it has moved him this tick.
local function chip_turn(state, p, kc, g)
	local b = state.ball
	local s = b.chip_s
	if (s ~= chip.FOOLED and s ~= chip.READ) or b.chip_k ~= p.id then
		return false
	end
	local o = state.players[b.chip_by]
	if o == nil or o.id ~= b.chip_by or not kick.still_his(state, o) then
		return false
	end
	if s == chip.FOOLED then
		if b.chip_t ~= state.tick then
			-- (his part is the one dive; the mark stays while it climbs:
			-- contact.) He stays down while the chip is still that kick, and
			-- for no less than a full-length dive's time down, whatever the
			-- little way he fell (the owner's note, 28 Nov 2026: "the keeper
			-- gets up far too quickly after it goes over him. He should stay
			-- down for longer"): beaten, he is not up again to save it.
			if p.k_state == "down" and p.k_phase == 3 then
				local least = whole(kc.rise_ticks, 0) + 1
				local full = getup_of(state.cfg, p.attrs) - p.k_n
				if full > least then
					least = full
				end
				if p.k_ticks < least then
					p.k_ticks = least
				end
			end
			return false
		end
		chip_fooled(state, p, kc, g)
		return true
	end
	if (p.k_state == "dive" and p.k_phase == 1) or (p.k_state == "down" and p.k_phase == 4) then
		-- gathered for a dive, or just down from a jump: on his feet, standing tall
		clear_dive(p)
		p.k_state = "set"
		p.k_ticks = 0
		stand(p, kc)
	end
	if p.k_state ~= "set" then
		return false
	end
	clear_read(p)
	chip_read(state, p, kc, g)
	return true
end

----------------------------------------------------------------------------
-- Step
----------------------------------------------------------------------------

-- OUT OF HIS AREA (plan 82 C; see the header): on his feet outside his
-- penalty area without the ball, he reads nothing and goes for nothing: he
-- runs straight to his place for the ball as it is now (guard_point, never
-- the slow ball he would claim; after a goal, his set position) at
-- keeper.out_run_speed from the first tick (none or 0: his feet speed),
-- slowing only to arrive at rest. k_back is set, so once back in his area
-- keeper.lua's own BACK TO HIS PLACE AT A RUN takes him on to it.
local function run_in(state, p, kc, g)
	local cfg = state.cfg
	p.k_threat = 0
	clear_read(p)
	p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
	local tx, ty
	local fx = state.fixture
	if fx ~= nil and (fx.goal_timer or 0) > 0 then
		tx, ty = g.line_x - g.side * cfg.fixture.keeper_depth, 0
	else
		tx, ty = guard_point(state, p, kc, g, true)
	end
	local run = kc.out_run_speed
	if type(run) ~= "number" or not (run > 0) or run == huge then
		run = nil
	end
	p.k_back = 1
	move_toward(state, p, kc, tx, ty, run)
end

--- World step for keeper p, run after the outfield players have played the
-- ball and before ball.step. Does nothing when cfg.keeper.active is 0.
function M.step(state, p)
	local cfg = state.cfg
	local kc = cfg.keeper
	local b = state.ball
	local g = state.geom.goals[p.k_goal]
	if not (kc.active > 0) or g == nil then
		-- switched off: he is not there for the ball. If that happens while
		-- he has it (or is mid-dive), he lets go and stands where he is.
		if p.k_state ~= "set" then
			if b.held_by == p.id then
				b.held_by = 0
			end
			M.place(state, p, p.x, p.y)
		end
		return
	end
	if back_pass.on(state, p) or back_pass.kicked_now(state, p) then
		-- HE PLAYS IT WITH HIS FEET (plan 82 B, match/sim/back_pass.lua): a
		-- ball a team-mate kicked to him is not his to handle. This tick he
		-- has been moved and has played the ball as an outfield man (world
		-- steps 4 and 5); here his body only stands where his feet are. No
		-- reading, no dive, no catch, no parry, no walk to a slow ball (and
		-- none on the tick it is kicked to him either).
		if p.k_state ~= "set" then
			p.k_state = "set"
			p.k_ticks = 0
			clear_dive(p)
		end
		clear_read(p)
		p.k_beat, p.k_beat_y, p.k_beat_z = nil, nil, nil
		p.k_back = nil
		stand(p, kc)
		return
	end
	p.k_fp, p.k_fd, p.k_ft = nil, nil, nil -- (the computer's kick with his feet, keeper_feet.lua: only while he plays it so)
	local dt = state.dt
	if p.touch_cooldown > 0 then
		p.touch_cooldown = p.touch_cooldown - 1
	end

	-- pose at the start of the tick, for the sweep
	local ax0, ay0, fz0 = p.x, p.y, p.feet_z
	local hx0, hy0, hz0 = p.hand_x, p.hand_y, p.hand_z

	if p.k_state == "hold" and b.held_by ~= p.id then
		p.k_state = "set" -- the ball was taken out of his hands (a respawn)
		p.k_ticks = 0
	end

	-- IS IT A SHOT (plan 79): how every ball not his own was struck, seen
	-- whatever he is doing (in the air or on the grass too)
	local ev = state.events
	for i = 1, #ev do
		local e = ev[i]
		if e.player ~= p.id and (e.type == "kick" or e.type == "throw" or (e.type == "touch" and e.kind == "deflect")) then
			local r = state.fixture ~= nil and state.fixture.restart or nil -- (a corner, throw-in or kick-off being taken: struck however, it is a ball in, not a shot)
			local ball_in = r ~= nil and (r.kind == "corner" or r.kind == "throw_in" or r.kind == "kick_off")
			p.k_shot = (e.type == "kick" and not ball_in and shot_kick(e)) and 1 or 0
		end
	end

	-- OUT OF HIS AREA (plan 82 C; see the header)
	local away = p.k_state ~= "hold" and b.held_by ~= p.id and not in_area(state.geom, g, p.x, p.y)

	local st = p.k_state
	if away and st == "set" then
		run_in(state, p, kc, g)
		st = "out"
	elseif chip_turn(state, p, kc, g) then
		st = "chip" -- (plan 67: the chip has him this tick)
	elseif st == "dive" then
		dive_move(state, p, kc)
	elseif st == "down" then
		down_move(state, p, kc)
	elseif st == "hold" then
		hold(state, p, kc, g)
	elseif b.held_by == p.id then
		-- back on his feet with the ball he caught in the dive
		p.k_state = "hold"
		p.k_ticks = whole(kc.hold_ticks, 1)
		brake(state, p, kc)
	elseif free_kick.holds(state, p) then
		brake(state, p, kc) -- (plan 69: a free kick at his goal, not yet struck or hidden from him by the wall: he stands where he was put)
	elseif not penalty_turn(state, p, kc, g) then -- (plan 66: a penalty at his goal has him)
		think(state, p, kc, g)
	end

	if st == "dive" or st == "down" then
		-- flying or lying: report how the feet actually moved
		p.vx, p.vy = (p.x - ax0) / dt, (p.y - ay0) / dt
		p.speed = sqrt(p.vx * p.vx + p.vy * p.vy)
		if p.k_state == "set" then
			p.vx, p.vy, p.speed = 0, 0, 0 -- just stood up
		end
	end

	contact(state, p, kc, g, ax0, ay0, fz0, hx0, hy0, hz0, away) -- (OUT OF HIS AREA: his body only)
	takes_man(state, p, kc, g) -- (plan 65: only in a dive at feet)

	if b.held_by == p.id then
		-- The one case where the ball follows a player: in the keeper's hands.
		local r = cfg.ball.radius
		local mode, tx, ty, tz
		if p.k_state == "hold" then
			local kr = body_radius(kc)
			mode = 1
			tx, ty = p.x + p.fx * kr, p.y + p.fy * kr
			tz = carry_z(state, p, kc)
		else
			mode = 2
			tx, ty = p.hand_x, p.hand_y
			tz = p.hand_z - r
		end
		-- INTO HIS HANDS (the owner, 12 Dec 2026, of the ball put in his hands in one tick
		-- wherever it met him: up to 1.3 m at once in a dive): it is brought there from
		-- where it met him, and from his hands to his chest as he gathers it in, over as
		-- many ticks as keep each one to keeper.take_step at most (keeper.take_ticks at
		-- the least), as his hands carry it on
		local step = kc.take_step or 0
		if step > 0 and p.k_in_mode ~= mode then
			local ox, oy, oz = b.x - tx, b.y - ty, b.z - tz
			local far = sqrt(ox * ox + oy * oy + oz * oz)
			local n = ceil(far / step - 1e-9)
			local least = whole(kc.take_ticks or 1, 1)
			if far > 1e-6 and n < least then
				n = least
			end
			p.k_in_mode, p.k_in, p.k_in_n = mode, n, n
			p.k_in_x, p.k_in_y, p.k_in_z = ox, oy, oz
		end
		if (p.k_in or 0) > 0 then
			p.k_in = p.k_in - 1
			local f = p.k_in / p.k_in_n
			tx, ty, tz = tx + p.k_in_x * f, ty + p.k_in_y * f, tz + p.k_in_z * f
		end
		b.x, b.y, b.z = tx, ty, tz
		if b.z < 0 then
			b.z = 0
		end
		b.vx, b.vy, b.vz, b.spin = 0, 0, 0, 0
	elseif st == "out" then
		-- OUT OF HIS AREA: facing the way he runs (one of the 8)
		if p.speed > 0 then
			face(p, trig.snap8(p.vx, p.vy, 0))
		end
	elseif p.k_state ~= "hold" then
		-- always facing the ball (one of the 8 directions)
		face(p, trig.snap8(b.x - p.x, b.y - p.y, 0))
	end

	if not (finite(p.x) and finite(p.y) and finite(p.hand_x) and finite(p.hand_y) and finite(p.hand_z) and finite(p.feet_z)) then
		-- cannot happen with sane tuning; never let it into the state
		local line = g.line_x - g.side * pos(kc.depth_min)
		if b.held_by == p.id then
			b.held_by = 0
		end
		M.place(state, p, line, 0)
	end
end

-- penalty.lua stands the keeper on his line at a penalty's set-up, and cannot
-- require this module (this module requires it): it is handed place() here.
penalty.keeper_place = M.place
free_kick.keeper_place = M.place

return M
