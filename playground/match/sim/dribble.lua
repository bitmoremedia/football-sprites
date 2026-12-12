-- match/sim/dribble.lua
-- Close control: a player OWNS the ball or he does not. Ownership is plain
-- sim state (state.ball.owner = his id, 0 = nobody) plus a few per-player
-- counters (ctl_* and turn_*, see player.lua). Everything is geometry and
-- timing: there is no randomness anywhere in this file.
--
-- The ball is still moved only by ball.lua. Owning it means his feet set its
-- VELOCITY; its position is never written here (the one exception is
-- dribble.sticky = 1, below). Lengths are in metres, measured from the
-- player's centre: "lead" is how far ahead of him the ball is along his
-- facing, the CARRY SPOT is the point carry_distance ahead of him.
--
-- GATHER. A free ball becomes his when it is within gather_radius of his
--   centre at ANY angle (ahead, beside, behind), its bottom no higher than
--   gather_height, whether he is standing or running. The zone is never
--   smaller than his body (body_radius + ball radius), whatever gather_radius
--   says: a ball he can gather never bounces off him instead. The path of
--   the ball relative to him inside the tick is swept, so a hard shot cannot
--   skip the zone. His foot meets it at the ENTRY POINT, where that path
--   comes into the zone: the ball travels on to there with the tick's first
--   settle step and is not stopped short of the zone where the tick happened
--   to find it. The speed the ball arrived with is thrown away. Not while
--   his touch_cooldown runs (the ball he has just kicked, lost or let go
--   of), not while a kick swing is open (his foot is busy), not through the
--   netting of a goal, and not on a tick when the ball is going to hit a
--   net, a wall or the middle of a post before it reaches the entry point
--   (what comes back off that is a new ball for the next tick).
-- SETTLE. The gathered ball travels to the carry spot in settle_ticks ticks:
--   each tick it is given the velocity that takes it 1/n of the remaining
--   way, n being the ticks left, so it arrives exactly on the last one
--   however he moves meanwhile.
-- CARRY. Running with the ball at the carry spot he plays a touch along his
--   facing, and from then on the ball is an ordinary rolling ball: it pulls
--   ahead, the grass slows it, he catches it up, and when it would drop back
--   inside carry_distance he plays the next touch. The touch speed is his own
--   speed plus, in essence, sqrt(2 * D * push): D is the ball's rolling
--   deceleration and push the distance left to the far end of the band
--   (carry_distance + push_distance), so the ball runs between the two ends
--   and never beyond. dribble.touch_speed is the exact sum (it allows for
--   the tick length). His running speed is never changed by having the ball.
--   The touch is exactly along his facing and the ball starts on his line,
--   so it stays on it.
-- TURN. He turns instantly (player.lua); the ball does not. On the tick his
--   facing changes the turn is KEPT if the lead the ball had along the old
--   facing is at most turn_reach_45 / _90 / _135 / _180 for the size of the
--   turn, scaled by his dribbling attribute (dribble.turn_reach). A kept turn
--   brings the ball round to the new carry spot in turn_drag_ticks (same
--   motion as a settle). A LOST turn lets go of the ball: it rolls on the
--   way it was going, and he is locked out. (Its speed is held to
--   dribble.loose_speed, as for every ball he loses or lets go of: a ball
--   that was still being brought round or settled is moving much faster than
--   he ever plays it, and must not fly off as if kicked.)
--   Turns add up: a turn made within turn_window_ticks of the one before (or
--   while the ball is still coming round from it) is judged together with it,
--   as ONE turn from the facing he had before the first, against the lead the
--   ball had then. Sweeping the stick 0-45-90-135-180 is a 180, not four 45s.
--   A turn from standing (ball dead at his feet) is always kept.
-- STOP. With the stick let go for more than stop_grace_ticks he has stopped:
--   release_on_stop = 1 lets go of the ball (it rolls on with the velocity it
--   had, he is locked out), 0 brings it to the carry spot and it stops with
--   him. A player who was not running (he gathered it standing, or has
--   stopped with it) holds the ball dead on the carry spot until the stick is
--   pushed. A player whom a wall, a net or a post is holding up is not
--   really running either: he holds it too. The carry spot never comes
--   nearer to a wall, to the netting or to a post of a goal than a ball's
--   width (it stops short along his facing, if need be right at his feet),
--   so holding it there is no contact and the ball stays his.
-- LOSING IT. Ownership also ends when he kicks it (kick.lua), a keeper
--   touches it (keeper.lua), it meets another player's body (below), a post,
--   the bar, a net or a wall (dribble.after_ball, from ball.rebound), it is
--   in a goal or in a keeper's hands, it is respawned (ball.place), or it is
--   further than lose_radius from him.
-- LOCKOUT. Losing or letting go of the ball sets his touch_cooldown to
--   regather_lockout_ticks (a kick sets it to kick.cooldown_ticks). Until it
--   has run out he gathers nothing, and the ball he last played is left alone
--   by his body too while it leaves him (ball.last_touch is him and
--   ball.rebound is 0).
-- STICKY. dribble.sticky = 1 is the same code with one switch: instead of a
--   velocity the ball is WRITTEN to the carry spot every tick (and given his
--   velocity), no turn is judged and stopping keeps it. It is never written
--   across the netting or onto the woodwork of a goal: that is a contact.
-- THE PROD (dribble.prod = 1, sticky only; this repo's, from the playground's
--   kicking: play/kick.lua). The sticky ball is not dead on the carry spot as
--   he runs: he prods it on. Once a stride, as the foot he kicks with comes
--   through (his stride passes dribble.prod_at: player.lua keeps it), the
--   ball is knocked prod_distance further ahead of the carry spot, quickly
--   away from him and slowly back, and he has caught it up by the next. The
--   touch is timed by his stride and not by the grass, so that a boot is
--   there to make it. It is still his all the while: nothing about who has
--   the ball changes, no turn loses it, and on a turn it is in front of him
--   the new way at once, as far on as it was. Not while a kick swing is
--   open: the touch he is on runs out and no new one is made. With the
--   stick let go the ball slows quicker than he does and has stopped on the
--   carry spot when he has. Held up by a wall or a net he makes no touch.
--   The ball is written where that puts it, as sticky writes it, and never
--   nearer a wall, the netting or a post than the carry spot may be.
--   0 = the ball is dead on the carry spot, as football-game ships it.
-- HE IS RUN ONTO IT (dribble.steer_radius, sticky only; this repo's. The
--   owner, 10 Dec 2026: "it seems a bit hard to run a player towards the
--   ball at the moment"; then, of a first go that brought the ball to him:
--   "I wonder actually if it's better to let the computer control my player
--   briefly and move them in line with the ball ... as if it's tweaking my
--   controls enough to get me on the ball, then handing back immediate
--   control once the player has possession"; and: "the ball should never
--   move of its own accord until under the control of a player ... this
--   auto moving the player to the ball is working well so make that happen
--   on the white circle too"; and: "this is working really nicely. 3m is
--   good"). For a PERSON's man (as KEEPIE-UPPIES, below), not the
--   computer's:
--   * THE BALL NEVER COMES TO HIM. He does not gather from gather_radius: a
--     free ball is his only at his feet (within carry_distance of his
--     centre, or his body), where running at it puts it on his carry spot.
--     One that lay at his feet as a tick began is his though his step that
--     tick was across it or away from it (put back on the ball, it lies on
--     his carry spot, the very edge of his feet).
--   * HE IS RUN AT IT. While a free ball he could gather (low, no lockout;
--     not a fast ball of the other side, A PASS RUNS ON PAST HIM) is within
--     steer_radius of his centre and his stick is pushed, not away from it
--     (more than 90 degrees off it he leaves it), he is run straight at
--     where it will be when he gets there, whatever his stick's exact line
--     (M.steer, which player.step asks before it moves him by his pad: ANY
--     WAY's own movement, at his one pace; a stick on the 8 ways is run at
--     it on the nearest of the 8, so that he is never off them). Within
--     gather_radius he goes to it by himself, his stick let go too. A ball
--     already at his feet he is not run at: it is his where he stands. The
--     tick he has it, or it is no longer there for him, his stick is his
--     again.
--   * HIS FOOT BRINGS IT ROUND. Once it is his it is not put on the carry
--     spot at once: over steer_touch_ticks it is brought from where he met
--     it to the carry spot of the way his stick now points, which goes on
--     with him. The ball is written each tick, as sticky writes it, a share
--     of the way from its own point (where it was, running on with the pace
--     it had, less and less) to the carry spot: quickly at first and all of
--     the way at the end (1 - (1 - u) * (1 - u)). Fields: p.drag (ticks
--     left, 0 = not), drag_n (of how many), drag_tick (the tick he had it),
--     drag_foot (1 = his right, -1 = his left: the side it was on), drag_x,
--     drag_y (its own point), drag_vx, drag_vy (the pace it had).
--   0, or no more than gather_radius: none of it, the gather as it was.
--   FOR LATER (the owner, the same day: "I think we should keep this up our
--   sleeve for different levels, eg on amateur mode we might increase it to
--   5m. and on world class we might reduce it further"): steer_radius is
--   the one number a difficulty level would change. Tried on a phone: 2.2
--   (a sidestep), 3 (chosen), 4 and 5.
-- THE COMPUTER'S MEN TOO (dribble.steer_cpu = 1, sticky only, the team match
--   with THE BALL NEVER HITS A MAN; this repo's. The owner, 12 Dec 2026:
--   "the ball has to stay moving in a natural direction ... if ball moves
--   even slightly unnaturally I will reject it". Through a match five in
--   six of the computer's men's takes put the ball more than 0.3 m from
--   where it was rolling to, up to 2 m, in the one tick: the GATHER from
--   gather_radius and sticky's pin). An outfield man the computer runs has
--   HE IS RUN ONTO IT as a person's man has, with two differences:
--   * he is run at it only from where he used to gather it, gather_radius
--     (a person's steer_radius is an assist; his own brain gets him there);
--   * whatever his stick says (he used to gather it at any angle, running
--     any way: so he still gets every ball he got).
--   So THE BALL NEVER COMES TO HIM either: it is his at his feet, and HIS
--   FOOT BRINGS IT ROUND; so does one he takes on his body out of the air
--   (THE BALL NEVER HITS A MAN), which used to be put at his feet at once
--   too. 0 or absent: the gather as it was.
-- IT CATCHES HIM UP (dribble.catch_up = 1, sticky only, the team match with
--   THE BALL NEVER HITS A MAN; this repo's. The owner, 12 Dec 2026, of the
--   man a through ball is for running on with it coming up behind him: "the
--   ball has to stay moving in a natural direction ... if ball moves even
--   slightly unnaturally I will reject it"). The GATHER above takes a ball
--   the moment it is within gather_radius at any angle and sticky puts it
--   on his carry spot at once: one coming up behind a man skipped from
--   behind him to his feet, most of two metres in a tick. For a man the
--   computer runs (a person's has HE IS RUN ONTO IT), running or standing,
--   and a free ball he could gather that is going his way (within 45
--   degrees of the way he runs, or faces if he stands) and is not yet level
--   with his carry spot:
--   * IT ROLLS ON. While it gains on him and will still be within his
--     reach at the end of the tick he does not gather it: it is nobody's
--     and rolls as it rolls, past his heels and on to his feet.
--   * AT HIS FEET IT IS HIS: on the tick it comes level with his carry
--     spot, there. Sooner, where it lies, if it will not come level (it no
--     longer gains on him, or is about to roll out of his reach wide of
--     him), or if it is past his heels and would take longer to roll level
--     than his foot takes to bring it there (steer_touch_ticks).
--   * HIS FOOT BRINGS IT ROUND, as a person's man's does: from where it
--     lies, running on with the pace it had, less and less, to the carry
--     spot over steer_touch_ticks. It is never put there at once.
--   The same for one in the air that his body takes (THE BALL NEVER HITS
--   A MAN): it flies on to above his feet and drops there.
--   A ball ahead of his carry spot, or one that comes across him: the
--   gather as it was. 0 or absent: none of it.
-- HE DOES NOT LET IT BY (dribble.stretch = 1, with THE COMPUTER'S MEN TOO;
--   this repo's. The owner, 12 Dec 2026, of a replay note: "This was an easy
--   through ball it should not have been missed by the player"). In that
--   replay nobody was near: the ball crossed a yard in front of the man it
--   was for, going twice as fast as he runs, and rolled on out of play with
--   him after it. Its pace and its point are chosen for a man who has it
--   from gather_radius (through.lua, race.lua), as he did until he had to
--   have it at his feet; it was 1.02 m from him at its nearest, for six
--   ticks within the one and never within the other. So the man a pass is
--   for (fixture.pass_to), and only he, also has it out to gather_radius,
--   on the tick it is as near him as it will come, when it is going faster
--   than he runs (one he can run down he runs down). HIS FOOT BRINGS IT
--   ROUND from there, as ever, but over longer the further off it was (twice
--   steer_touch_ticks from the edge of his feet's reach, three times from
--   gather_radius), so that it bends to him and is not snatched. 0 or
--   absent: none of it.
-- KEEPIE-UPPIES (dribble.juggle = 1, sticky only; this repo's. The owner, 10
--   Dec 2026: "if a player has the ball at their feet without moving in a
--   direction, and while the ball is in play (not a kick off etc) can they
--   start doing keepie uppies? and they break out of it when a direction is
--   pushed"; then: "it needs to happen on a delay. it will be very rare in a
--   game - maybe after 3 seconds of not moving [then: 2 seconds; then: 1]. also we should let them knee
--   and header it. and if they press shoot then volley [it] the direction
--   they are facing"). A person's man who has stopped with a ball that was
--   in play (he ran with it, or it came to him moving: not one put down for
--   him, a kick-off, a free kick) and has stood juggle_after ticks with it
--   dead at his feet flicks it up, and keeps it up: with his feet, by turns,
--   mostly (FEET), now and then on a knee or his head, sometimes twice
--   running (KINDS). Each touch is where the ball has come down to: over
--   the carry spot at juggle_touch (its underside, m) for a foot, a little
--   to that foot's side (juggle_foot_side); nearer him and higher for a knee
--   (juggle_knee_lead, _side, _z); over his middle at the top of his head
--   (juggle_head_lead, _z). A touch sends it up to juggle_rise above the
--   higher of where it is and where it is going, give or take (RISES; less
--   to a knee or his head), and across to there evenly as it flies. It is
--   his own ball all the while: it is written where that puts it, as sticky
--   writes it. It falls at juggle_gravity, not the ball's own: the ball's
--   lift (ball.lua) is what holds it up, set every tick, so that he keeps
--   it up at a man's rhythm in a match played faster than its clock.
--   The stick ends it: he is off at once, the lift is gone, and the ball
--   drops and comes back to the carry spot as he goes, dead on the grass
--   when it gets there (no bounce). His button ends it: the press is the
--   match's first-time ball (head.lua, A ball he is KEEPING UP): a volley,
--   exactly the way he faces at the press, at once if the ball is below
--   his waist, else once it has dropped to juggle_volley in front of his
--   foot; he stands where he is from the press, and the stick then bends
--   it as it bends a shot. Only in the first moment of the flick, the ball
--   barely off the grass, is it the kick he always has, the ball dropping
--   for it. Losing
--   the ball ends it: the ball is a free ball, where it is. No randomness,
--   and nothing else in the match knows of it: to every other man it is a
--   ball he owns.
--   players[i].jug      touches so far this spell (0 = he is not at it)
--   players[i].jug_tick the tick of the last touch, .jug_n the ticks from it
--                       to the next; .jug_was and .jug_kind what the last
--                       was made with and the next will be (1 a foot, 2 a
--                       knee, 3 his head), .jug_by and .jug_foot the side
--                       of each (1 right, -1 left; of a foot or a knee)
--   players[i].jug_l0, jug_s0, jug_z0   where the last touch was: m ahead
--                       of him, to his left, and its underside's height;
--                       .jug_l1, jug_s1, jug_z: where the next will be
--   players[i].jug_lead, jug_side   where the ball is now, the same way
--                       (nil when it is on the carry spot)
--   players[i].jug_wait ticks stood with it dead at his feet, toward the flick
--   players[i].jug_live 1 = the ball he has was in play when he got it
--   players[i].jug_down 1 = a spell has ended and the ball is still coming down
-- HE STEPS ROUND IT (dribble.pivot, sticky only; plan 91: the
--   owner, 2 Dec 2026: "the ball woudl stay in the same position and the
--   player would just move around the static ball ever so slightly in the 8
--   diffeent directions"). On the tick he turns, the ball is left where it
--   lies and HE is put behind it for his new facing (carry_distance back from
--   it), instead of the ball being swung round to the front of him. This is
--   the one place this file writes a player's position. 1 = only a turn from
--   standing; 2 = every turn, running too; 0 = off, the ball swings round.
--   He is never put through a wall, a post or a net (player.hold_in), and
--   never moved at all if the ball is not at his feet.
-- ANY WAY (this repo's spike, sticky only; the team match's fixture.any_way
--   and any_way_cpu, player.lua). A man whose stick is not snapped faces any
--   way at all, and everything above goes by his facing (fx, fy) as it is:
--   the carry spot, the prod, a kick. A TURN is still counted in the 8 ways
--   (ctl_dir: the nearest of them to the line he carries it along), so a
--   "turn" event is a turn through one of their borders. A turn of less than
--   that is a turn all the same to HE STEPS ROUND IT: he is put behind the
--   ball for his new facing where a turn of the 8 would put him, and
--   otherwise the ball is in front of him the new way at once, as on any
--   turn; no event. ctl_ax, ctl_ay (only there on such a man) are the line he
--   carried it along a tick ago.
--
-- BODY CONTACT. A ball he does not own, below body_height, that meets his
--   body (a circle of body_radius + ball radius; the path inside the tick is
--   swept) bounces off with body_restitution and body_friction: "deflect".
--   That is what happens to a ball he cannot gather (too high, or he is
--   locked out), and it takes the ball off whoever owned it. His body never
--   deflects the ball he owns.
--   TRAPPED. A bounce needs room. A ball already inside his body, closing
--   on his middle, with a post, the bar, the netting of a goal or an end
--   wall or railing where it would have to go to get clear of him, is
--   jammed between him and that: it is not bounced (it would come straight
--   back off it and through the middle of him). It goes with him instead,
--   except toward the obstacle: it keeps his own movement less the part of
--   it that presses the ball in, so held up head on it stops dead at his
--   feet. This is judged where he stands now and where he stood before
--   this tick's step: at pace he covers more ground in a tick than the ball
--   was ahead of him, and it would be behind his middle before his body was
--   asked. It was last touched by him. No event. His body stays solid for
--   it until he gathers it again (when his lockout has run out) or it has
--   room to bounce away.
--
-- THE BALL NEVER HITS A MAN (team match only: config fixture.no_deflect =
--   1, match/config/fixture_defaults.lua; the owner, 25 Nov 2026: "a ball
--   sholud never hit a player. it either goes passed or over him OR he
--   controls it"; plan 47). With the key absent (the kick-about) or 0,
--   everything above holds exactly. With it, an outfield body never changes
--   the velocity of a ball nobody owns: BODY CONTACT and TRAPPED are gone
--   and there is no "deflect" event. Instead:
--   * A free ball whose bottom is below body_height and whose path meets
--     his body (the swept circle above) is HIS, as a gather: whatever its
--     pace, whatever height under body_height, whoever struck it. Below
--     gather_height it is the ordinary GATHER (gather_radius, unchanged);
--     above it, and while a kick swing is open (his foot is busy, but his
--     body is still there: the swing strikes the ball he now owns as soon
--     as it is in front of him), it is gathered where its path meets his
--     body. Its height is not touched: a ball taken high drops to his feet
--     as he settles it. The "gather" event then has body = true.
--   * A man who may not play it is NOT THERE for it: the ball goes through
--     him untouched, with no event. That is a man whose touch_cooldown runs
--     (he has just kicked it or any other ball, lost or let go of it, lost
--     it to a take: take.retake_ticks; the taker of a restart under rule
--     20, whose cooldown restart.lua keeps up while the lock lasts) and a
--     man BEATEN in a challenge while take.beaten_ticks run
--     (state.fixture.beaten; under this key he is not there for a free ball
--     either). (A man out of the match, one running back after his goal
--     and the keepers never come here at all; at a kick-off, a throw-in or
--     a corner the ball is owned or held until it is taken.)
--   * A ball above body_height goes over him, as ever.
--   * Gather's own exceptions stand: a ball about to hit a net, a wall or a
--     post before its path reaches him, or on the other side of a goal's
--     netting from him, is left alone (what comes back off the frame is a
--     new ball for the next tick).
--
-- A PASS IS NEVER CUT OUT (team match only: config fixture.no_cut_out = 1,
--   plan 50; the owner, 25 Nov 2026: "i dont think any player should cut
--   out or read a ball that has been passed. they should just respond to
--   where it ends up"). With the key absent (the kick-about) or 0, all of
--   the above holds exactly. With it, while a PASS of one side is alive
--   (M.live_pass: match/sim/fixture.lua THE PASS ON ITS WAY, from the strike
--   of a tap, a through ball, a throw to a man or into space, a kick-off or
--   corner tap, until a man of that side has it, it has slowed to a loose
--   ball, it is out, in, held or dead, or fixture.pass_max_ticks), an
--   outfield man of the OTHER side is not there for it, whoever drives him:
--   it runs on through him untouched, with no event, before anything else
--   above is asked (M.cut_off; his swing cannot strike it either: kick.lua).
--   This is the one rule for a pass: A PASS RUNS ON PAST HIM (below) then
--   only matters for the other fast balls of the other side (a shot, a
--   punt, a long throw). The passing side's own men gather it as ever, and
--   the keepers' handling (keeper.lua) is untouched.
--   AT HIS FEET IT IS HIS (fixture.ball_through_men 0, 26 Nov 2026; the
--   owner: "if the ball is literally going to travel through a defender's
--   feet, he should then get possession of the ball, the main intention was
--   to stop them trying to get in the way ... if a pass does come through
--   you as if you were just standing there by coincidence then you should
--   control it"). Only with ball_through_men 1 is the man not there for the
--   pass (M.cut_off). With it 0 or absent nothing here changes the ball:
--   he gathers a pass that comes to him by A PASS RUNS ON PAST HIM (below:
--   a fast one only at his feet, fixture.intercept_radius), and his swing
--   can strike it. What is left of the rule is in the heads of the
--   computer's men: they do not go for a pass on its way or step into its
--   line (brains/a), and it is still a pass until it is loose (fixture.lua).
--
-- A SHOT RUNS THROUGH HIS OWN SIDE (team match only: config
--   fixture.shot_through = 1, plan 79; the owner, 30 Nov 2026: "shots should
--   never hit your own players, it should travel through or over them
--   (unless they are intentionally heading or kicking the ball through a
--   deliberate action)"). A SHOT (M.through_shot: a kick toward the goal
--   his side attacks, struck from within fixture.shot_range of its line and
--   heading no further than fixture.shot_margin outside a post, M.aimed,
--   the line the match counts shots by; a hold's shot, the tap finish, the
--   chip, a header or volley struck as a shot, a free kick or a penalty,
--   and a person's press strike's open ball, which may yet be the shot; not
--   a pass, a through ball, a punt or a clearance) is ON ITS WAY from its
--   strike (state.fixture.shot_by, kept by fixture.lua; on the strike's own
--   tick, this tick's last "kick" event) until it is OVER: anybody else has
--   touched it (an opponent, a keeper, a team-mate's deliberate header,
--   volley or kick), it has come back off the woodwork, a net or a wall,
--   it is owned, held, in a goal, out of play or dead, or it is on the
--   grass slower than fixture.loose_speed (a loose ball). While it is on
--   its way no outfield man of the shooter's side, the shooter himself
--   included, is there for it: it runs on through (or over) him untouched,
--   with no event, before anything else here is asked (M.shot_through_him).
--   Unless he plays it on purpose: a man with a kick swing open (his press,
--   a person's or the computer's) is there for it as ever, and a header,
--   a volley (head.lua) or a slide (slide.lua) are presses of their own and
--   are not asked here. Opponents and the keepers are exactly as ever.
--   Perception's meets (perceive.lua) give the shooter's side the ball
--   only where it has become loose. 0 = as before.
--
-- Event: "touch" { player, kind, x, y, z, speed } with kind
--   "gather"   it became his; x, y = where his foot met it (the entry
--              point), speed = the ground speed it arrived with
--   "dribble"  a carry touch; speed = the speed it leaves his foot with
--   "turn"     a kept turn; steps = its size in 45 degree steps (0..4, the
--              whole accumulated turn), speed = ball ground speed
--   "lose"     ownership ended against his will; reason = "turn" (too sharp;
--              also carries steps), "range" (beyond lose_radius) or "contact"
--              (frame, net, wall, another body, a keeper); speed = the ground
--              speed the ball goes on with
--   "release"  he stopped and let it go (release_on_stop); speed as for lose
--   "deflect"  off the body of a player who does not own it; speed = ground
--              speed after. A contact softer than ball.contact_event_speed
--              makes no event. Never with fixture.no_deflect (above).
-- A kick, a goal and a respawn end ownership without a "touch" event.

local back_pass = require("match.sim.back_pass")
local trig = require("match.sim.trig")
local vec = require("match.sim.vec")
local attrs = require("match.sim.attrs")
local events = require("match.sim.events")
local pitch = require("match.sim.pitch")
local ball = require("match.sim.ball")
local take = require("match.sim.take")
local player = require("match.sim.player")

local M = {}

local sqrt = math.sqrt
local floor, ceil = math.floor, math.ceil
local whole = vec.whole
local clamp = vec.clamp

-- A config length that must not be negative (junk -> 0).
local function length(v)
	if not (v > 0) or v == math.huge then
		return 0
	end
	return v
end

local function emit(state, p, b, kind)
	local e = events.emit(state, "touch")
	e.player = p.id
	e.kind = kind
	e.x, e.y, e.z = b.x, b.y, b.z
	e.speed = sqrt(b.vx * b.vx + b.vy * b.vy)
	return e
end

-- ANY WAY: the line player p carries the ball along from now, where his
-- facing may be off the 8 ways (p.any); absent = ctl_dir's own.
local function carry_line(p)
	if p.any then
		p.ctl_ax, p.ctl_ay = p.fx, p.fy
	else
		p.ctl_ax, p.ctl_ay = nil, nil
	end
end

M.carry_line = carry_line

local function clear(p)
	p.ctl_dir = 0
	p.ctl_ax, p.ctl_ay = nil, nil
	p.ctl_ticks = 0
	p.ctl_roll = 0
	p.ctl_run = 0
	p.ctl_idle = 0
	p.turn_from = 0
	p.turn_ticks = 0
	p.turn_lead = 0
	p.jug, p.jug_wait, p.jug_live, p.jug_down = 0, 0, 0, 0 -- (KEEPIE-UPPIES)
	p.jug_lead, p.jug_side = nil, nil
	p.drag, p.drag_n = 0, 0 -- (HIS FOOT BRINGS IT ROUND)
end

--- End the ownership of the ball, whoever has it (nothing happens if nobody
-- does). The ball's position is not touched, and its velocity only to hold
-- a ball he loses or lets go of to dribble.loose_speed (see there). reason:
--   nil or "kick"   silent: no lockout and no event (kick.lua sets its own
--                   cooldowns; a goal and a keeper's hold need neither)
--   "stop"          he let it go: lockout, "touch" event of kind "release"
--   "turn", "range", "contact"   he lost it: lockout, "touch" event of kind
--                   "lose" carrying the reason
-- Returns the event, or nil.
function M.release(state, reason)
	local b = state.ball
	local id = b.owner
	if id == 0 then
		return nil
	end
	b.owner = 0
	local p
	local players = state.players
	for i = 1, #players do
		if players[i].id == id then
			p = players[i]
			break
		end
	end
	if p == nil then
		return nil
	end
	if (p.jug or 0) > 0 then
		b.lift = 0 -- (KEEPIE-UPPIES: it was his lift; the ball is a free ball where it is)
	end
	clear(p)
	if reason == "kick" then
		return nil
	end
	if reason ~= "contact" then
		-- Losing the ball or letting it go is never a kick. While his feet
		-- are bringing it to the carry spot (settle, turn, stop) its velocity
		-- is whatever gets it there on time, which can be far faster than he
		-- ever plays it. It goes on the same way, but no faster than a carry
		-- touch at his full pace.
		local most = M.loose_speed(state.cfg, p, state.dt)
		local v2 = b.vx * b.vx + b.vy * b.vy
		if v2 > most * most then
			local k = most / sqrt(v2)
			b.vx, b.vy = b.vx * k, b.vy * k
		end
	end
	if reason == nil then
		return nil
	end
	local lock = whole(state.cfg.dribble.regather_lockout_ticks, 0)
	if p.touch_cooldown < lock then
		p.touch_cooldown = lock
	end
	if reason == "stop" then
		return emit(state, p, b, "release")
	end
	local e = emit(state, p, b, "lose")
	e.reason = reason
	return e
end

--- Furthest ahead (m) the ball may be for player p to keep it through a turn
-- of `steps` 45 degree steps (1..4): dribble.turn_reach_45/_90/_135/_180
-- times his dribbling's share (attrs.share: exactly 1 at a rating of 5, down
-- to 1 - turn_control_spread / 2 at a 1 and up to 1 + turn_control_spread / 2
-- at a 10).
function M.turn_reach(cfg, p, steps)
	local dc = cfg.dribble
	local reach
	if steps <= 1 then
		reach = dc.turn_reach_45
	elseif steps == 2 then
		reach = dc.turn_reach_90
	elseif steps == 3 then
		reach = dc.turn_reach_135
	else
		reach = dc.turn_reach_180
	end
	local half = dc.turn_control_spread * 0.5
	local k = attrs.share(cfg, p.attrs, "dribbling", 1 - half, 1 + half)
	if not (k > 0) then
		k = 0
	end
	return length(reach * k)
end

--- How much faster than the player (m/s) a carry touch sends the ball so that
-- it gets `push` metres further ahead of him, and no more, before he starts
-- to gain on it again. decel = the ball's rolling deceleration (m/s^2), dt =
-- the tick (s). The gap opens at s and closes at decel, in steps of one tick,
-- so the distance gained is the textbook s * s / (2 * decel) plus half a tick
-- of s:
--     s * s / (2 * decel) + s * dt / 2 = push
--     s = (sqrt(decel * decel * dt * dt + 8 * decel * push) - decel * dt) / 2
-- which is sqrt(2 * decel * push) but for the tick length. It assumes he
-- holds his speed. While he is still accelerating he gains on the ball sooner
-- than that, so the ball turns back short of the far end and he simply plays
-- the next touch earlier: a few quick small touches as he gets going.
function M.touch_speed(push, decel, dt)
	push = length(push)
	decel = length(decel)
	dt = length(dt)
	return (sqrt(decel * decel * dt * dt + 8 * decel * push) - decel * dt) * 0.5
end

--- The fastest (m/s, along the ground) a ball that player p loses or lets go
-- of can leave him: his full pace plus what a carry touch adds to reach the
-- far end of the band (dribble.push_distance). dribble.release holds the ball
-- to it, so a lost or released ball always rolls away like a dribbled ball
-- and never like a kicked one.
function M.loose_speed(cfg, p, dt)
	local bc = cfg.ball
	local top = length(cfg.player.top_speed * cfg.player.pace_5) -- (a 5's pace, whoever he is: as before the ratings)
	local push = length(cfg.dribble.push_distance)
	-- the same deceleration estimate as a carry touch (see carry_touch), so
	-- no carry touch is ever faster than this
	local decel = length(bc.roll_decel + bc.roll_drag * top)
	decel = decel + length(bc.roll_drag) * sqrt(2 * decel * push) * (2 / 3)
	return top + M.touch_speed(push, decel, dt)
end

-- Does a point at r relative to the player, moving at w relative to him,
-- come within R of his centre during the next dt seconds? Returns the time
-- (0 = already inside), or -1.
local function entry_time(rx, ry, wx, wy, R, dt)
	if not (R > 0) then
		return -1
	end
	local rr = rx * rx + ry * ry
	if rr <= R * R then
		return 0
	end
	local ww = wx * wx + wy * wy
	local rw = rx * wx + ry * wy
	if rw >= 0 or not (ww > 0) then
		return -1
	end
	local disc = rw * rw - ww * (rr - R * R)
	if disc < 0 then
		return -1
	end
	local t = (-rw - sqrt(disc)) / ww
	if t >= 0 and t <= dt then
		return t
	end
	return -1
end

-- How far a point may travel from (px, py) along the unit vector (fx, fy),
-- at most `far`, before it comes nearer than c to the point (qx, qy). One
-- that is already nearer may still move away from it.
local function clear_of_point(px, py, fx, fy, far, qx, qy, c)
	local rx, ry = px - qx, py - qy
	if rx * fx + ry * fy < 0 then
		local t = entry_time(rx, ry, fx, fy, c, far)
		if t >= 0 then
			return t
		end
	end
	return far
end

-- The same for a thin panel standing in the plane u = u0 from v = v_lo to
-- v_hi, where (u, v) are the two ground axes either way round. Only the flat
-- of the panel is tested here: its two ends are points for clear_of_point.
local function clear_of_panel(pu, pv, fu, fv, far, u0, v_lo, v_hi, c)
	local d = pu - u0
	if d < 0 then
		d, fu = -d, -fu
	end
	if not (fu < 0) then
		return far -- not heading for it
	end
	local t = 0
	if d > c then
		t = (d - c) / -fu
	end
	if t < far then
		local v = pv + fv * t
		if v >= v_lo and v <= v_hi then
			return t
		end
	end
	return far
end

-- How far ahead of player p along his facing, at most `dist`, a ball on the
-- grass can lie and still be a ball's width (gap) clear of the nearer goal:
-- its side and back netting and its posts. Zero when the frame is right at
-- his feet. The mouth is open: between the posts nothing stops it.
local function frame_clear(geom, p, dist, gap)
	local g = geom.goals[pitch.goal_index(p.x)]
	local py = geom.post_y
	local post = gap + geom.post_radius
	local x, y = p.x, p.y
	if g.kind ~= pitch.NET then
		-- a wall or railing: carry_spot keeps the ball a ball's width off its
		-- plane. A railing's goal posts stand out from that plane and can be
		-- thicker than the ball (plan 32), so they are cleared here too.
		if g.kind == pitch.RAIL then
			dist = clear_of_point(x, y, p.fx, p.fy, dist, g.line_x, py, post)
			dist = clear_of_point(x, y, p.fx, p.fy, dist, g.line_x, -py, post)
		end
		return dist
	end
	local fx, fy = p.fx, p.fy
	-- the two poles behind the goal (plan 36)
	if g.pole_h > 0 then
		local pole = gap + geom.pole_radius
		dist = clear_of_point(x, y, fx, fy, dist, g.pole_x, geom.pole_y, pole)
		dist = clear_of_point(x, y, fx, fy, dist, g.pole_x, -geom.pole_y, pole)
	end
	local d = g.side * x
	local pad = dist + post
	if d + pad < geom.half_length or d - pad > g.back or y - pad > geom.net_y or y + pad < -geom.net_y then
		return dist -- nowhere near it
	end
	local x_lo, x_hi = g.line_x, g.back_x
	if x_lo > x_hi then
		x_lo, x_hi = x_hi, x_lo
	end
	local ny = geom.net_y -- the side netting hangs from the middle of the posts
	for side = -1, 1, 2 do
		local sy = side * ny
		dist = clear_of_panel(y, x, fy, fx, dist, sy, x_lo, x_hi, gap) -- side netting
		dist = clear_of_point(x, y, fx, fy, dist, g.line_x, side * py, post) -- post
		dist = clear_of_point(x, y, fx, fy, dist, g.back_x, sy, gap) -- back corner
	end
	return clear_of_panel(x, y, fx, fy, dist, g.back_x, -ny, ny, gap) -- back netting
end

-- The carry spot of player p: dist ahead of him along his facing, but never
-- nearer than a ball's width to the netting or a post of a goal (it stops
-- short along his facing) or to a wall (it is moved in from the wall, but
-- never behind him: see the end). A ball held on it touches none of them.
local function carry_spot(state, p, dist)
	local cfg = state.cfg
	local geom = state.geom
	local gap = 2 * cfg.ball.radius
	dist = frame_clear(geom, p, dist, gap)
	local x, y = p.x + p.fx * dist, p.y + p.fy * dist
	local walled = cfg.walls.active > 0
	local lo, hi = pitch.x_range(geom, gap, walled) -- +-math.huge where nothing stops it
	if not (hi > 0) then
		hi = 0
	end
	if not (lo < 0) then
		lo = 0
	end
	x = clamp(x, lo, hi)
	if walled then
		local ly = length(geom.wall_y - gap)
		y = clamp(y, -ly, ly)
	end
	-- He can stand nearer a wall than a ball's width (his body is narrower
	-- than two balls), so facing a wall he is right up against, moving the
	-- spot in from it can put the ball behind him. It is brought forward
	-- along his facing until it is level with him instead: at his feet, still
	-- clear of the wall (plan 31).
	local ahead = (x - p.x) * p.fx + (y - p.y) * p.fy
	if ahead < 0 then
		x, y = x - ahead * p.fx, y - ahead * p.fy
	end
	return x, y
end

-- Give the ball the velocity that takes it 1/n of the way to the carry spot
-- during this tick (n = 1: all the way). (ox, oy) is zero except on the tick
-- he gathers a moving ball: the way it still has to go to the point where
-- his foot meets it. It covers that first, and the 1/n is taken from there.
local function guide(state, p, b, dist, n, ox, oy)
	local tx, ty = carry_spot(state, p, dist)
	local dx, dy = ox + (tx - b.x - ox) / n, oy + (ty - b.y - oy) / n
	local d = sqrt(dx * dx + dy * dy)
	local speed = 0
	if d > 0 then
		speed = ball.roll_speed(state.cfg.ball, d, state.dt)
	end
	if speed > 0 then
		b.vx, b.vy = dx / d * speed, dy / d * speed
	else
		b.vx, b.vy = 0, 0
	end
	b.spin = 0
end

-- Sticky mode: write the ball where it will sit on the carry spot at the end
-- of this tick, moving with him. Returns false if that cannot be done without
-- crossing a goal's netting or woodwork (the ball is then let go).
local function pin(state, p, b, dist)
	local cfg = state.cfg
	local tx, ty = carry_spot(state, p, dist)
	local sp = sqrt(p.vx * p.vx + p.vy * p.vy)
	if sp > 0 then
		local d = ball.roll_distance(cfg.ball, sp, state.dt)
		tx, ty = tx - p.vx / sp * d, ty - p.vy / sp * d
	end
	local geom = state.geom
	local r = cfg.ball.radius
	local zc = b.z + r
	local g = geom.goals[pitch.goal_index(tx)]
	if pitch.net_between(geom, g, b.x, b.y, zc, tx, ty, zc) or pitch.wood_between(geom, g, b.x, b.y, zc, tx, ty, zc) or pitch.touches_frame(geom, g, tx, ty, zc, r + geom.post_radius) then
		M.release(state, "contact")
		return false
	end
	b.x, b.y = tx, ty
	b.vx, b.vy = p.vx, p.vy
	b.spin = 0
	return true
end

-- HIS FOOT BRINGS IT ROUND (see the header): he has it, where it lies, with what it had.
-- (far: how far off it was, as so many times the reach of his feet; from further than
-- that it is as many times longer coming: HE DOES NOT LET IT BY)
local function drag_begin(state, p, b, vx, vy, far)
	local n = whole(state.cfg.dribble.steer_touch_ticks or 0, 1)
	if far ~= nil and far > 1 then
		n = ceil(n * far)
	end
	p.drag, p.drag_n = n, n
	p.drag_tick = state.tick
	p.drag_x, p.drag_y = b.x, b.y
	p.drag_vx, p.drag_vy = vx, vy
	p.drag_foot = ((b.y - p.y) * p.fx - (b.x - p.x) * p.fy > 0) and -1 or 1 -- (on his left: his left foot)
end

-- ... and one tick of it, after pin has written the ball for the carry spot:
-- it is written this tick's share of the way there instead. (wasx, wasy) is
-- where it was before pin.
local function drag(state, p, b, wasx, wasy)
	local cfg = state.cfg
	local dt = state.dt
	local n, left = p.drag_n, p.drag
	local u = (n - left + 1) / n
	local w = 1 - (1 - u) * (1 - u)
	p.drag = left - 1
	-- its own point runs on with what it had, less and less
	p.drag_x, p.drag_y = p.drag_x + p.drag_vx * dt * (1 - u), p.drag_y + p.drag_vy * dt * (1 - u)
	-- where pin has it by the end of this tick (it wrote it short by his step)
	local sx, sy = b.x, b.y
	local sp = sqrt(p.vx * p.vx + p.vy * p.vy)
	if sp > 0 then
		local d = ball.roll_distance(cfg.ball, sp, dt)
		sx, sy = sx + p.vx / sp * d, sy + p.vy / sp * d
	end
	local nx, ny = p.drag_x + (sx - p.drag_x) * w, p.drag_y + (sy - p.drag_y) * w
	-- written so that ball.lua's step of it ends there, going as it goes
	local vx, vy = (nx - wasx) / dt, (ny - wasy) / dt
	local v = sqrt(vx * vx + vy * vy)
	if v > 0 then
		local d = ball.roll_distance(cfg.ball, v, dt)
		b.x, b.y = nx - vx / v * d, ny - vy / v * d
	else
		b.x, b.y = nx, ny
	end
	b.vx, b.vy = vx, vy
end

-- A carry touch by a player running freely: along the facing, just hard
-- enough to reach the far end of the band. `lead` is the ball's lead now.
local function carry_touch(state, p, b, dist, lead)
	local cfg = state.cfg
	local dc = cfg.dribble
	local bc = cfg.ball
	local dt = state.dt
	local along = p.speed
	-- how far it still has to go to the far end of the band, from the lead it
	-- would show at the end of this tick if it only kept pace with him
	local push = length(dist + length(dc.push_distance) - (lead + along * dt))
	-- the grass slows a faster ball more (roll_drag): take its deceleration
	-- at the speed it will average on the way out, two thirds of the way from
	-- his speed to the touch speed (first estimated without that)
	local decel = length(bc.roll_decel + bc.roll_drag * along)
	decel = decel + length(bc.roll_drag) * sqrt(2 * decel * push) * (2 / 3)
	local speed = along + M.touch_speed(push, decel, dt)
	b.vx, b.vy = p.fx * speed, p.fy * speed
	b.spin = 0
	ball.played(b, p.id)
	p.ctl_roll = 1
	emit(state, p, b, "dribble")
end

-- HE STEPS ROUND IT (see the top): he has just turned, the ball is where his
-- old facing left it. Put him dist behind it along his new facing (and on by
-- this tick's step, which he has already taken), so the ball does not move.
local function step_round(state, p, b, dist)
	local dt = state.dt
	local x = b.x - p.fx * dist + p.vx * dt
	local y = b.y - p.fy * dist + p.vy * dt
	local dx, dy = x - p.x, y - p.y
	local most = 2 * dist + 0.05 -- a half turn is 2 * dist; further than that the ball is not at his feet
	if not (dx * dx + dy * dy <= most * most) then
		return
	end
	p.x, p.y = x, y
	player.hold_in(state, p)
end

-- THE PROD: how far beyond the carry spot player p's ball is now, as he left
-- it a tick ago (0 if he did not have it then).
local function prod_lead(state, p)
	if (p.ctl_tick or -1) ~= state.tick - 1 then
		return 0
	end
	return p.ctl_lead or 0
end

-- THE PROD, one tick of it for the man who has the ball: returns how far
-- beyond the carry spot it is to be at the end of this tick.
local function prod(state, p)
	local dc = state.cfg.dribble
	local lead = prod_lead(state, p)
	if lead == 0 and (p.ctl_tick or -1) ~= state.tick - 1 then
		p.ctl_l0, p.ctl_bump, p.ctl_since, p.ctl_pace = 0, 0, 0, 0
	end
	local push = (dc.prod or 0) >= 1 and length(dc.prod_distance or 0) or 0
	local pace = sqrt(p.vx * p.vx + p.vy * p.vy)
	local speed = p.speed
	if not (push > 0) then
		lead = 0
	elseif p.move_dir ~= 0 and speed > 0 and p.vx == speed * p.fx and p.vy == speed * p.fy then
		-- really running: has his boot come to it in this tick's ground?
		local step = p.stride_step or 0
		local now = (p.stride or 0) - (dc.prod_at or 0)
		now = now - floor(now)
		if step > 0 and now < step and not (p.swing_ticks > 0) then
			p.ctl_l0, p.ctl_bump, p.ctl_since = lead, push, now
		else
			p.ctl_since = (p.ctl_since or 0) + step
		end
		local u = p.ctl_since
		if u > 1 then
			u = 1
		end
		-- knocked on and caught up within a stride: quickly away, slowly back
		lead = (p.ctl_l0 or 0) * (1 - u) + (p.ctl_bump or 0) * 6.75 * u * (1 - u) * (1 - u)
	else
		-- the stick let go (or a wall holds him up): it slows quicker than he
		-- does, and stops where he does
		local was = p.ctl_pace or 0
		local q = 0
		if was > 0 and pace > 0 then
			q = pace / was
			if q > 1 then
				q = 1
			end
		end
		lead = lead * q * q
		p.ctl_l0, p.ctl_bump, p.ctl_since = lead, 0, 0
	end
	if not (lead >= 0) then
		lead = 0
	end
	p.ctl_pace = pace
	p.ctl_lead = lead
	p.ctl_tick = state.tick
	return lead
end

-- KEEPIE-UPPIES (see the top). How much of juggle_rise each touch sends it up
-- by; which side the touch after it is on (1 right, -1 left); and what that
-- touch is made with (1 a foot, 2 a knee, 3 his head): three rounds of
-- different lengths, so that it is a long while before a spell repeats.
local RISES = { 1.0, 0.82, 1.1, 0.78, 1.5, 0.9, 1.0, 0.8, 1.22, 0.86, 1.75 }
local FEET = { -1, 1, -1, 1, 1, -1, 1 }
local KINDS = { 1, 1, 2, 1, 1, 3, 1, 1, 1, 2, 2, 1, 1, 3, 3, 1, 1, 1, 2, 1, 1, 3, 1 }
local KIND_RISE = { 1, 0.6, 0.9 } -- (how much of that rise a touch going to each gives it)

-- Is he a person's man? (The kick-about's man is; in a team match the man a
-- controller has now.)
local function persons(state, p)
	local control = state.control
	if control == nil then
		return state.fixture == nil and p.role == "outfield" and state.pads[p.slot] ~= nil
	end
	for c = 1, #control do
		if control[c].player == p.id then
			return true
		end
	end
	return false
end

-- A spell is over: the ball he still has drops to his feet, at its own weight.
local function juggle_end(p, b)
	if (p.jug or 0) > 0 then
		p.jug_down = 1
		b.lift = 0
	end
	p.jug, p.jug_wait = 0, 0
end

-- v, a step nearer to `to`
local function toward(v, to, step)
	if v < to - step then
		return v + step
	elseif v > to + step then
		return v - step
	end
	return to
end

-- Where the ball he has is written this tick: how far ahead of him and how
-- far to his left. `d` is where the carry (and the prod) has it. Keeping it
-- up, it goes evenly from where the last touch was to where the next will
-- be; after a spell it comes back to the carry spot, a step a tick.
local function juggle_spot(state, p, d)
	if (p.jug or 0) > 0 and p.jug_tick ~= nil then
		local n = p.jug_n or 1
		if not (n >= 1) then
			n = 1
		end
		local u = clamp((state.tick - p.jug_tick) / n, 0, 1)
		p.jug_lead = p.jug_l0 + (p.jug_l1 - p.jug_l0) * u
		p.jug_side = p.jug_s0 + (p.jug_s1 - p.jug_s0) * u
		return p.jug_lead, p.jug_side
	end
	if p.jug_lead ~= nil then
		local lead, side = toward(p.jug_lead, d, 0.07), toward(p.jug_side or 0, 0, 0.04)
		if lead == d and side == 0 then
			p.jug_lead, p.jug_side = nil, nil
		else
			p.jug_lead, p.jug_side = lead, side
		end
		return lead, side
	end
	return d, 0
end

-- One tick of it for the man who has the ball, after it is pinned. `d` is
-- how far ahead of him the carry spot is.
local function juggle(state, p, b, d)
	local cfg = state.cfg
	local dc = cfg.dribble
	if p.move_dir ~= 0 then
		p.jug_live = 1 -- (he has run with it: it is in play)
	end
	local fx = state.fixture
	local pad = state.pads[p.slot]
	local on = (dc.juggle or 0) >= 1 and (p.jug_live or 0) == 1 and p.move_dir == 0 and p.vx == 0 and p.vy == 0 and p.ctl_run == 0
		and not (p.swing_ticks > 0) and not (pad ~= nil and pad.kick) and persons(state, p)
		and (fx == nil or (fx.restart == nil and not ((fx.pause or 0) > 0) and (fx.goal_kick or 0) == 0 and not ((fx.goal_timer or 0) > 0) and state.penalty == nil))
	local dt = state.dt
	local g = cfg.ball.gravity
	local n = p.jug or 0
	if not on or n == 0 then
		if not on then
			juggle_end(p, b)
		end
		if b.z > 0 or b.vz ~= 0 then
			-- (the last spell's ball coming down to his feet: dead on the grass when
			-- it gets there; or one he took out of the air, which is ball.lua's)
			if (p.jug_down or 0) == 1 and b.z + b.vz * dt - g * dt * dt <= 0 then
				b.z, b.vz, b.lift = 0, 0, 0
				p.jug_down = 0
			end
			p.jug_wait = 0
			return
		end
		p.jug_down = 0
		if not on or p.jug_lead ~= nil then
			p.jug_wait = 0
			return
		end
		p.jug_wait = (p.jug_wait or 0) + 1
		if p.jug_wait < whole(dc.juggle_after or 0, 1) then
			return
		end
	end
	local gj = length(dc.juggle_gravity or 0)
	if not (gj > 0) or gj > g then
		gj = g
	end
	if n > 0 then
		b.lift = g - gj
		if b.vz > 0 or b.z > (p.jug_z or 0) then
			return
		end
	end
	-- a touch: up it goes, to come down where the next is to be
	local kind = KINDS[n % #KINDS + 1]
	local foot = FEET[n % #FEET + 1]
	local z1, l1, s1
	if kind == 3 then
		z1, l1, s1 = length(dc.juggle_head_z or 0), length(dc.juggle_head_lead or 0), 0
	elseif kind == 2 then
		z1, l1, s1 = length(dc.juggle_knee_z or 0), length(dc.juggle_knee_lead or 0), -foot * length(dc.juggle_knee_side or 0)
	else
		z1, l1, s1 = length(dc.juggle_touch or 0), d, -foot * length(dc.juggle_foot_side or 0)
	end
	local rise = length(dc.juggle_rise or 0) * RISES[n % #RISES + 1] * KIND_RISE[kind]
	if not (rise > 0.05) then
		rise = 0.05
	end
	local top = ((b.z > z1) and b.z or z1) + rise
	local vz = sqrt(2 * gj * (top - b.z))
	b.vz = vz
	b.lift = g - gj
	p.jug_by = (n == 0) and 1 or (p.jug_foot or 1) -- (the flick is his right foot's)
	p.jug_was = (n == 0) and 1 or (p.jug_kind or 1)
	p.jug_foot, p.jug_kind = foot, kind
	p.jug_l0, p.jug_s0, p.jug_z0 = p.jug_lead or d, p.jug_side or 0, b.z
	p.jug_l1, p.jug_s1, p.jug_z = l1, s1, z1
	p.jug_lead, p.jug_side = p.jug_l0, p.jug_s0
	p.jug = n + 1
	p.jug_wait = 0
	p.jug_tick = state.tick
	p.jug_n = floor((vz / gj + sqrt(2 * (top - z1) / gj)) / dt + 0.5)
end

-- Player p owns the ball: range, turn, stop, then what his feet do to it.
-- (ox, oy) is given only on the tick he gathers it (see guide): the ball
-- counts as being at the point where his foot meets it.
local function control(state, p, b, ox, oy)
	local cfg = state.cfg
	local dc = cfg.dribble
	local dt = state.dt
	local sticky = dc.sticky >= 1
	ox, oy = ox or 0, oy or 0
	local rx, ry = b.x + ox - p.x, b.y + oy - p.y

	-- Out of his reach altogether?
	if not sticky then
		local far = dc.lose_radius
		if not (rx * rx + ry * ry <= far * far) then
			M.release(state, "range")
			return
		end
	end

	-- 1. He changed direction on this tick.
	if p.dir ~= p.ctl_dir then
		local from = p.ctl_dir
		local steps
		local kept = true
		local standing = p.ctl_run == 0
		if p.ctl_run == 1 and not sticky then
			if not (p.turn_ticks > 0) or p.turn_from == 0 then
				-- a new turn: remember where it started and where the ball was
				-- (its lead along the old facing, from where he stood before
				-- this tick's step)
				local ox, oy = trig.dir_vec(from)
				p.turn_from = from
				p.turn_lead = (rx + p.vx * dt) * ox + (ry + p.vy * dt) * oy
			end
			steps = trig.turn_steps(p.turn_from, p.dir)
			local window = whole(dc.turn_window_ticks, 0)
			local drag = whole(dc.turn_drag_ticks, 1)
			if window < drag then
				window = drag -- still coming round: the next turn counts with this one
			end
			p.turn_ticks = window
			kept = steps == 0 or p.turn_lead <= M.turn_reach(cfg, p, steps)
		else
			-- from standing, or sticky: nothing to judge
			steps = trig.turn_steps(from, p.dir)
			p.turn_from, p.turn_ticks = 0, 0
		end
		p.ctl_dir = p.dir
		carry_line(p)
		if not kept then
			local e = M.release(state, "turn")
			if e then
				e.steps = steps
			end
			return
		end
		if sticky then
			local pivot = whole(dc.pivot or 0, 0)
			if pivot >= 2 or (pivot == 1 and standing) then
				step_round(state, p, b, length(dc.carry_distance) + prod_lead(state, p))
			end
		end
		p.ctl_ticks = whole(dc.turn_drag_ticks, 1)
		p.ctl_roll = 0
		ball.played(b, p.id)
		emit(state, p, b, "turn").steps = steps
	elseif sticky and (p.any or p.ctl_ax ~= nil) and (p.fx ~= (p.ctl_ax or trig.DIR_X[p.ctl_dir]) or p.fy ~= (p.ctl_ay or trig.DIR_Y[p.ctl_dir])) then
		-- ANY WAY (see the top): a turn of less than one of the 8 ways
		local standing = p.ctl_run == 0
		carry_line(p)
		local pivot = whole(dc.pivot or 0, 0)
		if pivot >= 2 or (pivot == 1 and standing) then
			step_round(state, p, b, length(dc.carry_distance) + prod_lead(state, p))
		end
		if p.turn_ticks > 0 then
			p.turn_ticks = p.turn_ticks - 1
		end
	elseif p.turn_ticks > 0 then
		p.turn_ticks = p.turn_ticks - 1
	end

	-- 2. Running, or stopped?
	if p.move_dir ~= 0 then
		p.ctl_run = 1
		p.ctl_idle = 0
	elseif p.ctl_run == 1 then
		p.ctl_idle = p.ctl_idle + 1
		if p.ctl_idle > whole(dc.stop_grace_ticks, 0) then
			p.ctl_run = 0
			p.ctl_idle = 0
			p.turn_from, p.turn_ticks = 0, 0
			if dc.release_on_stop >= 1 and not sticky then
				M.release(state, "stop")
				return
			end
			p.ctl_ticks = whole(dc.settle_ticks, 1) -- the ball stops with him
			p.ctl_roll = 0
		end
	end

	-- 3. The ball.
	local dist = length(dc.carry_distance)
	if sticky then
		local d = dist + prod(state, p)
		local lead, side = juggle_spot(state, p, d)
		local wasx, wasy = b.x, b.y
		if pin(state, p, b, lead) then
			if side ~= 0 then
				b.x, b.y = b.x - p.fy * side, b.y + p.fx * side -- (to his left)
			end
			if (p.drag or 0) > 0 then
				drag(state, p, b, wasx, wasy) -- HIS FOOT BRINGS IT ROUND: not there yet
			end
			p.ctl_ticks = 0
			p.ctl_roll = 0
			juggle(state, p, b, d)
		end
		return
	end
	if p.ctl_ticks > 0 then
		-- on its way to the carry spot (settle, turn, stop)
		guide(state, p, b, dist, p.ctl_ticks, ox, oy)
		p.ctl_ticks = p.ctl_ticks - 1
		p.ctl_roll = 0
		return
	end
	local fx, fy = p.fx, p.fy
	local speed = p.speed
	-- really running: the stick is pushed and no wall or net is holding him up
	if p.ctl_run == 1 and p.move_dir ~= 0 and speed > 0 and p.vx == speed * fx and p.vy == speed * fy then
		local lead = rx * fx + ry * fy
		if p.ctl_roll == 0 then
			carry_touch(state, p, b, dist, lead) -- the first touch of a run
		else
			-- where would the ball be at the end of this tick, left alone?
			local roll = b.vx * fx + b.vy * fy
			if roll >= 0 then
				roll = ball.roll_distance(cfg.ball, roll, dt)
			else
				roll = -ball.roll_distance(cfg.ball, -roll, dt)
			end
			if lead + roll < dist then
				carry_touch(state, p, b, dist, lead)
			end
		end
	elseif p.ctl_roll == 0 then
		-- standing with it, held up by a wall, or the stick let go for a
		-- moment before the first touch: it stays on the carry spot
		guide(state, p, b, dist, 1, 0, 0)
	end
end

-- Is the straight way open for the ball from where it is to the point
-- (ex, ey)? Not if it leaves the walls or crosses the netting or the middle
-- of a post or the bar: ball.lua is going to make it hit that instead.
local function open_way(state, b, ex, ey)
	local cfg = state.cfg
	local geom = state.geom
	local r = cfg.ball.radius
	local walled = cfg.walls.active > 0
	local lo, hi = pitch.x_range(geom, r, walled)
	if ex > hi or ex < lo then
		return false
	end
	if walled then
		local ly = geom.wall_y - r
		if ey > ly or ey < -ly then
			return false
		end
	end
	local g = geom.goals[pitch.goal_index(ex)]
	local zc = b.z + r
	return not (pitch.net_between(geom, g, b.x, b.y, zc, ex, ey, zc) or pitch.wood_between(geom, g, b.x, b.y, zc, ex, ey, zc))
end

-- Is a ball inside the body of player p, standing at (px, py), jammed
-- between him and a goal? The ball is at r = (rx, ry) from his middle,
-- closer than `body`. True when the nearest place where it would be clear of
-- him, straight out from his middle through the ball (the way he faces, for
-- a ball right at his middle), is on or beyond a post, the bar or the
-- netting (at a wall or railing end: the wall, the bars). Also returns that
-- way out (a unit vector).
local function trapped(state, p, b, px, py, rx, ry, body)
	local nx, ny, dist, ok = vec.normalize(rx, ry)
	if not ok or dist <= 0 then
		nx, ny = p.fx, p.fy
	end
	local ex, ey = px + nx * body, py + ny * body
	local geom = state.geom
	local r = state.cfg.ball.radius
	local g = geom.goals[pitch.goal_index(ex)]
	local zc = b.z + r
	-- the whole ball has to fit there: its far side must not be through the
	-- netting (or the wall), and it must not be touching the woodwork
	local fx, fy = ex + nx * r, ey + ny * r
	local jammed = pitch.net_between(geom, g, b.x, b.y, zc, fx, fy, zc)
		or pitch.wood_between(geom, g, b.x, b.y, zc, fx, fy, zc)
		or pitch.touches_frame(geom, g, ex, ey, zc, r + geom.post_radius)
	return jammed, nx, ny
end

-- The ball becomes player p's. His foot meets it (ox, oy) further on than it
-- is now (see guide); the event reports that point.
local function gather(state, p, b, ox, oy)
	local arrived = sqrt(b.vx * b.vx + b.vy * b.vy)
	local e
	b.owner = p.id
	ball.played(b, p.id)
	b.at_ticks = 0
	b.vx, b.vy, b.vz = 0, 0, 0
	b.spin = 0
	clear(p)
	p.ctl_dir = p.dir
	carry_line(p)
	p.ctl_ticks = whole(state.cfg.dribble.settle_ticks, 1)
	if p.move_dir ~= 0 then
		p.ctl_run = 1
	end
	if arrived > 0.5 then
		p.jug_live = 1 -- (KEEPIE-UPPIES: it came to him moving, so it was in play)
	end
	e = emit(state, p, b, "gather")
	e.x, e.y = b.x + ox, b.y + oy
	e.speed = arrived
	return e
end

--- THE BALL NEVER HITS A MAN (see the header): is it on? Only in a team
-- match (a config with fixture and take sections) with fixture.no_deflect 1.
function M.no_deflect(cfg)
	local fc = cfg.fixture
	if fc == nil or cfg.take == nil then
		return false
	end
	local v = fc.no_deflect
	return type(v) == "number" and v >= 1
end

--- Under THE BALL NEVER HITS A MAN: is outfield player p not there for a
-- free ball (see the header)? His touch_cooldown runs, or he is beaten.
function M.not_there(state, p)
	if p.touch_cooldown > 0 then
		return true
	end
	local fx = state.fixture
	local beaten = fx and fx.beaten
	return beaten ~= nil and state.tick < (beaten[p.id] or 0)
end

--- A PASS IS NEVER CUT OUT (see the header): is it on? Only in a team
-- match (a config with fixture and take sections) with fixture.no_cut_out 1.
function M.no_cut(cfg)
	local fc = cfg.fixture
	if fc == nil or cfg.take == nil then
		return false
	end
	local v = fc.no_cut_out
	return type(v) == "number" and v >= 1
end

--- Is the "kick" event e a pass (a tap pass, not the finish, or a through
-- ball, low or high)? (fixture.lua THE PASS ON ITS WAY; kick.PASS is "pass".)
-- Under A PASS IS NEVER CUT OUT (config cfg) a person's press strike's OPEN
-- ball (kick.lua THE PRESS STRIKE: struck where a hold would be the shot,
-- not yet a pass or a shot) is not one: it may still be the shot or the
-- finish, which can be blocked; it is a pass from the tick it is settled
-- as one (its own "kick" event).
function M.pass_kick(e, cfg)
	if e.open == true and cfg ~= nil and M.no_cut(cfg) then
		return false
	end
	return e.through == true or (e.kind == "pass" and e.style == "pass")
end

--- A PASS IS NEVER CUT OUT: the side whose pass is alive now (1 or 2), 0
-- for none or with the rule off. It is state.fixture's pass on its way
-- (fixture.lua THE PASS ON ITS WAY: pass_by, pass_team), except on the tick
-- a ball is struck, before the mode has read the kick: then the last kick
-- of this tick decides (a pass by an outfield man is his side's pass; any
-- other kick, a shot or a punt, is no pass).
function M.live_pass(state)
	if not M.no_cut(state.cfg) then
		return 0
	end
	local ev = state.events
	for i = #ev, 1, -1 do
		local e = ev[i]
		if e.type == "kick" then
			local p = state.players[e.player]
			if p ~= nil and (p.role == "outfield" or back_pass.on(state, p)) and M.pass_kick(e, state.cfg) then -- (and his keeper's pass with his feet: plan 82 B)
				return p.team
			end
			return 0
		end
	end
	local fx = state.fixture
	if fx == nil or fx.pass_by == 0 then
		return 0
	end
	return fx.pass_team
end

-- THE LOFTED THROUGH BALL FLIES ON (plan 84; the owner, 1 Dec 2026:
-- through balls at a height a man can head, but only headed when a person
-- decides to): a lofted through ball on its way (fixture.pass_thru 2) that
-- meets the body of any man but the one it is for, above
-- dribble.gather_height, flies on untouched (a header or a volley is the
-- only way to play it there). Its man takes it as ever.
local function over_him(state, p)
	local fx = state.fixture
	return fx ~= nil and fx.pass_thru == 2 and fx.pass_by ~= 0 and fx.pass_to ~= p.id
end

--- A PASS IS NEVER CUT OUT: is outfield player p of the other side from a
-- pass that is alive, the ball free? He is not there for it: it runs on
-- through him (dribble.step), and his swing cannot strike it (kick.lua).
function M.cut_off(state, p)
	if state.ball.owner ~= 0 then
		return false
	end
	local pt = state.cfg.fixture and state.cfg.fixture.ball_through_men
	if not (type(pt) == "number" and pt >= 1) then
		return false -- AT HIS FEET IT IS HIS (the header)
	end
	local t = M.live_pass(state)
	return t ~= 0 and t ~= p.team
end

--- A SHOT RUNS THROUGH HIS OWN SIDE (see the header): is it on? Only in a
-- team match (a config with fixture and take sections) with
-- fixture.shot_through 1.
function M.shot_through_on(cfg)
	local fc = cfg.fixture
	if fc == nil or cfg.take == nil then
		return false
	end
	local v = fc.shot_through
	return type(v) == "number" and v >= 1
end

--- Is the "kick" event e struck toward the goal the kicker's side attacks:
-- its line crosses that goal line no further than fixture.shot_margin
-- outside a post, from no further than fixture.shot_range from the line?
-- Its line is the ball's own as it leaves (if the ball is still on that
-- kick), else the way he faces. (fixture.lua SHOTS: the line a shot is
-- counted by.)
function M.aimed(state, e)
	local p = state.players[e.player]
	local side = p and state.teams[p.team]
	local g = side and state.geom.goals[side.attacks]
	if g == nil then
		return false
	end
	local fc = state.cfg.fixture
	local b = state.ball
	local vx, vy = p.fx, p.fy
	if b.last_touch == e.player and b.rebound == 0 and b.held_by == 0 and b.owner == 0 and b.in_goal == 0 and (b.vx ~= 0 or b.vy ~= 0) then
		vx, vy = b.vx, b.vy
	end
	local toward = g.side * vx
	local gap = state.geom.half_length - g.side * e.x
	if not (toward > 0) or gap < 0 or not (gap <= fc.shot_range) then
		return false
	end
	local y_at = e.y + vy * gap / toward
	if y_at < 0 then
		y_at = -y_at
	end
	return y_at <= state.geom.post_y + fc.shot_margin
end

-- (kick.lua's and head.lua's names, as plain strings: this module is below them)
local NOT_SHOTS = { pass = true, punt = true }

--- A SHOT RUNS THROUGH HIS OWN SIDE: is the "kick" event e such a shot (see
-- the header)? Only with the rule on, by an outfield man.
function M.through_shot(state, e)
	if not M.shot_through_on(state.cfg) then
		return false
	end
	local p = state.players[e.player]
	if p == nil or p.role ~= "outfield" or e.through == true or e.header == "clear" or e.header == "pass" then
		return false
	end
	if e.open ~= true and NOT_SHOTS[e.style] then
		return false
	end
	return M.aimed(state, e)
end

--- A SHOT RUNS THROUGH HIS OWN SIDE: is the shot struck by player id still
-- on its way (see the header: not yet over)?
function M.shot_alive(state, id)
	local b = state.ball
	if id == 0 or b.last_touch ~= id or b.rebound ~= 0 or b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 then
		return false
	end
	local fx = state.fixture
	if fx == nil or fx.restart ~= nil or (fx.out_wait or 0) > 0 then
		return false
	end
	if b.z <= 0 and b.vz == 0 then
		local v = state.cfg.fixture.loose_speed
		if not (v > 0) then
			v = 0
		end
		if b.vx * b.vx + b.vy * b.vy < v * v then
			return false -- a loose ball now
		end
	end
	return true
end

--- A SHOT RUNS THROUGH HIS OWN SIDE: the side whose shot is on its way now
-- (1 or 2), 0 for none or with the rule off. On the tick a ball is
-- struck, before the mode has read the kick, the last kick of this tick
-- decides; else state.fixture.shot_by, while that shot is alive.
function M.live_shot(state)
	if not M.shot_through_on(state.cfg) then
		return 0
	end
	local ev = state.events
	local by = 0
	local seen = false
	for i = #ev, 1, -1 do
		local e = ev[i]
		if e.type == "kick" then
			seen = true
			if M.through_shot(state, e) then
				by = e.player
			end
			break
		end
	end
	if not seen then
		local fx = state.fixture
		by = fx and fx.shot_by or 0
	end
	if by == 0 or not M.shot_alive(state, by) then
		return 0
	end
	return state.players[by].team
end

--- A SHOT RUNS THROUGH HIS OWN SIDE: is outfield player p of the side whose
-- shot is on its way, and not playing it on purpose (no kick swing open)?
-- Then he is not there for it.
function M.shot_through_him(state, p)
	if p.swing_ticks > 0 then
		return false -- his press: he means to play it
	end
	local t = M.live_shot(state)
	return t ~= 0 and t == p.team
end

--- A PASS RUNS ON PAST HIM (team match, fixture.intercept_radius; the
-- owner, 25 Nov 2026: "the defender should NOT have intercepted that pass!
-- he wasn't in the right place to do so. unless it is diectly at his feet
-- that should go beyond him to the next player"). A free ball last played by
-- the OTHER side and moving at fixture.intercept_speed or more is his only
-- where its path comes within intercept_radius of him (never more than
-- gather_radius; it may be less than his body: his feet, not his
-- shoulders), not within the whole gather zone: to cut a pass out he has
-- to be in its way. His own side's ball, and any
-- slower ball, is gathered as ever. No fixture section (the kick-about),
-- or intercept_radius 0: the gather zone as it always was.
local function cut_zone(state, p, b, reach, body)
	local fc = state.cfg.fixture
	if fc == nil then
		return reach
	end
	local r = fc.intercept_radius
	if type(r) ~= "number" or r <= 0 then
		return reach
	end
	local q = state.players[b.last_touch]
	if q == nil or q.team == p.team then
		return reach
	end
	local v = fc.intercept_speed or 0
	if b.vx * b.vx + b.vy * b.vy < v * v then
		return reach
	end
	if r > reach then
		r = reach
	end
	return r
end

-- Is player p one of the men in the wall of a free kick still standing
-- (plan 69, match/sim/free_kick.lua)? His whole body is in the ball's way,
-- whatever its pace: there is no gap between two men shoulder to shoulder.
local function in_wall(state, p)
	local fk = state.free_kick
	if fk == nil or fk.hold <= 0 then
		return false
	end
	local w = fk.wall
	for i = 1, #w do
		if w[i] == p.id then
			return true
		end
	end
	return false
end

-- THE COMPUTER'S MEN TOO (see the header): is player p one of them?
local function cpus(state, p)
	local cfg = state.cfg
	return (cfg.dribble.steer_cpu or 0) >= 1 and cfg.dribble.sticky >= 1 and p.role == "outfield" and M.no_deflect(cfg) and not persons(state, p)
end

-- HE IS RUN ONTO IT: how near a loose ball is at a person's man's feet, his to take where
-- he stands: his carry spot (and a hair, for a ball put exactly on it), or his body.
local function feet_reach(dc, body)
	local reach = length(dc.carry_distance) + 1e-9
	if reach < body then
		reach = body
	end
	return reach
end

-- IT CATCHES HIM UP (see the header), for a free ball at (rx, ry) from
-- player p going (wx, wy) to him, that he could gather from `zone` at t
-- into this tick. Returns 0 (not one: the gather as it was), 1 (it rolls
-- on this tick), or 2 and the time into the tick it is his at (his foot
-- brings it round from there).
local CATCH_COS = 0.70710678 -- (45 degrees)
local function catch_up(dc, p, b, zone, rx, ry, wx, wy, t, dt)
	if not ((dc.catch_up or 0) >= 1) or dc.sticky < 1 then
		return 0
	end
	local ux, uy = p.fx, p.fy -- the way he runs, or faces standing
	local sp = sqrt(p.vx * p.vx + p.vy * p.vy)
	if sp > 0 then
		ux, uy = p.vx / sp, p.vy / sp
	end
	local bv = sqrt(b.vx * b.vx + b.vy * b.vy)
	if not (bv > 0) or not (b.vx * ux + b.vy * uy >= bv * CATCH_COS) then
		return 0 -- not going his way
	end
	local dist = length(dc.carry_distance)
	local lead = rx * ux + ry * uy
	if lead >= dist then
		return 0 -- ahead of his feet already
	end
	local gain = wx * ux + wy * uy -- how fast it gains on him
	if not (gain > 0) then
		return 2, t -- it will not come level: his where it lies
	end
	local tc = (dist - lead) / gain
	if tc <= dt then
		-- level with his carry spot inside this tick: his there, if that is within his reach
		local cx, cy = rx + wx * tc, ry + wy * tc
		if cx * cx + cy * cy <= zone * zone then
			return 2, tc
		end
		return 2, t
	end
	local nx, ny = rx + wx * dt, ry + wy * dt
	if nx * nx + ny * ny <= zone * zone and (lead < 0 or tc <= whole(dc.steer_touch_ticks or 0, 1) * dt) then
		return 1 -- still his to take next tick: it rolls on
	end
	return 2, t -- passing wide of him, or too slow past his heels: his where it lies
end

-- HE DOES NOT LET IT BY (see the header): the time into this tick a free ball
-- at (rx, ry) from player p, going (wx, wy) to him, is as near him as it will
-- come, within `wide` of him and too quick for him to run down; else -1.
local function going_by(state, p, b, wide, rx, ry, wx, wy, ww, dt)
	local top = player.pace(state, p)
	if not (ww > 0) or not (b.vx * b.vx + b.vy * b.vy > top * top) then
		return -1 -- (he catches it up)
	end
	local t = -(rx * wx + ry * wy) / ww
	if t > dt then
		return -1 -- still coming nearer
	elseif t < 0 then
		t = 0
	end
	local cx, cy = rx + wx * t, ry + wy * t
	if cx * cx + cy * cy <= wide * wide then
		return t
	end
	return -1
end

--- HE IS RUN ONTO IT (see the header): the way player p, whose pad pushes
-- him way `dir`, is run this tick instead: the nearest of the 8 ways and the
-- unit vector (as player.move takes them), or nil for his pad's own.
function M.steer(state, p, dir, pad)
	local cfg = state.cfg
	local dc = cfg.dribble
	if dc.sticky < 1 then
		return nil
	end
	local pushed = dir ~= nil and dir >= 1 and dir <= 8
	local b = state.ball
	if b.owner ~= 0 or b.held_by ~= 0 or b.in_goal ~= 0 or p.touch_cooldown > 0 or not (b.z <= dc.gather_height) then
		return nil
	end
	if state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0 then
		return nil
	end
	local body = length(cfg.player.body_radius) + cfg.ball.radius
	local reach = length(dc.gather_radius)
	if reach < body then
		reach = body
	end
	local far = length(dc.steer_radius or 0)
	local rx, ry = b.x - p.x, b.y - p.y
	local dd = rx * rx + ry * ry
	local cpu = cpus(state, p)
	if cpu then
		far = reach -- THE COMPUTER'S MEN TOO: from where he used to gather it
		if not (dd <= far * far) then
			return nil
		end
	elseif not (far > reach) or not (dd <= far * far) or not persons(state, p) then
		return nil
	end
	-- (a ball already at his feet he has where he stands, M.step's own reach for him: he is
	-- not run at it. He was, for a tick, and then took a dozen more to stop: a man standing
	-- with a loose ball on his carry spot went 1.4 m with it before he could shoot)
	local feet = feet_reach(dc, body)
	if dd <= feet * feet then
		return nil
	end
	if not cpu and not pushed and not (dd <= reach * reach) then
		return nil -- (his stick let go: only to a ball within gather_radius)
	end
	if M.shot_through_him(state, p) or (M.no_deflect(cfg) and M.not_there(state, p)) or M.cut_off(state, p) or cut_zone(state, p, b, reach, body) ~= reach then
		return nil
	end
	-- to where it will be when he gets there
	local top = player.pace(state, p)
	local t = (top > 0) and sqrt(dd) / top or 0
	local tx, ty = rx + b.vx * t, ry + b.vy * t
	local n = sqrt(tx * tx + ty * ty)
	if not (n > 1e-6) then
		return nil
	end
	tx, ty = tx / n, ty / n
	if pushed and not cpu then
		local sx, sy = pad.ux, pad.uy
		if sx == nil then
			sx, sy = trig.dir_vec(dir)
		end
		if not (tx * sx + ty * sy > 0) then
			return nil -- (pushed away from it: he leaves it)
		end
	end
	local way = trig.dir_index(tx, ty)
	if way < 1 then
		return nil
	end
	if not pad.any then
		return way -- (a stick on the 8 ways: he is run at it on the nearest of them, tick by tick)
	end
	return way, tx, ty
end
player.steer = M.steer -- (player.lua cannot ask for this file: it is asked for here)

--- World step 5 for one outfield player, after kick.step found no strike.
-- `swinging` is true while a kick swing is open: his foot is busy, so he
-- gathers nothing (a ball he already owns stays his, and his body is still
-- solid). Returns true if he owns or played the ball this tick.
function M.step(state, p, swinging)
	local b = state.ball
	-- (out of play, its restart waiting: nobody's, as a ball in a net; fixture.lua THE BALL RUNS ON)
	if b.held_by ~= 0 or b.in_goal ~= 0 or (state.fixture ~= nil and state.fixture.out_wait ~= nil and state.fixture.out_wait > 0) then
		if b.owner ~= 0 then
			M.release(state, nil)
		end
		return false
	end
	if b.owner == p.id then
		control(state, p, b)
		return true
	end
	if b.owner ~= 0 and state.cfg.take ~= nil then
		return take.step(state, p, M) -- team match: an owned ball is taken cleanly, never knocked loose (take.lua)
	end
	local cooling = p.touch_cooldown > 0
	if cooling and b.last_touch == p.id and b.rebound == 0 then
		return false -- the ball he has just played, still on its way out
	end
	if M.shot_through_him(state, p) then
		return false -- A SHOT RUNS THROUGH HIS OWN SIDE: he is not there for it
	end
	local cfg = state.cfg
	local nd = M.no_deflect(cfg)
	if nd and (b.owner ~= 0 or M.not_there(state, p)) then
		return false -- THE BALL NEVER HITS A MAN: he is not there for it
	end
	local dc = cfg.dribble
	local pc = cfg.player
	local dt = state.dt
	local rx, ry = b.x - p.x, b.y - p.y
	local wx, wy = b.vx - p.vx, b.vy - p.vy
	local ww = wx * wx + wy * wy
	local closing = sqrt(ww)

	-- Too far for anything to happen this tick? The gather zone is never
	-- smaller than his body: a ball he can gather is gathered before it could
	-- bounce off him.
	local body = length(pc.body_radius) + cfg.ball.radius
	local reach = length(dc.gather_radius)
	if reach < body then
		reach = body
	end
	-- (HE IS RUN ONTO IT, THE BALL NEVER COMES TO HIM: a person's man has it only at his feet)
	local person = persons(state, p)
	local cpu = not person and cpus(state, p)
	local run_on = dc.sticky >= 1 and ((person and length(dc.steer_radius or 0) > reach) or cpu)
	if run_on then
		reach = feet_reach(dc, body)
	end
	-- (HE DOES NOT LET IT BY: the man it is for, out to gather_radius)
	local wide = 0
	if cpu and (dc.stretch or 0) >= 1 and state.fixture.pass_to == p.id and state.fixture.pass_team == p.team then
		wide = length(dc.gather_radius)
	end
	local range = reach + closing * dt
	local near = rx * rx + ry * ry <= range * range
	if not near then
		range = wide + closing * dt
		if not (wide > reach) or not (rx * rx + ry * ry <= range * range) then
			return false
		end
	end
	if M.cut_off(state, p) then
		return false -- A PASS IS NEVER CUT OUT: their pass runs on through him
	end

	-- 1. Gather: a free ball near his feet, at any angle. (THE BALL NEVER
	-- HITS A MAN: also one higher, below his height, or while his foot is
	-- busy, where its path meets his body.)
	local low = b.z <= dc.gather_height
	local by_body = nd and (swinging or not low) and b.z < pc.body_height
	if by_body and not low and over_him(state, p) then
		by_body = false -- THE LOFTED THROUGH BALL FLIES ON (plan 84)
	end
	if b.owner == 0 and not cooling and ((not swinging and low) or by_body) then
		local zone = reach
		if by_body or in_wall(state, p) then
			zone = body
		else
			zone = cut_zone(state, p, b, reach, body) -- A PASS RUNS ON PAST HIM
		end
		local t = near and entry_time(rx, ry, wx, wy, zone, dt) or -1
		if near and t < 0 and run_on and zone == reach then
			-- (HE IS RUN ONTO IT: a ball that lay at his feet as the tick began is his,
			-- though his first step was away from it. He is put back on the ball with
			-- it loose on his carry spot, the very edge of his feet: pushed across or
			-- back on that tick he left it lying there)
			local sx, sy = rx + p.vx * dt, ry + p.vy * dt
			if sx * sx + sy * sy <= zone * zone then
				t = 0
			end
		end
		local caught, far = false, nil
		if t >= 0 and nd and not person and (zone == reach or by_body) and p.role == "outfield" then
			-- IT CATCHES HIM UP: it rolls on, or it is his at his feet
			local how, at = catch_up(dc, p, b, zone, rx, ry, wx, wy, t, dt)
			if how == 1 then
				return false
			elseif how == 2 then
				t, caught = at, true
			end
		end
		if t < 0 and wide > reach and low and not by_body and zone == reach then
			-- HE DOES NOT LET IT BY: it is as near him as it will come
			t = going_by(state, p, b, wide, rx, ry, wx, wy, ww, dt)
			caught = t >= 0
			if caught then
				local cx, cy = rx + wx * t, ry + wy * t
				far = 2 * sqrt(cx * cx + cy * cy) / reach -- (it has to come across him, and his run, as well)
			end
		end
		if t >= 0 then
			-- His foot meets it where its path comes into the zone, (ox, oy)
			-- further on.
			local ox, oy = b.vx * t, b.vy * t
			local ex, ey = b.x + ox, b.y + oy
			if (ox ~= 0 or oy ~= 0) and not open_way(state, b, ex, ey) then
				-- it is about to hit something before it gets there: nothing
				-- for him to do yet, what comes back off that is a new ball
				return false
			end
			local geom = state.geom
			local zc = b.z + cfg.ball.radius
			if not pitch.net_between(geom, geom.goals[pitch.goal_index(ex)], p.x, p.y, zc, ex, ey, zc) then
				local vx0, vy0 = b.vx, b.vy
				local e = gather(state, p, b, ox, oy)
				if caught or (run_on and (cpu or not by_body)) then
					-- HIS FOOT BRINGS IT ROUND (the computer's man's from his body too: one
					-- taken out of the air drops to his feet, it is not put there)
					drag_begin(state, p, b, vx0, vy0, far)
				end
				if by_body then
					e.body = true
					if not low then
						p.up_t = state.tick -- (plan 83, head.lua: taken out of the air)
					end
				end
				control(state, p, b, ox, oy)
				return true
			end
		end
	end
	if nd then
		return false -- THE BALL NEVER HITS A MAN: no body contact
	end

	-- 2. Body contact: a ball he cannot gather (too high, locked out, foot
	-- busy, or somebody else's) that meets his body bounces off it.
	if b.z < pc.body_height and ww > 0 then
		local t = entry_time(rx, ry, wx, wy, body, dt)
		-- Trapped: inside his body, closing on his middle, with no room to
		-- bounce. Where he stands now, then where he stood before this tick's
		-- step (p.vx, p.vy are the movement he really made).
		local jammed, ox, oy = false, 0, 0
		if t == 0 then
			jammed, ox, oy = trapped(state, p, b, p.x, p.y, rx, ry, body)
		end
		if not jammed and (p.vx ~= 0 or p.vy ~= 0) then
			local qx, qy = rx + p.vx * dt, ry + p.vy * dt
			if qx * qx + qy * qy <= body * body then
				jammed, ox, oy = trapped(state, p, b, p.x - p.vx * dt, p.y - p.vy * dt, qx, qy, body)
			end
		end
		if jammed and wx * ox + wy * oy < 0 then
			-- it goes with him, but not into what is behind it
			if b.owner ~= 0 then
				M.release(state, "contact")
			end
			local into = p.vx * ox + p.vy * oy
			if into < 0 then
				into = 0
			end
			b.vx, b.vy = p.vx - into * ox, p.vy - into * oy
			b.last_touch = p.id -- (not ball.played: ball.rebound stays, so his body stays solid for it)
			b.at_ticks = 0
			return true
		end
		if t >= 0 and rx * wx + ry * wy < 0 then
			local nx, ny
			if t > 0 then
				nx, ny = (rx + wx * t) / body, (ry + wy * t) / body
			else
				local dist, ok
				nx, ny, dist, ok = vec.normalize(rx, ry)
				if not ok or dist <= 0 then
					nx, ny = -wx / closing, -wy / closing
				end
			end
			local wn = wx * nx + wy * ny
			if wn < 0 then
				if b.owner ~= 0 then
					M.release(state, "contact") -- knocked off its owner
				end
				local keep = clamp(1 - dc.body_friction, 0, 1)
				local bounce = clamp(dc.body_restitution, 0, 1)
				local tx, ty = wx - wn * nx, wy - wn * ny
				b.vx = p.vx + tx * keep - bounce * wn * nx
				b.vy = p.vy + ty * keep - bounce * wn * ny
				ball.played(b, p.id)
				b.at_ticks = 0
				if -wn >= cfg.ball.contact_event_speed then
					emit(state, p, b, "deflect")
				end
				return true
			end
		end
	end
	return false
end

--- World step 7, right after ball.step: an owned ball that met a post, the
-- bar, a net or a wall (ball.rebound), went into a goal or into a keeper's
-- hands is no longer owned.
function M.after_ball(state)
	local b = state.ball
	if b.owner == 0 then
		return
	end
	if b.in_goal ~= 0 or b.held_by ~= 0 then
		M.release(state, nil)
	elseif b.rebound ~= 0 then
		M.release(state, "contact")
	end
end

return M
