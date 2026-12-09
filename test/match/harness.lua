-- test/harness.lua
-- Minimal test helper written for this project (no dependencies).
--   local T = require("test.harness")
--   T.test("name", function() T.eq(1 + 1, 2) end)
-- Tests run as they are declared; test/run.lua prints the summary.

local T = {
	passed = 0,
	failed = 0,
	failures = {},
	current_spec = "?",
	quiet = false,
	root = ".", -- repo root, set by test/run.lua
}

local function fmt(v)
	if type(v) == "number" then
		return string.format("%.17g", v)
	end
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function raise(msg, user_msg)
	if user_msg ~= nil then
		msg = tostring(user_msg) .. ": " .. msg
	end
	error(msg, 3)
end

function T.fail(msg)
	error(tostring(msg), 2)
end

function T.ok(cond, msg)
	if not cond then
		raise("expected a true value, got " .. fmt(cond), msg)
	end
end

function T.no(cond, msg)
	if cond then
		raise("expected false/nil, got " .. fmt(cond), msg)
	end
end

function T.eq(got, want, msg)
	if got ~= want then
		raise("got " .. fmt(got) .. ", want " .. fmt(want), msg)
	end
end

function T.ne(got, other, msg)
	if got == other then
		raise("got " .. fmt(got) .. ", wanted anything else", msg)
	end
end

--- |got - want| <= tol
function T.near(got, want, tol, msg)
	if type(got) ~= "number" or got ~= got or math.abs(got - want) > tol then
		raise("got " .. fmt(got) .. ", want " .. fmt(want) .. " +- " .. fmt(tol), msg)
	end
end

function T.lt(a, b, msg)
	if not (a < b) then
		raise("expected " .. fmt(a) .. " < " .. fmt(b), msg)
	end
end

function T.le(a, b, msg)
	if not (a <= b) then
		raise("expected " .. fmt(a) .. " <= " .. fmt(b), msg)
	end
end

function T.gt(a, b, msg)
	if not (a > b) then
		raise("expected " .. fmt(a) .. " > " .. fmt(b), msg)
	end
end

function T.ge(a, b, msg)
	if not (a >= b) then
		raise("expected " .. fmt(a) .. " >= " .. fmt(b), msg)
	end
end

--- Declare and immediately run one test.
function T.test(name, fn)
	local label = T.current_spec .. ": " .. name
	local ok, err = xpcall(fn, function(e)
		return debug.traceback(tostring(e), 2)
	end)
	if ok then
		T.passed = T.passed + 1
		if not T.quiet then
			print("ok    " .. label)
		end
	else
		T.failed = T.failed + 1
		T.failures[#T.failures + 1] = label
		print("FAIL  " .. label)
		print("      " .. tostring(err):gsub("\n", "\n      "))
	end
end

return T
