local VERSION = "1.0.0"

local G = getgenv and getgenv() or _G
local TOKEN = {}
G.EzeUAToken = TOKEN
if G.EzeUA and G.EzeUA.Unload then pcall(G.EzeUA.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Teams = game:GetService("Teams")
local LP = Players.LocalPlayer
while not LP do
	task.wait(0.1)
	LP = Players.LocalPlayer
end

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "eze_universal_aimbot.json"

local function notify(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = text, Duration = 6 })
	end)
end

local cfg = {
	aim = false, aimKey = "Right Mouse", bindKey = "Q", aimPart = "Head", method = "Camera", sticky = false,
	fov = 150, showFov = true, smooth = false, smoothness = 5, predict = false, predictMs = 100, maxDist = 1000,
	teamCheck = true, wallCheck = true, npcs = true, skipFrozen = true,
	esp = false, espNames = true, espDist = true, espFriends = false,
}
if isfile and readfile and pcall(isfile, CFG_FILE) and isfile(CFG_FILE) then
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end

local S = { cfg = cfg, conns = {}, rigs = {}, queue = {}, mine = {}, esp = {}, target = nil, mg = 0.6, teamsUseful = false }
G.EzeUA = S
local function alive() return G.EzeUA == S and G.EzeUAToken == TOKEN end

local function save()
	S.cfgDirty = false
	if writefile then pcall(writefile, CFG_FILE, HttpService:JSONEncode(cfg)) end
end

local function hook(signal, fn)
	local ok, conn = pcall(function()
		return signal:Connect(function(...)
			if alive() then pcall(fn, ...) end
		end)
	end)
	if ok and conn then table.insert(S.conns, conn) end
end

local function uiParent()
	local ok, p = pcall(function() return gethui and gethui() end)
	if ok and p then return p end
	ok, p = pcall(function() return game:GetService("CoreGui") end)
	if ok and p then return p end
	return LP:WaitForChild("PlayerGui")
end

local HEAD_KEYS = { "head" }
local TORSO_KEYS = { "uppertorso", "torso", "chest", "upperbody", "body", "spine", "pelvis" }
local ROOT_KEYS = { "humanoidrootpart", "rootpart", "root", "hrp" }
local BASE_PARTS = { "Head", "Torso", "Root", "Closest Part" }

local function headish(name)
	local n = string.lower(name)
	return n:find("head", 1, true) ~= nil and not n:find("phone", 1, true) and not n:find("band", 1, true)
end

local function pickByName(parts, keys)
	for _, key in ipairs(keys) do
		for _, p in ipairs(parts) do
			if string.lower(p.Name) == key then return p end
		end
	end
	for _, key in ipairs(keys) do
		for _, p in ipairs(parts) do
			if string.lower(p.Name):find(key, 1, true) then return p end
		end
	end
end

local function nearestTo(parts, pos)
	local best, bestD
	for _, p in ipairs(parts) do
		local d = (p.Position - pos).Magnitude
		if not bestD or d < bestD then best, bestD = p, d end
	end
	return best
end

local function topmost(parts, root)
	local best, bestY
	local reach = root and math.max(root.Size.Magnitude * 1.5, 3) or math.huge
	for _, p in ipairs(parts) do
		local flat = root and Vector3.new(p.Position.X - root.Position.X, 0, p.Position.Z - root.Position.Z).Magnitude or 0
		if flat <= reach and (not bestY or p.Position.Y > bestY) then best, bestY = p, p.Position.Y end
	end
	return best
end

local function bodyParts(model)
	local list = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstAncestorWhichIsA("Accoutrement") and not d:FindFirstAncestorOfClass("Tool") then
			table.insert(list, d)
			if #list > 150 then break end
		end
	end
	return list
end

local function linkedPlayer(model)
	local owner = Players:GetPlayerFromCharacter(model)
	if owner then return owner, true end
	local n = string.lower(model.Name)
	for _, p in ipairs(Players:GetPlayers()) do
		if #p.Name >= 3 and n:find(string.lower(p.Name), 1, true) then return p, false end
	end
end

local function resolve(model)
	if not model:IsA("Model") or not model:IsDescendantOf(workspace) then return nil end
	local cam = workspace.CurrentCamera
	if cam and model:IsDescendantOf(cam) then return nil end
	local owner, real = linkedPlayer(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local anim = not hum and model:FindFirstChildOfClass("AnimationController")
	local parts = bodyParts(model)
	if #parts == 0 or (#parts > 150 and not real) then return nil end
	local named = {}
	for _, p in ipairs(parts) do
		local n = string.lower(p.Name)
		if not named[n] then named[n] = p end
	end
	local head = named.head or pickByName(parts, HEAD_KEYS)
	local torso = named.uppertorso or named.torso or pickByName(parts, TORSO_KEYS)
	local root = (hum and hum.RootPart) or named.humanoidrootpart or model.PrimaryPart or pickByName(parts, ROOT_KEYS)
	if not hum and not real and not (head and (torso or root)) then
		if not anim or not (head or torso or root) then return nil end
	end
	local center = model:GetBoundingBox().Position
	torso = torso or root or nearestTo(parts, center)
	root = root or torso
	head = head or topmost(parts, root)
	local names, seen = {}, {}
	for _, p in ipairs(parts) do
		if not seen[p.Name] then
			seen[p.Name] = true
			table.insert(names, p.Name)
		end
	end
	table.sort(names)
	local kind = real and "Player" or (owner and "Linked" or "NPC")
	local layout = (named.uppertorso and "R15") or (named.torso and named["left arm"] and "R6") or (hum and "Humanoid") or (anim and "Animated") or "Layout"
	return {
		model = model, hum = hum, anim = anim, head = head, torso = torso, root = root, parts = parts,
		names = names, owner = owner, kind = kind, layout = layout,
		label = owner and owner.DisplayName or model.Name,
	}
end

local function queueModel(m)
	if m and m ~= workspace and m:IsA("Model") then S.queue[m] = true end
end

local function dropEsp(model)
	local e = S.esp[model]
	if not e then return end
	S.esp[model] = nil
	pcall(function() e.hl:Destroy() end)
	pcall(function() e.bb:Destroy() end)
end

local function dropRig(model)
	S.rigs[model] = nil
	S.mine[model] = nil
	if S.target == model then S.target = nil end
	dropEsp(model)
end

local function scanAll()
	local ok, all = pcall(function() return workspace:GetDescendants() end)
	if not ok then return end
	for i, d in ipairs(all) do
		if i % 4000 == 0 then
			task.wait()
			if not alive() then return end
		end
		local c = d.ClassName
		if c == "Humanoid" or c == "AnimationController" then
			queueModel(d.Parent)
		elseif d:IsA("BasePart") and headish(d.Name) then
			queueModel(d:FindFirstAncestorOfClass("Model"))
		end
	end
end

hook(workspace.DescendantAdded, function(d)
	local c = d.ClassName
	if c == "Humanoid" or c == "AnimationController" then
		queueModel(d.Parent)
	elseif d:IsA("BasePart") then
		local parent = d.Parent
		if not parent then return end
		if S.rigs[parent] then
			S.queue[parent] = true
		elseif parent.Parent and S.rigs[parent.Parent] then
			S.queue[parent.Parent] = true
		elseif parent:IsA("Model") and (headish(d.Name) or parent:FindFirstChildOfClass("Humanoid")) then
			S.queue[parent] = true
		end
	end
end)

hook(workspace.DescendantRemoving, function(d)
	if S.rigs[d] then
		dropRig(d)
		return
	end
	if d:IsA("BasePart") or d.ClassName == "Humanoid" then
		local parent = d.Parent
		if parent and S.rigs[parent] then
			S.queue[parent] = true
		elseif parent and parent.Parent and S.rigs[parent.Parent] then
			S.queue[parent.Parent] = true
		end
	end
end)

local function myRoot()
	local char = LP.Character
	local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
	if root then return root end
	local cam = workspace.CurrentCamera
	local subject = cam and cam.CameraSubject
	if subject then
		if subject:IsA("Humanoid") then return subject.RootPart end
		if subject:IsA("BasePart") then return subject end
	end
end

local function refreshMine()
	local mine = {}
	local char = LP.Character
	if char then mine[char] = true end
	local cam = workspace.CurrentCamera
	local subject = cam and cam.CameraSubject
	local subjectModel = subject and subject:FindFirstAncestorOfClass("Model")
	if subjectModel and subjectModel ~= workspace then mine[subjectModel] = true end
	local root = myRoot()
	for model, info in pairs(S.rigs) do
		if info.owner == LP then
			mine[model] = true
		elseif not (info.owner and info.kind == "Player") and root and info.root.Parent and (info.root.Position - root.Position).Magnitude < 3 then
			mine[model] = true
		end
	end
	S.mine = mine
end

local TEAM_ATTRS = { "Team", "TeamName", "TeamId", "TeamID", "Side", "Faction", "Squad", "Alliance" }
local function attrTeam(inst)
	if not inst then return nil end
	for _, a in ipairs(TEAM_ATTRS) do
		local v = inst:GetAttribute(a)
		if v ~= nil then return v end
	end
end

local function colorNear(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.15
end

local function tagColor(model)
	if not model then return nil end
	local hl = model:FindFirstChildWhichIsA("Highlight", true)
	if hl and hl.Enabled then return hl.FillColor end
	local bb = model:FindFirstChildWhichIsA("BillboardGui", true)
	local text = bb and bb:FindFirstChildWhichIsA("TextLabel", true)
	if text then return text.TextColor3 end
end

local function refreshTeams()
	local useful = false
	if #Teams:GetTeams() > 0 and not LP.Neutral then
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and (p.Neutral or p.Team ~= LP.Team) then
				useful = true
				break
			end
		end
	end
	S.teamsUseful = useful
	S.myAttr = attrTeam(LP) or attrTeam(LP.Character)
	S.myColor = tagColor(LP.Character)
end

local function isFriend(info)
	local o = info.owner
	if o == LP then return true end
	if o and S.teamsUseful then
		return not o.Neutral and o.Team == LP.Team
	end
	local theirs = attrTeam(o) or attrTeam(info.model)
	if S.myAttr ~= nil and theirs ~= nil then return S.myAttr == theirs end
	local c = tagColor(info.model)
	if c and S.myColor then return colorNear(c, S.myColor) end
	if c and S.teamsUseful then return colorNear(c, LP.TeamColor.Color) end
	return false
end

local function isDead(info)
	local m = info.model
	if not m.Parent or not info.root.Parent or not m:IsDescendantOf(workspace) then return true end
	if info.hum then
		return info.hum.Health <= 0 or info.hum:GetState() == Enum.HumanoidStateType.Dead
	end
	local h = m:GetAttribute("Health") or m:GetAttribute("HP")
	return type(h) == "number" and h <= 0
end

local function eligible(info, camPos)
	if S.mine[info.model] or info.friend or isDead(info) then return false end
	if info.kind ~= "Player" then
		if not cfg.npcs and not info.owner then return false end
		if cfg.skipFrozen and info.root.Anchored then return false end
	end
	return (info.root.Position - camPos).Magnitude <= cfg.maxDist
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function visible(info, point)
	local cam = workspace.CurrentCamera
	local origin = cam.CFrame.Position
	local ignore = { cam, info.model }
	for m in pairs(S.mine) do table.insert(ignore, m) end
	for _ = 1, 5 do
		rayParams.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, point - origin, rayParams)
		if not hit then return true end
		local p = hit.Instance
		local holder = p:FindFirstAncestorOfClass("Model")
		local other = holder and S.rigs[holder]
		if p:FindFirstAncestorWhichIsA("Accoutrement") or p.Transparency >= 0.9 or (other and other.owner and other.owner == info.owner) then
			table.insert(ignore, p)
		else
			return false
		end
	end
	return false
end

local function screenGap(cam, pos, center)
	local sp, onScreen = cam:WorldToViewportPoint(pos)
	if not onScreen or sp.Z <= 0 then return nil end
	return (Vector2.new(sp.X, sp.Y) - center).Magnitude
end

local function partFor(info, cam, center)
	local choice = cfg.aimPart
	if choice == "Head" then return info.head end
	if choice == "Torso" then return info.torso end
	if choice == "Root" then return info.root end
	if choice == "Closest Part" then
		local best, bestGap
		for _, p in ipairs(info.parts) do
			if p.Parent then
				local gap = screenGap(cam, p.Position, center)
				if gap and (not bestGap or gap < bestGap) then best, bestGap = p, gap end
			end
		end
		return best or info.torso
	end
	for _, p in ipairs(info.parts) do
		if p.Name == choice and p.Parent then return p end
	end
	return info.head
end

local function velocityOf(info)
	local root = info.root
	local now = os.clock()
	local pos = root.Position
	if info.lastPos then
		local dt = now - info.lastAt
		if dt > 0.004 and dt < 0.5 then
			local measured = (pos - info.lastPos) / dt
			info.vel = info.vel and info.vel:Lerp(measured, 0.3) or measured
		end
	end
	info.lastPos, info.lastAt = pos, now
	local v = root.AssemblyLinearVelocity
	if v.Magnitude > 0.5 then return v end
	return info.vel or Vector3.zero
end

local function aimCenter(cam)
	if cfg.method == "Mouse" and UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		return UIS:GetMouseLocation()
	end
	return cam.ViewportSize / 2
end

local function keyHeld()
	if cfg.aimKey == "Always" or (UIS.TouchEnabled and not UIS.MouseEnabled) then return true end
	if UIS:GetFocusedTextBox() then return false end
	if cfg.aimKey == "Left Mouse" then return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end
	if cfg.aimKey == "Custom Key" then return S.bindKey ~= nil and UIS:IsKeyDown(S.bindKey) end
	return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end

local function setBindKey(name)
	local ok, key = pcall(function() return Enum.KeyCode[name] end)
	if ok and key then
		S.bindKey = key
		cfg.bindKey = key.Name
	end
end
setBindKey(cfg.bindKey)

local function pickTarget(cam, center)
	local camPos = cam.CFrame.Position
	local found = {}
	for _, info in pairs(S.rigs) do
		if eligible(info, camPos) then
			local part = partFor(info, cam, center)
			local gap = part and part.Parent and screenGap(cam, part.Position, center)
			if gap and gap <= cfg.fov then table.insert(found, { info = info, part = part, gap = gap }) end
		end
	end
	table.sort(found, function(a, b) return a.gap < b.gap end)
	for _, hit in ipairs(found) do
		if not cfg.wallCheck or visible(hit.info, hit.part.Position) then return hit.info, hit.part end
	end
end

local function keepTarget(info, cam, center)
	if not info or isDead(info) or S.mine[info.model] then return nil end
	local part = partFor(info, cam, center)
	if not part or not part.Parent then return nil end
	if cfg.sticky then return part end
	local gap = screenGap(cam, part.Position, center)
	if not gap or gap > cfg.fov then return nil end
	if cfg.wallCheck and not visible(info, part.Position) then return nil end
	return part
end

local function aimCamera(cam, point, dt)
	local cf = cam.CFrame
	local offset = point - cf.Position
	if offset.Magnitude < 0.1 then return end
	local dir = offset.Unit
	if cfg.smooth then
		local a = 1 - math.exp(-dt * 60 / math.max(cfg.smoothness, 1))
		dir = cf.LookVector:Lerp(dir, a)
		if dir.Magnitude < 1e-3 then return end
		dir = dir.Unit
	end
	cam.CFrame = CFrame.lookAt(cf.Position, cf.Position + dir)
end

local function aimMouse(cam, point, center)
	local sp, onScreen = cam:WorldToViewportPoint(point)
	if sp.Z <= 0 then return end
	local err = Vector2.new(sp.X, sp.Y) - center
	if S.lastErr then
		local flipped = (err.X * S.lastErr.X < 0 and math.abs(err.X) > 3) or (err.Y * S.lastErr.Y < 0 and math.abs(err.Y) > 3)
		if flipped then
			S.mg = math.max(S.mg * 0.7, 0.05)
		elseif err.Magnitude > 20 then
			S.mg = math.min(S.mg * 1.03, 1)
		end
	end
	S.lastErr = err
	local gain = cfg.smooth and S.mg / math.max(cfg.smoothness, 1) * 2 or S.mg
	local move = err * math.min(gain, 1)
	if move.Magnitude < 0.5 or not onScreen and err.Magnitude > 4000 then return end
	mousemoverel(move.X, move.Y)
end

local fovGui = Instance.new("ScreenGui")
fovGui.Name = "EzeUAFov"
fovGui.IgnoreGuiInset = true
fovGui.ResetOnSpawn = false
fovGui.DisplayOrder = 998
local ring = Instance.new("Frame")
ring.AnchorPoint = Vector2.new(0.5, 0.5)
ring.BackgroundTransparency = 1
ring.Visible = false
ring.Parent = fovGui
Instance.new("UICorner", ring).CornerRadius = UDim.new(1, 0)
local ringStroke = Instance.new("UIStroke")
ringStroke.Color = Color3.fromRGB(120, 180, 255)
ringStroke.Thickness = 1.5
ringStroke.Transparency = 0.35
ringStroke.Parent = ring
pcall(function() fovGui.Parent = uiParent() end)

local espFolder = Instance.new("Folder")
espFolder.Name = "EzeUAEsp"
pcall(function() espFolder.Parent = uiParent() end)

local function aimStep(dt)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local center = aimCenter(cam)
	ring.Visible = cfg.aim and cfg.showFov
	if ring.Visible then
		ring.Position = UDim2.fromOffset(center.X, center.Y)
		ring.Size = UDim2.fromOffset(cfg.fov * 2, cfg.fov * 2)
	end
	if not cfg.aim or not keyHeld() then
		S.target, S.lastErr = nil, nil
		return
	end
	local info = S.target and S.rigs[S.target]
	local part = keepTarget(info, cam, center)
	if not part then
		info, part = pickTarget(cam, center)
		S.lastErr = nil
	end
	S.target = info and info.model
	S.lastPart = part and part.Name
	if not info then return end
	if info ~= S.lastInfo then
		S.lastInfo = info
		info.lastPos, info.vel = nil, nil
	end
	local vel = velocityOf(info)
	local point = part.Position
	if cfg.predict then point += vel * (cfg.predictMs / 1000) end
	if cfg.method == "Mouse" and mousemoverel then
		aimMouse(cam, point, center)
	else
		aimCamera(cam, point, dt)
	end
end

pcall(function()
	RunService:BindToRenderStep("EzeUAim", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if alive() then pcall(aimStep, dt) end
	end)
end)

local function updateEsp()
	if not cfg.esp then
		for model in pairs(S.esp) do dropEsp(model) end
		return
	end
	local cam = workspace.CurrentCamera
	local camPos = cam.CFrame.Position
	local list = {}
	for model, info in pairs(S.rigs) do
		if not S.mine[model] and not isDead(info) and (cfg.espFriends or not info.friend) and not (cfg.skipFrozen and info.kind ~= "Player" and info.root.Anchored) and (cfg.npcs or info.owner) then
			local dist = (info.root.Position - camPos).Magnitude
			if dist <= cfg.maxDist then table.insert(list, { info = info, dist = dist }) end
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)
	local keep = {}
	for i = 1, math.min(#list, 30) do
		local info, dist = list[i].info, list[i].dist
		local model = info.model
		keep[model] = true
		local e = S.esp[model]
		if not e then
			local hl = Instance.new("Highlight")
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.FillTransparency = 0.6
			hl.OutlineTransparency = 0.1
			hl.Adornee = model
			hl.Parent = espFolder
			local bb = Instance.new("BillboardGui")
			bb.AlwaysOnTop = true
			bb.Size = UDim2.fromOffset(220, 34)
			bb.StudsOffset = Vector3.new(0, 2.6, 0)
			bb.Parent = espFolder
			local text = Instance.new("TextLabel")
			text.BackgroundTransparency = 1
			text.Size = UDim2.fromScale(1, 1)
			text.Font = Enum.Font.GothamBold
			text.TextSize = 13
			text.TextStrokeTransparency = 0.4
			text.TextColor3 = Color3.new(1, 1, 1)
			text.TextWrapped = true
			text.Parent = bb
			e = { hl = hl, bb = bb, text = text }
			S.esp[model] = e
		end
		local color = info.friend and Color3.fromRGB(90, 220, 120) or (model == S.target and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(255, 70, 70))
		e.hl.FillColor, e.hl.OutlineColor = color, color
		e.bb.Adornee = info.head.Parent and info.head or info.root
		local parts = {}
		if cfg.espNames then table.insert(parts, info.label) end
		if cfg.espDist then table.insert(parts, math.floor(dist) .. "m") end
		e.text.Text = table.concat(parts, "  ")
		e.bb.Enabled = #parts > 0
	end
	for model in pairs(S.esp) do
		if not keep[model] then dropEsp(model) end
	end
end

local okLib, Library = pcall(function() return loadstring(game:HttpGet(REPO .. "lib/eze_ui.lua"))() end)
if not alive() then
	if okLib and type(Library) == "table" then pcall(function() Library:Unload() end) end
	return
end
if not okLib or type(Library) ~= "table" then
	notify("Couldn't load the menu. Run it again.")
	S.Unload = function()
		if G.EzeUA == S then G.EzeUA = nil end
		for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
		pcall(function() RunService:UnbindFromRenderStep("EzeUAim") end)
		pcall(function() fovGui:Destroy() end)
		pcall(function() espFolder:Destroy() end)
	end
	S.Unload()
	return
end

local function setCfg(key)
	return function(v)
		cfg[key] = v
		S.cfgDirty = true
	end
end

local win = Library:window({ name = "Eze Hub" })

local aimTab = win:Tab({ name = "Aimbot", icon = "lucide:crosshair" })
local ab = aimTab:Section({ name = "Aimbot", side = "left" })
ab:Toggle({ name = "Aimbot", default = cfg.aim, Callback = setCfg("aim") })
ab:Dropdown({ name = "Aim Key", items = { "Right Mouse", "Left Mouse", "Custom Key", "Always" }, default = cfg.aimKey, Callback = setCfg("aimKey") })
ab:Keybind({ name = "Custom Key", default = S.bindKey, Callback = function(k)
	setBindKey(k.Name)
	S.cfgDirty = true
end })
local partDrop = ab:Dropdown({ name = "Aim Part", items = BASE_PARTS, default = cfg.aimPart, Callback = setCfg("aimPart") })
ab:Dropdown({ name = "Aim Method", items = { "Camera", "Mouse" }, default = cfg.method, Callback = setCfg("method") })
ab:Toggle({ name = "Sticky Target", default = cfg.sticky, Callback = setCfg("sticky") })
ab:Label({ name = "Hold the aim key to lock on the target closest to your crosshair. Sticky Target keeps it even outside the circle or behind walls, until it dies or you let go." })
ab:Label({ name = "Aim Part lists the parts found on your current target. Use Mouse if the game fights the camera." })

local tu = aimTab:Section({ name = "Tuning", side = "right" })
tu:Slider({ name = "FOV Radius", min = 20, max = 600, default = cfg.fov, decimals = 0, Callback = setCfg("fov") })
tu:Toggle({ name = "Show FOV Circle", default = cfg.showFov, Callback = setCfg("showFov") })
tu:Toggle({ name = "Smooth Aim", default = cfg.smooth, Callback = setCfg("smooth") })
tu:Slider({ name = "Smoothness", min = 1, max = 20, default = cfg.smoothness, decimals = 0, Callback = setCfg("smoothness") })
tu:Toggle({ name = "Prediction", default = cfg.predict, Callback = setCfg("predict") })
tu:Slider({ name = "Prediction (ms)", min = 0, max = 400, default = cfg.predictMs, decimals = 0, Callback = setCfg("predictMs") })
tu:Slider({ name = "Max Distance", min = 50, max = 5000, default = cfg.maxDist, decimals = 0, Callback = setCfg("maxDist") })
tu:Label({ name = "Smooth Aim off is a hard lock. Prediction leads moving targets by their speed." })

local tgTab = win:Tab({ name = "Targets", icon = "lucide:users" })
local fl = tgTab:Section({ name = "Filters", side = "left" })
fl:Toggle({ name = "Team Check", default = cfg.teamCheck, Callback = setCfg("teamCheck") })
fl:Toggle({ name = "Wall Check", default = cfg.wallCheck, Callback = setCfg("wallCheck") })
fl:Toggle({ name = "Target NPCs", default = cfg.npcs, Callback = setCfg("npcs") })
fl:Toggle({ name = "Skip Frozen Rigs", default = cfg.skipFrozen, Callback = setCfg("skipFrozen") })
fl:Label({ name = "Team Check reads teams, team attributes and the game's own highlight and name tag colors." })
fl:Label({ name = "Frozen rigs are anchored models like menu dummies and statues." })

local det = tgTab:Section({ name = "Detector", side = "right" })
local rigLabel = det:Label({ name = "Scanning the map" })
local layoutLabel = det:Label({ name = " " })
local targetLabel = det:Label({ name = "Target: none" })
det:Button({ name = "Rescan Workspace", Callback = function() task.spawn(scanAll) end })
det:Label({ name = "Finds players, NPCs and custom rigs anywhere in the map, by Humanoid, AnimationController or body part names." })

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local es = visTab:Section({ name = "ESP", side = "left" })
es:Toggle({ name = "ESP", default = cfg.esp, Callback = setCfg("esp") })
es:Toggle({ name = "Names", default = cfg.espNames, Callback = setCfg("espNames") })
es:Toggle({ name = "Distance", default = cfg.espDist, Callback = setCfg("espDist") })
es:Toggle({ name = "Show Teammates", default = cfg.espFriends, Callback = setCfg("espFriends") })
es:Label({ name = "Shows the closest 30 rigs the detector found. Red is an enemy, yellow is your target, green is a teammate." })

local miscTab = win:Tab({ name = "Hub", icon = "lucide:settings" })
local hubSec = miscTab:Section({ name = "Hub", side = "left" })
hubSec:Button({ name = "Close Hub", Callback = function() S.Unload() end })
hubSec:Label({ name = "Universal Aimbot v" .. VERSION .. ". Right Control opens and closes the menu." })

function S.Unload()
	if G.EzeUA == S then G.EzeUA = nil end
	save()
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() RunService:UnbindFromRenderStep("EzeUAim") end)
	for model in pairs(S.esp) do dropEsp(model) end
	pcall(function() fovGui:Destroy() end)
	pcall(function() espFolder:Destroy() end)
	pcall(function() Library:Unload() end)
end

local function partSource()
	local info = S.target and S.rigs[S.target]
	if info then return info end
	local cam = workspace.CurrentCamera
	local center = aimCenter(cam)
	local best, bestGap
	for _, r in pairs(S.rigs) do
		if not S.mine[r.model] and not isDead(r) then
			local gap = screenGap(cam, r.torso.Position, center)
			if gap and (not bestGap or gap < bestGap) then best, bestGap = r, gap end
		end
	end
	return best
end

local function refreshPartList()
	local src = partSource()
	local items = table.clone(BASE_PARTS)
	if src then
		for _, n in ipairs(src.names) do
			if not table.find(items, n) then table.insert(items, n) end
		end
	end
	if not table.find(items, cfg.aimPart) then table.insert(items, cfg.aimPart) end
	local sig = table.concat(items, "|")
	if sig ~= S.partSig then
		S.partSig = sig
		partDrop:set_items(items)
	end
end

local function refreshStatus()
	local players, linked, npcs, frozen, friends = 0, 0, 0, 0, 0
	local layouts = {}
	for _, info in pairs(S.rigs) do
		if not S.mine[info.model] then
			if info.kind == "Player" then players += 1 elseif info.kind == "Linked" then linked += 1 else npcs += 1 end
			if info.kind ~= "Player" and info.root.Anchored then frozen += 1 end
			if info.friend then friends += 1 end
			layouts[info.layout] = (layouts[info.layout] or 0) + 1
		end
	end
	local mineCount = 0
	for _ in pairs(S.mine) do mineCount += 1 end
	rigLabel:set(("Rigs: %d players, %d NPCs, %d linked copies. %d frozen, %d teammates, %d yours."):format(players, npcs, linked, frozen, friends, mineCount))
	local parts = {}
	for k, v in pairs(layouts) do table.insert(parts, k .. " " .. v) end
	table.sort(parts)
	layoutLabel:set("Layouts: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
	local info = S.target and S.rigs[S.target]
	targetLabel:set(info and ("Target: " .. info.label .. " (" .. tostring(S.lastPart) .. ")") or "Target: none")
end

task.spawn(scanAll)

task.spawn(function()
	while alive() do
		local n = 0
		for model in pairs(S.queue) do
			S.queue[model] = nil
			local old = S.rigs[model]
			local ok, info = pcall(resolve, model)
			if ok and info then
				if old then info.friend, info.lastPos, info.lastAt, info.vel = old.friend, old.lastPos, old.lastAt, old.vel end
				S.rigs[model] = info
			elseif old then
				dropRig(model)
			end
			n += 1
			if n >= 40 then break end
		end
		task.wait(0.1)
	end
end)

task.spawn(function()
	local ticks = 0
	while alive() do
		pcall(refreshMine)
		pcall(refreshTeams)
		for model, info in pairs(S.rigs) do
			if not model:IsDescendantOf(workspace) then
				dropRig(model)
			else
				local ok, friend = pcall(isFriend, info)
				info.friend = cfg.teamCheck and ok and friend or false
			end
		end
		pcall(updateEsp)
		pcall(refreshPartList)
		pcall(refreshStatus)
		ticks += 1
		if S.cfgDirty and ticks % 8 == 0 then save() end
		task.wait(0.25)
	end
end)

notify("Universal Aimbot loaded. Right Control opens the menu.")
