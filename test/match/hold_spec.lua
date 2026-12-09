-- A HOLD IS NEVER A PASS (plan 73; team match, a person's kick button; the
-- owner, 29 Nov 2026: "if a player is in my eye line when I go to do a punt
-- upfield it will play a short pass to that man instead!!!!! it should not").
-- And what brain a expects of a shot that no longer carries to the goal
-- (plan 72): bend.lua's flight is the real one.
local T = require("test.harness")
local S = require("test.support")
local api = require("match.api")
local ball = require("match.sim.ball")
local bend = require("match.sim.brains.a.bend")
local kick = require("match.sim.kick")
local trig = require("match.sim.trig")
local util = require("match.sim.util")
local venues = require("match.config.venues")

-- A person's man in open play at (x, 0) facing dir, the ball at his feet, a
-- team-mate 12 m straight ahead of him and everybody else out of the way. The
-- kick button goes down for `down` ticks. Returns the first "kick" event and
-- how many ticks after the press it came.
local function press(x, dir, down, over)
	local m = assert(api.new(util.deep_merge(venues.stadium, over or {}), {
		seed = 1,
		mode = "fixture",
		players = 10,
		sides = { { brain = "none" }, { brain = "none" } },
		humans = { { team = 1, player = 2 } },
	}))
	local s = m:state()
	for _ = 1, 400 do -- the kick-off, taken by the person
		m:step({ {} })
		local f = s.fixture
		if f.restart == nil and (f.pause or 0) == 0 then
			break
		end
		if f.restart ~= nil then
			m:step({ { kick = true } })
			m:step({ {} })
		end
	end
	T.eq(s.fixture.restart, nil, "set-up: open play")
	for _ = 1, 40 do
		m:step({ {} })
	end
	local p, q = s.players[s.control[1].player], nil
	for i = 1, #s.players do
		local r = s.players[i]
		if r.role == "outfield" and r ~= p then
			if q == nil and r.team == p.team then
				q = r
			else
				r.x, r.y = -s.geom.goals[s.teams[p.team].attacks].side * 38, (r.id % 9) * 3 - 12
			end
		end
	end
	p.x, p.y, p.dir = x, 0, dir
	p.fx, p.fy = trig.dir_vec(dir)
	p.vx, p.vy, p.speed = 0, 0, 0
	local function ahead()
		q.x, q.y = p.x + 12 * p.fx, p.y + 12 * p.fy
	end
	ahead()
	ball.place(s.ball, x + 0.6 * p.fx, 0.6 * p.fy, 0)
	for _ = 1, 5 do
		m:step({ {} })
		ahead()
	end
	T.eq(s.control[1].player, p.id, "set-up: he still has him")
	for t = 1, 30 do
		for _, e in ipairs(m:step({ { kick = t <= down } })) do
			if e.type == "kick" then
				return e, t, q, s.cfg
			end
		end
	end
	return nil
end

T.test("with a team-mate straight ahead a hold is the punt in his own half and the shot in theirs, all 8 ways, from his feet as he faces", function()
	for _, case in ipairs({ { -20, "punt" }, { 20, "shot" } }) do
		for dir = 1, 8 do
			local label = case[2] .. ", facing " .. dir
			local e, t, _, cfg = press(case[1], dir, 20)
			T.ok(e, label .. ": struck")
			T.eq(e.style, case[2], label)
			T.eq(e.dir, dir, label .. ": the way he faces")
			T.eq(t, cfg.kick.hold_ticks, label .. ": the moment the hold is reached, nothing before it")
			T.no(e.grown, label .. ": never a pass that turned into it")
		end
	end
end)

T.test("with a team-mate straight ahead a tap is still the pass to him, struck as he lets go", function()
	for _, x in ipairs({ -20, 20 }) do
		for dir = 1, 8 do
			for _, down in ipairs({ 1, 4, 9 }) do
				local label = "x " .. x .. ", facing " .. dir .. ", down " .. down
				local e, t, q = press(x, dir, down)
				T.ok(e, label .. ": struck")
				T.eq(e.style, "pass", label)
				T.eq(e.to, q.id, label .. ": to the man ahead")
				T.eq(t, down + 1, label .. ": on the release")
			end
		end
	end
end)

T.test("hold_from_feet 1, as older sessions were played: the press is the pass at once to the man he faces", function()
	local e, t, q = press(-20, 1, 20, { kick = { hold_from_feet = 1 } })
	T.eq(e.style, "pass")
	T.eq(e.to, q.id)
	T.eq(t, 1)
end)

T.test("brain a's shot flies as the real one does: up over a low body, and down onto it where a weak shot falls", function()
	for _, n in ipairs({ 1, 5, 10 }) do
		local st = S.world({ keeper = { active = 0 }, walls = { active = 0 }, attrs = { default = { shooting = (n - 1) / 9 } } })
		local p, b = st.players[1], st.ball
		p.x, p.y, p.dir = 4.5, 20, 1
		p.fx, p.fy = 1, 0
		ball.place(b, 5, 20, 0)
		kick.strike(st, p, "power")
		bend.ready(st)
		-- (a low body, so that a shot at full height, 2.16 m up at its bottom,
		-- is over it)
		local tall, reach = 1.5, st.cfg.player.body_radius + st.cfg.ball.radius
		local function way(x) -- is a body standing there in the way, says brain a?
			return bend.meets(0, 1, 5, 20, 1, 0, st.geom.half_length, 1, 1, { x }, { 20 }, { 0 }, { 0 }, tall, reach)
		end
		local low, high = nil, nil
		for _ = 1, 60 do
			if b.vz <= 0 then
				-- the real ball, once up: is it under a body's height here?
				if b.z < tall - 0.3 then
					low = low or b.x
				elseif b.z > tall + 0.3 then
					high = b.x
				end
			end
			S.step(st, 1, { {} })
			if b.z == 0 or b.x > st.geom.half_length - 2 then
				break
			end
		end
		T.ok(high, "a " .. n .. ", set-up: it was up")
		if n < 10 then
			T.ok(low, "a " .. n .. ", set-up: it came down before the goal")
			T.eq(way(low), true, "a " .. n .. ": a man where it comes down is in its way")
			T.eq(way(high - 2), false, "a " .. n .. ": one under it while it is up is not")
		else
			T.eq(low, nil, "a 10: it is up all the way")
			T.eq(way(st.geom.half_length - 5), false, "a 10: nobody under it is in its way")
		end
	end
end)
