local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeAkayukiToken = TOKEN
if G.EzeAkayuki and G.EzeAkayuki.Unload then pcall(G.EzeAkayuki.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local S = { cfg = {}, conns = {} }
local cfg = S.cfg
G.EzeAkayuki = S
local function alive() return G.EzeAkayuki == S and G.EzeAkayukiToken == TOKEN end

local CFG_FILE = "eze_akayuki.json"
local defaults = {
	espPlayers = false, espBots = false, espNames = true, espStats = true, espLockWarn = true,
	espMaxDist = 600, fullbright = false, noFog = false,
	autoAttack = false, autoParry = false, autoGuard = false, noStun = false, autoCounter = false, autoDraw = false, autoLock = false,
	targetBots = true, fastSword = false, swordSpeed = 1.45, atkRange = 9.5, slashRange = 8, drawRange = 13, dashDraw = false, parryRange = 9,
}
local saved = {}
pcall(function() saved = HttpService:JSONDecode(readfile(CFG_FILE)) end)
for k, v in pairs(defaults) do
	if saved[k] ~= nil and type(saved[k]) == type(v) then cfg[k] = saved[k] else cfg[k] = v end
end
local function save() pcall(writefile, CFG_FILE, HttpService:JSONEncode(cfg)) end

local BLOOD_MAX = 200
local POISE_MAX = 100

local espFolder = Instance.new("Folder")
espFolder.Name = "EzeAkayukiESP"
espFolder.Parent = gethui and gethui() or game:GetService("CoreGui")

local tags = {}

local function clearTag(model)
	local t = tags[model]
	if not t then return end
	pcall(function() t.hl:Destroy() end)
	pcall(function() t.bb:Destroy() end)
	tags[model] = nil
end

local function makeTag(model)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 0.75
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = model
	hl.Parent = espFolder
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(200, 44)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.LightInfluence = 0
	bb.Parent = espFolder
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextStrokeTransparency = 0.4
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.RichText = true
	lbl.Parent = bb
	local t = { hl = hl, bb = bb, lbl = lbl }
	tags[model] = t
	return t
end

local function targets()
	local list = {}
	if cfg.espPlayers then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and p.Character then list[p.Character] = p end
		end
	end
	if cfg.espBots then
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and m.Name:match("^Dummy%d+$") and m:FindFirstChildOfClass("Humanoid") then list[m] = false end
		end
	end
	return list
end

local function bar(v, max)
	return math.floor(math.clamp((v or 0) / max, 0, 1) * 100 + 0.5)
end

local function updateESP()
	local myChar = LP.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	local want = targets()
	for model in pairs(tags) do
		if want[model] == nil or not model.Parent then clearTag(model) end
	end
	for model, plr in pairs(want) do
		local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
		local blood = model:GetAttribute("Blood")
		local dist = (root and myRoot) and (root.Position - myRoot.Position).Magnitude or 0
		if not root or (blood and blood <= 0) or dist > cfg.espMaxDist then
			clearTag(model)
		else
			local t = tags[model] or makeTag(model)
			local lockedOnMe = plr and model:GetAttribute("LockedOnto") == LP.UserId
			local isTarget = S.lockedTarget and S.lockedTarget() == model
			local color = isTarget and Color3.fromRGB(190, 90, 255)
				or not plr and Color3.fromRGB(255, 200, 90)
				or (cfg.espLockWarn and lockedOnMe) and Color3.fromRGB(255, 40, 40)
				or Color3.fromRGB(90, 170, 255)
			t.hl.FillColor = color
			t.hl.OutlineColor = color
			t.bb.Adornee = model:FindFirstChild("Head") or root
			local lines = {}
			if cfg.espNames then
				lines[#lines + 1] = (plr and plr.DisplayName or model.Name) .. string.format(" [%dm]", dist)
			end
			if cfg.espStats then
				lines[#lines + 1] = string.format("Blood %d%%  Poise %d%%", bar(blood, BLOOD_MAX), bar(model:GetAttribute("Poise"), POISE_MAX))
			end
			if cfg.espLockWarn and lockedOnMe then
				lines[#lines + 1] = '<font color="#ff4040">LOCKED ON YOU</font>'
			end
			t.lbl.Text = table.concat(lines, "\n")
			t.bb.Enabled = #lines > 0
		end
	end
end

local lightBackup
local function applyLighting()
	if cfg.fullbright or cfg.noFog then
		if not lightBackup then
			lightBackup = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient, atmos = {} }
			for _, a in ipairs(Lighting:GetChildren()) do
				if a:IsA("Atmosphere") then lightBackup.atmos[a] = a.Density end
			end
		end
		if cfg.fullbright then
			Lighting.Brightness = 2
			Lighting.ClockTime = 13
			Lighting.Ambient = Color3.fromRGB(170, 170, 170)
			Lighting.OutdoorAmbient = Color3.fromRGB(170, 170, 170)
		end
		if cfg.noFog then
			Lighting.FogEnd = 1e6
			for _, a in ipairs(Lighting:GetChildren()) do
				if a:IsA("Atmosphere") then a.Density = 0 end
			end
		end
	elseif lightBackup then
		for k, v in pairs(lightBackup) do
			if k == "atmos" then
				for a, d in pairs(v) do pcall(function() a.Density = d end) end
			else
				pcall(function() Lighting[k] = v end)
			end
		end
		lightBackup = nil
	end
end

local espTick = 0
table.insert(S.conns, RunService.Heartbeat:Connect(function(dt)
	if not alive() then return end
	espTick += dt
	if espTick >= 0.1 then
		espTick = 0
		pcall(updateESP)
	end
end))
RunService:BindToRenderStep("EzeAkayukiLight", Enum.RenderPriority.Last.Value, function()
	if alive() then pcall(applyLighting) end
end)

local LOCKED = { ClockTime = "fullbright", Ambient = "fullbright", OutdoorAmbient = "fullbright", Brightness = "fullbright", FogEnd = "noFog" }
if hookmetamethod and not G.EzeAkayukiLightHook then
	G.EzeAkayukiLightHook = true
	local old
	old = hookmetamethod(game, "__newindex", function(self, k, v)
		local s = G.EzeAkayuki
		if s and self == Lighting and LOCKED[k] and s.cfg[LOCKED[k]] and not checkcaller() then return end
		return old(self, k, v)
	end)
end

local RS = game:GetService("ReplicatedStorage")
local M
local function mods()
	if M then return M end
	if LP:GetAttribute("Loaded") ~= true then return nil end
	local Client = LP:FindFirstChild("PlayerScripts") and LP.PlayerScripts:FindFirstChild("Client")
	if not Client then return nil end
	local ok, res = pcall(function()
		return {
			SC = require(Client.SwordController), SS = require(Client.SwordSteer), CL = require(Client.CameraLock), Dash = require(Client.Dash), HG = require(Client.HitGuess),
			Sim = require(RS.Shared.SwordSim), Body = require(RS.Shared.Body), Hip = require(RS.Shared.HipSwap),
			Cfg = require(RS.Shared.SwordConfig),
		}
	end)
	pcall(setthreadidentity, 8)
	if ok then M = res end
	return M
end

local steerBase
local function applySpeed()
	if not M then return end
	local st = M.Cfg.Steer
	if not steerBase then steerBase = { MaxSpeed = st.MaxSpeed, Accel = st.Accel, Follow = st.Follow, EdgeFollow = st.EdgeFollow } end
	local mult = (cfg.fastSword and alive()) and math.clamp(cfg.swordSpeed, 1, 3) or 1
	for k, v in pairs(steerBase) do st[k] = v * mult end
end

local function enemies()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local c = p ~= LP and p.Character
		if c and (c:GetAttribute("Blood") or 1) > 0 and c:FindFirstChild("HumanoidRootPart") then list[#list + 1] = c end
	end
	if cfg.targetBots then
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and m.Name:match("^Dummy%d+$") and (m:GetAttribute("Blood") or 0) > 0 and m:FindFirstChild("HumanoidRootPart") then list[#list + 1] = m end
		end
	end
	return list
end

local function mirrored(SC)
	if SC.swapAt then return SC.swapMirror end
	local ok, v = pcall(M.Hip.mirrored, SC.character)
	return ok and v
end

local function anglesTo(SC, pos)
	local root = SC.root
	local base = SC.lastBase or (root.CFrame * Vector3.new(1, 0.5, -0.5))
	local v = root.CFrame:VectorToObjectSpace(pos - base)
	if mirrored(SC) then v = Vector3.new(-v.X, v.Y, v.Z) end
	if v.Magnitude < 0.3 then return nil end
	v = v.Unit
	return math.atan2(v.X, -v.Z), math.asin(math.clamp(v.Y, -1, 1))
end

local function steerTo(SC, yaw, pitch)
	local old = SC.cursor
	M.SS.cursorTo(yaw, pitch)
	local ok, a = pcall(function() return M.Body.bladeDirection(old.X, old.Y):Angle(M.Body.bladeDirection(SC.cursor.X, SC.cursor.Y)) end)
	if ok then
		pcall(M.Sim.steered, SC.sim, a)
		pcall(M.Sim.steered, SC.sim2, a)
	end
end

local combat = { phase = nil, side = 1, nextAt = 0 }
S.combat = combat

local function canSteer(SC)
	return SC.engaged and not SC.sheathed and SC.root and SC.character and not SC.isStaggered()
		and (SC.character:FindFirstChildOfClass("Humanoid") or {}).Health ~= 0
end

local function lockedTarget()
	local t = M and M.CL.getTarget()
	if t and t.Parent and t:FindFirstChild("HumanoidRootPart") and (t:GetAttribute("Blood") or 1) > 0 then return t end
	return nil
end
S.lockedTarget = lockedTarget

local function nearestEnemy(SC, range)
	local myPos = SC.root.Position
	local locked = lockedTarget()
	if locked then
		return (locked.HumanoidRootPart.Position - myPos).Magnitude <= range and locked or nil
	end
	local best, bd
	for _, m in ipairs(enemies()) do
		local d = (m.HumanoidRootPart.Position - myPos).Magnitude
		if d <= range and (not bd or d < bd) then best, bd = m, d end
	end
	return best
end

local function bladeOf(model)
	local k = model:FindFirstChild("Katana")
	local tip = k and k:FindFirstChild("Kissaki")
	local base = k and (k:FindFirstChild("Habaki") or k:FindFirstChild("Tsuba"))
	return tip, base
end

local track = {}
combat.track = track

local function updateTrack(dt, myPos)
	for m in pairs(track) do
		if not m.Parent then track[m] = nil end
	end
	for _, m in ipairs(enemies()) do
		local root = m.HumanoidRootPart
		local tip, base = bladeOf(m)
		if tip and base and (root.Position - myPos).Magnitude <= cfg.parryRange + 6 then
			local st = track[m] or {}
			track[m] = st
			local tp, bp = tip.Position, base.Position
			if st.tip and dt > 0 then
				local v, bv = (tp - st.tip) / dt, (bp - st.base) / dt
				st.vel = st.vel and st.vel:Lerp(v, 0.6) or v
				st.bvel = st.bvel and st.bvel:Lerp(bv, 0.6) or bv
			end
			st.tip, st.base = tp, bp
			st.rootVel = root.AssemblyLinearVelocity
			st.speed = st.vel and st.vel.Magnitude or 0
			if st.speed > 12 then st.swingAt = os.clock() end
		else
			track[m] = nil
		end
	end
end

local function segPoint(p, a, b)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	local q = a + ab * t
	return (q - p).Magnitude, q
end

local function predicted(st, t)
	return st.tip + (st.vel or Vector3.zero) * t, st.base + (st.bvel or Vector3.zero) * t
end

local function threat(SC)
	local chest = SC.root.Position + Vector3.new(0, 0.6, 0)
	local head = chest + Vector3.new(0, 1.3, 0)
	local best
	for m, st in pairs(track) do
		if st.vel and st.speed > 10 and st.vel:Dot((chest - st.tip).Unit) > 3 then
			for _, lead in ipairs({ 0.04, 0.08, 0.13, 0.19, 0.26 }) do
				local tp, bp = predicted(st, lead)
				local d1 = segPoint(chest, bp, tp)
				local d2 = segPoint(head, bp, tp)
				if math.min(d1, d2) < 2.8 then
					if not best or lead < best.lead then best = { model = m, st = st, lead = lead } end
					break
				end
			end
		end
	end
	return best
end

local function closingSpeed(SC, m)
	local r = m:FindFirstChild("HumanoidRootPart")
	if not r then return 0, math.huge end
	local tr = r.Position - SC.root.Position
	local rel = r.AssemblyLinearVelocity - SC.root.AssemblyLinearVelocity
	local flat = Vector3.new(tr.X, 0, tr.Z)
	if flat.Magnitude < 0.1 then return 0, tr.Magnitude end
	return -Vector3.new(rel.X, 0, rel.Z):Dot(flat.Unit), tr.Magnitude
end

local function dangerNear(SC)
	for m, st in pairs(track) do
		local close, dist = closingSpeed(SC, m)
		if dist <= cfg.parryRange then
			if st.vel and st.speed > 22 and st.vel:Dot((SC.root.Position - st.tip).Unit) > 3 then return true end
			if close > 25 then return true end
		end
	end
	return false
end

local function claims()
	local ok, n = pcall(M.HG.claimCount)
	return ok and n or 0
end

local function headAim(SC, tgt)
	local head = tgt:FindFirstChild("Head") or tgt:FindFirstChild("HumanoidRootPart")
	if not head then return nil end
	local root = tgt:FindFirstChild("HumanoidRootPart")
	local lead = root and root.AssemblyLinearVelocity * 0.08 or Vector3.zero
	return anglesTo(SC, head.Position - Vector3.new(0, 0.35, 0) + Vector3.new(lead.X, 0, lead.Z))
end

local function openSide(SC, tgt, y)
	local st = track[tgt]
	if st and st.tip then
		local by = anglesTo(SC, (st.tip + st.base) / 2)
		if by then return (by > y) and -1 or 1 end
	end
	return -combat.side
end

local function smoothTo(SC, y, p, dt, rate)
	local a = 1 - math.exp(-rate * dt)
	steerTo(SC, SC.cursor.X + (y - SC.cursor.X) * a, SC.cursor.Y + (p - SC.cursor.Y) * a)
end

local function startAttack(SC, target, now, instant)
	local y = headAim(SC, target)
	if not y then return end
	local s = openSide(SC, target, y)
	combat.side = s
	combat.target = target
	combat.phaseAt = now
	combat.from = SC.cursor
	combat.quick = instant
	local onSide = (SC.cursor.X - y) * s > 0.4
	combat.phase = onSide and "strike" or "windup"
	combat.attacks = (combat.attacks or 0) + 1
	combat.claimsAt = claims()
end

local function hookOnce()
	if combat.hooked or not M then return end
	combat.hooked = true
	pcall(function()
		M.SC.onPredictedClash(function()
			if alive() then combat.clashAt = os.clock() end
		end)
	end)
	pcall(function()
		local HG = require(LP.PlayerScripts.Client.HitGuess)
		pcall(setthreadidentity, 8)
		HG.onRefused(function()
			if alive() then
				combat.refused = (combat.refused or 0) + 1
				local su = LP.Character and LP.Character:GetAttribute("StaggerUntil")
				if type(su) == "number" and su > workspace:GetServerTimeNow() then combat.refusedStunned = (combat.refusedStunned or 0) + 1 end
			end
		end)
	end)
end

local function combatStep(dt)
	if not (cfg.autoAttack or cfg.autoParry or cfg.autoCounter or cfg.autoDraw or cfg.autoLock or cfg.autoGuard) then
		combat.phase = nil
		return
	end
	if not mods() then return end
	hookOnce()
	local SC = M.SC
	if not SC.root or not SC.character then return end
	local now = os.clock()
	updateTrack(dt, SC.root.Position)

	if cfg.autoLock and not M.CL.getTarget() then
		local e = nearestEnemy(SC, math.max(cfg.atkRange, cfg.parryRange) + 4)
		if e and now >= (combat.lockTry or 0) then
			combat.lockTry = now + 1
			pcall(M.CL.toggle)
		end
	end

	if cfg.autoDraw and SC.sheathed and SC.engaged and now >= (combat.drawTry or 0) then
		local e = nearestEnemy(SC, cfg.drawRange)
		if e then
			local tr = e.HumanoidRootPart.Position - SC.root.Position
			local close, dist = closingSpeed(SC, e)
			local pred = dist - math.max(close, 0) * 0.15
			local dashed, go = false, false
			if (close > 25 and pred <= 8.5) or pred <= 7 then
				go = true
			elseif cfg.dashDraw and dist > 6 then
				local okc, can = pcall(M.Dash.canDash)
				if okc and can then
					dashed = pcall(M.Dash.tryDash, Vector3.new(tr.X, 0, tr.Z).Unit)
					go = dashed
				end
			elseif not cfg.dashDraw then
				go = true
			end
			if go then
				local a = math.rad(100)
				local ok, did = pcall(SC.flick, Vector2.new(math.sin(a), -math.cos(a)), 1)
				if ok and did then
					combat.drawTry = now + 0.6
					combat.draws = (combat.draws or 0) + 1
					if dashed then combat.dashDraws = (combat.dashDraws or 0) + 1 end
					combat.drawHold = now + 0.45
					combat.phase = nil
				else
					combat.drawTry = now + 0.15
					if SC.canEquip() then pcall(SC.equip) end
				end
			end
		end
	end
	if combat.drawHold and now < combat.drawHold then return end

	if not canSteer(SC) then
		combat.phase = nil
		return
	end

	if cfg.autoParry then
		local th = threat(SC)
		if th then
			if not combat.parrying then combat.parries = (combat.parries or 0) + 1 end
			combat.parrying = th
			combat.parryEnd = now + 0.07
			combat.parryStart = combat.parryStart or now
			combat.phase = nil
		end
		local pr = combat.parrying
		if pr then
			local st = pr.st
			local done = (now > combat.parryEnd and (st.speed or 0) < 20) or now - (combat.parryStart or now) > 0.8 or not pr.model.Parent or not st.tip
			if not done then
				local tp, bp = predicted(st, math.min(pr.lead, 0.08))
				local y, p = anglesTo(SC, bp + (tp - bp) * 0.6)
				if y then steerTo(SC, y, p) end
				return
			end
			combat.parrying = nil
			combat.parryStart = nil
			st.punished = st.swingAt
			if cfg.autoCounter then
				local e = lockedTarget() or (pr.model.Parent and pr.model)
				local r = e and e:FindFirstChild("HumanoidRootPart")
				if r and (r.Position - SC.root.Position).Magnitude <= cfg.slashRange + 2 and not dangerNear(SC) then
					startAttack(SC, e, now, true)
					combat.counters = (combat.counters or 0) + 1
				end
			end
		end
	end

	local su = SC.character:GetAttribute("StaggerUntil")
	if type(su) == "number" and su > workspace:GetServerTimeNow() then
		combat.phase = nil
		if cfg.autoGuard then
			local e = lockedTarget() or nearestEnemy(SC, cfg.parryRange)
			local st = e and track[e]
			if st and st.tip then
				local gy, gp = anglesTo(SC, (st.tip + st.base) / 2)
				if gy then smoothTo(SC, gy, gp, dt, 18) end
			end
		end
		return
	end

	if cfg.autoCounter and combat.clashAt and now - combat.clashAt < 0.25 and combat.phase ~= "strike" then
		combat.clashAt = nil
		local e = lockedTarget() or nearestEnemy(SC, cfg.atkRange)
		if e and not dangerNear(SC) then
			startAttack(SC, e, now, true)
			combat.counters = (combat.counters or 0) + 1
		end
	end

	if cfg.autoCounter and not combat.phase then
		local e = lockedTarget() or nearestEnemy(SC, cfg.atkRange)
		local st = e and track[e]
		local r = e and e:FindFirstChild("HumanoidRootPart")
		if st and r and st.swingAt and st.punished ~= st.swingAt and now - st.swingAt < 0.3 and st.speed < 6
			and (r.Position - SC.root.Position).Magnitude <= cfg.slashRange + 2 and not dangerNear(SC) then
			st.punished = st.swingAt
			startAttack(SC, e, now, true)
			combat.punishes = (combat.punishes or 0) + 1
		end
	end

	if not combat.phase and cfg.autoAttack and now >= combat.nextAt then
		local e = nearestEnemy(SC, cfg.atkRange)
		local st = e and track[e]
		local r = e and e:FindFirstChild("HumanoidRootPart")
		local dist = r and (r.Position - SC.root.Position).Magnitude or math.huge
		if e and dist <= cfg.slashRange + 2.5 and not dangerNear(SC) then startAttack(SC, e, now, false) end
	end

	if combat.phase then
		local tgt = combat.target
		if not (tgt and tgt.Parent) then combat.phase = nil return end
		local y, p = headAim(SC, tgt)
		if not y then combat.phase = nil return end
		local s = combat.side
		local t = now - combat.phaseAt
		local r = tgt:FindFirstChild("HumanoidRootPart")
		local dist = r and (r.Position - SC.root.Position).Magnitude or 0
		if combat.phase == "windup" and threat(SC) then
			combat.phase = nil
			return
		end
		if combat.phase == "windup" then
			if dist > cfg.slashRange then
				steerTo(SC, y, p)
				pcall(SC.tapThrust)
				combat.thrusts = (combat.thrusts or 0) + 1
				combat.phase, combat.phaseAt = "thrust", now
			else
				smoothTo(SC, y + s * 1.2, p + 0.55, dt, combat.quick and 70 or 40)
				if t >= (combat.quick and 0.03 or 0.05) then
					combat.phase, combat.phaseAt, combat.from = "strike", now, SC.cursor
				end
			end
		elseif combat.phase == "thrust" then
			steerTo(SC, y, p)
			if t >= 0.28 then
				combat.phase = nil
				combat.nextAt = now + 0.12
			end
		elseif combat.phase == "strike" then
			local a = math.clamp(t / 0.09, 0, 1)
			local from, mid, to = combat.from, Vector2.new(y, p), Vector2.new(y - s * 1.3, p - 0.45)
			local c = a < 0.5 and from:Lerp(mid, a * 2) or mid:Lerp(to, (a - 0.5) * 2)
			steerTo(SC, c.X, c.Y)
			if a >= 1 then
				combat.phase = nil
				combat.slashes = (combat.slashes or 0) + 1
				local landed = claims() > (combat.claimsAt or 0)
				combat.misses = landed and 0 or (combat.misses or 0) + 1
				if combat.misses >= 3 then
					combat.misses = 0
					combat.nextAt = now + 0.45
				else
					combat.nextAt = now + 0.15
				end
			end
		end
		return
	end

	if cfg.autoGuard then
		local e = lockedTarget() or nearestEnemy(SC, cfg.parryRange)
		local st = e and track[e]
		if st and st.tip then
			local gy, gp = anglesTo(SC, (st.tip + st.base) / 2)
			local hy, hp = headAim(SC, e)
			if gy and hy then smoothTo(SC, gy * 0.6 + hy * 0.4, gp * 0.6 + hp * 0.4, dt, 14) end
		end
	end
end

table.insert(S.conns, RunService.RenderStepped:Connect(function(dt)
	if not alive() then return end
	local ok, err = pcall(combatStep, dt)
	if not ok then combat.lastErr = err end
	if cfg.fastSword or cfg.noStun then mods() end
	if M then
		local SC = M.SC
		if cfg.noStun and alive() then
			if not combat.origStag then
				combat.origStag = SC.isStaggered
				SC.isStaggered = function() return false end
			end
		elseif combat.origStag then
			SC.isStaggered = combat.origStag
			combat.origStag = nil
		end
	end
	if M then pcall(applySpeed) end
end))

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local ready = true
local elements = {}
local function toggle(sec, name, key)
	local el = sec:Toggle({ name = name, default = cfg[key], Callback = function(v) if alive() and ready then cfg[key] = v save() end end })
	elements[key] = el
	return el
end

local win = Library:window({ name = "Eze Hub" })

local function slider(sec, name, key, min, max, dec)
	elements[key] = sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = function(v) if alive() and ready then cfg[key] = v save() end end })
end

local combatTab = win:Tab({ name = "Combat", icon = "lucide:swords" })
local fight = combatTab:Section({ name = "Auto Fight", side = "left" })
toggle(fight, "Auto Attack", "autoAttack")
toggle(fight, "Auto Parry", "autoParry")
toggle(fight, "Auto Counter (after parry)", "autoCounter")
toggle(fight, "Auto Guard (track their blade)", "autoGuard")
toggle(fight, "Auto Draw Cut", "autoDraw")
toggle(fight, "Dash-In Draw Cut", "dashDraw")
toggle(fight, "Auto Lock-On", "autoLock")
toggle(fight, "No Stun", "noStun")
toggle(fight, "Target Bots / Dummies", "targetBots")
local tune = combatTab:Section({ name = "Sword", side = "right" })
toggle(tune, "Fast Sword", "fastSword")
slider(tune, "Sword Speed x", "swordSpeed", 1, 3, 2)
slider(tune, "Attack Range (thrust)", "atkRange", 4, 12, 1)
slider(tune, "Slash Range", "slashRange", 3, 10, 1)
slider(tune, "Draw Cut Range", "drawRange", 4, 18, 1)
slider(tune, "Parry Range", "parryRange", 5, 14, 1)

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esp = visTab:Section({ name = "ESP", side = "left" })
toggle(esp, "Player ESP", "espPlayers")
toggle(esp, "Bot / Dummy ESP", "espBots")
toggle(esp, "Show Names + Distance", "espNames")
toggle(esp, "Show Blood + Poise", "espStats")
toggle(esp, "Warn When Locked On You", "espLockWarn")
elements.espMaxDist = esp:Slider({ name = "Max Distance", min = 50, max = 1500, default = cfg.espMaxDist, decimals = 0, Callback = function(v) if alive() and ready then cfg.espMaxDist = v save() end end })
local world = visTab:Section({ name = "World", side = "right" })
toggle(world, "Fullbright", "fullbright")
toggle(world, "No Fog", "noFog")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })

function S.Unload()
	for k in pairs(cfg) do if type(cfg[k]) == "boolean" then cfg[k] = false end end
	pcall(applyLighting)
	pcall(applySpeed)
	if combat.origStag and M then M.SC.isStaggered = combat.origStag combat.origStag = nil end
	pcall(function() RunService:UnbindFromRenderStep("EzeAkayukiLight") end)
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() espFolder:Destroy() end)
	if G.EzeAkayuki == S then G.EzeAkayuki = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
