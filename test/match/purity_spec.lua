-- Runs tools/check_sim_purity.sh against the real sim and against fixtures.
local T = require("test.harness")

local ROOT = T.repo -- (this repo: tools/ and test/match/fixtures)

local function check(dir, flag)
	local cmd = "bash '" .. ROOT .. "/tools/check_sim_purity.sh'"
	if flag then
		cmd = cmd .. " " .. flag
	end
	if dir then
		cmd = cmd .. " '" .. ROOT .. "/" .. dir .. "'"
	end
	local p = assert(io.popen(cmd .. ' 2>&1; echo "EXIT:$?"'))
	local out = p:read("*a")
	p:close()
	local code = tonumber(out:match("EXIT:(%d+)%s*$"))
	return code, out
end

-- Every line of `file` ending in "-- BAD" must be reported at its line, and
-- no other line may be. Returns the number of planted violations.
local function planted(out, dir, file)
	local reported = {}
	for line in out:gmatch(file:gsub("%.", "%%.") .. ":(%d+):") do
		reported[tonumber(line)] = true
	end
	local n, expected = 0, 0
	for text in io.lines(ROOT .. "/" .. dir .. "/" .. file) do
		n = n + 1
		local bad = text:match("%-%- BAD%s*$") ~= nil
		if bad then
			expected = expected + 1
		end
		T.eq(reported[n] == true, bad, file .. " line " .. n .. ": " .. text)
	end
	return expected
end

T.test("match/sim is pure, and the rest of the library boundary is clean", function()
	local code, out = check()
	T.eq(code, 0, out)
	T.ok(out:match("OK %(%d+ files%)"), out)
	T.ok(out:match("boundary OK %(%d+ files"), out)
end)

T.test("tricky but legal code is accepted", function()
	local code, out = check("test/match/fixtures/purity_ok")
	T.eq(code, 0, out)
end)

T.test("every planted violation is reported at its line, and nothing else is", function()
	local code, out = check("test/match/fixtures/purity_bad")
	T.eq(code, 1, out)
	T.gt(planted(out, "test/match/fixtures/purity_bad", "violations.lua"), 25)
end)

T.test("accidental globals, _G, aliases and conversions cannot slip through", function()
	local code, out = check("test/match/fixtures/purity_bad")
	T.eq(code, 1, out)
	T.ge(planted(out, "test/match/fixtures/purity_bad", "bypasses.lua"), 25)
	T.ok(out:find("write to the global 'touch_memory'", 1, true), "a missing local is named")
end)

T.test("the boundary pass refuses engine calls, globals and foreign requires", function()
	local code, out = check("test/match/fixtures/boundary_bad", "--boundary")
	T.eq(code, 1, out)
	T.gt(planted(out, "test/match/fixtures/boundary_bad", "violations.lua"), 8)
	-- and the same file is far from pure enough for the sim itself
	local strict = check("test/match/fixtures/boundary_bad")
	T.eq(strict, 1)
end)

T.test("a missing directory is a usage error, not a pass", function()
	local code = check("test/match/fixtures/no_such_dir")
	T.eq(code, 2)
	T.eq((check(nil, "--boundary")), 2)
end)
