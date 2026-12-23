local VERSION = "1.12.0"
local CFG_FILE = "ssp_aim_cfg.json"

local G = getgenv()
local TOKEN = {}
G.SSPAimToken = TOKEN
local BUILD = "\101\122\101\104\117\98\124\115\115\112\124\103\105\116\104\117\98\46\99\111\109\47\109\101\99\104\117\112\97\99\114\105\115\116\111\112\104\101\114\45\99\114\101\97\116\111\114\124\55\102\51\97\57\101\50\100"
G["\95\95\101\122\114\95\109\97\114\107"] = BUILD
if G.SSPAim and G.SSPAim.Unload then pcall(G.SSPAim.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local Shot = require(RS.shared.play.shot)
local Ball = require(RS.shared.ball.ballistics)
local Match = require(RS.shared.match)
local Clock = require(RS.shared.util.clock)
local Look = require(RS.client.input.look)
local Power = require(RS.client.play.power)
local Charge = require(RS.client.play.charge)
local KickLead = require(RS.client.play.kick_lead)
local Actions = require(RS.client.input.actions)
local Volley = require(RS.client.play.volley)
local VStrike = require(RS.shared.play.volley_strike)
local Comp = require(RS.shared.components)
local CComp = require(RS.client.ccomponents)
local Keeper = require(RS.shared.keeper)
local Present = require(RS.client.ball.present)
local Control = require(RS.client.input.control)
local Net = require(RS.client.net)
local Dribbles = require(RS.shared.play.dribbles)
local Header = require(RS.shared.play.header)
local SharedPass = require(RS.shared.play.pass)
if setthreadidentity then pcall(setthreadidentity, 8) end

local cfg = {
	aim = false, curve = true, height = "Auto", showTarget = false, range = 220, margin = 2.2,
	volley = false, dribble = false, tackle = false, tackleRange = 16,
	save = false, gkPosition = false,
	curvePct = 100, fakeOut = false, lockOn = false, lockMode = "Hold Key", lockKey = "V", lockRange = 30,
	tackleMode = "After Dribble", chase = false, chaseRange = 35, autoJump = false, gkPass = false, autoPos = "Off", tackleLock = false,
}
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end end)
local function saveCfg() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end
if (cfg.cfgVersion or 0) < 2 then
	cfg.range, cfg.cfgVersion = math.max(cfg.range or 0, 220), 2
	saveCfg()
end
if cfg.cfgVersion < 3 then
	cfg.margin, cfg.cfgVersion = math.max(cfg.margin or 0, 2.2), 3
	saveCfg()
end
if cfg.cfgVersion < 4 then
	cfg.tackleRange, cfg.cfgVersion = math.max(cfg.tackleRange or 0, 16), 4
	saveCfg()
end

if cfg.cfgVersion < 5 then
	cfg.curvePct, cfg.cfgVersion = cfg.curve == false and 0 or 100, 5
	saveCfg()
end

if G.SSPAimToken ~= TOKEN then return end
local S = { conns = {}, sol = nil, status = "Idle", track = {}, counteredAt = {}, dribbledAt = {} }
G.SSPAim = S
local function alive() return G.SSPAim == S end

local UP = Vector3.new(0, 1, 0)
local DT = Ball.FIXED_DT
local HALF_W = Match.GOAL_HALF_WIDTH
local BAR = Match.CROSSBAR

local function ballPos()
	local b = workspace.physics_objects:FindFirstChild("squish")
	if b then return b.Position end
	local s = workspace.physics_objects:FindFirstChild("ball_shadow")
	return s and s.Position + Vector3.new(0, 0.8, 0)
end

local origFire = Shot.fire

local SIDE_WALL = Match.TOUCH_LINE - 0.8
local function fly(start, gx, yaw, pitch, launch, walls)
	local p = math.rad(pitch)
	local dir = Vector3.new(math.cos(yaw) * math.cos(p), math.sin(p), math.sin(yaw) * math.cos(p))
	local v, spin = launch(dir)
	local v0, s0 = v, spin
	local pos, t = start, 0
	local sx = math.sign(gx - start.X)
	while t < 4 do
		v, spin = Ball.integrate(v, spin, DT, false)
		local np = pos + v * DT

		if walls and (math.abs(np.Z) > SIDE_WALL or (math.abs(gx - np.X) < 1.2 and math.abs(np.Z) > HALF_W - 0.35)) then
			return false
		end
		if (np.X - gx) * sx >= 0 then
			local a = (gx - pos.X) / (np.X - pos.X)
			local hit = pos + (np - pos) * a
			return hit.Z, hit.Y, t + DT * a, dir
		end
		if np.Y <= 0 and v.Y < 0 then

			local ok, tt, hit = pcall(Keeper.plane, start, v0, s0, gx < 0 and Match.WEST or Match.EAST, 0)
			if ok and tt and hit then return hit.Z, math.max(hit.Y, 0.8), tt, dir, true end
			return nil
		end
		pos, t = np, t + DT
	end
	return nil
end

local function solve(start, gx, tz, ty, launch)
	local yaw = math.atan2(tz - start.Z, gx - start.X)
	local pitch, best = 0, nil
	for _ = 1, 22 do
		local z, y, _, _, rolled = fly(start, gx, yaw, pitch, launch)
		if not z then
			pitch += 5
			if pitch > 45 then return best end
		elseif rolled and ty < 3 then
			local ez = z - tz
			local err = math.abs(ez)
			if not best or err < best.err then best = { yaw = yaw, pitch = pitch, err = err, rolled = true } end
			if err < 0.12 then break end
			local z1 = fly(start, gx, yaw + 0.004, pitch, launch)
			if not z1 or math.abs(z1 - z) < 1e-6 then break end
			yaw -= math.clamp(ez / ((z1 - z) / 0.004), -0.25, 0.25)
		else
			local ez, ey = z - tz, y - ty
			local err = math.sqrt(ez * ez + ey * ey)
			if not best or err < best.err then best = { yaw = yaw, pitch = pitch, err = err } end
			if err < 0.12 then break end
			local z1, y1 = fly(start, gx, yaw + 0.004, pitch, launch)
			local z2, y2 = fly(start, gx, yaw, pitch + 0.25, launch)
			if not z1 or not z2 then pitch += 2 continue end
			local a, b = (z1 - z) / 0.004, (z2 - z) / 0.25
			local c, d = (y1 - y) / 0.004, (y2 - y) / 0.25
			local det = a * d - b * c
			if math.abs(det) < 1e-9 then break end
			local dyaw = (d * ez - b * ey) / det
			local dpitch = (a * ey - c * ez) / det
			yaw -= math.clamp(dyaw, -0.25, 0.25)
			pitch = math.clamp(pitch - math.clamp(dpitch, -8, 8), -60, 45)
		end
	end
	if best then
		if fly(start, gx, best.yaw, best.pitch, launch, true) == false then return nil end
		local p = math.rad(best.pitch)
		best.dir = Vector3.new(math.cos(best.yaw) * math.cos(p), math.sin(p), math.sin(best.yaw) * math.cos(p))
	end
	return best
end

local function shotLaunch(curve, charge, power, forced)
	local tpl = S.fireArgs and os.clock() - S.fireAt < (forced and 1 or 0.3) and S.fireArgs
	local mult = S.curveMult or 1
	return function(dir)
		local u, spd, spin
		if tpl then
			local a = table.clone(tpl)
			a[1], a[3] = dir, curve * mult
			if forced then a[2], a[4] = charge, power end
			u, spd, spin = origFire(table.unpack(a, 1, tpl.n))
		else
			u, spd, spin = origFire(dir, charge, curve, power)
		end
		return u * spd, spin
	end
end

local function volleyLaunch(m, side)
	return function(dir)
		local r = VStrike.strike(dir, m.spot, side, 1, false, nil, m.index, m.facing, false)
		return r.velocity, r.spin
	end
end

local function scanWorld()
	S.worldScanAt = os.clock()
	local best, bestScore
	for _, t in ipairs(getgc(true)) do
		if type(t) == "table" and rawget(t, "entity_index") ~= nil and rawget(t, "query") ~= nil then
			local ok, score = pcall(function()
				local sc = 1
				for _ in t:query(CComp.OWNED) do sc += 2 break end
				for _ in t:query(Comp.FOOTBALL) do sc += 1 break end
				return sc
			end)
			if ok and (not bestScore or score > bestScore) then best, bestScore = t, score end
		end
	end
	if best then S.world, S.worldOwnedAt = best, os.clock() end
	return best
end

local function findWorld()
	local w = S.world
	if w then
		local ok, has = pcall(function() for _ in w:query(CComp.OWNED) do return true end end)
		if not ok then
			S.world, w = nil, nil
		elseif has then
			S.worldOwnedAt = os.clock()
			return w
		elseif os.clock() - (S.worldOwnedAt or 0) > 30 and os.clock() - (S.worldScanAt or 0) > 60 then
			w = scanWorld()
		end
		local ok2, hasChar = pcall(function() for _ in w:query(Comp.CHARACTER) do return true end end)
		return ok2 and hasChar and w or nil
	end
	if os.clock() - (S.worldScanAt or 0) < 10 then return nil end
	return scanWorld()
end

local function myEntity(w)
	for e in w:query(CComp.OWNED) do
		if w:has(e, Comp.CHARACTER) then return e end
	end
end

local function entPos(w, e)
	return w:get(e, CComp.render_position) or w:get(e, Comp.position)
end

local function myPos()
	local w = findWorld()
	if not w then return nil end
	local me = myEntity(w)
	return me and entPos(w, me), me, w
end

local function entityOf(w, model)
	local p = model:GetPivot().Position
	local best, bd
	for e in w:query(Comp.CHARACTER) do
		local q = entPos(w, e)
		if q then
			local d = ((q - p) * Vector3.new(1, 0, 1)).Magnitude
			if d < 4 and (not bd or d < bd) then best, bd = e, d end
		end
	end
	return best
end

local function isEnemy(model)
	local w = S.world
	if not w then return nil end
	local best = entityOf(w, model)
	if not best then return nil end
	local me = myEntity(w)
	if best == me then return false end
	local ms, es = me and w:get(me, Comp.side), w:get(best, Comp.side)
	if ms and es then return ms ~= es end
	return nil
end

local function humanoids()
	local out = {}
	for _, m in ipairs(workspace.physics_objects:GetChildren()) do
		if m.Name == "humanoid" and m:IsA("Model") then table.insert(out, m) end
	end
	return out
end

local function keeperNear(goal, ball)
	local best, bd
	for _, m in ipairs(humanoids()) do
		local p = m:GetPivot().Position
		if (p - ball).Magnitude > 4 and isEnemy(m) ~= false then
			local d = (Vector3.new(p.X, 0, p.Z) - goal).Magnitude
			if d < 22 and (not bd or d < bd) then best, bd = m, d end
		end
	end
	return best
end

local function pickGoal(ball)
	local look = S.intent or workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(1, 0, 0)
	local best, bd, dist
	for _, side in ipairs({ Match.WEST, Match.EAST }) do
		local g = Match.goal_of(side)
		local to = Vector3.new(g.X - ball.X, 0, -ball.Z)
		local dot = flat:Dot(to.Unit)
		if not bd or dot > bd then best, bd, dist = g, dot, to.Magnitude end
	end
	if bd < 0 then return nil, "Kick toward a goal to aim" end
	if dist > cfg.range then return nil, ("Goal %d studs away (max %d)"):format(dist, cfg.range) end
	return best
end

local function corners(ball, gx, keeper, volley)

	local bias = (volley and G.SSPVolleyBias) or (not volley and G.SSPAimBias) or { y = 0, z = 0 }
	local zIn = math.clamp(HALF_W - cfg.margin - bias.z - (volley and 0.6 or 0), HALF_W - 5, HALF_W - 1.6)
	local zs = { zIn, -zIn }
	local ys = {}
	if volley then

		if cfg.height ~= "Low" then table.insert(ys, math.clamp(BAR - 3.2 - bias.y, BAR - 4.5, BAR - 2.6)) end
		table.insert(ys, math.clamp(4 - bias.y, 3, 5))
		if cfg.height == "Low" then table.insert(ys, 1.6) end
	else
		if cfg.height ~= "Low" then table.insert(ys, math.clamp(BAR - 2.6 - bias.y, BAR - 4, BAR - 2.2)) end
		if cfg.height ~= "High" then table.insert(ys, math.clamp(1.6 - bias.y, 1.1, 3.5)) end
	end
	local list = {}
	local kp
	if keeper then
		local tr = S.track[keeper]
		local vel = tr and tr.vel or Vector3.zero
		local tArrive = math.abs(gx - ball.X) / 80
		kp = keeper:GetPivot().Position + vel * math.min(tArrive, 1.2)
	end

	local fakeZ
	if cfg.fakeOut and S.intent and math.abs(S.intent.X) > 0.05 then
		fakeZ = math.clamp(ball.Z + S.intent.Z * (gx - ball.X) / S.intent.X, -HALF_W, HALF_W)
	end
	for _, z in ipairs(zs) do
		for _, y in ipairs(ys) do
			local score
			if kp then
				score = Vector2.new(z - kp.Z, (y - math.max(kp.Y - 2, 0)) * 1.3).Magnitude
			else
				score = math.abs(z - ball.Z) + y * 0.2
			end
			if fakeZ then score += math.abs(z - fakeZ) * 1.5 end
			table.insert(list, { z = z, y = y, score = score })
		end
	end

	local wing = math.abs(ball.Z) > 4 and math.sign(ball.Z) or 0
	table.sort(list, function(a, b)
		if wing ~= 0 and not fakeZ then
			local fa, fb = math.sign(a.z) ~= wing, math.sign(b.z) ~= wing
			if fa ~= fb then return fa end
		end
		if volley and a.y ~= b.y then return a.y > b.y end
		return a.score > b.score
	end)
	return list
end

local function logShot(line)
	pcall(appendfile, "ssp_shotlog.txt", os.date("%H:%M:%S ") .. line .. string.char(10))
end
S.logShot = logShot

local function watchShot(sol, biasKey, label)
	task.spawn(function()
		local t0, prev = os.clock(), ballPos()
		local crossed = false
		while os.clock() - t0 < 4 and alive() do
			task.wait()
			local p = ballPos()
			if p and prev and (p.X - sol.target.X) * (prev.X - sol.target.X) <= 0 and (p - prev).Magnitude < 20 then
				local a = (sol.target.X - prev.X) / (p.X - prev.X)
				local hit = prev + (p - prev) * a
				S.last = ("%s: target z %.1f y %.1f | crossed z %.1f y %.1f"):format(label, sol.target.Z, sol.target.Y, hit.Z, hit.Y)
				crossed = true
				local inGoal = math.abs(hit.Z) < HALF_W - 0.79 and hit.Y < BAR - 0.79
				logShot(("  RESULT crossed z %.2f y %.2f (target z %.2f y %.2f, miss dz %.2f dy %.2f) %s"):format(hit.Z, hit.Y, sol.target.Z, sol.target.Y, hit.Z - sol.target.Z, hit.Y - sol.target.Y, inGoal and "IN" or "OUT/POST"))
				local ey = hit.Y - sol.target.Y
				local ez = math.abs(hit.Z) - math.abs(sol.target.Z)
				if math.abs(ey) < 3 and math.abs(ez) < 4 then
					local b = G[biasKey] or { y = 0, z = 0 }
					b.y = math.clamp(b.y * 0.7 + ey * 0.3, -1.5, 1.5)
					b.z = math.clamp(b.z * 0.7 + ez * 0.3, -2, 2)
					G[biasKey] = b
				end
				return
			end
			prev = p
		end
		if not crossed then
			local p = ballPos()
			logShot(("  RESULT never reached the goal line (blocked, saved or wide) - ball last at %s"):format(p and ("x %.0f z %.0f y %.1f"):format(p.X, p.Z, p.Y) or "?"))
		end
	end)
end

local function compute(force)
	local charging, start = Charge.get()
	if not cfg.aim or not (charging or force) then return nil end
	local ball = ballPos()
	if not ball then return nil end
	local goal, why = pickGoal(ball)
	if not goal then S.status = why return nil end
	local gx = goal.X
	local prog = force and 1 or Shot.progress(start, Clock.server())
	local power = force and force.power or (Power.armed() and prog >= Shot.POWER_MIN_CHARGE)
	local keeper = keeperNear(goal, ball)
	local lead = S.lead and os.clock() - S.lead.at < 0.3 and S.lead.start
	local from = lead or ball
	for _, c in ipairs(corners(from, gx, keeper)) do
		local cp = math.clamp(cfg.curvePct or 100, 0, 100) / 100
		local tries = cp > 0 and { cp, -cp } or { 0 }
		local found
		for _, cv in ipairs(tries) do
			local s = solve(from, gx, c.z, c.y, shotLaunch(cv, prog, power, force ~= nil))
			if s and s.err < 0.6 then
				s.curve = cv
				local straightZ = from.Z + math.tan(s.yaw) * (gx - from.X)
				s.outside = math.abs(straightZ) > math.abs(c.z)
				if not found or (s.outside and not found.outside) then found = s end
			end
		end
		if found then
			found.target = Vector3.new(gx, c.y, c.z)
			found.power, found.from, found.leadFresh = power, from, lead ~= nil and lead ~= false
			found.tplAge = S.fireAt and os.clock() - S.fireAt or nil
			found.keeper = keeper ~= nil
			found.charge = prog
			S.status = ("Aiming %s %s corner | curve %+d%% | charge %d%%%s"):format(
				c.y > 3 and "top" or "low", (c.z > 0) == (gx > 0) and "left" or "right",
				found.curve * 100, prog * 100, keeper and " | keeper read" or "")
			return found
		end
	end

	local kz = keeper and keeper:GetPivot().Position.Z or -from.Z
	local zs = { HALF_W - 3, -(HALF_W - 3), HALF_W - 5.5, -(HALF_W - 5.5), 0 }
	table.sort(zs, function(a, b) return math.abs(a - kz) > math.abs(b - kz) end)
	for _, z in ipairs(zs) do
		for _, y in ipairs({ 1.6, 4 }) do
			local cp = math.clamp(cfg.curvePct or 100, 0, 100) / 100
			for _, cv in ipairs(cp > 0 and { 0, cp, -cp } or { 0 }) do
				local s = solve(from, gx, z, y, shotLaunch(cv, prog, power, force ~= nil))
				if s and s.err < 0.8 then
					s.curve = cv
					s.target = Vector3.new(gx, y, z)
					s.power, s.from, s.leadFresh = power, from, lead ~= nil and lead ~= false
					s.tplAge = S.fireAt and os.clock() - S.fireAt or nil
					s.keeper, s.charge, s.fallback = keeper ~= nil, prog, true
					S.status = ("Aiming safe spot z %.1f%s | curve %+d%% | charge %d%%"):format(z, s.rolled and " (rolling)" or "", cv * 100, prog * 100)
					return s
				end
			end
		end
	end
	S.status = "Too weak to reach the goal - charge more"
	return nil
end

local function computeVolley(m)
	local goal, why = pickGoal(m.spot)
	if not goal then S.status = "Volley: " .. why return nil end
	local gx = goal.X
	local side = Match.other(gx < 0 and Match.WEST or Match.EAST)
	local keeper = keeperNear(goal, m.spot)
	local launch = volleyLaunch(m, side)
	for _, c in ipairs(corners(m.spot, gx, keeper, true)) do
		local s = solve(m.spot, gx, c.z, c.y, launch)
		if s and s.err < 0.8 then
			s.curve = 0
			s.target = Vector3.new(gx, c.y, c.z)
			s.spot = m.spot
			S.status = ("Volley -> %s %s corner%s"):format(c.y > 3 and "top" or "low",
				(c.z > 0) == (gx > 0) and "left" or "right", keeper and " | keeper read" or "")
			return s
		end
	end

	local kz = keeper and keeper:GetPivot().Position.Z or -m.spot.Z
	local zs = { HALF_W - 3.2, -(HALF_W - 3.2), HALF_W - 5.5, -(HALF_W - 5.5), 0 }
	table.sort(zs, function(a, b) return math.abs(a - kz) > math.abs(b - kz) end)
	for _, z in ipairs(zs) do
		for _, y in ipairs({ 4, BAR - 3, 1.6 }) do
			local s = solve(m.spot, gx, z, y, launch)
			if s and s.err < 0.8 then
				s.curve, s.fallback, s.spot = 0, true, m.spot
				s.target = Vector3.new(gx, y, z)
				S.status = ("Volley -> safe spot z %.1f height %.1f%s"):format(z, y, s.rolled and " (rolling)" or "")
				return s
			end
		end
	end
	S.status = "Volley: goal out of reach from this touch"
	return nil
end

local function volleySol()
	if not cfg.volley then return nil end
	local ok, m = pcall(Volley.offer)
	if not ok or m == nil then return nil end
	local c = S.vcache
	if c and c.m == m and os.clock() - c.at < 0.1 then return c.sol end
	local ok2, sol = pcall(computeVolley, m)
	sol = ok2 and sol or nil
	S.vcache = { m = m, at = os.clock(), sol = sol }
	if sol then S.vsol, S.vsolAt = sol, os.clock() end
	return sol
end

local Contest = require(RS.shared.play.contest)
local Cooldown = require(RS.client.play.cooldown)
local PRESS_DELAY = 0.03

local function tackleReady()
	local ok, left = pcall(Cooldown.remaining, "tackle")
	return not ok or (left or 0) <= 0
end

local function fireContest(dir, now)
	S.tackleDir = dir
	S.steerUntil = now + PRESS_DELAY + (S.isKeeper and 0.17 or 0.11)
	S.pressAt, S.pressUntil = now + PRESS_DELAY, now + PRESS_DELAY + (S.isKeeper and 0.12 or 0.06)
	S.lastTackle = now
	if cfg.tackleLock and not S.isKeeper then S.ballLockUntil = now + 2 end
end

local function interceptDir(me, target, vel)
	local reach = Contest.TACKLE_REACH * 0.8
	local v0, v1, win = Contest.SLIDE_SPEED, Contest.SLIDE_END, Contest.TACKLE_WINDOW
	local lead = PRESS_DELAY + Contest.TACKLE_STARTUP + 0.03
	local travelled, step = 0, 0.02
	for tau = 0, win, step do
		local tt = lead + tau
		local p = target + vel * tt
		local to = (p - me) * Vector3.new(1, 0, 1)
		if to.Magnitude <= travelled + reach then
			return to.Magnitude > 0.05 and to.Unit or nil, to.Magnitude, tt
		end
		travelled += (v0 + (v1 - v0) * (tau / win)) * step
	end
	return nil
end

local SHOT_ACTIONS = { [2] = "charging", [3] = "shooting", [35] = "shooting", [36] = "shooting", [37] = "shooting", [14] = "volleying", [13] = "heading" }
local function aimOf(w, e)
	local q = w:get(e, Comp.rotation)
	if type(q) ~= "table" or not q.y or not q.w then return nil end
	local yaw = 2 * math.atan2(q.y, q.w)
	local f = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local lk = w:get(e, Comp.look)
	local o = typeof(lk) == "Vector3" and lk.X or 0
	return (f * math.cos(o) + Vector3.new(f.Z, 0, -f.X) * math.sin(o)).Unit
end

local function readShooter(w, me, side, holder, bp, goal, lineX)
	local mySide = side
	local best, bestKind, bestD
	local now = Clock.server()
	for e in w:query(Comp.CHARACTER) do
		if e ~= me then
			local es = w:get(e, Comp.side)
			if es == nil or es ~= mySide then
				local act = w:get(e, Comp.action)
				local kind = type(act) == "table" and act.kind
				local fresh = type(act) == "table" and act.at and now - act.at < 1.5
				local label = (e == holder and "on the ball") or (fresh and SHOT_ACTIONS[kind])
				if label then
					local p = entPos(w, e)
					local d = p and ((p - bp) * Vector3.new(1, 0, 1)).Magnitude or math.huge
					if d < 8 and (not bestD or d < bestD) then best, bestKind, bestD = e, label, d end
				end
			end
		end
	end
	if not best then return nil end
	local dir = aimOf(w, best)
	if not dir or math.abs(dir.X) < 0.05 or (goal.X - bp.X) * dir.X <= 0 then
		return { kind = bestKind, onTarget = false, entity = best }
	end
	local z = bp.Z + dir.Z * (lineX - bp.X) / dir.X
	return { kind = bestKind, z = z, onTarget = math.abs(z) < HALF_W + 3, entity = best }
end

local RUSH_RANGE = 7
local FLAT = Vector3.new(1, 0, 1)
local GRAVITY = require(RS.shared.kit.static).world().gravity
local bodyShape = Keeper.shape()

local function ballAt(shot, t)
	t -= shot.delay
	if t < 0 then return shot.delay > 0 and shot.p or shot.p + shot.v * t end
	return Keeper.lead(shot.p, shot.v, shot.s, t)
end

local function divePlan(shot, side, pos, dir, forward, speed, reach, leadTime)
	local act = Keeper.dive_action(forward, dir)
	local start = shot.t - leadTime
	local pace, hop = 1, 0
	if shot.delay == 0 or start >= shot.delay then
		local from = ballAt(shot, start)
		local vel = start < 0 and shot.v or (ballAt(shot, start + 1 / 30) - from) * 30
		pace = Keeper.dive_pace(pos, side, dir, speed, from, vel, shot.s, act)
		hop = Keeper.hop(pos, side, from, vel, shot.s, reach, GRAVITY)
	end
	local prev
	for age = 0, math.min(leadTime + 0.05, 1), 1 / 40 do
		local up = math.max(hop * age - 0.5 * GRAVITY * age * age, 0)
		local at = pos + dir * (Keeper.covered(age, speed + Keeper.DIVE_KICK) * pace) + Vector3.new(0, up, 0)
		local rel = ballAt(shot, start + age) - at
		if prev and rel.Magnitude < 14 then
			Keeper.body(bodyShape, Keeper.PLAYER_SCALE * reach, false, dir, age, act, 20, 0, 0)
			if Keeper.meets(bodyShape, prev, rel, 1 / 40) then return true end
		end
		prev = rel
	end
	return false
end

local function standCatches(shot, pos, reach)
	Keeper.body(bodyShape, Keeper.PLAYER_SCALE * reach, false, nil, 0, nil, 0, 0, 0)
	local prev
	for t = math.max(shot.t - 0.12, shot.delay), shot.t + 0.05, 1 / 60 do
		local rel = Keeper.lead(shot.p, shot.v, shot.s, t - shot.delay) - pos
		if prev and Keeper.meets(bodyShape, prev, rel, 1 / 60) then return true end
		prev = rel
	end
	return false
end

local function bestLead(shot, side, pos, dir, forward, speed, reach, leadNow)
	local best, bestLen, from, last
	local function close()
		if from and from <= leadNow + 0.01 then
			local len = math.min(last, leadNow) - from
			if not bestLen or len > bestLen then best, bestLen = (from + last) / 2, len end
		end
		from = nil
	end
	for l = 0.08, 0.68, 0.04 do
		if divePlan(shot, side, pos, dir, forward, speed, reach, l) then
			from, last = from or l, l
		else
			close()
		end
	end
	close()
	return best
end
S.bestLead, S.divePlan, S.standCatches = bestLead, divePlan, standCatches

local function keeperStep(now)
	if not (cfg.save or cfg.gkPosition or cfg.tackle or cfg.lockOn or cfg.chase or cfg.autoJump or cfg.gkPass) then S.gkMove, S.isKeeper = nil, false return end
	local w = findWorld()
	if not w then S.gkMove, S.gkStatus = nil, "Game data not found yet" return end
	local ok, err = pcall(function()
		local me = myEntity(w)
		S.isKeeper = me ~= nil and w:has(me, Comp.GOALKEEPER)
		if not S.isKeeper or not (cfg.save or cfg.gkPosition) then
			S.gkMove = nil
			if not S.isKeeper then S.gkStatus = "Not keeper right now" end
			return
		end
		local side = w:get(me, Comp.side)
		if side ~= Match.WEST and side ~= Match.EAST then S.gkMove, S.gkStatus = nil, "Not in a match (no team side)" return end
		local mePos = entPos(w, me)
		if not mePos then S.gkMove, S.gkStatus = nil, "Can't read your position" return end
		local goal = Match.goal_of(side)
		local depth = math.clamp(math.abs(mePos.X - goal.X), 0.5, 12)
		local ball
		for e in w:query(Comp.FOOTBALL) do ball = e break end
		if not ball then S.gkMove, S.gkStatus = nil, "No ball on the pitch" return end
		local bp, bv, bs = Present.now(w, ball)

		if not bp then bp, bv, bs = ballPos(), Vector3.zero, Vector3.zero end
		if not bp then S.gkMove, S.gkStatus = nil, "Can't find the ball" return end
		bv, bs = bv or Vector3.zero, bs or Vector3.zero
		local holder = w:target(ball, Comp.HELD_BY, 0)
		local delay, planned = 0, false
		local sp, sv, ss = bp, bv, bs
		local plan = holder and holder ~= me and w:get(ball, Comp.kick_plan)
		if type(plan) == "table" and typeof(plan.velocity) == "Vector3" then
			local wait = plan.t - Clock.now()
			if wait > -2 and wait < 2 then
				sp, sv, ss = plan.mode ~= 1 and plan.at or bp, plan.velocity, plan.spin or Vector3.zero
				if wait < 0 then
					local a, b = Keeper.lead(sp, sv, ss, -wait), Keeper.lead(sp, sv, ss, -wait + 1 / 30)
					sp, sv = a, (b - a) * 30
				end
				delay, planned = math.max(wait, 0), true
			end
		end
		local t, hit
		if (not holder or planned) and (goal.X - sp.X) * sv.X > 0 and sv.Magnitude > 12 then
			t, hit = Keeper.plane(sp, sv, ss, side, depth)
			if t then t += delay end
		end
		if t and hit and math.abs(hit.Z) < HALF_W + 2.5 and hit.Y < BAR + 2 then
			local flat = Vector3.new(hit.X - mePos.X, 0, hit.Z - mePos.Z)
			local d = flat.Magnitude
			S.gkStatus = ("Shot incoming: %.2fs, %.1f studs %s, height %.1f"):format(t, d, hit.Z > mePos.Z and "+z" or "-z", hit.Y)
			local high = hit.Y >= Keeper.CATCH_RISE and hit.Y < BAR + 0.3
			if cfg.save and high and d < 2.5 and t <= 0.25 and now - (S.lastLeap or 0) > Keeper.LEAP_COOLDOWN and math.abs(hit.Z) < HALF_W then
				S.jumpPress, S.lastLeap, S.lastDive = true, now, now
				S.gkStatus = ("Leapt for a high ball (height %.1f, %.2fs out)"):format(hit.Y, t)
				logShot(("GK LEAP y %.1f t %.2f d %.1f"):format(hit.Y, t, d))
				S.gkShot = nil
				return
			end
			local reach = w:get(me, Comp.reach) or 1
			local motion = w:get(me, CComp.motion)
			local forward = type(motion) == "table" and typeof(motion.forward) == "Vector3" and motion.forward or Vector3.new(-math.sign(goal.X), 0, 0)
			local dir = Vector3.new(0, 0, hit.Z >= mePos.Z and 1 or -1)
			local shot = { p = sp, v = sv, s = ss, t = t, delay = delay }
			local wide = math.abs(hit.Z) > HALF_W - 0.2 or hit.Y > BAR + 0.3
			local stand = not wide and standCatches(shot, mePos, reach)
			local g = S.gkShot or { n = 0, first = t }
			g.t, g.d, g.y, g.n, g.stand, g.wide, g.ready = t, d, hit.Y, g.n + 1, stand, wide, tackleReady()
			g.planned = g.planned or planned
			g.speed = sv.Magnitude
			S.gkShot = g
			if cfg.save and not wide and not stand and t < 0.85 and now - (S.lastDive or 0) > 0.8 and tackleReady() then
				local leadNow = t - PRESS_DELAY - 0.015
				if not g.at or now - g.at > 0.05 then
					g.at = now
					g.best = bestLead(shot, side, mePos, dir, forward, math.max((S.meVel or Vector3.zero):Dot(dir), 0), reach, leadNow)
				end
				if leadNow <= (g.best or math.min(d / Keeper.DIVE_SPEED + 0.1, 0.2)) + 0.008 then
					S.gkMove = nil
					S.diveFace = Vector3.new(-math.sign(goal.X), 0, 0)
					fireContest(dir, now)
					S.lastDive = now
					S.gkStatus = ("Dived %.1f studs toward the ball (%.2fs before it crossed)"):format(d, t)
					logShot(("GK DIVE d %.1f t %.2f y %.1f speed %.0f first seen %.2fs out%s, best lead %s"):format(d, t, hit.Y, g.speed, g.first,
						g.planned and " (kick plan)" or "", g.best and ("%.2f"):format(g.best) or "none"))
					S.gkShot = nil
					return
				end
			end
			if cfg.gkPosition then
				local dz = hit.Z - mePos.Z
				S.gkMove = math.abs(dz) > 0.6 and Vector3.new(0, 0, math.sign(dz)) or nil
			end
			return
		end
		if S.gkShot and now - (S.lastDive or 0) < 1 then S.gkShot = nil end
		if S.gkShot then
			local g = S.gkShot
			logShot(("GK NO DIVE frames %d first %.2f last t %.2f d %.1f y %.1f stand %s wide %s ready %s save %s"):format(g.n, g.first, g.t, g.d, g.y, tostring(g.stand), tostring(g.wide), tostring(g.ready), tostring(cfg.save)))
			S.gkShot = nil
		end
		local lineX = goal.X - math.sign(goal.X) * depth
		if cfg.gkPosition and not holder and (bv * Vector3.new(1, 0, 1)).Magnitude < 25 and Match.in_box(bp, side, 0) then
			local mine = ((bp - mePos) * Vector3.new(1, 0, 1)).Magnitude
			local first = true
			for e in w:query(Comp.CHARACTER) do
				local es = w:get(e, Comp.side)
				local p = e ~= me and es ~= side and entPos(w, e)
				if p and ((bp - p) * Vector3.new(1, 0, 1)).Magnitude < mine then first = false break end
			end
			local to = Match.clamp_box(bp + bv * math.min(mine / 20, 0.8), side, 0)
			if first and mine > 1 then
				local run = (to - mePos) * Vector3.new(1, 0, 1)
				S.gkMove = run.Magnitude > 0.5 and run.Unit or ((bp - mePos) * Vector3.new(1, 0, 1)).Unit
				S.gkStatus = ("Collecting the loose ball %.1f studs away"):format(mine)
				return
			end
		end
		local read = readShooter(w, me, side, holder, bp, goal, lineX)
		if cfg.save and read and read.entity and now - (S.lastDive or 0) > 0.8 and tackleReady() then
			local sp = entPos(w, read.entity)
			local flat = sp and Vector3.new(sp.X - mePos.X, 0, sp.Z - mePos.Z)
			local nearGoal = sp and ((sp - goal) * Vector3.new(1, 0, 1)).Magnitude < 28
			if flat and nearGoal and flat.Magnitude < RUSH_RANGE and flat.Magnitude > 0.3 then
				S.gkMove, S.diveFace = nil, nil
				fireContest(flat.Unit, now)
				S.lastDive = now
				S.gkStatus = ("Dived at the %s %.1f studs away"):format(read.kind, flat.Magnitude)
				logShot(("GK RUSH %s d %.1f"):format(read.kind, flat.Magnitude))
				return
			end
		end
		local readText = read and (read.z and ("Shooter %s, aiming z %.1f%s"):format(read.kind, read.z, read.onTarget and "" or " (off target)")
			or ("Shooter %s, not aiming at goal"):format(read.kind)) or "No shooter"
		if not cfg.gkPosition then S.gkMove, S.gkStatus = nil, "Ready | " .. readText return end

		local lead = bp + bv * Vector3.new(1, 0, 1) * 0.25
		local k = (lineX - lead.X) / (goal.X - lead.X)
		local coverZ = lead.Z + (0 - lead.Z) * math.clamp(k, 0, 1)
		if read and read.z and read.onTarget then coverZ = coverZ * 0.3 + read.z * 0.7 end
		coverZ = math.clamp(coverZ, -(HALF_W - 1.5), HALF_W - 1.5)
		local target = Vector3.new(lineX, mePos.Y, coverZ)
		local to = (target - mePos) * Vector3.new(1, 0, 1)

		S.gkMove = to.Magnitude > 0.5 and to.Unit * math.clamp(to.Magnitude / 2, 0.6, 1) or nil
		S.gkStatus = ("Covering z %.1f | %s"):format(coverZ, readText)
	end)
	if not ok then S.gkMove, S.gkStatus = nil, "Keeper error: " .. tostring(err) end
end

local COUNTER_BACKDATE = 0.3
local HOOKED = { Look.kick, Look.aim, Look.camera, Power.curve, Power.bend, Shot.fire, KickLead.aim, Actions.pressed, Control.move, Control.throttle, Net.ball_release.fire, Charge.kick, Power.wind, Net.contest.fire, Actions.released, SharedPass.choose, Net.client_device.fire }
if restorefunction and isfunctionhooked then
	for _, f in ipairs(HOOKED) do
		if isfunctionhooked(f) then pcall(restorefunction, f) end
	end
end
do
	local function st() return getgenv().SSPAim end
	local oldKick
	oldKick = hookfunction(Look.kick, function(...)
		local r = oldKick(...)
		local s = st()
		if not s or r == nil then return r end
		s.intent = r
		if s.passAim and os.clock() < (s.passAimUntil or 0) then
			local h = math.sqrt(math.max(1 - r.Y * r.Y, 0))
			return Vector3.new(s.passAim.X * h, r.Y, s.passAim.Z * h)
		end

		local v = s.volleySol()
		if v then return v.dir end

		if s.sol and not Charge.get() then return s.sol.dir end
		return r
	end)
	local oldAim
	oldAim = hookfunction(Look.aim, function(...)
		local r = oldAim(...)
		local s = st()
		if not s or r == nil then return r end
		local v = s.volleySol()
		if v then return v.dir end
		return r
	end)
	local function curveHook(old)
		return function(...)
			local s = st()
			local r
			if s and s.sol then r = s.sol.curve else r = old(...) end
			if s then s.curveOut = r end
			return r
		end
	end
	local oldCurve
	oldCurve = hookfunction(Power.curve, curveHook(function(...) return oldCurve(...) end))
	local oldBend
	oldBend = hookfunction(Power.bend, curveHook(function(...) return oldBend(...) end))
	local oldFire
	oldFire = hookfunction(Shot.fire, function(...)
		local s = st()
		if s and Charge.get() then
			local a = table.pack(...)
			s.fireArgs, s.fireAt = a, os.clock()
			if s.curveOut and s.curveOut ~= 0 and type(a[3]) == "number" and a[3] ~= 0 then
				s.curveMult = a[3] / s.curveOut
			end
		end
		return oldFire(...)
	end)
	origFire = oldFire
	local oldRelease
	oldRelease = hookfunction(Net.ball_release.fire, function(dir, ...)
		local s = st()
		if s and s.sol and cfg.aim and typeof(dir) == "Vector3" then dir = s.sol.dir end
		return oldRelease(dir, ...)
	end)

	local oldContest
	oldContest = hookfunction(Net.contest.fire, function(dir, dribble, b, mirror, t, ...)
		local s = st()
		if s and dribble == true and s.counterTackleAt and typeof(t) == "number" then
			t = t - math.clamp(Clock.server() - s.counterTackleAt, 0, COUNTER_BACKDATE)
			s.counterTackleAt = nil
		end
		return oldContest(dir, dribble, b, mirror, t, ...)
	end)
	local oldChargeKick
	oldChargeKick = hookfunction(Charge.kick, function(t, power, dir, ...)
		local s = st()
		if s and s.sol and cfg.aim and typeof(dir) == "Vector3" then dir = s.sol.dir end
		return oldChargeKick(t, power, dir, ...)
	end)
	local oldWind
	oldWind = hookfunction(Power.wind, function(t, dir, ...)
		local s = st()
		if s and s.sol and cfg.aim and typeof(dir) == "Vector3" then dir = s.sol.dir end
		return oldWind(t, dir, ...)
	end)
	local oldLead
	oldLead = hookfunction(KickLead.aim, function(start, ...)
		local s = st()
		if s and typeof(start) == "Vector3" then s.lead = { start = start, at = os.clock() } end
		return oldLead(start, ...)
	end)
	local oldPressed
	oldPressed = hookfunction(Actions.pressed, function(name, ...)
		local s = st()
		if name == "dribble" and s then
			if s.dribbleCheck then pcall(s.dribbleCheck) end
			if s.dribbleUntil and os.clock() < s.dribbleUntil then return true end
		end
		if (name == "tackle" or (name == "dive" and s and s.isKeeper)) and s and s.pressAt then
			local now = os.clock()
			if now >= s.pressAt and now < s.pressUntil then
				s.pressHits = (s.pressHits or 0) + 1
				return true
			end
		end
		if name == "tackle" and s and cfg.tackleLock and not s.isKeeper then
			local real = oldPressed(name, ...)
			if real and s.tackleBall and s.tackleBall() then return false end
			return real
		end
		if name == "jump" and s and s.jumpPress then
			s.jumpPress = nil
			return true
		end
		if name == "pass" and s and s.passPressAt then
			local now = os.clock()
			if now >= s.passPressAt and now < s.passPressAt + 0.05 then return true end
		end
		return oldPressed(name, ...)
	end)

	local oldChoose
	oldChoose = hookfunction(SharedPass.choose, function(from, look, cands, ...)
		local s = st()
		if s and s.passEntity and os.clock() < (s.passAimUntil or 0) and type(cands) == "table" then
			for _, c in ipairs(cands) do
				if type(c) == "table" and c.entity == s.passEntity then return oldChoose(from, look, { c }, ...) end
			end
		end
		return oldChoose(from, look, cands, ...)
	end)

	local function autoPlaying()
		return cfg.save or cfg.gkPosition or cfg.lockOn or cfg.chase or cfg.tackle or cfg.dribble or cfg.autoJump or cfg.gkPass
	end
	local oldDevice
	oldDevice = hookfunction(Net.client_device.fire, function(v, ...)
		if st() and type(v) == "number" and autoPlaying() then v = v % 64 end
		return oldDevice(v, ...)
	end)
	if autoPlaying() then
		local codes = { [Enum.PreferredInput.KeyboardAndMouse] = 1, [Enum.PreferredInput.Touch] = 2, [Enum.PreferredInput.Gamepad] = 3 }
		local code = codes[UIS.PreferredInput]
		if code then pcall(oldDevice, code) end
	end
	local oldReleased
	oldReleased = hookfunction(Actions.released, function(name, ...)
		local s = st()
		if name == "pass" and s and s.passReleaseAt then
			local now = os.clock()
			if now >= s.passReleaseAt and now < s.passReleaseAt + 0.1 then return true end
		end
		return oldReleased(name, ...)
	end)

	local function steering(s) return s and s.tackleDir and s.steerUntil and os.clock() < s.steerUntil end
	local oldMove
	oldMove = hookfunction(Control.move, function(...)
		local r = oldMove(...)
		local s = st()
		if steering(s) then return s.tackleDir end
		if s and s.lockMove then return s.lockMove end
		if s and s.chaseMove then return s.chaseMove end
		if s and s.gkMove and (typeof(r) ~= "Vector3" or r.Magnitude < 0.1) then return s.gkMove end
		return r
	end)

	local oldThrottle
	oldThrottle = hookfunction(Control.throttle, function(...)
		local r = oldThrottle(...)
		local s = st()
		if s and (s.lockMove or s.chaseMove) then return 1 end
		if s and s.gkMove and (type(r) ~= "number" or r < 0.1) then return math.min(s.gkMove.Magnitude, 1) end
		return r
	end)
	local oldCamera
	oldCamera = hookfunction(Look.camera, function(...)
		local s = st()
		if steering(s) then return s.isKeeper and s.diveFace or s.tackleDir end
		return oldCamera(...)
	end)
end
S.volleySol, S.computeVolley, S.solve, S.shotLaunch, S.corners = volleySol, computeVolley, solve, shotLaunch, corners

local marker = Instance.new("Part")
marker.Name = "SSPAimTarget"
marker.Shape = Enum.PartType.Ball
marker.Size = Vector3.new(1.2, 1.2, 1.2)
marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
marker.Material = Enum.Material.Neon
marker.Color = Color3.fromRGB(176, 8, 8)
marker.Transparency = 1
marker.Parent = workspace
S.marker = marker

local function findCarrier()
	local ball = ballPos()
	if not ball or ball.Y >= 3 then return nil end
	local carrier, cd
	for _, m in ipairs(humanoids()) do
		local fd = ((m:GetPivot().Position - ball) * Vector3.new(1, 0, 1)).Magnitude
		if fd < 3.5 and (not cd or fd < cd) then carrier, cd = m, fd end
	end
	return carrier
end

local function lockStep(me)
	S.lockMove = nil
	if not (cfg.lockOn or S.ballLockUntil) or S.isKeeper or not me then S.lockStatus = nil return end
	local on = S.ballLockUntil or cfg.lockMode == "Always" or S.lockActive
	if not on and cfg.lockMode == "Hold Key" then
		local ok, key = pcall(function() return Enum.KeyCode[cfg.lockKey] end)
		on = ok and key and UIS:IsKeyDown(key) and not UIS:GetFocusedTextBox()
	end
	if not on then
		S.lockStatus = cfg.lockMode == "Hold Key" and ("Hold " .. tostring(cfg.lockKey) .. " (or tap LOCK) to lock on") or ("Press " .. tostring(cfg.lockKey) .. " or tap LOCK to turn it on")
		return
	end
	local w = S.world
	local myE = w and myEntity(w)
	local side = myE and w:get(myE, Comp.side)
	if side ~= Match.WEST and side ~= Match.EAST then S.lockStatus = "Not in a match" return end
	local carrier = findCarrier()
	if carrier and isEnemy(carrier) == false then carrier = nil end

	local now = os.clock()
	if carrier then S.lockCarrier, S.lockSeen = carrier, now
	elseif S.lockCarrier and now - (S.lockSeen or 0) < 0.6 and S.lockCarrier.Parent then carrier = S.lockCarrier end
	if not carrier then S.lockStatus = "No opponent on the ball" return end
	local cp = carrier:GetPivot().Position
	local d = ((cp - me) * Vector3.new(1, 0, 1)).Magnitude
	if d > cfg.lockRange then S.lockStatus = ("Carrier %.0f studs away (range %d)"):format(d, cfg.lockRange) return end
	local tr = S.track[carrier]
	local vel = (tr and tr.vel or Vector3.zero) * Vector3.new(1, 0, 1)
	local goal = Match.goal_of(side)
	local ahead = cp + vel * math.clamp(d / 20, 0.15, 0.6)
	local toGoal = (Vector3.new(goal.X, cp.Y, goal.Z) - ahead) * Vector3.new(1, 0, 1)
	local spot = ahead + (toGoal.Magnitude > 0.1 and toGoal.Unit * 2.5 or Vector3.zero)
	local to = (spot - me) * Vector3.new(1, 0, 1)

	S.lockMove = to.Magnitude > 0.8 and to.Unit or Vector3.zero
	S.lockStatus = ("Locked on carrier %.1f studs away"):format(d)
end

local Jump = require(RS.client.play.jump)
local Lineup = require(RS.client.ui.state).lineup

local function looseBall(w)
	local ball
	for e in w:query(Comp.FOOTBALL) do ball = e break end
	if not ball then return nil end
	local holder = w:target(ball, Comp.HELD_BY, 0)
	local bp, bv = Present.now(w, ball)
	return ball, holder, bp, bv
end

local function chaseStep(me, myE, w)
	S.chaseMove = nil
	if not (cfg.chase or S.ballLockUntil) or S.isKeeper or not (me and myE and w) then S.chaseStatus = nil return end
	if S.lockMove then return end
	local _, holder, bp, bv = looseBall(w)
	if holder or not bp then S.chaseStatus = "Ball isn't loose" return end
	bv = (bv or Vector3.zero) * Vector3.new(1, 0, 1)
	local d = ((bp - me) * Vector3.new(1, 0, 1)).Magnitude
	if d > cfg.chaseRange then S.chaseStatus = ("Loose ball %.0f studs away (range %d)"):format(d, cfg.chaseRange) return end
	local speed = math.max((S.meVel or Vector3.zero).Magnitude, 20)
	local spot = bp
	for t = 0, 2, 0.05 do
		local p = bp + bv * t * math.max(1 - Ball.FRICTION * t, 0.3)
		if ((p - me) * Vector3.new(1, 0, 1)).Magnitude <= speed * t + 1.5 then spot = p break end
		spot = p
	end
	local to = (spot - me) * Vector3.new(1, 0, 1)
	if to.Magnitude > 0.5 then S.chaseMove = to.Unit end
	S.chaseStatus = ("Chasing loose ball %.1f studs away"):format(d)
end

local function jumpStep(me, myE, w)
	if not cfg.autoJump or S.isKeeper or not (me and myE and w) then return end
	if os.clock() - (S.lastJump or 0) < 1.1 then return end
	local side = w:get(myE, Comp.side)
	if side ~= Match.WEST and side ~= Match.EAST then return end
	local _, holder, bp, bv = looseBall(w)
	if holder or not bp or not bv then return end
	local flat = bv * Vector3.new(1, 0, 1)
	if flat.Magnitude < 30 then return end
	local goal = Match.goal_of(side)
	if (goal.X - bp.X) * flat.X <= 0 then return end
	local rel = (me - bp) * Vector3.new(1, 0, 1)
	local t = rel:Dot(flat) / flat:Dot(flat)
	if t < 0.05 or t > 0.35 then return end
	if (rel - flat * t).Magnitude > Header.RADIUS then return end
	local dy = bp.Y + bv.Y * t - 0.5 * Ball.GRAVITY * t * t - me.Y
	if dy < 0.5 or dy > 6 then return end
	local ok, left = pcall(Cooldown.remaining, "jump")
	if ok and (left or 0) > 0 then return end
	S.jumpPress, S.lastJump = true, os.clock()
	S.jumpStatus = ("Jumped at a shot (%.2fs out, %.1f above)"):format(t, dy)
end

local function passStep(me, myE, w)
	if not cfg.gkPass or not S.isKeeper or not (me and myE and w) then S.heldSince = nil return end
	local _, holder = looseBall(w)
	if holder ~= myE then S.heldSince = nil return end
	local now = os.clock()
	S.heldSince = S.heldSince or now
	if now - S.heldSince < 0.6 or now - (S.lastPass or 0) < 2 then return end
	local side = w:get(myE, Comp.side)
	local mates, foes = {}, {}
	for e in w:query(Comp.CHARACTER) do
		local p = e ~= myE and entPos(w, e)
		if p then
			if w:get(e, Comp.side) == side then table.insert(mates, { e = e, p = p }) else table.insert(foes, p) end
		end
	end
	local best, bestD, open, bestE
	for _, m in ipairs(mates) do
		local p = m.p
		local free = true
		for _, f in ipairs(foes) do
			if ((f - p) * Vector3.new(1, 0, 1)).Magnitude < 7 then free = false break end
		end
		local d = ((p - me) * Vector3.new(1, 0, 1)).Magnitude
		if d <= 150 and ((free and not open) or (free == (open or false) and (not bestD or d > bestD))) then best, bestD, open, bestE = p, d, free, m.e end
	end
	if not best then S.passStatus = "No teammate to pass to" return end
	local to = (best - me) * Vector3.new(1, 0, 1)
	if to.Magnitude < 1 then return end
	S.passAim, S.passAimUntil, S.passEntity = to.Unit, now + 0.6, bestE
	S.passPressAt, S.passReleaseAt, S.lastPass = now + 0.03, now + 0.2, now
	S.passStatus = ("Passed to a teammate %.0f studs away%s"):format(bestD, open and "" or " (marked)")
end

local function posStep()
	if cfg.autoPos == "Off" or os.clock() - (S.lastPick or 0) < 2 then return end
	S.lastPick = os.clock()
	local want = cfg.autoPos == "Goalkeeper" and Match.GK_SLOT or 1
	pcall(function()
		if not Lineup.seated() then
			if Lineup.wish() ~= (want == Match.GK_SLOT) then Lineup.wish(want == Match.GK_SLOT) end
			return
		end
		local taken = Lineup.taken() or {}
		if Lineup.slot() ~= want and not taken[want] then Lineup.pick(want) end
	end)
end

function S.dribbleCheck()
	if not cfg.dribble or os.clock() - (S.lastDrib or 0) <= 0.25 then return end
	local me, myE, w = myPos()
	local ball = ballPos()
	if not (me and w and ball) or (ball - me).Magnitude >= 6 then return end
	local now = Clock.server()
	local live = Contest.TACKLE_STARTUP + Contest.TACKLE_WINDOW + 0.15
	local ms = w:get(myE, Comp.side)
	for e in w:query(Comp.CHARACTER) do
		local act = e ~= myE and w:get(e, Comp.action)
		local es = act and w:get(e, Comp.side)
		if act and act.kind == 1 and act.at and now - act.at < live and act.at ~= S.counteredAt[e] and (not ms or es ~= ms) then
			local p, dir = entPos(w, e), aimOf(w, e)
			local to = p and (me - p) * FLAT
			local along = to and to.Magnitude
			local dot = along and along > 0.1 and dir and dir:Dot(to.Unit) or 1
			local near = Contest.TACKLE_REACH * Contest.TACKLE_REACH_MOST + 3
			if along and (along < 3 or (along < near and dot > 0.3) or (along < near + 5 and dot > 0.85)) then
				S.counteredAt[e] = act.at
				S.counterTackleAt = act.at
				S.dribbleUntil, S.lastDrib = os.clock() + 0.05, os.clock()
				S.dribbleStatus = ("Countered a tackle (%.1f studs, %.2fs into it)"):format(along, now - act.at)
				return
			end
		end
	end
end

function S.tackleBall()
	local me, myE, w = myPos()
	if not me or not tackleReady() then return false end
	local ball, holder, bp, bv = looseBall(w)
	if not ball or holder == myE then return false end
	local side = w:get(myE, Comp.side)
	if holder and side and w:get(holder, Comp.side) == side then return false end
	local at, vel = bp, bv
	if holder then
		at = entPos(w, holder)
		local tr
		local best
		for m, t in pairs(S.track) do
			local d = at and ((t.pos - at) * FLAT).Magnitude
			if d and d < 4 and (not best or d < best) then best, tr = d, t end
		end
		vel = tr and tr.vel
	end
	if not at or ((at - me) * FLAT).Magnitude > 20 then return false end
	local dir = interceptDir(me, at, (vel or Vector3.zero) * FLAT) or ((at - me) * FLAT).Unit
	if dir ~= dir then return false end
	fireContest(dir, os.clock())
	S.tackleStatus = ("Locked your tackle onto the ball %.1f studs away"):format(((at - me) * FLAT).Magnitude)
	return true
end

local function ballLockStep(myE, w)
	if not S.ballLockUntil then return end
	local _, holder = looseBall(w)
	local side = w:get(myE, Comp.side)
	if os.clock() > S.ballLockUntil or not cfg.tackleLock or S.isKeeper or holder == myE or (holder and side and w:get(holder, Comp.side) == side) then
		S.ballLockUntil = nil
	end
end

local lastSolve = 0
table.insert(S.conns, RunService.Heartbeat:Connect(function(dt)
	if os.clock() - (S.prunedAt or 0) > 5 then
		S.prunedAt = os.clock()
		for _, t in ipairs({ S.track, S.dribbledAt }) do
			for m in pairs(t) do if not m.Parent then t[m] = nil end end
		end
	end
	for _, m in ipairs(humanoids()) do
		local p = m:GetPivot().Position
		local tr = S.track[m]
		if tr then tr.vel = tr.vel:Lerp((p - tr.pos) / math.max(dt, 1 / 240), 0.3) tr.pos = p
		else S.track[m] = { pos = p, vel = Vector3.zero } end
	end
	do
		local me = myPos()
		if me then
			local prev = S.mePos
			S.meVel = prev and (S.meVel or Vector3.zero):Lerp((me - prev) / math.max(dt, 1 / 240), 0.3) or Vector3.zero
			S.mePos = me
		end
		keeperStep(os.clock())
		local okv, started = pcall(Volley.get)
		if okv and started and started ~= S.lastVolley then
			S.lastVolley = started
			if S.vsol and os.clock() - (S.vsolAt or 0) < 0.5 then
				S.volleyAt, S.volleySolUsed = os.clock(), S.vsol
				local v = S.vsol
				logShot(("VOLLEY%s index %s target z %.1f y %.1f from x %.0f z %.0f y %.1f solveErr %.2f"):format(v.fallback and " (fallback spot)" or "",
					tostring(started.meeting and started.meeting.index), v.target.Z, v.target.Y, v.spot and v.spot.X or 0, v.spot and v.spot.Z or 0, v.spot and v.spot.Y or 0, v.err or -1))
			elseif cfg.volley then
				logShot("VOLLEY NOT AIMED: " .. tostring(S.status))
			end
		end
		if not (okv and started) then S.lastVolley = nil end
		local bp = ballPos()
		if bp and S.ballPrevPos and S.volleySolUsed and os.clock() - (S.volleyAt or 0) < 0.8 then
			local vel = (bp - S.ballPrevPos) / math.max(dt, 1 / 240)
			local tx = S.volleySolUsed.target.X
			if vel.Magnitude > 35 and (tx - bp.X) * vel.X > 0 then
				watchShot(S.volleySolUsed, "SSPVolleyBias", "Last volley")
				S.volleySolUsed = nil
			end
		end
		S.ballPrevPos = bp
		do
			local _, myE, w = myPos()
			if myE then ballLockStep(myE, w) end
			lockStep(me)
			chaseStep(me, myE, w)
			jumpStep(me, myE, w)
			passStep(me, myE, w)
		end
		posStep()

		if cfg.tackle and not S.isKeeper and me and os.clock() - (S.lastTackle or 0) > 0.3 then
			local carrier = findCarrier()
			if carrier and isEnemy(carrier) ~= false then
				local tr = S.track[carrier]
				local cp = carrier:GetPivot().Position
				local now0 = ((cp - me) * Vector3.new(1, 0, 1)).Magnitude

				local w = S.world
				local ce = w and entityOf(w, carrier)
				local act = ce and w:get(ce, Comp.action)

				if act and act.at and Dribbles.acting(act.kind) then S.dribbledAt[carrier] = act.at end
				local age = S.dribbledAt[carrier] and Clock.server() - S.dribbledAt[carrier]
				local safeAt = Contest.DRIBBLE_IFRAMES + 0.05
				local dribbling = age and age < safeAt
				local punish = age and age >= safeAt and age < safeAt + 1
				if dribbling and now0 <= cfg.tackleRange then
					S.tackleStatus = "Carrier is dribbling - waiting so you don't get countered"
				elseif cfg.tackleMode == "After Dribble" and not punish and now0 <= cfg.tackleRange then
					S.tackleStatus = "Waiting for the carrier to use their dribble"
				elseif now0 <= cfg.tackleRange and tackleReady() then
					local dir, dist, tt = interceptDir(me, cp, (tr and tr.vel or Vector3.zero) * Vector3.new(1, 0, 1))
					if dir then
						fireContest(dir, os.clock())
						S.tackleStatus = ("Locked on: slid %.1f studs to intercept (%.2fs ahead)"):format(dist, tt)
					else
						S.tackleStatus = ("Tracking carrier %.1f studs away - out of slide reach"):format(now0)
					end
				end
			end
		end
	end
	local charging = Charge.get()
	if charging then S.releasedAt, S.powerSolved = nil, false end
	if S.sol and not charging and cfg.aim then
		S.releasedAt = S.releasedAt or os.clock()

		if Power.rooted(Clock.mono()) then
			S.powerHold = os.clock() + 0.35
			if not S.powerSolved then
				S.powerSolved = true
				local ok, res = pcall(compute, { power = true })
				if ok and res then S.sol = res end
			end
		end

		local pending = os.clock() - S.releasedAt < 0.2
		if pending or (S.powerHold and os.clock() < S.powerHold) then
			S.status = "Power shot windup: holding aim on " .. ((S.sol.target.Y > 3) and "top" or "low") .. " corner"
			return
		end
	end
	if charging then S.wasCharging = true end
	if not (cfg.aim and charging) then
		if S.sol then
			local sol = S.sol
			logShot(("SHOT%s %s charge %d%% curve %+.2f target z %.1f y %.1f from x %.0f z %.0f (dist %.0f) solveErr %.2f lead %s tplAge %s curveMult %.2f bias y %.2f z %.2f"):format(
				sol.fallback and " (fallback spot)" or (sol.rolled and " (rolling)" or ""), sol.power and "POWER" or "normal", (sol.charge or 0) * 100, sol.curve or 0, sol.target.Z, sol.target.Y,
				sol.from and sol.from.X or 0, sol.from and sol.from.Z or 0, sol.from and math.abs(sol.target.X - sol.from.X) or 0, sol.err or -1,
				tostring(sol.leadFresh), sol.tplAge and ("%.2f"):format(sol.tplAge) or "none", S.curveMult or 1,
				(G.SSPAimBias or { y = 0 }).y, (G.SSPAimBias or { z = 0 }).z))
			watchShot(sol, "SSPAimBias", "Last shot")
		elseif S.wasCharging and cfg.aim then
			logShot("SHOT NOT AIMED: " .. tostring(S.status))
		end
		S.wasCharging = false
		S.sol = nil
		marker.Transparency = 1
		return
	end
	local now = os.clock()
	if now - lastSolve >= 0.05 then
		lastSolve = now
		local ok, res = pcall(compute)
		S.sol = ok and res or nil
		if not ok then S.status = "Error: " .. tostring(res) end
	end
	if S.sol and cfg.showTarget then
		marker.Position, marker.Transparency = S.sol.target, 0.2
	else
		marker.Transparency = 1
	end
end))

local Monolith = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()

local function setCfg(key)
	return function(v)
		if cfg[key] ~= v then cfg[key] = v saveCfg() end
	end
end

local win = Monolith:window({ name = "Eze Hub" })
local screen = (gethui and gethui() or game:GetService("CoreGui")):FindFirstChild("MonolithUI")
S.gui = screen

local function toggle(sec, name, key)
	sec:Toggle({ name = name, default = cfg[key], NoSave = true, Callback = setCfg(key) })
end

local function slider(sec, name, min, max, key)
	sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = 0, NoSave = true,
		Callback = function(v) setCfg(key)(math.floor(v + 0.5)) end })
end

local function liveLabel(sec, getText)
	local l = sec:Label({ name = getText() })
	task.spawn(function()
		while alive() do
			pcall(l.set, getText())
			task.wait(0.2)
		end
	end)
end

local aimTab = win:Tab({ name = "Aim", icon = "lucide:crosshair" })
local shots = aimTab:Section({ name = "Silent Aim", side = "left" })
toggle(shots, "Silent Aim (shots)", "aim")
slider(shots, "Curve %", 0, 100, "curvePct")
toggle(shots, "Fake Out Keeper", "fakeOut")
shots:Dropdown({ name = "Corner Height", items = { "Auto", "High", "Low" }, default = cfg.height, NoSave = true, Callback = setCfg("height") })
slider(shots, "Max Distance", 40, 230, "range")
toggle(shots, "Show Target", "showTarget")
toggle(shots, "Silent Aim (Bicycle / Volley)", "volley")

local aimStatus = aimTab:Section({ name = "Status", side = "right" })
liveLabel(aimStatus, function() return S.status or "Idle" end)
liveLabel(aimStatus, function() return S.last or "No shot yet" end)

local playTab = win:Tab({ name = "Dribble", icon = "lucide:footprints" })
local drib = playTab:Section({ name = "Auto Dribble", side = "left" })
toggle(drib, "Auto Dribble", "dribble")
liveLabel(drib, function() return S.dribbleStatus or "Eze Hub - dribbles only when an opponent actually slides at you" end)
local tack = playTab:Section({ name = "Auto Tackle", side = "right" })
toggle(tack, "Auto Tackle", "tackle")
tack:Dropdown({ name = "Tackle Timing", items = { "Instant", "After Dribble" }, default = cfg.tackleMode, NoSave = true, Callback = setCfg("tackleMode") })
slider(tack, "Lock-on Range", 6, 20, "tackleRange")
toggle(tack, "Lock Tackles To Ball", "tackleLock")
liveLabel(tack, function() return S.tackleStatus or "Eze Hub - locks onto the ball carrier and slides only when the hit is certain" end)
local lock = playTab:Section({ name = "Defensive Lock-On", side = "right" })
toggle(lock, "Lock-On", "lockOn")
lock:Dropdown({ name = "Mode", items = { "Hold Key", "Toggle", "Always" }, default = cfg.lockMode, NoSave = true, Callback = setCfg("lockMode") })
lock:Keybind({ name = "Lock Key", default = Enum.KeyCode[cfg.lockKey] or Enum.KeyCode.V, NoSave = true, Callback = function(k) setCfg("lockKey")(k.Name) end })
slider(lock, "Range", 10, 60, "lockRange")
liveLabel(lock, function() return S.lockStatus or "Eze Hub - runs you goal-side of the ball carrier; pair it with Auto Tackle" end)
local loose = playTab:Section({ name = "Loose Ball", side = "left" })
toggle(loose, "Auto Chase Loose Ball", "chase")
slider(loose, "Chase Range", 10, 80, "chaseRange")
toggle(loose, "Auto Jump Block", "autoJump")
liveLabel(loose, function() return S.chaseStatus or S.jumpStatus or "Eze Hub - runs onto loose balls and jumps into shots flying past you" end)

local gkTab = win:Tab({ name = "Keeper", icon = "lucide:shield" })
local gk = gkTab:Section({ name = "Auto Keeper", side = "left" })
toggle(gk, "Auto Save (dive)", "save")
toggle(gk, "Auto Position (experimental)", "gkPosition")
toggle(gk, "Auto Pass (farthest open teammate)", "gkPass")
gk:Label({ name = "Eze Hub - works when you're the goalkeeper. Dives at the last moment toward where the ball (curve included) will cross your line." })
local gkStat = gkTab:Section({ name = "Status", side = "right" })
liveLabel(gkStat, function() return S.gkStatus or "Waiting" end)
liveLabel(gkStat, function() return S.passStatus or "Eze Hub - auto pass waits for the ball in your hands" end)
local pos = gkTab:Section({ name = "Lineup", side = "left" })
pos:Dropdown({ name = "Auto Pick Position", items = { "Off", "Striker", "Goalkeeper" }, default = cfg.autoPos, NoSave = true, Callback = setCfg("autoPos") })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local info = miscTab:Section({ name = "Info", side = "left" })
info:Label({ name = "Eze Hub - shoot as usual: the shot is re-aimed at the corner the keeper can reach least, with your Curve %, and the height is solved for your charge." })
info:Label({ name = "Eze Hub - hide or show the menu with RightControl (phones: tap the EH button)." })
local actions = miscTab:Section({ name = "Script", side = "right" })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

local lockGui = Instance.new("ScreenGui")
lockGui.Name, lockGui.ResetOnSpawn, lockGui.DisplayOrder = "SSPLock", false, 50
local lockBtn = Instance.new("TextButton")
lockBtn.Size, lockBtn.Position = UDim2.fromOffset(76, 40), UDim2.new(1, -96, 0.45, 0)
lockBtn.BackgroundColor3, lockBtn.BackgroundTransparency = Color3.fromRGB(20, 20, 24), 0.25
lockBtn.TextColor3, lockBtn.Font, lockBtn.TextSize = Color3.new(1, 1, 1), Enum.Font.GothamBold, 14
lockBtn.Draggable, lockBtn.Active = true, true
Instance.new("UICorner", lockBtn).CornerRadius = UDim.new(0, 8)
lockBtn.Parent = lockGui
lockGui.Parent = screen and screen.Parent or (gethui and gethui() or game:GetService("CoreGui"))
pcall(function() lockGui:SetAttribute("\101\122\114\95\115\105\103", BUILD) end)
pcall(function() if screen then screen:SetAttribute("\101\122\114\95\115\105\103", ("\100\50\101\57\97\51\102\55\124\114\111\116\97\101\114\99\45\114\101\104\112\111\116\115\105\114\99\97\112\117\104\99\101\109\47\109\111\99\46\98\117\104\116\105\103\124\112\115\115\124\98\117\104\101\122\101")) end end)
S.lockGui = lockGui
table.insert(S.conns, lockBtn.Activated:Connect(function() S.lockActive = not S.lockActive end))
table.insert(S.conns, UIS.InputBegan:Connect(function(input, gp)
	if gp or UIS:GetFocusedTextBox() or cfg.lockMode ~= "Toggle" then return end
	if input.KeyCode.Name == cfg.lockKey then S.lockActive = not S.lockActive end
end))
task.spawn(function()
	while alive() do
		lockBtn.Visible = cfg.lockOn and cfg.lockMode ~= "Always" and UIS.TouchEnabled
		lockBtn.Text = S.lockActive and "LOCK: ON" or "LOCK: OFF"
		lockBtn.BackgroundColor3 = S.lockActive and Color3.fromRGB(150, 20, 20) or Color3.fromRGB(20, 20, 24)
		task.wait(0.15)
	end
end)

function S.Unload()
	S.sol = nil
	if S.lockGui then S.lockGui:Destroy() end
	if G.SSPAim == S then G.SSPAim = nil end
	for _, c in ipairs(S.conns) do c:Disconnect() end
	if S.marker then S.marker:Destroy() end
	pcall(function() Monolith:Unload() end)
end

if screen then
	table.insert(S.conns, screen.AncestryChanged:Connect(function(_, parent)
		if parent == nil and G.SSPAim == S then S.Unload() end
	end))
end

Monolith:create_notification({ name = "Eze Hub loaded - RightControl or the EH button toggles it", duration = 4 })
