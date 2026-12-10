-- THE NET MOVES. What the picture of a goal's net is told about the ball in it, each frame
-- (render/net.vp bends the net's mesh by it: tools/export_goal.lua makes that mesh).
--
-- THE DENT is the match's own (match/sim/ball.lua, THE SOFT NET): from inside the goal the
-- ball goes on past where a panel of the net hangs, the net stops it, carries it back and
-- lets it drop, and the dent it leaves swings in and out until it is still. Where the dent
-- is, and how deep, is the match's (ball.net_goal, net_panel, net_a, net_b, net_depth), and
-- it is drawn exactly there: while the net has the ball, the deepest point of the picture's
-- net is on the far side of the ball. Round that point the net wraps the ball (POCKET), is
-- drawn tight to it from as far as REACH away, a tent, and is pulled in toward it across
-- the net (DRAW), so the rope along the top of the back net dips to it, the sides and the
-- roof come with it, and the strings to the poles follow.
--
-- THE REST IS ONLY DRAWN, and is what makes it a net and not a sheet: as the ball strikes
-- it (the match's "net" event, with how fast) the whole net round the ball is thrown out
-- and swings back slower than the dent does (BILLOW_*), and a ripple runs out across it
-- from where it was struck (RING_*). A ball that hits the net from outside (the side
-- netting, behind the goal, on top) makes no dent in the match; here it throws the net
-- inward and ripples it the same way. None of it moves the net where the ball is.
--
-- WHERE THE NET IS HELD (M.free, 0 tied to 1 free; the exporter writes it into each knot):
-- tied along the posts and the bar, free from TIE metres behind them; held, but not
-- still, at the two top corners of its back, where the strings to the poles are (CORNER).
-- The foot lies loose on the grass.
--
-- Plain Lua, no engine calls. Lengths in the match's metres; M.look gives this world's.
local M = {}

local sqrt, exp, abs, min, max = math.sqrt, math.exp, math.abs, math.min, math.max

-- the net as it hangs (tools/export_goal.lua draws these)
M.BOW = 0.22          -- m, how far the rope along the top of the back net bows down in the middle
M.TIE = 1.2           -- m behind the posts and the bar from which the net is free to move
M.CORNER = 0.4        -- 0..1, how much of a pull the top corners of the back net give to (the strings hold them)
M.CORNER_REACH = 2.0  -- m from such a corner that the net is free of it

-- the dent's shape
M.POCKET = 0.85       -- m, how far round the ball the net wraps it (the ball is 0.38 m). UP: a rounder, blunter bulge
M.REACH = 5.5         -- m, how far from the ball the net is drawn toward it at all. UP: more of the net comes with the ball
M.DRAW = 0.32         -- how far the net across from the ball is pulled in toward it, for a metre of dent (0 = it only goes out)

-- what is only drawn: the net thrown out round the ball, and the ripple
M.CARRY_SHARE = 0.45 -- The match's ball carries the piece of net that has hold of it along the net (ball.net_ua, net_ub), rolling on through it: the picture's net goes this share of that way with it (all of it shears the roof over the whole goal)
M.CARRY = 1.6 -- m. ... and the net this far round the ball goes about a third as far as the net at it
M.CARRY_WIDE = 1.7 -- ... and never less than this many times as far round as it is carried, so the net is bunched up ahead of the ball, not folded over
M.BILLOW_REACH = 3.4  -- m, how far round the strike the net is thrown out
M.BILLOW_GAIN = 0.11  -- m/s of that for each m/s the ball struck it at. UP: the net heaves more
M.BILLOW_MOST = 3.8   -- m/s, the most
M.BILLOW_HZ = 1.55    -- swings a second
M.BILLOW_DAMP = 0.15  -- 0..1: UP: it is still sooner
M.RING_GAIN = 0.0055  -- m high for each m/s the ball struck it at
M.RING_MOST = 0.2     -- m, the most
M.RING_SPEED = 11     -- m/s, how fast the ripple runs out across the net
M.RING_LENGTH = 1.7   -- m, crest to crest
M.RING_WIDTH = 1.1    -- m, how wide the band of ripples is
M.RING_FADE = 0.42    -- s, in which it falls to about a third

local function ease(t)
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return t * t * (3 - 2 * t)
end

--- How free the net is to move at a place: d metres behind the goal line, across from the
-- middle of the goal, z up. g = the match's geometry (state.geom). 0 tied, 1 free.
function M.free(g, d, across, z)
	local ax = abs(across) - g.net_y
	local back, up = d - g.goal_depth, z - g.top
	local corner = ease(sqrt(ax * ax + back * back + up * up) / M.CORNER_REACH)
	return ease(d / M.TIE) * (M.CORNER + (1 - M.CORNER) * corner)
end

-- Panel p of goal gi's net (1 back, 2 the -y side, 3 the +y side, 4 the roof), the point
-- a, b on it as the match counts them: where it hangs (the match's x, y, z), the way out
-- of the goal through it, how far behind the line and across that is, and how far below
-- the match's flat roof the picture's roof hangs there
local function hangs(st, gi, p, a, b)
	local geom = st.geom
	local g = geom.goals[gi]
	local s = g.side
	if p == 1 then
		return g.back_x, a, b, s, 0, 0, geom.goal_depth, a, 0
	elseif p == 4 then
		local d = g.plane + a - geom.half_length
		local drop = M.BOW * (1 - (b / geom.net_y) ^ 2) * max(0, min(1, d / geom.goal_depth))
		return s * (g.plane + a), b, geom.top - drop, 0, 0, 1, d, b, drop
	end
	local y = (p == 2) and -geom.net_y or geom.net_y
	return s * (g.plane + a), y, b, 0, (p == 2) and -1 or 1, 0, g.plane + a - geom.half_length, y, 0
end

--- A match's net, hanging still
function M.new(S)
	S.net = {
		now = { goal = 0, panel = 0, a = 0, b = 0, depth = 0, ua = 0, ub = 0, g2 = 0, p2 = 0, a2 = 0, c2 = 0, d2 = 0 },
		was = { goal = 0, panel = 0, a = 0, b = 0, depth = 0, ua = 0, ub = 0, g2 = 0, p2 = 0, a2 = 0, c2 = 0, d2 = 0 },
		-- what is only drawn: where it was struck (the match's x, y, z and the way out),
		-- how far the net round it is thrown out and how fast that is changing, how long
		-- ago, and how high the ripple began
		hit = { goal = 0, x = 0, y = 0, z = 0, nx = 0, ny = 0, nz = 1, out = 0, out_was = 0, vel = 0, age = 1e6, ring = 0 },
		look = { dent = { 0, 0, 0, 0 }, dent_way = { 0, 0, 1, 1 }, drag = { 0, 0, 0, 0 }, dent2 = { 0, 0, 0, 0 }, dent2_way = { 0, 0, 1, 1 }, hit = { 0, 0, 0, 0 }, hit_way = { 0, 0, 1, 0 }, wave = { 0, 1, 1, 0 }, soft = { 1, 1, 0, 1 } },
	}
end

-- the ball has struck goal gi's net at s m/s: from inside (the match has it in that net's
-- pocket) the net is thrown outward, from outside inward
local function struck(S, st, e)
	local gi, b, geom = e.goal, st.ball, st.geom
	local g = gi and geom.goals[gi]
	if not g or not e.speed then
		return
	end
	local h = S.net.hit
	local x, y, z, nx, ny, nz, sign
	if b.net_held ~= 0 and b.net_goal == gi then
		x, y, z, nx, ny, nz = hangs(st, gi, b.net_panel, b.net_a, b.net_b)
		sign = 1
	else
		-- the panel it is nearest
		local r = st.cfg.ball.radius
		local d, zc = g.side * e.x - geom.half_length, e.z + r
		local to_back, to_side, to_roof = abs(d - geom.goal_depth), abs(abs(e.y) - geom.net_y), abs(zc - geom.top)
		local p, a, bb = 1, e.y, zc
		if to_roof <= to_back and to_roof <= to_side then
			p, a, bb = 4, g.side * e.x - g.plane, e.y
		elseif to_side < to_back then
			p, a, bb = (e.y < 0) and 2 or 3, g.side * e.x - g.plane, zc
		end
		x, y, z, nx, ny, nz = hangs(st, gi, p, a, bb)
		sign = -1
	end
	if h.goal ~= gi then
		h.out, h.out_was, h.vel = 0, 0, 0
	end
	if h.goal ~= gi or (abs(h.out) < 0.03 and abs(h.vel) < 0.4) then
		h.x, h.y, h.z, h.nx, h.ny, h.nz = x, y, z, nx, ny, nz -- (a net already heaving heaves on where it is)
	end
	h.goal = gi
	h.vel = max(-M.BILLOW_MOST, min(M.BILLOW_MOST, h.vel + sign * e.speed * M.BILLOW_GAIN))
	h.ring = sign * min(M.RING_MOST, e.speed * M.RING_GAIN)
	h.age = 0
end

--- One tick of the match has been played (S.st, S.events): the dent as the match has it
-- now, and what is only drawn a tick older. dt = a tick, seconds.
function M.tick(S, dt)
	local st, n = S.st, S.net
	n.now, n.was = n.was, n.now
	local now, b = n.now, st.ball
	now.goal, now.panel, now.a, now.b, now.depth = b.net_goal or 0, b.net_panel or 0, b.net_a or 0, b.net_b or 0, b.net_depth or 0
	now.ua, now.ub = b.net_ua or 0, b.net_ub or 0
	now.g2, now.p2, now.a2, now.c2, now.d2 = b.net_g2 or 0, b.net_p2 or 0, b.net_a2 or 0, b.net_c2 or 0, b.net_d2 or 0
	for _, e in ipairs(S.events) do
		if e.type == "net" then
			struck(S, st, e)
		end
	end
	local h = n.hit
	h.out_was = h.out
	if h.goal ~= 0 then
		local w = 6.283185307179586 * M.BILLOW_HZ
		h.vel = h.vel + (-w * w * h.out - 2 * M.BILLOW_DAMP * w * h.vel) * dt
		h.out = h.out + h.vel * dt
		h.age = h.age + dt
		if abs(h.out) < 0.002 and abs(h.vel) < 0.02 and h.age > 4 * M.RING_FADE then
			h.goal, h.out, h.out_was, h.vel = 0, 0, 0, 0
		end
	end
end

--- For a picture: the net as if the match had this dent (goal, panel, a, b, depth, as its
-- ball.net_*) and, with since, as if it had been struck there at speed m/s that many
-- seconds ago. nil: the match's own again.
function M.pretend(S, dent)
	S.net.pretend = dent
end

--- What render/net.vp is told, part (0 to 1) of the way through the latest tick, in this
-- world's places and lengths (S.k for a metre): a table of nine { x, y, z, w }, kept:
--   dent      where the dent's middle hangs, and how deep it is (out of the goal)
--   drag      how far that piece of the net is carried along the net (with the ball)
--   dent2, dent2_way   the net's second dent (the panel next door to the ball's pocket), as dent and dent_way
--   dent_way  the way out of the goal there, and one over how free the net is there
--   hit       where the net was struck, and how far the net round it is thrown out
--   hit_way   the way out there, and how far the ripple has run
--   wave      the ripple: how high now, crest to crest, how wide its band
--   soft      the dent's shape: POCKET, REACH, DRAW, and how far round a strike is thrown out
function M.look(S, part, dt)
	local st, n, k, u = S.st, S.net, S.k, part or 1
	local L = n.look
	local now, was = n.now, n.was
	local goal, panel, a, b, depth = now.goal, now.panel, now.a, now.b, now.depth
	local ua, ub = now.ua, now.ub
	if goal ~= 0 then
		if was.goal == goal and was.panel == panel then
			a, b, depth = was.a + (a - was.a) * u, was.b + (b - was.b) * u, was.depth + (depth - was.depth) * u
			ua, ub = was.ua + (ua - was.ua) * u, was.ub + (ub - was.ub) * u
		elseif was.goal ~= goal then
			depth = depth * u -- (it has only just met the net)
		end
	end
	local h = n.hit
	local out, age, ring, hit_goal = h.out_was + (h.out - h.out_was) * u, h.age - (1 - u) * (dt or 0), h.ring, h.goal
	local hx, hy, hz, hnx, hny, hnz = h.x, h.y, h.z, h.nx, h.ny, h.nz
	local p = n.pretend
	if p then
		goal, panel, a, b, depth = p.goal or 2, p.panel or 1, p.a or 0, p.b or 2, p.depth or 0
		ua, ub = p.ua or 0, p.ub or 0
		hit_goal = 0
		if p.since then
			-- (as if struck there: the same sums, run from the strike)
			local w, v, x, t = 6.283185307179586 * M.BILLOW_HZ, min(M.BILLOW_MOST, (p.speed or 30) * M.BILLOW_GAIN), 0, 0
			while t < p.since do
				v = v + (-w * w * x - 2 * M.BILLOW_DAMP * w * v) / 60
				x = x + v / 60
				t = t + 1 / 60
			end
			hit_goal, out, age, ring = goal, x, p.since, min(M.RING_MOST, (p.speed or 30) * M.RING_GAIN)
			hx, hy, hz, hnx, hny, hnz = hangs(st, goal, panel, a, b)
		end
	end
	-- the net is bent where the piece that has hold of the ball HANGS (the match's: the
	-- ball has carried it ua, ub along the net from there), and carried along with it
	ua, ub = ua * M.CARRY_SHARE, ub * M.CARRY_SHARE
	local D, W, G = L.dent, L.dent_way, L.drag
	if goal ~= 0 and (depth ~= 0 or ua ~= 0 or ub ~= 0) then
		local x, y, z, nx, ny, nz, d, across, drop = hangs(st, goal, panel, a - ua, b - ub)
		local s = st.geom.goals[goal].side
		if panel == 1 then
			G[1], G[2], G[3] = k * ua, 0, k * ub
		elseif panel == 4 then
			G[1], G[2], G[3] = k * ub, -k * s * ua, 0
		else
			G[1], G[2], G[3] = 0, -k * s * ua, k * ub
		end
		local round = max(M.CARRY, M.CARRY_WIDE * sqrt(ua * ua + ub * ub)) * k
		G[4] = 1 / (round * round)
		if depth > 0 then
			depth = depth + drop * min(1, depth / 0.15) -- (the picture's roof hangs lower than the match's: it is pushed from there)
		end
		D[1], D[2], D[3], D[4] = k * y, -k * x, k * z, k * depth
		W[1], W[2], W[3], W[4] = ny, -nx, nz, 1 / max(0.15, M.free(st.geom, d, across, z))
	else
		D[4], G[1], G[2], G[3] = 0, 0, 0, 0
	end
	-- the second dent: the net next door to the ball's pocket, where the ball pushes it too
	local D2, W2 = L.dent2, L.dent2_way
	local g2, p2, a2, c2, d2 = now.g2, now.p2, now.a2, now.c2, now.d2
	if p2 ~= 0 and was.p2 == p2 and was.g2 == g2 then
		a2, c2, d2 = was.a2 + (a2 - was.a2) * u, was.c2 + (c2 - was.c2) * u, was.d2 + (d2 - was.d2) * u
	elseif p2 ~= 0 then
		d2 = d2 * u
	end
	if p then
		p2, g2, a2, c2, d2 = p.p2 or 0, goal, p.a2 or 0, p.c2 or 2, p.d2 or 0
	end
	if p2 ~= 0 and g2 ~= 0 and d2 ~= 0 then
		local x, y, z, nx, ny, nz, d, across = hangs(st, g2, p2, a2, c2)
		D2[1], D2[2], D2[3], D2[4] = k * y, -k * x, k * z, k * d2
		W2[1], W2[2], W2[3], W2[4] = ny, -nx, nz, 1 / max(0.15, M.free(st.geom, d, across, z))
	else
		D2[4] = 0
	end
	local H, HW, V = L.hit, L.hit_way, L.wave
	if hit_goal ~= 0 then
		H[1], H[2], H[3], H[4] = k * hy, -k * hx, k * hz, k * out
		HW[1], HW[2], HW[3], HW[4] = hny, -hnx, hnz, k * M.RING_SPEED * max(0, age)
		V[1], V[2], V[3] = k * ring * exp(-max(0, age) / M.RING_FADE), k * M.RING_LENGTH, k * M.RING_WIDTH
	else
		H[4], V[1] = 0, 0
	end
	local F = L.soft
	F[1], F[2], F[3], F[4] = k * M.POCKET, k * M.REACH, M.DRAW, k * M.BILLOW_REACH
	return L
end

return M
