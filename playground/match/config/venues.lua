-- match/config/venues.lua
-- Named venues: override sets for match/api.lua new(), merged UNDER any
-- overrides the shell sends (the shell's own values win). Plain data, read by
-- the controller (match/view/controller.lua), never by the simulation.
-- See _plans/15-playground-pitch.md.
--
-- A venue is ONLY a pitch and a backdrop (the owner's rule, 22 Nov 2026):
-- the size of the pitch, what stands at each end, and where the sandbox puts
-- the ball and the player on it. It never changes how the ball or the
-- players behave: pitches and backdrops swap freely with identical play. The
-- one difference a venue brings is the rebound off an end wall or railing
-- (config ends). controller.VENUE_KEYS lists the only keys a venue may set,
-- and the controller refuses any other.
--
-- A TEAM MATCH takes a venue's backdrop and ends only, never its pitch size
-- (plan 55; the owner, 27 Nov 2026: "make the school playground dimensions
-- match our full size pitch"): eleven a side is played on the full pitch
-- wherever it is (match/view/controller.lua merge_venue). The sizes below are
-- the kick-about's.
--
--   stadium      the defaults: the grass pitch with net goals
--   playground   a school playground: tarmac, the top goal painted on the
--                school wall, the bottom end an iron railing onto the
--                street with the goal posts in it

return {

	stadium = {},

	playground = {
		pitch = {
			-- 0.75 of a 44 m playground along it, as main's pitch is laid out
			-- (plan 10); the goal is the default one, the same as the stadium's
			length = 33.0, -- m, wall to railing
			width = 30.0, -- m
		},
		ends = {
			kind_1 = 2, -- bottom: the railing onto the street
			kind_2 = 1, -- top: the school wall with the painted goal
		},
		sandbox = {
			-- the same distances from the top goal line as the stadium's
			-- spawns (19.5 m out, the player dribble.carry_distance behind the
			-- ball), so a reset gives the same shot. Move them with
			-- pitch.length to keep that.
			ball_spawn_x = -3.0, -- m
			player_spawn_x = -3.86, -- m (-3.86 in this repo, with its carry_distance 0.86; football-game's was -3.3 since plan 91, -3.54 before)
		},
	},
}
