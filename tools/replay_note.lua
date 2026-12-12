-- A REPLAY NOTE read back (notes/NAME.md and NAME.tape.lua: the page's NOTE button,
-- tools/serve_web.py): its replay is opened in a match made the same way, and what the
-- match had over it is printed, for whoever is looking into the comment.
--
--   luajit tools/replay_note.lua notes/NAME            the note, and the replay tick by tick round where it was made
--   luajit tools/replay_note.lua notes/NAME FROM TO    ... over those ticks (the replay's own run from first to last)
--   luajit tools/replay_note.lua notes/NAME FROM TO N  ... every Nth of them
--
-- "exactly the note's" says whether this checkout's match is the one the note was made
-- by: if not, check out the commit the note names and run this there.
-- From other Lua: local S, note = dofile("tools/replay_note.lua").open("notes/NAME")
-- gives the match (play/match.lua's S) in the replay, to step with play/replay.lua.
package.path = "playground/?.lua;" .. package.path
local match = require("play.match")
local replay = require("play.replay")

local M = {}

function M.open(name)
	name = name:gsub("%.md$", ""):gsub("%.tape%.lua$", "")
	local f = assert(io.open(name .. ".tape.lua", "rb"), "no such note: " .. name)
	local text = f:read("*a")
	f:close()
	local note = assert(replay.read(text))
	local S = match.new({ about = note.about, human = note.human })
	-- (a note from before a setting was added has no value for it, and the match refuses a
	-- config that is not whole: it is given this checkout's. M.filled lists them, and the
	-- match is then not the note's, whatever its hash says)
	M.filled = {}
	local function fill(have, now, path)
		for k, v in pairs(now) do
			if have[k] == nil then
				have[k] = type(v) == "table" and fill({}, v, path .. k .. ".") or v
				if type(v) ~= "table" then
					M.filled[#M.filled + 1] = path .. k
				end
			elseif type(v) == "table" and type(have[k]) == "table" then
				fill(have[k], v, path .. k .. ".")
			end
		end
		return have
	end
	if type(note.snap.cfg) == "table" then
		fill(note.snap.cfg, S.st.cfg, "")
	end
	local ok, same = replay.open(S, note)
	if not ok then
		-- (the match's saved state has changed shape since the note was made: only the match
		-- of the note's own commit can open it)
		local commit = "the commit its .md names"
		local md = io.open(name .. ".md", "rb")
		if md then
			commit = md:read("*a"):match("%- commit: (%w+)") or commit
			md:close()
		end
		error(("%s cannot be opened by this checkout's match (%s). It was made by %s: check that out (a worktree will do) and run this there."):format(name, tostring(same), commit), 0)
	end
	return S, note, same and #M.filled == 0, name
end

local function line(S)
	local st = S.st
	local b = st.ball
	local out = { ("%5d  ball %7.2f %7.2f %5.2f  v %6.1f %6.1f %6.1f"):format(st.tick, b.x, b.y, b.z, b.vx, b.vy, b.vz) }
	if (b.net_goal or 0) ~= 0 then
		out[#out + 1] = ("net g%d p%d %s d%.2f across %.2f"):format(b.net_goal, b.net_panel, b.net_held ~= 0 and "held" or "free", b.net_depth, b.net_ua or 0)
		if (b.net_p2 or 0) ~= 0 then
			out[#out + 1] = ("+ p%d d%.2f"):format(b.net_p2, b.net_d2)
		end
	end
	if (b.owner or 0) > 0 then
		out[#out + 1] = "owner " .. b.owner
	end
	if (b.held_by or 0) > 0 then
		out[#out + 1] = "held by " .. b.held_by
	end
	for _, e in ipairs(S.events) do
		local bits = { e.type }
		for _, k in ipairs({ "player", "team", "goal", "speed", "kind" }) do
			if e[k] ~= nil then
				bits[#bits + 1] = k .. "=" .. (type(e[k]) == "number" and ("%.4g"):format(e[k]) or tostring(e[k]))
			end
		end
		out[#out + 1] = "[" .. table.concat(bits, " ") .. "]"
	end
	return table.concat(out, "  ")
end

if arg and arg[0] and arg[0]:find("replay_note") and arg[1] then
	local S, note, same, name = M.open(arg[1])
	local md = io.open(name .. ".md", "r")
	if md then
		print(md:read("*a"))
		md:close()
	end
	if #M.filled > 0 then
		table.sort(M.filled)
		print("settings the note is from before, given this checkout's: " .. table.concat(M.filled, ", "))
	end
	local at, first, last, goal = replay.where(S)
	print(("%s, ticks %d to %d, made at %d%s; this checkout's match is %s"):format(note.about and "CONTROL HIM" or "11 v 11", first, last, at,
		goal and (", goal at " .. goal) or "", same and "exactly the note's" or "NOT the note's (check out its commit)"))
	local from, to, every = tonumber(arg[2]) or at - 30, tonumber(arg[3]) or at + 30, tonumber(arg[4]) or 1
	from, to = math.max(first, from), math.min(last, to)
	replay.seek(S, from)
	while true do
		local t = S.st.tick
		if (t - from) % every == 0 or #S.events > 0 or t == at then
			print((t == at and ">" or " ") .. line(S))
		end
		if t >= to or not replay.forward(S) then
			break
		end
	end
end

return M
