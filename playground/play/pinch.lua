-- A PINCH: two fingers on the glass, and what they ask of the zoom (main/main.script).
--
-- The owner, 12 Dec 2026, trying the world beyond the stadium: "the pinch to zoom seems way
-- too sensitive when i'm making initial touches. it seems to jump to a whole new zoom level
-- sometimes which is not good." What was wrong, and what is here for each:
--
--   * How far apart the fingers were was kept from the END of the last pinch, when both
--     lifted in one event; two fingers put down together then zoomed by the old spacing
--     over the new, at once (a pinch that ended closed and began open: five times, and the
--     world's zoom raises that to a power). So a pinch is begun afresh whenever either
--     finger is new (pressed, or another finger's id), after either lifts, and after a
--     gap with nothing heard (GAP_S).
--   * Fingers settling on the glass move a little. Nothing zooms until they have come
--     nearer or gone further apart by SLOP of the screen's short side; the zoom then
--     starts from where they are, so the slop itself is not jumped.
--   * No one event zooms by more than MOST, whatever the engine says of the fingers.
--
-- Pure: no engine. test/pinch_spec.lua
local M = {}

M.SLOP = 0.02  -- of the screen's short side: the fingers move this much nearer or apart before anything zooms
M.MOST = 1.5   -- the most one event may zoom by, either way
M.GAP_S = 0.3  -- nothing heard of the fingers for this long: the next event begins a pinch

function M.new()
	return {}
end

-- The pinch is over (a finger lifted, or the fingers are another's)
function M.stop(P)
	P.d = nil
end

-- Is a pinch being followed?
function M.on(P)
	return P.d ~= nil
end

-- Two fingers, as the engine gives them this event (id, screen_x, screen_y, pressed,
-- released), the screen's short side in its pixels, and the time in seconds. Returns the
-- zoom's factor (over 1 is out: the fingers came together; 1 is no change), and how far
-- the middle of the two has moved, in pixels, since the last event.
function M.step(P, a, b, short, t)
	local d = math.max(1, math.sqrt((a.screen_x - b.screen_x) ^ 2 + (a.screen_y - b.screen_y) ^ 2))
	local mx, my = (a.screen_x + b.screen_x) / 2, (a.screen_y + b.screen_y) / 2
	if a.released or b.released then
		P.d = nil
		return 1, 0, 0
	end
	if P.d == nil or P.a ~= a.id or P.b ~= b.id or a.pressed or b.pressed or t - P.t > M.GAP_S then
		P.a, P.b, P.d, P.x, P.y, P.t, P.live = a.id, b.id, d, mx, my, t, false
		return 1, 0, 0
	end
	local dx, dy = mx - P.x, my - P.y
	P.x, P.y, P.t = mx, my, t
	if not P.live then
		if math.abs(d - P.d) >= M.SLOP * short then
			P.live, P.d = true, d -- (from here: the slop is not zoomed)
		end
		return 1, dx, dy
	end
	local k = math.max(1 / M.MOST, math.min(M.MOST, P.d / d))
	P.d = d
	return k, dx, dy
end

return M
