-- THE WAY HOME: the football over the ground far out in the world, and the press on it, or on
-- the stadium, that brings the match back (main/hud.gui_script draws it and hears the press;
-- main/match_mode.lua's world_home says where the stadium is on the screen).
--
-- The owner, 12 Dec 2026: "rather than a flag when zoomed out can we show a football. and
-- pressing it (or the stadium) when zoomed out beyond Streets view zooms back in to stadium
-- (default view)". The flag was painted on the maps of L5 to L8, a few points tall on a phone.
-- So:
--   * THE BALL is one of the buttons' own things, over the map: SIZE of their units across at
--     every zoom, so that a finger can find it. It comes in as the 3D stadium under it gets too
--     small to make out: from COMES of the ball's own size across, all there at THERE.
--   * A PRESS is a tap, as it lifts: one finger, down and up within TAP_S with no more than
--     MOVED between, on the stadium or within REACH of the pitch's middle (so a stadium a few
--     pixels wide is as easy to hit as the ball). A second finger is a pinch, and no press.
--     Only once the picture is past the streets (far), as they asked: nearer, the middle of
--     the screen is the match's. It does what RESET ZOOM does.
--
-- Pure: no engine. Sizes are in the buttons' units (u window pixels). test/home_spec.lua
local M = {}

M.SIZE = 34     -- the ball across
M.COMES = 0.7   -- of its size: the stadium this wide, the ball begins to show
M.THERE = 0.4   -- ... and this wide, it is all there
M.REACH = 28    -- a press this near the middle is on it, however small the stadium is
M.TAP_S = 0.45
M.MOVED = 12

-- THE BALL'S PICTURE, worked out at the very size it is shown, so that its edges are smooth
-- on any screen (the owner, of the first, 19 big pixels across: "works great but that ball is
-- too pixelated"). Flat, as the rest is: a white and one shaded side, black panels and seams.
-- The panels are a real ball's: twelve black ones, each facing a corner of an icosahedron,
-- with a seam from each of a panel's points to the next panel's. One faces us, a point up.
local BLACK, WHITE, SHADED = { 26, 28, 32 }, { 250, 250, 247 }, { 206, 210, 216 }
local PANEL = math.rad(20.5) -- a panel's middle to its points
local SEAM = 0.028           -- half a seam's width, of the ball's half
local RIM = 0.05             -- the dark line round the ball, of its half
local STEP = math.rad(72)
local BETWEEN = math.atan(2) -- one panel's middle to the next one's, round the ball

-- each panel that can be seen: where it faces (x right, y up, z to us), and, square to that,
-- the way to a neighbour (a) and the way round from it (b)
local PANELS = { { 0, 0, 1, 0, 1, 0, -1, 0, 0 } }
for i = 0, 4 do
	local t = math.pi / 2 + i * STEP
	local c, s = math.cos(BETWEEN), math.sin(BETWEEN)
	local x, y = math.cos(t), math.sin(t)
	PANELS[#PANELS + 1] = { s * x, s * y, c, -c * x, -c * y, s, y, -x, 0 } -- (its neighbour: the one facing us)
end

local function part(d) -- (how much of a pixel is inside an edge d pixels away)
	return math.max(0, math.min(1, 0.5 - d))
end

--- The ball's picture n x n pixels: bytes of RGBA, from the top row down
function M.picture(n)
	local out, k = {}, 0
	local R = n / 2 - 0.5 -- (half a pixel over for its smooth edge)
	local floor, abs = math.floor, math.abs
	for j = 1, n do
		for i = 1, n do
			local px, py = i - 0.5 - n / 2, n / 2 - j + 0.5
			local d = math.sqrt(px * px + py * py)
			k = k + 1
			local all = part(d - R)
			if all <= 0 then
				out[k] = "\0\0\0\0"
			else
				local x, y = px / R, py / R
				local z = math.sqrt(math.max(0, 1 - x * x - y * y))
				local best, P = -1, nil
				for q = 1, #PANELS do
					local p = PANELS[q]
					local dot = p[1] * x + p[2] * y + p[3] * z
					if dot > best then
						best, P = dot, p
					end
				end
				-- how far round the ball from the panel's middle, and which way: folded to its
				-- nearest point, f either side of it
				local far = math.acos(math.min(1, best))
				local f = math.atan2(P[7] * x + P[8] * y + P[9] * z, P[4] * x + P[5] * y + P[6] * z)
				f = abs(f - STEP * floor(f / STEP + 0.5))
				-- (near the ball's edge a pixel covers more of it)
				local s = R * math.max(z, 0.25)
				local black = math.max(
					part((far * math.cos(STEP / 2 - f) - PANEL * math.cos(STEP / 2)) * s),
					part((far * math.sin(f) - SEAM) * s),
					part(R * (1 - RIM) - d))
				-- the shaded side: past a round edge, away from a light up and to the left
				local lit = part((math.sqrt((x + 0.22) ^ 2 + (y - 0.22) ^ 2) - 0.92) * R)
				local c = {}
				for q = 1, 3 do
					local w = SHADED[q] + (WHITE[q] - SHADED[q]) * lit
					c[q] = floor(w + (BLACK[q] - w) * black + 0.5)
				end
				out[k] = string.char(c[1], c[2], c[3], floor(255 * all + 0.5))
			end
		end
	end
	return table.concat(out)
end

--- How much of the ball shows (0 to 1) over a stadium w window pixels wide
function M.shows(w, u)
	local t = (M.COMES - w / (M.SIZE * u)) / (M.COMES - M.THERE)
	t = math.max(0, math.min(1, t))
	return t * t * (3 - 2 * t)
end

--- Is (x, y) on the way home? at: { x, y (the pitch's middle on the screen), w, h (the
-- stadium's size there), far (past the streets) }, or nil
function M.on(at, x, y, u)
	if not (at and at.far) then
		return false
	end
	local dx, dy = math.abs(x - at.x), math.abs(y - at.y)
	return (dx <= at.w / 2 and dy <= at.h / 2) or dx * dx + dy * dy <= (M.REACH * u) ^ 2
end

--- A tap followed: T = new(); down where a finger comes down, stop at a second finger or
-- anything else that makes it no tap, up as it lifts: true if it was a tap, both ends on it.
function M.new()
	return {}
end

function M.down(T, at, x, y, u, t)
	T.x, T.y, T.t = nil, nil, nil
	if M.on(at, x, y, u) then
		T.x, T.y, T.t = x, y, t
	end
end

function M.stop(T)
	T.x = nil
end

function M.up(T, at, x, y, u, t)
	local x0, y0, t0 = T.x, T.y, T.t
	T.x = nil
	return x0 ~= nil and t - t0 <= M.TAP_S and (x - x0) ^ 2 + (y - y0) ^ 2 <= (M.MOVED * u) ^ 2 and M.on(at, x, y, u)
end

return M
