local VERSION = "1.4.0"

local G = getgenv()
local TOKEN = {}
G.EzeA51Token = TOKEN
local prev = G.EzeA51 and G.EzeA51.cfg
if G.EzeA51 and G.EzeA51.Unload then pcall(G.EzeA51.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local LP = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "area51_hub_cfg.json"
local MAX_RADIUS = 18

local AMMO = {
	Pistol = { max = 150, color = Color3.fromRGB(240, 196, 92) },
	Rifle = { max = 200, color = Color3.fromRGB(150, 196, 92) },
	Shells = { max = 40, color = Color3.fromRGB(232, 84, 64) },
	Sniper = { max = 25, color = Color3.fromRGB(120, 210, 200) },
	Explosive = { max = 10, color = Color3.fromRGB(255, 140, 40) },
}
local LOOT = {
	Scrap = { attr = "R51Scrap", toggle = "salvage", esp = "espSalvage", stat = "scrap", color = Color3.fromRGB(214, 218, 220) },
	Cash = { attr = "R51Cash", toggle = "money", esp = "espMoney", stat = "cash", color = Color3.fromRGB(110, 230, 120) },
}
LOOT.Minigun = { toggle = "minigun", esp = "espMunition", stat = "minigun", color = Color3.fromRGB(190, 150, 255), max = 1 }
for ammo, info in pairs(AMMO) do
	LOOT[ammo] = { attr = "R51Ammo_" .. ammo, toggle = "munition", esp = "espMunition", stat = "ammo", color = info.color, max = info.max }
end

local cfg = {
	salvage = false, munition = false, money = false, minigun = false, sprint = false, valuables = false, pickPrice = 30, radius = MAX_RADIUS, delay = 0.1,
	espSalvage = false, espMunition = false, espMoney = false, espValuable = false, minPrice = 60, espRange = 400,
}
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	prev = ok and data or nil
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end
cfg.radius = math.clamp(cfg.radius, 5, MAX_RADIUS)

local S = { conns = {}, cfg = cfg, stats = { scrap = 0, ammo = 0, cash = 0, minigun = 0, value = 0, misses = 0 } }
G.EzeA51 = S
local function alive() return G.EzeA51 == S end

local function root()
	local char = LP.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") or nil
end

local props = {}
local function watchProp(prompt)
	if prompt:IsA("ProximityPrompt") and prompt.Name == "SalvagePrompt" then
		local item = prompt:FindFirstAncestorOfClass("Model")
		if item then props[item] = prompt end
	end
end

task.spawn(function()
	local map = workspace:WaitForChild("Map", 60)
	if not map or not alive() then return end
	table.insert(S.conns, map.DescendantAdded:Connect(watchProp))
	for _, prompt in ipairs(map:GetDescendants()) do watchProp(prompt) end
end)

local function promptOf(item)
	return props[item] or item:FindFirstChildWhichIsA("ProximityPrompt", true)
end

local function lootItems()
	local map = workspace:FindFirstChild("Map")
	local ground = map and map:FindFirstChild("R51Loot")
	local items = ground and ground:GetChildren() or {}
	local vehicles = workspace:FindFirstChild("R51Vehicles")
	for _, truck in ipairs(vehicles and vehicles:GetChildren() or {}) do
		local cargo = truck:FindFirstChild("R51Cargo")
		for _, item in ipairs(cargo and cargo:GetChildren() or {}) do table.insert(items, item) end
	end
	for item, prompt in pairs(props) do
		if prompt:IsDescendantOf(workspace) and item:IsDescendantOf(workspace.Map) then
			if not (ground and item.Parent == ground) then table.insert(items, item) end
		else
			props[item] = nil
		end
	end
	return items
end

local function kindOf(item)
	if item.Name == "ScrapPile" or props[item] then return "Scrap" end
	if item.Name == "MinigunAmmo" then
		local vehicles = workspace:FindFirstChild("R51Vehicles")
		return not (vehicles and item:IsDescendantOf(vehicles)) and "Minigun" or nil
	end
	if item.Name == "CashStack" then return "Cash" end
	local ammo = item:GetAttribute("AmmoType")
	return AMMO[ammo] and ammo or nil
end

local function carried(kind)
	if kind == "Minigun" then
		local count = 0
		for _, holder in ipairs({ LP:FindFirstChildOfClass("Backpack") or false, LP.Character or false }) do
			for _, tool in ipairs(holder and holder:GetChildren() or {}) do
				if tool:GetAttribute("R51Supply") == "MinigunAmmo" then count += 1 end
			end
		end
		return count
	end
	return LP:GetAttribute(LOOT[kind].attr) or 0
end

local function wanted(kind)
	local loot = LOOT[kind]
	return cfg[loot.toggle] and carried(kind) < (loot.max or math.huge)
end

local retry = setmetatable({}, { __mode = "k" })

local function inReach(hrp)
	local found = {}
	for _, item in ipairs(lootItems()) do
		local kind = kindOf(item)
		if kind and wanted(kind) and os.clock() >= (retry[item] or 0) then
			local prompt = promptOf(item)
			local ready = workspace:GetServerTimeNow() >= (item:GetAttribute("NoPickupUntil") or 0)
			if prompt and prompt.Enabled and ready and (item:GetPivot().Position - hrp.Position).Magnitude <= cfg.radius then
				table.insert(found, { item = item, kind = kind, prompt = prompt })
			end
		end
	end
	return found
end

local function collect()
	local hrp = root()
	local found = hrp and inReach(hrp) or {}
	if #found == 0 then return end
	local before = {}
	for _, entry in ipairs(found) do
		before[entry.kind] = before[entry.kind] or carried(entry.kind)
		retry[entry.item] = os.clock() + 1
		fireproximityprompt(entry.prompt)
	end
	task.wait(0.4)
	for kind, amount in pairs(before) do
		local stat = LOOT[kind].stat
		S.stats[stat] += math.max(0, carried(kind) - amount)
	end
	for _, entry in ipairs(found) do
		if entry.item:IsDescendantOf(workspace) then S.stats.misses += 1 end
	end
	return true
end

task.spawn(function()
	while alive() do
		local fired = false
		if cfg.salvage or cfg.munition or cfg.money or cfg.minigun then
			local ok, result = pcall(collect)
			if ok then fired = result else S.lastError = result end
		end
		task.wait(fired and cfg.delay or 0.1)
	end
end)

local normalDrain
local function applySprint()
	local drain = workspace:GetAttribute("R51_StaminaDrain")
	if cfg.sprint and alive() then
		if drain ~= 0 then
			normalDrain = drain or 13
			workspace:SetAttribute("R51_StaminaDrain", 0)
		end
	elseif normalDrain then
		workspace:SetAttribute("R51_StaminaDrain", normalDrain)
		normalDrain = nil
	end
end

task.spawn(function()
	while alive() do
		applySprint()
		task.wait(0.5)
	end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "EzeA51Esp"
gui.ResetOnSpawn = false
gui.Parent = gethui and gethui() or LP:WaitForChild("PlayerGui")
local tags = {}
local Value

local function restoreIdentity()
	if setthreadidentity then pcall(setthreadidentity, 8) end
end

task.spawn(function()
	local road = RS:WaitForChild("Road51", 60)
	local module = road and road:WaitForChild("Value", 60)
	if not module then return end
	local ok, result = pcall(require, module)
	restoreIdentity()
	if ok then Value = result end
end)

local function priceInfo(item)
	local ok, info = pcall(Value.of, item)
	restoreIdentity()
	return ok and info or nil
end

local function looseItems(hrp, range, minPrice)
	local found = {}
	local vehicles = workspace:FindFirstChild("R51Vehicles")
	for _, item in ipairs(CollectionService:GetTagged("R51Grab")) do
		if item:IsDescendantOf(workspace) and not (vehicles and item:IsDescendantOf(vehicles)) then
			local dist = (item:GetPivot().Position - hrp.Position).Magnitude
			local info = dist <= range and priceInfo(item)
			if info and info.price and info.price >= minPrice then
				table.insert(found, { item = item, dist = dist, name = info.name, price = info.price })
			end
		end
	end
	return found
end

local function canStash(item)
	return not item:GetAttribute("NoPack") and not item:GetAttribute("Occupied") and not item:GetAttribute("CarriedBy")
		and workspace:GetServerTimeNow() >= (item:GetAttribute("NoPickupUntil") or 0)
		and os.clock() >= (retry[item] or 0)
end

local function stashValuables()
	local hrp = root()
	local free = (LP:GetAttribute("PackMax") or 0) - (LP:GetAttribute("PackCount") or 0)
	if not hrp or free <= 0 then return end
	local sent = {}
	local found = looseItems(hrp, cfg.radius, cfg.pickPrice)
	table.sort(found, function(a, b) return a.price > b.price end)
	for _, entry in ipairs(found) do
		if #sent >= free then break end
		if canStash(entry.item) then
			retry[entry.item] = os.clock() + 1.5
			RS.Road51.Remotes.PackStash:FireServer(entry.item)
			table.insert(sent, entry)
		end
	end
	if #sent == 0 then return end
	task.wait(0.5)
	for _, entry in ipairs(sent) do
		if entry.item:IsDescendantOf(LP) then S.stats.value += entry.price end
	end
end

task.spawn(function()
	while alive() do
		if cfg.valuables and Value then
			local ok, err = pcall(stashValuables)
			if not ok then S.lastError = err end
		end
		task.wait(0.2)
	end
end)

local function removeTag(item)
	local tag = tags[item]
	if not tag then return end
	tags[item] = nil
	tag.board:Destroy()
	if tag.glow then tag.glow:Destroy() end
end

local function drawTag(item, text, color, glow)
	local tag = tags[item]
	if tag and (tag.glow ~= nil) ~= glow then
		removeTag(item)
		tag = nil
	end
	if not tag then
		local board = Instance.new("BillboardGui")
		board.AlwaysOnTop = true
		board.Size = glow and UDim2.fromOffset(250, 54) or UDim2.fromOffset(180, 34)
		board.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
		board.Adornee = item
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextSize = glow and 19 or 12
		label.TextStrokeTransparency = 0.4
		label.TextColor3 = color
		label.Parent = board
		board.Parent = gui
		tag = { board = board, label = label }
		if glow then
			local highlight = Instance.new("Highlight")
			highlight.FillColor = color
			highlight.OutlineColor = Color3.new(1, 1, 1)
			highlight.FillTransparency = 0.1
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.Adornee = item
			highlight.Parent = gui
			tag.glow = highlight
			local pulse = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			TweenService:Create(highlight, pulse, { FillTransparency = 0.65 }):Play()
			board.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			board.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
			label.BackgroundTransparency = 0.25
			label.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 10)
			corner.Parent = label
			local edge = Instance.new("UIStroke")
			edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			edge.Color = color
			edge.Thickness = 2.5
			edge.Parent = label
		end
		tags[item] = tag
	end
	tag.label.Text = text
end

local function drawLoot(hrp, seen)
	for _, item in ipairs(lootItems()) do
		local kind = kindOf(item)
		local dist = kind and (item:GetPivot().Position - hrp.Position).Magnitude
		if kind and dist <= cfg.espRange then
			local prompt = promptOf(item)
			local name = prompt and prompt.ObjectText ~= "" and prompt.ObjectText or kind
			local cash = kind == "Cash" and tonumber(name:match("%d+")) or 0
			local rich = cfg.espValuable and cash >= cfg.minPrice
			if cfg[LOOT[kind].esp] or rich then
				drawTag(item, string.format("%s\n%d studs", name:upper(), dist), LOOT[kind].color, rich)
				seen[item] = true
			end
		end
	end
end

local function drawValuables(hrp, seen)
	for _, entry in ipairs(looseItems(hrp, cfg.espRange, cfg.minPrice)) do
		drawTag(entry.item, string.format("%s  $%d\n%d studs", entry.name, entry.price, entry.dist), Color3.fromRGB(255, 204, 64), true)
		seen[entry.item] = true
	end
end

local function drawEsp()
	local seen = {}
	local hrp = root()
	if hrp then
		drawLoot(hrp, seen)
		if cfg.espValuable and Value then drawValuables(hrp, seen) end
	end
	for item in pairs(tags) do
		if not seen[item] then removeTag(item) end
	end
end

task.spawn(function()
	while alive() do
		local ok, err = pcall(drawEsp)
		if not ok then S.lastError = err end
		task.wait(0.3)
	end
end)

local Library = loadstring(game:HttpGet(REPO .. "lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end

local function setCfg(key) return function(v) cfg[key] = v end end
local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function slider(sec, name, key, min, max, decimals)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = decimals or 0, Callback = setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local lootTab = win:Tab({ name = "Collect", icon = "lucide:package" })
local ac = lootTab:Section({ name = "Auto Collect", side = "left" })
toggle(ac, "Auto Collect Salvage", "salvage")
toggle(ac, "Auto Collect Munition", "munition")
toggle(ac, "Auto Collect Money", "money")
toggle(ac, "Auto Collect Minigun Ammo", "minigun")
toggle(ac, "Auto Pick Valuables To Backpack", "valuables")
slider(ac, "Pick From ($)", "pickPrice", 5, 200)
slider(ac, "Radius (Studs)", "radius", 5, MAX_RADIUS)
slider(ac, "Collect Delay (Seconds)", "delay", 0, 3, 1)
ac:Label({ name = "Takes everything in range at once. Normal reach is 9 studs. The server starts refusing before " .. MAX_RADIUS .. ", so the slider stops there. Also picks up loot lying on the truck. Ammo you are full on is skipped. Minigun ammo goes in your hotbar, one box at a time." })

local se = lootTab:Section({ name = "ESP", side = "right" })
toggle(se, "Salvage ESP", "espSalvage")
toggle(se, "Munition ESP", "espMunition")
toggle(se, "Money ESP", "espMoney")
toggle(se, "Highlight Valuables With Price", "espValuable")
slider(se, "Highlight From ($)", "minPrice", 10, 200)
slider(se, "ESP Range (Studs)", "espRange", 50, 1500)
local st = lootTab:Section({ name = "Session", side = "right" })
local statLabel = st:Label({ name = "Nothing collected yet" })

local mv = lootTab:Section({ name = "Movement", side = "left" })
toggle(mv, "Infinite Sprint", "sprint")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })

local function save()
	local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
	if ok and json ~= S.savedJson and writefile then
		S.savedJson = json
		pcall(writefile, CFG_FILE, json)
	end
end

function S.Unload()
	save()
	if G.EzeA51 == S then G.EzeA51 = nil end
	applySprint()
	for _, c in ipairs(S.conns) do c:Disconnect() end
	gui:Destroy()
	pcall(function() Library:Unload() end)
end

task.spawn(function()
	while alive() do
		pcall(statLabel.set, string.format("Salvage: +%d\nMunition: +%d\nMoney: +$%d\nValuables: +$%d\nRefused: %d", S.stats.scrap, S.stats.ammo, S.stats.cash, S.stats.value, S.stats.misses))
		save()
		task.wait(1)
	end
end)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeA51Queued then
	G.EzeA51Queued = true
	pcall(qot, 'if not getgenv().EzeA51 then loadstring(game:HttpGet("' .. REPO .. 'loader.lua"))() end')
end
