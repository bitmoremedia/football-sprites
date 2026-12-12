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

-- the ball: k its black, w its white, g its shaded side
M.ART = {
	"......kkkkkkk......",
	"....kkwkkkkkwkk....",
	"...kwwwwwkwwwwwk...",
	"..kwwwwwwkwwwwwwk..",
	".kkwwwwwwkwwwwwwkk.",
	".kkwwwwwwkwwwwwwkk.",
	"kkkwwwwwwkwwwwwwkkk",
	"kkkkkwwwkkkwwwkkkkk",
	"kkwwwkkkkkkkkkwwwkk",
	"kwwwwwwkkkkkwwwwwwk",
	"kwwwwwwkkkkkwwwwwgk",
	"kwwwwwwkkkkkwwwwggk",
	"kwwwwwwkwwwkwwwgggk",
	".kwwwwkwwwwwkwgggk.",
	".kkwwkwwwwwwwkggkk.",
	"..kkkkwwwwwwgkkkk..",
	"...kkkwwwwwggkkk...",
	"....kkkwwwggkkk....",
	"......kkkkkkk......",
}
local INK = { k = { 24, 26, 30 }, w = { 250, 250, 246 }, g = { 196, 200, 206 } }

--- The ball's picture, each of its pixels k x k: bytes of RGBA from the top row down, and how
-- many pixels across it is
function M.picture(k)
	local rows = {}
	for _, row in ipairs(M.ART) do
		local line = {}
		for c in row:gmatch(".") do
			local ink = INK[c]
			line[#line + 1] = (ink and string.char(ink[1], ink[2], ink[3], 255) or "\0\0\0\0"):rep(k)
		end
		rows[#rows + 1] = table.concat(line):rep(k)
	end
	return table.concat(rows), #M.ART * k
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
