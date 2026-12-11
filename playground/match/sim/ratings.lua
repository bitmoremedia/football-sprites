-- match/sim/ratings.lua
-- THE TEST RATINGS OF A TEAM MATCH (plan 70; the owner, 29 Nov 2026: "Whoever
-- I control. Can we also add two new sets of attributes for My Team and Oppo
-- Team, that sets the default setting for all players"). A team match's config
-- has, in attrs, three more sets beside `default`:
--   attrs.team_1, attrs.team_2   that side's players: pace, shooting, heading,
--                                volley, freekicks and passing of its outfield men, and
--                                agility, speed and handling of its keeper
--   attrs.you                    the outfield man a person drives at the moment
--                                (over his side's), and nobody else
-- Each number is a RATING, 1..10 as a person sees it (n is (n - 1) / 9 in
-- the sim, match/sim/attrs.lua), and 0 says nothing: the next set down, in
-- the end attrs.default. While attrs.sides is 1 they are written into every
-- player's own attrs every tick, after the hand-overs and before the brains
-- decide, so a man who is taken over has the driven man's ratings on that
-- tick. attrs.sides 0 (the default): nothing is written and nothing here acts.
-- They are debug values (match/config/tuning.lua `debug`), HOW MUCH a player
-- has and nothing else. (In football-game they were not in a match nobody
-- plays in; here they are, the two sides' acting there: this repo's MENU sets
-- them for either kind of match.)

local M = {}

M.OUTFIELD = { "pace", "shooting", "heading", "volley", "freekicks", "passing" } -- (passing: this repo's, 11 Dec 2026: how wide the funnel of a person's man is, match/sim/funnel.lua HIS AIM)
M.KEEPER = { "agility", "speed", "handling" }

local OUTFIELD, KEEPER = M.OUTFIELD, M.KEEPER

local function value(n)
	if type(n) == "number" and n >= 1 then
		return (n - 1) / 9
	end
	return nil
end

--- World step 2 in the team mode (control.read), after the hand-overs.
function M.apply(state)
	local a = state.cfg.attrs
	if a.sides ~= 1 then
		return
	end
	local you = a.you
	local control = state.control
	local players = state.players
	for i = 1, #players do
		local p = players[i]
		local side = (p.team == 1) and a.team_1 or a.team_2
		local own = p.attrs
		if p.role == "keeper" then
			for k = 1, #KEEPER do
				local name = KEEPER[k]
				own[name] = value(side[name])
			end
		else
			local mine = false
			for c = 1, #control do
				mine = mine or control[c].player == p.id
			end
			for k = 1, #OUTFIELD do
				local name = OUTFIELD[k]
				own[name] = mine and value(you[name]) or value(side[name])
			end
		end
	end
end

return M
