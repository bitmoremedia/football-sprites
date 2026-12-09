-- Aftertouch: for a short window after a kick the kicker's stick bends the
-- ball, read against the direction of the kick. Any sideways part (square
-- and all four diagonals) adds CURL to that side. Straight forward and
-- straight back do nothing: there is no dip and, since plan 19, no lift (how
-- high a kick goes is decided by where he stands: kick_spec, shot_spec).
-- Curl builds while a side is held, up to a limit per kick; nothing fades.
-- It builds at one steady rate (the fast start of plan 09 went in plan 31)
-- and also turns the ball's line directly (curl_turn), so the ball answers at
-- once.
local T = require("test.harness")
local S = require("test.support")
local Scenario = require("test.support.scenario")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local world = require("match.sim.world")
local kick = require("match.sim.kick")
local player = require("match.sim.player")

-- No random kick error and no keeper, so two runs differ only by the stick.
-- SHIPPED keeps the shipped aftertouch. TRUE also switches off the direct
-- turn of the ball's line (curl_turn), so most of this file can test the
-- build, one steady rate over the window, in exact numbers, with the spin
-- alone (ball.curl_strength) doing the bending; the last sections test the
-- turn on top of it.
local SHIPPED = { kick = { error_base = 0, error_control = 0 }, keeper = { active = 0 } }
local TRUE = {
	kick = { error_base = 0, error_control = 0 },
	keeper = { active = 0 },
	aftertouch = { curl_turn = 0 },
}

local AT = S.config().aftertouch
local WINDOW = AT.window_ticks
local CURL = AT.curl_max
-- whole numbers of ticks: half and a quarter of the window
local HALF_W = math.floor(WINDOW / 2)
local QUARTER_W = math.max(1, math.floor(WINDOW / 4))

-- The curl limit of a kick struck along `dir`: one along a diagonal has only
-- aftertouch.diagonal_kick_curl of it (28 Nov 2026), whatever kick it is.
local function limit(dir)
	return (dir % 2 == 0) and CURL * AT.diagonal_kick_curl or CURL
end

-- Kick from a standstill along `dir` (a power kick, a pass with
-- opts.kind = "pass", or close to goal the finish with "finish"), then drive the stick for opts.ticks ticks. From the
-- default spot (x = -30, 75 m from the goal team 1 attacks, in his own
-- half) the power kick is a punt (kick.style): in the air and well
-- clear of both goals for the whole of the measuring.
--   opts.stick, opts.from, opts.to   hold that direction from tick `from` to
--                                    tick `to` after contact (inclusive;
--                                    default: the whole flight)
--   opts.plan                        or: function(i) -> stick direction on
--                                    tick i after contact
--   opts.on_tick(sc, i, out)         runs before tick i is stepped
-- Returns measurements of the flight. out.rows[i] is the ball after tick i.
local function flight(opts)
	opts = opts or {}
	local dir = opts.dir or 1
	local fx, fy = trig.DIR_X[dir], trig.DIR_Y[dir]
	local x, y = opts.x or -30, opts.y or 0
	local sc = Scenario.new({
		overrides = util.deep_merge(opts.base or TRUE, opts.overrides),
		player = { x = x, y = y, dir = dir },
		ball = { x = x + 0.6 * fx, y = y + 0.6 * fy },
	})
	if opts.kind == "pass" then
		sc:pass()
	elseif opts.kind == "finish" then
		sc:finish()
	else
		sc:power()
	end
	local k = sc:find("kick")
	local out = { sc = sc, kick = k, apex = 0, rows = {} }
	local from, to = opts.from or 1, opts.to or 100000
	local window = sc.state.cfg.aftertouch.window_ticks
	for i = 1, opts.ticks or 150 do
		if opts.on_tick then
			opts.on_tick(sc, i, out)
		end
		local stick = 0
		if opts.plan then
			stick = opts.plan(i) or 0
		elseif opts.stick and i >= from and i <= to then
			stick = opts.stick
		end
		sc:stick(stick)
		sc:wait(1)
		local b = sc.ball
		local row = { z = b.z, vz = b.vz, spin = b.spin, at_curl = b.at_curl, at_ticks = b.at_ticks }
		out.rows[i] = row
		out.apex = math.max(out.apex, b.z)
		local ahead = (b.x - k.x) * fx + (b.y - k.y) * fy
		local left = (b.y - k.y) * fx - (b.x - k.x) * fy
		row.left = left -- m off the line of the kick, + = left
		-- the ball's heading against the line of the kick: sideways speed per
		-- unit of forward speed, + = left
		row.veer = (b.vy * fx - b.vx * fy) / (b.vx * fx + b.vy * fy)
		if not out.left15 and ahead >= 15 then
			out.left15 = left
		end
		if not out.left20 and ahead >= 20 then
			out.left20 = left -- sideways displacement 20 m downrange, + = left
		end
		if not out.left30 and ahead >= 30 then
			out.left30 = left
			out.veer30 = row.veer
		end
		if i == window + 1 then
			out.spin = b.spin -- just after the window has closed
		end
	end
	out.at_curl = sc.ball.at_curl
	-- where the ball is at the end, m off the line of the kick (+ = left), and
	-- whether it has come to rest there (a rolled pass, given enough ticks)
	out.end_left = (sc.ball.y - k.y) * fx - (sc.ball.x - k.x) * fy
	out.at_rest = sc.ball.vx == 0 and sc.ball.vy == 0 and sc.ball.z == 0
	return out
end

-- The share of the curl rate a stick `turn` 45 degree steps to the left of
-- the kick builds, + = left. Straight forward (0) and straight back (4) have
-- none; a diagonal, forward or back, has `diag`.
local function expected(turn, diag)
	if turn == 2 then
		return 1 -- square left
	elseif turn == -2 then
		return -1 -- square right
	elseif turn == 1 or turn == 3 then
		return diag -- forward left, back left
	elseif turn == -1 or turn == -3 then
		return -diag -- forward right, back right
	end
	return 0
end

-- The spin on a ball in the air after tick n, from what the stick added on
-- each tick (adds[i], rad/s, + = left): the stick adds before the ball moves
-- and the air then keeps 1 - ball.spin_decay * dt of it (match/sim/ball.lua).
local function spun(adds, n)
	local cfg = S.config()
	local keep = 1 - cfg.ball.spin_decay / cfg.sim.hz
	local s = 0
	for i = 1, n do
		s = (s + (adds[i] or 0)) * keep
	end
	return s
end

----------------------------------------------------------------------------
-- The directions
----------------------------------------------------------------------------

T.test("any sideways part curls the ball to that side, square or diagonal", function()
	local straight = flight()
	T.near(straight.left30, 0, 1e-9, "no stick, no swerve")
	T.eq(straight.spin, 0)
	T.eq(straight.at_curl, 0)
	-- kick along +x: +y (directions 2, 3, 4) is to the left
	for _, stick in ipairs({ 2, 3, 4 }) do
		local left = flight({ stick = stick })
		local right = flight({ stick = trig.turn(1, -trig.turn_signed(1, stick)) })
		T.gt(left.spin, 0, "positive spin = left, stick " .. stick)
		T.lt(right.spin, 0)
		T.near(left.at_curl, CURL, 1e-9, "a whole window is the whole limit, stick " .. stick)
		T.near(right.at_curl, -CURL, 1e-9)
		T.gt(left.left30, 4, "stick " .. stick .. " bends it left by metres at 30 m: " .. left.left30)
		T.near(right.left30, -left.left30, 1e-9, "mirror image to the right")
		-- (the spin's pull is sideways, so it leaves the height alone but for
		-- a hair: the air's drag goes by the whole speed)
		T.near(left.apex, straight.apex, 0.005, "pure curl leaves the height alone, stick " .. stick)
	end
	local left = flight({ stick = 3 })
	T.lt(left.veer30, 1, "a curl, not a boomerang: 30 m out it still heads more forward than sideways: " .. left.veer30)
end)

T.test("straight forward and straight back do nothing: no dip and no lift", function()
	for _, kind in ipairs({ "power", "pass" }) do
		-- (60 ticks: running on with the stick forward he must not catch his own pass up)
		local plain = flight({ kind = kind, ticks = 60 })
		for _, stick in ipairs({ 1, 5 }) do
			local f = flight({ kind = kind, stick = stick, ticks = 60 })
			local label = kind .. ", stick " .. stick
			T.eq(util.hash(f.sc.ball), util.hash(plain.sc.ball), label .. ": the same ball to the last bit")
			T.eq(f.apex, plain.apex)
			T.eq(f.at_curl, 0)
			for i = 1, WINDOW do
				T.eq(f.rows[i].vz, plain.rows[i].vz, label .. ": never pushed down or up, tick " .. i)
			end
		end
	end
	T.eq(AT.dip, nil, "no dip in the config")
	T.eq(AT.lift_max, nil, "no lift either (plan 19)")
	T.eq(AT.shot_aim, nil, "nor the aimed lift")
	T.eq(AT.lift, nil, "the old rate keys are gone")
	T.eq(AT.curl, nil)
	local b = S.world().ball
	T.eq(b.at_lift, nil, "the ball keeps no count of lift")
	T.eq(b.at_share, nil)
end)

T.test("every stick direction against every kick direction", function()
	local diag = AT.diagonal_factor
	T.eq(diag, 1, "diagonals count in full by default")
	for dir = 1, 8 do
		local plain = flight({ dir = dir, x = 0, y = 0, ticks = 60 })
		for turn = -3, 4 do
			local stick = trig.turn(dir, turn)
			local f = flight({ dir = dir, x = 0, y = 0, stick = stick, ticks = 60 })
			local side = expected(turn, diag)
			local label = "kick " .. dir .. ", stick " .. stick
			T.near(f.at_curl, side * limit(dir), 1e-9, label .. ": curl")
			T.near(f.apex, plain.apex, 0.005, label .. ": same height")
			if side > 0 then
				T.gt(f.left20, 1, label .. ": bends left")
			elseif side < 0 then
				T.lt(f.left20, -1, label .. ": bends right")
			else
				T.near(f.left20, 0, 1e-6, label .. ": straight")
				T.eq(util.hash(f.sc.ball), util.hash(plain.sc.ball), label .. ": untouched")
			end
		end
	end
end)

----------------------------------------------------------------------------
-- How much: a steady build, up to a limit
----------------------------------------------------------------------------

T.test("curl builds at a steady rate while a side is held", function()
	local curl = flight({ stick = 3, ticks = WINDOW + 5 })
	local adds = {}
	for i = 1, WINDOW do
		T.near(curl.rows[i].at_curl, i * CURL / WINDOW, 1e-9, "curl after " .. i .. " ticks")
		adds[i] = CURL / WINDOW
	end
	-- nothing fades: the same hold late in the window adds exactly as much as early
	local n = HALF_W
	local early = flight({ stick = 3, from = 1, to = n, ticks = WINDOW + 5 })
	local late = flight({ stick = 3, from = WINDOW - n + 1, to = WINDOW, ticks = WINDOW + 5 })
	T.near(early.at_curl, n * CURL / WINDOW, 1e-9)
	T.near(late.at_curl, early.at_curl, 1e-9, "no fade over the window")
	-- the ball itself carries it: the spin on the ball is the curl it was
	-- given, less what the air has taken since
	T.near(curl.rows[WINDOW].spin, spun(adds, WINDOW), 1e-9)
	T.le(curl.rows[WINDOW].spin, CURL)
end)

T.test("it stops building when the stick leaves the direction", function()
	local f = flight({ stick = 4, to = HALF_W, ticks = WINDOW + 5 }) -- back-left for half the window, then let go
	for i = HALF_W + 1, WINDOW + 5 do
		T.eq(f.rows[i].at_curl, f.rows[HALF_W].at_curl, "curl stays where it was, tick " .. i)
	end
	T.near(f.at_curl, HALF_W * CURL / WINDOW, 1e-9)
end)

T.test("a short hold adds a little, a long hold a lot", function()
	local function held(stick, share, kind)
		return flight({ stick = stick, to = math.floor(WINDOW * share + 0.5), kind = kind, ticks = 240 })
	end
	local c25, c50, c100 = held(3, 0.25), held(3, 0.5), held(3, 1)
	T.gt(c25.left30, 1, "a quarter of the window already shows: " .. c25.left30)
	T.gt(c50.left30, c25.left30 + 1)
	T.gt(c100.left30, c50.left30 + 1)
	T.gt(c100.left30, 4, "a whole window is metres at 30 m: " .. c100.left30)
	-- a pass shows it too. With plan 05's grass a pass stops about 20 m on,
	-- so the bend is read where it comes to rest.
	local pass = flight({ kind = "pass", ticks = 400 })
	local p50, p100 = held(3, 0.5, "pass"), held(3, 1, "pass")
	for _, p in ipairs({ pass, p50, p100 }) do
		T.ok(p.at_rest, "the pass has stopped")
	end
	T.near(pass.end_left, 0, 1e-9)
	T.gt(p50.end_left, 1, "half-curled pass where it stops: " .. p50.end_left)
	T.gt(p100.end_left, p50.end_left + 1, "fully curled pass where it stops: " .. p100.end_left)
end)

T.test("the limit holds however the stick is waggled", function()
	-- a fixed scramble of all nine stick positions, relative to a kick along +x
	local seq = { 3, 4, 5, 7, 6, 0, 2, 8, 1, 5, 5, 4, 3, 3, 7, 6, 6, 5, 2, 2, 3, 4, 5, 6, 7, 8, 1, 0, 3, 3 }
	for _, kind in ipairs({ "power", "pass" }) do
		for shift = 0, 8 do
			local curl_ticks = 0
			local f = flight({
				kind = kind,
				ticks = WINDOW + 4,
				plan = function(i)
					local d = seq[(i + shift * 3 - 1) % #seq + 1]
					if i <= WINDOW and d ~= 0 then
						curl_ticks = curl_ticks + expected(trig.turn_signed(1, d), 1)
					end
					return d
				end,
			})
			local curl_max = kick.aftertouch_limits(f.sc.state.cfg, kind)
			for i = 1, WINDOW + 4 do
				T.le(math.abs(f.rows[i].at_curl), curl_max, "curl within its limit, tick " .. i)
			end
			T.near(f.at_curl, curl_ticks * curl_max / WINDOW, 1e-9, "curl = ticks left minus ticks right")
		end
	end
end)

T.test("the limit is hard: more hold than the limit allows adds nothing", function()
	-- Tuning the limit down in the middle of the window is the one way a kick
	-- can ask for more than its limit: half the window at the old rate, then
	-- the other half toward a limit that is already nearly used up.
	local function tuned(stick, value)
		return flight({
			stick = stick,
			ticks = WINDOW + 5,
			on_tick = function(sc, i)
				if i == HALF_W + 1 then
					T.ok(world.tune(sc.state, "aftertouch", "curl_max", value))
				end
			end,
		})
	end
	local half = HALF_W * CURL / WINDOW
	-- half the old limit is in the ball; the new limit is just above it, to either side
	local f = tuned(3, half + 4)
	T.near(f.rows[HALF_W].at_curl, half, 1e-9)
	T.near(f.at_curl, half + 4, 1e-12, "stopped exactly on the new limit")
	f = tuned(7, half + 4)
	T.near(f.at_curl, -(half + 4), 1e-12)
	-- a limit tuned below what the kick already has takes nothing back
	f = tuned(3, 10)
	T.near(f.at_curl, half, 1e-9, "kept what it had")
	T.le(f.rows[WINDOW].spin, f.rows[HALF_W].spin, "no more spin either")
end)

----------------------------------------------------------------------------
-- Diagonals and switching
----------------------------------------------------------------------------

T.test("a diagonal curls as a square push does, and a back diagonal lifts nothing", function()
	-- with diagonals in full, square, forward diagonal and back diagonal are
	-- the same kick to the last bit
	local full = { aftertouch = { diagonal_factor = 1 } }
	local square = flight({ stick = 3, overrides = full })
	for _, stick in ipairs({ 2, 4 }) do
		T.eq(util.hash(flight({ stick = stick, overrides = full }).sc.ball), util.hash(square.sc.ball), "stick " .. stick)
	end
	-- and on the shipped value: the curl, at the same height as no stick at all
	local plain = flight()
	local back = flight({ stick = 4 })
	T.near(back.at_curl, AT.diagonal_factor * CURL, 1e-9)
	T.near(back.apex, plain.apex, 0.005, "as high as no stick at all")
	-- part of the window on the back diagonal: that part of the curl
	local some = flight({ stick = 6, to = QUARTER_W })
	T.near(some.at_curl, -QUARTER_W * AT.diagonal_factor * CURL / WINDOW, 1e-9)
	T.near(some.apex, plain.apex, 0.005)
	T.lt(some.left30, -1)
end)

T.test("moving the stick mid-window: curl only builds while a side is held", function()
	local half = HALF_W
	-- back-left diagonal, then straight back: the curl stops
	local f = flight({ plan = function(i)
		return (i <= half) and 4 or 5
	end })
	T.near(f.at_curl, half * CURL / WINDOW, 1e-9, "curl only for the diagonal half")
	-- square left, then back-left: the curl goes on
	f = flight({ plan = function(i)
		return (i <= half) and 3 or 4
	end })
	T.near(f.at_curl, CURL, 1e-9)
	-- left, then right: the curl comes back off
	local adds = {}
	f = flight({ ticks = WINDOW + 5, plan = function(i)
		adds[i] = (i <= half) and CURL / WINDOW or -CURL / WINDOW
		return (i <= half) and 3 or 7
	end })
	T.near(f.rows[half].at_curl, half * CURL / WINDOW, 1e-9)
	T.near(f.at_curl, (2 * half - WINDOW) * CURL / WINDOW, 1e-9, "as long right as left: none left")
	-- the spin on the ball is what was put on, less what the air has taken
	-- since: what is left is the later push, to the right
	T.near(f.rows[WINDOW].spin, spun(adds, WINDOW), 1e-9)
	-- three quarters left, one quarter right: half of it left over
	local most = WINDOW - QUARTER_W
	f = flight({ plan = function(i)
		return (i <= most) and 3 or 7
	end })
	T.near(f.at_curl, (2 * most - WINDOW) * CURL / WINDOW, 1e-9)
	T.gt(f.left30, 0.5, "still bends left")
	-- through forward and neutral nothing changes, and straight back adds nothing
	local q = QUARTER_W
	f = flight({ plan = function(i)
		if i <= q then
			return 3
		elseif i <= 2 * q then
			return 1
		elseif i <= 3 * q then
			return 0
		end
		return 5
	end })
	T.near(f.at_curl, q * CURL / WINDOW, 1e-9)
end)

T.test("diagonal_factor is the share of the curl a diagonal gives", function()
	local half = { aftertouch = { diagonal_factor = 0.5 } }
	T.near(flight({ stick = 4, overrides = half }).at_curl, 0.5 * CURL, 1e-9, "back left")
	T.near(flight({ stick = 8, overrides = half }).at_curl, -0.5 * CURL, 1e-9, "forward right")
	-- square is not a diagonal
	T.near(flight({ stick = 3, overrides = half }).at_curl, CURL, 1e-9)
	-- 0: only square left and right do anything
	local none = { aftertouch = { diagonal_factor = 0 } }
	local plain = flight({ overrides = none })
	for _, stick in ipairs({ 2, 4, 5, 6, 8 }) do
		T.eq(util.hash(flight({ stick = stick, overrides = none }).sc.ball), util.hash(plain.sc.ball), "stick " .. stick)
	end
	T.near(flight({ stick = 7, overrides = none }).at_curl, -CURL, 1e-9)
end)

----------------------------------------------------------------------------
-- Power kick and tap
----------------------------------------------------------------------------

T.test("a power kick has the whole curl limit, a tap (pass or finish) tap_scale of it", function()
	local half = { aftertouch = { tap_scale = 0.5 } }
	local full_curl = flight({ stick = 3, overrides = half })
	local tap_curl = flight({ stick = 3, kind = "pass", overrides = half })
	T.eq(full_curl.kick.kind, "power")
	T.eq(tap_curl.kick.kind, "pass")
	T.near(full_curl.at_curl, CURL, 1e-9)
	T.near(tap_curl.at_curl, 0.5 * CURL, 1e-9, "half the limit")
	T.near(tap_curl.rows[HALF_W].at_curl, 0.5 * HALF_W * CURL / WINDOW, 1e-9, "and so half the rate")
	-- a finish is a tap too: struck inside kick.finish_range, facing the goal
	local cfg = S.config()
	local gx = cfg.pitch.length / 2 - (cfg.kick.finish_range - 1)
	local finish = flight({ stick = 3, kind = "finish", overrides = half, x = gx - 0.6, ticks = WINDOW })
	T.eq(finish.kick.style, "finish")
	T.eq(finish.kick.kind, "pass")
	T.near(finish.at_curl, 0.5 * CURL, 1e-9)
	-- the shipped share
	local scale = AT.tap_scale
	T.near(flight({ stick = 4, kind = "pass" }).at_curl, scale * CURL, 1e-9)
	T.near(kick.aftertouch_limits(S.config(), "pass"), scale * CURL, 1e-12)
	T.eq(kick.aftertouch_limits(S.config(half), "power"), CURL)
	-- 0: a tap cannot be bent at all; the power kick never reads the knob
	local zero = { aftertouch = { tap_scale = 0 } }
	local plain = flight({ kind = "pass", overrides = zero })
	for _, stick in ipairs({ 3, 5, 4, 7 }) do
		T.eq(util.hash(flight({ stick = stick, kind = "pass", overrides = zero }).sc.ball), util.hash(plain.sc.ball), "stick " .. stick)
	end
	T.eq(util.hash(flight({ stick = 4, overrides = zero }).sc.ball), util.hash(flight({ stick = 4 }).sc.ball), "the power kick does not depend on tap_scale")
end)

T.test("a kick struck along a diagonal has diagonal_kick_curl of the limit, whichever kick it is", function()
	-- (the owner, 28 Nov 2026: "diagonal passes, shots and punts ... 30% less
	-- curl", and the finish; no player is different: curl is not a rating)
	local share = AT.diagonal_kick_curl
	T.ok(share > 0 and share < 1, "set-up: " .. share)
	local half = S.config().pitch.length / 2
	local cases = {
		{ kind = "power", style = "punt", x = -20 },
		{ kind = "power", style = "shot", x = half - 20 },
		{ kind = "pass", style = "pass", x = 0 },
		{ kind = "finish", style = "finish", x = half - 6 },
	}
	for _, c in ipairs(cases) do
		for dir = 1, 8 do
			if c.kind ~= "finish" or dir == 1 or dir == 2 or dir == 8 then -- (a finish faces the goal line)
				local label = c.style .. " along " .. dir
				local left = flight({ kind = c.kind, dir = dir, x = c.x, y = 0, stick = trig.turn(dir, 2), ticks = WINDOW })
				T.eq(left.kick.style, c.style, label)
				T.eq(left.kick.dir, dir, label)
				T.near(left.at_curl, limit(dir), 1e-9, label .. ": a whole window of left")
				local right = flight({ kind = c.kind, dir = dir, x = c.x, y = 0, stick = trig.turn(dir, -2), ticks = WINDOW })
				T.near(right.at_curl, -limit(dir), 1e-9, label .. ": and of right")
			end
		end
	end
	local cfg = S.config()
	for dir = 1, 8 do
		T.near(kick.aftertouch_limits(cfg, "power", nil, dir), limit(dir), 1e-12)
		T.near(kick.aftertouch_limits(cfg, "pass", nil, dir), AT.tap_scale * limit(dir), 1e-12)
	end
	-- at 1 a diagonal kick is as any other; the same for every player
	local one = { aftertouch = { diagonal_kick_curl = 1 } }
	T.near(flight({ dir = 2, x = 0, stick = 4, overrides = one, ticks = WINDOW }).at_curl, CURL, 1e-9)
	for _, v in ipairs({ 0, 1 }) do
		local all = { attrs = { default = { pace = v, shooting = v, passing = v, dribbling = v } } }
		T.near(flight({ dir = 1, x = 0, stick = 3, overrides = all, ticks = WINDOW }).at_curl, CURL, 1e-9, "every rating " .. v)
	end
end)

----------------------------------------------------------------------------
-- The window
----------------------------------------------------------------------------

T.test("input after the window has no effect", function()
	local plain = flight()
	for _, stick in ipairs({ 3, 5, 1, 7, 4, 6 }) do
		local late = flight({ stick = stick, from = WINDOW + 1 })
		T.eq(util.hash(late.sc.ball), util.hash(plain.sc.ball), "stick " .. stick .. " after the window: identical ball")
		T.eq(late.apex, plain.apex)
		T.eq(late.left30, plain.left30)
	end
	-- the last tick of the window still counts, the one after does not
	local last = flight({ stick = 4, from = WINDOW, to = WINDOW })
	T.near(last.at_curl, CURL / WINDOW, 1e-9)
	T.eq(last.rows[WINDOW].at_ticks, 0)
	T.eq(last.rows[WINDOW - 1].at_ticks, 1)
	-- what the kick was given stays readable after the window, until the next kick
	T.eq(last.sc.ball.at_ticks, 0)
	T.near(last.sc.ball.at_curl, CURL / WINDOW, 1e-9)
end)

T.test("every kick starts from nothing", function()
	local sc = Scenario.new({ overrides = TRUE, player = { x = -30, y = 0, dir = 1 }, ball = { x = -29.4, y = 0 } })
	sc:power()
	sc:stick(4):wait(WINDOW)
	T.near(sc.ball.at_curl, CURL, 1e-9)
	-- the same ball, struck again
	sc:place_player(0, 0, 1)
	sc:place_ball(0.6, 0)
	sc:stick(0):pass()
	T.eq(sc.ball.at_ticks, WINDOW)
	T.eq(sc.ball.at_curl, 0)
end)

T.test("all values come from config", function()
	-- no limit, no bend
	local off = { aftertouch = { curl_max = 0 } }
	local plain = flight()
	for _, stick in ipairs({ 3, 5, 4, 6 }) do
		local f = flight({ overrides = off, stick = stick })
		T.eq(util.hash(f.sc.ball), util.hash(plain.sc.ball))
	end
	-- the limit
	local half = flight({ overrides = { aftertouch = { curl_max = CURL / 2 } }, stick = 3 })
	T.near(half.at_curl, CURL / 2, 1e-9)
	T.lt(half.left30, 0.7 * flight({ stick = 3 }).left30, "half the limit, clearly less swerve")
	-- the window: a whole window always gives the whole limit, so a shorter
	-- window builds faster and a longer one more slowly
	local short = flight({ overrides = { aftertouch = { window_ticks = 12 } }, stick = 4, ticks = 40 })
	T.near(short.rows[6].at_curl, CURL / 2, 1e-9)
	T.near(short.rows[12].at_curl, CURL, 1e-9)
	T.eq(short.rows[12].at_ticks, 0)
	local long = flight({ overrides = { aftertouch = { window_ticks = 48 } }, stick = 4, ticks = 60 })
	T.near(long.rows[24].at_curl, CURL / 2, 1e-9)
	T.near(long.rows[48].at_curl, CURL, 1e-9)
	-- no window, no aftertouch
	local none = flight({ overrides = { aftertouch = { window_ticks = 0 } }, stick = 4 })
	T.eq(util.hash(none.sc.ball), util.hash(flight({ overrides = { aftertouch = { window_ticks = 0 } } }).sc.ball))
	T.eq(none.at_curl, 0)
end)

T.test("hitting the woodwork ends the window", function()
	-- a power kick straight at the far post, from close enough that the
	-- ball is on it about half way through the window
	local cfg = S.config()
	local g = S.world().geom
	local gap = 0.5 * kick.launch_speed(cfg, { role = "outfield", attrs = {} }, "power", "shot") * WINDOW / cfg.sim.hz
	local bx = g.half_length - cfg.ball.radius - cfg.pitch.post_radius - gap
	local sc = Scenario.new({ overrides = TRUE, player = { x = bx - 0.6, y = g.post_y, dir = 1 }, ball = { x = bx, y = g.post_y } })
	sc:power()
	sc:stick(7) -- square right: curl
	local post = sc:wait_for("post", 40)
	T.ok(post, "hit the post")
	T.lt(post.tick - sc:find("kick").tick, WINDOW, "inside the window")
	T.eq(sc.ball.at_ticks, 0, "the window closed on impact")
	local spin, given = sc.ball.spin, sc.ball.at_curl
	T.lt(given, 0, "it had been curling")
	sc:wait(10)
	T.le(math.abs(sc.ball.spin), math.abs(spin), "no more spin is added after the post")
	T.eq(sc.ball.at_curl, given, "nor counted")
end)

T.test("a touch by another player ends the window", function()
	local function play(with_defender)
		local sc = Scenario.new({ overrides = TRUE, player = { x = -25, y = 0, dir = 1 }, ball = { x = -24.4, y = 0 } })
		local st = sc.state
		if with_defender then
			-- a second outfield player standing in the path of the pass
			local d = util.deep_copy(st.players[1])
			d.id, d.team, d.slot = 3, 2, 0
			d.x, d.y, d.dir, d.fx, d.fy = -21, 0, 5, -1, 0
			st.players[3] = d
		end
		sc:pass()
		sc:stick(3):wait(30)
		return sc
	end
	local blocked = play(true)
	local touch
	for _, e in ipairs(blocked:all("touch")) do
		if e.player == 3 then
			touch = e
			break
		end
	end
	T.ok(touch, "the defender got in the way")
	T.eq(touch.kind, "gather", "he took the pass")
	T.eq(blocked.ball.owner, 3)
	T.eq(blocked.ball.last_touch, 3)
	local ticks = touch.tick - blocked:find("kick").tick
	T.lt(ticks, blocked.state.cfg.aftertouch.window_ticks)
	T.eq(blocked.trace[touch.tick].spin, 0, "the touch took the spin off")
	T.eq(blocked.ball.at_ticks, 0)
	T.eq(blocked.ball.spin, 0, "and the kicker's stick no longer reaches the ball")
	T.lt(blocked.ball.at_curl, ticks * CURL / WINDOW + 1e-9, "nothing was added after the touch")
	local free = play(false)
	T.gt(free.ball.spin, 0, "without the defender the same stick does curl it")
	T.near(free.ball.at_curl, AT.tap_scale * CURL, 1e-9)
end)

T.test("only the kicker's stick bends the ball", function()
	local sc = Scenario.new({ overrides = TRUE, player = { x = -25, y = 0, dir = 1 }, ball = { x = -24.4, y = 0 } })
	-- a second human, on pad 2, well away from the ball
	local other = util.deep_copy(sc.state.players[1])
	other.id, other.team, other.slot = 3, 2, 2
	other.x, other.y = -25, 20
	sc.state.players[3] = other
	sc:power()
	for _ = 1, 30 do
		S.step(sc.state, 1, { {}, { mx = -1, my = 1 } }) -- pad 2 pulls back and left; pad 1 is neutral
	end
	T.eq(sc.ball.spin, 0)
	T.eq(sc.ball.y, 0)
	T.eq(sc.ball.at_curl, 0)
	T.gt(other.y, 22, "pad 2 did move its own player")
	T.lt(other.x, -27)
end)

----------------------------------------------------------------------------
-- Kicking in at once: the direct turn (shipped defaults)
----------------------------------------------------------------------------

local TURN = AT.curl_turn

T.test("curl_turn turns the ball's line directly, in step with the spin", function()
	-- with the spin's own pull switched off, only the direct turn moves it
	local no_pull = { ball = { curl_strength = 0 } }
	local plain = flight({ base = SHIPPED, overrides = no_pull, ticks = WINDOW + 5 })
	T.eq(plain.rows[WINDOW].veer, 0)
	-- Each tick adds k = curl_turn * (curl added) / curl_max of the ball's
	-- speed sideways, so the turns compound: (1, 0) times (1, k) per tick,
	-- whose heading is the veer. Each tick turns the line by atan(k), so the
	-- heading ANGLE is about the sum of the k, curl_turn (in radians); its
	-- tangent, the veer, is a little more (at plan 09's 0.48 about 0.52).
	local function turned(scale, ticks)
		local x, y = 1, 0
		for i = 1, ticks do
			local k = scale * TURN / WINDOW
			x, y = x - y * k, y + x * k
		end
		return y / x
	end
	local left = flight({ base = SHIPPED, overrides = no_pull, stick = 3, ticks = WINDOW + 5 })
	T.near(left.rows[1].veer, turned(1, 1), 1e-4, "the very first tick already turns it")
	T.near(left.rows[HALF_W].veer, turned(1, HALF_W), 1e-3, "half the window turns it by about half")
	T.near(left.rows[WINDOW].veer, turned(1, WINDOW), 2e-3, "the whole window turns it by curl_turn of its speed")
	T.near(math.atan(turned(1, WINDOW)), TURN, 0.01 * TURN, "which turns the line by about curl_turn radians")
	T.near(left.rows[WINDOW + 5].veer, left.rows[WINDOW].veer, 1e-12, "and nothing after the window")
	local right = flight({ base = SHIPPED, overrides = no_pull, stick = 7, ticks = WINDOW + 5 })
	T.near(right.rows[WINDOW].veer, -left.rows[WINDOW].veer, 1e-9, "mirrored to the right")
	-- taking the curl off again turns the line back
	local back = flight({ base = SHIPPED, overrides = no_pull, plan = function(i)
		if i <= HALF_W then
			return 3
		elseif i <= 2 * HALF_W then
			return 7
		end
		return 0
	end, ticks = WINDOW + 5 })
	T.near(back.at_curl, 0, 1e-9)
	T.near(back.rows[WINDOW].veer, 0, 1e-3)
	-- it does not change how fast the ball goes by more than a little, or
	-- lift: each tick lengthens the velocity by sqrt(1 + k * k), about 1.3%
	-- over the whole window at plan 10's curl_turn 0.63 (next to nothing at
	-- plan 12's 0.12)
	local sp = left.sc.ball
	local pp = plain.sc.ball
	local gain = 1
	for i = 1, WINDOW do
		local k = TURN / WINDOW
		gain = gain * math.sqrt(1 + k * k)
	end
	T.near(math.sqrt(sp.vx * sp.vx + sp.vy * sp.vy), math.sqrt(pp.vx * pp.vx + pp.vy * pp.vy) * gain, 0.003 * math.sqrt(pp.vx * pp.vx + pp.vy * pp.vy))
	-- (each tick's turn also lengthens the velocity by sqrt(1 + k * k), so the
	-- drag takes a hair more off the rise: about 0.1% of the apex at plan
	-- 10's curl_turn 0.63, less at plan 12's 0.12)
	T.near(left.apex, plain.apex, 0.002 * plain.apex)
	-- a pass has tap_scale of it
	local half = util.deep_merge(no_pull, { aftertouch = { tap_scale = 0.5 } })
	local pass = flight({ base = SHIPPED, kind = "pass", overrides = half, stick = 3, ticks = WINDOW + 5 })
	T.near(pass.rows[WINDOW].veer, turned(0.5, WINDOW), 2e-3)
	-- 0 = spin only
	local spin_only = flight({ base = SHIPPED, overrides = util.deep_merge(no_pull, { aftertouch = { curl_turn = 0 } }), stick = 3, ticks = WINDOW + 5 })
	T.eq(spin_only.rows[WINDOW].veer, 0)
	T.near(spin_only.at_curl, CURL, 1e-9)
end)

T.test("the shipped kick answers the stick at once", function()
	-- the owner's note: the effect must kick in sooner, with no felt delay.
	-- A shot from the middle of the shot zone, square left from the first
	-- tick, against an untouched one, on the shipped defaults:
	local cfg = S.config()
	local x = cfg.pitch.length / 4
	local curl = flight({ base = SHIPPED, x = x, stick = 3, ticks = 30 })
	T.eq(curl.kick.style, "shot")
	T.gt(curl.rows[1].left, 0, "the very first tick already moves it")
	T.gt(curl.rows[12].left, 0.3, "curl shows within 12 ticks: " .. curl.rows[12].left)
	T.gt(curl.rows[22].left, 1, "and is a metre off its line within 22")
	-- and sooner than the plain build (one steady rate, spin only) on the
	-- same kick: the direct turn (curl_turn) shows from the first tick
	local slow = flight({ x = x, stick = 3, ticks = 30 })
	for i = 1, WINDOW do
		T.gt(curl.rows[i].left, slow.rows[i].left, "ahead of the plain build, tick " .. i)
	end
	T.gt(curl.rows[WINDOW].left, 1.5 * slow.rows[WINDOW].left, "by half as much again when the window closes")
	-- a rolled pass bends visibly too (it stops about 20 m on, plan 05, so
	-- it is read at 15 m)
	local pass = flight({ base = SHIPPED, kind = "pass", stick = 3, ticks = 400 })
	T.gt(pass.left15, 1.5, "fully curled pass at 15 m: " .. pass.left15)
end)

----------------------------------------------------------------------------
-- The reference shot: the set-up of the owner's second reference clip (plan
-- 10: a power kick from 16.7 m out, 5.4 m to the kicker's right of the
-- goal's middle, struck straight up the pitch; the stick stays forward for
-- the first two ticks and then goes to the forward diagonal on the kicker's
-- left, curl only, and is held), measured against plan 21's four reference
-- shots, which today's ball was set from.
----------------------------------------------------------------------------

local HALF = S.config().pitch.length / 2

-- Returns the ball after every tick (rows[n]: n ticks after the kick tick,
-- so n / 60 s after contact) and when it crossed the goal line.
local function clip_shot()
	local kx, ky = HALF - 16.68, -5.43
	local sc = Scenario.new({ overrides = SHIPPED, player = { x = kx - 0.6, y = ky, dir = 1 }, ball = { x = kx, y = ky } })
	sc:power()
	local b = sc.ball
	local rows = { { x = b.x, y = b.y, z = b.z, vx = b.vx, vy = b.vy } }
	local out = { k = sc:find("kick"), rows = rows, goal = false, kicker = sc.player }
	for n = 2, 90 do
		sc:stick((n - 1) >= 3 and 2 or 1) -- forward, then forward-left from 0.05 s
		sc:wait(1)
		rows[n] = { x = b.x, y = b.y, z = b.z, vx = b.vx, vy = b.vy }
		local p = rows[n - 1]
		if out.cross_t == nil and p.x < HALF and b.x >= HALF then
			out.cross_t = (n - 1 + (HALF - p.x) / (b.x - p.x)) / 60
		end
		if S.count(sc.state.events, "goal") > 0 then
			out.goal = true
		end
	end
	function out.speed(t)
		local r = rows[math.floor(t * 60 + 0.5)]
		return math.sqrt(r.vx * r.vx + r.vy * r.vy)
	end
	return out
end

T.test("plan 21: the reference shot leaves at the power kick's pace and keeps most of it by 0.5 s", function()
	local cfg = S.config()
	local s = clip_shot()
	T.eq(s.k.style, "shot")
	-- a shot has all of its speed along the grass (its height is its flight
	-- plan): the power kick's speed (the player's a 5 for shooting, as
	-- shipped), less one tick of the air
	local v0 = s.speed(1 / 60)
	local power = kick.launch_speed(cfg, s.kicker, "power", "shot")
	T.near(v0, power, 0.01 * power, "launch speed along the ground: " .. v0)
	T.ok(v0 >= 31 and v0 <= 34, "plan 21's shots travel 31 to 34 m/s along the grass: " .. v0)
	-- the air takes a little: with quadratic drag 1 / (1 + air_drag * v0 * t)
	-- of it is left (the curl's direct turn gives back a hair)
	local v5 = s.speed(0.5)
	local want = 1 / (1 + cfg.ball.air_drag * v0 * (0.5 - 1 / 60))
	T.near(v5 / v0, want, 0.01, "kept by 0.5 s: " .. v5 / v0)
	T.gt(v5 / v0, 0.9, "it barely slows (plan 21: about 33 m/s to 31): " .. v5 / v0)
	-- kick to goal line at the reference shots' rate (19 m in 0.64 s and
	-- 20 m in 0.70 s), and in
	T.near(s.cross_t, 16.68 * (0.64 + 0.70) / (19 + 20), 0.04, "kick to goal line: " .. tostring(s.cross_t))
	T.ok(s.goal, "it goes in")
	-- it leaves at about 2.4 times the run of the player who struck it (plan
	-- 10's clip: 22 against 9.2 px a tick)
	local ratio = v0 / player.top_speed(cfg, s.kicker)
	T.ok(ratio > 2.2 and ratio < 2.7, "shot against run: " .. ratio)
end)
