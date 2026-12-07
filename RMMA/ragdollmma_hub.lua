local VERSION = "1.0.0"
local URL = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/RMMA/ragdollmma_hub.lua"

local G = getgenv()
local TOKEN = {}
G.EzeRMMAToken = TOKEN
if G.EzeRMMA and G.EzeRMMA.Unload then pcall(G.EzeRMMA.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CS = game:GetService("CollectionService")
local Http = game:GetService("HttpService")
local LP = Players.LocalPlayer

local function req(m)
	local ok, r = pcall(require, m)
	pcall(setthreadidentity, 8)
	return ok and r or nil
end

local Combat = RS:WaitForChild("Combat")
local Remotes = Combat:WaitForChild("Remotes")
local CC = req(Combat:WaitForChild("CombatConfig"))
local TI = req(LP:WaitForChild("PlayerScripts"):WaitForChild("TouchInput"))
if not CC then
	warn("[Eze Hub] Technical Ragdoll MMA modules not found")
	return
end

local R = {
	strike = Remotes:WaitForChild("Strike"),
	aiStruck = Remotes:WaitForChild("AIStruck"),
	move = Remotes:WaitForChild("Move"),
	getUp = Remotes:WaitForChild("GetUp"),
}

if not G.EzeRMMABase then
	local base = {}
	for name, def in pairs(CC.Moves) do base[name] = def.HitRadius or false end
	G.EzeRMMABase = base
end
local BASE = G.EzeRMMABase

local CFG_FILE = "eze_ragdollmma.json"
local cfg = {
	reach = false, reachAdd = 0.6,
	power = false,
	autoDefense = false, defMode = "Smart", blockRange = 10, blockLow = true,
	autoCounter = false,
	autoFight = false, fightRange = 4.5, minStamina = 30, approach = true, autoLock = true,
	autoGrab = false,
	aiGod = false,
	autoGetUp = false,
	esp = false, espInfo = true,
}
pcall(function()
	if isfile and isfile(CFG_FILE) then
		for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do
			if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end)
local function save()
	pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end)
end

local S = { conns = {}, cfg = cfg, stats = { power = 0, aiDropped = 0, blocks = 0, slips = 0, threats = 0, counters = 0, strikes = 0, grabs = 0, getUps = 0 } }
G.EzeRMMA = S
local function alive() return G.EzeRMMA == S and G.EzeRMMAToken == TOKEN end
local function conn(c) table.insert(S.conns, c) return c end

local function myChar() return LP.Character end
local function rootOf(m) return m and m:FindFirstChild("HumanoidRootPart") end
local function stateOf(m) return m and m:GetAttribute("FightState") or "Active" end

local function applyReach()
	local add = cfg.reach and cfg.reachAdd or 0
	for name, def in pairs(CC.Moves) do
		local b = BASE[name]
		if b == nil then b = def.HitRadius or false BASE[name] = b end
		local base = b or 0
		if add > 0 then def.HitRadius = base + add else def.HitRadius = b or nil end
	end
end

local function boostStrike(args)
	local def = CC.Moves[args[1]]
	if not def or type(args[4]) ~= "number" then return false end
	local full = (def.FullSpeed or 20) * CC.Impact.Most
	args[4] = math.max(args[4], math.min(full, CC.MaxImpactSpeed or 80))
	if type(args[6]) == "number" then args[6] = math.max(args[6], 1) end
	return true
end

S.outgoing = function(remote, ...)
	if remote == R.aiStruck then
		if cfg.aiGod then
			S.stats.aiDropped += 1
			return "drop"
		end
	elseif remote == R.strike then
		if cfg.power then
			local args = table.pack(...)
			if boostStrike(args) then
				S.stats.power += 1
				return "args", args
			end
		end
	end
end

if not G.EzeRMMANC and hookmetamethod then
	G.EzeRMMANC = true
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if not checkcaller() then
			local s = G.EzeRMMA
			if s and getnamecallmethod() == "FireServer" then
				local ok, act, a = pcall(s.outgoing, self, ...)
				if ok and act == "drop" then return nil end
				if ok and act == "args" then return old(self, table.unpack(a, 1, a.n)) end
			end
		end
		return old(self, ...)
	end))
end

local FA = req(Combat:WaitForChild("FighterAnim"))
local K = Enum.KeyCode
local BLOCK_KEY, LOW_KEY = K.Space, K.LeftShift
local MOVE_KEYS = {
	Jab = K.ButtonL2, Cross = K.ButtonR2, LeftSwing = K.ButtonL1, RightSwing = K.ButtonR1,
	LeftUppercut = K.Z, RightUppercut = K.C, RearRound = K.F, LeadRound = K.V,
}
local COMBOS = {
	{ "Jab", "Cross" },
	{ "Jab", "Cross", "LeftSwing" },
	{ "Jab", "RightUppercut", "LeftSwing" },
	{ "Cross", "LeftSwing", "RightSwing" },
	{ "Jab", "Cross", "LeftSwing", "RightSwing" },
	{ "Jab", "Cross", "RearRound" },
	{ "LeftSwing", "RightUppercut", "LeftSwing" },
	{ "Jab", { "Cross", true }, "LeftSwing" },
}
local COUNTERS = {
	{ "Cross", "LeftSwing" },
	{ "RightSwing", "LeftUppercut" },
	{ "Cross", "LeftSwing", "RightSwing" },
}

local held = {}
local function hold(key, on)
	if not TI or not TI.hold then return end
	if on and not held[key] then held[key] = true pcall(TI.hold, key, "eze")
	elseif not on and held[key] then held[key] = nil pcall(TI.let, key, "eze") end
end
local function tap(key, dur)
	task.spawn(function()
		hold(key, true)
		task.wait(dur or 0.06)
		hold(key, false)
	end)
end
local WALK_KEYS = { K.W, K.A, K.S, K.D }
local walking = {}
local function setWalk(dir)
	if not TI or not TI.down then return end
	local want = {}
	if dir and dir.Magnitude > 0.01 then
		local cam = workspace.CurrentCamera.CFrame
		local look = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
		local right = Vector3.new(cam.RightVector.X, 0, cam.RightVector.Z)
		local d = Vector3.new(dir.X, 0, dir.Z).Unit
		local f = look.Magnitude > 0.01 and look.Unit:Dot(d) or 0
		local r = right.Magnitude > 0.01 and right.Unit:Dot(d) or 0
		want[K.W], want[K.S] = f > 0.38, f < -0.38
		want[K.D], want[K.A] = r > 0.38, r < -0.38
	end
	for _, key in ipairs(WALK_KEYS) do
		local on = want[key] == true
		if on ~= (walking[key] == true) then
			walking[key] = on or nil
			if on then TI.down[key] = (TI.down[key] or 0) + 1
			elseif not UIS:IsKeyDown(key) then TI.down[key] = nil end
		end
	end
end
local function releaseAll()
	for key in pairs(held) do hold(key, false) end
	setWalk(nil)
end

local threat = { untilT = 0, low = false, from = nil, overAt = 0 }
local queue, nextAt, lastSlip = {}, 0, 0
local function myAnim() local ok, a = pcall(FA.of, myChar()) return ok and a or nil end
local function busy() local a = myAnim() return a and a.move ~= nil end
local function gasOf(m) return m and m:GetAttribute("Stamina") or 100 end

local function slip(dirKey)
	lastSlip = os.clock()
	task.spawn(function()
		tap(dirKey, 0.03)
		task.wait(0.07)
		tap(dirKey, 0.03)
	end)
end

conn(R.move.OnClientEvent:Connect(function(model, name, _, aimPart)
	if not cfg.autoDefense or typeof(model) ~= "Instance" or type(name) ~= "string" then return end
	local me = myChar()
	if not me or model == me then return end
	local def = CC.Moves[name]
	if name ~= "LowKick" and not def then return end
	local a, b = rootOf(me), rootOf(model)
	if not a or not b or (a.Position - b.Position).Magnitude > cfg.blockRange then return end
	if CC.teammates and select(2, pcall(CC.teammates, me, model)) == true then return end
	local part = typeof(aimPart) == "Instance" and aimPart.Name or ""
	local body = part == "UpperTorso" or part == "LowerTorso" or (def and def.Zone == "Body")
	local legs = name == "LowKick" or part:find("Leg") ~= nil
	local life = def and ((def.Windup or 0.3) + (def.Active or 0.2)) or 0.5
	local now = os.clock()
	threat.from, threat.overAt = model, now + life
	S.stats.threats += 1
	local path = def and def.Path
	local canSlip = cfg.defMode ~= "Block Only" and not body and not legs and def and not def.Grab
		and not busy() and gasOf(me) > 8 and now - lastSlip > 0.6 and stateOf(me) == "Active"
	if canSlip and (path == "Straight" or path == "Overhand") then
		slip(math.random() < 0.5 and K.A or K.D)
		S.stats.slips += 1
		return
	elseif canSlip and path == "Swing" then
		slip(K.W)
		S.stats.slips += 1
		return
	elseif cfg.defMode == "Slip Only" and not (def and def.Grab) then
		return
	end
	if def and def.Grab then
		threat.untilT = math.max(threat.untilT, now + life + 0.1)
		threat.low = false
		return
	end
	threat.untilT = math.max(threat.untilT, now + life + 0.12)
	threat.low = cfg.blockLow and (body or legs)
	S.stats.blocks += 1
end))

local function canAttack(me)
	local st = stateOf(me)
	return st == "Active" and me:GetAttribute("GuardBroken") ~= true and me:GetAttribute("MatchHold") ~= true
end

local function targetOf(me)
	local my = rootOf(me)
	if not my then return nil end
	local best, bestD
	for _, m in ipairs(CS:GetTagged("Fighter")) do
		if m ~= me and m.Parent and m:GetAttribute("InBout") == true then
			local st = stateOf(m)
			local r = rootOf(m)
			if r and st ~= "KO" and st ~= "Submitted" and m:GetAttribute("TeamOut") ~= true
				and not (CC.teammates and select(2, pcall(CC.teammates, me, m)) == true) then
				local d = (r.Position - my.Position).Magnitude
				if not bestD or d < bestD then best, bestD = m, d end
			end
		end
	end
	return best, bestD
end

local function pace(name)
	local def = CC.Moves[name]
	if not def then return 0.4 end
	return (def.Windup or 0.2) + (def.Active or 0.15) + 0.04
end

local function pressMove(step)
	local name, bodyShot = step, false
	if type(step) == "table" then name, bodyShot = step[1], step[2] end
	local key = MOVE_KEYS[name]
	if not key then return 0.3 end
	if bodyShot then
		task.spawn(function()
			hold(LOW_KEY, true)
			tap(key, 0.06)
			task.wait(0.12)
			if os.clock() >= threat.untilT then hold(LOW_KEY, false) end
		end)
	else
		tap(key, 0.06)
	end
	S.stats.strikes += 1
	return pace(name)
end

local lastGetUp, lastLock, lastGrab, lastCounter, blockHeld = 0, 0, 0, 0, false
conn(RunService.Heartbeat:Connect(function()
	if not alive() then return end
	local me = myChar()
	if not me then releaseAll() blockHeld = false queue = {} return end
	local now = os.clock()
	local defending = cfg.autoDefense and now < threat.untilT and (stateOf(me) == "Active" or stateOf(me) == "Turtle") and me:GetAttribute("GuardBroken") ~= true
	if defending then
		queue = {}
		hold(BLOCK_KEY, true)
		hold(LOW_KEY, threat.low)
		blockHeld = true
	elseif blockHeld then
		hold(BLOCK_KEY, false)
		hold(LOW_KEY, false)
		blockHeld = false
	end

	if cfg.autoGetUp and stateOf(me) == "Turtle" and now - lastGetUp > 0.4 then
		local rise = me:GetAttribute("RiseAt")
		if not rise or workspace:GetServerTimeNow() >= rise then
			lastGetUp = now
			S.stats.getUps += 1
			R.getUp:FireServer()
		end
	end

	local fighting = (cfg.autoFight or cfg.autoCounter or cfg.autoGrab) and me:GetAttribute("InBout") == true
	local target, dist = nil, math.huge
	if fighting then target, dist = targetOf(me) end
	if not target then
		setWalk(nil)
		queue = {}
		return
	end

	if cfg.autoFight and cfg.autoLock and me:GetAttribute("LockedOn") == nil and now - lastLock > 1.5 then
		lastLock = now
		tap(K.T, 0.05)
	end

	local free = not defending and canAttack(me)
	local tr, mr = rootOf(target), rootOf(me)
	setWalk((cfg.autoFight and cfg.approach and free and dist > cfg.fightRange - 0.5 and dist < 40 and tr and mr) and (tr.Position - mr.Position) or nil)

	if not free or dist > cfg.fightRange then
		if dist > cfg.fightRange + 2 then queue = {} end
		return
	end

	if cfg.autoGrab and now - lastGrab > 2.5 and dist < 3.2 and not busy() then
		local tst = stateOf(target)
		if tst == "Stunned" or (target:GetAttribute("Rocked") or 0) > 0 or gasOf(target) < 20 then
			lastGrab = now
			queue = {}
			tap(K.G, 0.06)
			S.stats.grabs += 1
			return
		end
	end

	if #queue == 0 then
		local counterReady = cfg.autoCounter and threat.from == target and now >= threat.overAt and now - threat.overAt < 0.7 and now - lastCounter > 1
		if counterReady then
			lastCounter = now
			threat.from = nil
			for _, s in ipairs(COUNTERS[math.random(#COUNTERS)]) do table.insert(queue, s) end
			nextAt = now
			S.stats.counters += 1
		elseif cfg.autoFight and gasOf(me) >= cfg.minStamina and now >= nextAt then
			for _, s in ipairs(COMBOS[math.random(#COMBOS)]) do table.insert(queue, s) end
		end
	end

	if #queue > 0 and now >= nextAt and gasOf(me) > 6 then
		local step = table.remove(queue, 1)
		nextAt = now + pressMove(step)
		if #queue == 0 then nextAt += 0.25 + math.random() * 0.3 end
	end
end))

S.espRoot = Instance.new("Folder")
S.espRoot.Name = "EzeRMMAEsp"
pcall(function() S.espRoot.Parent = gethui and gethui() or game:GetService("CoreGui") end)
local esp = {}
local function clearEsp(m)
	local e = esp[m]
	if e then pcall(function() e.hl:Destroy() e.bb:Destroy() end) esp[m] = nil end
end
local function makeEsp(m)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 0.75
	hl.OutlineColor = Color3.fromRGB(90, 170, 255)
	hl.FillColor = Color3.fromRGB(90, 170, 255)
	hl.Adornee = m
	hl.Parent = S.espRoot
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 40)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = m:FindFirstChild("Head") or rootOf(m)
	bb.Parent = S.espRoot
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Size = UDim2.fromScale(1, 1)
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.TextStrokeTransparency = 0.4
	tl.Parent = bb
	esp[m] = { hl = hl, bb = bb, tl = tl }
	return esp[m]
end
conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	local me = myChar()
	local seen = {}
	if cfg.esp then
		local myRoot = rootOf(me)
		for _, m in ipairs(CS:GetTagged("Fighter")) do
			if m ~= me and m.Parent and rootOf(m) then
				seen[m] = true
				local e = esp[m] or makeEsp(m)
				local hum = m:FindFirstChildOfClass("Humanoid")
				local plr = Players:GetPlayerFromCharacter(m)
				local name = plr and plr.DisplayName or (m:GetAttribute("AI") and ("AI " .. m.Name) or m.Name)
				local hp = hum and math.floor(hum.Health / math.max(hum.MaxHealth, 1) * 100) or 100
				local gas = math.floor(m:GetAttribute("Stamina") or CC.MaxStamina or 100)
				local d = myRoot and math.floor((rootOf(m).Position - myRoot.Position).Magnitude) or 0
				local col = Color3.fromHSV(math.clamp(hp / 100, 0, 1) * 0.33, 0.8, 1)
				e.hl.FillColor, e.hl.OutlineColor = col, col
				e.tl.Visible = cfg.espInfo
				e.tl.Text = string.format("%s\nHP %d%%  Stamina %d  %s  %dm", name, hp, gas, stateOf(m), d)
			end
		end
	end
	for m in pairs(esp) do if not seen[m] then clearEsp(m) end end
end))

applyReach()

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local win = Library:window({ name = "Eze Hub" })
local tab = win:Tab({ name = "Combat", icon = "lucide:swords" })

local atk = tab:Section({ name = "Attack", side = "left" })
atk:Toggle({ name = "Reach Extender", default = cfg.reach, Callback = function(v) cfg.reach = v applyReach() save() end })
atk:Slider({ name = "Extra Hit Radius (studs)", min = 0, max = 1.5, default = cfg.reachAdd, decimals = 1, Callback = function(v) cfg.reachAdd = v applyReach() save() end })
atk:Toggle({ name = "Max Power Strikes", default = cfg.power, Callback = function(v) cfg.power = v save() end })
atk:Label({ name = "Max Power sends every landed strike at full speed and square." })

local fsec = tab:Section({ name = "Auto Fight", side = "left" })
fsec:Toggle({ name = "Auto Fight (combos)", default = cfg.autoFight, Callback = function(v) cfg.autoFight = v save() end })
fsec:Toggle({ name = "Walk To Opponent", default = cfg.approach, Callback = function(v) cfg.approach = v save() end })
fsec:Toggle({ name = "Auto Lock On", default = cfg.autoLock, Callback = function(v) cfg.autoLock = v save() end })
fsec:Slider({ name = "Attack Range (studs)", min = 2, max = 7, default = cfg.fightRange, decimals = 1, Callback = function(v) cfg.fightRange = v save() end })
fsec:Slider({ name = "Min Stamina To Attack", min = 0, max = 90, default = cfg.minStamina, decimals = 0, Callback = function(v) cfg.minStamina = v save() end })
fsec:Toggle({ name = "Auto Grab (stunned or tired foe)", default = cfg.autoGrab, Callback = function(v) cfg.autoGrab = v save() end })

local def = tab:Section({ name = "Defense", side = "right" })
def:Toggle({ name = "Auto Defense", default = cfg.autoDefense, Callback = function(v) cfg.autoDefense = v save() end })
def:Dropdown({ name = "Defense Mode", items = { "Smart", "Block Only", "Slip Only" }, default = cfg.defMode, Callback = function(v) cfg.defMode = v save() end })
def:Label({ name = "Smart: slips straights, ducks hooks, blocks kicks and uppercuts, low guard for body and leg shots." })
def:Slider({ name = "Defense Range (studs)", min = 4, max = 16, default = cfg.blockRange, decimals = 0, Callback = function(v) cfg.blockRange = v save() end })
def:Toggle({ name = "Low Block Body And Leg Shots", default = cfg.blockLow, Callback = function(v) cfg.blockLow = v save() end })
def:Toggle({ name = "Auto Counter", default = cfg.autoCounter, Callback = function(v) cfg.autoCounter = v save() end })
def:Toggle({ name = "No AI Damage", default = cfg.aiGod, Callback = function(v) cfg.aiGod = v save() end })
def:Toggle({ name = "Auto Get Up", default = cfg.autoGetUp, Callback = function(v) cfg.autoGetUp = v save() end })

local vtab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esec = vtab:Section({ name = "ESP", side = "left" })
esec:Toggle({ name = "Fighter ESP", default = cfg.esp, Callback = function(v) cfg.esp = v save() end })
esec:Toggle({ name = "Show Name / HP / Stamina / State", default = cfg.espInfo, Callback = function(v) cfg.espInfo = v save() end })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeRMMAQueued then
	G.EzeRMMAQueued = true
	pcall(qot, 'if not getgenv().EzeRMMA then local ok, src = pcall(game.HttpGet, game, "' .. URL .. '") if not ok or not src or src:sub(1, 3) == "404" then src = isfile and isfile("ragdollmma_hub.lua") and readfile("ragdollmma_hub.lua") end if src then loadstring(src)() end end')
end

function S.Unload()
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	S.conns = {}
	releaseAll()
	cfg.reach = false
	applyReach()
	for m in pairs(esp) do clearEsp(m) end
	pcall(function() S.espRoot:Destroy() end)
	if G.EzeRMMA == S then G.EzeRMMA = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
