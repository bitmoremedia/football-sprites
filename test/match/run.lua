-- test/match/run.lua
-- Runs the match's own tests (playground/match: football-game's simulation, which is
-- this repo's now) under plain LuaJIT, normally from the repo root:
--   luajit test/match/run.lua              every test/match/*_spec.lua
--   luajit test/match/run.lua ball_spec    only the named spec(s)
--   luajit test/match/run.lua -q           only failures and the summary
-- Exits non-zero if any test fails or a spec cannot be loaded.
--
-- The specs came with the match from football-game and are written for its layout: the
-- library at match/ and themselves at test/. Here the library is at playground/match/
-- and they are at test/match/, so: "match.*" is found under playground/, "test.*" under
-- test/match/, T.root is playground/ (a spec reads the library's files from there) and
-- T.repo is this repo (tools/, and test/match/fixtures).

-- Works from any directory: paths are taken relative to this file's repo root.
local repo = (arg and arg[0] or ""):match("^(.*)/test/match/run%.lua$") or "."
local root = repo .. "/playground"
package.path = root .. "/?.lua;" .. package.path
table.insert(package.loaders, 2, function(name)
	local rest = name:match("^test%.(.+)$")
	if not rest then
		return nil
	end
	local path = repo .. "/test/match/" .. rest:gsub("%.", "/") .. ".lua"
	local chunk, err = loadfile(path)
	return chunk or ("\n\tno file '" .. path .. "' (" .. tostring(err) .. ")")
end)

local T = require("test.harness")
T.root = root
T.repo = repo

local names = {}
for _, a in ipairs(arg or {}) do
	if a == "-q" then
		T.quiet = true
	else
		a = a:gsub("^test/", ""):gsub("%.lua$", "")
		names[#names + 1] = a
	end
end

if #names == 0 then
	local p = io.popen("ls '" .. repo .. "/test/match' 2>/dev/null")
	if p then
		for line in p:lines() do
			local name = line:match("^(.+_spec)%.lua$")
			if name then
				names[#names + 1] = name
			end
		end
		p:close()
	end
	table.sort(names)
end

if #names == 0 then
	print("no spec files found under " .. repo .. "/test/match")
	os.exit(1)
end

local load_errors = 0
for _, name in ipairs(names) do
	T.current_spec = name
	local chunk, err = loadfile(repo .. "/test/match/" .. name .. ".lua")
	if not chunk then
		load_errors = load_errors + 1
		print("FAIL  " .. name .. ": cannot load: " .. tostring(err))
	else
		local ok, run_err = xpcall(chunk, debug.traceback)
		if not ok then
			load_errors = load_errors + 1
			print("FAIL  " .. name .. ": error outside a test: " .. tostring(run_err))
		end
	end
end

print(string.format("\n%d passed, %d failed, %d spec errors (%d spec files)", T.passed, T.failed, load_errors, #names))
if T.failed > 0 then
	print("failed tests:")
	for _, label in ipairs(T.failures) do
		print("  " .. label)
	end
end
os.exit((T.failed > 0 or load_errors > 0) and 1 or 0)
