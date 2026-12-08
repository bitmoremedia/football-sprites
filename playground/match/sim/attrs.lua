-- match/sim/attrs.lua
-- Player attributes, 0..1. There is no "control" (the owner, 28 Nov 2026:
-- "i dont think we need it at all"; the two things it did live under
-- dribbling and passing). Dribbling sets how far a dribbler reaches on a turn
-- (dribble.lua) and, in a team match, his side of a challenge (take.lua, with
-- the challenger's defending); passing sets how far a pass or a punt can
-- stray (kick.lua; never a shot or a finish). The keeper has three ratings
-- (plan 64, keeper.lua): agility, speed and handling.
-- An outfield player has pace and shooting (the owner, 28 Nov 2026: HOW MUCH he
-- has of each, never how well he aims): shares of player.top_speed and of
-- the power kick's and the finish's speed, which are what a 10 has (M.of_top:
-- a 10 is the whole of it, everything below a share of that). Curl is not an
-- attribute: every player has aftertouch.curl_max.
-- A rating n on the 1-to-10 scale a person sees is (n - 1) / 9 here.

local M = {}

--- Attribute value clamped to 0..1 (missing or junk -> the config default,
-- and failing that 0.5).
function M.get(cfg, attrs, name)
	local v = attrs and attrs[name]
	if v == nil and name == "shooting" and attrs then
		v = attrs.power -- shots kept before the rename (28 Nov 2026) hold the rating as "power"
	end
	if type(v) ~= "number" or v ~= v then
		v = cfg.attrs.default[name]
		if type(v) ~= "number" or v ~= v then
			v = 0.5
		end
	end
	if v < 0 then
		v = 0
	elseif v > 1 then
		v = 1
	end
	return v
end

--- HOW MUCH of something a rating gives: in a straight line from `lo` (the
-- value at attribute 0, a rating of 1) to `hi` (attribute 1, a rating of 10).
function M.rated(cfg, attrs, name, lo, hi)
	return lo + (hi - lo) * M.get(cfg, attrs, name)
end

--- A rating as a share of what a 10 has (the owner, 28 Nov 2026: "anything
-- below 10 is a subset of that"): exactly 1 at a rating of 10 (attribute 1),
-- exactly `mid` at a 5 (attribute 4/9, the default) and `lo` at a 1
-- (attribute 0), in a straight line between each pair.
local MID10 = 4 / 9
function M.of_top(cfg, attrs, name, lo, mid)
	local a = M.get(cfg, attrs, name)
	if a >= 1 then
		return 1
	elseif a < MID10 then
		return lo + (mid - lo) * (a / MID10)
	end
	return mid + (1 - mid) * ((a - MID10) / (1 - MID10))
end

--- A rating as a share of the tuned value (dribbling's turn reach): exactly 1 at
-- a rating of 5 (attribute 4/9, the default), in a straight line down to
-- `lo` at a rating of 1 (attribute 0) and up to `hi` at a rating of 10
-- (attribute 1). So a 5 is the player the game was tuned with, to the bit.
local MID = 4 / 9
function M.share(cfg, attrs, name, lo, hi)
	local a = M.get(cfg, attrs, name)
	if a < MID then
		return 1 - (1 - lo) * (1 - a / MID)
	end
	return 1 + (hi - 1) * ((a - MID) / (1 - MID))
end

return M
