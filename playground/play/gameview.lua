-- The game's view: how football-game puts its pitch, its players and its ball on the
-- screen, and how the footballer is stood in that here.
--
-- football-game draws its pitch flat, as a map: a metre up the screen is as long as a
-- metre across it (match/view/camera.lua). A height is drawn straight up the screen at
-- sizes.height_k, 0.75, of its length. Its players are pictures stood on that map at the
-- place of their feet.
--
-- No camera sees a pitch and a man that way at once: looked down on at an angle, the
-- ground is shorter up the screen than across it, by the sine of the angle. So here, as
-- there, they are two things. The grass is drawn as the map. He is drawn as a camera sees
-- him, unstretched, from the angle at which a height is height_k of its length (41 degrees
-- down: the cosine is 0.75), stood on the map at the place the game has him. Running then
-- covers the same screen whichever way he goes.
--
-- What that costs is on the ground within his reach: a step up or down the screen is
-- drawn at 0.66 of its length (M.depth), as that camera sees it, and the map has it whole.
-- So a ball at his feet is drawn where he is drawn to have it: in his picture, not on the
-- map (M.ball). That moves it up or down the screen by a third of how far it is from him
-- (0.13 m at the furthest of a dribble, 0.19 m at the most, nothing to either side), and by less and less as
-- it leaves him, until at M.far it is on the map again.
local rig = require("doll.rig")

local M = {}

local height_k = 0.75 -- (football-game's sizes.height_k; play/kick.lua has it as game.view.height_k)

-- The grass: a camera this far down, with its picture made taller by M.stretch, draws the
-- ground as the map and a height at height_k.
M.pitch = math.deg(math.atan(1 / height_k))
M.stretch = 1 / math.sin(math.rad(M.pitch))

-- Him and the ball: as seen from this far down
M.figure = math.deg(math.acos(height_k))
-- In the grass's view, that is him drawn this deep (up the screen, on the ground) and this
-- tall about the place he stands, of what he is ...
M.depth = math.sin(math.rad(M.figure))
M.tall = math.cos(math.rad(M.figure)) / height_k
-- ... and lit as from there: his surfaces turned by this about the screen's right (cos, sin)
local T = rig.rx(M.figure - M.pitch)
M.tilt = { T[5], T[8] }

-- how near him a ball is all in his picture, and how far off it is all on the map (m)
M.near, M.far = 0.45, 1.3

--- How much in his picture a ball is, that far from him along the ground (1 to 0)
function M.share(d)
	local u = math.max(0, math.min(1, (d - M.near) / (M.far - M.near)))
	return 1 - u * u * (3 - 2 * u)
end

--- Where a ball at bx, by, bz is drawn, for a man stood at hx, hy (the pitch runs along y)
function M.ball(bx, by, bz, hx, hy)
	local dx, dy = bx - hx, by - hy
	local w = M.share(math.sqrt(dx * dx + dy * dy))
	return bx, by + w * (M.depth - 1) * dy, bz * (1 + w * (M.tall - 1))
end

return M
