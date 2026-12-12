-- THE WORLD'S PICTURES (render/world.*): fetched and made into textures while the game runs,
-- never put in the game's archive. A place's pictures are files in world/places/NAME/
-- (playground/world/places/ here; tools/playground.sh web copies the folder beside the web
-- page), so they cost the page nothing until they are asked for. In a browser they are
-- fetched from beside the page; on the desktop engine (run and the smoke run, which start
-- in playground/) read from that folder on the disk.
--
-- A LEVEL is a picture of one byte a texel (8-bit grey, its value a colour number) and is
-- made into a texture of one byte a texel (graphics.TEXTURE_FORMAT_LUMINANCE): a 2048 level
-- holds 4 MB, where as colours it would hold 16. Its palette is a picture 256 across, made
-- into an RGBA texture. render/world.fp reads both a texel at a time (texelFetch), so how
-- the texture is filtered does not matter. How long a picture took to decode and to become
-- a texture is printed, and kept (M.timed; M.fresh until play/perf.lua's next report has
-- them, main/main.script), for the freeze it makes as it arrives. world/world.lua decides
-- what is fetched and when, and makes at most one level a frame.
local M = {}

M.DIR = "world/places/"

-- every picture made into a texture and not yet released: its path, by name
local made = {}
M.timed, M.fresh = {}, {}

-- (in a browser, the page's own clock: socket.gettime there is to the millisecond only)
local function now()
	if html5 then
		return (tonumber(html5.run("performance.now()")) or 0) / 1000
	end
	return socket and socket.gettime and socket.gettime() or os.clock()
end

M.now = now

-- (said in the log: in a browser on its console, as a release build leaves print out)
local function say(text)
	if html5 then
		html5.run("console.log(" .. json.encode(text) .. ")")
	else
		print(text)
	end
end
M.say = say

-- how many are being fetched (window.playground_world_wait in a browser: tools/shot.mjs
-- waits for the levels before it takes a picture)
local waiting = 0
local function wait(by)
	waiting = waiting + by
	if html5 then
		html5.run("window.playground_world_wait = " .. waiting)
	end
end

--- Fetch a place's file (as "_test/L1.png"): done(bytes) or done(nil, why), later in a
-- browser, at once on the desktop
function M.fetch(file, done)
	local path = M.DIR .. file
	if not html5 then
		local f, why = io.open(path, "rb")
		if not f then
			done(nil, why)
			return
		end
		local bytes = f:read("*a")
		f:close()
		done(bytes)
		return
	end
	wait(1)
	local began = now()
	-- (a relative address is taken from the page's own: the files are beside it)
	http.request(path, "GET", function(_, _, r)
		wait(-1)
		if r.status == 200 and r.response then
			say(("WORLD fetched %s: %d bytes in %.0f ms"):format(file, #r.response, (now() - began) * 1000))
			done(r.response)
		else
			done(nil, ("status %s %s"):format(tostring(r.status), tostring(r.error or "")))
		end
	end)
end

--- A picture's bytes made into a texture, as name (unique: "_test/L1"): its resource path
-- (a hash, for go.set's textureN), or nil and why. mono: a level, one byte a texel
function M.texture(name, bytes, mono)
	local format = mono and graphics.TEXTURE_FORMAT_LUMINANCE or graphics.TEXTURE_FORMAT_RGBA
	if not format then
		return nil, "this device has no such texture format"
	end
	local began = now()
	local img = image.load_buffer(bytes)
	local decoded = now()
	if not img then
		return nil, "not a picture"
	end
	local want = mono and image.TYPE_LUMINANCE or image.TYPE_RGBA
	if img.type ~= want then
		return nil, ("a picture of type %s, not %s"):format(tostring(img.type), tostring(want))
	end
	local path = "/world/" .. name .. ".texturec"
	if made[name] then
		M.release(name)
	end
	local ok, tex = pcall(resource.create_texture, path, { type = graphics.TEXTURE_TYPE_2D, width = img.width, height = img.height, format = format }, img.buffer)
	local created = now()
	if not ok then
		return nil, tostring(tex)
	end
	made[name] = tex
	local t = { name = name, w = img.width, h = img.height, bytes = #bytes, decode_ms = (decoded - began) * 1000, texture_ms = (created - decoded) * 1000 }
	M.timed[#M.timed + 1] = t
	M.fresh[#M.fresh + 1] = t
	say(("WORLD %s: %dx%d, %d bytes, decoded in %.1f ms, made a texture in %.1f ms"):format(name, t.w, t.h, t.bytes, t.decode_ms, t.texture_ms))
	return tex
end

--- A texture given back (its memory freed once nothing holds it)
function M.release(name)
	local tex = made[name]
	if tex then
		resource.release(tex)
		made[name] = nil
	end
end

--- Every texture given back
function M.release_all()
	for name in pairs(made) do
		M.release(name)
	end
end

return M
