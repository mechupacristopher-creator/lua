local VERSION = "1.9.0"
local CFG_FILE = "pg_hub_cfg.json"

local G = getgenv()
local TOKEN = {}
G.PGHubToken = TOKEN
if G.PGHub and G.PGHub.Unload then pcall(G.PGHub.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end
if G.PGHubToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Stats = game:GetService("Stats")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Remotes = RS:WaitForChild("Aero"):WaitForChild("AeroRemoteServices")
local InputFolder = Remotes.InputService
local function input(new, old)
	return InputFolder:FindFirstChild(new) or InputFolder:WaitForChild(old)
end
local ShootRemote = input("Release", "Shoot")
local SprintRemote = input("Pace", "Sprint")
local DribbleRemote = input("Handle", "Dribble")
local JumpRemote = input("Leap", "Jump")
local GuardRemote = input("Stance", "HoldG")
local MeterSvc = Remotes.MeterService

local cfg = {
	green = false, timingMs = 0, autoCal = true, cal = {}, tops = { Vertical = 1.224 },
	speed = false, speedMult = 1.3, infStamina = false, alwaysSprint = false,
	magnet = false, magnetRange = 25,
	autoShoot = false, shootRange = 25, antiContest = false, openDist = 6,
	dribbleGlide = false, gatherGlide = false, shotGlide = false, glideSpeed = 14, dribbleGlideSpeed = 7,
	ankle = false, ankleRange = 12, loopCombo = false, comboKey = "J",
	comboList = { "Crossover", "BehindBack", "StepBack" }, dribbleLearn = {},
	block = false, blockRange = 15, blockDelay = 170, steal = false, stealRange = 6,
	guard = false, guardHoldG = false, guardGap = 6, guardReach = 100,
	selfLob = false, lobRange = 15,
	fov = false, fovValue = 80, fullbright = false, noPost = false, antiAfk = false,
}
pcall(function()
	for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do
		if type(v) == type(cfg[k]) then cfg[k] = v end
	end
end)
for _, k in ipairs({ "green", "speed", "infStamina", "alwaysSprint", "magnet", "autoShoot", "dribbleGlide", "gatherGlide", "shotGlide", "ankle", "loopCombo", "block", "steal", "guard", "selfLob", "fov", "fullbright", "noPost", "antiAfk" }) do cfg[k] = false end
local function saveCfg() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local S = { conns = {}, status = "Idle", last = "No shot yet", cfg = cfg }
G.PGHub = S
local function alive() return G.PGHub == S end
local function conn(c) table.insert(S.conns, c) return c end

local function myChar() return workspace.Characters:FindFirstChild(LP.Name) end

local CharCtrl
local lastCtrlScan = -5
local function charCtrl()
	if CharCtrl or os.clock() - lastCtrlScan < 5 then return CharCtrl end
	lastCtrlScan = os.clock()
	for _, t in ipairs(getgc(true)) do
		if type(t) == "table" and type(rawget(t, "Get")) == "function" and type(rawget(t, "loadCharacter")) == "function" then
			CharCtrl = t
			break
		end
	end
	return CharCtrl
end

local function A(model, key)
	if not model then return nil end
	if charCtrl() then
		local ok, map = pcall(CharCtrl.Get, CharCtrl)
		local st = ok and map and map[model]
		if st and st.attributes and st.attributes[key] ~= nil then return st.attributes[key] end
	end
	return model:GetAttribute(key)
end

local function hasBall(model)
	local b = A(model, "Basketball")
	return b ~= nil and b ~= false
end

local function charModels()
	if charCtrl() then
		local ok, map = pcall(CharCtrl.Get, CharCtrl)
		if ok and type(map) == "table" then
			local list = {}
			for model in pairs(map) do
				if typeof(model) == "Instance" and model.Parent then list[#list + 1] = model end
			end
			return list
		end
	end
	return workspace.Characters:GetChildren()
end

local pingMs = 60
local pings = {}
local pingSteady = false
task.spawn(function()
	while alive() do
		local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		if ok and v and v > 0 then
			table.insert(pings, v)
			if #pings > 21 then table.remove(pings, 1) end
			local sorted = table.clone(pings)
			table.sort(sorted)
			pingMs = sorted[math.ceil(#sorted / 4)]
			pingSteady = sorted[#sorted] - sorted[1] < 20
		end
		task.wait(0.5)
	end
end)

local DEBUG = G.PGHubDebug == true
local LOG_FILE = "pg_hub_log.txt"
local function dbg(line)
	if not DEBUG then return end
	line = os.date("%H:%M:%S ") .. line
	print("[PGHub] " .. line)
	pcall(appendfile, LOG_FILE, line .. "\n")
end

local shot = nil
local lastShot = nil
local releasing = false

local function release(reason, lead)
	if not shot or shot.released then return end
	shot.released = true
	releasing = true
	ShootRemote:FireServer({ Shoot = false })
	releasing = false
	shot.relT, shot.reason, shot.relLead, shot.relPing = os.clock() - shot.t0, reason, lead, pingMs
end

local function leadMs(key)
	return pingMs - 30 + cfg.timingMs + (cfg.cal[key] or 0)
end

local frameTime = 1 / 60
conn(RunService.Heartbeat:Connect(function(dt) frameTime += (math.min(dt, 0.05) - frameTime) * 0.1 end))

local function check()
	if not shot or shot.released or not shot.step or not cfg.tops[shot.type] then return end
	local lead = math.max(leadMs(shot.key), 0) / 1000
	local due = shot.startC + cfg.tops[shot.type] / shot.step / 60 - lead
	if os.clock() + frameTime / 2 >= due then release("Auto release", lead) end
end

local function canGreen(s)
	return s.type ~= "Vertical" or (tonumber(s.win) or 1) > 0.265
end

local TIMING = { "Very Early", "Early", "Slightly Early", "Good", "Perfect", "Slightly Late", "Late", "Very Late" }
local function logShot(s, timing, contest)
	if not DEBUG then return end
	local samples = {}
	for _, p in ipairs(s.samples) do samples[#samples + 1] = string.format("%.0f:%.3f", p[1] * 1000, p[2]) end
	dbg(string.format("SHOT kind=%s type=%s win=%s result=%s contest=%s%% green=%s | release=%s at %s ms (est lead %s ms, ping %.0f, offset %d) | step=%s | userReleaseBlocked=%d | cal=%d | net=%.0f trip=%s steady=%s%s",
		s.kind, s.type, tostring(s.win), timing and TIMING[timing] or "none", tostring(contest), tostring(s.green),
		tostring(s.reason or "none"), s.relT and string.format("%.0f", s.relT * 1000) or "-",
		s.relLead and string.format("%.0f", s.relLead * 1000) or "-", s.relPing or pingMs, cfg.timingMs,
		s.step and string.format("%.4f", s.step) or "-", s.blocked, cfg.cal[s.key] or 0,
		LP:GetNetworkPing() * 1000, s.trip and string.format("%.0f", s.trip * 1000) or "-", tostring(pingSteady), canGreen(s) and "" or " | no green window"))
	dbg("  samples(ms:offset) " .. table.concat(samples, " "))
end

local function onOffset(char)
	if not shot or shot.released then return end
	local o = char:GetAttribute("meterOffset")
	if typeof(o) ~= "Vector2" then return end
	local now = os.clock()
	if not shot.o0 then shot.o0 = o end
	local mag = (o - shot.o0).Magnitude
	if DEBUG then table.insert(shot.samples, { now - shot.t0, o.Magnitude }) end
	if shot.prev and mag < shot.prev - 1e-3 then
		if shot.steps >= 8 and not cfg.tops[shot.type] then
			cfg.tops[shot.type] = shot.prev
			saveCfg()
		end
		release("Meter peaked (late)")
		return
	end
	if shot.prev and mag == shot.prev then return end
	if shot.prev then table.insert(shot.diffs, mag - shot.prev) end
	shot.prev = mag
	if #shot.diffs < 3 then
		shot.startC = math.min(shot.startC, now - #shot.diffs / 60)
		return
	end
	local sorted = table.clone(shot.diffs)
	table.sort(sorted)
	shot.steps = math.round(mag / sorted[math.ceil(#sorted / 2)])
	shot.step = mag / shot.steps
	shot.startC = math.min(shot.startC, now - shot.steps / 60)
	check()
end

local function watchChar(char)
	conn(char:GetAttributeChangedSignal("meterOffset"):Connect(function() onOffset(char) end))
end

local function onRegister(model, meterType, win)
	if model ~= myChar() or not cfg.green or meterType == "None" then return end
	local action = tostring(A(model, "Action"))
	shot = { t0 = os.clock(), released = false, samples = {}, blocked = 0, steps = 0, diffs = {}, startC = math.huge,
		type = tostring(meterType), key = tostring(meterType) .. "/" .. action, win = win,
		kind = action .. "/" .. tostring(model:GetAttribute("BaseAnimation")) }
	shot.trip = S.pressT and shot.t0 - S.pressT
	S.pressT = nil
	lastShot = shot
	S.status = "Shot in progress"
end

local function onUnregister(model)
	if model ~= myChar() then return end
	shot = nil
	S.status = "Idle"
end

conn(MeterSvc.RegisterPacket.OnClientEvent:Connect(onRegister))
conn(MeterSvc.UnregisterPacket.OnClientEvent:Connect(onUnregister))
conn(MeterSvc.UpdateGreenWindow.OnClientEvent:Connect(function(model, win)
	if lastShot and model == myChar() then lastShot.win = win end
end))
local side = {}
local function learn(key, timing)
	local cur = cfg.cal[key] or 0
	if timing == 5 then
		side[key] = (side[key] or 0) * 0.9
		return
	elseif timing == 4 then
		cur += side[key] or 0
	else
		side[key] = timing > 5 and 1 or -1
		cur += 3 * side[key]
	end
	cfg.cal[key] = math.clamp(cur, -30, 30)
	saveCfg()
end

local IF = Remotes.InterfaceService
local lastGreenT = 0
conn(IF.ShowFeedback.OnClientEvent:Connect(function(model, contest, timing)
	if model ~= myChar() or not lastShot then return end
	local s = lastShot
	lastShot = nil
	timing = tonumber(timing)
	if timing and TIMING[timing] then
		S.last = TIMING[timing] .. (canGreen(s) and "" or " (no green window)")
		if cfg.autoCal and pingSteady and s.relLead and canGreen(s) then learn(s.key, timing) end
	end
	task.delay(0.4, function()
		s.green = os.clock() - lastGreenT < 1
		logShot(s, timing, contest and math.round(tonumber(contest) or 0))
	end)
end))
conn(IF.RunGreenEffect.OnClientEvent:Connect(function(model)
	if model == LP.Name or model == myChar() or model == LP then lastGreenT = os.clock() end
end))
dbg("---- loaded v" .. VERSION .. " ping " .. math.floor(pingMs) .. " offset " .. cfg.timingMs)
if myChar() then watchChar(myChar()) end
conn(workspace.Characters.ChildAdded:Connect(function(c) if c.Name == LP.Name then watchChar(c) end end))

task.spawn(function()
	while alive() do
		check()
		task.wait()
	end
end)

if not G.PGHubNC then
	G.PGHubNC = true
	local old
	old = hookmetamethod(game, "__namecall", function(self, ...)
		local H = getgenv().PGHub
		if H and H.onNamecall and not checkcaller() and getnamecallmethod() == "FireServer" and H.onNamecall(self, ...) then return end
		return old(self, ...)
	end)
end
local IS = Remotes.InputService
local sprintHeld = false
S.onNamecall = function(self, a)
	if self == SprintRemote then
		sprintHeld = a == true
	elseif self == ShootRemote and type(a) == "table" and a.Shoot then
		S.pressT = os.clock()
	elseif self == ShootRemote and type(a) == "table" and a.Shoot == false and not a.Input
		and cfg.green and S.pressT and os.clock() - S.pressT < 1 and S.haveBall then
		local press = S.pressT
		task.delay(1, function()
			if S.pressT == press then
				S.pressT = nil
				ShootRemote:FireServer({ Shoot = false })
			end
		end)
		return true
	elseif self == ShootRemote and type(a) == "table" and a.Shoot == false
		and cfg.green and shot ~= nil and not shot.released and not releasing then
		shot.blocked += 1
		return true
	end
	return false
end

local Proxy = workspace:WaitForChild("ProxyCharacter")
local MoveRemote = IS.MoveDirection
local Camera = workspace.CurrentCamera
local controls
pcall(function() controls = require(LP.PlayerScripts:WaitForChild("PlayerModule")):GetControls() end)
if setthreadidentity then pcall(setthreadidentity, 8) end

local origGMV, ownGMV
if controls then
	ownGMV = rawget(controls, "GetMoveVector")
	origGMV = controls.GetMoveVector
	controls.GetMoveVector = function(self, ...)
		local real = origGMV(self, ...)
		local H = G.PGHub
		if real.Magnitude > 0.05 or not H or not H.guardMove then return real end
		return H.guardMove
	end
end

local function moveInput()
	local mv = origGMV and origGMV(controls) or Vector3.zero
	if mv.Magnitude < 0.1 then return nil end
	local look = Camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local right = Camera.CFrame.RightVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then return nil end
	local d = right.Unit * mv.X + look.Unit * -mv.Z
	return d.Magnitude > 0.01 and d.Unit or nil
end

local GLIDE = { Dribbling = "dribbleGlide", Gathering = "gatherGlide", Shooting = "shotGlide" }
local rush = nil
conn(RunService.Stepped:Connect(function()
	S.guardMove = nil
	local bv = Proxy:FindFirstChild("MovementVelocity")
	if not bv then return end
	if rush then
		if os.clock() > rush.untilT then
			rush = nil
			MoveRemote:FireServer(Vector3.zero)
		else
			bv.Velocity = rush.dir * 18
			return
		end
	end
	local char = myChar()
	if not char then return end
	local glideKey = GLIDE[A(char, "Action") or ""]
	if glideKey and cfg[glideKey] then
		local d = moveInput()
		if d then
			bv.MaxForce = Vector3.new(1e5, 0, 1e5)
			bv.Velocity = d * (glideKey == "dribbleGlide" and cfg.dribbleGlideSpeed or cfg.glideSpeed)
		end
		return
	end
	if not char:GetAttribute("CanMove") then return end
	local ws = math.min(char:GetAttribute("WalkSpeed") or 14, 17)
	local gTarget, gHandler, gVel, gGap, gRecover
	if S.computeGuard then gTarget, gHandler, gVel, gGap, gRecover = S.computeGuard() end
	S.guardTarget = gTarget
	S.guardRecover = gRecover
	if S.guardSprinting and (not gTarget or moveInput()) then
		S.guardSprinting = false
		if not sprintHeld and not cfg.alwaysSprint then SprintRemote:FireServer(false) end
	end
	if gTarget and not moveInput() then
		local off = (gTarget - Proxy.Position) * Vector3.new(1, 0, 1)
		local dist = off.Magnitude
		local look = Camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		local right = Camera.CFrame.RightVector * Vector3.new(1, 0, 1)
		local hp = gHandler.HumanoidRootPart.Position
		local fromHandler = (Proxy.Position - hp) * Vector3.new(1, 0, 1)
		local dir, mag
		if not gRecover and fromHandler.Magnitude < (gGap or cfg.guardGap) * 0.7 then
			local back = (gTarget - hp) * Vector3.new(1, 0, 1)
			if back.Magnitude > 0.1 then dir, mag = back.Unit, 1 end
		elseif dist > 1.2 then
			dir, mag = off.Unit, math.clamp(dist / 3, 0.35, 1)
		end
		if dir and look.Magnitude > 0.01 then
			S.guardMove = Vector3.new(dir:Dot(right.Unit), 0, -dir:Dot(look.Unit)) * mag
		else
			S.guardMove = Vector3.zero
		end
		local wantSprint = dist > 5 or gRecover
		if os.clock() - (S.guardSprintT or 0) > 0.3 then
			if wantSprint and not S.guardSprinting then
				S.guardSprintT, S.guardSprinting = os.clock(), true
				SprintRemote:FireServer(true)
			elseif not wantSprint and dist < 2 and S.guardSprinting then
				S.guardSprintT, S.guardSprinting = os.clock(), false
				if not sprintHeld and not cfg.alwaysSprint then SprintRemote:FireServer(false) end
			end
		end
		if dist > 8 and os.clock() - (S.guardLogT or 0) > 1 then
			S.guardLogT = os.clock()
			dbg(string.format("GUARD %s (%s) %.1f studs from spot%s", gHandler.Name, tostring(A(gHandler, "Action")), dist, gRecover and " RECOVER to rim" or ""))
		end
	end
	local mult = cfg.speed and cfg.speedMult or 1
	if cfg.infStamina and (sprintHeld or cfg.alwaysSprint) and (char:GetAttribute("Stamina") or 100) <= 0.25 and ws > 0 then
		mult *= (ws + 3.35) / ws
	end
	if mult == 1 then return end
	local v = bv.Velocity
	local flat = Vector3.new(v.X, 0, v.Z) * mult
	if flat.Magnitude > 27 then flat = flat.Unit * 27 end
	bv.Velocity = flat + Vector3.new(0, v.Y, 0)
end))

local function looseBall(pos)
	local best, bd = nil, cfg.magnetRange
	for _, b in ipairs(workspace.Basketballs:GetChildren()) do
		if b:IsA("BasePart") and b:GetAttribute("Active") and not b:GetAttribute("MidShot") then
			local d = ((b.Position - pos) * Vector3.new(1, 0, 1)).Magnitude
			if d < bd then best, bd = b, d end
		end
	end
	return best
end

task.spawn(function()
	while alive() do
		local char = myChar()
		if cfg.magnet and not rush and char and not hasBall(char) and (A(char, "Action") or "") == "" then
			local b = looseBall(Proxy.Position)
			if b then
				local ballFlat = Vector3.new(b.Position.X, Proxy.Position.Y, b.Position.Z)
				local away = (Proxy.Position - ballFlat) * Vector3.new(1, 0, 1)
				local dir = away.Magnitude > 0.1 and -away.Unit or Proxy.CFrame.LookVector
				local start = ballFlat - dir * 3
				Proxy.CFrame = CFrame.new(start, start + dir)
				local bp = Proxy:FindFirstChild("BodyPosition")
				if bp then bp.Position = start end
				MoveRemote:FireServer(dir)
				rush = { dir = dir, untilT = os.clock() + 0.35 }
				dbg("MAGNET -> ball " .. tostring(b:GetAttribute("ID")) .. " dist " .. math.floor(away.Magnitude))
			end
		end
		task.wait(0.4)
	end
end)

local DribbleCfg
pcall(function() DribbleCfg = require(RS.Aero.Shared.Config.Game.Dribbling) end)
if setthreadidentity then pcall(setthreadidentity, 8) end
local DribbleIdx = {}
if DribbleCfg and type(DribbleCfg.Moves) == "table" then
	for _, cats in pairs(DribbleCfg.Moves) do
		for cat, pk in pairs(cats) do
			if type(pk) == "table" then
				for name, dirs in pairs(pk) do
					if type(dirs) == "table" then
						DribbleIdx[name] = DribbleIdx[name] or {}
						DribbleIdx[name][cat] = dirs
					end
				end
			end
		end
	end
end

local function moveProfile(model)
	local pkg = A(model, "LastDribblePackage")
	local e = pkg and DribbleIdx[pkg]
	if not e then return nil end
	local dirs = (A(model, "LastDribbleEscape") and e.Escape) or e.Standing or e.Escape
	if not dirs then return nil end
	local d = dirs[A(model, "LastDribbleDirection") or ""] or dirs.Idle
	if not d then for _, v in pairs(dirs) do d = v break end end
	if not d or type(d.Velocity) ~= "table" then return nil end
	local total = 0
	for _, st in ipairs(d.Velocity) do total += st.deltaTime or 0 end
	return d.Velocity, pkg, total
end

local function moveDisp(steps, look, fromT, sign, scale)
	local disp, t = Vector3.zero, 0
	for _, st in ipairs(steps) do
		local dt = st.deltaTime or 0
		local a, b = math.max(t, fromT), t + dt
		if b > a then
			local dir = CFrame.Angles(0, math.rad((st.VelocityAngle or 0) * sign), 0):VectorToWorldSpace(look)
			disp += dir * (st.Velocity or 0) * (b - a) * scale
		end
		t += dt
	end
	return disp
end

local dribState = setmetatable({}, { __mode = "k" })
local function dribblePrediction(model, hp)
	local act = A(model, "Action")
	local st = dribState[model]
	local now = os.clock()
	if act == "Dribbling" and (not st or st.lastAct ~= "Dribbling") then
		local steps, pkg, total = moveProfile(model)
		if steps then
			local look = model.HumanoidRootPart.CFrame.LookVector * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.01 then
				st = { steps = steps, pkg = pkg, total = total, t0 = now, pos0 = hp, look = look.Unit, hand = tostring(A(model, "Hand")) }
				dribState[model] = st
			end
		end
	end
	if st then
		st.lastAct = act
		local key = st.pkg and (st.pkg .. ":" .. st.hand)
		local learn = key and cfg.dribbleLearn[key] or {}
		local el = now - (st.t0 or now)
		if st.steps and el < st.total then
			return hp + moveDisp(st.steps, st.look, el, learn.sign or 1, learn.scale or 1)
		end
		if st.steps and not st.learned and el >= st.total + 0.15 then
			st.learned = true
			local actual = (hp - st.pos0) * Vector3.new(1, 0, 1)
			local pPlus = moveDisp(st.steps, st.look, 0, 1, 1)
			local pMinus = moveDisp(st.steps, st.look, 0, -1, 1)
			if actual.Magnitude > 1 and (pPlus - pMinus).Magnitude > 1 then
				local sign = (actual - pPlus).Magnitude <= (actual - pMinus).Magnitude and 1 or -1
				local pred = sign == 1 and pPlus or pMinus
				local ratio = pred.Magnitude > 0.5 and math.clamp(actual.Magnitude / pred.Magnitude, 0.3, 3) or 1
				local old = cfg.dribbleLearn[key] or {}
				cfg.dribbleLearn[key] = { sign = sign, scale = old.scale and (old.scale * 0.7 + ratio * 0.3) or ratio, n = (old.n or 0) + 1 }
				saveCfg()
				dbg(string.format("LEARN %s -> sign %d, scale %.2f (moved %.1f studs, predicted %.1f)", key, sign, cfg.dribbleLearn[key].scale, actual.Magnitude, pred.Magnitude))
			end
			st.steps = nil
		end
	end
	return nil
end

local MOVES = { "Crossover", "Hesitation", "BehindBack", "DoubleBehindBack", "DoubleCrossover", "Tween", "Spin", "HalfSpin", "StepBack", "SnatchBack", "Breakdown", "Combo", "SwitchHand" }

local function inputFor(move, hand)
	if move == "SwitchHand" then return "H" end
	if not DribbleCfg then return nil end
	local best
	for input, map in pairs(DribbleCfg.Input) do
		if type(map) == "table" and map[hand] == move and (not best or #input < #best) then best = input end
	end
	return best
end

local function doMove(move)
	local char = myChar()
	if not char then return false end
	local input = inputFor(move, char:GetAttribute("Hand") or "R")
	if not input then return false end
	DribbleRemote:FireServer(input, sprintHeld, moveInput() or Vector3.zero)
	return true
end

local function waitIdle(timeout)
	local t0 = os.clock()
	while os.clock() - t0 < timeout do
		local me = myChar()
		if not me or (A(me, "Action") or "") == "" then return true end
		task.wait()
	end
	return false
end

local comboRunning = false
local function playCombo()
	if comboRunning then return end
	comboRunning = true
	task.spawn(function()
		repeat
			for _, m in ipairs(cfg.comboList) do
				if not waitIdle(2) then break end
				local char = myChar()
				if not alive() or not char or not hasBall(char) then break end
				doMove(m)
				dbg("COMBO " .. m)
				local t0 = os.clock()
				repeat task.wait() until os.clock() - t0 > 0.6 or (A(char, "Action") or "") ~= ""
			end
		until not (cfg.loopCombo and alive() and myChar() and hasBall(myChar()))
		comboRunning = false
	end)
end
S.playCombo = playCombo

local function others()
	local me = myChar()
	local myTeam = me and A(me, "Team") or 0
	local playing = me and A(me, "InGame")
	local list = {}
	for _, c in ipairs(charModels()) do
		if c ~= me and c.Name ~= "InvisCharacter" and c:FindFirstChild("HumanoidRootPart") then
			local t = A(c, "Team")
			local sameGame = not playing or (A(c, "InGame") and A(c, "CourtNumber") == A(me, "CourtNumber"))
			if sameGame and (myTeam == 0 or t ~= myTeam) then list[#list + 1] = c end
		end
	end
	return list
end

local function flatDist(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude end

local function nearestOpp(pos)
	local best, bd = nil, math.huge
	for _, c in ipairs(others()) do
		local d = flatDist(c.HumanoidRootPart.Position, pos)
		if d < bd then best, bd = c, d end
	end
	return best, bd
end

local function nearestGoal(pos)
	local best, bd = nil, math.huge
	for _, h in ipairs(workspace.Hoops:GetChildren()) do
		local g = h:FindFirstChild("Goal")
		if g then
			local d = flatDist(g.Position, pos)
			if d < bd then best, bd = g, d end
		end
	end
	return best, bd
end

local function goalOf(model, pos)
	local g = A(model, "Goal")
	if typeof(g) == "Instance" and g:IsA("BasePart") and g.Parent then
		return g, flatDist(g.Position, pos)
	end
	return nearestGoal(pos)
end

local lastShootT, lastAnkleT, lastStealT = 0, 0, 0
local blockedShots = setmetatable({}, { __mode = "k" })
local fakeLogged = setmetatable({}, { __mode = "k" })
local meterSeen = setmetatable({}, { __mode = "k" })
conn(MeterSvc.RegisterPacket.OnClientEvent:Connect(function(model) if typeof(model) == "Instance" then meterSeen[model] = os.clock() end end))
conn(Remotes.GameplayService.Meter.OnClientEvent:Connect(function(on, model) if on and typeof(model) == "Instance" then meterSeen[model] = os.clock() end end))
task.spawn(function()
	while alive() do
		local me = myChar()
		local now = os.clock()
		if me then
			local pos = Proxy.Position
			local action = A(me, "Action") or ""
			local iHave = hasBall(me)
			S.haveBall = iHave
			if iHave and action == "" then
				local opp, od = nearestOpp(pos)
				if cfg.autoShoot and now - lastShootT > 1.5 then
					local _, gd = goalOf(me, pos)
					if gd <= cfg.shootRange and (not cfg.antiContest or od >= cfg.openDist) then
						lastShootT = now
						ShootRemote:FireServer({ Shoot = true, Input = "E" })
						if not cfg.green then task.delay(0.36, function() ShootRemote:FireServer({ Shoot = false }) end) end
						dbg(string.format("AUTOSHOOT goal %.1f studs, nearest opp %.1f", gd, od))
					end
				end
				if cfg.ankle and opp and od <= cfg.ankleRange and now - lastAnkleT > 1.2 and not comboRunning then
					lastAnkleT = now
					local pick = ({ "Crossover", "Spin", "BehindBack", "StepBack" })[math.random(1, 4)]
					doMove(pick)
					dbg("ANKLE " .. pick .. " vs " .. opp.Name .. string.format(" %.1f studs", od))
				end
			elseif not iHave then
				for _, c in ipairs(others()) do
					local d = flatDist(c.HumanoidRootPart.Position, pos)
					local ca = A(c, "Action") or ""
					if cfg.block and (ca == "Shooting" or ca == "Dunking" or ca == "ClutchShot") and d <= cfg.blockRange then
						local shotAt = meterSeen[c]
						local real = ca == "Dunking" or (shotAt and now - shotAt < 1.5) or A(c, "InAir") == true
						local key = tostring(A(c, "ShotStartTime") or shotAt or ca)
						if real and blockedShots[c] ~= key then
							blockedShots[c] = key
							task.delay(cfg.blockDelay / 1000, function()
								ShootRemote:FireServer({ Shoot = true, Input = "E", UseSpace = true })
								JumpRemote:FireServer()
								task.delay(0.2, function() ShootRemote:FireServer({ Shoot = false }) end)
							end)
							dbg(string.format("BLOCK %s %.1f studs (%s, meter=%s, inAir=%s)", c.Name, d, ca, tostring(shotAt ~= nil), tostring(A(c, "InAir"))))
						elseif not real and fakeLogged[c] ~= key then
							fakeLogged[c] = key
							dbg(string.format("FAKE ignored %s (%s, no meter, not in air)", c.Name, ca))
						end
					end
					if cfg.steal and hasBall(c) and d <= cfg.stealRange and now - lastStealT > 1 then
						lastStealT = now
						IS.Steal:FireServer()
						dbg("STEAL " .. c.Name .. string.format(" %.1f studs", d))
					end
				end
			end
		end
		task.wait(0.05)
	end
end)

local holdingG = false
local function setHoldG(on)
	if holdingG == on then return end
	holdingG = on
	GuardRemote:FireServer({ HoldingG = on })
end

local guardPrev = setmetatable({}, { __mode = "k" })
function S.computeGuard()
	local me = myChar()
	if not cfg.guard or not me or hasBall(me) then return nil end
	local pos = Proxy.Position
	local best, bd = nil, cfg.guardReach
	for _, c in ipairs(others()) do
		if hasBall(c) then
			local d = flatDist(c.HumanoidRootPart.Position, pos)
			if d < bd then best, bd = c, d end
		end
	end
	if not best then return nil end
	local now = os.clock()
	local hp = best.HumanoidRootPart.Position
	local prev = guardPrev[best]
	local vel = Vector3.zero
	if prev and now > prev.t then vel = ((hp - prev.pos) / (now - prev.t)) * Vector3.new(1, 0, 1) end
	if vel.Magnitude > 25 then vel = vel.Unit * 25 end
	if prev and now - prev.t < 0.02 then
		vel = prev.vel
	else
		vel = prev and prev.vel:Lerp(vel, 0.35) or vel
		guardPrev[best] = { t = now, pos = hp, vel = vel }
	end
	local speed = vel.Magnitude
	local moveEnd = dribblePrediction(best, hp)
	local lead = pingMs / 2000 + math.min(0.12 + speed * 0.01, 0.35)
	local predicted = moveEnd or (hp + vel * lead)
	local goal = goalOf(best, predicted)
	if not goal then return nil end
	local toGoal = (goal.Position - predicted) * Vector3.new(1, 0, 1)
	if toGoal.Magnitude < 0.1 then return nil end
	local drive = vel:Dot(toGoal.Unit)
	local gap = math.max(cfg.guardGap, math.min(toGoal.Magnitude * 0.25, 12)) + math.clamp(drive * 0.25, 0, 4)
	if speed < 3 and toGoal.Magnitude < 30 then gap = cfg.guardGap * 0.75 end
	local fromHandler = (pos - hp) * Vector3.new(1, 0, 1)
	local behind = fromHandler.Magnitude > 0.5 and fromHandler.Unit:Dot(toGoal.Unit) < 0.5
	if behind and drive > 4 then
		local rim = goal.Position + ((hp - goal.Position) * Vector3.new(1, 0, 1)).Unit * 4
		return Vector3.new(rim.X, pos.Y, rim.Z), best, vel, gap, true
	end
	local target = Vector3.new(predicted.X, pos.Y, predicted.Z) + toGoal.Unit * math.min(gap, toGoal.Magnitude)
	return target, best, vel, gap, false
end

task.spawn(function()
	while alive() do
		if cfg.guard and cfg.guardHoldG then
			local t = S.guardTarget
			local near = t and ((t - Proxy.Position) * Vector3.new(1, 0, 1)).Magnitude < 2.5 and not S.guardRecover
			setHoldG(near == true)
		elseif holdingG then
			setHoldG(false)
		end
		task.wait(0.05)
	end
end)

local lastLobT = 0
task.spawn(function()
	while alive() do
		local me = myChar()
		if cfg.selfLob and me and hasBall(me) and (A(me, "Action") or "") == "" and os.clock() - lastLobT > 2 then
			local g, gd = goalOf(me, Proxy.Position)
			local d = moveInput()
			if g and gd <= cfg.lobRange and gd > 4 and d and d:Dot(((g.Position - Proxy.Position) * Vector3.new(1, 0, 1)).Unit) > 0.6 then
				lastLobT = os.clock()
				IS.Clutch:FireServer(true)
				IS.Pass:FireServer({ Player = LP.Name, PassType = 4 })
				dbg(string.format("SELFLOB goal %.1f studs", gd))
			end
		end
		task.wait(0.05)
	end
end)

local lastSprintT = 0
task.spawn(function()
	while alive() do
		local me = myChar()
		if cfg.alwaysSprint and me and not me:GetAttribute("Sprinting") and moveInput() and os.clock() - lastSprintT > 0.5 then
			lastSprintT = os.clock()
			SprintRemote:FireServer(true)
		end
		task.wait(0.1)
	end
end)

local Lighting = game:GetService("Lighting")
local lightBackup, postBackup = nil, {}
local function applyLighting()
	if cfg.fullbright then
		if not lightBackup then
			lightBackup = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient }
		end
		Lighting.Brightness, Lighting.ClockTime, Lighting.FogEnd, Lighting.GlobalShadows, Lighting.Ambient = 2, 14, 1e5, false, Color3.new(1, 1, 1)
	elseif lightBackup then
		for k, v in pairs(lightBackup) do Lighting[k] = v end
		lightBackup = nil
	end
	for _, e in ipairs(Lighting:GetDescendants()) do
		if e:IsA("PostEffect") or e:IsA("Atmosphere") then
			if cfg.noPost then
				if postBackup[e] == nil and e:IsA("PostEffect") then postBackup[e] = e.Enabled e.Enabled = false end
			elseif postBackup[e] ~= nil then
				e.Enabled = postBackup[e]
				postBackup[e] = nil
			end
		end
	end
end
S.applyLighting = applyLighting

local defaultFov = Camera.FieldOfView
conn(RunService.RenderStepped:Connect(function()
	if cfg.fov then Camera.FieldOfView = cfg.fovValue end
	if cfg.fullbright then Lighting.ClockTime = 14 end
end))

local VirtualUser = game:GetService("VirtualUser")
conn(LP.Idled:Connect(function()
	if not cfg.antiAfk then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end))

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key)
	return function(v) if cfg[key] ~= v then cfg[key] = v saveCfg() end end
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

local win = Library:window({ name = "Eze Hub" })

local shootTab = win:Tab({ name = "Shooting", icon = "lucide:crosshair" })
local ag = shootTab:Section({ name = "Auto Green", side = "left" })
S.greenToggle = ag:Toggle({ name = "Auto Green", default = false, Callback = setCfg("green") })
ag:Slider({ name = "Timing Offset (ms)", min = -80, max = 80, default = cfg.timingMs, decimals = 0,
	Callback = function(v) setCfg("timingMs")(math.floor(v + 0.5)) end })
ag:Label({ name = "Hold or tap E. Late? Raise the offset. Early? Lower it." })
local cal = shootTab:Section({ name = "Auto Calibrate", side = "left" })
cal:Toggle({ name = "Auto Calibrate", default = cfg.autoCal, Callback = setCfg("autoCal") })
cal:Label({ name = "Learns from Early / Late results. Shots the game gives no green window are skipped." })
cal:Button({ name = "Reset Timing", Callback = function()
	cfg.cal, cfg.tops = {}, { Vertical = 1.224 }
	table.clear(side)
	saveCfg()
	Library:create_notification({ name = "Timing reset", duration = 2 })
end })
local st = shootTab:Section({ name = "Status", side = "right" })
liveLabel(st, function() return S.status end)
liveLabel(st, function() return "Last shot: " .. S.last end)
liveLabel(st, function() return string.format("Ping %.0f ms - going %.0f ms early", pingMs, math.max(leadMs("Vertical/Shooting"), 0)) end)

local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function slider(sec, name, min, max, key, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = setCfg(key) })
end

local as = shootTab:Section({ name = "Auto Shoot", side = "right" })
toggle(as, "Auto Shoot", "autoShoot")
slider(as, "Range (studs)", 5, 40, "shootRange")
toggle(as, "Anti Contest", "antiContest")
slider(as, "Min Open Space (studs)", 2, 15, "openDist")
local sg = shootTab:Section({ name = "Shot Glide", side = "right" })
local sl = shootTab:Section({ name = "Auto Self Lob", side = "left" })
toggle(sl, "Auto Self Lob", "selfLob")
slider(sl, "Lob Range (studs)", 6, 25, "lobRange")
sl:Label({ name = "Throws yourself a lob when you drive at the rim. Jump to catch and dunk." })
toggle(sg, "Shot Glide", "shotGlide")
toggle(sg, "Gather Glide", "gatherGlide")
slider(sg, "Glide Speed", 4, 20, "glideSpeed")

local dribTab = win:Tab({ name = "Dribbling", icon = "lucide:footprints" })
local dg = dribTab:Section({ name = "Dribble", side = "left" })
toggle(dg, "Dribble Glide", "dribbleGlide")
slider(dg, "Dribble Glide Speed", 2, 14, "dribbleGlideSpeed")
toggle(dg, "Auto Ankle Breaker", "ankle")
slider(dg, "Ankle Range (studs)", 4, 20, "ankleRange")
local cb = dribTab:Section({ name = "Combos", side = "right" })
local pickMove = MOVES[1]
cb:Dropdown({ name = "Move", items = MOVES, default = pickMove, Callback = function(v) pickMove = v end })
cb:Button({ name = "Add Move", Callback = function()
	table.insert(cfg.comboList, pickMove)
	saveCfg()
end })
cb:Button({ name = "Remove Last", Callback = function()
	table.remove(cfg.comboList)
	saveCfg()
end })
cb:Button({ name = "Clear Combo", Callback = function()
	cfg.comboList = {}
	saveCfg()
end })
liveLabel(cb, function()
	return #cfg.comboList > 0 and ("Combo: " .. table.concat(cfg.comboList, " > ")) or "Combo: add moves above"
end)
cb:Button({ name = "Play Combo", Callback = playCombo })
cb:Keybind({ name = "Combo Key", default = Enum.KeyCode[cfg.comboKey] or Enum.KeyCode.J, Callback = function(k) setCfg("comboKey")(k.Name) end })
toggle(cb, "Loop Combo", "loopCombo")
conn(game:GetService("UserInputService").InputBegan:Connect(function(input, gpe)
	if not gpe and input.KeyCode.Name == (cfg.comboKey) then playCombo() end
end))

local defTab = win:Tab({ name = "Defense", icon = "lucide:shield" })
local bk = defTab:Section({ name = "Auto Block", side = "left" })
toggle(bk, "Auto Block", "block")
slider(bk, "Range (studs)", 5, 25, "blockRange")
slider(bk, "Block Delay (ms)", 0, 500, "blockDelay")
local stl = defTab:Section({ name = "Steal & Rebound", side = "right" })
toggle(stl, "Auto Steal", "steal")
slider(stl, "Steal Range (studs)", 3, 12, "stealRange")
local gd = defTab:Section({ name = "Auto Guard", side = "left" })
toggle(gd, "Auto Guard", "guard")
toggle(gd, "Auto Hold G", "guardHoldG")
slider(gd, "Gap (studs)", 3, 12, "guardGap")
slider(gd, "Guard Range (studs)", 10, 120, "guardReach")
gd:Label({ name = "Plays defense for you on the whole court: walks and sprints your player like the keyboard would, staying between the ball handler and the hoop and predicting their moves. Press any movement key to take over. Pair with Auto Block: fakes are ignored." })
toggle(stl, "Auto Rebound", "magnet")
slider(stl, "Rebound Range (studs)", 5, 80, "magnetRange")

local plTab = win:Tab({ name = "Player", icon = "lucide:user" })
local mv = plTab:Section({ name = "Movement", side = "left" })
toggle(mv, "Speed Boost", "speed")
slider(mv, "Multiplier", 1, 2, "speedMult", 2)
toggle(mv, "Infinite Stamina", "infStamina")
toggle(mv, "Always Sprint", "alwaysSprint")
local cam = plTab:Section({ name = "Camera & World", side = "right" })
toggle(cam, "Custom FOV", "fov")
slider(cam, "Field of View", 40, 120, "fovValue")
cam:Toggle({ name = "Fullbright", default = false, Callback = function(v) setCfg("fullbright")(v) applyLighting() end })
cam:Toggle({ name = "Remove Post Effects", default = false, Callback = function(v) setCfg("noPost")(v) applyLighting() end })
toggle(cam, "Anti AFK", "antiAfk")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local actions = miscTab:Section({ name = "Script", side = "left" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	if G.PGHub == S then G.PGHub = nil end
	if controls then rawset(controls, "GetMoveVector", ownGMV) end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	cfg.fullbright, cfg.noPost = false, false
	pcall(setHoldG, false)
	if S.guardSprinting then pcall(function() SprintRemote:FireServer(false) end) end
	pcall(applyLighting)
	Camera.FieldOfView = defaultFov
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
