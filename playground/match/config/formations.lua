-- match/config/formations.lua
-- Team shapes for the team match mode (match/sim/fixture.lua), authored in
-- this project from football itself: a formation is nothing but a list of
-- home positions, one per outfield player (the keeper is not in it). Plain
-- data, read by match/api.lua, which hands the numbers to the mode; the
-- simulation never requires this file.
--
-- A home is { along, across }, normalised to the pitch as the team sees it:
--   along   0 = its own goal line, 1 = the goal line it attacks (0.5 = the
--           halfway line). These are the kick-off positions, so every home is
--           in the team's own half (along below 0.5).
--   across  -1 = its own right touchline, +1 = its own left one (looking at
--           the goal it attacks), 0 = the middle.
-- The other team is the same shape turned round (both numbers mirrored), so
-- a formation means the same to either side.
--
-- THREE PHASES (plan 54). A home may also carry three anchors, each
-- { along, across } on the same scale (along may go past 0.5):
--   def  where he stands with the ball in his side's own third
--   mid  with the ball in the middle third
--   att  with the ball in the final third
-- In play his place is a weighted blend of the three by how far up the pitch
-- the ball is (match/sim/brains/a/shape.lua), so a formation is a shape for
-- each phase and a smooth move between them, and the lines need not be
-- rows: a full-back can be tucked in when defending and high and wide when
-- attacking. A formation without them plays from its kick-off spots,
-- stretched.
--
-- SEGMENTS AND A PERSON'S OWN FORMATION (plan 74, 29 Nov 2026). In each
-- phase, give every spot of the pitch to the man whose anchor is nearest it
-- (a little in from the lines: config fixture.segment_edge): each man gets
-- his own patch, his SEGMENT, the part of the pitch that is his in that
-- phase. A person's own formation is a built-in one plus moves (`custom`
-- below): a move takes a man's anchor in one phase a share of the way from
-- where the built-in formation has it toward the edge of his segment, so he
-- can never be moved into a team-mate's part of the pitch. A move is
-- { along, across }, each -1..1, the same sense as the anchors (along + =
-- up the pitch, toward the goal attacked; across + = toward his own left):
-- { 0, 1 } is all the way to his segment's edge toward his left touchline
-- (config fixture.segment_use of it, so he never stands right on the
-- border), { -0.5, 0 } half way back toward his own goal, { 0.6, 0.6 } that
-- far along the diagonal (a move longer than 1 counts as 1). Every segment
-- is cut round the BUILT-IN anchors, so one man's move never changes
-- another's segment. The kick-off spots do not move. Brain a (and any
-- brain that reads the phase anchors) plays the moved anchors with no
-- other change.
--
-- Names read from the back forward, as football writes them; the digits add
-- up to the number of outfield players, so a name says the team size too
-- (all but "pair", the two-man practice shape of plan 56).
-- The player whose home is furthest forward (the first of them in the list on
-- a tie) takes the kick-off.

return {

	-- the shape a side gets when it names none, by outfield players a side
	-- (eleven a side only: the owner, 27 Nov 2026, "remove all small sided
	-- games". Plan 55)
	default = {
		[2] = "pair", -- the practice pair (plan 56), not a small-sided game
		[10] = "4-4-2",
	},

	-- outfield players a side -> name -> homes
	shapes = {
		-- the practice pair (plan 56): the rig's "Practice" set-up, a person and
		-- one computer team-mate against a lone keeper (the other side's
		-- outfield players are out: fixture.hide_side), to work on passing and
		-- shooting with exactly match day's rules and config. NOT a
		-- small-sided game: those were removed on purpose (plan 55), and the
		-- rig never lists this among its formations (it lists 10 a side).
		[2] = {
			["pair"] = {
				{ 0.42, 0.30, def = { 0.30, 0.35 }, mid = { 0.55, 0.35 }, att = { 0.82, 0.30 } }, -- the team-mate
				{ 0.46, -0.10, def = { 0.34, -0.30 }, mid = { 0.60, -0.30 }, att = { 0.86, -0.25 } }, -- the person, takes the kick-off
			},
		},
		-- eleven a side (ten outfield and a keeper). Depths are staggered a
		-- little so nobody stands straight behind another. Each has its three
		-- phases.
		[10] = {
			["4-4-2"] = { -- a back four, a midfield four, two up
				{ 0.12, -0.78, def = { 0.14, -0.56 }, mid = { 0.29, -0.80 }, att = { 0.46, -0.84 } }, -- right back
				{ 0.10, -0.26, def = { 0.11, -0.18 }, mid = { 0.24, -0.26 }, att = { 0.38, -0.28 } }, -- centre-back
				{ 0.10, 0.26, def = { 0.11, 0.18 }, mid = { 0.24, 0.26 }, att = { 0.38, 0.28 } }, -- centre-back
				{ 0.12, 0.78, def = { 0.14, 0.56 }, mid = { 0.29, 0.80 }, att = { 0.46, 0.84 } }, -- left back
				{ 0.27, -0.80, def = { 0.29, -0.64 }, mid = { 0.52, -0.84 }, att = { 0.76, -0.88 } }, -- right midfield
				{ 0.25, -0.27, def = { 0.25, -0.20 }, mid = { 0.45, -0.24 }, att = { 0.60, -0.20 } }, -- central midfield, the one who sits
				{ 0.25, 0.27, def = { 0.28, 0.22 }, mid = { 0.51, 0.26 }, att = { 0.70, 0.24 } }, -- central midfield, the one who goes
				{ 0.27, 0.80, def = { 0.29, 0.64 }, mid = { 0.52, 0.84 }, att = { 0.76, 0.88 } }, -- left midfield
				{ 0.43, 0.18, def = { 0.46, 0.20 }, mid = { 0.66, 0.20 }, att = { 0.82, 0.22 } }, -- second striker
				{ 0.46, -0.16, def = { 0.54, -0.14 }, mid = { 0.73, -0.16 }, att = { 0.88, -0.14 } }, -- striker, takes the kick-off
			},
			["4-3-3"] = { -- a back four, a midfield three, a front three
				{ 0.12, -0.78, def = { 0.14, -0.56 }, mid = { 0.29, -0.80 }, att = { 0.46, -0.80 } }, -- right back
				{ 0.10, -0.26, def = { 0.11, -0.18 }, mid = { 0.24, -0.26 }, att = { 0.38, -0.28 } }, -- centre-back
				{ 0.10, 0.26, def = { 0.11, 0.18 }, mid = { 0.24, 0.26 }, att = { 0.38, 0.28 } }, -- centre-back
				{ 0.12, 0.78, def = { 0.14, 0.56 }, mid = { 0.29, 0.80 }, att = { 0.46, 0.80 } }, -- left back
				{ 0.22, 0.0, def = { 0.22, 0.0 }, mid = { 0.41, 0.0 }, att = { 0.56, 0.0 } }, -- holding midfielder
				{ 0.29, -0.40, def = { 0.29, -0.34 }, mid = { 0.52, -0.38 }, att = { 0.70, -0.36 } }, -- right of the midfield three
				{ 0.29, 0.40, def = { 0.29, 0.34 }, mid = { 0.52, 0.38 }, att = { 0.70, 0.36 } }, -- left of the midfield three
				{ 0.42, -0.72, def = { 0.42, -0.66 }, mid = { 0.68, -0.82 }, att = { 0.84, -0.78 } }, -- right wing
				{ 0.42, 0.72, def = { 0.42, 0.66 }, mid = { 0.68, 0.82 }, att = { 0.84, 0.78 } }, -- left wing
				{ 0.46, 0.0, def = { 0.54, 0.0 }, mid = { 0.73, 0.0 }, att = { 0.88, 0.0 } }, -- centre-forward, takes the kick-off
			},
			["3-5-2"] = { -- a back three, wing-backs, a midfield three, two up
				{ 0.10, 0.0, def = { 0.10, 0.0 }, mid = { 0.22, 0.0 }, att = { 0.36, 0.0 } }, -- middle centre-back
				{ 0.12, -0.42, def = { 0.12, -0.34 }, mid = { 0.25, -0.44 }, att = { 0.40, -0.46 } }, -- right centre-back
				{ 0.12, 0.42, def = { 0.12, 0.34 }, mid = { 0.25, 0.44 }, att = { 0.40, 0.46 } }, -- left centre-back
				{ 0.26, -0.82, def = { 0.17, -0.72 }, mid = { 0.47, -0.86 }, att = { 0.74, -0.88 } }, -- right wing-back
				{ 0.26, 0.82, def = { 0.17, 0.72 }, mid = { 0.47, 0.86 }, att = { 0.74, 0.88 } }, -- left wing-back
				{ 0.22, 0.0, def = { 0.23, 0.0 }, mid = { 0.41, 0.0 }, att = { 0.56, 0.0 } }, -- holding midfielder
				{ 0.32, -0.30, def = { 0.30, -0.28 }, mid = { 0.54, -0.30 }, att = { 0.70, -0.30 } }, -- right of the midfield three
				{ 0.32, 0.30, def = { 0.30, 0.28 }, mid = { 0.54, 0.30 }, att = { 0.70, 0.30 } }, -- left of the midfield three
				{ 0.43, 0.18, def = { 0.46, 0.20 }, mid = { 0.66, 0.20 }, att = { 0.82, 0.22 } }, -- second striker
				{ 0.46, -0.16, def = { 0.54, -0.14 }, mid = { 0.73, -0.16 }, att = { 0.88, -0.14 } }, -- striker, takes the kick-off
			},
		},
	},

	-- The formation editor (plan 76; match/api.lua api.tactic): the set
	-- positions a man may be given in a phase are his own spot and, along
	-- each of the 8 ways (the four axes and the four diagonals), `steps`
	-- spots evenly out to a whole move (k / steps of the way, k = 1..steps).
	-- 2 = his spot, half way and all the way: 17 spots a man a phase. UP:
	-- finer set positions
	editor = {
		steps = 2,
	},

	-- A person's own formations (SEGMENTS above): outfield players a side ->
	-- name -> { base = a name in `shapes` for as many players, moves = {
	-- [index of the man in the base's list] = { def = { along, across },
	-- mid = ..., att = ... } } }, any of the three phases; a phase left out
	-- is his built-in anchor. Listed after the built-in names
	-- (match/api.lua formations). These three are examples on the 4-4-2,
	-- made big enough to be seen.
	custom = {
		[10] = {
			-- the left midfielder (8) out to the touchline when his side has
			-- the ball in midfield and in the final third
			["4-4-2 wide left"] = {
				base = "4-4-2",
				moves = {
					[8] = { mid = { 0, 1 }, att = { 0, 1 } },
				},
			},
			-- both central midfielders (6 and 7) sit deep in their segments
			-- with the ball in their own third and in midfield, a screen in
			-- front of the back four
			["4-4-2 deep midfield"] = {
				base = "4-4-2",
				moves = {
					[6] = { def = { -0.8, 0 }, mid = { -0.8, 0 } },
					[7] = { def = { -0.8, 0 }, mid = { -0.8, 0 } },
				},
			},
			-- the central midfielder who goes (7) as a box-to-box man: deep in
			-- his segment when his side defends, high in it when it attacks
			["4-4-2 box to box"] = {
				base = "4-4-2",
				moves = {
					[7] = { def = { -0.9, 0 }, att = { 0.9, 0 } },
				},
			},
		},
	},
}
