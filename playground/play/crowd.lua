-- WHAT THE CROWD SEES of the match: a shot on its way to a goal, and how it ended.
--
-- A NEAR MISS. The owner, 12 Dec 2026: "when a player shoots on or near goal some of the
-- crowd at the relevant end of the pitch stand up. if it goes in, that then becomes the
-- celebrating scene (with those already standing fans then celebrating) but if they miss then
-- those fans slowly sit down", and of sound: "a cheer when a goal scored and an 'oooh' when we
-- have this near miss moment".
--
-- Nothing here changes the match: it is asked after each of its ticks (play/match.lua's
-- step), and looks at the kicks and where the ball is. What it knows is kept in S.crowd, plain
-- numbers, which a replay keeps and puts back with the rest of what is drawn (play/replay.lua
-- VIEW): so a replay has the fans on their feet as they were. main/match_mode.lua tells the
-- fans' meshes (render/stadium.vp THEY STAND FOR A SHOT) and plays the sounds.
--
--   S.crowd[g]      the fans behind goal g of the match's, nil while they are all sat:
--     from          the tick the first of them began to get up
--     team          whose fans: the side that shot (as for a goal, only the side whose moment it is)
--     till          the tick they begin to sit down again (later and later while the shot is on its way)
--     sat           ticks they have been sitting down for. It runs back, quicker, if there is
--                   another shot before they are all down: nobody jumps
--     goal          the tick it went in: they stay up, and the celebration has them from there
--   S.crowd.shot    the shot on its way: { by, team, goal, seen }
--   S.crowd.ooh_at  the tick the crowd's "oooh" is due: OOH_AFTER on from the miss, as a ball
--                   off a post often goes in the next moment (then it is never heard)
--   S.crowd.ooh, S.crowd.cheer   the ticks of the latest of each that was heard
--
-- WHAT IS A SHOT here: a kick for goal as the match has it (its style: not a pass to a man, a
-- through ball, a punt or a clearance), or a header at goal, once its line crosses the goal
-- line within WIDE of a post and it is within RANGE. (The match's own "shot" event counts a long
-- pass up the middle too, and CONTROL HIM has none.)
-- WHAT IS A NEAR MISS: that shot saved, caught, against the post or the bar, or past the
-- post or over the bar by no more than PAST or OVER. One that a man stopped on its way, or
-- that went well wide, has them sit down again without a sound.

local M = {}

-- metres of the match's, and its ticks (105 a second as it is played: play/match.lua SPEED)
M.RANGE = 35      -- m from the goal line: no nearer than this and nobody gets up yet
M.WIDE = 3.0      -- m outside a post that it may be heading
M.PAST = 4.5      -- m outside a post that it may go past and still be a near miss
M.OVER = 3.0      -- m above the bar
M.HOLD = 70       -- ticks they stay up after the miss before the first sits down
M.HOLD_QUIET = 20 -- ... after a shot that was stopped on its way
M.SIT = 325       -- ticks from the first sitting down until all have (render/stadium.vp SINK_SPREAD and SINK, and a few)
M.AGAIN = 4       -- ticks of sitting down undone in a tick, when there is another shot
M.GOAL = 200      -- ticks after a goal that the celebration has every one of them up, arms and all (main/match_mode.lua): these are forgotten
M.OOH_AFTER = 16
M.OOH_APART = 120 -- ticks between two "ooohs" at the least
-- how many of the shooting side's fans get up, by how far they are from that goal (m): so many
-- of them up to NEAR, none beyond FAR
M.MOST, M.NEAR, M.FAR = 0.55, 30, 115

local abs, max, min = math.abs, math.max, math.min

-- Is the "kick" event e one that may be a shot? (A tap that is for nobody may be: in CONTROL
-- HIM every one is.)
local function for_goal(e)
	if e.open or e.through or e.style == "punt" or e.header == "pass" or e.header == "clear" then
		return false
	end
	return e.style ~= "pass" or (e.to or 0) == 0
end

--- The share of the fans that get up at d metres (of the match's) from the goal shot at
function M.share(d)
	return M.MOST * max(0, min(1, (M.FAR - d) / (M.FAR - M.NEAR)))
end

-- the goal a man's side shoots at, and whose fans are with him (in CONTROL HIM the home side's,
-- or at the near goal the away side's, who are behind it: play/match.lua WHICH GOAL)
local function goal_of(S, id)
	local p = S.st.players[id]
	if not p then
		return nil
	end
	local g = S.st.teams[p.team].attacks
	return g, S.about and 3 - g or p.team
end

-- Is the ball, as it goes now, on its way to goal G's line, within `wide` of a post?
local function heading(st, G, wide)
	local b = st.ball
	local toward, gap = G.side * b.vx, st.geom.half_length - G.side * b.x
	if toward <= 0 or gap < 0 or gap > M.RANGE then
		return false
	end
	return abs(b.y + b.vy * gap / toward) <= st.geom.post_y + wide
end

-- the shot is over: a near miss (near) or nothing much
local function over(c, t, near)
	local e = c[c.shot.goal]
	if e and c.shot.seen then
		e.till = t + (near and M.HOLD or M.HOLD_QUIET)
		if near and t - (c.ooh or -M.OOH_APART) >= M.OOH_APART then
			c.ooh_at = t + M.OOH_AFTER
		end
	end
	c.shot = nil
end

--- After a tick of the match (S.events: what happened in it)
function M.tick(S)
	local c = S.crowd
	if not c then
		c = {}
		S.crowd = c
	end
	local st = S.st
	local t, b, geom = st.tick, st.ball, st.geom

	local met = false -- (a keeper's hands, or the woodwork)
	for _, e in ipairs(S.events) do
		if e.type == "kick" and e.player then
			if c.shot then
				over(c, t, false)
			end
			local g, team = goal_of(S, e.player)
			if g and for_goal(e) then
				c.shot = { by = e.player, team = team, goal = g, seen = false }
			end
		elseif e.type == "save" or e.type == "catch" or e.type == "post" then
			met = true
		elseif e.type == "goal" then
			c.cheer, c.ooh_at, c.shot = t, nil, nil
			local s = c[e.goal]
			if s then
				s.goal = t
			end
		end
	end

	local shot = c.shot
	if shot then
		local G = geom.goals[shot.goal]
		if not shot.seen and heading(st, G, M.WIDE) then
			shot.seen = true
			local s = c[shot.goal]
			if s and s.team == shot.team and not s.goal then
				s.till = t + M.HOLD -- (up still, or sitting down: up again)
			else
				c[shot.goal] = { from = t, team = shot.team, till = t + M.HOLD, sat = 0 }
			end
		end
		if c[shot.goal] and shot.seen then
			c[shot.goal].till = t + M.HOLD
		end
		local past = G.side * b.x - geom.half_length
		if met then
			over(c, t, G.side * b.x > 0)
		elseif past > 0 then
			over(c, t, abs(b.y) <= geom.post_y + M.PAST and b.z <= geom.top + M.OVER)
		elseif b.last_touch ~= shot.by or b.owner ~= 0 or b.held_by ~= 0 or (b.vx == 0 and b.vy == 0) then
			over(c, t, false)
		end
	end

	for g = 1, 2 do
		local s = c[g]
		if s then
			if s.goal then
				if t - s.goal > M.GOAL then
					c[g] = nil
				end
			elseif t > s.till then
				s.sat = s.sat + 1
				if s.sat > M.SIT then
					c[g] = nil
				end
			else
				s.sat = max(0, s.sat - M.AGAIN)
			end
		end
	end

	if c.ooh_at and t >= c.ooh_at then
		c.ooh, c.ooh_at = t, nil
	end
end

return M
