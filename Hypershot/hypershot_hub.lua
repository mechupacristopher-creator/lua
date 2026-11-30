local VERSION = "1.0.0"

local G = getgenv()
local autoload = G.EzeHSAutoload
G.EzeHSAutoload = nil
local TOKEN = {}
G.EzeHSToken = TOKEN
local prev = G.EzeHS and G.EzeHS.cfg
if G.EzeHS and G.EzeHS.Unload then pcall(G.EzeHS.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")
local Camera = workspace.CurrentCamera

do
	local t0 = os.clock()
	while true do
		local loading = false
		for _, g in ipairs(PG:GetChildren()) do
			if g:IsA("ScreenGui") and g.Enabled and g.Name:lower():find("loading") then loading = true break end
		end
		if G.EzeHSToken ~= TOKEN then return end
		if not loading and PG:FindFirstChild("FirstPersonGUI") and PG:FindFirstChild("MenuUI") then break end
		task.wait(0.5)
	end
	if os.clock() - t0 > 1 then task.wait(2) end
end
if G.EzeHSToken ~= TOKEN then return end

local cfg = {
	aim = false, aimKey = "Right Mouse", aimPart = "Head", aimFov = 150, aimSmooth = 5, wallCheck = true, showFov = true,
	trigger = false, triggerDelay = 60, triggerRadius = 10,
	noRecoil = false,
	esp = false, espNames = true, espHealth = true, espDist = true,
	unlockSkins = false, equipped = {}, unlockWeapons = false, slotModels = {},
}
local CFG_FILE = "hypershot_hub_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

for _, t in ipairs({ cfg.equipped, cfg.slotModels }) do
	for k, v in pairs(t) do
		if type(k) ~= "string" or type(v) ~= "string" then t[k] = nil end
	end
end

local S = { conns = {}, cfg = cfg, esp = {} }
G.EzeHS = S
local function alive() return G.EzeHS == S end
local function conn(c) table.insert(S.conns, c) return c end

local AH, VM, EC, GS, GunSkins, Net, MenuShared, LoadoutShared, MenuMod, WAL
do
	local fp = PG.FirstPersonGUI.ActionHandler
	AH = require(fp)
	VM = require(fp.ViewModel)
	EC = require(RS.Entity.EntityClient)
	GS = require(RS.Modules.GlobalStuff)
	GunSkins = require(RS.Modules.SkinModules.SkinModule.GunSkins)
	Net = require(RS.Modules.NetworkModule2)
	MenuMod = require(RS.Modules.MenuMod)
	WAL = require(RS.Modules.WeaponAssetsLoader)
	local ml = PG.MenuUI.MenuLocal
	MenuShared = require(ml.Shared)
	LoadoutShared = require(ml.Loadout.LoadoutShared)
	pcall(setthreadidentity, 8)
end

local Entities = workspace:WaitForChild("Entities")

local function localModel()
	local ok, m = pcall(EC.GetLocalModel, EC)
	return ok and m or nil
end

local function inMatch()
	local m = localModel()
	return m ~= nil and m:GetAttribute("Alive") ~= false and AH:IsLocalPlayer()
end

local function isEnemy(m, me)
	if m == me or not m:IsA("Model") then return false end
	if m:GetAttribute("Alive") == false or m:GetAttribute("KillPredicted") then return false end
	if me then
		local ok, same = pcall(GS.SameTeam, GS, me, m)
		if ok then return not same end
		local a, b = me:GetAttribute("Team"), m:GetAttribute("Team")
		if a ~= nil and a == b then return false end
	end
	return true
end

local function enemies()
	local me = localModel()
	local list = {}
	for _, m in ipairs(Entities:GetChildren()) do
		if isEnemy(m, me) and m:FindFirstChild("Head") then table.insert(list, m) end
	end
	return list
end

local function rayParams()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { Entities, Camera }
	local ig = workspace:FindFirstChild("IgnoreThese")
	if ig then table.insert(ex, ig) end
	p.FilterDescendantsInstances = ex
	p.IgnoreWater = true
	return p
end

local function visible(part, params)
	local origin = Camera.CFrame.Position
	return workspace:Raycast(origin, part.Position - origin, params) == nil
end

local function aimPartOf(m)
	if cfg.aimPart == "Torso" then return m:FindFirstChild("UpperTorso") or m:FindFirstChild("HumanoidRootPart") end
	return m:FindFirstChild("Head")
end

local function bestTarget(radius, forceWall)
	local vp = Camera.ViewportSize
	local center = Vector2.new(vp.X / 2, vp.Y / 2)
	local params = (cfg.wallCheck or forceWall) and rayParams()
	local best, bestD
	for _, m in ipairs(enemies()) do
		local part = aimPartOf(m)
		if part then
			local pos, on = Camera:WorldToViewportPoint(part.Position)
			if on then
				local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
				if d <= radius and (not bestD or d < bestD) and (not params or visible(part, params)) then
					best, bestD = part, d
				end
			end
		end
	end
	return best
end

local fovCircle
pcall(function()
	fovCircle = Drawing.new("Circle")
	fovCircle.Thickness = 1
	fovCircle.NumSides = 64
	fovCircle.Filled = false
	fovCircle.Color = Color3.fromRGB(255, 255, 255)
	fovCircle.Transparency = 0.7
	fovCircle.Visible = false
end)

local function aimHeld()
	if cfg.aimKey == "Always" then return true end
	local btn = cfg.aimKey == "Left Mouse" and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2
	return UIS:IsMouseButtonPressed(btn)
end

local TAU = math.pi * 2
local function angles(d) return math.atan2(-d.X, -d.Z), math.asin(math.clamp(d.Y, -1, 1)) end
local function wrap(a) return (a + math.pi) % TAU - math.pi end

local function aimAt(part)
	local cam = Camera.CFrame
	local ty, tp = angles((part.Position - cam.Position).Unit)
	local cy, cp = angles(cam.LookVector)
	local s = 1 / math.max(cfg.aimSmooth, 1)
	local dy, dp = wrap(ty - cy) * s, (tp - cp) * s
	local cr = AH:GetCamRot()
	AH:UpdateCamRot(Vector2.new((cr.X + dy) % TAU, math.clamp(cr.Y + dp, -1.5533, 1.5533)), 0, 0)
end

conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	if fovCircle then
		local vp = Camera.ViewportSize
		fovCircle.Position = Vector2.new(vp.X / 2, vp.Y / 2)
		fovCircle.Radius = cfg.aimFov
		fovCircle.Visible = cfg.aim and cfg.showFov and inMatch()
	end
	if cfg.aim and aimHeld() and inMatch() then
		local part = bestTarget(cfg.aimFov)
		if part then pcall(aimAt, part) end
	end
end))

local triggerDown = false
local function releaseTrigger()
	if triggerDown then
		triggerDown = false
		pcall(mouse1release)
	end
end
task.spawn(function()
	while alive() do
		if cfg.trigger and inMatch() and not UIS:GetFocusedTextBox() then
			local part = bestTarget(cfg.triggerRadius, true)
			if part and not triggerDown then
				if cfg.triggerDelay > 0 then task.wait(cfg.triggerDelay / 1000) end
				if alive() and cfg.trigger and bestTarget(cfg.triggerRadius, true) then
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

local origRecoil = rawget(AH, "WeaponRecoil")
local function applyRecoil()
	if origRecoil then rawset(AH, "WeaponRecoil", cfg.noRecoil and function() end or origRecoil) end
end

local espFolder = Instance.new("Folder")
espFolder.Name = "EzeHSEsp"
espFolder.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local function newEsp(m)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 0.6
	hl.OutlineTransparency = 0
	hl.FillColor = Color3.fromRGB(255, 60, 60)
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = m
	hl.Parent = espFolder
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(200, 34)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.Adornee = m:FindFirstChild("Head")
	bb.Parent = espFolder
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Size = UDim2.fromScale(1, 1)
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.TextStrokeTransparency = 0.3
	tl.Parent = bb
	return { hl = hl, bb = bb, tl = tl }
end

local function clearEsp()
	for m, e in pairs(S.esp) do
		e.hl:Destroy()
		e.bb:Destroy()
		S.esp[m] = nil
	end
end

local function updateEsp()
	if not cfg.esp then clearEsp() return end
	local camPos = Camera.CFrame.Position
	local list = {}
	for _, m in ipairs(enemies()) do
		table.insert(list, { m = m, d = (m.Head.Position - camPos).Magnitude })
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	local keep = {}
	for i = 1, math.min(#list, 28) do
		local m, d = list[i].m, list[i].d
		keep[m] = true
		local e = S.esp[m] or newEsp(m)
		S.esp[m] = e
		local parts = {}
		if cfg.espNames then table.insert(parts, m.Name) end
		if cfg.espHealth then table.insert(parts, math.floor(m:GetAttribute("Health") or 0) .. " HP") end
		if cfg.espDist then table.insert(parts, math.floor(d) .. "m") end
		e.tl.Text = table.concat(parts, "  ")
		e.bb.Enabled = #parts > 0
	end
	for m, e in pairs(S.esp) do
		if not keep[m] then
			e.hl:Destroy()
			e.bb:Destroy()
			S.esp[m] = nil
		end
	end
end

task.spawn(function()
	while alive() do
		pcall(updateEsp)
		task.wait(0.2)
	end
end)

local Assets = RS.Weapons.Assets
local Bones = RS.Weapons.Bones

local function cachedOnClient(name)
	local w = GS:GetWSettings(name)
	return Assets:FindFirstChild(name) ~= nil and (Bones:FindFirstChild(name) ~= nil or (w and w.VariantOf and Bones:FindFirstChild(w.VariantOf) ~= nil))
end

local function prefetch(name)
	if name and name ~= "Off" and not cachedOnClient(name) then pcall(WAL.Prefetch, WAL, { name }) end
end

local function slotOf(w)
	local map = MenuShared.WEAPON_TYPE_TO_INDEX
	return map and w.Type and map[w.Type]
end

local function modelFor(w)
	if not cfg.unlockWeapons then return "Off" end
	local slot = slotOf(w)
	return slot and cfg.slotModels[tostring(slot)] or "Off"
end

local function patchToolData(data)
	local w = GS:GetWSettings(data.Name)
	if not w then return nil end
	local d = table.clone(data)
	local want = modelFor(w)
	if want ~= "Off" and want ~= d.Name then
		if cachedOnClient(want) then
			d.Name = want
			w = GS:GetWSettings(d.Name) or w
		else
			prefetch(want)
		end
	end
	local camo = cfg.unlockSkins and cfg.equipped[d.Name]
	if camo and GunSkins[camo] and not w.NoSkin then
		d.SkinData = { SkinName = camo }
	end
	return d
end

local origEquip = rawget(VM, "Equip")
if origEquip then
	rawset(VM, "Equip", function(self, data, ...)
		if alive() and type(data) == "table" and AH:IsLocalPlayer() then
			local ok, nd = pcall(patchToolData, data)
			if ok and nd then data = nd end
		end
		return origEquip(self, data, ...)
	end)
end

local FAKE = "eze-"
local function isFake(v) return type(v) == "string" and v:sub(1, #FAKE) == FAKE end
local function fakeIn(v, depth)
	if isFake(v) then return true end
	if type(v) == "table" and depth < 4 then
		for k, x in pairs(v) do
			if isFake(k) or fakeIn(x, depth + 1) then return true end
		end
	end
	return false
end
local function carriesFake(...)
	for i = 1, select("#", ...) do
		if fakeIn(select(i, ...), 0) then return true end
	end
	return false
end

S.fakeOwned = {}
local function namesFakeWeapon(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if type(v) == "string" and S.fakeOwned[v] then return true end
	end
	return false
end

local origFire, origInvoke, origCall = rawget(Net, "FireServer"), rawget(Net, "InvokeServer"), rawget(Net, "Call")
local function guard(orig, onBlocked)
	return function(self, name, ...)
		if alive() then
			if name == "EquipSkin" then
				local weapon, uuid = ...
				if type(weapon) == "string" then
					if isFake(uuid) then
						cfg.equipped[weapon] = uuid:sub(#FAKE + 1)
						return onBlocked
					end
					cfg.equipped[weapon] = nil
				end
			elseif name == "UnequipSkin" then
				local weapon = ...
				if type(weapon) == "string" then cfg.equipped[weapon] = nil end
			elseif name == "EquipLoadout" then
				local _, slot, weapon, uuid = ...
				if slot ~= nil and type(weapon) == "string" then
					if isFake(uuid) or S.fakeOwned[weapon] then
						cfg.slotModels[tostring(slot)] = weapon
						prefetch(weapon)
						return onBlocked
					end
					cfg.slotModels[tostring(slot)] = nil
				end
			end
			if carriesFake(...) or namesFakeWeapon(...) then return onBlocked end
		end
		return orig(self, name, ...)
	end
end
if origFire then rawset(Net, "FireServer", guard(origFire)) end
if origInvoke then rawset(Net, "InvokeServer", guard(origInvoke)) end
if origCall then rawset(Net, "Call", guard(origCall)) end

local camoNames = {}
for name in pairs(GunSkins) do table.insert(camoNames, name) end

local function skinWeapons()
	local cd = MenuShared.CoreData
	local set = {}
	if cd then
		for id, w in pairs(cd.Weapons or {}) do
			if not isFake(id) and type(w) == "table" and w.Data and w.Data.ID then set[w.Data.ID] = true end
		end
		for _, name in pairs(cfg.slotModels) do set[name] = true end
		for name in pairs(cd.EquippedWeaponItems or {}) do set[name] = true end
		for name in pairs(cd.Skins or {}) do set[name] = true end
	end
	if LoadoutShared.SelectedWeapon then set[LoadoutShared.SelectedWeapon] = true end
	return set
end

local function injectSkins()
	local cd = MenuShared.CoreData
	if not (cd and cd.Skins) then return end
	for weapon in pairs(skinWeapons()) do
		local ws = GS:GetWSettings(weapon)
		if type(weapon) == "string" and ws and not ws.NoSkin then
			local list = cd.Skins[weapon]
			if not list then
				list = {}
				cd.Skins[weapon] = list
			end
			for _, camo in ipairs(camoNames) do
				local id = FAKE .. camo
				if not list[id] then list[id] = { Name = camo, UUID = id, IsCE = false, Time = 0 } end
			end
		end
	end
	if cd.EquippedSkins then
		for weapon, camo in pairs(cfg.equipped) do
			local cur = cd.EquippedSkins[weapon]
			if not (cur and cur[2] == FAKE .. camo) then
				cd.EquippedSkins[weapon] = { camo, FAKE .. camo, false }
			end
		end
	end
end

local function removeSkins()
	local cd = MenuShared.CoreData
	if not cd then return end
	for _, list in pairs(cd.Skins or {}) do
		if type(list) == "table" then
			for id in pairs(list) do
				if isFake(id) then list[id] = nil end
			end
		end
	end
	for weapon, cur in pairs(cd.EquippedSkins or {}) do
		if type(cur) == "table" and isFake(cur[2]) then cd.EquippedSkins[weapon] = nil end
	end
	for id in pairs(cd.FavoritedSkins or {}) do
		if isFake(id) then cd.FavoritedSkins[id] = nil end
	end
end

local allWeapons = {}
for _, m in ipairs(RS.Weapons.Modules:GetChildren()) do
	local ok, w = pcall(GS.GetWSettings, GS, m.Name)
	if ok and type(w) == "table" and m.Name ~= "Random" and slotOf(w) then table.insert(allWeapons, m.Name) end
end

local function injectWeapons()
	local cd = MenuShared.CoreData
	if not (cd and cd.Weapons and cd.OwnedWeapons) then return end
	local have = {}
	for id, item in pairs(cd.Weapons) do
		if not isFake(id) and type(item) == "table" and item.Data and item.Data.ID then have[item.Data.ID] = true end
	end
	local realView = setmetatable({ OwnedWeapons = have }, { __index = cd })
	for _, name in ipairs(allWeapons) do
		local id = FAKE .. "w-" .. name
		local real = have[name] or (function()
			local ok, v = pcall(MenuMod.IsWeaponUnlocked, MenuMod, name, realView, cd.Passes)
			return ok and v
		end)()
		if not have[name] and not real then
			if not cd.Weapons[id] then
				cd.Weapons[id] = { UUID = id, Type = "Weapon", Created = { UserId = LP.UserId, TS = 0 }, Owners = {}, Data = { ID = name } }
			end
			S.fakeOwned[name] = true
			cd.OwnedWeapons[name] = true
		end
	end
end

local function removeWeapons()
	local cd = MenuShared.CoreData
	if not cd then return end
	for id in pairs(cd.Weapons or {}) do
		if isFake(id) then cd.Weapons[id] = nil end
	end
	for name in pairs(S.fakeOwned) do
		if cd.OwnedWeapons then cd.OwnedWeapons[name] = nil end
		if cd.EquippedWeaponItems and isFake(cd.EquippedWeaponItems[name]) then cd.EquippedWeaponItems[name] = nil end
	end
	S.fakeOwned = {}
end

task.spawn(function()
	while alive() do
		if cfg.unlockWeapons then pcall(injectWeapons) end
		if cfg.unlockSkins then pcall(injectSkins) end
		task.wait(1)
	end
end)

if cfg.unlockWeapons then
	for _, name in pairs(cfg.slotModels) do prefetch(name) end
end

pcall(setthreadidentity, 8)
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key) return function(v) cfg[key] = v end end
local function toggle(sec, name, key, cb)
	return sec:Toggle({ name = name, default = cfg[key], Callback = cb or setCfg(key) })
end
local function slider(sec, name, key, min, max, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = setCfg(key) })
end
local function dropdown(sec, name, key, items)
	return sec:Dropdown({ name = name, items = items, default = cfg[key], Callback = setCfg(key) })
end

local winProps = { name = "Eze Hub" }
if autoload then winProps.discord = false end
local win = Library:window(winProps)

local combatTab = win:Tab({ name = "Combat", icon = "lucide:crosshair" })
local ab = combatTab:Section({ name = "Aimbot", side = "left" })
toggle(ab, "Aimbot", "aim")
dropdown(ab, "Aim Key", "aimKey", { "Right Mouse", "Left Mouse", "Always" })
dropdown(ab, "Target Part", "aimPart", { "Head", "Torso" })
slider(ab, "FOV Radius", "aimFov", 20, 500)
slider(ab, "Smoothing", "aimSmooth", 1, 20)
toggle(ab, "Wall Check", "wallCheck")
toggle(ab, "Show FOV Circle", "showFov")
ab:Label({ name = "Turns your real camera, so the server sees the same aim as your shots. Smoothing 1 snaps." })
local tb = combatTab:Section({ name = "Triggerbot", side = "right" })
toggle(tb, "Triggerbot", "trigger")
slider(tb, "Delay (ms)", "triggerDelay", 0, 300)
slider(tb, "Crosshair Radius (px)", "triggerRadius", 2, 40)
tb:Label({ name = "Holds fire while a visible enemy is under your crosshair." })
local gm = combatTab:Section({ name = "Gun Mods", side = "right" })
toggle(gm, "No Recoil", "noRecoil", function(v) cfg.noRecoil = v pcall(applyRecoil) end)
gm:Label({ name = "No spread isn't possible: the server rolls the spread itself." })

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local es = visTab:Section({ name = "ESP", side = "left" })
toggle(es, "ESP", "esp")
toggle(es, "Names", "espNames")
toggle(es, "Health", "espHealth")
toggle(es, "Distance", "espDist")
es:Label({ name = "Enemies and bots only, closest 28." })

local skTab = win:Tab({ name = "Skins", icon = "lucide:palette" })
local sk = skTab:Section({ name = "Skins", side = "left" })
toggle(sk, "Unlock All Skins", "unlockSkins", function(v)
	cfg.unlockSkins = v
	if v then pcall(injectSkins) else pcall(removeSkins) end
end)
sk:Label({ name = "Every skin shows up in the game's Loadout > Skins menu for all your guns and knives. Equip them there. Only you see them." })
local kn = skTab:Section({ name = "Weapons", side = "right" })
toggle(kn, "Unlock All Weapons", "unlockWeapons", function(v)
	cfg.unlockWeapons = v
	if v then pcall(injectWeapons) else pcall(removeWeapons) end
end)
kn:Label({ name = "Every gun and knife shows as owned in the game's Loadout menu. Equip one there and it shows in your hands. Your real weapon in that slot still does the shooting (damage, fire rate, ammo). Only you see it." })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local actions = miscTab:Section({ name = "Hub", side = "left" })
actions:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI. Unload puts the game back to normal." })

function S.Unload()
	if G.EzeHS == S then G.EzeHS = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	releaseTrigger()
	clearEsp()
	pcall(function() espFolder:Destroy() end)
	if origRecoil then pcall(rawset, AH, "WeaponRecoil", origRecoil) end
	if origEquip then pcall(rawset, VM, "Equip", origEquip) end
	if origFire then pcall(rawset, Net, "FireServer", origFire) end
	if origInvoke then pcall(rawset, Net, "InvokeServer", origInvoke) end
	if origCall then pcall(rawset, Net, "Call", origCall) end
	pcall(removeSkins)
	pcall(removeWeapons)
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	pcall(function() Library:Unload() end)
end

pcall(applyRecoil)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeHSQueued then
	G.EzeHSQueued = true
	pcall(qot, 'if not getgenv().EzeHS then getgenv().EzeHSAutoload = true local src = isfile and isfile("hypershot_hub.lua") and readfile("hypershot_hub.lua") or game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/Hypershot/hypershot_hub.lua") loadstring(src)() end')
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
