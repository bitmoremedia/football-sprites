-- playground/pad/touch_art.lua
-- football-game's match/input/touch_art.lua, as it is there (the owner's own lettering
-- and rings), so that the playground's pad looks like the game's.
--
-- The pictures of the touch controls (pad/touch_view.lua): a thin
-- ring, a filled disc, and a word in our own lettering. Pure Lua with no
-- engine calls, so the tests and the tools can make and look at them.
--
-- Every picture is white with an alpha (premultiplied RGBA, so a texel is
-- a, a, a, a): the node's colour tints it, so the colours stay in
-- pad/config.lua. It is returned as
--   { w = , h = , data = }
-- w x h texels (each a power of two, safe for WebGL 1), rows from the
-- TOP down (as gui.new_texture shows them unflipped: checked in the
-- engine, 28 Nov 2026), the drawing centred on the middle of the
-- picture (the corner between texels w/2 and h/2), so a box node of size
-- w x h at a control's centre shows it one texel to a window pixel.
-- Edges are anti-aliased by coverage.
--
--   art.ring(r, line)     ring: outer radius r px, line px thick
--   art.disc(r)           filled disc of radius r px
--   art.word(text, cap)   text in capitals, cap height px, centred
--   art.alpha(pic, c, r)  alpha (0..1) of texel column c, row r (0-based, row 0 at the top)
--
-- The lettering is this project's own: each letter is a few shapes
-- (rectangles, a slanted stroke, half rings) in cap-height units, drawn as
-- the UNION of its shapes so nothing overlaps into a brighter patch. A bold
-- monospaced sans: every letter in a cell of the same width (ADVANCE),
-- centred in it; stems STEM thick, bars BAR thick; the I has slab serifs,
-- the R a round bowl and a straight leg, the U a round bottom.

local M = {}

local floor = math.floor
local ceil = math.ceil
local sqrt = math.sqrt
local char = string.char
local concat = table.concat

M.ADVANCE = 0.955 -- cell width, x cap height
M.STEM = 0.205 -- upright strokes, x cap height
M.BAR = 0.17 -- level strokes, x cap height
M.SHIFT = -0.05 -- each letter sits this far right of its cell's middle (left when negative), x cap height
M.SAMPLES = 6 -- a word texel is sampled SAMPLES x SAMPLES times

local function pow2(n)
	local p = 1
	while p < n do
		p = p * 2
	end
	return p
end

local function clamp01(v)
	if v < 0 then
		return 0
	elseif v > 1 then
		return 1
	end
	return v
end

-- 256 premultiplied white texels, one per alpha byte
local TEXEL = {}
for a = 0, 255 do
	TEXEL[a] = char(a, a, a, a)
end

local function texel(cov)
	return TEXEL[floor(clamp01(cov) * 255 + 0.5)]
end

-- A round picture of outer radius r: a texel whose centre is nearer the
-- middle than lo is `inner` (a whole texel), one further than r + 0.5 is
-- clear, and one between has coverage cov(d), d px from the middle.
local function round_pic(r, lo, inner, cov)
	local n = pow2(ceil(2 * r + 2))
	local half = n / 2
	local hi = r + 0.5
	local hi2, lo2 = hi * hi, lo > 0 and lo * lo or -1
	local clear = TEXEL[0]
	local blank = clear:rep(n)
	local rows = {}
	local row = {}
	for j = 0, n - 1 do
		local y = j + 0.5 - half
		local y2 = y * y
		if y2 >= hi2 then
			rows[j + 1] = blank
		else
			for i = 0, n - 1 do
				local x = i + 0.5 - half
				local d2 = x * x + y2
				if d2 >= hi2 then
					row[i + 1] = clear
				elseif d2 <= lo2 then
					row[i + 1] = inner
				else
					row[i + 1] = texel(cov(sqrt(d2)))
				end
			end
			rows[j + 1] = concat(row)
		end
	end
	return { w = n, h = n, data = concat(rows) }
end

--- A ring, outer radius r px, line px thick (a texel's coverage is taken
-- as the part of a 1 px wide strip across the edge that is inside).
function M.ring(r, line)
	local ri = r - line
	return round_pic(r, ri - 0.5, TEXEL[0], function(d)
		return clamp01(r - d + 0.5) - clamp01(ri - d + 0.5)
	end)
end

--- A filled disc of radius r px.
function M.disc(r)
	return round_pic(r, r - 0.5, TEXEL[255], function(d)
		return clamp01(r - d + 0.5)
	end)
end

-- Letters. Units are cap heights: x from the letter's left, y up from the
-- baseline (0) to the cap top (1). Shapes:
--   { "rect", x0, y0, x1, y1 }
--   { "slant", y0, y1, xl, xr, k }  between y0 and y1, from xl + k*y to xr + k*y
--   { "half", cx, cy, rxo, ryo, rxi, ryi, side }  the part of an elliptical
--       ring (outer semi-axes rxo, ryo; inner rxi, ryi) on one side of its
--       centre: "right" (x >= cx) or "below" (y <= cy)
local S, B = M.STEM, M.BAR

local function glyphs()
	local g = {}
	local w
	-- T
	w = 0.74
	g.T = { w = w, { "rect", 0, 1 - B, w, 1 }, { "rect", (w - S) / 2, 0, (w + S) / 2, 1 } }
	-- H: crossbar at mid height
	w = 0.72
	g.H = { w = w, { "rect", 0, 0, S, 1 }, { "rect", w - S, 0, w, 1 }, { "rect", 0, 0.51 - B / 2, w, 0.51 + B / 2 } }
	-- F: the middle bar a touch shorter than the top one, just below mid height
	w = 0.64
	g.F = { w = w, { "rect", 0, 0, S, 1 }, { "rect", 0, 1 - B, w, 1 }, { "rect", 0, 0.483 - B / 2, w * 0.95, 0.483 + B / 2 } }
	-- E
	w = 0.62
	g.E = { w = w, { "rect", 0, 0, S, 1 }, { "rect", 0, 1 - B, w, 1 }, { "rect", 0, 0.51 - B / 2, w * 0.96, 0.51 + B / 2 },
		{ "rect", 0, 0, w, B } }
	-- I: slab serifs top and bottom
	w = 0.60
	g.I = { w = w, { "rect", 0, 1 - B, w, 1 }, { "rect", 0, 0, w, B }, { "rect", (w - S) / 2, 0, (w + S) / 2, 1 } }
	-- U: two stems and a round bottom (half an elliptical ring), which dips
	-- a little below the baseline as round letters do
	w = 0.72
	local ry, dip = 0.40, 0.02
	g.U = { w = w, { "rect", 0, ry, S, 1 }, { "rect", w - S, ry, w, 1 },
		{ "half", w / 2, ry, w / 2, ry + dip, w / 2 - S, ry + dip - B, "below" } }
	-- R: a round bowl on the top 0.635 and a straight leg from it to the bottom right
	w = 0.72
	local yb = 1 - 0.635 -- bottom of the bowl
	local ro = 0.635 / 2 -- the bowl's outer half-height
	local bx = 0.71 - ro -- where the bowl's straight bars end and its curve begins
	g.R = { w = w, { "rect", 0, 0, S, 1 }, { "rect", 0, 1 - B, bx, 1 }, { "rect", 0, yb, bx, yb + B },
		{ "half", bx, yb + ro, ro, ro, ro - S, ro - B, "right" },
		{ "slant", 0, yb + B / 2, w - 0.21, w, -0.5 } }
	return g
end

M.GLYPHS = glyphs()

local function inside(sh, x, y)
	local kind = sh[1]
	if kind == "rect" then
		return x >= sh[2] and x <= sh[4] and y >= sh[3] and y <= sh[5]
	elseif kind == "slant" then
		if y < sh[2] or y > sh[3] then
			return false
		end
		local dx = sh[6] * y
		return x >= sh[4] + dx and x <= sh[5] + dx
	else -- half
		local cx, cy = sh[2], sh[3]
		if sh[8] == "right" then
			if x < cx then
				return false
			end
		elseif y > cy then
			return false
		end
		local ox, oy = (x - cx) / sh[4], (y - cy) / sh[5]
		if ox * ox + oy * oy > 1 then
			return false
		end
		local ix, iy = (x - cx) / sh[6], (y - cy) / sh[7]
		return ix * ix + iy * iy > 1
	end
end

--- A word: text in capitals (each letter must be in M.GLYPHS), cap height
-- cap px, the middle of its cells and of its cap height on the middle of
-- the picture (the cap top moved up to the next whole texel, so the top
-- bars are crisp).
function M.word(text, cap)
	local n = #text
	local adv = M.ADVANCE * cap
	local wpx = n * adv
	local W = pow2(ceil(wpx + 8))
	local H = pow2(ceil(cap + 6))
	local x0 = W / 2 - wpx / 2 + M.SHIFT * cap -- left of the first cell, px
	local y0 = ceil(H / 2 + cap / 2 - 0.01) - cap -- baseline, px
	local cov = {}
	for k = 1, W * H do
		cov[k] = 0
	end
	local ns = M.SAMPLES
	local step = 1 / ns
	local unit = 1 / (ns * ns)
	for li = 1, n do
		local gl = assert(M.GLYPHS[text:sub(li, li)], "touch_art: no letter " .. text:sub(li, li))
		local gx = x0 + (li - 1) * adv + (adv - gl.w * cap) / 2 -- the letter's left, px
		-- the texels the letter can touch (the R's leg and every shape stay inside 0..w, 0..1)
		local c0 = floor(gx) - 1
		local c1 = ceil(gx + gl.w * cap) + 1
		local r0 = floor(y0) - 1
		local r1 = ceil(y0 + cap) + 1
		for r = r0, r1 do
			for c = c0, c1 do
				local hits = 0
				for sj = 0, ns - 1 do
					local y = (r + (sj + 0.5) * step - y0) / cap
					for si = 0, ns - 1 do
						local x = (c + (si + 0.5) * step - gx) / cap
						for k = 1, #gl do
							if inside(gl[k], x, y) then
								hits = hits + 1
								break
							end
						end
					end
				end
				if hits > 0 then
					local i = r * W + c + 1
					cov[i] = cov[i] + hits * unit
				end
			end
		end
	end
	-- cov is laid out from the bottom up; the picture goes from the top down
	local out = {}
	for r = H - 1, 0, -1 do
		local base = r * W
		for c = 1, W do
			out[#out + 1] = texel(cov[base + c])
		end
	end
	return { w = W, h = H, data = concat(out) }
end

--- Alpha (0..1) of texel column c, row r (0-based, row 0 at the top).
function M.alpha(pic, c, r)
	return pic.data:byte((r * pic.w + c) * 4 + 4) / 255
end

return M
