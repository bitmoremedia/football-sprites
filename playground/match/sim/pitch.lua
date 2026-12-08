-- match/sim/pitch.lua
-- Geometry derived from cfg.pitch and cfg.ends. pitch.derive returns a plain table that
-- world keeps in state.geom (re-derived by world.refresh after live tuning).
--
-- Goal frame model (identical at both ends, mirrored by `side`):
--   * Posts are vertical cylinders centred ON the goal line at y = +-post_y,
--     where post_y = goal_width / 2 + post_radius (inner faces goal_width apart).
--   * The bar is a horizontal cylinder whose centre is at height
--     top = bar_height + post_radius (underside bar_height above the grass).
--   * At a net goal the frame BENDS where a post meets the bar (plan 33):
--     the post stands up to bar_height, the bar runs between the inner
--     faces (|y| <= goal_half_width), and a quarter circle of the same tube
--     joins them, its middle line post_radius from the mouth's top corner
--     (+-goal_half_width, bar_height). So the mouth keeps its square corner
--     and the outside of the frame is round, 2 x post_radius in radius.
--     M.frame_point is that middle line; the ball (ball.lua) and
--     touches_frame use it.
--   * The net is a box behind the frame: side panels in the planes
--     y = +-net_y (the MIDDLE of the posts, post_y; plan 36), a roof in the
--     plane z = top and a back panel at goal_depth behind the line.
--   * Two poles stand behind a net goal (plan 36), pole_out outside each
--     post and goals[i].pole_d from the centre line, pole_radius thick and
--     goals[i].pole_h tall: the ball (ball.lua) and the players
--     (player.lua, dribble.lua) hit them. Where they stand and how tall
--     they are is set per end (pitch.pole_back_1/2, pole_height_1/2).
--   * "Whole ball over the line" means the ball's nearest point is beyond
--     plane = half_length + line_width / 2: the outer edge of the goal line,
--     which is centred on the posts. The thickness of the posts does not
--     move it (plan 32): thicker posts grow outward and the bar upward, so
--     the mouth and the line to cross stay the same.
--
-- geom fields:
--   half_length, half_width        m, lines at x = +-half_length, y = +-half_width
--   wall_x, wall_y                 m, sandbox walls at x = +-wall_x, y = +-wall_y
--   post_radius, goal_half_width   m
--   post_y                         m, |y| of the post centres
--   net_y                          m, |y| of the side netting (the posts' centres)
--   pole_y, pole_radius            m, |y| of the poles behind a net goal, and their radius (0: none)
--   bar_height, top                m, underside of the bar / centre of the bar
--   goal_depth                     m
--   goals[1] (the -x end), goals[2] (the +x end), each:
--     side      -1 or +1
--     line_x    x of the goal line (= side * half_length); post and bar centres
--     plane     |x| the whole ball must clear to score (outer edge of the line)
--     back      |x| of the back net
--     back_x    x of the back net (= side * back)
--     kind      M.NET (0) or M.WALL (1), from cfg.ends.kind_1 / kind_2
--     stop      |x| of the solid boundary at this end that a ball or body
--               centre stays its radius inside: wall_x (the run-off wall)
--               for a net goal, half_length (the wall itself) for a wall
--   end_wall_height                m, height of an end wall (cfg.ends.wall_height)
--
-- Wall end (kind M.WALL): a vertical wall stands on the goal line, from the
-- grass to end_wall_height, across the whole width, with the goal PAINTED on
-- it: painted posts centred at y = +-post_y up to a painted bar centred at
-- height top. Nothing stands out from it (no posts, no bar, no net), so
-- plane = back = half_length and back_x = line_x. The ball rebounds off the
-- wall; a strike with the ball's centre inside the paint middles is a goal
-- (ball.lua). For the netting helpers below the wall counts as netting
-- (net_between) and there is no woodwork (wood_between, touches_frame).
--
-- Railing end (kind M.RAIL): an iron railing stands on the goal line across
-- the whole width, its infill a plane from the grass up to the TOP RAIL, a
-- horizontal cylinder of post_radius centred at height top (the crossbar is
-- the stretch of top rail between the posts). The goal posts are real
-- cylinders at y = +-post_y from the grass to the top rail. As for a wall,
-- plane = back = stop = half_length. For the helpers the infill is netting
-- (net_between) and the posts and the whole top rail are woodwork
-- (wood_between, touches_frame).
--   markings (absolute distances from the centre line, for views; laid out
--   flattened along the pitch by the config, plan 10):
--     penalty_area_x, penalty_area_half_width, goal_area_x, goal_area_half_width,
--     penalty_spot_x, line_width
--     centre_circle_rx, centre_circle_ry   m, the centre circle is an oval:
--     penalty_arc_rx, penalty_arc_ry       rx along the pitch (x), ry across (y)
--     corner_arc_rx, corner_arc_ry         (rx = ry * pitch.oval_along)

local M = {}

local max = math.max
local sqrt = math.sqrt
local huge = math.huge

-- Kinds of pitch end (cfg.ends.kind_1 / kind_2).
M.NET = 0
M.WALL = 1
M.RAIL = 2

local function goal(side, kind, half_length, half_line, depth, wall_x, pole_back, pole_h)
	if kind == M.WALL or kind == M.RAIL then
		return {
			side = side,
			kind = kind,
			line_x = side * half_length,
			plane = half_length,
			back = half_length,
			back_x = side * half_length,
			stop = half_length,
		}
	end
	return {
		side = side,
		kind = M.NET,
		line_x = side * half_length,
		plane = half_length + half_line,
		back = half_length + depth,
		back_x = side * (half_length + depth),
		stop = wall_x,
		-- the two poles behind this goal (plan 36): how far from the centre
		-- line they stand, the same signed, and their height (0: none)
		pole_d = half_length + pole_back,
		pole_x = side * (half_length + pole_back),
		pole_h = pole_h,
	}
end

local function end_kind(v)
	if v == M.WALL or v == M.RAIL then
		return v
	end
	return M.NET
end

--- Height of the solid barrier at a wall or railing end (the top of the
-- wall; the centre of the top rail), or nil at a net end.
function M.end_height(geom, g)
	if g.kind == M.WALL then
		return geom.end_wall_height
	elseif g.kind == M.RAIL then
		return geom.top
	end
	return nil
end

local NO_ENDS = {}

--- Build the geometry table from the whole config (reads cfg.pitch,
-- cfg.ends, cfg.ball.radius and, for shot_zone, cfg.kick). Degenerate values are clamped so nothing downstream can
-- divide by zero or build an inside-out goal.
function M.derive(cfg)
	local p = cfg.pitch
	local ball_radius = max(cfg.ball.radius, 0.01)
	local half_length = max(p.length, 10) * 0.5
	local half_width = max(p.width, 10) * 0.5
	local post_radius = max(p.post_radius, 0.005)
	local goal_half_width = max(p.goal_width, 1) * 0.5
	local bar_height = max(p.bar_height, 0.5)
	local depth = max(p.goal_depth, 3 * ball_radius)
	local half_line = max(p.line_width or 0, 0) * 0.5 -- the goal line, centred on the posts
	local pole_radius = max(p.pole_radius or 0, 0) -- 0: no poles
	-- The walls must leave room for the whole net plus a ball behind it.
	local margin = max(p.margin, depth + 4 * ball_radius)
	local wall_x = half_length + margin
	local ends = cfg.ends or NO_ENDS
	-- the ovals' along/across ratio: never flat or inside out
	local oval = max(p.oval_along, 0.05)
	-- How far from the goal line a team attacks its shot zone reaches
	-- (kick.lua, plans 22 and 71): as far as the halfway line, or everything
	-- inside the end walls on a pitch shorter than kick.punt_min_pitch, which
	-- has no punt zone. Derived here so the sim and the view's zone grid read one value.
	local kc = cfg.kick
	local shot_zone = half_length
	if kc and 2 * half_length < (kc.punt_min_pitch or 0) then
		shot_zone = 2 * wall_x
	end

	return {
		half_length = half_length,
		half_width = half_width,
		wall_x = wall_x,
		wall_y = half_width + margin,
		post_radius = post_radius,
		goal_half_width = goal_half_width,
		post_y = goal_half_width + post_radius,
		net_y = goal_half_width + post_radius,
		pole_y = goal_half_width + post_radius + max(p.pole_out or 0, 0),
		pole_radius = pole_radius,
		bar_height = bar_height,
		top = bar_height + post_radius,
		goal_depth = depth,
		goals = {
			goal(-1, end_kind(ends.kind_1), half_length, half_line, depth, wall_x, max(p.pole_back_1 or 0, 0), pole_radius > 0 and max(p.pole_height_1 or 0, 0) or 0),
			goal(1, end_kind(ends.kind_2), half_length, half_line, depth, wall_x, max(p.pole_back_2 or 0, 0), pole_radius > 0 and max(p.pole_height_2 or 0, 0) or 0),
		},
		end_wall_height = max(ends.wall_height or 10, 0.5),
		shot_zone = shot_zone,
		-- markings
		line_width = p.line_width,
		penalty_area_x = half_length - p.penalty_area_depth,
		penalty_area_half_width = p.penalty_area_width * 0.5,
		goal_area_x = half_length - p.goal_area_depth,
		goal_area_half_width = p.goal_area_width * 0.5,
		penalty_spot_x = half_length - p.penalty_spot,
		centre_circle_rx = p.centre_circle_radius * oval,
		centre_circle_ry = p.centre_circle_radius,
		penalty_arc_rx = p.penalty_arc_radius * oval,
		penalty_arc_ry = p.penalty_arc_radius,
		corner_arc_rx = p.corner_arc_radius * oval,
		corner_arc_ry = p.corner_arc_radius,
	}
end

--- The x range a centre of radius r is kept inside, for the solid boundaries
-- at the two ends: lo, hi. A wall end is always solid (the wall itself); a
-- net end's run-off wall only counts when `walls` is true (for the ball that
-- is cfg.walls.active > 0; players are always kept inside). math.huge (and
-- -math.huge) when nothing stops it at that end.
function M.x_range(geom, r, walls)
	local g1, g2 = geom.goals[1], geom.goals[2]
	local lo, hi = -huge, huge
	if walls or g1.kind ~= M.NET then
		lo = -(g1.stop - r)
	end
	if walls or g2.kind ~= M.NET then
		hi = g2.stop - r
	end
	return lo, hi
end

--- Index of the goal at the end the point x is nearer to: 1 (-x) or 2 (+x).
function M.goal_index(x)
	if x < 0 then
		return 1
	end
	return 2
end

--- True when the point (x, y) is on the field of play (lines included).
function M.in_play(geom, x, y)
	return x >= -geom.half_length and x <= geom.half_length and y >= -geom.half_width and y <= geom.half_width
end

-- Does a straight line pass through a plane? d0, d1 are the signed distances
-- of its two ends from the plane. A start exactly on the plane is on neither
-- side; an end exactly on it has arrived.
local function crosses(d0, d1)
	return (d0 < 0 and d1 >= 0) or (d0 > 0 and d1 <= 0)
end

--- True when the straight line from point a to point b (centres, heights
-- above the grass) passes through the netting of goal g: either side panel,
-- the roof or the back panel. The mouth is open. Used to stop anything acting
-- on the ball through the net (the ball's own flight is kept out by
-- ball.lua). At a wall end: the line crosses the wall (the plane of the goal
-- line, below the top of the wall).
function M.net_between(geom, g, ax, ay, az, bx, by, bz)
	if g.kind ~= M.NET then
		-- the wall or the railing: the plane of the goal line, up to its top
		local d0, d1 = g.side * ax - geom.half_length, g.side * bx - geom.half_length
		if crosses(d0, d1) then
			local f = d0 / (d0 - d1)
			return az + (bz - az) * f < M.end_height(geom, g)
		end
		return false
	end
	local py, top = geom.net_y, geom.top
	local x_lo, x_hi = g.line_x, g.back_x
	if x_lo > x_hi then
		x_lo, x_hi = x_hi, x_lo
	end
	-- side panels: planes y = +-net_y, from the line to the back, up to the roof
	for side = -1, 1, 2 do
		local d0, d1 = ay - side * py, by - side * py
		if crosses(d0, d1) then
			local f = d0 / (d0 - d1)
			local x = ax + (bx - ax) * f
			local z = az + (bz - az) * f
			if x >= x_lo and x <= x_hi and z <= top then
				return true
			end
		end
	end
	-- roof: plane z = top
	local d0, d1 = az - top, bz - top
	if crosses(d0, d1) then
		local f = d0 / (d0 - d1)
		local x = ax + (bx - ax) * f
		local y = ay + (by - ay) * f
		if x >= x_lo and x <= x_hi and y >= -py and y <= py then
			return true
		end
	end
	-- back panel: plane x = back_x
	d0, d1 = ax - g.back_x, bx - g.back_x
	if crosses(d0, d1) then
		local f = d0 / (d0 - d1)
		local y = ay + (by - ay) * f
		local z = az + (bz - az) * f
		if y >= -py and y <= py and z <= top then
			return true
		end
	end
	return false
end

-- Squared distance from the point (px, py) to the segment (ax, ay)-(bx, by)
-- in a plane, and the position 0..1 along the segment of the nearest point.
local function seg_dist2(px, py, ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	local l2 = dx * dx + dy * dy
	local f = 0
	if l2 > 1e-18 then
		f = ((px - ax) * dx + (py - ay) * dy) / l2
		if f < 0 then
			f = 0
		elseif f > 1 then
			f = 1
		end
	end
	local ex, ey = ax + dx * f - px, ay + dy * f - py
	return ex * ex + ey * ey, f
end

--- True when the straight line from point a to point b passes through a post
-- or the bar of goal g (nearer to their axes than post_radius).
function M.wood_between(geom, g, ax, ay, az, bx, by, bz)
	if g.kind == M.WALL then
		return false -- painted posts: nothing stands out from the wall
	end
	local py, top = geom.post_y, geom.top
	local r2 = geom.post_radius * geom.post_radius
	local bar_y = py
	if g.kind == M.RAIL then
		bar_y = huge -- the top rail runs the whole width
	end
	-- posts: seen from above they are points
	for side = -1, 1, 2 do
		local d2, f = seg_dist2(g.line_x, side * py, ax, ay, bx, by)
		if d2 < r2 and az + (bz - az) * f <= top then
			return true
		end
	end
	-- bar: seen from the side (along y) it is a point
	local d2, f = seg_dist2(g.line_x, top, ax, az, bx, bz)
	if d2 < r2 then
		local y = ay + (by - ay) * f
		if y >= -bar_y and y <= bar_y then
			return true
		end
	end
	return false
end

--- The point of goal g's frame nearest to (y, z) in the plane of the goal
-- line: qy, qz on the middle line of the tube, and which part it is on
-- ("post" or "bar"). A net goal's frame is two posts up to bar_height, the
-- bar between the inner faces and a quarter-circle bend of radius
-- post_radius at each top corner (see the top of this file); a railing's
-- is two posts up to the top rail, which runs the whole width.
function M.frame_point(geom, g, y, z)
	local py, top = geom.post_y, geom.top
	if g.kind == M.RAIL then
		-- nearest of: the two posts, the top rail
		local pz = z
		if pz < 0 then
			pz = 0
		elseif pz > top then
			pz = top
		end
		local sy = py
		if y < 0 then
			sy = -py
		end
		local dy, dz = y - sy, z - pz
		local dt = z - top
		if dy * dy + dz * dz <= dt * dt then
			return sy, pz, "post"
		end
		return y, top, "bar"
	end
	local hw, bh, pr = geom.goal_half_width, geom.bar_height, geom.post_radius
	local s = 1
	if y < 0 then
		s = -1
	end
	local cy, cz = s * y - hw, z - bh -- from the mouth's top corner, outward and up
	if cy > 0 and cz > 0 then
		-- the bend
		local d = sqrt(cy * cy + cz * cz)
		local part = "post"
		if cz > cy then
			part = "bar"
		end
		return s * (hw + cy / d * pr), bh + cz / d * pr, part
	end
	if cz <= 0 then
		-- level with a post: the post, unless the bar is nearer (under it, inside)
		local pz = z
		if pz < 0 then
			pz = 0
		end
		local dy = s * y - py
		local dt = z - top
		if cy > 0 or dy * dy + (z - pz) * (z - pz) <= dt * dt then
			return s * py, pz, "post"
		end
		return y, top, "bar"
	end
	-- above bar_height, inside the inner faces: the bar
	return y, top, "bar"
end

--- True when a ball centre at (x, y, zc) is in contact with a post, the bar
-- or a bend of goal g, i.e. within `reach` (ball radius + post radius) of
-- the middle line of its frame.
function M.touches_frame(geom, g, x, y, zc, reach)
	if g.kind == M.WALL then
		return false
	end
	local qy, qz = M.frame_point(geom, g, y, zc)
	local dx, dy, dz = x - g.line_x, y - qy, zc - qz
	return dx * dx + dy * dy + dz * dz < reach * reach
end

--- True when a point at height zc lies inside the net volume of goal g
-- (between the line and the back net, between the posts, under the bar).
function M.in_goal_box(geom, g, x, y, zc)
	if g.kind ~= M.NET then
		return false -- no net behind a wall or a railing
	end
	local d = g.side * x
	return d > geom.half_length and d < g.back and y > -geom.net_y and y < geom.net_y and zc < geom.top
end

return M
