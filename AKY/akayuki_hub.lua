local VERSION = "1.2.1"

local G = getgenv and getgenv() or _G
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
	espChests = false, espSkins = false, itemMaxDist = 3000, autoForge = false, antiFall = false,
	autoDodge = false, predict = false, smartCut = false, reachOn = false, reachAdd = 0.5, parryDelay = 0, attackDelay = 0, guardDelay = 0,
	espMaxDist = 600, fullbright = false, noFog = false,
	autoAttack = false, autoParry = false, autoGuard = false, noStun = false, tactics = false, drawReach = 9, autoCounter = false, autoDraw = false, autoLock = false,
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

local CollectionService = game:GetService("CollectionService")
local itemTags = {}

local function campOf(prompt)
	local m = prompt:FindFirstAncestorOfClass("Model")
	while m and m:GetAttribute("EnemyCamp") ~= true do m = m:FindFirstAncestorOfClass("Model") end
	return m
end

local function anchorOf(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true) end
	return inst:FindFirstAncestorWhichIsA("BasePart") or inst:FindFirstChildWhichIsA("BasePart", true)
end

local GOLD, GREY, RED, PINK = Color3.fromRGB(255, 215, 80), Color3.fromRGB(170, 170, 170), Color3.fromRGB(255, 90, 90), Color3.fromRGB(255, 130, 220)

local function itemList()
	local list = {}
	local function add(inst, text, color)
		local part = inst and anchorOf(inst)
		if part then list[part] = { text, color } end
	end
	if cfg.espChests then
		for _, prompt in ipairs(CollectionService:GetTagged("CampChest")) do
			local camp = campOf(prompt)
			if camp and camp:GetAttribute("Opened_" .. LP.UserId) ~= true then
				local name = camp:GetAttribute("War") and "War Chest" or "Chest"
				if camp:GetAttribute("Take_" .. LP.UserId) == true then
					add(prompt, name, GOLD)
				elseif camp:GetAttribute("ChiefAlive") == true then
					add(prompt, name .. " (chief alive)", RED)
				else
					add(prompt, name .. " (locked)", GREY)
				end
			end
		end
	end
	if cfg.espSkins then
		for _, prompt in ipairs(CollectionService:GetTagged("KuroPickup")) do
			local open = LP:GetAttribute("KuroPickup") == prompt.Name
			add(prompt, prompt.Name:gsub("(%l)(%u)", "%1 %2") .. (open and "" or " (locked)"), open and PINK or GREY)
		end
		for _, m in ipairs(CollectionService:GetTagged("BlueLotus")) do add(m, "Blue Lotus", Color3.fromRGB(110, 190, 255)) end
		add(workspace:FindFirstChild("CaveOdachi"), "Cave Odachi", PINK)
		add(workspace:FindFirstChild("TachiFind"), "Hidden Tachi", PINK)
	end
	return list
end

local function updateItems()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local list = root and itemList() or {}
	for part, t in pairs(itemTags) do
		if not list[part] or not part.Parent then
			t.bb:Destroy()
			itemTags[part] = nil
		end
	end
	for part, info in pairs(list) do
		local dist = (part.Position - root.Position).Magnitude
		local t = itemTags[part]
		if not t then
			local bb = Instance.new("BillboardGui")
			bb.AlwaysOnTop = true
			bb.Size = UDim2.fromOffset(220, 20)
			bb.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
			bb.LightInfluence = 0
			bb.Adornee = part
			local lbl = Instance.new("TextLabel")
			lbl.BackgroundTransparency = 1
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 13
			lbl.TextStrokeTransparency = 0.4
			lbl.Parent = bb
			bb.Parent = espFolder
			t = { bb = bb, lbl = lbl }
			itemTags[part] = t
		end
		t.bb.Enabled = dist <= cfg.itemMaxDist
		t.lbl.Text = string.format("%s [%dm]", info[1], dist)
		t.lbl.TextColor3 = info[2]
	end
end
S.itemTags = itemTags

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
		pcall(updateItems)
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
			Cfg = require(RS.Shared.SwordConfig), RP = require(Client.RemotePoses), Pose = require(RS.Shared.Pose), Weapons = require(RS.Shared.Weapons),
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

local reads = { right = 0, wrong = 0, miss = 0, still = 0, marks = 0, gain = 0.5, habits = {}, shared = {}, states = {} }
S.reads = reads

local function netLag()
	local up = LP.Character and LP.Character:GetAttribute("UpLag")
	return type(up) == "number" and math.clamp(up, 0.02, 0.2) or 0.08
end

local function habitOf(m)
	local h = reads.habits[m.Name]
	if not h then
		h = { swings = {}, cutTime = 0.24, cutArc = 4.4 }
		reads.habits[m.Name] = h
	end
	return h
end

local function pathAt(path, t)
	for i = 2, #path do
		local a, b = path[i - 1], path[i]
		if t <= b.t then
			local k = math.clamp((t - a.t) / math.max(b.t - a.t, 1e-3), 0, 1)
			return a.y + (b.y - a.y) * k, a.p + (b.p - a.p) * k
		end
	end
	local last = path[#path]
	return last.y, last.p
end

local function keepSwing(h, path)
	local first, last = path[1], path[#path]
	if #path < 2 or math.abs(last.y - first.y) + math.abs(last.p - first.p) < 0.6 then return end
	for list, most in pairs({ [h.swings] = 14, [reads.shared] = 60 }) do
		table.insert(list, path)
		if #list > most then table.remove(list, 1) end
	end
end

local function matchSwing(h, path)
	local n = #path
	if n < 2 then return nil end
	local first = path[1]
	local best, score = nil, 0.22
	for _, list in ipairs({ h.swings, reads.shared }) do
		for _, old in ipairs(list) do
			local start = math.abs(old[1].y - first.y) + math.abs(old[1].p - first.p)
			if start < 0.4 then
				local off = 0
				for i = 2, n do
					local y, pt = pathAt(old, path[i].t)
					off += math.abs((y - old[1].y) - (path[i].y - first.y)) + math.abs((pt - old[1].p) - (path[i].p - first.p))
				end
				off = off / (n - 1) + start * 0.25
				if off < score then best, score = old, off end
			end
		end
		if best then break end
	end
	return best
end

local poseBook
local function samplesOf(m, st)
	if poseBook == nil then
		poseBook = false
		pcall(function()
			for _, v in pairs((getupvalues or debug.getupvalues)(M.RP.newest)) do
				if type(v) == "table" then poseBook = v end
			end
		end)
	end
	local entry = poseBook and poseBook[m]
	if entry and entry.Samples then return entry.Samples end
	local pose, body = M.RP.plainAt(m, math.huge)
	if not pose then return nil end
	if pose == st.pose then return {} end
	return { { Time = workspace:GetServerTimeNow() - netLag(), Pose = pose, Body = body } }
end

local function shiftIn(st, ahead)
	if st.match and st.path then
		local from = st.path[#st.path].t
		local y0, p0 = pathAt(st.match, from)
		local y1, p1 = pathAt(st.match, from + ahead)
		return y1 - y0, p1 - p0
	end
	local k = (1 - math.exp(-6 * ahead)) / 6 * reads.gain
	return (st.vy or 0) * k, (st.vp or 0) * k
end

local function endSwing(st)
	if st.path then keepSwing(st.habit, st.path) end
	st.path, st.match, st.dropped, st.check = nil, nil, nil, nil
	st.vy, st.vp, st.vt = 0, 0, 0
end

local function feed(st, s)
	local h, old, pose = st.habit, st.pose, s.Pose
	local dt = s.Time - (st.time or s.Time)
	st.pose, st.time, st.body = pose, s.Time, s.Body
	if not old or dt <= 0 then return end
	if pose.Cutting then
		if st.path then endSwing(st) end
		if not old.Cutting or pose.Arc < (old.Arc or 0) then
			st.cutTime = s.Time
		elseif pose.Arc > 2.5 and st.cutTime then
			h.cutTime += (math.clamp(s.Time - st.cutTime, 0.12, 0.5) - h.cutTime) * 0.5
			h.cutArc += (pose.Arc - h.cutArc) * 0.5
		end
		return
	end
	if old.Cutting or old.Sheathed or pose.Sheathed or old.Mirror ~= pose.Mirror or old.Dual ~= pose.Dual then
		endSwing(st)
		return
	end
	local dy = (pose.Yaw - old.Yaw + math.pi) % (2 * math.pi) - math.pi
	local dp = pose.Pitch - old.Pitch
	local turn = math.sqrt(dy * dy + dp * dp) / math.max(dt, 0.01)
	if st.check and s.Time >= st.check.t then
		local c = st.check
		local k = math.clamp((c.t - (s.Time - dt)) / dt, 0, 1)
		local y, pt = old.Yaw + dy * k, old.Pitch + dp * k
		local miss = math.abs(y - c.y) + math.abs(pt - c.p)
		reads.marks += 1
		reads.miss += miss
		reads.still += math.abs(y - c.y0) + math.abs(pt - c.p0)
		if not c.matched and c.ly * c.ly + c.lp * c.lp > 0.02 then
			local fit = ((y - c.y0) * c.ly + (pt - c.p0) * c.lp) / (c.ly * c.ly + c.lp * c.lp)
			reads.gain += (math.clamp(fit, 0, 1) - reads.gain) * 0.1
		end
		if c.matched then
			if miss < 0.6 then reads.right += 1 else reads.wrong += 1 end
			if miss >= 0.6 then st.match, st.dropped = nil, true end
		end
		st.off = miss
		st.check = nil
	end
	if turn < 3 or dt > 0.25 then
		endSwing(st)
		return
	end
	st.vy, st.vp = dy / dt, dp / dt
	st.vt = ((pose.Thrust or 0) - (old.Thrust or 0)) / dt
	if not st.path then
		st.path = { { t = 0, y = old.Yaw, p = old.Pitch } }
		st.pathTime = s.Time - dt
	end
	local last = st.path[#st.path]
	table.insert(st.path, { t = s.Time - st.pathTime, y = last.y + dy, p = pose.Pitch })
	if not st.dropped then st.match = matchSwing(h, st.path) end
	if not st.check then
		local ay, ap = shiftIn(st, 0.08)
		st.check = { t = s.Time + 0.08, y = pose.Yaw + ay, p = pose.Pitch + ap, y0 = pose.Yaw, p0 = pose.Pitch, matched = st.match ~= nil, ly = st.vy * 0.0635, lp = st.vp * 0.0635 }
	end
end

local function readSword(st, m)
	st.habit = st.habit or habitOf(m)
	local list = samplesOf(m, st)
	if not list then return false end
	for _, s in ipairs(list) do
		if s.Time > (st.time or 0) and s.Pose then feed(st, s) end
	end
	if st.path and workspace:GetServerTimeNow() - st.time > 0.55 then endSwing(st) end
	return st.pose ~= nil
end

local function watchAll(myPos)
	for m in pairs(reads.states) do
		if not m.Parent then reads.states[m] = nil end
	end
	for _, m in ipairs(enemies()) do
		if (m.HumanoidRootPart.Position - myPos).Magnitude < 120 then
			local st = reads.states[m] or {}
			reads.states[m] = st
			readSword(st, m)
		end
	end
end

local function poseIn(st, lead)
	local pose = st.pose
	local ahead = math.clamp(workspace:GetServerTimeNow() - st.time + lead, 0, 0.5)
	if pose.Cutting then
		local q = table.clone(pose)
		local k = math.clamp((st.time - (st.cutTime or st.time) + ahead) / st.habit.cutTime, 0, 1)
		q.Arc = math.max(pose.Arc, st.habit.cutArc * M.Pose.cutShare(k))
		return q
	end
	if pose.Sheathed or not st.path then return pose end
	local q = table.clone(pose)
	local dy, dp = shiftIn(st, ahead)
	q.Yaw = math.clamp(pose.Yaw + dy, -3.05, 3.05)
	q.Pitch = math.clamp(pose.Pitch + dp, -1.22, 1.43)
	q.Thrust = math.clamp((pose.Thrust or 0) + (st.vt or 0) * math.min(ahead, 0.15), 0, 1)
	return q
end

local function bladeIn(st, m, root, lead)
	local pose = poseIn(st, lead)
	local solved = M.Body.scaledFor(M.Body.solve(pose, st.hands, st.long, st.weapon, st.style), m)
	local frame = typeof(st.body) == "CFrame" and st.body or root.CFrame
	frame += root.AssemblyLinearVelocity * math.clamp(workspace:GetServerTimeNow() - st.time + lead, 0, 0.35)
	return frame * solved.BladeTip, frame * solved.BladeBase, solved.HasSword
end

local function liveRead(st, m, root, now)
	if not readSword(st, m) then return false end
	if now >= (st.gearAt or 0) then
		st.gearAt = now + 0.25
		st.hands = M.Body.holding(m, M.Body.readCuts(m))
		st.long = M.Body.bladeLength(m)
		st.weapon = M.Weapons.of(m)
		st.style = m:GetAttribute("DrawStyle")
	end
	local tip, base, has = bladeIn(st, m, root, 0)
	if not has then return false end
	st.tip, st.base = tip, base
	st.sheathed = st.pose.Sheathed and not st.pose.Cutting
	if st.sheathed then
		st.vel, st.bvel = Vector3.zero, Vector3.zero
	else
		local tip2, base2 = bladeIn(st, m, root, 0.05)
		st.vel, st.bvel = (tip2 - tip) / 0.05, (base2 - base) / 0.05
	end
	st.sure = st.pose.Cutting or (st.match ~= nil and (st.off or 0) < 0.6)
	st.live = function(lead) return bladeIn(st, m, root, lead) end
	return true
end

local function updateTrack(dt, myPos)
	for m in pairs(track) do
		if not m.Parent then track[m] = nil end
	end
	for _, m in ipairs(enemies()) do
		local root = m.HumanoidRootPart
		local tip, base = bladeOf(m)
		if tip and base and (root.Position - myPos).Magnitude <= cfg.parryRange + 6 then
			local st = track[m] or reads.states[m] or {}
			reads.states[m] = st
			track[m] = st
			local tp, bp = tip.Position, base.Position
			st.live, st.sure = nil, nil
			local ok, live = false, false
			if cfg.predict then ok, live = pcall(liveRead, st, m, root, os.clock()) end
			if not ok and cfg.predict then reads.err = live end
			if ok and live then
				tp, bp = st.tip, st.base
			elseif st.tip and dt > 0 then
				st.live, st.sure = nil, nil
				local v, bv = (tp - st.tip) / dt, (bp - st.base) / dt
				st.vel = st.vel and st.vel:Lerp(v, 0.6) or v
				st.bvel = st.bvel and st.bvel:Lerp(bv, 0.6) or bv
			end
			st.tip, st.base = tp, bp
			st.rootVel = root.AssemblyLinearVelocity
			st.speed = st.vel and st.vel.Magnitude or 0
			st.hist = st.hist or {}
			table.insert(st.hist, { os.clock(), (tp + bp) / 2 })
			while #st.hist > 1 and st.hist[2][1] < os.clock() - 0.6 do table.remove(st.hist, 1) end
			if st.speed > (st.live and 20 or 12) then st.swingAt = os.clock() end
		else
			track[m] = nil
		end
	end
end

local function guardSpot(st, now)
	local spot = (st.tip + st.base) / 2
	if cfg.guardDelay > 0 and st.hist then
		for i = #st.hist, 1, -1 do
			spot = st.hist[i][2]
			if (now - st.hist[i][1]) * 1000 >= cfg.guardDelay then break end
		end
	end
	return spot
end

local function segPoint(p, a, b)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	local q = a + ab * t
	return (q - p).Magnitude, q
end

local function predicted(st, t)
	if st.live then
		local ok, tp, bp = pcall(st.live, t)
		if ok then return tp, bp end
	end
	return st.tip + (st.vel or Vector3.zero) * t, st.base + (st.bvel or Vector3.zero) * t
end

local function threat(SC)
	local chest = SC.root.Position + Vector3.new(0, 0.6, 0)
	local head = chest + Vector3.new(0, 1.3, 0)
	local best
	local mine = SC.root.AssemblyLinearVelocity
	for m, st in pairs(track) do
		if combat.graceFrom == m and os.clock() < (combat.graceUntil or 0) then
			continue
		elseif st.live then
			if not st.sheathed and st.speed > 10 then
				local lag = netLag()
				local last
				for i = -4, 8 do
					local at = i * 0.05
					local tp, bp = predicted(st, at)
					local shift = mine * math.clamp(at, 0, 0.3)
					tp, bp = tp - shift, bp - shift
					local moving = not last or (tp - last).Magnitude > 0.5
					last = tp
					if moving and math.min((segPoint(chest, bp, tp)), (segPoint(head, bp, tp))) < 2.4 then
						local lead = math.max(at - lag, 0)
						if not best or lead < best.lead then best = { model = m, st = st, lead = lead, at = at } end
						break
					end
				end
			end
		elseif st.vel and st.speed > 10 and st.vel:Dot((chest - st.tip).Unit) > 3 then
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

local function readFoe(SC, m)
	local now = workspace:GetServerTimeNow()
	local su = m:GetAttribute("StaggerUntil")
	local st = track[m]
	local close, dist = closingSpeed(SC, m)
	local toMe = st and st.vel and st.tip and st.vel:Dot((SC.root.Position - st.tip).Unit) or 0
	return {
		stunned = type(su) == "number" and su > now,
		poise = m:GetAttribute("Poise") or 100,
		slowArm = (m:GetAttribute("SwingScale") or 1) < 0.8,
		protected = (m:GetAttribute("SpawnProtectedUntil") or 0) > now,
		swinging = st and st.speed > 22 and toMe > 3 or false,
		bladeSpeed = st and st.speed or 0,
		close = close,
		dist = dist,
	}
end
S.readFoe = readFoe

local function myBlood(SC)
	return (SC.character:GetAttribute("Blood") or BLOOD_MAX) / BLOOD_MAX
end

local function evade(SC, m, now)
	if now < (combat.evadeAt or 0) then return false end
	local r = m:FindFirstChild("HumanoidRootPart")
	if not r then return false end
	local okc, can = pcall(M.Dash.canDash)
	if not (okc and can) then return false end
	local away = SC.root.Position - r.Position
	away = Vector3.new(away.X, 0, away.Z)
	if away.Magnitude < 0.1 then return false end
	local side = SC.root.CFrame.RightVector * (combat.side or 1)
	local dir = (away.Unit * 0.8 + Vector3.new(side.X, 0, side.Z) * 0.6).Unit
	if pcall(M.Dash.tryDash, dir) then
		combat.evadeAt = now + 0.6
		combat.evades = (combat.evades or 0) + 1
		return true
	end
	return false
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

local function rushing(SC)
	for m, st in pairs(track) do
		if st.live and st.sheathed and st.pose.Ready and m:GetAttribute("LockedOnto") == LP.UserId then
			local close, dist = closingSpeed(SC, m)
			if close > 18 and dist > 4 and dist - close * 0.25 < 8 then return m end
		end
	end
	return nil
end

local function guardFailed(SC, now)
	local blood = SC.character:GetAttribute("Blood")
	local last = combat.lastBlood
	combat.lastBlood = blood
	if type(blood) == "number" and type(last) == "number" and blood > 0 and last - blood > 8 then
		return lockedTarget() or nearestEnemy(SC, cfg.parryRange + 3)
	end
	local th = threat(SC)
	if not th or th.lead > 0.13 then return nil end
	if not canSteer(SC) then return th.model end
	if th.lead > 0.08 then return nil end
	local tip, base = bladeOf(SC.character)
	if not (tip and base) then return th.model end
	local tp, bp = predicted(th.st, th.lead)
		return segPoint(bp + (tp - bp) * 0.6, base.Position, tip.Position) > 2.2 and th.model or nil
end

local function cutAngle(SC, tgt)
	local st = track[tgt]
	local r = tgt:FindFirstChild("HumanoidRootPart")
	if not (cfg.smartCut and st and st.tip and r) then return 100 end
	local tp, bp = predicted(st, 0.1)
	local frame = SC.root.CFrame
	local flip = mirrored(SC) and -1 or 1
	local function flat(p)
		local v = frame:PointToObjectSpace(p)
		return Vector3.new(v.X * flip, v.Y, 0)
	end
	local a, b, c = flat(bp), flat(tp), flat(r.Position + Vector3.new(0, 0.4, 0))
	local dual = SC.character:GetAttribute("DrawStyle") == "Dual"
	local best, bestScore = 100, -math.huge
	for deg = dual and 70 or 50, dual and 95 or 190, 5 do
		local rad = math.rad(deg)
		local dir = Vector3.new(math.sin(rad), math.cos(rad), 0)
		local gap = math.huge
		for i = 0, 6 do
			local d = segPoint(c - dir * (i * 0.45), a, b)
			gap = math.min(gap, d)
		end
		local score = math.min(gap, 2) - math.abs(deg - 100) * 0.004
		if score > bestScore then best, bestScore = deg, score end
	end
	return best
end

local function stanceSpot(SC, st, m)
	if not st.live or not st.habit or st.path or st.sheathed or st.pose.Cutting then return nil end
	local best, score = nil, 0.4
	for _, old in ipairs(st.habit.swings) do
		local off = math.abs(old[1].y - st.pose.Yaw) + math.abs(old[1].p - st.pose.Pitch)
		if off <= score then best, score = old, off end
	end
	if not best then
		for _, old in ipairs(reads.shared) do
			local off = math.abs(old[1].y - st.pose.Yaw) + math.abs(old[1].p - st.pose.Pitch)
			if off <= score then best, score = old, off end
		end
	end
	if not best then return nil end
	local q = table.clone(st.pose)
	q.Yaw, q.Pitch = pathAt(best, best[#best].t * 0.4)
	local solved = M.Body.scaledFor(M.Body.solve(q, st.hands, st.long, st.weapon, st.style), m)
	local frame = typeof(st.body) == "CFrame" and st.body or m.HumanoidRootPart.CFrame
	return frame * ((solved.BladeTip + solved.BladeBase) / 2)
end

local function startAttack(SC, target, now, instant, ready)
	if instant and not ready then
		if now - (combat.quickAt or 0) < 0.35 then return false end
		combat.quickAt = now
	end
	if cfg.attackDelay > 0 and not ready then
		combat.phase = "wait"
		combat.pending = { target, instant }
		combat.waitUntil = now + cfg.attackDelay / 1000
		return true
	end
	local y = headAim(SC, target)
	if not y then return false end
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
	return true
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
	if not (cfg.autoAttack or cfg.autoParry or cfg.autoCounter or cfg.autoDraw or cfg.autoLock or cfg.autoGuard or cfg.autoDodge) then
		combat.phase = nil
		return
	end
	if not mods() then return end
	hookOnce()
	local SC = M.SC
	if not SC.root or not SC.character then return end
	local now = os.clock()
	if cfg.predict and now >= (combat.watchAt or 0) then
		combat.watchAt = now + 0.1
		local ok, err = pcall(watchAll, SC.root.Position)
		if not ok then reads.err = err end
	end
	updateTrack(dt, SC.root.Position)

	if cfg.autoLock and not M.CL.getTarget() then
		local e = nearestEnemy(SC, math.max(cfg.atkRange, cfg.parryRange) + 4)
		if e and now >= (combat.lockTry or 0) then
			combat.lockTry = now + 1
			pcall(M.CL.toggle)
		end
	end

	if cfg.autoDodge then
		local rusher = rushing(SC)
		local from = guardFailed(SC, now) or rusher
		if from and evade(SC, from, now) then
			combat.dodges = (combat.dodges or 0) + 1
			if from == rusher then combat.rushDodges = (combat.rushDodges or 0) + 1 end
			combat.phase = nil
			combat.nextAt = now + 0.2
		end
	end

	if cfg.autoDraw and SC.sheathed and SC.engaged and now >= (combat.drawTry or 0) then
		local e = nearestEnemy(SC, cfg.drawRange)
		if e then
			local f = readFoe(SC, e)
			local tr = e.HumanoidRootPart.Position - SC.root.Position
			local pred = f.dist - math.max(f.close, 0) * 0.25
			local reach = cfg.drawReach
			local plan
			if f.protected then
				plan = nil
			elseif f.stunned or f.poise < 25 then
				plan = f.dist <= reach + 1 and "draw" or (cfg.dashDraw and "dash" or nil)
			elseif f.swinging and f.dist < 6 then
				plan = cfg.tactics and "evade" or "draw"
			elseif f.dist < reach - 3.5 and f.bladeSpeed > 8 and not f.slowArm then
				plan = cfg.tactics and "evade" or "draw"
			elseif pred <= reach then
				plan = "draw"
			elseif cfg.dashDraw and f.dist <= cfg.drawRange and f.close < 25 then
				plan = "dash"
			end
			if cfg.attackDelay > 0 and (plan == "draw" or plan == "dash") then
				combat.drawAsk = combat.drawAsk or now
				if (now - combat.drawAsk) * 1000 < cfg.attackDelay then plan = nil else combat.drawAsk = nil end
			elseif not plan then
				combat.drawAsk = nil
			end
			local dashed = false
			if plan == "evade" then
				if evade(SC, e, now) then
					combat.drawTry = now + 0.25
					plan = nil
				else
					plan = "draw"
				end
			elseif plan == "dash" then
				local okc, can = pcall(M.Dash.canDash)
				if okc and can then
					dashed = pcall(M.Dash.tryDash, Vector3.new(tr.X, 0, tr.Z).Unit)
				end
				plan = dashed and "draw" or nil
			end
			if plan == "draw" then
				local deg = cutAngle(SC, e)
				local a = math.rad(deg)
				local ok, did = pcall(SC.flick, Vector2.new(math.sin(a) * (mirrored(SC) and -1 or 1), -math.cos(a)), 1)
				if ok and did then
					combat.lastCut = deg
					combat.drawTry = now + 0.6
					combat.draws = (combat.draws or 0) + 1
					if dashed then combat.dashDraws = (combat.dashDraws or 0) + 1 end
					combat.drawHold = now + 0.4
					combat.phase = nil
				else
					combat.drawTry = now + 0.1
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
			local st = th.st
			if not st.seenLast or now - st.seenLast > 0.25 then st.seenAt = now end
			st.seenLast = now
			if (now - st.seenAt) * 1000 < cfg.parryDelay then th = nil end
		end
		if th then
			if not combat.parrying then combat.parries = (combat.parries or 0) + 1 end
			combat.parrying = th
			th.beat = th.st.live and th.st.sure and th.st.speed > 20
			th.hitAt = now + th.lead
			if th.beat then combat.beats = (combat.beats or 0) + 1 end
			combat.parryEnd = th.st.live and th.hitAt + 0.05 or now + 0.07
			combat.parryStart = combat.parryStart or now
			combat.phase = nil
		end
		local pr = combat.parrying
		if pr then
			local st = pr.st
			local clashed = pr.beat and combat.clashAt and now - combat.clashAt < 0.1
			local done = clashed or (now > combat.parryEnd and (pr.beat or (st.speed or 0) < 20)) or now - (combat.parryStart or now) > 0.8 or not pr.model.Parent or not st.tip
			if not done and st.live then
				local left = pr.hitAt - now
				local at = netLag() + math.max(left, 0)
				local tp, bp = predicted(st, at)
				local y, p = anglesTo(SC, bp + (tp - bp) * 0.6)
				if y and pr.beat then
					local tp0, bp0 = predicted(st, math.max(at - 0.05, 0))
					local y0, p0 = anglesTo(SC, bp0 + (tp0 - bp0) * 0.6)
					local way = y0 and Vector2.new(y - y0, p - p0)
					if way and way.Magnitude > 0.02 then
						way = way.Unit * (0.5 - math.clamp((0.1 - left) / 0.14, 0, 1))
						y, p = y + way.X, p + way.Y
					end
				end
				if y then steerTo(SC, y, p) end
				return
			elseif not done then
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
				if r and (r.Position - SC.root.Position).Magnitude <= cfg.slashRange + 2 and (pr.beat or not dangerNear(SC)) and startAttack(SC, e, now, true) then
					combat.counters = (combat.counters or 0) + 1
					if pr.beat then
						combat.fastCounters = (combat.fastCounters or 0) + 1
						combat.graceFrom, combat.graceUntil = pr.model, now + 0.15
					end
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
				local gy, gp = anglesTo(SC, guardSpot(st, now))
				if gy then smoothTo(SC, gy, gp, dt, 18) end
			end
		end
		return
	end

	if cfg.autoCounter and combat.clashAt and now - combat.clashAt < 0.25 and combat.phase ~= "strike" and combat.phase ~= "wait" then
		combat.clashAt = nil
		local e = lockedTarget() or nearestEnemy(SC, cfg.atkRange)
		if e and not dangerNear(SC) and startAttack(SC, e, now, true) then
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
			if startAttack(SC, e, now, true) then combat.punishes = (combat.punishes or 0) + 1 end
		end
	end

	if cfg.tactics and not combat.phase then
		local e = lockedTarget() or nearestEnemy(SC, cfg.atkRange)
		if e then
			local f = readFoe(SC, e)
			if (f.stunned or (f.poise < 25 and not f.swinging)) and f.dist <= cfg.slashRange + 1 and not f.protected then
				if startAttack(SC, e, now, true) then combat.punishes = (combat.punishes or 0) + 1 end
			elseif f.dist < 3.2 and not f.stunned and f.bladeSpeed > 8 and evade(SC, e, now) then
				combat.nextAt = now + 0.25
			elseif myBlood(SC) < 0.3 and f.swinging then
				evade(SC, e, now)
			end
		end
	end

	if not combat.phase and cfg.autoAttack and now >= combat.nextAt and not (cfg.tactics and myBlood(SC) < 0.3) then
		local e = nearestEnemy(SC, cfg.atkRange)
		local st = e and track[e]
		local r = e and e:FindFirstChild("HumanoidRootPart")
		local dist = r and (r.Position - SC.root.Position).Magnitude or math.huge
		if e and dist <= cfg.slashRange + 2.5 and not dangerNear(SC) then startAttack(SC, e, now, false) end
	end

	if combat.phase == "wait" and now >= combat.waitUntil then
		local tgt, quick = combat.pending[1], combat.pending[2]
		combat.phase = nil
		if tgt.Parent and not dangerNear(SC) then startAttack(SC, tgt, now, quick, true) end
	end

	if combat.phase and combat.phase ~= "wait" then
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
			local ok, spot = pcall(stanceSpot, SC, st, e)
			local gy, gp = anglesTo(SC, ok and spot or guardSpot(st, now))
			local hy, hp = headAim(SC, e)
			if gy and hy then smoothTo(SC, gy * 0.6 + hy * 0.4, gp * 0.6 + hp * 0.4, dt, 14) end
		end
	end
end

local restore = {}

local function hookReach()
	if restore.reach or not M then return end
	local HG, Body = M.HG, M.Body
	local sweep, length = HG.sweep, Body.bladeLength
	local sweeping = false
	Body.bladeLength = function(char, ...)
		local n = length(char, ...)
		if sweeping and char == LP.Character then n += cfg.reachAdd end
		return n
	end
	HG.sweep = function(...)
		sweeping = cfg.reachOn and alive()
		local ok, err = pcall(sweep, ...)
		sweeping = false
		if not ok then error(err, 0) end
	end
	restore.reach = function() HG.sweep, Body.bladeLength = sweep, length end
end

local function findQuench(Client)
	if not getgc then return nil end
	for _, f in ipairs(getgc()) do
		if type(f) == "function" then
			local ok, name, src = pcall(debug.info, f, "ns")
			if ok and name == "quench" and tostring(src):match("Client%.Forge$") then return f end
		end
	end
	return nil
end

local function hookForge()
	if restore.forge or LP:GetAttribute("Loaded") ~= true then return end
	local Client = LP.PlayerScripts:FindFirstChild("Client")
	if not Client then return end
	local Forge, Input, Pad = require(Client.Forge), require(Client.InputMode), require(Client.Gamepad)
	local Heat = require(RS.Shared.Forging).Heat
	pcall(setthreadidentity, 8)
	local update = Forge.update
	local quench, stageAt, lastStage, nextHit, hitUntil, miss = nil, 0, nil, 0, 0, 0
	Forge.update = function(dt)
		local stage = Forge.stage
		if not (cfg.autoForge and alive()) or (stage ~= "Heat" and stage ~= "Strike" and stage ~= "Quench") then
			lastStage = nil
			return update(dt)
		end
		local now = os.clock()
		if stage ~= lastStage then
			lastStage, stageAt, nextHit, hitUntil = stage, now, now + 1.1, 0
		end
		local heat = Forge.heatFill.Size.Y.Scale
		local pump, hit = 0, 0
		if stage == "Heat" then
			pump = (now * 2.2) % 1 < 0.5 and 0 or 1
			if heat >= Heat.Working + 0.18 and now - stageAt > 1.2 then Forge.touchActions.TouchDone() return update(dt) end
		elseif stage == "Strike" then
			if heat < Heat.Cold + 0.05 and now - stageAt > 0.5 then Forge.touchActions.TouchBackToFire() return update(dt) end
			if now >= nextHit then
				nextHit, hitUntil = now + 0.55 + math.random() * 0.35, now + 0.12
				miss = (math.random() - 0.5) * 0.3
			end
			hit = now < hitUntil and 1 or 0
			Forge.hammerX = Forge.mark + miss
		elseif now - stageAt > 1 and lastStage ~= "Done" then
			quench = quench or findQuench(Client)
			stageAt = now + 5
			if quench then task.spawn(quench) elseif mouse1click then mouse1click() end
		end
		local pad, touch, trigger, push = Input.isGamepad, Input.isTouch, Pad.trigger, Pad.push
		Input.isGamepad = function() return true end
		Input.isTouch = function() return false end
		Pad.trigger = function(key) return key == "ButtonL2" and pump or key == "ButtonR2" and hit or 0 end
		Pad.push = function() return Vector2.zero end
		local ok, err = pcall(update, dt)
		Input.isGamepad, Input.isTouch, Pad.trigger, Pad.push = pad, touch, trigger, push
		if not ok then error(err, 0) end
	end
	restore.forge = function() Forge.update = update end
end

local climb = { cool = 0 }
S.climb = climb

local function replant(st, side)
	local C = climb.mods
	local right = side == "R"
	local world = C.Own.lastWorld
	local from = C.Motor.shoulder(st, right)
	if not (world and from) then return false end
	local away = st.Climb
	local across = Vector3.yAxis:Cross(away)
	across = across.Magnitude > 0.01 and across.Unit or Vector3.xAxis
	for _, up in ipairs({ 0.6, 0, 1.2, -0.6, -1.2, 1.8 }) do
		for _, x in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
			local o = from + across * x + Vector3.yAxis * up + away * 0.5
			local hit = workspace:Raycast(o, -away * 4, world.Walls)
			local at = hit and C.Motor.pickAt(st, right, hit.Position, world)
			if at then
				climb.dig = { side = side, at = hit.Position }
				C.Own.picks[side] = true
				climb.digAt = os.clock() + 0.05
				return true
			end
		end
	end
	return false
end

local function antiFall()
	if not cfg.antiFall or LP:GetAttribute("Loaded") ~= true then return end
	if not climb.mods then
		local Client = LP.PlayerScripts:FindFirstChild("Client")
		if not Client then return end
		climb.mods = { Own = require(Client.OwnBody), Gear = require(RS.Shared.ClimbingGear), Pick = require(Client.ClimbingGear), Motor = require(RS.Shared.Motor) }
		pcall(setthreadidentity, 8)
	end
	local C, char, now = climb.mods, LP.Character, os.clock()
	if not (char and C.Gear.can(char)) then return end
	local st = C.Own.climbState()
	if climb.dig then
		if now < climb.digAt then return end
		local side = climb.dig.side
		C.Own.picks[side] = false
		C.Own.picks.Dig = climb.dig.at
		C.Pick.spots[side] = nil
		C.Pick.normals[side] = nil
		climb.dig = nil
		climb.cool = now + 0.12
		climb.saves = (climb.saves or 0) + 1
		return
	end
	if not st or now < climb.cool then return end
	if st.Climb then
		climb.lost = nil
		climb.on = true
		if st.Over then return end
		local poise = char:GetAttribute("Poise") or 100
		local held = C.Own.picks
		if not st.PickR and not st.PickL then
			if not replant(st, held.R and "L" or "R") then replant(st, held.R and "R" or "L") end
		elseif not st.PickR and (not held.R or poise < 35) then
			replant(st, "R")
		elseif not st.PickL and (not held.L or poise < 35) then
			replant(st, "L")
		end
		return
	end
	if C.Own.grounded() then
		climb.on = false
	elseif climb.on and st.Velocity.Y < -15 then
		climb.tick = not climb.tick
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and climb.tick then hum.Jump = true end
	end
end

table.insert(S.conns, RunService.RenderStepped:Connect(function(dt)
	if not alive() then return end
	local ok, err = pcall(combatStep, dt)
	if not ok then combat.lastErr = err end
	if cfg.fastSword or cfg.noStun or cfg.reachOn then mods() end
	if cfg.reachOn then pcall(hookReach) end
	if cfg.autoForge then
		local ok2, err2 = pcall(hookForge)
		if not ok2 then combat.forgeErr = err2 end
	end
	local ok3, err3 = pcall(antiFall)
	if not ok3 then climb.err = err3 end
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
toggle(fight, "Predict Swings", "predict")
toggle(fight, "Auto Counter (after parry)", "autoCounter")
toggle(fight, "Auto Guard (track their blade)", "autoGuard")
toggle(fight, "Auto Dodge (guard fails)", "autoDodge")
toggle(fight, "Auto Draw Cut", "autoDraw")
toggle(fight, "Smart Cut Angle", "smartCut")
toggle(fight, "Dash-In Draw Cut", "dashDraw")
toggle(fight, "Auto Lock-On", "autoLock")
toggle(fight, "No Stun", "noStun")
toggle(fight, "Smart Tactics (evade, punish stuns)", "tactics")
toggle(fight, "Target Bots / Dummies", "targetBots")
local timing = combatTab:Section({ name = "Reaction Delay (ms)", side = "right" })
slider(timing, "Parry Delay", "parryDelay", 0, 400, 0)
slider(timing, "Attack Delay", "attackDelay", 0, 600, 0)
slider(timing, "Guard Delay", "guardDelay", 0, 500, 0)
local tune = combatTab:Section({ name = "Sword", side = "right" })
toggle(tune, "Fast Sword", "fastSword")
slider(tune, "Sword Speed x", "swordSpeed", 1, 3, 2)
toggle(tune, "Reach Extender", "reachOn")
slider(tune, "Extra Reach (studs)", "reachAdd", 0, 2.5, 2)
slider(tune, "Attack Range (thrust)", "atkRange", 4, 12, 1)
slider(tune, "Slash Range", "slashRange", 3, 10, 1)
slider(tune, "Dash Draw Range", "drawRange", 4, 18, 1)
slider(tune, "Draw Cut Reach", "drawReach", 5, 12, 1)
slider(tune, "Parry Range", "parryRange", 5, 14, 1)

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esp = visTab:Section({ name = "ESP", side = "left" })
toggle(esp, "Player ESP", "espPlayers")
toggle(esp, "Bot / Dummy ESP", "espBots")
toggle(esp, "Show Names + Distance", "espNames")
toggle(esp, "Show Blood + Poise", "espStats")
toggle(esp, "Warn When Locked On You", "espLockWarn")
elements.espMaxDist = esp:Slider({ name = "Max Distance", min = 50, max = 1500, default = cfg.espMaxDist, decimals = 0, Callback = function(v) if alive() and ready then cfg.espMaxDist = v save() end end })
local items = visTab:Section({ name = "Items", side = "right" })
toggle(items, "Chest ESP", "espChests")
toggle(items, "Hidden Skin / Weapon ESP", "espSkins")
slider(items, "Item Distance", "itemMaxDist", 100, 5000, 0)
local world = visTab:Section({ name = "World", side = "right" })
toggle(world, "Fullbright", "fullbright")
toggle(world, "No Fog", "noFog")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local helpers = miscTab:Section({ name = "Helpers", side = "right" })
toggle(helpers, "Auto Forge", "autoForge")
toggle(helpers, "Climbing Anti Fall", "antiFall")
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })

function S.Unload()
	for k in pairs(cfg) do if type(cfg[k]) == "boolean" then cfg[k] = false end end
	pcall(applyLighting)
	pcall(applySpeed)
	for _, undo in pairs(restore) do pcall(undo) end
	if combat.origStag and M then M.SC.isStaggered = combat.origStag combat.origStag = nil end
	pcall(function() RunService:UnbindFromRenderStep("EzeAkayukiLight") end)
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() espFolder:Destroy() end)
	if G.EzeAkayuki == S then G.EzeAkayuki = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
