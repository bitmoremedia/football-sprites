-- Determinism of whole sessions played through match/api.lua, keeper and
-- sandbox rules included: same seed and inputs, same hashes; rollback at any
-- moment (mid-dive, mid-hold, mid-countdown) replays exactly.
local T = require("test.harness")
local S = require("test.support")
local Session = require("test.support.session")
local api = require("match.api")
local ball = require("match.sim.ball")
local util = require("match.sim.util")

T.test("a scripted session twice: identical hashes all the way", function()
	-- (seed 1: a session with goals, saves, catches and many resets: 21 kicks, 42
	-- touches, 5 resets, 3 saves, 2 catches. Seed 2, used until the ball grew to
	-- 0.175 m in plan 18, then had only two resets; seed 8, until plan 99's roll
	-- for in off the bar gave its shots a draw of their own, then had exactly 20
	-- touches and no save; seed 9, until a person's man was run onto a loose ball
	-- (dribble.lua HE IS RUN ONTO IT, 11 Dec 2026), then had 19 touches.)
	local a = Session.run({ seed = 1, ticks = 3000, every = 50 })
	local b = Session.run({ seed = 1, ticks = 3000, every = 50 })
	T.eq(#a.hashes, 60)
	local distinct, seen = 0, {}
	for i, h in ipairs(a.hashes) do
		T.eq(b.hashes[i].tick, h.tick)
		T.eq(b.hashes[i].hash, h.hash, "tick " .. h.tick)
		if not seen[h.hash] then
			seen[h.hash] = true
			distinct = distinct + 1
		end
	end
	T.eq(distinct, 60, "and the game really moved on between them")
	T.eq(a.final, b.final)
	T.eq(util.hash(a.result), util.hash(b.result))
	-- the session played real football
	T.gt(a.counts.kick or 0, 5)
	T.gt(a.counts.touch or 0, 20)
	T.gt(a.counts.reset or 0, 2)
	T.gt((a.counts.save or 0) + (a.counts.catch or 0), 0)
	local ok, why = S.check_plain(a.match:state())
	T.ok(ok, why)
end)

T.test("another seed, another game", function()
	local a = Session.run({ seed = 2, ticks = 800 })
	local c = Session.run({ seed = 3, ticks = 800 })
	T.ne(a.final, c.final)
end)

T.test("live tuning is part of the replay: same writes at the same ticks, same hashes", function()
	local a = Session.run({ seed = 4, ticks = 2000 })
	local b = Session.run({ seed = 4, ticks = 2000 })
	local plain = Session.run({ seed = 4, ticks = 2000, tuning = false })
	T.eq(a.final, b.final)
	T.ne(a.final, plain.final, "and it does change the game")
	T.eq(a.match:config().keeper.leap_speed_1, 5.5)
	T.eq(plain.match:config().keeper.leap_speed_1, api.defaults().keeper.leap_speed_1)
end)

T.test("snapshot and restore anywhere in a session replays every hash", function()
	local ticks = 2400
	local snaps = {}
	local hashes = {}
	local full = Session.run({
		seed = 6,
		ticks = ticks,
		on_tick = function(m, tick, bot)
			hashes[tick] = m:hash()
			if tick % 300 == 0 then
				snaps[#snaps + 1] = { tick = tick, snap = m:snapshot(), bot = Session.copy_bot(bot) }
			end
		end,
	})
	T.eq(#snaps, 8)
	for _, s in ipairs(snaps) do
		if s.tick < ticks then
			local m = api.new(nil, { seed = 999 }) -- a different match entirely...
			T.ok(m:restore(s.snap)) -- ...taken over by the snapshot
			T.eq(m:hash(), hashes[s.tick])
			local n = math.min(400, ticks - s.tick)
			Session.run({
				match = m,
				bot = Session.copy_bot(s.bot),
				ticks = n,
				on_tick = function(mm, tick)
					T.eq(mm:hash(), hashes[tick], "from " .. s.tick .. " at " .. tick)
				end,
			})
		end
	end
	T.eq(full.final, hashes[ticks])
end)

T.test("snapshot in the middle of a dive, a hold and a goal countdown", function()
	-- drive the keeper through all his states with shots, snapshotting in each
	local m = api.new(nil, { seed = 21 })
	local st = m:state()
	st.players[1].x, st.players[1].y = -40, 30
	local shots = {
		{ 18, 0, 28, 5.0, 2 }, -- a diving parry (18 m out)
		{ 18, 0, 14, 0, 0 }, -- caught and held
		{ 10, 0, 29, 9.2, 1 }, -- a goal in the corner
	}
	local frames = 0
	local caught = {}
	for _, shot in ipairs(shots) do
		local b = m:state().ball
		ball.place(b, st.geom.half_length - shot[1], shot[2], 0)
		m:state().sandbox.reset_timer = 0
		for _ = 1, 140 do
			m:step()
		end
		ball.launch(m:state().ball, shot[3], shot[4], shot[5], 0, 0)
		for _ = 1, 150 do
			m:step()
			frames = frames + 1
			local k = m:state().players[2]
			local key = k.k_state
			if m:state().sandbox.reset_timer > 0 then
				key = "countdown"
			end
			if not caught[key] or (key == "dive" and k.hand_y ~= k.y and not caught.mid_dive) then
				caught[key] = true
				if key == "dive" and k.hand_y ~= k.y then
					caught.mid_dive = true
				end
				-- two copies from the same snapshot must stay identical...
				local snap = m:snapshot()
				local a, c = api.new(), api.new()
				a:restore(snap)
				c:restore(snap)
				T.eq(a:hash(), m:hash())
				local future = {}
				for i = 1, 120 do
					a:step()
					future[i] = a:hash()
				end
				for i = 1, 120 do
					c:step()
					T.eq(c:hash(), future[i], key .. " +" .. i)
				end
				-- ...and identical to the original carrying on
				local live = m:snapshot()
				for i = 1, 120 do
					m:step()
					T.eq(m:hash(), future[i], key .. " live +" .. i)
				end
				m:restore(live)
			end
		end
	end
	for _, key in ipairs({ "set", "dive", "mid_dive", "down", "hold", "countdown" }) do
		T.ok(caught[key], "snapshotted during: " .. key)
	end
end)

T.test("interpreter and JIT compiler agree on a whole session", function()
	if not jit then
		return
	end
	local was_on = jit.status()
	jit.off()
	local interpreted = Session.run({ seed = 6, ticks = 2500, every = 100 })
	jit.on()
	jit.flush()
	local compiled = Session.run({ seed = 6, ticks = 2500, every = 100 })
	if not was_on then
		jit.off()
	end
	for i, h in ipairs(interpreted.hashes) do
		T.eq(compiled.hashes[i].hash, h.hash, "tick " .. h.tick)
	end
	T.eq(compiled.final, interpreted.final)
end)
