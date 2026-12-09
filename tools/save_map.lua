-- A diagram of where the match's keeper saves shots, at the match's goal and at others.
--
--   luajit tools/save_map.lua OUT.svg [--rating N] [GOAL[:TALL] ...]
--
-- Each GOAL is a goal that many times the match's own across (play/match.lua GOAL), and
-- TALL that many times taller again (default: as much taller as wider). With none: 1, 1.05
-- and 1.1. The keeper is the match's (GOAL_KEEPER), rated N (5) for agility, speed and
-- handling, and does not change with the goal; a shot's height goes with the bar, as in
-- the match (play/match.lua sized).
--
-- What is drawn, a column a goal and a row a distance: the goal from the front, and one
-- mark for every shot struck straight at it from that far out, where it crosses the goal
-- line, every STEP m across the mouth: a held shot (the upper row of marks) and a tap
-- along the grass (the lower). Each shot is played twice in the match's own kick-about
-- (match/sim, the sandbox): once with no keeper, for where it crosses the line, and once
-- with him, for whether it goes in. Standing shots by a man facing the goal, nothing
-- bending them, the keeper set on his position and not coming out (keeper.rush_zone 0):
-- his reach, and nothing else. tools/save_map.sh makes a PNG of it.
--
-- One run, and little of it: a shot is a few hundred ticks of a two-man world, and the
-- garbage is collected after each (README: headless runs and memory).
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")
local world = require("match.sim.world")
local util = require("match.sim.util")
local simball = require("match.sim.ball")
local simkick = require("match.sim.kick")
local defaults = require("match.config.defaults")

local out = assert(arg[1], "usage: luajit tools/save_map.lua OUT.svg [--rating N] [GOAL[:TALL] ...]")
local rating, sizes = 5, {}
do
	local i = 2
	while arg[i] do
		if arg[i] == "--rating" then
			rating = assert(tonumber(arg[i + 1]), "--rating N")
			i = i + 2
		else
			local g, t = arg[i]:match("^([%d%.]+):?([%d%.]*)$")
			sizes[#sizes + 1] = { goal = assert(tonumber(g), "a goal size: " .. arg[i]), tall = tonumber(t) }
			i = i + 1
		end
	end
end
if #sizes == 0 then
	sizes = { { goal = 1 }, { goal = 1.05 }, { goal = 1.1 } }
end

local STEP = 0.35 -- m across the mouth between one shot and the next
local ROWS = { 12, 18, 24 } -- m from the goal line: a row of the diagram each
local ALL = { 10, 12, 14, 16, 18, 20, 22, 24, 26, 28 } -- and for the share at the head of a column

-- the match's config for a goal, with or without its keeper
local function config(size, keeper)
	local over = match.sized(nil, nil, nil, match.GOAL * size.goal, match.GOAL_TALL * (size.tall or 1))
	over.free_kick = nil
	over.kick.bar_chance, over.kick.error_base, over.kick.error_control = 0, 0, 0
	over.dribble = { sticky = 1 }
	over.keeper = { rush_zone = 0, active = keeper and 1 or 0 }
	for key, v in pairs(match.GOAL_KEEPER) do
		over.keeper[key] = v
	end
	local a = (rating - 1) / 9
	over.attrs = { default = { agility = a, speed = a, handling = a } }
	return util.deep_merge(defaults, over)
end

-- One shot from gap m out, y across, held or tapped: does it go in, and where the middle of
-- the ball crosses the goal line (y, z), or nil where it never does
local function shot(cfg, seed, gap, y, held)
	local st = world.new(cfg, seed)
	local p, b = st.players[1], st.ball
	local line = st.geom.half_length
	local x = line - gap
	p.x, p.y, p.speed, p.vx, p.vy, p.dir, p.fx, p.fy = x, y, 0, 0, 0, 1, 1, 0
	simball.place(b, x + st.cfg.dribble.carry_distance, y, 0)
	simball.launch(b, 0, 0, 0, 0, 0)
	b.at_ticks = 0
	local hold = held and simkick.hold_ticks(st.cfg) or 2
	local goal, cy, cz = false, nil, nil
	local px, py, pz = b.x, b.y, b.z
	for t = 1, 40 + hold + 240 do
		world.step(st, { { mx = 0, my = 0, kick = t > 40 and t <= 40 + hold, through = false, reset = false } })
		if not cy and px < line and b.x >= line then
			local u = (line - px) / (b.x - px)
			cy, cz = py + (b.y - py) * u, pz + (b.z - pz) * u + st.cfg.ball.radius
		end
		px, py, pz = b.x, b.y, b.z
		for _, e in ipairs(st.events) do
			goal = goal or e.type == "goal"
		end
		if goal then
			break
		end
	end
	collectgarbage()
	return goal, cy, cz
end

-- every shot of a goal: marks[gap][kind] = { { y, z, state } }, state "in", "saved" or "off"
-- (off: it would not have gone in with nobody there), and the counts
local function sweep(size)
	local empty, kept = config(size, false), config(size, true)
	local geom = world.new(kept, 1).geom
	local half = geom.goal_half_width
	local marks, seed = {}, 0
	local n = math.floor((half + 0.5) / STEP)
	for _, gap in ipairs(ALL) do
		marks[gap] = {}
		for _, held in ipairs({ true, false }) do
			local row = { on = 0, scored = 0 }
			for i = -n, n do
				seed = seed + 1
				local y = i * STEP
				local open, cy, cz = shot(empty, seed, gap, y, held)
				local state = "off"
				if open then
					row.on = row.on + 1
					if shot(kept, seed, gap, y, held) then
						state, row.scored = "in", row.scored + 1
					else
						state = "saved"
					end
				end
				row[#row + 1] = { y = cy or y, z = cz or (held and kept.kick.shot_top - kept.ball.radius or kept.ball.radius), state = state }
			end
			marks[gap][held and "held" or "tap"] = row
		end
	end
	return { marks = marks, geom = geom, cfg = kept }
end

local results = {}
for i, size in ipairs(sizes) do
	results[i] = sweep(size)
	io.stderr:write(("save_map: goal %g of %d done\n"):format(i, #sizes))
end

-- THE DRAWING. White, two colours that a colour-blind reader tells apart (blue, orange),
-- and a shape each as well: a full disc goes in, a ring is saved.
local IN, SAVED, OFF, INK, SOFT, LINE = "#257de0", "#f47230", "#b8b8b8", "#191919", "#666666", "#d9d9d9"
local PX = 30 -- pixels a metre
local widest, tallest = 0, 0
for _, r in ipairs(results) do
	widest = math.max(widest, 2 * (r.geom.goal_half_width + 2 * r.geom.post_radius))
	tallest = math.max(tallest, r.geom.bar_height + 2 * r.geom.post_radius)
end
local PAD, LEFT, TOP = 34, 96, 150
local col_w = widest * PX + 2 * PAD
local row_h = tallest * PX + 86
local W, H = math.ceil(LEFT + #results * col_w + 20), math.ceil(TOP + #ROWS * row_h + 20)
local s = {}
local function add(fmt, ...)
	s[#s + 1] = select("#", ...) > 0 and fmt:format(...) or fmt
end
local function text(x, y, size, fill, anchor, weight, str)
	add('<text x="%.1f" y="%.1f" font-size="%d" fill="%s" text-anchor="%s" font-weight="%s">%s</text>', x, y, size, fill, anchor, weight, str)
end
local function share(row)
	return row.on > 0 and math.floor(100 * row.scored / row.on + 0.5) or 0
end
add('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="-apple-system, Helvetica, Arial, sans-serif">', W, H, W, H)
add('<rect width="%d" height="%d" fill="#ffffff"/>', W, H)
text(20, 34, 22, INK, "start", 700, ("Where the keeper saves shots (keeper rated %d)"):format(rating))
text(20, 58, 14, SOFT, "start", 400, "Each mark is one shot struck straight at goal, drawn where it crosses the goal line. Upper row: a held shot. Lower row: a tap along the grass.")
-- the legend: a shape and a word each
local lx = 20
add('<circle cx="%d" cy="80" r="6" fill="%s"/>', lx + 6, IN)
text(lx + 18, 85, 14, INK, "start", 600, "goes in")
add('<circle cx="%d" cy="80" r="5" fill="#ffffff" stroke="%s" stroke-width="2.5"/>', lx + 96, SAVED)
text(lx + 108, 85, 14, INK, "start", 600, "saved")
add('<line x1="%d" y1="75" x2="%d" y2="85" stroke="%s" stroke-width="2"/><line x1="%d" y1="85" x2="%d" y2="75" stroke="%s" stroke-width="2"/>', lx + 172, lx + 182, OFF, lx + 172, lx + 182, OFF)
text(lx + 190, 85, 14, INK, "start", 600, "post, wide or stops short")
add('<rect x="%d" y="72" width="8" height="16" rx="4" fill="#ececec" stroke="%s"/>', lx + 390, LINE)
text(lx + 406, 85, 14, INK, "start", 600, "the keeper, standing")

for ci, r in ipairs(results) do
	local g, size = r.geom, sizes[ci]
	local cx = LEFT + (ci - 0.5) * col_w
	local name = ci == 1 and size.goal == 1 and "The goal now" or ("%+.0f%%"):format((size.goal - 1) * 100)
	if size.tall and size.tall ~= 1 then
		name = name .. (", %+.0f%% taller again"):format((size.tall - 1) * 100)
	end
	text(cx, 116, 17, INK, "middle", 700, ("%s: %.2f m wide, %.2f m under the bar"):format(name, 2 * g.goal_half_width, g.bar_height))
	local on, scored = 0, 0
	for _, gap in ipairs(ALL) do
		on, scored = on + r.marks[gap].held.on, scored + r.marks[gap].held.scored
	end
	text(cx, 136, 14, SOFT, "middle", 400, ("held shots from 10 to 28 m: %d%% go in (%d of %d)"):format(math.floor(100 * scored / math.max(on, 1) + 0.5), scored, on))
	for ri, gap in ipairs(ROWS) do
		local ground = TOP + ri * row_h - 50
		local function X(y)
			return cx + y * PX
		end
		local function Y(z)
			return ground - z * PX
		end
		if ci == 1 then
			text(20, Y(g.bar_height / 2) + 5, 16, INK, "start", 700, ("%d m out"):format(gap))
		end
		-- the grass, the keeper, the frame
		add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1"/>', cx - col_w / 2 + 8, ground, cx + col_w / 2 - 8, ground, LINE)
		local kw = 2 * r.cfg.player.body_radius
		add('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="#ececec" stroke="%s"/>', X(-kw / 2), Y(r.cfg.keeper.stand_height), kw * PX, r.cfg.keeper.stand_height * PX, kw * PX / 2, LINE)
		local pr, hw, bar = g.post_radius, g.goal_half_width, g.bar_height
		add('<path d="M %.1f %.1f L %.1f %.1f L %.1f %.1f L %.1f %.1f" fill="none" stroke="%s" stroke-width="%.1f" stroke-linejoin="round"/>',
			X(-hw - pr), ground, X(-hw - pr), Y(bar + pr), X(hw + pr), Y(bar + pr), X(hw + pr), ground, "#8c8c8c", 2 * pr * PX)
		-- the shots
		for _, kind in ipairs({ "held", "tap" }) do
			local row = r.marks[gap][kind]
			local rad = r.cfg.ball.radius * PX
			for _, m in ipairs(row) do
				local x, y = X(m.y), Y(m.z)
				if m.state == "in" then
					add('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#ffffff" stroke-width="1"/>', x, y, rad, IN)
				elseif m.state == "saved" then
					add('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#ffffff" stroke="%s" stroke-width="2"/>', x, y, rad - 1, SAVED)
				else
					add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/><line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="1.5"/>',
						x - 3, y - 3, x + 3, y + 3, OFF, x - 3, y + 3, x + 3, y - 3, OFF)
				end
			end
		end
		local held, tap = r.marks[gap].held, r.marks[gap].tap
		text(cx, ground + 22, 14, INK, "middle", 400, ("held: %d%% go in (%d of %d)   tap: %d%% (%d of %d)"):format(share(held), held.scored, held.on, share(tap), tap.scored, tap.on))
	end
end
add("</svg>")
local f = assert(io.open(out, "w"))
f:write(table.concat(s, "\n"), "\n")
f:close()
print(W, H)
