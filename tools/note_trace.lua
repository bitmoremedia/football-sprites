-- A REPLAY NOTE traced (tools/replay_note.lua opens it): what happened in its replay, and
-- how the ball moved tick by tick by one man. For finding the moment a comment is about,
-- and for the house rule that the ball never skips (CLAUDE.md): run it after a change to how
-- a ball is received or carried, on a note where one is, and read the "moved" column.
--
--   luajit tools/note_trace.lua notes/NAME                 every kick, touch, catch, goal and ball out of play in the replay
--   luajit tools/note_trace.lua notes/NAME MAN FROM TO     man MAN (his id, as the first form prints it) and the ball over those ticks:
--                                                          how far the ball moved that tick, where it is to him (ahead of him the way he
--                                                          faces, to his left), his pace, whose it is, and how many ticks his foot is
--                                                          still bringing it round for (dribble.lua HIS FOOT BRINGS IT ROUND)
--
-- A rolling ball moves a little less each tick. One that moves much further in a tick than
-- in the tick before, with nobody having kicked it, has skipped.
-- The replay is run by THIS checkout's match from the note's start: after a change to the
-- match it stops being the note's own from the tick the change first bites (the pad's ticks
-- after that are the owner's answers to a match that is no longer there). That is how a fix
-- is tried on the moment it was reported in; "exactly the note's" below says which it is.
package.path = "playground/?.lua;" .. package.path
local note_tool = dofile("tools/replay_note.lua")
local replay = require("play.replay")

local name = arg[1]
if not name then
	print("usage: luajit tools/note_trace.lua notes/NAME [MAN FROM TO]")
	os.exit(1)
end
local S, _, same = note_tool.open(name)
print(same and "exactly the note's match" or "NOT the note's own match (this checkout's match has changed since, or the note lacked a setting)")
local _, first, last = replay.where(S)
local man, from, to = tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4])

local function driven(st)
	local c = st.control
	return c and c[1] and c[1].player or 0
end

if not man then
	print(("ticks %d to %d"):format(first, last))
	replay.seek(S, first)
	local n = 0
	while true do
		local st = S.st
		for _, e in ipairs(S.events) do
			if e.type == "kick" or e.type == "goal" or (e.type == "touch" and e.kind ~= "turn") or e.type == "catch" or e.type == "out" or e.type == "restart_taken" then
				local s = ("%d %s"):format(st.tick, e.type)
				for _, k in ipairs({ "player", "kind", "style", "through", "lofted", "cross", "to", "px", "py", "speed", "body", "team" }) do
					if e[k] ~= nil then
						s = s .. " " .. k .. "=" .. (type(e[k]) == "number" and ("%.4g"):format(e[k]) or tostring(e[k]))
					end
				end
				local b = st.ball
				print(s .. ("  | ball %.1f,%.1f,%.1f going %.1f,%.1f  the owner has man %d"):format(b.x, b.y, b.z, b.vx, b.vy, driven(st)))
			end
		end
		n = n + 1
		if n % 500 == 0 then
			collectgarbage()
		end
		if not replay.forward(S) then
			break
		end
	end
	os.exit(0)
end

from, to = from or first, to or last
replay.seek(S, from)
local lx, ly
while true do
	local st = S.st
	local p, b = st.players[man], st.ball
	if not p then
		print("no man " .. man)
		os.exit(1)
	end
	local moved = lx and math.sqrt((b.x - lx) ^ 2 + (b.y - ly) ^ 2) or 0
	local lead = (b.x - p.x) * p.fx + (b.y - p.y) * p.fy
	local left = (b.x - p.x) * -p.fy + (b.y - p.y) * p.fx
	local said = ""
	for _, e in ipairs(S.events) do
		if e.type == "kick" or e.type == "touch" then
			said = said .. (" [%s %s by %s]"):format(e.type, tostring(e.kind), tostring(e.player))
		end
	end
	print(("%d ball %7.2f,%7.2f %4.2f up, moved %.2f | to him %5.2f ahead %5.2f left | man %6.1f,%6.1f pace %4.1f | owner %d, foot %d, the owner has man %d%s"):format(
		st.tick, b.x, b.y, b.z, moved, lead, left, p.x, p.y, math.sqrt(p.vx * p.vx + p.vy * p.vy), b.owner, p.drag or 0, driven(st), said))
	lx, ly = b.x, b.y
	if st.tick >= to or not replay.forward(S) then
		break
	end
end
