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
--   "open": nothing, the four stands are four buildings. (To come: "round", the two
--   stands joined by one that goes round the corner, its rows curved.)
--
-- and what stands about it: its floodlight pylons.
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

M.STANDS = {
	-- one tier, as deep as the spike's four have been
	terrace = { tiers = { { rows = 11, rise = 0.78, run = 1.1 } } },
	-- a small one: a few rows
	low = { tiers = { { rows = 5, rise = 0.78, run = 1.1 } } },
	-- one tall tier
	kop = { tiers = { { rows = 20, rise = 0.85, run = 1.1 } } },
	-- two tiers, the upper one steeper, behind a wall
	two_tier = { tiers = { { rows = 9, rise = 0.7, run = 1.1 }, { rows = 8, rise = 0.95, run = 1.1, lift = 3.2 } } },
}

M.GROUNDS = {
	-- four stands of one tier, the corners open, a pylon in each (what the spike has had)
	four_stands = {
		far = { stand = "terrace", fans = "home" },
		near = { stand = "terrace", fans = "away" },
		-- (away: that much of it, at the away fans' end, is theirs)
		left = { stand = "terrace", fans = "home", away = 0.2 },
		right = { stand = "terrace", fans = "home", away = 0.2 },
		corners = "open",
		pylons = true,
	},
	-- TWO TO TRY THE BUILDING WITH (no one's ground: for pictures, tools/shot.mjs stadium=).
	-- A small club's: one short stand at the halfway line, a few rows behind one goal,
	-- nothing on the other two sides, no floodlights worth the name
	small = {
		far = { stand = "low", fans = "home" },
		right = { stand = "low", fans = "home", span = { 0.3, 0.7 } },
		corners = "open",
		pylons = false,
	},
	-- A big club's: two tiers along both sides, a tall home end
	big = {
		far = { stand = "kop", fans = "home" },
		near = { stand = "terrace", fans = "away" },
		left = { stand = "two_tier", fans = "home", away = 0.15 },
		right = { stand = "two_tier", fans = "home" },
		corners = "open",
		pylons = true,
	},
}

-- The ground a match is played at when nothing says where (to come: the home side's own)
M.DEFAULT = "four_stands"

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
	if where ~= "near" then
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
