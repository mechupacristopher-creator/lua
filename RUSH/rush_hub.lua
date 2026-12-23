local VERSION = "1.8.1"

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
	chain = false, chainKey = "X", chainSlide = 0.18, chainTaps = 2, chainWalls = true, circle = false, circleDist = 8, circleRange = 120, circleLook = false, circleFlip = true, dodgeTime = 0.12, keysWin = true, climbJumps = 2,
}
if isfile and isfile(CFG_FILE) then
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end

local S = { cfg = cfg, version = VERSION, conns = {}, real = {}, mine = {}, recoilBase = {}, spreadBase = {}, esp = {} }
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

local chain = { active = false, state = "ground", steps = 0, hops = {}, since = 0, sign = 1, taps = 0, walls = 0, wallAt = 0, flipAt = 0 }

local function circleAim(dt, yaw, pitch, origin)
	local eroot = chain.active and cfg.circleLook and chain.target
	if not eroot or not eroot.Parent then return nil end
	local wantPitch, wantYaw = CFrame.lookAt(origin, eroot.Position + Vector3.new(0, 1, 0)):ToEulerAnglesYXZ()
	local alpha = math.clamp(1 - math.exp(-dt * 20), 0, 1)
	return yaw + wrapAngle(wantYaw - yaw) * alpha, pitch + wrapAngle(wantPitch - pitch) * alpha
end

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
		if alive() and chain.active then
			local ok, ny, np = pcall(circleAim, dt, y, p, origin)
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

local function isSlideFn(f)
	return type(f) == "function" and debug.info(f, "n") == "startSlide" and fromMovement(f)
		and type(debug.getupvalue(f, 28)) == "number" and type(debug.getupvalue(f, 40)) == "number" and type(debug.getupvalue(f, 41)) == "number"
end

local function findSlideFn()
	local handler = GunModule.triggerCrouchSlide and debug.getupvalue(GunModule.triggerCrouchSlide, 1)
	if type(handler) == "function" then
		local ok, f = pcall(debug.getupvalue, handler, 16)
		if ok and isSlideFn(f) then return f end
		for i = 1, 40 do
			local good, up = pcall(debug.getupvalue, handler, i)
			if good and isSlideFn(up) then return up end
		end
	end
	if not getgc then return nil end
	for _, f in ipairs(getgc(false)) do
		if type(f) == "function" and (not islclosure or islclosure(f)) and isSlideFn(f) then return f end
	end
end

local function applySlides()
	if not move.slideFn and os.clock() - (move.slideTry or 0) > 1 then
		move.slideTry = os.clock()
		local f = findSlideFn()
		if f then move.slideFn, move.slideBase = f, { debug.getupvalue(f, 28), debug.getupvalue(f, 40) } end
	end
	local f = move.slideFn
	if not f then return end
	local speed = cfg.slideBoost and math.max(move.slideBase[1], cfg.slideSpeed) or move.slideBase[1]
	local friction = cfg.slideBoost and move.slideBase[2] * 0.65 or move.slideBase[2]
	if debug.getupvalue(f, 28) ~= speed then debug.setupvalue(f, 28, speed) end
	if debug.getupvalue(f, 40) ~= friction then debug.setupvalue(f, 40, friction) end
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function spin(dir, deg)
	return CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(dir)
end

local function circleDir(pos, enemyPos, enemyLook, dist, sign)
	local out = flat(pos - enemyPos)
	local r = out.Magnitude
	if r < 0.1 then return flat(enemyLook) * -1 end
	out = out.Unit
	local look = flat(enemyLook)
	look = look.Magnitude > 0.01 and look.Unit or out
	local side = Vector3.new(-out.Z, 0, out.X) * sign
	if look:Dot(out) < -0.5 and r > 4 and r < dist * 1.6 then return (out * -1 + side * 0.3).Unit end
	return (side - out * math.clamp((r - dist) / dist * 1.5, -1.5, 3)).Unit
end

local function pickDodge(now)
	local pace = cfg.dodgeTime / 0.12
	if now >= (chain.driftEnd or 0) then
		if math.random() < 0.6 then chain.sign = -chain.sign end
		chain.driftEnd = now + 0.7 + math.random() * 0.9
	end
	chain.fake = not chain.fake and math.random() < 0.4
	chain.side = chain.fake and -chain.sign or chain.sign
	local long = chain.style == "carve" and 1.5 or chain.style == "burst" and 0.75 or 1
	chain.leanFrom, chain.leanTo = 45 + math.random() * 50, 45 + math.random() * 50
	chain.lean, chain.legAt = chain.leanFrom, now
	chain.dodgeEnd = now + pace * long * (chain.fake and 0.07 + math.random() * 0.07 or 0.14 + math.random() * 0.2)
	chain.dodges = (chain.dodges or 0) + 1
end

local function curveLean(now)
	if not chain.leanTo then return end
	local t = math.clamp((now - chain.legAt) / math.max(chain.dodgeEnd - chain.legAt, 0.05), 0, 1)
	chain.lean = chain.leanFrom + (chain.leanTo - chain.leanFrom) * t
end

local function sideOf(line)
	return Vector3.new(-line.Z, 0, line.X)
end

local function leanDir(forward, across, deg)
	return (forward * math.cos(math.rad(deg)) + across * math.sin(math.rad(deg))).Unit
end

local function dodgeDir(pos, enemyPos, enemyLook, dist)
	local out = flat(pos - enemyPos)
	local r = out.Magnitude
	if r < 0.1 then return circleDir(pos, enemyPos, enemyLook, dist, chain.sign) end
	out = out.Unit
	local side, lean = chain.side or chain.sign, chain.lean or 70
	if r > dist * 1.8 then return leanDir(-out, sideOf(out) * side, r > 40 and lean * 0.6 or r > 25 and lean * 0.8 or lean) end
	local look = flat(enemyLook)
	if look.Magnitude > 0.01 and look.Unit:Dot(out) < -0.5 then return circleDir(pos, enemyPos, enemyLook, dist, chain.sign) end
	return spin(circleDir(pos, enemyPos, enemyLook, dist, side), lean - 70)
end

local function weaveDir(base, line)
	local side, lean = chain.side or chain.sign, chain.lean or 70
	if line then
		local across = sideOf(line)
		if math.abs(base:Dot(across)) > 0.6 then return spin(base, (lean - 70) * 2.2 * side) end
		return leanDir(base, across * side, math.min(lean, 68))
	end
	return leanDir(base, sideOf(base) * side, lean * 0.45)
end

local LOOK_AHEAD = 16

local function clearance(pos, dir, params, reach)
	reach = reach or LOOK_AHEAD
	local clear = reach
	local near = workspace:Raycast(pos, dir * 3, params)
	if near and near.Normal.Y < 0.5 then clear = near.Distance end
	local wide = workspace:Spherecast(pos, 1.4, dir * reach, params)
	if wide and wide.Normal.Y < 0.5 then clear = math.min(clear, wide.Distance) end
	return clear
end

local function hasFloor(pos, dir, clear, params)
	return workspace:Raycast(pos + dir * math.clamp(clear - 1, 1, 9) + Vector3.new(0, 2, 0), Vector3.new(0, -(chain.drop or 18), 0), params) ~= nil
end

local function openDir(pos, dir, params, reach, pull)
	reach, pull = reach or LOOK_AHEAD, pull or 1
	local clear = clearance(pos, dir, params, reach)
	if clear >= reach and hasFloor(pos, dir, clear, params) then return dir, 0 end
	local best, bestScore, bestDeg = dir, -math.huge, 0
	for deg = -165, 180, 15 do
		local try = spin(dir, deg)
		local room = deg == 0 and clear or clearance(pos, try, params, reach)
		local score = math.cos(math.rad(deg)) * pull + room / reach * 1.6
		if room < math.min(6, reach) then score -= 2 end
		if not hasFloor(pos, try, room, params) then score -= 8 end
		if score > bestScore then best, bestScore, bestDeg = try, score, math.abs(deg) end
	end
	return best, bestDeg
end

local function maxClimb()
	if not cfg.chainWalls or cfg.climbJumps < 1 then return 4.5 end
	return 4.5 + 7.5 * (cfg.noWallLimit and cfg.climbJumps or 1)
end

local function climbSpot(pos, dir, reach, params)
	local wall = workspace:Raycast(pos, dir * reach, params) or workspace:Raycast(pos - Vector3.new(0, 1.5, 0), dir * reach, params)
	if not wall or wall.Normal.Y >= 0.5 then return nil end
	local gap = flat(wall.Position - pos).Magnitude
	local feet, high = pos.Y - 3, maxClimb()
	for up = 2, high + 1, 1.5 do
		local from = Vector3.new(pos.X, feet + up + 1, pos.Z)
		if up > 3 and workspace:Raycast(pos, Vector3.new(0, up + 1, 0), params) then return nil end
		if not workspace:Raycast(from, dir * (gap + 2.5), params) then
			local top = workspace:Raycast(from + dir * (gap + 2), Vector3.new(0, -4, 0), params)
			local y = top and top.Position.Y or feet + up
			if y - feet > high or y - feet < 1 then return nil end
			return { dir = dir, top = y, gap = gap, up = y - feet }
		end
	end
	return nil
end

local CELL = 3
local map = { cells = {}, slice = 0 }

local function breathe()
	if os.clock() - map.slice > 0.002 then
		task.wait()
		map.slice = os.clock()
	end
end

local function cellAt(ix, iz)
	local key = ix * 100000 + iz
	local cell = map.cells[key]
	if cell then return cell end
	cell = {}
	map.cells[key] = cell
	local x, z, y = ix * CELL, iz * CELL, map.top
	for _ = 1, 8 do
		local hit = workspace:Raycast(Vector3.new(x, y, z), Vector3.new(0, map.floor - y, 0), map.params)
		if not hit then break end
		y = hit.Position.Y - 0.3
		if hit.Normal.Y > 0.65 and not workspace:Raycast(hit.Position + Vector3.new(0, 0.3, 0), Vector3.new(0, 4.5, 0), map.params) then
			table.insert(cell, { pos = hit.Position + Vector3.new(0, 3, 0), ix = ix, iz = iz })
		end
	end
	return cell
end

local function openLine(from, to, wide)
	local delta = to - from
	local hit = wide and workspace:Spherecast(from, 1.2, delta, map.params) or workspace:Raycast(from, delta, map.params)
	return not hit or (wide and hit.Normal.Y >= 0.5)
end

local function linksOf(node)
	if node.links then return node.links end
	local links = {}
	node.links = links
	local pos = node.pos
	for dx = -1, 1 do
		for dz = -1, 1 do
			if dx ~= 0 or dz ~= 0 then
				local straight = dx == 0 or dz == 0
				local floorNear = false
				for _, other in ipairs(cellAt(node.ix + dx, node.iz + dz)) do
					local rise = other.pos.Y - pos.Y
					local level = Vector3.new(other.pos.X, math.max(pos.Y, other.pos.Y) + 0.3, other.pos.Z)
					local start = Vector3.new(pos.X, level.Y, pos.Z)
					local len = (level - start).Magnitude
					if math.abs(rise) <= 2.6 then
						floorNear = true
						if openLine(start, level, true) then table.insert(links, { node = other, kind = "walk", cost = len }) end
					elseif straight and rise > 0 and rise <= map.climb then
						if openLine(pos, start + Vector3.new(0, 1.5, 0)) and openLine(start, level, true) then
							table.insert(links, { node = other, kind = "climb", cost = len + 5 + rise * 1.3 })
						end
					elseif rise < 0 and rise > -45 then
						if openLine(start, level, true) and openLine(level, other.pos) then
							table.insert(links, { node = other, kind = "drop", cost = len + 3 - rise * 0.3 })
						end
					end
				end
				if straight and not floorNear then
					for hop = 2, 8 do
						local landed = false
						for _, other in ipairs(cellAt(node.ix + dx * hop, node.iz + dz * hop)) do
							local rise = other.pos.Y - pos.Y
							if rise <= 3 and rise > -20 then
								local start = pos + Vector3.new(0, 3, 0)
								if openLine(start, Vector3.new(other.pos.X, start.Y, other.pos.Z), true) then
									table.insert(links, { node = other, kind = "leap", cost = hop * CELL + 8 })
									landed = true
								end
							end
						end
						if landed then break end
					end
				end
			end
		end
	end
	return links
end

local function nodeNear(pos)
	local best, bestD
	local cx, cz = math.round(pos.X / CELL), math.round(pos.Z / CELL)
	for dx = -1, 1 do
		for dz = -1, 1 do
			for _, node in ipairs(cellAt(cx + dx, cz + dz)) do
				local below = pos.Y - node.pos.Y
				if below > -2.5 then
					local d = flat(node.pos - pos).Magnitude + math.abs(below) * 2
					if not openLine(pos, Vector3.new(node.pos.X, pos.Y, node.pos.Z)) then d += 8 end
					if not bestD or d < bestD then best, bestD = node, d end
				end
			end
		end
	end
	return best
end

local function push(heap, item)
	local i = #heap + 1
	heap[i] = item
	while i > 1 do
		local up = i // 2
		if heap[up].f <= item.f then break end
		heap[i], i = heap[up], up
	end
	heap[i] = item
end

local function pop(heap)
	local top, last = heap[1], table.remove(heap)
	local n = #heap
	if n == 0 then return top end
	local i = 1
	while true do
		local kid = i * 2
		if kid > n then break end
		if kid < n and heap[kid + 1].f < heap[kid].f then kid += 1 end
		if heap[kid].f >= last.f then break end
		heap[i], i = heap[kid], kid
	end
	heap[i] = last
	return top
end

local function findRoute(from, to, params)
	local climb = maxClimb()
	if map.climb ~= climb or not map.home or (map.home - from).Magnitude > 250 or os.clock() - map.born > 90 then
		map.cells, map.climb, map.home, map.born = {}, climb, from, os.clock()
		map.top, map.floor = from.Y + 60, from.Y - 90
	end
	map.params, map.slice = params, os.clock()
	local start, goal = nodeNear(from), nodeNear(to)
	if not start or not goal then return nil end
	local eye = to + Vector3.new(0, 1.5, 0)
	local cost, came, done, hidden, heap = { [start] = 0 }, {}, {}, {}, {}
	local closest, closestD = start, math.huge
	push(heap, { f = 0, node = start })
	for _ = 1, 5000 do
		if #heap == 0 then break end
		local node = pop(heap).node
		if not done[node] then
			done[node] = true
			local left = (node.pos - goal.pos).Magnitude
			if left < closestD then closest, closestD = node, left end
			if node == goal then break end
			for _, link in ipairs(linksOf(node)) do
				local nextNode = link.node
				if not done[nextNode] then
					if hidden[nextNode] == nil then hidden[nextNode] = workspace:Raycast(eye, nextNode.pos - eye, params) ~= nil end
					local total = cost[node] + link.cost * (hidden[nextNode] and 1 or 1.35)
					if total < (cost[nextNode] or math.huge) then
						cost[nextNode], came[nextNode] = total, { node = node, kind = link.kind }
						push(heap, { f = total + (nextNode.pos - goal.pos).Magnitude * 1.3, node = nextNode })
					end
				end
			end
			breathe()
		end
	end
	local list, node = {}, done[goal] and goal or closest
	while node do
		local step = came[node]
		table.insert(list, 1, { pos = node.pos, kind = step and step.kind or "walk" })
		node = step and step.node
	end
	return #list > 1 and list or nil, done[goal] == true
end

local function floorBetween(pos, dir, dist, params)
	for k = 3, dist, 3 do
		if not workspace:Raycast(pos + dir * k, Vector3.new(0, -6.5, 0), params) then return false end
	end
	return true
end

local JUMP_SPEED = 27

local function airTime(speed, rise)
	local left = speed * speed - 2 * workspace.Gravity * rise
	return left > 0 and (speed + math.sqrt(left)) / workspace.Gravity or 0
end

local LEAP_AHEAD = { 0, 20, -20, 40, -40 }
local LEAP_AROUND = { 0, 20, -20, 40, -40, 65, -65, 90, -90, 120, -120, 150, -150, 180 }

local function leapPace(left, rise, speed)
	if rise <= 0 then return math.min(left / 0.04, 58) end
	local spare = speed * speed - 2 * workspace.Gravity * rise
	if speed <= 0 or spare <= 0 then return 6 end
	local clearIn = (speed - math.sqrt(spare)) / workspace.Gravity
	return math.min(math.max(left - 4, 0) / math.max(clearIn, 0.02), 58)
end

local function beenThere(spot)
	for i = #chain.hops, 1, -1 do
		local hop = chain.hops[i]
		if os.clock() - hop.at > 4 then
			table.remove(chain.hops, i)
		elseif (hop.pos - spot).Magnitude < 7 then
			return true
		end
	end
	return false
end

local function findLanding(pos, dir, params, angles, fresh)
	local feet = pos.Y - 3
	for _, deg in ipairs(angles) do
		local try = spin(dir, deg)
		local gap = false
		for dist = 2, 27, 1.5 do
			local over = pos + try * dist
			local hit = workspace:Raycast(over + Vector3.new(0, 3.5, 0), Vector3.new(0, -13, 0), params)
			local rise = hit and hit.Position.Y - feet
			if not hit or rise < -6 or hit.Normal.Y < 0.65 then
				gap = true
			elseif gap then
				if dist > airTime(JUMP_SPEED, rise) * 42 then break end
				local deeper = workspace:Raycast(over + try * 1.5 + Vector3.new(0, 3.5, 0), Vector3.new(0, -13, 0), params)
				local reach = deeper and math.abs(deeper.Position.Y - hit.Position.Y) < 1 and dist + 1.5 or dist
				local high = Vector3.new(0, math.max(rise, 0) + 1.5, 0)
				if not workspace:Raycast(hit.Position + Vector3.new(0, 0.3, 0), Vector3.new(0, 4.5, 0), params)
					and not workspace:Spherecast(pos + high, 1.2, try * reach, params)
					and not (fresh and beenThere(hit.Position))
					and not workspace:Raycast(pos, Vector3.new(0, 5, 0), params)
					and not workspace:Spherecast(pos + Vector3.new(0, 5, 0), 1.2, try * reach, params) then
					return { dir = try, top = hit.Position.Y, gap = 0, up = rise, leap = reach }
				end
				break
			end
		end
	end
end

local function routeStep(pos, params)
	local list = chain.route
	if not list then return nil end
	local near, nearD = 1, math.huge
	for i, w in ipairs(list) do
		local d = flat(w.pos - pos).Magnitude + math.abs(w.pos.Y - pos.Y) * 2
		if d < nearD then near, nearD = i, d end
	end
	if nearD > 25 then return nil end
	if near == #list then return list[near] end
	local pick = near + 1
	if list[pick].kind ~= "walk" then
		if flat(list[near].pos - pos).Magnitude > 2.5 and list[pick].kind ~= "drop" then return list[near] end
		return list[pick]
	end
	for i = near + 2, math.min(near + 7, #list) do
		if list[i].kind ~= "walk" then break end
		local off = flat(list[i].pos - pos)
		local dist = off.Magnitude
		if dist > 1 and clearance(pos, off.Unit, params, dist) >= dist - 0.5 and floorBetween(pos, off.Unit, dist, params) then pick = i end
	end
	if pick == near + 1 then
		local off, home = flat(list[pick].pos - pos), flat(list[near].pos - pos).Magnitude
		if off.Magnitude > 1 and home > 1.2 and clearance(pos, off.Unit, params, off.Magnitude) < off.Magnitude - 0.5 then return list[near] end
	end
	return list[pick]
end

local function steer(pos, enemyPos, enemyLook, now, params)
	local off = enemyPos - pos
	local r, rise = flat(off).Magnitude, off.Y
	chain.goalDist = nil
	chain.drop = (rise < -3 or now < (chain.force or 0)) and 60 or 18
	if r < (chain.bestR or math.huge) - 2 or r < cfg.circleDist * 1.8 then chain.bestR, chain.bestAt = r, now end
	if now - (chain.bestAt or now) > 1.2 then chain.force, chain.bestR, chain.bestAt = now + 2, r, now end
	local seen = (r < 4 and math.abs(rise) < 4) or not workspace:Raycast(pos, off, params)
	local facing = flat(enemyLook)
	chain.threat = seen and r > 0.5 and facing.Magnitude > 0.01 and facing.Unit:Dot(flat(off).Unit) < -0.8
	if seen and math.abs(rise) < 5 and now > (chain.force or 0) then
		chain.mode = "dodge"
		if rise > -3 and r <= cfg.circleDist * 1.8 then chain.drop = 9 end
		local want = cfg.circleFlip and dodgeDir(pos, enemyPos, enemyLook, cfg.circleDist) or circleDir(pos, enemyPos, enemyLook, cfg.circleDist, chain.sign)
		return openDir(pos, want, params, math.clamp(r, 5, 9), 1.8)
	end
	chain.mode = "route"
	if rise < -6 and seen then
		local down = r > 0.5 and flat(off).Unit or flat(enemyLook).Unit
		local edge = clearance(pos, down, params, 12)
		if edge >= 12 and hasFloor(pos, down, 12, params) then
			chain.goalDist = math.max(r - 6, 6)
			return down, 0
		end
	end
	local direct = r > 0.5 and flat(off).Unit or flat(enemyLook)
	direct = direct.Magnitude > 0.01 and direct.Unit or Vector3.new(0, 0, -1)
	local step = routeStep(pos, params)
	if step then
		local to = flat(step.pos - pos)
		local dist, up = to.Magnitude, step.pos.Y - pos.Y
		local dir = dist > 0.3 and to.Unit or direct
		chain.goalDist = dist
		if step.kind == "climb" and up > 2 and now > (chain.climbBan or 0) then
			return dir, 0, { dir = dir, top = step.pos.Y - 3, gap = math.max(dist - 1.5, 0), up = up }
		end
		if step.kind == "leap" and dist > 4 then return dir, 0, { dir = dir, top = step.pos.Y - 3, gap = 0, up = up, leap = dist } end
		if step.kind ~= "walk" or dist < 3 then return dir, 0 end
		if dist > 6 and cfg.circleFlip then
			local line = seen and flat(pos - enemyPos).Unit or nil
			for _ = 1, 2 do
				local weave = weaveDir(dir, line)
				if clearance(pos, weave, params, 7) >= 7 and floorBetween(pos, weave, 7, params) then return weave, 0 end
				chain.side = -(chain.side or chain.sign)
			end
		end
		return openDir(pos, dir, params, math.clamp(dist, 3, LOOK_AHEAD), 3)
	end
	if now > (chain.climbBan or 0) then
		local c = climbSpot(pos, direct, math.clamp(r, 3, 14), params)
		if c and (rise > 3 or c.up <= 8) and c.top <= enemyPos.Y + 6 then return direct, 0, c end
	end
	return openDir(pos, direct, params, math.clamp(r, 3, LOOK_AHEAD), 1.8)
end

local function voidUnder(pos, params)
	return workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), params) == nil
end

local function wayOff(pos, want, strict, params)
	local best, bestScore
	local edges = 0
	for deg = 0, 337.5, 22.5 do
		local try = spin(want, deg)
		if not floorBetween(pos, try, 7, params) then
			edges += 1
			local toward = try:Dot(want)
			local room = (not strict or toward > -0.2) and clearance(pos, try, params, 12) or 0
			if room >= 6 then
				local reach = math.min(room - 1, 9)
				local ground = workspace:Raycast(pos + try * reach + Vector3.new(0, 1, 0), Vector3.new(0, -60, 0), params)
				if ground and pos.Y - ground.Position.Y > 5 and (room < 12 or not voidUnder(pos + try * 16, params)) then
					local score = toward * 3 + room * 0.1 - math.max(pos.Y - ground.Position.Y - 20, 0) * 0.05
					if not bestScore or score > bestScore then best, bestScore = try, score end
				end
			end
		end
	end
	return best, edges
end

local function circleTarget(root)
	if not cfg.circle then return nil end
	local best, bestD
	for _, model in ipairs(targets(cfg.aimBots)) do
		local eroot = model:FindFirstChild("HumanoidRootPart")
		local off = eroot and eroot.Position - root.Position
		if off and math.abs(off.Y) < 40 then
			local d = off.Magnitude - (eroot == chain.target and 8 or 0)
			if d <= cfg.circleRange and (not bestD or d < bestD) then best, bestD = eroot, d end
		end
	end
	return best
end

local function askRoute(from, to, now)
	if chain.asking or now - (chain.askedAt or 0) < 0.35 then return end
	chain.asking, chain.askedAt = true, now
	local params = HitDetection.worldOnly()
	local char = LP.Character
	params.CollisionGroup = char and char:FindFirstChild("HumanoidRootPart") and char.HumanoidRootPart.CollisionGroup or "Default"
	task.spawn(function()
		local target = chain.target
		local ok, list = pcall(findRoute, from, to, params)
		chain.asking = false
		if not ok then S.lastError = tostring(list) end
		if ok and list and target == chain.target then chain.route, chain.routeAt = list, os.clock() end
	end)
end

local function keysDir()
	local x = (UIS:IsKeyDown(Enum.KeyCode.D) and 1 or 0) - (UIS:IsKeyDown(Enum.KeyCode.A) and 1 or 0)
	local z = (UIS:IsKeyDown(Enum.KeyCode.W) and 1 or 0) - (UIS:IsKeyDown(Enum.KeyCode.S) and 1 or 0)
	if x == 0 and z == 0 then return nil end
	local ahead = flat(camera.CFrame.LookVector)
	if ahead.Magnitude < 0.01 then return nil end
	ahead = ahead.Unit
	local dir = ahead * z + Vector3.new(-ahead.Z, 0, ahead.X) * x
	return dir.Magnitude > 0.01 and dir.Unit or nil
end

local function onFloor(pos, params)
	return workspace:Raycast(pos, Vector3.new(0, -4.5, 0), params) ~= nil
end

local function snapAway(root, eroot, line, keys, now)
	if now < (chain.snapNext or 0) or eroot.CFrame.LookVector:Dot((root.Position - eroot.Position).Unit) < 0.98 then return false end
	local across = sideOf(line)
	local heading = root.AssemblyLinearVelocity:Dot(across) > 0 and 1 or -1
	local side = math.random() < 0.65 and -heading or heading
	if keys and keys:Dot(across * side) < -0.25 then side = -side end
	chain.sign, chain.side, chain.fake = side, side, false
	chain.leanFrom, chain.leanTo = 90, 60 + math.random() * 25
	chain.lean, chain.legAt = 90, now
	chain.dodgeEnd = now + 0.12 + math.random() * 0.14
	chain.driftEnd = now + 0.5 + math.random() * 0.6
	chain.snapNext = chain.dodgeEnd + 0.08 + math.random() * 0.25
	chain.snapped = true
	return true
end

local function chainDir(root)
	local now = os.clock()
	chain.tight, chain.wantClimb, chain.mode = false, nil, nil
	local ahead = flat(camera.CFrame.LookVector)
	ahead = ahead.Magnitude > 0.01 and ahead.Unit or flat(root.CFrame.LookVector).Unit
	local keys = keysDir()
	local switched = false
	if cfg.circle and cfg.circleFlip and now >= (chain.dodgeEnd or 0) then
		pickDodge(now)
		switched = true
	end
	curveLean(now)
	local changed = keys and (not chain.lastKeys or chain.lastKeys:Dot(keys) < 0.9)
	chain.lastKeys = keys
	if changed and cfg.keysWin and cfg.circle and cfg.circleFlip then switched = true end
	local params = HitDetection.worldOnly()
	params.CollisionGroup = root.CollisionGroup
	local eroot = circleTarget(root)
	local line
	if eroot and cfg.circleFlip and not workspace:Raycast(root.Position, eroot.Position - root.Position, params) then
		line = flat(root.Position - eroot.Position)
		line = line.Magnitude > 0.5 and line.Unit or nil
		if line and snapAway(root, eroot, line, cfg.keysWin and keys or nil, now) then switched = true end
	end
	if chain.freeUntil and now < chain.freeUntil then return chain.freeDir, switched end
	if not cfg.circle or (cfg.keysWin and keys) then
		chain.target = nil
		if chain.climb and not (keys and chain.climb.leap and chain.climb.dir:Dot(keys) > 0.3) then chain.climb = nil end
		if not keys or not cfg.circle or not cfg.circleFlip then return keys or ahead, false end
		if not chain.climb and onFloor(root.Position, params) and not floorBetween(root.Position, keys, 6, params) then
			chain.wantClimb = findLanding(root.Position, keys, params, LEAP_AHEAD)
			return chain.wantClimb and chain.wantClimb.dir or keys, switched
		end
		for _ = 1, 2 do
			local weave = weaveDir(keys, line)
			if clearance(root.Position, weave, params, 6) >= 6 then return weave, switched end
			chain.side = -(chain.side or chain.sign)
		end
		local glide = openDir(root.Position, keys, params, 5, 3)
		return glide:Dot(keys) > -0.1 and glide or keys, switched
	end
	if eroot ~= chain.target then
		chain.target = eroot
		chain.route, chain.bestR, chain.bestAt, chain.force = nil, nil, now, 0
		if eroot then
			local out = flat(root.Position - eroot.Position)
			chain.sign = Vector3.new(-out.Z, 0, out.X):Dot(eroot.CFrame.LookVector) <= 0 and 1 or -1
		end
	end
	local open, turned, climb
	if eroot then
		if chain.route and now - chain.routeAt > 2 then chain.route = nil end
		open, turned, climb = steer(root.Position, eroot.Position, eroot.CFrame.LookVector, now, params)
		if chain.mode == "route" then askRoute(root.Position, eroot.Position, now) end
		chain.wantClimb = climb
	else
		chain.drop = 9
		open, turned = openDir(root.Position, cfg.circleFlip and weaveDir(ahead) or ahead, params, 9, 1.8)
	end
	if chain.mode ~= "route" and not chain.climb and onFloor(root.Position, params) and not floorBetween(root.Position, open, 6, params) then
		local spot = findLanding(root.Position, open, params, LEAP_AHEAD, true)
		if not spot then
			chain.drop = 60
			if not hasFloor(root.Position, open, 9, params) then
				open, turned = openDir(root.Position, open, params)
				if not hasFloor(root.Position, open, 9, params) then spot = findLanding(root.Position, open, params, LEAP_AROUND) end
			end
		end
		if spot then
			chain.wantClimb = spot
			return spot.dir, switched
		end
	end
	local heading = flat(root.AssemblyLinearVelocity)
	chain.tight = chain.mode == "route" or (heading.Magnitude > 5 and (clearance(root.Position, heading.Unit, params) < 11 or not hasFloor(root.Position, heading.Unit, LOOK_AHEAD, params)))
	if voidUnder(root.Position, params) then
		if chain.safe and not chain.climb then
			local back = flat(chain.safe - root.Position)
			if back.Magnitude > 0.5 then
				chain.mode, chain.tight, chain.goalDist, chain.wantClimb = "route", true, 40, nil
				return back.Unit, false
			end
		end
	else
		chain.safe = root.Position
	end
	if chain.mode ~= "route" and turned > 60 and now - chain.flipAt > 0.6 then
		chain.sign, chain.flipAt = -chain.sign, now
	end
	return open, switched
end

local function crouchTap(down)
	if chain.crouched == down or not GunModule.triggerCrouchSlide then return end
	chain.crouched = down
	GunModule.triggerCrouchSlide(down and Enum.UserInputState.Begin or Enum.UserInputState.End)
end

local function between(low, high)
	return low + math.random() * (high - low)
end

local STYLES = {
	burst = { slide = { 0.05, 0.12 }, tap = { 0.03, 0.08 }, feint = 0.3, taps = 1 },
	carve = { slide = { 0.2, 0.42 }, tap = { 0.06, 0.13 }, feint = 0.35, taps = 0 },
	hop = { slide = { 0.04, 0.08 }, tap = { 0.1, 0.22 }, feint = 0, taps = 2 },
}
local STYLE_NAMES = { "burst", "burst", "carve", "carve", "hop" }

local function rollTempo()
	local now = os.clock()
	if not chain.style or now > chain.styleEnd then
		chain.style, chain.styleEnd = STYLE_NAMES[math.random(#STYLE_NAMES)], now + between(0.6, 1.8)
	end
	local style, pace = STYLES[chain.style], cfg.dodgeTime / 0.12
	chain.slideFor = pace * between(style.slide[1], style.slide[2])
	chain.feint = math.random() < style.feint
	chain.tapAt = between(style.tap[1], style.tap[2])
	chain.tapGap = between(0.025, 0.05)
	chain.tapCount = math.random(1, cfg.chainTaps + style.taps)
	chain.airSpeed = between(50, 62)
end

local function setChainState(state)
	chain.state, chain.since, chain.taps = state, os.clock(), 0
	if state == "slide" or not chain.tapAt then rollTempo() end
end

local function tapCrouch(now)
	local tap = math.floor((now - chain.since - chain.tapAt) / chain.tapGap)
	if tap >= 0 and chain.taps < chain.tapCount * 2 - 1 and tap >= chain.taps then
		crouchTap(chain.taps % 2 == 0)
		chain.taps += 1
	end
end

S.chain, S.move = chain, move

local function stopChain()
	if not chain.active then return end
	chain.active, chain.target, chain.move, chain.climb, chain.route = false, nil, nil, nil, nil
	chain.kickUntil, chain.kick, chain.stuckPos, chain.freeUntil, chain.camp = nil, nil, nil, nil, nil
	pcall(crouchTap, false)
	if move.slideFn and debug.getupvalue(move.slideFn, 1) == true and GunModule.cancelSlide then pcall(GunModule.cancelSlide) end
	setChainState("ground")
end

local function chainKeyDown()
	local key = Enum.KeyCode[cfg.chainKey]
	return key and UIS:IsKeyDown(key) and not UIS:GetFocusedTextBox()
end

local function wallJump()
	local tryWall = GunModule.airJump and debug.getupvalue(GunModule.airJump, 3)
	return type(tryWall) == "function" and fromMovement(tryWall) and tryWall() or false
end

local function climbStep(c, root, now, sliding, grounded)
	local over = root.Position.Y - 3 > c.top + 0.3
	local vel = root.AssemblyLinearVelocity
	local lost = not over and not c.leap and vel.Y < -12
	local there = c.leap and flat(c.goal - root.Position).Magnitude < 2.5 and now - c.at > 0.08
	if now - c.at > 3 or lost or (grounded and (there or now - c.at > 0.25)) then
		if not over and not (grounded and root.Position.Y - 3 > c.top - 1) then chain.climbBan = now + 1 end
		chain.climb = nil
		return false
	end
	if sliding then GunModule.cancelSlide() end
	local limit = cfg.chainWalls and (cfg.noWallLimit and cfg.climbJumps or math.min(cfg.climbJumps, 1)) or 0
	if not c.leap and not over and vel.Y < 6 and c.jumps < limit and now - c.wallAt > 0.15 then
		c.wallAt = now
		if wallJump() then
			c.jumps += 1
			vel = root.AssemblyLinearVelocity
		end
	end
	local pace = over and 30 or 16
	if c.leap then
		local left = flat(c.goal - root.Position)
		if left.Magnitude > 1 then c.dir = left.Unit end
		local rise = c.top + 3.3 - root.Position.Y
		pace = leapPace(left.Magnitude, rise, now - c.at < 0.1 and math.max(vel.Y, JUMP_SPEED) or vel.Y)
		if left.Magnitude < 2 and rise < 0 then vel = Vector3.new(vel.X, math.min(vel.Y, -45), vel.Z) end
	end
	local push = c.dir * pace
	root.AssemblyLinearVelocity = Vector3.new(push.X, vel.Y, push.Z)
	chain.move = c.dir
	return true
end

local KICK_REACH = 6

local function kickParams()
	local params = HitDetection.worldOnly()
	params.CollisionGroup = "Default"
	return params
end

local function kickWall(pos, want, params)
	local best, bestScore
	for deg = 0, 330, 30 do
		local look = spin(want, deg)
		local hit = workspace:Raycast(pos, look * KICK_REACH, params)
		if hit and math.abs(hit.Normal.Y) < 0.25 then
			local out = flat(hit.Normal).Unit
			local gap = flat(pos - hit.Position):Dot(out)
			local facing = math.abs(want:Dot(out))
			local score = -gap - facing * 5
			if facing < 0.75 and (not bestScore or score > bestScore)
				and workspace:Raycast(pos + Vector3.new(0, 3.5, 0), out * -(gap + 1.5), params)
				and not workspace:Raycast(pos, Vector3.new(0, 5, 0), params)
				and not voidUnder(hit.Position + out * 9 + want * 5, params) then
				best, bestScore = out, score
			end
		end
	end
	return best
end

local function kickStep(k, root, want, now, sliding, grounded)
	local vel = root.AssemblyLinearVelocity
	local params = kickParams()
	local hit = workspace:Raycast(root.Position, k.out * -(KICK_REACH + 4), params)
	local turnedAway = cfg.keysWin and chain.lastKeys and math.abs(chain.lastKeys:Dot(k.out)) > 0.8
	if not hit or turnedAway or now - k.at > 0.35 or (grounded and now - k.at > 0.2) then
		chain.kick = nil
		return false
	end
	if sliding then GunModule.cancelSlide() end
	local along = want - k.out * want:Dot(k.out)
	along = along.Magnitude > 0.1 and along.Unit or Vector3.zero
	if (root.Position - hit.Position):Dot(k.out) < 3.2 and not grounded then
		root.AssemblyLinearVelocity = along * 38 + Vector3.new(0, vel.Y, 0)
		chain.kick = nil
		if wallJump() then
			chain.walls += 1
			chain.wallAt, chain.kickUntil, chain.kickDir = now, now + 0.12, (k.out + along * 1.2).Unit
			chain.kickBan = now + between(2.5, 5)
			root.AssemblyLinearVelocity = chain.kickDir * 58 + Vector3.new(0, 28, 0)
			setChainState("air")
		else
			chain.kickBan = now + 0.8
		end
		return true
	end
	local push = (along * 0.6 - k.out).Unit * 55
	root.AssemblyLinearVelocity = Vector3.new(push.X, vel.Y, push.Z)
	chain.move = push.Unit
	return true
end

local function tryKick(root, hum, want, now, sliding, grounded)
	if not cfg.chainWalls or chain.wantClimb or chain.walls >= 1 or now < (chain.kickBan or 0) or now < (chain.kickLook or 0) then return false end
	if chain.mode == "route" and (chain.goalDist or 0) < 12 then return false end
	chain.kickLook = now + 0.08
	local params = kickParams()
	local out = kickWall(root.Position, want, params)
	if not out then return false end
	chain.kick = { out = out, at = now }
	crouchTap(false)
	setChainState("air")
	if grounded then
		if sliding then GunModule.slideJump() end
		GunModule.jump(hum)
	end
	return true
end

local function breakFree(root, now)
	local params = HitDetection.worldOnly()
	params.CollisionGroup = root.CollisionGroup
	local keys = cfg.keysWin and chain.lastKeys
	local best, bestScore
	for deg = 0, 345, 15 do
		local try = spin(Vector3.new(0, 0, -1), deg)
		if not keys or try:Dot(keys) > -0.2 then
			local room = clearance(root.Position, try, params, 14)
			local score = room + (keys and try:Dot(keys) * 4 or 0) + math.random() * 3 - (floorBetween(root.Position, try, 6, params) and 0 or 8)
			if room > 3 and (not bestScore or score > bestScore) then best, bestScore = try, score end
		end
	end
	if not best then return end
	chain.climb, chain.kick, chain.route = nil, nil, nil
	chain.freeDir, chain.freeUntil = best, now + 0.35
	chain.climbBan, chain.kickBan = now + 1, math.max(chain.kickBan or 0, now + 1)
	chain.slideFor = 0
end

local function watchStuck(root, now)
	if not chain.stuckPos or (root.Position - chain.stuckPos).Magnitude > 4 then
		chain.stuckPos, chain.stuckAt = root.Position, now
	elseif now - chain.stuckAt > 0.3 then
		chain.stuckPos, chain.stuckAt = root.Position, now
		breakFree(root, now)
	end
end

local function leaveLedge(root, hum, now)
	local spot = chain.camp
	if not spot or flat(root.Position - spot.pos).Magnitude > 11 or math.abs(root.Position.Y - spot.pos.Y) > 9 then
		chain.camp = { pos = root.Position, at = now }
		return
	end
	if now - spot.at < 0.9 or now < (spot.nextLook or 0) or chain.climb or hum.FloorMaterial == Enum.Material.Air then return end
	spot.nextLook = now + 0.15
	local params = HitDetection.worldOnly()
	params.CollisionGroup = root.CollisionGroup
	local keys = cfg.keysWin and chain.lastKeys
	local want = keys or flat(camera.CFrame.LookVector)
	local eroot = not keys and chain.target
	if eroot then
		local off = eroot.Position - root.Position
		if flat(off).Magnitude < 14 and math.abs(off.Y) < 5 then return end
		want = flat(off)
	end
	if want.Magnitude < 0.01 then return end
	local out, edges = wayOff(root.Position, want.Unit, keys and true or false, params)
	if not out or edges < 4 then return end
	chain.camp, chain.kick, chain.route, chain.wantClimb = nil, nil, nil, nil
	chain.freeDir, chain.freeUntil = out, now + 0.5
	chain.climbBan, chain.kickBan = now + 0.6, math.max(chain.kickBan or 0, now + 0.6)
	chain.slideFor, chain.feint = 0, false
end

local function chainStep(dt)
	local char = LP.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not cfg.chain or not chainKeyDown() or not hum or not root or hum.Health <= 0 or LP:GetAttribute(WatchState.MATCH_FROZEN) then return stopChain() end
	if not move.slideFn then applySlides() end
	local slide = move.slideFn
	if not slide or typeof(debug.getupvalue(slide, 27)) ~= "Vector3" or type(debug.getupvalue(slide, 2)) ~= "boolean" or type(debug.getupvalue(slide, 4)) ~= "number" then return stopChain() end
	if not chain.active then
		chain.active, chain.walls = true, 0
		setChainState("ground")
	end
	watchStuck(root, os.clock())
	if cfg.circle and cfg.circleFlip then leaveLedge(root, hum, os.clock()) end
	local dir, switched = chainDir(root)
	chain.move = dir
	chain.steps += 1
	local now = os.clock()
	local sliding = debug.getupvalue(slide, 1) == true
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if chain.snapped then
		chain.snapped = false
		if sliding then
			chain.slideFor = math.min(chain.slideFor or 0, now - chain.since)
		elseif not grounded and chain.taps == 0 then
			chain.tapAt = now - chain.since
		end
	end
	local locked = chain.tight or (cfg.circle and cfg.keysWin and chain.lastKeys ~= nil)
	local alpha = locked and 1 or 1 - math.exp(-dt * 12)

	if chain.climb and climbStep(chain.climb, root, now, sliding, grounded) then return end
	if grounded and now - chain.wallAt > 0.2 then chain.walls = 0 end
	if chain.kick and kickStep(chain.kick, root, dir, now, sliding, grounded) then return end
	if now < (chain.kickUntil or 0) and not grounded then
		chain.move = chain.kickDir
		return
	end
	if tryKick(root, hum, cfg.keysWin and chain.lastKeys or dir, now, sliding, grounded) then return end
	local c = chain.wantClimb
	if c and grounded and c.gap < (sliding and 9 or 5) then
		c.at, c.jumps, c.wallAt = now, 0, now
		if c.leap then
			c.goal = root.Position + c.dir * c.leap
			table.insert(chain.hops, { pos = root.Position - Vector3.new(0, 3, 0), at = now })
		end
		chain.climb = c
		crouchTap(false)
		setChainState("air")
		if sliding then GunModule.slideJump() end
		GunModule.jump(hum)
		return
	end

	if chain.mode == "route" and not grounded then
		if sliding then GunModule.cancelSlide() end
		if chain.state ~= "air" then setChainState("air") end
		tapCrouch(now)
		local push = dir * math.clamp((chain.goalDist or 8) * 8, 14, 55)
		root.AssemblyLinearVelocity = Vector3.new(push.X, root.AssemblyLinearVelocity.Y, push.Z)
		return
	end

	if sliding then
		if chain.state ~= "slide" then
			setChainState("slide")
		end
		crouchTap(false)
		local dodging = cfg.circle and cfg.circleFlip
		local vel = flat(debug.getupvalue(slide, 27))
		if vel.Magnitude > 1 then
			local turned = vel.Unit:Lerp(dir, switched and 1 or alpha)
			if turned.Magnitude > 0.05 then debug.setupvalue(slide, 27, turned.Unit * (dodging and math.max(vel.Magnitude, 45) or vel.Magnitude)) end
		end
		local length = dodging and chain.slideFor or cfg.chainSlide
		if now - chain.since >= length then
			if grounded and dodging and chain.feint then
				local speed = math.max(vel.Magnitude, 50)
				GunModule.cancelSlide()
				debug.setupvalue(slide, 2, true)
				debug.setupvalue(slide, 4, 0)
				slide()
				if debug.getupvalue(slide, 1) == true then debug.setupvalue(slide, 27, dir * speed) end
				setChainState("slide")
			elseif grounded and (chain.mode ~= "route" or (chain.goalDist or 0) > 8) then
				setChainState("air")
				GunModule.slideJump()
				GunModule.jump(hum)
			elseif not grounded and now - chain.since > length + 0.25 then
				GunModule.cancelSlide()
				setChainState("air")
			end
		end
		return
	end

	if grounded and (chain.state ~= "air" or now - chain.since > 0.12) then
		chain.state = "ground"
		debug.setupvalue(slide, 2, true)
		debug.setupvalue(slide, 4, 0)
		slide()
		if debug.getupvalue(slide, 1) == true then
			local speed = flat(debug.getupvalue(slide, 27)).Magnitude
			debug.setupvalue(slide, 27, dir * speed)
		end
		return
	end

	if grounded then return end
	if chain.state ~= "air" then setChainState("air") end
	local vel = root.AssemblyLinearVelocity
	local speed = flat(vel).Magnitude
	if speed > 1 then
		if cfg.circle and cfg.circleFlip then speed = math.max(speed, chain.airSpeed or 50) end
		local turned = flat(vel).Unit:Lerp(dir, (switched or locked) and 1 or alpha * 0.6)
		if turned.Magnitude > 0.05 then
			turned = turned.Unit * speed
			root.AssemblyLinearVelocity = Vector3.new(turned.X, vel.Y, turned.Z)
		end
	end
	tapCrouch(now)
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

local mc = moveTab:Section({ name = "Slide Chain", side = "left" })
mc:Toggle({ name = "Slide Chain (hold key)", default = cfg.chain, Callback = setCfg("chain") })
mc:Dropdown({ name = "Chain Key", items = { "X", "Z", "T", "G", "LeftAlt" }, default = cfg.chainKey, Callback = setCfg("chainKey") })
mc:Slider({ name = "Slide Time (seconds)", min = 0.08, max = 0.5, default = cfg.chainSlide, decimals = 2, Callback = setCfg("chainSlide") })
mc:Slider({ name = "Crouch Taps In Air", min = 1, max = 4, default = cfg.chainTaps, decimals = 0, Callback = setCfg("chainTaps") })
mc:Toggle({ name = "Wall Jump Off Nearby Walls", default = cfg.chainWalls, Callback = setCfg("chainWalls") })
mc:Label({ name = "Hold the key to slide, jump, crouch-cancel and slide again without stopping. You steer it with WASD unless Circle Enemy is on. Shorter slide time means faster chains." })
local cc = moveTab:Section({ name = "Circle Enemy", side = "right" })
cc:Toggle({ name = "Circle Enemy While Chaining", default = cfg.circle, Callback = setCfg("circle") })
cc:Slider({ name = "Circle Distance (studs)", min = 5, max = 20, default = cfg.circleDist, decimals = 0, Callback = setCfg("circleDist") })
cc:Slider({ name = "Start Range (studs)", min = 15, max = 250, default = cfg.circleRange, decimals = 0, Callback = setCfg("circleRange") })
cc:Toggle({ name = "Dodge With Crouch Cancels", default = cfg.circleFlip, Callback = setCfg("circleFlip") })
cc:Slider({ name = "Dodge Speed (lower is faster)", min = 0.08, max = 0.4, default = cfg.dodgeTime, decimals = 2, Callback = setCfg("dodgeTime") })
cc:Slider({ name = "Max Wall Climb Jumps", min = 0, max = 4, default = cfg.climbJumps, decimals = 0, Callback = setCfg("climbJumps") })
cc:Toggle({ name = "My WASD Keys Take Over", default = cfg.keysWin, Callback = setCfg("keysWin") })
cc:Toggle({ name = "Keep Enemy In View", default = cfg.circleLook, Callback = setCfg("circleLook") })
cc:Label({ name = "Needs Slide Chain on. Hold the chain key and aim: it slides, jumps, cancels with C and changes direction at random moments so nobody can read the rhythm, then cuts in behind the nearest enemy. The moment an enemy aims right at you, it snaps the other way. It learns the map around you and climbs, drops or leaps when it has to. With My WASD Keys Take Over on, any direction key you hold decides where you go and it weaves around that. More than one wall climb jump needs No Wall Jump Limit, and long climbs can look like flying." })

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
	cfg.chain = false
	pcall(stopChain)
	pcall(function() RunService:UnbindFromRenderStep("EzeRushMove") end)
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
	connect(RunService.Heartbeat, function(dt)
		if cfg.chain or chain.active then
			local ok, err = pcall(chainStep, dt)
			if not ok then
				S.lastError = tostring(err)
				stopChain()
			end
		end
		if cfg.trigger or trig.held then triggerStep() end
		if cfg.noWallLimit or cfg.noSlideCd then pcall(movementStep) end
		if cfg.autoBhop or move.bhop then bhopStep() end
		if cfg.speedBoost or move.boosted then pcall(speedStep) end
		if okMelee and (cfg.autoBackstab or cfg.backSpoof) then
			bs.tick = (bs.tick or 0) + 1
			if bs.tick % 3 == 0 then backstabStep() end
		end
	end)
	RunService:BindToRenderStep("EzeRushMove", Enum.RenderPriority.Input.Value + 1, guard(function()
		if alive() and chain.active and chain.move then LP:Move(chain.move, false) end
	end))
	connect(RunService.RenderStepped, function()
		if not fovCircle then return end
		fovCircle.Visible = cfg.aim and cfg.showFov
		if fovCircle.Visible then
			fovCircle.Position = camera.ViewportSize / 2
			fovCircle.Radius = fovSize()
		end
	end)
	connect(LP.CharacterAdded, function() stopChain() releaseTrigger() S.target = nil end)
end

task.spawn(function()
	local tick = 0
	while alive() do
		if okMods and cfg.chain and cfg.circle and not chain.active and tick % 5 == 0 then
			pcall(function()
				local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
				local eroot = root and circleTarget(root)
				if eroot then askRoute(root.Position, eroot.Position, os.clock()) end
			end)
		end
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
				if cfg.slideBoost or cfg.chain or move.slideFn then pcall(applySlides) end
			end
			if S.lastError then
				pcall(function() statusLabel:set("Last error: " .. S.lastError) end)
			elseif cfg.chain and not move.slideFn then
				pcall(function() statusLabel:set("Slide Chain is waiting for the game's slide function.") end)
			end
		end
		task.wait(0.2)
	end
end)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeRUSHQueued then
	G.EzeRUSHQueued = true
	pcall(qot, 'if not game:IsLoaded() then game.Loaded:Wait() end task.wait(4) if not getgenv().EzeRUSH then loadstring(game:HttpGet("' .. REPO .. 'loader.lua"))() end')
end
