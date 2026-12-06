local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeBPToken = TOKEN
local prev = G.EzeBP and G.EzeBP.cfg
if G.EzeBP and G.EzeBP.Unload then pcall(G.EzeBP.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local PS = LP:WaitForChild("PlayerScripts")
local WeaponClient = PS:WaitForChild("WeaponClient", 60)
while LP:GetAttribute("SkinLoaded") ~= true and G.EzeBPToken == TOKEN do task.wait(0.5) end
if G.EzeBPToken ~= TOKEN then return end

local Remotes = RS:WaitForChild("Remotes")
local ClientLog = Remotes:WaitForChild("ClientLog", 30)

local cfg = {
	silent = false, silentFov = 120, silentChance = 100,
	aim = false, aimKey = "Right Mouse", aimFov = 150, aimSmooth = 4,
	aimPart = "Head", teamCheck = true, wallCheck = true, showFov = true,
	trigger = false, triggerDelay = 40,
	esp = false, espBox = true, espNames = true, espHealth = true, espDist = true,
	unlockAll = false,
}
local CFG_FILE = "brutalpvp_hub_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, esp = {} }
G.EzeBP = S
local function alive() return G.EzeBP == S end
local function conn(c) table.insert(S.conns, c) return c end

local function cam() return workspace.CurrentCamera end

local function sameSide(p)
	local mine, theirs = LP:GetAttribute("InArena") == true, p:GetAttribute("InArena") == true
	if mine ~= theirs then return true end
	local a, b = LP:GetAttribute("MatchTeam"), p:GetAttribute("MatchTeam")
	return a ~= nil and a == b
end

local function enemies()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and not (cfg.teamCheck and sameSide(p)) then
			local c = p.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 and c:FindFirstChild("Head") then table.insert(list, { p = p, c = c, h = h }) end
		end
	end
	return list
end

local function partOf(c)
	if cfg.aimPart == "Torso" then return c:FindFirstChild("UpperTorso") or c:FindFirstChild("HumanoidRootPart") end
	return c:FindFirstChild("Head")
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.IgnoreWater = true
local function visible(part, c)
	local ex = { cam(), LP.Character, c }
	for _, n in ipairs({ "FX", "ClientHitboxes", "TacticalFx", "LocalStepBlockers" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(ex, f) end
	end
	rp.FilterDescendantsInstances = ex
	local o = cam().CFrame.Position
	local hit = workspace:Raycast(o, part.Position - o, rp)
	return hit == nil or hit.Instance:IsDescendantOf(c)
end

local function bestTarget(radius, forceWall)
	local camera = cam()
	local vp = camera.ViewportSize
	local center = Vector2.new(vp.X / 2, vp.Y / 2)
	local best, bestD
	for _, e in ipairs(enemies()) do
		local part = partOf(e.c)
		if part then
			local pos, on = camera:WorldToViewportPoint(part.Position)
			if on then
				local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
				if d <= radius and (not bestD or d < bestD) and ((not cfg.wallCheck and not forceWall) or visible(part, e.c)) then
					best, bestD = part, d
				end
			end
		end
	end
	return best
end

local function newDrawing(kind, props)
	local ok, d = pcall(Drawing.new, kind)
	if not ok then return nil end
	for k, v in pairs(props) do pcall(function() d[k] = v end) end
	return d
end

local fovCircle = newDrawing("Circle", { Thickness = 1, NumSides = 64, Filled = false, Color = Color3.fromRGB(120, 170, 255), Transparency = 0.8, Visible = false })

local function aimHeld()
	if cfg.aimKey == "Always" then return true end
	local btn = cfg.aimKey == "Left Mouse" and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2
	return UIS:IsMouseButtonPressed(btn)
end

S.silentPart = nil
conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	local camera = cam()
	local vp = camera.ViewportSize
	if fovCircle then
		fovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
		fovCircle.Radius = cfg.silent and cfg.silentFov or cfg.aimFov
		fovCircle.Visible = cfg.showFov and (cfg.silent or cfg.aim)
	end
	S.silentPart = cfg.silent and bestTarget(cfg.silentFov) or nil
	if cfg.aim and aimHeld() and mousemoverel and not UIS:GetFocusedTextBox() then
		local part = bestTarget(cfg.aimFov)
		if part then
			local pos = camera:WorldToViewportPoint(part.Position)
			local s = 1 / math.max(cfg.aimSmooth, 1)
			pcall(mousemoverel, (pos.X - vp.X / 2) * s, (pos.Y - vp.Y / 2) * s)
		end
	end
end))

S.fake = {}
S.real = {}
local SLOTS = { Primary = true, Pistol = true, Melee = true }

local function namesFake(v, depth)
	if type(v) == "string" then return S.fake[v] == true end
	if type(v) == "table" and depth < 3 then
		for k, x in pairs(v) do
			if namesFake(k, depth + 1) or namesFake(x, depth + 1) then return true end
		end
	end
	return false
end

function S.outgoing(self, ...)
	if self == S.saveSettings then
		local t = ...
		if type(t) == "table" then
			S.settings = t
			local changed
			for slot in pairs(SLOTS) do
				if S.fake[t[slot]] then
					changed = changed or table.clone(t)
					changed[slot] = S.real[slot]
				end
			end
			if changed then return "args", changed end
		end
		return nil
	end
	if next(S.fake) and self ~= S.caseModels then
		for i = 1, select("#", ...) do
			if namesFake(select(i, ...), 0) then return "drop" end
		end
	end
	return nil
end

if not G.EzeBPNC and hookmetamethod then
	G.EzeBPNC = true
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if not checkcaller() then
			local s = G.EzeBP
			if s then
				local m = getnamecallmethod()
				if m == "ViewportPointToRay" then
					if s.silentPart and s.cfg.silent and self == workspace.CurrentCamera and getcallingscript() == s.weaponClient then
						local ok, r = pcall(old, self, ...)
						if ok and typeof(r) == "Ray" and s.silentPart.Parent and math.random(1, 100) <= s.cfg.silentChance then
							return Ray.new(r.Origin, (s.silentPart.Position - r.Origin).Unit)
						end
						if ok then return r end
					end
				elseif m == "FireServer" or m == "InvokeServer" then
					if self == s.clientLog and (...) == "trace" then return nil end
					local ok, act, a = pcall(s.outgoing, self, ...)
					if ok and act == "drop" then return nil end
					if ok and act == "args" then return old(self, a) end
				end
			end
		end
		return old(self, ...)
	end))
end
S.weaponClient = WeaponClient
S.clientLog = ClientLog
S.saveSettings = RS:WaitForChild("TacticalRemotes"):WaitForChild("SaveSettings")
S.caseModels = RS:WaitForChild("CaseRemotes"):WaitForChild("CaseModels")

local triggerDown = false
local function releaseTrigger()
	if triggerDown then
		triggerDown = false
		pcall(mouse1release)
	end
end
task.spawn(function()
	while alive() do
		local holding = LP.Character and LP.Character:FindFirstChildOfClass("Tool")
		if cfg.trigger and holding and holding:GetAttribute("Weapon") and not UIS:GetFocusedTextBox() then
			local part = bestTarget(14, true)
			if part and not triggerDown then
				if cfg.triggerDelay > 0 then task.wait(cfg.triggerDelay / 1000) end
				if alive() and cfg.trigger and bestTarget(14, true) then
					triggerDown = true
					pcall(mouse1press)
				end
			elseif not part then
				releaseTrigger()
			end
		else
			releaseTrigger()
		end
		task.wait()
	end
	releaseTrigger()
end)

local function newEsp()
	return {
		box = newDrawing("Square", { Thickness = 1, Filled = false, Color = Color3.fromRGB(255, 70, 70), Visible = false }),
		text = newDrawing("Text", { Size = 13, Center = true, Outline = true, Color = Color3.new(1, 1, 1), Visible = false }),
	}
end
local function hideEsp(e)
	if e.box then e.box.Visible = false end
	if e.text then e.text.Visible = false end
end
local function clearEsp()
	for p, e in pairs(S.esp) do
		if e.box then pcall(function() e.box:Remove() end) end
		if e.text then pcall(function() e.text:Remove() end) end
		S.esp[p] = nil
	end
end

conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	if not cfg.esp then
		for _, e in pairs(S.esp) do hideEsp(e) end
		return
	end
	local camera = cam()
	local seen = {}
	for _, en in ipairs(enemies()) do
		local root = en.c:FindFirstChild("HumanoidRootPart")
		if root then
			seen[en.p] = true
			local e = S.esp[en.p] or newEsp()
			S.esp[en.p] = e
			local top, on1 = camera:WorldToViewportPoint(root.Position + Vector3.new(0, 3, 0))
			local bot, on2 = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3.2, 0))
			if on1 or on2 then
				local h = math.abs(bot.Y - top.Y)
				local w = h * 0.55
				if e.box then
					e.box.Size = Vector2.new(w, h)
					e.box.Position = Vector2.new(top.X - w / 2, top.Y)
					e.box.Visible = cfg.espBox
				end
				if e.text then
					local parts = {}
					if cfg.espNames then table.insert(parts, en.p.DisplayName) end
					if cfg.espHealth then
						local s = math.floor(en.h.Health) .. " HP"
						local ar = en.c:GetAttribute("Armor")
						if type(ar) == "number" and ar > 0 then s = s .. " +" .. math.floor(ar) end
						table.insert(parts, s)
					end
					if cfg.espDist then table.insert(parts, math.floor((root.Position - camera.CFrame.Position).Magnitude) .. "m") end
					e.text.Text = table.concat(parts, "  ")
					e.text.Position = Vector2.new(top.X, top.Y - 16)
					e.text.Visible = #parts > 0
				end
			else
				hideEsp(e)
			end
		end
	end
	for p, e in pairs(S.esp) do
		if not seen[p] then hideEsp(e) end
		if not p.Parent then
			if e.box then pcall(function() e.box:Remove() end) end
			if e.text then pcall(function() e.text:Remove() end) end
			S.esp[p] = nil
		end
	end
end))

local CaseConfig = require(RS:WaitForChild("CaseConfig"))
local TW = require(RS:WaitForChild("TacticalWeapons"))

local function trackReal()
	if LP:GetAttribute("InArena") == true then return end
	for _, holder in ipairs({ LP:FindFirstChild("Backpack"), LP.Character }) do
		if holder then
			for _, t in ipairs(holder:GetChildren()) do
				if t:IsA("Tool") then
					local melee, src = t:GetAttribute("TacticalMelee"), t:GetAttribute("SourceWeapon")
					if melee and not S.fake[melee] then
						S.real.Melee = melee
					elseif src and not S.fake[src] then
						S.real[t:GetAttribute("HotbarClass") == "Pistol" and "Pistol" or "Primary"] = src
					end
				end
			end
		end
	end
end

local function unlockAll()
	trackReal()
	for _, list in ipairs({ TW.List, TW.Melee }) do
		for key in pairs(list) do
			if type(key) == "string" and not S.fake[key] and not CaseConfig.IsOwned(LP, key) then
				S.fake[key] = true
				LP:SetAttribute("Own_" .. key, true)
			end
		end
	end
end

local function relockAll()
	for key in pairs(S.fake) do LP:SetAttribute("Own_" .. key, nil) end
	S.fake = {}
end

local CaseModels = require(PS:WaitForChild("TacticalClient"):WaitForChild("CaseModels"))
S.vis = {}

local function findSettings()
	local best
	for _, v in ipairs(getgc and getgc(true) or {}) do
		if type(v) == "table" and type(rawget(v, "Melee")) == "string" and type(rawget(v, "Primary")) == "string" and type(rawget(v, "Pistol")) == "string" then
			local n = 0
			for _ in pairs(v) do n += 1 end
			if n > 10 and (not best or S.fake[v.Melee] or S.fake[v.Primary] or S.fake[v.Pistol]) then best = v end
		end
	end
	return best
end

local function slotOf(t)
	if t:GetAttribute("TacticalMelee") then return "Melee", t:GetAttribute("TacticalMelee") end
	local src = t:GetAttribute("SourceWeapon")
	if src then return t:GetAttribute("HotbarClass") == "Pistol" and "Pistol" or "Primary", src end
end

local function removeVisual(t)
	local v = S.vis[t]
	if not v then return end
	S.vis[t] = nil
	pcall(function() v.model:Destroy() end)
	for part, tr in pairs(v.hidden) do
		if part.Parent then part.Transparency = tr end
	end
end

local function addVisual(t, key)
	local handle = t:FindFirstChild("Handle")
	local src = CaseModels.Find(key)
	if not handle then return end
	if not src then
		pcall(CaseModels.Request, { key })
		return
	end
	local srcHandle = src:FindFirstChild("Handle")
	if not srcHandle then return end
	local model = src:Clone()
	local origin = srcHandle.CFrame
	local hidden = {}
	for _, d in ipairs(t:GetDescendants()) do
		if d:IsA("BasePart") and d ~= handle then
			hidden[d] = d.Transparency
			d.Transparency = 1
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then d:Destroy() end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name == "Handle" then
				d.Transparency = 1
			end
			local rel = origin:ToObjectSpace(d.CFrame)
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CFrame = handle.CFrame * rel
			local w = Instance.new("Weld")
			w.Part0 = handle
			w.Part1 = d
			w.C0 = rel
			w.Parent = d
		end
	end
	model.Name = "EzeVisual"
	model.Parent = t
	S.vis[t] = { key = key, model = model, hidden = hidden }
end

local function updateVisuals()
	local set = S.settings
	if not set or not cfg.unlockAll then
		for t in pairs(S.vis) do removeVisual(t) end
		return
	end
	local seen = {}
	for _, holder in ipairs({ LP:FindFirstChild("Backpack"), LP.Character }) do
		if holder then
			for _, t in ipairs(holder:GetChildren()) do
				if t:IsA("Tool") then
					local slot, real = slotOf(t)
					local want = slot and set[slot]
					if want and want ~= real and S.fake[want] then
						seen[t] = true
						local v = S.vis[t]
						if not (v and v.key == want and v.model.Parent == t) then
							removeVisual(t)
							addVisual(t, want)
						end
					end
				end
			end
		end
	end
	for t in pairs(S.vis) do
		if not seen[t] or not t.Parent then removeVisual(t) end
	end
end

task.spawn(function()
	while alive() do
		pcall(trackReal)
		if cfg.unlockAll then pcall(unlockAll) end
		if cfg.unlockAll and not S.settings then S.settings = findSettings() end
		pcall(updateVisuals)
		task.wait(0.5)
	end
end)

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key) return function(v) cfg[key] = v end end
local function toggle(sec, name, key, cb)
	return sec:Toggle({ name = name, default = cfg[key], Callback = cb or setCfg(key) })
end
local function slider(sec, name, key, min, max)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = 0, Callback = setCfg(key) })
end
local function dropdown(sec, name, key, items, cb)
	return sec:Dropdown({ name = name, items = items, default = cfg[key], Callback = cb or setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local combatTab = win:Tab({ name = "Combat", icon = "lucide:crosshair" })
local sa = combatTab:Section({ name = "Silent Aim", side = "left" })
toggle(sa, "Silent Aim", "silent")
slider(sa, "FOV Radius", "silentFov", 20, 600)
slider(sa, "Hit Chance %", "silentChance", 1, 100)
sa:Label({ name = "Your shots bend to the closest enemy inside the circle. Your camera doesn't move." })
local ts = combatTab:Section({ name = "Targeting", side = "left" })
dropdown(ts, "Target Part", "aimPart", { "Head", "Torso" })
toggle(ts, "Team Check", "teamCheck")
toggle(ts, "Visible Check", "wallCheck")
toggle(ts, "Show FOV Circle", "showFov")
local ab = combatTab:Section({ name = "Aimbot", side = "right" })
toggle(ab, "Aimbot", "aim")
dropdown(ab, "Aim Key", "aimKey", { "Right Mouse", "Left Mouse", "Always" })
slider(ab, "FOV Radius", "aimFov", 20, 600)
slider(ab, "Smoothing", "aimSmooth", 1, 20)
local tb = combatTab:Section({ name = "Triggerbot", side = "right" })
toggle(tb, "Triggerbot", "trigger")
slider(tb, "Delay (ms)", "triggerDelay", 0, 300)
tb:Label({ name = "Fires while a visible enemy is under your crosshair." })

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local es = visTab:Section({ name = "ESP", side = "left" })
toggle(es, "ESP", "esp")
toggle(es, "Boxes", "espBox")
toggle(es, "Names", "espNames")
toggle(es, "Health + Armor", "espHealth")
toggle(es, "Distance", "espDist")

local skTab = win:Tab({ name = "Skins", icon = "lucide:palette" })
local ul = skTab:Section({ name = "Inventory", side = "left" })
toggle(ul, "Unlock All Items", "unlockAll", function(v)
	cfg.unlockAll = v
	if v then pcall(unlockAll) else pcall(relockAll) pcall(updateVisuals) end
end)
ul:Label({ name = "Every gun and knife shows as owned in the game's Inventory menu. Equip any of them there and you hold it in game. Only you see it; your real weapon still does the shooting." })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })

function S.Unload()
	if G.EzeBP == S then G.EzeBP = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	releaseTrigger()
	clearEsp()
	for t in pairs(S.vis) do pcall(removeVisual, t) end
	pcall(relockAll)
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	pcall(function() Library:Unload() end)
end

task.spawn(function()
	while alive() do
		local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
		if ok and json ~= S.savedJson and writefile then
			S.savedJson = json
			pcall(writefile, CFG_FILE, json)
		end
		task.wait(2)
	end
end)
Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
