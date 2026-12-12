-- A JSON reader for the tests, as much of one as a place.json and life.json need (luajit has
-- none; the engine's json.decode reads them in the game). test/world_spec.lua, test/life_spec.lua
local function json_decode(text)
	local at = 1
	local function space()
		at = text:find("[^ \t\r\n]", at) or #text + 1
	end
	local value
	local function str()
		local out = {}
		at = at + 1
		while true do
			local c = text:sub(at, at)
			if c == '"' then
				at = at + 1
				return table.concat(out)
			elseif c == "\\" then
				local e = text:sub(at + 1, at + 1)
				local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
				if e == "u" then
					out[#out + 1] = string.char(math.min(255, tonumber(text:sub(at + 2, at + 5), 16)))
					at = at + 6
				else
					out[#out + 1] = map[e] or e
					at = at + 2
				end
			elseif c == "" then
				error("unfinished string")
			else
				out[#out + 1] = c
				at = at + 1
			end
		end
	end
	function value()
		space()
		local c = text:sub(at, at)
		if c == "{" then
			local t = {}
			at = at + 1
			space()
			if text:sub(at, at) == "}" then
				at = at + 1
				return t
			end
			while true do
				space()
				local k = str()
				space()
				assert(text:sub(at, at) == ":", "a ':' at " .. at)
				at = at + 1
				t[k] = value()
				space()
				local d = text:sub(at, at)
				at = at + 1
				if d == "}" then
					return t
				end
				assert(d == ",", "a ',' at " .. at)
			end
		elseif c == "[" then
			local t = {}
			at = at + 1
			space()
			if text:sub(at, at) == "]" then
				at = at + 1
				return t
			end
			while true do
				t[#t + 1] = value()
				space()
				local d = text:sub(at, at)
				at = at + 1
				if d == "]" then
					return t
				end
				assert(d == ",", "a ',' at " .. at)
			end
		elseif c == '"' then
			return str()
		elseif text:sub(at, at + 3) == "true" then
			at = at + 4
			return true
		elseif text:sub(at, at + 4) == "false" then
			at = at + 5
			return false
		elseif text:sub(at, at + 3) == "null" then
			at = at + 4
			return nil
		end
		local num = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", at)
		assert(num and #num > 0, "a value at " .. at)
		at = at + #num
		return tonumber(num)
	end
	return value()
end

return { decode = json_decode }
