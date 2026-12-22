local VERSION = "1.0.0"

local G = getgenv and getgenv() or _G
local TOKEN = {}
G.EzeRUSHToken = TOKEN
if G.EzeRUSH and G.EzeRUSH.Unload then pcall(G.EzeRUSH.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "rush_hub_cfg.json"

local cfg = {
	aim = false, aimKey = "Right Click", aimPart = "Head", aimFov = 150, aimSmooth = 4, aimRange = 1000, wallCheck = true, showFov = true, aimScopedOnly = false, aimSticky = true, aimBots = false,
	trigger = false, triggerDelay = 80, triggerBots = false, triggerAimOnly = true, triggerHeadOnly = true, triggerFullScope = true, antiKatana = true,
	autoBackstab = false, backSpoof = false, spoofDist = 1.5, bsRange = 8,
	noSpread = false, recoil = false, recoilAmount = 100,
	esp = false, espNames = true, espColor = "Red",
	skins = false, wraps = {}, models = {},
	noJumpCd = false, noWallLimit = false, noSlideCd = false, airJumps = 0,
	autoBhop = false, speedBoost = false, speedMult = 1.1, slideBoost = false, slideSpeed = 72,
}
if isfile and isfile(CFG_FILE) then
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end

local S = { cfg = cfg, conns = {}, real = {}, mine = {}, recoilBase = {}, spreadBase = {}, esp = {} }
G.EzeRUSH = S
local function alive() return G.EzeRUSH == S and G.EzeRUSHToken == TOKEN end

local function restoreIdentity()
	if setthreadidentity then pcall(setthreadidentity, 8) end
end

local function guard(fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if not ok then S.lastError = tostring(err) end
	end
end

local function connect(signal, fn)
	local conn = signal:Connect(guard(fn))
	table.insert(S.conns, conn)
	return conn
end

local PlayerGui = LP:WaitForChild("PlayerGui")
while alive() and (PlayerGui:FindFirstChild("LoadingIntro") or not LP:GetAttribute("RigReady")) do task.wait(0.5) end
if not alive() then return end
task.wait(1)

local quiet = {}
if getconnections then
	pcall(function()
		for _, c in ipairs(getconnections(game:GetService("LogService").MessageOut)) do
			local f = c.Function
			if f and tostring(debug.info(f, "s")):find("Report") and c.Enabled then
				c:Disable()
				table.insert(quiet, c)
			end
		end
	end)
end

local Modules = RS:WaitForChild("Modules", 30)
local Configs = RS:WaitForChild("Configs", 30)
local okMods, AAC, GunModule, CameraPOV, HitDetection, TargetRules, Loadout, WatchState, WeaponConfigs, WrapDefs, SkinDefs = pcall(function()
	local W = Modules:WaitForChild("Weapons", 30)
	return require(W:WaitForChild("AimAssistController", 30)),
		require(W:WaitForChild("GunModule", 30)),
		require(Modules:WaitForChild("CameraPOV", 30)),
		require(W:WaitForChild("HitDetection", 30)),
		require(W:WaitForChild("TargetRules", 30)),
		require(Modules:WaitForChild("Loadout", 30)),
		require(Modules:WaitForChild("WatchState", 30)),
		require(Configs:WaitForChild("WeaponConfigs", 30)),
		require(Configs:WaitForChild("WrapDefinitions", 30)),
		require(Configs:WaitForChild("SkinDefinitions", 30))
end)
restoreIdentity()
if not alive() then return end
if not okMods then S.lastError = tostring(AAC) end

local camera = workspace.CurrentCamera
connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function() camera = workspace.CurrentCamera end)

local function equippedWeapon()
	local ok, w = pcall(Loadout.equipped, LP)
	return ok and w or nil
end

local function enemyChar(model, bots)
	if not model or model == LP.Character then return false end
	if not TargetRules.liveHumanoid(model) then return false end
	local player = Players:GetPlayerFromCharacter(model)
	if player then return TargetRules.isEnemyPlayer(player) end
	return bots and TargetRules.isDummyModel(model) and TargetRules.isEnemyDummy(model) or false
end

local function targets(bots)
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LP and player.Character and enemyChar(player.Character, bots) then table.insert(list, player.Character) end
	end
	if bots then
		local ok, dummies = pcall(TargetRules.dummies)
		for _, model in ipairs(ok and dummies or {}) do
			if enemyChar(model, true) then table.insert(list, model) end
		end
	end
	return list
end

local function aimPart(model)
	if cfg.aimPart == "Head" then
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then return head end
	end
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
	if torso and torso:IsA("BasePart") then return torso end
	return model:FindFirstChild("HumanoidRootPart")
end

local function fovSize()
	return cfg.aimFov * math.max(camera.ViewportSize.Y, 1) / 1080
end

local function aimHeld()
	if cfg.aimKey == "Always" or (UIS.TouchEnabled and not UIS.MouseEnabled) then return true end
	if cfg.aimKey == "Left Click" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
	return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end

local function visible(origin, pos, model)
	if not cfg.wallCheck then return true end
	local dir = pos - origin
	local hit = workspace:Raycast(origin, dir, HitDetection.worldOnly())
	return not hit or hit.Distance >= dir.Magnitude - 0.5 or hit.Instance:IsDescendantOf(model)
end

local function inFov(pos)
	local screen, onScreen = camera:WorldToViewportPoint(pos)
	if not onScreen or screen.Z <= 0 then return nil end
	local center = camera.ViewportSize / 2
	local d = (Vector2.new(screen.X, screen.Y) - center).Magnitude
	return d <= fovSize() and d or nil
end

local function validTarget(model, origin)
	if not model or not model.Parent or not enemyChar(model, cfg.aimBots) then return nil end
	local part = aimPart(model)
	if not part then return nil end
	if (part.Position - origin).Magnitude > cfg.aimRange then return nil end
	if not visible(origin, part.Position, model) then return nil end
	return part
end

local function pickTarget(origin)
	if cfg.aimSticky and S.target then
		local part = validTarget(S.target, origin)
		if part and inFov(part.Position) then return S.target, part end
	end
	local best, bestPart, bestD
	for _, model in ipairs(targets(cfg.aimBots)) do
		local part = validTarget(model, origin)
		local d = part and inFov(part.Position)
		if d and (not bestD or d < bestD) then best, bestPart, bestD = model, part, d end
	end
	S.target = best
	return best, bestPart
end

local function wrapAngle(a) return (a + math.pi) % (2 * math.pi) - math.pi end

local function aimStep(dt, yaw, pitch, origin)
	if not cfg.aim or not aimHeld() then S.target = nil return nil end
	if cfg.aimScopedOnly and not GunModule.isAiming then return nil end
	local _, part = pickTarget(origin)
	if not part then return nil end
	local wantPitch, wantYaw = CFrame.lookAt(origin, part.Position):ToEulerAnglesYXZ()
	local alpha = cfg.aimSmooth <= 1 and 1 or math.clamp(1 - math.exp(-dt * 60 / cfg.aimSmooth), 0, 1)
	return yaw + wrapAngle(wantYaw - yaw) * alpha, pitch + wrapAngle(wantPitch - pitch) * alpha
end

local origUpdate = okMods and AAC.update
if origUpdate then
	AAC.update = function(dt, yaw, pitch, origin, char, ...)
		local y, p = origUpdate(dt, yaw, pitch, origin, char, ...)
		if alive() and cfg.aim then
			local ok, ny, np = pcall(aimStep, dt, y, p, origin)
			if ok and ny then return ny, np end
		end
		return y, p
	end
end

local fovCircle
if Drawing and Drawing.new then
	pcall(function()
		fovCircle = Drawing.new("Circle")
		fovCircle.Thickness = 1
		fovCircle.NumSides = 64
		fovCircle.Filled = false
		fovCircle.Color = Color3.fromRGB(255, 255, 255)
		fovCircle.Transparency = 0.7
		fovCircle.Visible = false
	end)
end

local triggerKey = {}
local trig = { held = false, seenAt = nil, lastShot = 0 }

local function releaseTrigger()
	trig.seenAt = nil
	if trig.held then
		trig.held = false
		pcall(GunModule.pressTrigger, triggerKey, false)
	end
end

local function crosshairOnEnemy()
	local char = LP.Character
	local weapon = equippedWeapon()
	local conf = weapon and WeaponConfigs[weapon]
	local hitbox = conf and conf.Hitbox
	if not char or not hitbox then return false end
	local origin, look = CameraPOV.aimRay(char, hitbox)
	local reach = conf.Combat and conf.Combat.Reach or 1000
	local hit = HitDetection.cast(origin, look * math.min(reach, 1000), hitbox, char)
	if not hit or not enemyChar(hit.Character, cfg.triggerBots) then return false end
	if cfg.antiKatana and not (conf.Combat and conf.Combat.PiercesDeflect) then
		local flag = WatchState.DEFLECTING or "Deflecting"
		local owner = Players:GetPlayerFromCharacter(hit.Character)
		if hit.Character:GetAttribute(flag) == true or (owner and owner:GetAttribute(flag) == true) then return false end
	end
	return weapon ~= "Sniper" or not cfg.triggerHeadOnly or (hit.Instance and hit.Instance.Name == "Head")
end

local function triggerStep()
	local gun = GunModule.triggerGun
	if not cfg.trigger or not gun or GunModule.isEquipping or LP:GetAttribute(WatchState.MATCH_FROZEN) then return releaseTrigger() end
	local touch = UIS.TouchEnabled and not UIS.MouseEnabled
	if cfg.triggerAimOnly and (not GunModule.isAiming or not (touch or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2))) then return releaseTrigger() end
	if gun.scoped and (cfg.triggerFullScope or not cfg.noSpread) and GunModule.scopeFullyIn ~= true then return releaseTrigger() end
	if not crosshairOnEnemy() then return releaseTrigger() end
	local now = os.clock()
	if not trig.seenAt then trig.seenAt = now + (cfg.triggerDelay + math.random(0, 40)) / 1000 end
	if now < trig.seenAt then return end
	if not gun.semi then
		if not trig.held then
			trig.held = true
			GunModule.pressTrigger(triggerKey, true)
		end
		return
	end
	if trig.held then
		trig.held = false
		GunModule.pressTrigger(triggerKey, false)
		return
	end
	local gap = gun.scoped and math.max(gun.rate or 0, 1.8) or (gun.rate or 0.2)
	if now - trig.lastShot >= gap then
		trig.lastShot = now
		trig.held = true
		GunModule.pressTrigger(triggerKey, true)
	end
end

local okMelee, Keybinds = pcall(function()
	return require(Modules:WaitForChild("Keybinds", 30))
end)
restoreIdentity()
local PunchAttempt = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("PunchAttempt")
local bs = { nextAt = 0 }

local function meleeInfo()
	local ok, melee = pcall(Loadout.weaponIn, LP, "Melee")
	local conf = ok and melee and WeaponConfigs[melee]
	local punch = conf and conf.Punch
	local heavy = punch and punch.Heavy
	if type(heavy) ~= "table" or not heavy.BackstabDamage then return nil end
	return melee, punch, heavy
end

local function spoofPos(myPos, eroot)
	if not cfg.backSpoof then return myPos end
	local back = eroot.Position - eroot.CFrame.LookVector * 2.5
	local delta = Vector3.new(back.X - myPos.X, 0, back.Z - myPos.Z)
	local shift = bs.shift or cfg.spoofDist
	if delta.Magnitude > shift then delta = delta.Unit * shift end
	return myPos + delta
end

local function isBehind(pos, eroot, dot)
	local off = Vector3.new(pos.X - eroot.Position.X, 0, pos.Z - eroot.Position.Z)
	local look = Vector3.new(eroot.CFrame.LookVector.X, 0, eroot.CFrame.LookVector.Z)
	if off.Magnitude < 0.001 or look.Magnitude < 0.001 then return false end
	return look.Unit:Dot(off.Unit) < -dot
end

local function quickHeavy(melee)
	local reg = debug.getupvalue(Keybinds.bindAction, 1)
	if type(reg) ~= "table" then return false end
	if Loadout.equipped(LP) == melee then
		for name, entry in pairs(reg) do
			if type(name) == "string" and name:find("Heavy") and type(entry) == "table" and type(entry.handler) == "function" then
				entry.handler(name, Enum.UserInputState.Begin)
				return true
			end
		end
		return false
	end
	local quick = reg.QuickMelee
	if type(quick) ~= "table" or type(quick.handler) ~= "function" then return false end
	quick.handler("QuickMelee", Enum.UserInputState.Begin)
	GunModule.quickMeleeAbility = true
	task.delay(0.05, guard(function() quick.handler("QuickMelee", Enum.UserInputState.End) end))
	return true
end

local function backstabStep()
	bs.target = nil
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or LP:GetAttribute(WatchState.MATCH_FROZEN) then return end
	local melee, punch, heavy = meleeInfo()
	if not melee then return end
	local base = punch.Reach or 8
	local reach = cfg.backSpoof and math.max(base + cfg.spoofDist, cfg.bsRange) or base
	local best, bestD
	for _, model in ipairs(targets(false)) do
		local eroot = model:FindFirstChild("HumanoidRootPart")
		if eroot then
			local off = eroot.Position - root.Position
			local d = Vector3.new(off.X, 0, off.Z).Magnitude
			if d <= reach and math.abs(off.Y) < 4 and (not bestD or d < bestD) then best, bestD = eroot, d end
		end
	end
	if not best then return end
	bs.target = best
	bs.shift = cfg.backSpoof and math.max(cfg.spoofDist, bestD - base + 1) or nil
	if not cfg.autoBackstab or os.clock() < bs.nextAt then return end
	if cfg.antiKatana and (best.Parent:GetAttribute(WatchState.DEFLECTING) == true) then return end
	local owner = Players:GetPlayerFromCharacter(best.Parent)
	if cfg.antiKatana and owner and owner:GetAttribute(WatchState.DEFLECTING) == true then return end
	if bestD > reach - 0.5 then return end
	if not isBehind(spoofPos(root.Position, best), best, heavy.BackstabDot or 0.2) then return end
	if quickHeavy(melee) then
		bs.nextAt = os.clock() + math.max(heavy.Cooldown or 0.9, punch.Cooldown or 0.45) + 0.25
	end
end

if PunchAttempt and hookmetamethod and getnamecallmethod and newcclosure then
	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if self == PunchAttempt and alive() and cfg.backSpoof then
			local method = getnamecallmethod()
			local kind, cf = ...
			local eroot = bs.target
			if method == "FireServer" and kind == "heavy" and typeof(cf) == "CFrame" and eroot and eroot.Parent then
				local ok, pos = pcall(spoofPos, cf.Position, eroot)
				if ok and pos then
					local face = Vector3.new(eroot.Position.X, pos.Y, eroot.Position.Z)
					local newCf = (face - pos).Magnitude > 0.05 and CFrame.lookAt(pos, face) or cf
					if setnamecallmethod then setnamecallmethod(method) end
					return oldNamecall(self, kind, newCf, select(3, ...))
				end
			end
			if setnamecallmethod then setnamecallmethod(method) end
		end
		return oldNamecall(self, ...)
	end))
end

local RECOIL_KEYS = { "HipMult", "AdsMult", "BackKickMiss", "BackKickHit", "HipShake", "AimShake", "ClimbHip", "ClimbAim" }
local function applyRecoil()
	local scale = cfg.recoil and math.clamp(1 - cfg.recoilAmount / 100, 0, 1) or 1
	for name, conf in pairs(WeaponConfigs) do
		local recoil = type(conf) == "table" and type(conf.Recoil) == "table" and conf.Recoil
		if recoil and not table.isfrozen(recoil) then
			local base = S.recoilBase[name]
			if not base then
				base = {}
				for _, k in ipairs(RECOIL_KEYS) do base[k] = recoil[k] end
				S.recoilBase[name] = base
			end
			for _, k in ipairs(RECOIL_KEYS) do
				if type(base[k]) == "number" then recoil[k] = base[k] * scale end
			end
		end
	end
end

local function applySpread()
	for name, conf in pairs(WeaponConfigs) do
		local combat = type(conf) == "table" and type(conf.Combat) == "table" and conf.Combat
		if combat and type(combat.NoscopeSpreadDeg) == "number" and not table.isfrozen(combat) then
			local base = S.spreadBase[name]
			if not base then
				base = { combat.NoscopeSpreadDeg, combat.NoscopeSpreadMinDeg }
				S.spreadBase[name] = base
			end
			if cfg.noSpread then
				combat.NoscopeSpreadDeg, combat.NoscopeSpreadMinDeg = 0.01, 0
			else
				combat.NoscopeSpreadDeg, combat.NoscopeSpreadMinDeg = base[1], base[2]
			end
		end
	end
end

local move = { airBase = {} }

local function fromMovement(fn)
	return type(fn) == "function" and tostring(debug.info(fn, "s")):find("MOVEMENT") ~= nil
end

local function findMovementConn(signal)
	if not getconnections then return nil end
	for _, c in ipairs(getconnections(signal)) do
		if fromMovement(c.Function) then return c.Function end
	end
end

local function applyJumpCd()
	local fn = findMovementConn(UIS.JumpRequest)
	if not fn or not debug.getconstants or not debug.setconstant then return end
	if move.jumpFn ~= fn then
		move.jumpFn, move.jumpIdx = fn, nil
		for i, k in pairs(debug.getconstants(fn)) do
			if k == 0.2 then move.jumpIdx = i break end
		end
	end
	if move.jumpIdx then
		local want = cfg.noJumpCd and 0.05 or 0.2
		if debug.getconstants(fn)[move.jumpIdx] ~= want then debug.setconstant(fn, move.jumpIdx, want) end
	end
end

local function applyAirJumps()
	for name, conf in pairs(WeaponConfigs) do
		if type(conf) == "table" and type(conf.Combat) == "table" and not table.isfrozen(conf) then
			if move.airBase[name] == nil then move.airBase[name] = conf.AirJumps or false end
			local base = move.airBase[name] or nil
			local want = cfg.airJumps > 0 and math.max(base or 0, cfg.airJumps) or base
			if conf.AirJumps ~= want then conf.AirJumps = want end
		end
	end
end

local function movementStep()
	if cfg.noWallLimit then
		local tryWall = GunModule.airJump and debug.getupvalue(GunModule.airJump, 3)
		if type(tryWall) == "function" and fromMovement(tryWall) and typeof(debug.getupvalue(tryWall, 1)) == "Instance" and type(debug.getupvalue(tryWall, 3)) == "function" then
			local wall = debug.getupvalue(tryWall, 4)
			if wall ~= nil and typeof(wall) == "Instance" then debug.setupvalue(tryWall, 4, nil) end
		end
	end
	if cfg.noSlideCd then
		local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
		if hum and move.hum ~= hum then move.hum, move.jumpingFn = hum, findMovementConn(hum.Jumping) end
		local fn = move.jumpingFn
		if fn and type(debug.getupvalue(fn, 3)) == "number" and debug.getupvalue(fn, 3) ~= 0 then debug.setupvalue(fn, 3, 0) end
	end
end

local function bhopStep()
	if cfg.autoBhop and UIS:IsKeyDown(Enum.KeyCode.Space) and not UIS:GetFocusedTextBox() then
		GunModule.mobileJumpHeld = true
		move.bhop = true
	elseif move.bhop then
		GunModule.mobileJumpHeld = false
		move.bhop = false
	end
end

local function speedStep()
	if move.cam == nil then
		local c = GunModule.holdStill and debug.getupvalue(GunModule.holdStill, 1)
		move.cam = type(c) == "table" and type(c.apply) == "function" and type(c.moveScale) == "number" and c or false
	end
	local cam = move.cam
	if not cam then return end
	local ok, equipped = pcall(Loadout.equipped, LP)
	local conf = ok and equipped and WeaponConfigs[equipped]
	local base = conf and type(conf.MoveScale) == "number" and conf.MoveScale > 0 and conf.MoveScale or 1
	local want = cfg.speedBoost and base * cfg.speedMult or base
	move.boosted = cfg.speedBoost
	if math.abs(cam.moveScale - want) > 0.001 then
		cam.moveScale = want
		pcall(cam.apply)
	end
end

local function applySlides()
	if move.slideFn == nil then
		move.slideFn = false
		if not getgc then return end
		for _, f in ipairs(getgc(false)) do
			if type(f) == "function" and (not islclosure or islclosure(f)) and debug.info(f, "n") == "startSlide" and fromMovement(f) then
				local speed, friction = debug.getupvalue(f, 28), debug.getupvalue(f, 40)
				if type(speed) == "number" and type(friction) == "number" and type(debug.getupvalue(f, 41)) == "number" then
					move.slideFn, move.slideBase = f, { speed, friction }
					break
				end
			end
		end
	end
	local f = move.slideFn
	if not f then return end
	local speed = cfg.slideBoost and math.max(move.slideBase[1], cfg.slideSpeed) or move.slideBase[1]
	local friction = cfg.slideBoost and move.slideBase[2] * 0.65 or move.slideBase[2]
	if debug.getupvalue(f, 28) ~= speed then debug.setupvalue(f, 28, speed) end
	if debug.getupvalue(f, 40) ~= friction then debug.setupvalue(f, 40, friction) end
end

local weaponList = {}
local wrapList = {}
pcall(function()
	for _, w in ipairs(WrapDefs.weaponKeys or {}) do table.insert(weaponList, w) end
	if #weaponList == 0 then
		for name in pairs(WeaponConfigs) do if type(WeaponConfigs[name]) == "table" and WeaponConfigs[name].Combat then table.insert(weaponList, name) end end
	end
	table.sort(weaponList)
	for key in pairs(WrapDefs.WrapKeys) do if key ~= WrapDefs.DEFAULT then table.insert(wrapList, key) end end
	table.sort(wrapList)
	table.insert(wrapList, 1, "None")
end)

local function modelsFor(weapon)
	local list = { "None" }
	local ok, skins = pcall(function() return SkinDefs.Skins[weapon] end)
	if ok and type(skins) == "table" then
		local names = {}
		for key in pairs(skins) do table.insert(names, key) end
		table.sort(names)
		for _, key in ipairs(names) do table.insert(list, key) end
	end
	return list
end

local function wantedAttrs()
	local want = {}
	if not cfg.skins then return want end
	for weapon, wrap in pairs(cfg.wraps) do
		if wrap ~= "None" and WrapDefs.WrapKeys[wrap] then want["WrapEquipped_" .. weapon] = wrap end
	end
	for weapon, model in pairs(cfg.models) do
		if model ~= "None" and SkinDefs.Skins[weapon] and SkinDefs.Skins[weapon][model] then want["SkinEquipped_" .. weapon] = model end
	end
	return want
end

local function applySkins()
	local want = wantedAttrs()
	for attr, value in pairs(want) do
		if LP:GetAttribute(attr) ~= value then
			if S.real[attr] == nil then S.real[attr] = LP:GetAttribute(attr) or false end
			S.mine[attr] = value
			LP:SetAttribute(attr, value)
		end
	end
	for attr, real in pairs(S.real) do
		if want[attr] == nil then
			S.mine[attr] = nil
			S.real[attr] = nil
			LP:SetAttribute(attr, real ~= false and real or nil)
		end
	end
end

connect(LP.AttributeChanged, function(attr)
	local mine = S.mine[attr]
	if mine == nil then return end
	local now = LP:GetAttribute(attr)
	if now ~= mine then
		S.real[attr] = now or false
		task.defer(guard(applySkins))
	end
end)

local espFolder = Instance.new("Folder")
espFolder.Name = HttpService:GenerateGUID(false)
pcall(function() espFolder.Parent = gethui and gethui() or game:GetService("CoreGui") end)
if not espFolder.Parent then espFolder.Parent = PlayerGui end

local ESP_COLORS = { Red = Color3.fromRGB(255, 60, 60), Blue = Color3.fromRGB(70, 150, 255), Green = Color3.fromRGB(80, 230, 120), White = Color3.fromRGB(255, 255, 255), Yellow = Color3.fromRGB(255, 220, 60) }

local function clearEsp(model)
	local e = S.esp[model]
	if not e then return end
	pcall(function() e.hl:Destroy() end)
	pcall(function() e.bb:Destroy() end)
	S.esp[model] = nil
end

local function updateEsp()
	local seen = {}
	if cfg.esp then
		local color = ESP_COLORS[cfg.espColor] or ESP_COLORS.Red
		local myRoot = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		for _, model in ipairs(targets(cfg.aimBots or cfg.triggerBots)) do
			seen[model] = true
			local e = S.esp[model]
			if not e then
				local hl = Instance.new("Highlight")
				hl.FillTransparency = 0.6
				hl.OutlineTransparency = 0
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Adornee = model
				hl.Parent = espFolder
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromOffset(200, 20)
				bb.StudsOffset = Vector3.new(0, 3.2, 0)
				bb.AlwaysOnTop = true
				bb.Parent = espFolder
				local text = Instance.new("TextLabel")
				text.Size = UDim2.fromScale(1, 1)
				text.BackgroundTransparency = 1
				text.TextStrokeTransparency = 0.4
				text.Font = Enum.Font.GothamBold
				text.TextSize = 13
				text.Parent = bb
				e = { hl = hl, bb = bb, text = text }
				S.esp[model] = e
			end
			e.hl.FillColor, e.hl.OutlineColor = color, color
			e.bb.Adornee = model:FindFirstChild("Head")
			e.bb.Enabled = cfg.espNames
			if cfg.espNames then
				local hum = model:FindFirstChildOfClass("Humanoid")
				local root = model:FindFirstChild("HumanoidRootPart")
				local dist = (myRoot and root) and math.floor((root.Position - myRoot.Position).Magnitude) or 0
				e.text.TextColor3 = color
				e.text.Text = string.format("%s  %d HP  %dm", model.Name, hum and math.floor(hum.Health) or 0, dist)
			end
		end
	end
	for model in pairs(S.esp) do
		if not seen[model] then clearEsp(model) end
	end
end

local function save()
	local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
	if ok and json ~= S.savedJson and writefile then
		S.savedJson = json
		pcall(writefile, CFG_FILE, json)
	end
end

local Library = loadstring(game:HttpGet(REPO .. "lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
restoreIdentity()

local win = Library:window({ name = "Eze Hub" })
local function setCfg(key) return function(v) cfg[key] = v S.target = nil end end

local aimTab = win:Tab({ name = "Aim", icon = "lucide:crosshair" })
local am = aimTab:Section({ name = "Aimbot", side = "left" })
am:Toggle({ name = "Aimbot", default = cfg.aim, Callback = setCfg("aim") })
am:Dropdown({ name = "Aim Key", items = { "Right Click", "Left Click", "Always" }, default = cfg.aimKey, Callback = setCfg("aimKey") })
am:Dropdown({ name = "Target Part", items = { "Head", "Torso" }, default = cfg.aimPart, Callback = setCfg("aimPart") })
am:Slider({ name = "FOV Radius", min = 20, max = 600, default = cfg.aimFov, decimals = 0, Callback = setCfg("aimFov") })
am:Slider({ name = "Smoothness", min = 1, max = 20, default = cfg.aimSmooth, decimals = 0, Callback = setCfg("aimSmooth") })
am:Slider({ name = "Max Distance", min = 50, max = 2000, default = cfg.aimRange, decimals = 0, Callback = setCfg("aimRange") })
am:Toggle({ name = "Only While Scoped or Aiming", default = cfg.aimScopedOnly, Callback = setCfg("aimScopedOnly") })
am:Toggle({ name = "Stay on Target", default = cfg.aimSticky, Callback = setCfg("aimSticky") })
am:Toggle({ name = "Ignore Targets Behind Walls", default = cfg.wallCheck, Callback = setCfg("wallCheck") })
am:Toggle({ name = "Show FOV Circle", default = cfg.showFov, Callback = setCfg("showFov") })
am:Toggle({ name = "Aim at Training Bots", default = cfg.aimBots, Callback = setCfg("aimBots") })
am:Label({ name = "Moves your real camera through the game's own aim assist, so your shots match what the server sees. Smoothness 1 snaps instantly; 3 to 6 looks more natural." })

local tr = aimTab:Section({ name = "Triggerbot", side = "right" })
tr:Toggle({ name = "Triggerbot", default = cfg.trigger, Callback = function(v) cfg.trigger = v if not v then pcall(releaseTrigger) end end })
tr:Slider({ name = "Reaction Delay (ms)", min = 0, max = 300, default = cfg.triggerDelay, decimals = 0, Callback = setCfg("triggerDelay") })
tr:Toggle({ name = "Only While Aiming", default = cfg.triggerAimOnly, Callback = setCfg("triggerAimOnly") })
tr:Toggle({ name = "Sniper: Headshots Only", default = cfg.triggerHeadOnly, Callback = setCfg("triggerHeadOnly") })
tr:Toggle({ name = "Sniper: Wait for Full Scope", default = cfg.triggerFullScope, Callback = setCfg("triggerFullScope") })
tr:Toggle({ name = "Anti Katana", default = cfg.antiKatana, Callback = setCfg("antiKatana") })
tr:Toggle({ name = "Shoot Training Bots", default = cfg.triggerBots, Callback = setCfg("triggerBots") })
tr:Label({ name = "Fires when the game's own hit check says your crosshair is on an enemy. Only While Aiming needs right click held and the gun aimed in. Without No Noscope Spread the sniper always waits for the full scope. Anti Katana holds fire while the enemy is deflecting with a katana or shield, except with the Cryolance, which goes through deflects." })

local gn = aimTab:Section({ name = "Gun Mods", side = "right" })
gn:Toggle({ name = "No Noscope Spread", default = cfg.noSpread, Callback = function(v) cfg.noSpread = v pcall(applySpread) end })
gn:Label({ name = "Noscopes and hip shots go exactly where your crosshair is. Re-equip the weapon for it to apply." })
gn:Toggle({ name = "Recoil Control", default = cfg.recoil, Callback = function(v) cfg.recoil = v pcall(applyRecoil) end })
gn:Slider({ name = "Recoil Reduction (%)", min = 10, max = 100, default = cfg.recoilAmount, decimals = 0, Callback = function(v) cfg.recoilAmount = v pcall(applyRecoil) end })

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local vs = visTab:Section({ name = "ESP", side = "left" })
vs:Toggle({ name = "ESP", default = cfg.esp, Callback = setCfg("esp") })
vs:Toggle({ name = "Names, Health and Distance", default = cfg.espNames, Callback = setCfg("espNames") })
vs:Dropdown({ name = "Color", items = { "Red", "Blue", "Green", "Yellow", "White" }, default = cfg.espColor, Callback = setCfg("espColor") })
vs:Label({ name = "Only shows enemies you can fight, so teammates and lobby players stay hidden." })

local skinTab = win:Tab({ name = "Skins", icon = "lucide:palette" })
local sk = skinTab:Section({ name = "Skin Changer", side = "left" })
local pickedWeapon = table.find(weaponList, "Sniper") and "Sniper" or weaponList[1] or "Sniper"
local wrapDrop, modelDrop
sk:Toggle({ name = "Skin Changer", default = cfg.skins, Callback = function(v) cfg.skins = v pcall(applySkins) end })
sk:Dropdown({ name = "Weapon", items = weaponList, default = pickedWeapon, Callback = function(v)
	pickedWeapon = v
	if modelDrop then pcall(function() modelDrop:set_items(modelsFor(v)) modelDrop:set(cfg.models[v] or "None") end) end
	if wrapDrop then pcall(function() wrapDrop:set(cfg.wraps[v] or "None") end) end
end })
wrapDrop = sk:Dropdown({ name = "Wrap", items = wrapList, default = cfg.wraps[pickedWeapon] or "None", Callback = function(v)
	cfg.wraps[pickedWeapon] = v ~= "None" and v or nil
	pcall(applySkins)
end })
modelDrop = sk:Dropdown({ name = "Weapon Skin", items = modelsFor(pickedWeapon), default = cfg.models[pickedWeapon] or "None", Callback = function(v)
	cfg.models[pickedWeapon] = v ~= "None" and v or nil
	pcall(applySkins)
end })
sk:Label({ name = "Only you see these skins. Re-equip the weapon or open the weapons menu to refresh the model." })

local sa = skinTab:Section({ name = "All Weapons", side = "right" })
local allWrap = "None"
sa:Dropdown({ name = "Wrap for Every Weapon", items = wrapList, default = "None", Callback = function(v) allWrap = v end })
sa:Button({ name = "Apply to Every Weapon", Callback = function()
	for _, w in ipairs(weaponList) do cfg.wraps[w] = allWrap ~= "None" and allWrap or nil end
	if wrapDrop then pcall(function() wrapDrop:set(cfg.wraps[pickedWeapon] or "None") end) end
	pcall(applySkins)
end })
sa:Button({ name = "Clear Every Skin", Callback = function()
	cfg.wraps, cfg.models = {}, {}
	if wrapDrop then pcall(function() wrapDrop:set("None") end) end
	if modelDrop then pcall(function() modelDrop:set("None") end) end
	pcall(applySkins)
end })

local moveTab = win:Tab({ name = "Movement", icon = "lucide:wind" })
local kn = aimTab:Section({ name = "Knife", side = "left" })
kn:Toggle({ name = "Auto Backstab", default = cfg.autoBackstab, Callback = setCfg("autoBackstab") })
kn:Toggle({ name = "Backstab Angle Spoof", default = cfg.backSpoof, Callback = setCfg("backSpoof") })
kn:Slider({ name = "Backstab Range (studs)", min = 8, max = 16, default = cfg.bsRange, decimals = 0, Callback = setCfg("bsRange") })
kn:Slider({ name = "Spoof Distance (studs)", min = 0.5, max = 6, default = cfg.spoofDist, decimals = 1, Callback = setCfg("spoofDist") })
kn:Label({ name = "Auto Backstab does the game's quick heavy knife the moment you are behind an enemy in reach, even with a gun out. Angle Spoof tells the server you stand a bit further behind them and face their back, so side angles count. Up to 2 studs fits inside the game's lag slack; higher reaches more angles but is easier for the server to notice. The knife normally reaches 8 studs; Backstab Range above that needs Angle Spoof on, and it pulls your reported spot closer to the target by however much is needed." })

local mv = moveTab:Section({ name = "Cooldowns", side = "left" })
mv:Toggle({ name = "No Jump Cooldown", default = cfg.noJumpCd, Callback = function(v) cfg.noJumpCd = v pcall(applyJumpCd) end })
mv:Toggle({ name = "No Wall Jump Limit", default = cfg.noWallLimit, Callback = setCfg("noWallLimit") })
mv:Toggle({ name = "No Slide Cooldown", default = cfg.noSlideCd, Callback = setCfg("noSlideCd") })
mv:Label({ name = "No Wall Jump Limit lets you wall jump off the same wall again before landing. Chaining many wall jumps up one wall looks like flying to the server, so keep climbs short." })
local mj = moveTab:Section({ name = "Air Jumps", side = "right" })
mj:Slider({ name = "Air Jumps With Any Weapon", min = 0, max = 3, default = cfg.airJumps, decimals = 0, Callback = function(v) cfg.airJumps = v pcall(applyAirJumps) end })
mj:Label({ name = "0 keeps the game's normal air jumps (only fists and throwing knives get one). 1 gives every weapon a double jump; more than 1 is risky." })

local ms = moveTab:Section({ name = "Speed", side = "right" })
ms:Toggle({ name = "Auto Bunny Hop", default = cfg.autoBhop, Callback = setCfg("autoBhop") })
ms:Toggle({ name = "Speed Boost", default = cfg.speedBoost, Callback = setCfg("speedBoost") })
ms:Slider({ name = "Speed Multiplier", min = 1.05, max = 1.3, default = cfg.speedMult, decimals = 2, Callback = setCfg("speedMult") })
ms:Toggle({ name = "Faster Slides", default = cfg.slideBoost, Callback = function(v) cfg.slideBoost = v pcall(applySlides) end })
ms:Slider({ name = "Slide Speed", min = 60, max = 85, default = cfg.slideSpeed, decimals = 0, Callback = function(v) cfg.slideSpeed = v pcall(applySlides) end })
ms:Label({ name = "Auto Bunny Hop: hold space and every landing turns into the game's speed-keeping hop. Speed Boost multiplies your run speed; the fastest weapon already runs about 1.5x the slowest, so 1.2 or less blends in best. Slide speed is 60 normally, and Faster Slides also makes them last longer." })

local infoTab = win:Tab({ name = "Info", icon = "lucide:info" })
local inf = infoTab:Section({ name = "Eze Hub " .. VERSION, side = "left" })
local statusLabel = inf:Label({ name = okMods and "Game modules loaded." or "Game modules did not load, combat features are off." })
inf:Label({ name = "Everything starts off. Combat features are seen by the other player, so keep the aimbot smooth and the triggerbot delay human." })
inf:Button({ name = "Unload", Callback = function() if S.Unload then S.Unload() end end })

S.Unload = function()
	if G.EzeRUSH == S then G.EzeRUSH = nil end
	cfg = table.clone(cfg)
	cfg.skins, cfg.recoil, cfg.noSpread, cfg.esp, cfg.trigger, cfg.aim = false, false, false, false, false, false
	cfg.noJumpCd, cfg.noWallLimit, cfg.noSlideCd, cfg.airJumps = false, false, false, 0
	cfg.autoBackstab, cfg.backSpoof = false, false
	cfg.autoBhop, cfg.speedBoost, cfg.slideBoost = false, false, false
	pcall(bhopStep)
	pcall(speedStep)
	pcall(applySlides)
	pcall(applyJumpCd)
	pcall(applyAirJumps)
	pcall(releaseTrigger)
	pcall(applySkins)
	pcall(applyRecoil)
	pcall(applySpread)
	if origUpdate and AAC.update ~= origUpdate then AAC.update = origUpdate end
	for model in pairs(table.clone(S.esp)) do clearEsp(model) end
	pcall(function() espFolder:Destroy() end)
	for _, conn in ipairs(S.conns) do pcall(function() conn:Disconnect() end) end
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	for _, c in ipairs(quiet) do pcall(function() c:Enable() end) end
	restoreIdentity()
	pcall(function() Library:Unload() end)
end

if okMods then
	pcall(applyRecoil)
	pcall(applySpread)
	pcall(applySkins)
	connect(RunService.Heartbeat, function()
		if cfg.trigger or trig.held then triggerStep() end
		if cfg.noWallLimit or cfg.noSlideCd then pcall(movementStep) end
		if cfg.autoBhop or move.bhop then bhopStep() end
		if cfg.speedBoost or move.boosted then pcall(speedStep) end
		if okMelee and (cfg.autoBackstab or cfg.backSpoof) then
			bs.tick = (bs.tick or 0) + 1
			if bs.tick % 3 == 0 then backstabStep() end
		end
	end)
	connect(RunService.RenderStepped, function()
		if not fovCircle then return end
		fovCircle.Visible = cfg.aim and cfg.showFov
		if fovCircle.Visible then
			fovCircle.Position = camera.ViewportSize / 2
			fovCircle.Radius = fovSize()
		end
	end)
	connect(LP.CharacterAdded, function() releaseTrigger() S.target = nil end)
end

task.spawn(function()
	local tick = 0
	while alive() do
		if okMods then
			local ok, err = pcall(updateEsp)
			if not ok then S.lastError = tostring(err) end
		end
		tick += 1
		if tick % 10 == 0 then
			save()
			if okMods then
				pcall(applySkins)
				pcall(applyRecoil)
				pcall(applySpread)
				pcall(applyJumpCd)
				pcall(applyAirJumps)
				if cfg.slideBoost or move.slideFn then pcall(applySlides) end
			end
			if S.lastError then pcall(function() statusLabel:set("Last error: " .. S.lastError) end) end
		end
		task.wait(0.2)
	end
end)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeRUSHQueued then
	G.EzeRUSHQueued = true
	pcall(qot, 'if not getgenv().EzeRUSH then loadstring(game:HttpGet("' .. REPO .. 'loader.lua"))() end')
end
