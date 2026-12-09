-- test/support/session.lua
-- A long scripted session played through match/api.lua by a seeded bot, for
-- determinism checks (test/determinism_spec.lua, tools/check_determinism.sh).
-- The bot's stick and buttons depend only on its own seeded dice and on the
-- match state it reads, so a session is a pure function of (seed, ticks,
-- overrides): it must give the same hashes every time, in the interpreter and
-- under the JIT, on every platform.
--
--   local Session = require("test.support.session")
--   local s = Session.run({ seed = 5, ticks = 6000 })
--   s.final          hash after the last tick
--   s.hashes         { { tick, hash }, ... } every opts.every ticks (default 500)
--   s.counts         events seen by type, e.g. s.counts.kick, s.counts.save
--   s.result         api result table at the end
--
-- opts.on_tick(m, tick) runs after every step (snapshot tests hook in here);
-- opts.match is an existing match to continue instead of creating one, with
-- opts.bot the bot state returned by an earlier run (s.bot).

local api = require("match.api")
local rng = require("match.sim.rng")
local trig = require("match.sim.trig")
local util = require("match.sim.util")

local Session = {}

--- Fresh bot state (plain data: it can be deep-copied alongside a snapshot).
function Session.new_bot(seed)
	return {
		dice = rng.new(seed * 7919 + 13),
		mode = "dribble", -- dribble | press | swing | aftertouch
		ticks = 0, -- ticks left in the current mode
		dir = 1, -- stick direction
		turn_wait = 0, -- ticks until he may turn again while dribbling
		with_ball = 0, -- ticks he has had the ball at his feet
		range = 20, -- m from the goal line at which this run ends in a shot
		lane = 0, -- y of the point on the goal line he is heading for
		hold = 0, -- ticks left of holding the kick button
		noise = 0, -- ticks left of wandering
		reset = 0, -- ticks left of holding the debug reset
		chasing = 0, -- ticks spent chasing the ball without getting to it
	}
end

-- One input frame from the bot for the match as it stands.
function Session.frame(bot, m)
	local st = m:state()
	local dice = bot.dice
	local p, b, geom = st.players[1], st.ball, st.geom
	local kick, through = false, false
	local dir
	local has_ball = false

	if bot.noise > 0 then
		bot.noise = bot.noise - 1
		dir = bot.dir
	elseif rng.chance(dice, 0.003) then
		bot.noise = rng.int(dice, 5, 30)
		bot.dir = rng.int(dice, 0, 8)
		dir = bot.dir
	elseif bot.mode == "dribble" then
		local dx, dy = b.x - p.x, b.y - p.y
		local ahead = dx * p.fx + dy * p.fy
		has_ball = b.held_by == 0 and b.in_goal == 0 and dx * dx + dy * dy < 4 and ahead > 0
		if not has_ball then
			-- run straight at the ball
			bot.dir = trig.snap8(dx, dy, 0)
			if bot.with_ball > 0 then
				bot.with_ball = 0
				bot.range = rng.range(dice, 6, 28)
				bot.lane = rng.range(dice, -9, 9)
			end
		else
			-- steer the dribble toward goal, one 45 degree turn at a time
			bot.with_ball = bot.with_ball + 1
			local want = trig.snap8(geom.half_length - p.x, bot.lane - p.y, 0)
			if bot.turn_wait > 0 then
				bot.turn_wait = bot.turn_wait - 1
			elseif want ~= 0 and want ~= bot.dir and dx * dx + dy * dy < 1.2 then
				local step = trig.turn_signed(bot.dir, want)
				bot.dir = trig.turn(bot.dir, (step > 0) and 1 or -1)
				bot.turn_wait = rng.int(dice, 6, 14)
			end
			local goalward = bot.dir == 1 or bot.dir == 2 or bot.dir == 8
			local left = geom.half_length - p.x -- m to the goal line
			if (goalward and left < bot.range) or left < 4 or bot.with_ball > 150 then
				-- one of the two kicks: a tap of any length short of hold_ticks
				-- (a pass), or a hold that reaches it (the power kick),
				-- sometimes kept down well after the kick has gone
				bot.mode = "press"
				local hold_ticks = st.cfg.kick.hold_ticks
				if rng.chance(dice, 0.35) then
					bot.hold = rng.int(dice, 1, hold_ticks - 1)
				else
					bot.hold = hold_ticks + (rng.chance(dice, 0.3) and rng.int(dice, 1, 12) or 0)
				end
			end
		end
		dir = bot.dir
	elseif bot.mode == "press" then
		dir = bot.dir
		kick = true
		bot.hold = bot.hold - 1
		if bot.hold <= 0 then
			bot.mode = "swing"
			bot.ticks = 3
		end
	elseif bot.mode == "swing" then
		dir = bot.dir -- keep running while the foot swings
		bot.ticks = bot.ticks - 1
		if bot.ticks <= 0 then
			bot.mode = "aftertouch"
			bot.ticks = rng.int(dice, 6, 26)
			bot.dir = rng.int(dice, 0, 8)
		end
	else -- aftertouch
		dir = bot.dir
		bot.ticks = bot.ticks - 1
		if bot.ticks <= 0 then
			bot.mode = "dribble"
			bot.with_ball = 0
		end
	end

	if rng.chance(dice, 0.03) then
		through = true
	end
	-- the debug reset: now and then, and to fetch a ball that is taking too long
	if bot.mode == "dribble" and not has_ball then
		bot.chasing = bot.chasing + 1
	else
		bot.chasing = 0
	end
	if bot.reset > 0 then
		bot.reset = bot.reset - 1
	elseif rng.chance(dice, 0.0006) or bot.chasing > 200 then
		bot.reset = 2
		bot.chasing = 0
	end

	-- an analogue stick: anywhere in the sector, any length beyond the deadzone
	local mx, my = trig.dir_vec(dir or 0)
	local len = rng.range(dice, 0.4, 1)
	return { { mx = mx * len, my = my * len, kick = kick, through = through, reset = bot.reset > 0 } }
end

-- Live tuning at fixed ticks, as a debug overlay would do it.
local TUNING = {
	{ tick = 300, path = "sandbox.ball_spawn_mode", value = 1 }, -- respawn at his feet: more shots
	{ tick = 700, path = "ball.bounce_restitution", value = 0.7 },
	{ tick = 1500, path = "keeper.leap_speed_1", value = 5.5 }, -- (was keeper.dive_speed 6.0 before plan 64)
	{ tick = 2300, path = "player.top_speed", value = 15.335 }, -- 5% quicker (the config's is a 10's: 14.605)
	{ tick = 3100, path = "aftertouch.curl_max", value = 80 },
	{ tick = 3500, path = "kick.shot_top", value = 2.5 }, -- the shot's flight plan (plan 21); stick lift is gone (plan 19)
	{ tick = 3900, path = "ball.bounce_restitution", value = 0.6 },
	{ tick = 4700, path = "sandbox.ball_spawn_mode", value = 0 },
}

--- Play a session. See the header for opts and the result.
function Session.run(opts)
	opts = opts or {}
	local seed = opts.seed or 1
	local m = opts.match or api.new(opts.overrides, { seed = seed })
	local bot = opts.bot or Session.new_bot(seed)
	local every = opts.every or 500
	local out = { hashes = {}, counts = {}, match = m, bot = bot }
	local first = m:state().tick + 1
	for tick = first, first + (opts.ticks or 6000) - 1 do
		if opts.tuning ~= false then
			for _, t in ipairs(TUNING) do
				if t.tick == tick then
					assert(m:set_tuning(t.path, t.value))
				end
			end
		end
		m:step(Session.frame(bot, m))
		for _, e in ipairs(m:events()) do
			out.counts[e.type] = (out.counts[e.type] or 0) + 1
		end
		if tick % every == 0 then
			out.hashes[#out.hashes + 1] = { tick = tick, hash = m:hash() }
		end
		if opts.on_tick then
			opts.on_tick(m, tick, bot)
		end
	end
	out.final = m:hash()
	out.result = m:result()
	return out
end

--- Copy of a bot state (pairs with m:snapshot()).
function Session.copy_bot(bot)
	return util.deep_copy(bot)
end

return Session
