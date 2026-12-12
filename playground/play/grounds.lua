-- THE GROUNDS: what stadium a match is played in, as a description. play/stadium.lua
-- builds whichever one it is given; nothing here is drawn or built, it is only said.
--
-- A ground is made of three kinds of thing, each said by itself:
--
--   A STAND'S SHAPE (M.STANDS): what a stand is like cut through from its front to its
--   back, whichever side of the pitch it is on and however long it is. It is one TIER or
--   more, front to back. A tier is so many rows, each `rise` higher than the one in front
--   and `run` deep. A tier behind another begins `lift` above that one's back row (the
--   wall between them), after a walkway `walk` deep. So a bigger stand is more rows, a
--   steeper one more rise, a taller tier more rows in it, and a stand of two or three
--   tiers is two or three in the list.
--
--   WHERE THE STANDS ARE (a ground's far, near, left, right): the pitch's four sides as
--   the match's camera has them: far is the end at the top of the screen, near the one at
--   the bottom. Each is a stand's shape by name, and whose fans are in it; or is left
--   out, and that side has no stand. `span` is how much of the side it is along, from 0
--   to 1 (left out: all of it).
--
--   THE CORNERS (a ground's corners): what is between one side's stand and the next's.
--   "open": nothing, the four stands are four buildings. "round": the two stands joined
--   by one that goes round the corner, its rows curved, one stand's shape turning into
--   the other's on the way (corner_radius: how wide the curve of its front is). All four
--   the same, or each by name: corners = { far_left = "round", near_right = "open", ... }.
--   A corner can be round only where both its stands are, the whole of their sides.
--
--   THE SHELL (a ground's shell): what it looks like from outside, round the backs of its
--   stands. "concourse": a wide flat concourse behind each stand's back rows, with one
--   wall down to the ground. It goes on round a round corner; at an open corner it is cut
--   in, each stand's ending where the stand does (play/stadium.lua THE SHELL). Left out: each stand's back is a clad wall. Only a ground
--   with a stand the whole of every side has one.
--
-- Sizes are the match's metres (a man is 2.69 tall), as play/stadium.lua's are.
local M = {}

-- A STAND SEEN FROM BEHIND. The match's camera looks at the far stand and the two at the
-- sides as their rows climb away from it, or across it; it looks down the near stand's
-- from behind, as they climb towards it, and they close up on the screen. So the stand
-- at the near end is built another way to look the same: its rows much shallower and
-- deeper, and a few more of them (play/stadium.lua has the sums). A shape says its own
-- (`near`), or it is worked out from the shape by this:
local NEAR = { rows = 13 / 11, rise = 0.2 / 0.78, run = 1.8 / 1.1 }
-- A TRY-OUT (branch true-near-end; the owner, 12 Dec 2026: "we kind of lower the height
-- of the roof part of the stadium on the bottom section, in order to show more of the
-- crowd. I'd like to see it without that. so as a true 3D view at that angle. just to
-- see what its like for each stadium"): the near end's stand is built as every other
-- side's is, its own shape and its own height, and the camera sees what it sees of it.
M.NEAR_AS_BUILT = true

M.STANDS = {
	-- one tier, as deep as the spike's four have been
	terrace = { tiers = { { rows = 11, rise = 0.78, run = 1.1 } } },
	-- a small one: a few rows
	low = { tiers = { { rows = 5, rise = 0.78, run = 1.1 } } },
	-- one tall tier (no ground has it now)
	kop = { tiers = { { rows = 20, rise = 0.85, run = 1.1 } } },
	-- two tiers, the upper one steeper, behind a wall
	two_tier = { tiers = { { rows = 9, rise = 0.7, run = 1.1 }, { rows = 8, rise = 0.95, run = 1.1, lift = 3.2 } } },
}

M.GROUNDS = {
	-- four stands of one tier, the corners open (what the spike has had)
	four_stands = {
		far = { stand = "terrace", fans = "home" },
		near = { stand = "terrace", fans = "away" },
		-- (away: that much of it, at the away fans' end, is theirs)
		left = { stand = "terrace", fans = "home", away = 0.2 },
		right = { stand = "terrace", fans = "home", away = 0.2 },
		corners = "open",
		shell = "concourse",
	},
	-- the same four stands, joined round every corner
	bowl = {
		far = { stand = "terrace", fans = "home" },
		near = { stand = "terrace", fans = "away" },
		left = { stand = "terrace", fans = "home", away = 0.2 },
		right = { stand = "terrace", fans = "home", away = 0.2 },
		corners = "round",
		shell = "concourse",
	},
	-- TWO TO TRY THE BUILDING WITH (no one's ground: for pictures, tools/shot.mjs stadium=).
	-- A small club's: one short stand at the halfway line, a few rows behind one goal,
	-- nothing on the other two sides
	small = {
		far = { stand = "low", fans = "home" },
		right = { stand = "low", fans = "home", span = { 0.3, 0.7 } },
		corners = "open",
	},
	-- A big club's: two tiers on all four sides and round every corner, so that the wall
	-- between the tiers runs right round the ground. (Its ends were a tall single tier and a
	-- terrace, and the owner, 12 Dec 2026: the sides' tiers "go off at a weird angle and
	-- then vanish" at the corners; "add those tiers to the top and bottom".)
	big = {
		far = { stand = "two_tier", fans = "home" },
		near = { stand = "two_tier", fans = "away" },
		left = { stand = "two_tier", fans = "home", away = 0.15 },
		right = { stand = "two_tier", fans = "home" },
		corners = "round",
		shell = "concourse",
	},
}

-- The ground a match is played at when nothing says where (to come: the home side's own)
M.DEFAULT = "four_stands"

-- The grounds in the order GROUND under MENU goes round them (GROUNDS has none), each with
-- what that button calls it. A ground added above is added here too, or MENU never gets to it.
M.ORDER = {
	{ "four_stands", "4 STANDS" }, -- (FOUR STANDS is too wide for the button)
	{ "bowl", "BOWL" },
	{ "small", "SMALL" },
	{ "big", "BIG" },
}

--- The ground after that one in ORDER (after the last, the first; nil: the default), and
-- what MENU calls it
function M.next(name)
	local _, at = M.at(name)
	for i, g in ipairs(M.ORDER) do
		if g[1] == at then
			local n = M.ORDER[i % #M.ORDER + 1]
			return n[1], n[2]
		end
	end
	return M.ORDER[1][1], M.ORDER[1][2]
end

--- What MENU calls the ground of that name (nil: the default)
function M.label(name)
	local _, at = M.at(name)
	for _, g in ipairs(M.ORDER) do
		if g[1] == at then
			return g[2]
		end
	end
	return (at:gsub("_", " "):upper()) -- (one left out of ORDER: its name)
end

--- The ground of that name (or the default one), and its name
function M.at(name)
	if not M.GROUNDS[name] then
		name = M.DEFAULT
	end
	return M.GROUNDS[name], name
end

--- A stand's shape as it is built on that side ("far", "near", "left" or "right"): its
-- tiers, front to back
function M.shape(stand, where)
	local s = type(stand) == "table" and stand or M.STANDS[stand]
	assert(s, "no stand called " .. tostring(stand))
	if where ~= "near" or M.NEAR_AS_BUILT then
		return s
	end
	if s.near then
		return s.near
	end
	local tiers = {}
	for i, t in ipairs(s.tiers) do
		tiers[i] = { rows = math.floor(t.rows * NEAR.rows + 0.5), rise = t.rise * NEAR.rise, run = t.run * NEAR.run,
			lift = t.lift and t.lift * NEAR.rise, walk = t.walk }
	end
	s.near = { tiers = tiers, front = s.front }
	return s.near
end

return M
