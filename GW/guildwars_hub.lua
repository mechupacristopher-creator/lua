local VERSION = "1.8.0"

local G = getgenv()
local TOKEN = {}
G.EzeGWToken = TOKEN
if G.EzeGW and G.EzeGW.Unload then pcall(G.EzeGW.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "guildwars_hub_cfg.json"

local cfg = { enabled = false, skins = {}, fx = {}, outfit = "", gunLook = "", tracer = "", car = {},
	aim = false, aimPlayers = true, aimBots = true, aimKey = "Clic Derecho", aimPart = "Cabeza", aimFov = 120, aimSmooth = 5, aimRange = 600, wallCheck = true, showFov = true, noSpread = false, silentAim = false, noSlideCooldown = false, infStamina = false, noJumpDelay = false, esp = false, espBots = true, fullbright = false, noFog = false, streamer = false, hitSound = "Ninguno", killSound = "Ninguno" }
if isfile and isfile(CFG_FILE) then
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(data) == "table" then
		for k, v in pairs(data) do
			if type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end

local S = { cfg = cfg, painted = {}, conns = {}, swaps = {}, realMods = {}, realFx = {} }
G.EzeGW = S
local function alive() return G.EzeGW == S and G.EzeGWToken == TOKEN end

local function restoreIdentity()
	if setthreadidentity then pcall(setthreadidentity, 8) end
end

local Weapons = RS:WaitForChild("Weapons", 60)
local loaded, Mods, Shown = pcall(function()
	return require(Weapons:WaitForChild("CatalogueMods", 30)), require(Weapons:WaitForChild("RegistreVisuels", 30))
end)
restoreIdentity()
if not alive() then return end
local ready = loaded and type(Mods) == "table" and type(Mods.camos) == "table" and type(Mods.peindreOutil) == "function" and type(Mods.appliquer) == "function"

local okCrates, Crates, Cosmetics = pcall(function()
	return require(RS:WaitForChild("CaissesAccessoires", 30)), require(RS:WaitForChild("Cosmetiques", 30))
end)
restoreIdentity()
if not alive() then return end
local Remotes = RS:WaitForChild("Remotes", 30)
local function remote(...)
	for _, name in ipairs({ ... }) do
		local found = Remotes and Remotes:FindFirstChild(name)
		if found then return found, name end
	end
end
local ReadMods, ReadName = remote("LireMods", "GetMods")
local WriteMods, WriteName = remote("EcrireMods", "SetMods")
local FxRemote = remote("CanalCosmetiques", "Cosmetics")
local HitRemote = remote("ToucheArme", "Hit")
local KillRemote = remote("EffetKill", "KillFX")
local canUnlock = okCrates and getgc and debug.getupvalues and debug.setupvalue and true or false

local function heldModel()
	local char = LP.Character
	local model = char and Shown[char]
	return model and model.Parent and model.PrimaryPart and model or nil
end

local function realMods(weapon)
	local char = LP.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	return tool and tool:GetAttribute("Weapon") == weapon and Mods.decoder(tool:GetAttribute("Mods")) or {}
end

local function paint(model, mods)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part:SetAttribute("SkinOr", nil)
			part:SetAttribute("SkinProjete", nil)
		end
	end
	Mods.peindreOutil(model, mods)
end

local function restore(model)
	local entry = S.painted[model]
	S.painted[model] = nil
	if not entry or not model.Parent then return end
	paint(model, entry.real)
end

local function refresh()
	for model in pairs(S.painted) do
		if not model.Parent then S.painted[model] = nil end
	end
	local model = heldModel()
	if not model then return end
	local weapon = model.Name
	local skin = cfg.enabled and Mods.camos[cfg.skins[weapon]] and cfg.skins[weapon] or nil

	local entry = S.painted[model]
	if entry and entry.skin ~= skin then
		restore(model)
		entry = nil
	end
	if not entry and skin then
		entry = { skin = skin, real = realMods(weapon) }
		S.painted[model] = entry
		local mods = table.clone(entry.real)
		mods.Skin = skin
		paint(model, mods)
	end
end

local okGuns, Data, Paid = pcall(function()
	return require(Weapons:WaitForChild("WeaponData", 30)), require(Weapons:WaitForChild("ArmesPayantes", 30))
end)
restoreIdentity()
local Looks = RS:FindFirstChild("ArmesVisibles")
local NO_GUN = "Ninguna"
local gunNames, gunIds = { NO_GUN }, {}
if okGuns and type(Data) == "table" and type(Paid) == "table" and Looks then
	local rows = {}
	for id in pairs(Paid) do
		local look = Looks:FindFirstChild(tostring(id))
		if look and look:IsA("Model") and type(Data[id]) == "table" then
			table.insert(rows, { id = id, name = tostring(Data[id].Name or id) })
		end
	end
	table.sort(rows, function(a, b) return a.name:lower() < b.name:lower() end)
	for _, row in ipairs(rows) do
		local name = gunIds[row.name] and (row.name .. " [" .. row.id .. "]") or row.name
		table.insert(gunNames, name)
		gunIds[name] = row.id
	end
end

local gunLook = { sounds = {} }

local function dropLook()
	if gunLook.copy then pcall(gunLook.copy.Destroy, gunLook.copy) end
	for part in pairs(gunLook.hidden or {}) do
		if part.Parent then part.LocalTransparencyModifier = 0 end
	end
	gunLook.copy, gunLook.hidden, gunLook.model, gunLook.id = nil, nil, nil, nil
end

local function flushSounds(weapon)
	local okSounds, Sounds = pcall(require, Weapons:FindFirstChild("SonsArmes"))
	restoreIdentity()
	if not okSounds or type(Sounds) ~= "table" or type(Sounds.tir) ~= "function" or not debug.getupvalue then return end
	local state = debug.getupvalue(Sounds.tir, 1)
	local cache = type(state) == "function" and debug.getupvalue(state, 1)
	if type(cache) == "table" then
		for tool, entry in pairs(cache) do
			if typeof(tool) == "Instance" and tool:IsDescendantOf(LP) or (LP.Character and tool:IsDescendantOf(LP.Character)) then
				if tool:GetAttribute("Weapon") == weapon and type(entry) == "table" and entry.conteneur then
					cache[tool] = nil
					entry.conteneur:Destroy()
				end
			end
		end
	end
	local setAside = type(state) == "function" and debug.getupvalue(state, 3)
	if type(setAside) == "function" then
		for _, pool in ipairs(debug.getupvalues(setAside)) do
			if type(pool) == "table" then
				for _, key in ipairs({ weapon, weapon .. "|r" }) do
					local list = rawget(pool, key)
					if type(list) == "table" then
						for _, entry in ipairs(list) do
							if type(entry) == "table" and typeof(entry.conteneur) == "Instance" then entry.conteneur:Destroy() end
						end
						table.clear(list)
					end
				end
			end
		end
	end
end

local function setSounds(real, id)
	for weapon, saved in pairs(gunLook.sounds) do
		if weapon ~= real or not id then
			Data[weapon].Sounds, Data[weapon].SoundsRads = saved.Sounds, saved.SoundsRads
			gunLook.sounds[weapon] = nil
			pcall(flushSounds, weapon)
		end
	end
	if not id or not real or real == id or type(Data[real]) ~= "table" or type(Data[id]) ~= "table" or not Data[id].Sounds then return end
	if gunLook.sounds[real] and Data[real].Sounds == Data[id].Sounds then return end
	if not gunLook.sounds[real] then
		gunLook.sounds[real] = { Sounds = Data[real].Sounds, SoundsRads = Data[real].SoundsRads }
	end
	Data[real].Sounds = Data[id].Sounds
	Data[real].SoundsRads = Data[id].SoundsRads or Data[id].Sounds
	pcall(flushSounds, real)
end

local function refreshLook()
	local id = gunIds[cfg.gunLook]
	local model = heldModel()
	local char = LP.Character
	local tool = char and char:FindFirstChildOfClass("Tool")
	local real = tool and tool:GetAttribute("Weapon")
	setSounds(real, id)
	if not id or not model or not real or model.Name == id then
		if gunLook.copy then dropLook() end
		return
	end
	if gunLook.model == model and gunLook.id == id and gunLook.copy and gunLook.copy.Parent then
		for part in pairs(gunLook.hidden) do part.LocalTransparencyModifier = 1 end
		return
	end
	dropLook()
	local copy = Looks[id]:Clone()
	local root = model.PrimaryPart
	copy:PivotTo(root.CFrame)
	local hidden = {}
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			hidden[part] = true
			part.LocalTransparencyModifier = 1
		end
	end
	for _, item in ipairs(copy:GetDescendants()) do
		if item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("Script") or item:IsA("LocalScript") then item:Destroy() end
	end
	for _, part in ipairs(copy:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, false, true
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = part, root
			weld.Parent = part
		end
	end
	copy.Name = "EzeLook"
	copy.Parent = workspace.CurrentCamera
	gunLook.copy, gunLook.hidden, gunLook.model, gunLook.id = copy, hidden, model, id
end

local tracerNames = { NO_GUN, "Foudre", "Galaxie", "Mafia", "Fusee", "Enfer", "Os", "Horreur", "Momie", "Glace", "Noel", "AWPNoel", "PainEpice", "Paintball", "Radiation", "Bleu", "Top10" }
local tracerOld = {}

local function refreshTracer()
	local want = cfg.tracer ~= "" and cfg.tracer ~= NO_GUN and cfg.tracer .. "Arme" or nil
	local tools = {}
	for _, bag in ipairs({ LP.Character, LP:FindFirstChildOfClass("Backpack") }) do
		for _, tool in ipairs(bag and bag:GetChildren() or {}) do
			if tool:IsA("Tool") and tool:GetAttribute("Weapon") then tools[tool] = true end
		end
	end
	for tool, old in pairs(tracerOld) do
		if not tool.Parent then
			tracerOld[tool] = nil
		elseif not want or not tools[tool] then
			tool:SetAttribute("TracerArme", old ~= false and old or nil)
			tracerOld[tool] = nil
		end
	end
	if not want then return end
	for tool in pairs(tools) do
		if tool:GetAttribute("TracerArme") ~= want then
			if tracerOld[tool] == nil then tracerOld[tool] = tool:GetAttribute("TracerArme") or false end
			tool:SetAttribute("TracerArme", want)
		end
	end
end

local function safeRefresh()
	if not ready then return end
	pcall(refreshTracer)
	local ok, err = pcall(refresh)
	if ok and okGuns and Looks then ok, err = pcall(refreshLook) end
	restoreIdentity()
	if not ok then S.lastError = tostring(err) end
end

local ownsItem = canUnlock and Crates.estDebloque
local function camoLocked(id)
	local info, key = Mods.camos[id], "Skin:" .. id
	if not info then return true end
	if S.packs and S.packs[info] then return not Mods.possedePack(LP, S.packs[info]) end
	return Crates.verrouillable(key) and not ownsItem(LP, key)
end

local function sameMods(a, b)
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k, v in pairs(b) do if a[k] ~= v then return false end end
	return true
end

local function withSkin(weapon, mods)
	local out = table.clone(mods or {})
	if cfg.skins[weapon] then out.Skin = cfg.skins[weapon] end
	return out
end

local gunMenu
local getMods, setMods = {}, {}
function getMods:InvokeServer()
	local result = ReadMods:InvokeServer()
	if type(result) ~= "table" then return result end
	local out = {}
	for weapon, mods in pairs(result) do
		S.realMods[weapon] = mods
		out[weapon] = withSkin(weapon, mods)
	end
	for weapon in pairs(cfg.skins) do
		out[weapon] = out[weapon] or withSkin(weapon)
		if gunMenu then gunMenu.modsAOuverture[weapon] = withSkin(weapon, gunMenu.modsAOuverture[weapon] or out[weapon]) end
	end
	return out
end
function setMods:InvokeServer(weapon, mods)
	local real = S.realMods[weapon] or realMods(weapon)
	local send = table.clone(mods or {})
	if send.Skin and camoLocked(send.Skin) then
		cfg.skins[weapon] = send.Skin
		send.Skin = real.Skin
	else
		cfg.skins[weapon] = nil
	end
	if not sameMods(send, real) then
		local result = WriteMods:InvokeServer(weapon, send)
		if type(result) ~= "table" then return result end
		real = result
	end
	S.realMods[weapon] = real
	task.defer(safeRefresh)
	return withSkin(weapon, real)
end
local gunRemotes = setmetatable({ [ReadName or "GetMods"] = getMods, [WriteName or "SetMods"] = setMods }, { __index = function(_, key) return Remotes[key] end })

local function freeForAll(cat, id)
	local item = Cosmetics.trouver(cat, id)
	if not item or S.realOwned and S.realOwned[cat] and S.realOwned[cat][id] then return item ~= nil end
	if item.Defi or item.Rads or item.PassAttr or item.Pack or item.PackCreateur then return false end
	return item.Free == true or Cosmetics.TOUT_OFFERT and not (Cosmetics.payants and Cosmetics.payants[cat]) or false
end

local function everything(real)
	local owned = {}
	for cat, items in pairs(Cosmetics.objets) do
		owned[cat] = table.clone(real and real[cat] or {})
		for _, item in ipairs(items) do owned[cat][item.id] = true end
	end
	return owned
end

local function refreshFx()
	for _, cat in ipairs(Cosmetics.categories) do
		local attr = cat.Attribute
		local want = cfg.enabled and cfg.fx[cat.id] or nil
		local now = LP:GetAttribute(attr)
		if want then
			if now ~= want then
				S.realFx[attr] = { now }
				LP:SetAttribute(attr, want)
			end
		elseif S.realFx[attr] then
			LP:SetAttribute(attr, S.realFx[attr][1])
			S.realFx[attr] = nil
		end
	end
	if cfg.enabled and not LP:GetAttribute("PassYeuxTueur") then
		S.fakePass = true
		LP:SetAttribute("PassYeuxTueur", true)
	elseif not cfg.enabled and S.fakePass then
		S.fakePass = nil
		LP:SetAttribute("PassYeuxTueur", nil)
	end
end

local effectRemote = {}
function effectRemote:InvokeServer(action, cat, id, ...)
	if action == "equip" then
		cfg.fx[cat] = id ~= nil and not freeForAll(cat, id) and id or nil
		refreshFx()
		if cfg.fx[cat] then
			return { owned = everything(S.realOwned), equipped = { Sky = LP:GetAttribute("SkyFX") } }
		end
	end
	local result = FxRemote:InvokeServer(action, cat, id, ...)
	if type(result) == "table" and type(result.owned) == "table" then
		S.realOwned = result.owned
		result = table.clone(result)
		result.owned = everything(S.realOwned)
	end
	return result
end

local function swapRemote(target, real, fake, name)
	local count = 0
	for i, fn in ipairs(getgc()) do
		if type(fn) == "function" and islclosure(fn) and debug.info(fn, "s"):find(name, 1, true) and getfenv(fn).script == target then
			for index, value in pairs(debug.getupvalues(fn)) do
				if value == real then
					debug.setupvalue(fn, index, fake)
					table.insert(S.swaps, { fn = fn, index = index, real = real, name = name })
					count += 1
				elseif name == "ArmurerieClient" and type(value) == "table" and rawget(value, "modsAOuverture") then
					gunMenu = value
				end
			end
		end
		if i % 20000 == 0 then task.wait() end
	end
	return count
end

local function unswap(name)
	for i = #S.swaps, 1, -1 do
		local swap = S.swaps[i]
		if not name or swap.name == name then
			pcall(debug.setupvalue, swap.fn, swap.index, swap.real)
			table.remove(S.swaps, i)
		end
	end
end

local function eachMenuList(fn)
	if not gunMenu then return end
	for _, name in ipairs({ "modsParArme", "modsAOuverture" }) do
		local list = gunMenu[name]
		if type(list) == "table" then
			for weapon in pairs(cfg.skins) do fn(list, weapon) end
		end
	end
end

local function lockCamos()
	eachMenuList(function(list, weapon)
		if list[weapon] then
			list[weapon] = table.clone(list[weapon])
			list[weapon].Skin = S.realMods[weapon] and S.realMods[weapon].Skin
		end
	end)
	if S.packs then
		for info, pack in pairs(S.packs) do info.Pack = pack end
		S.packs = nil
		Crates.estDebloque = ownsItem
	end
	unswap("ArmurerieClient")
	S.gunScript = nil
end

local function unlockMenus()
	local armory = LP.PlayerGui:FindFirstChild("Armory")
	local gunScript = ReadMods and WriteMods and (armory and armory:FindFirstChild("ArmurerieClient", true) or LP.PlayerScripts:FindFirstChild("ArmurerieClient", true))
	if cfg.enabled and gunScript and S.gunScript ~= gunScript then
		lockCamos()
		if swapRemote(gunScript, Remotes, gunRemotes, "ArmurerieClient") > 0 then
			S.gunScript = gunScript
			for weapon, mods in pairs(gunMenu and gunMenu.modsParArme or {}) do
				S.realMods[weapon] = S.realMods[weapon] or table.clone(mods)
			end
			eachMenuList(function(list, weapon) list[weapon] = withSkin(weapon, list[weapon]) end)
			S.packs = {}
			for _, info in pairs(Mods.camos) do
				if info.Pack then S.packs[info], info.Pack = info.Pack, nil end
			end
			Crates.estDebloque = function(player, key)
				if player == LP and type(key) == "string" and key:sub(1, 5) == "Skin:" then return true end
				return ownsItem(player, key)
			end
		end
	elseif not cfg.enabled and S.gunScript then
		lockCamos()
	end
	local fxScript = LP.PlayerScripts:FindFirstChild("GWEffets")
	if cfg.enabled and FxRemote and fxScript and S.fxScript ~= fxScript then
		unswap("GWEffets")
		if swapRemote(fxScript, FxRemote, effectRemote, "GWEffets") > 0 then S.fxScript = fxScript end
	elseif not cfg.enabled and S.fxScript then
		unswap("GWEffets")
		S.fxScript = nil
	end
end

local function safeMenus()
	if not ready or not canUnlock then return end
	while S.busy do task.wait() end
	S.busy = true
	local ok, err = pcall(function()
		refreshFx()
		unlockMenus()
	end)
	S.busy = false
	restoreIdentity()
	if not ok then S.lastError = tostring(err) end
end

if canUnlock and firesignal and HitRemote and KillRemote then
	table.insert(S.conns, HitRemote.OnClientEvent:Connect(function(hit)
		local effect = cfg.enabled and cfg.fx.KillFX
		if effect and type(hit) == "table" and hit.Killed and typeof(hit.HitPos) == "Vector3" then
			pcall(firesignal, KillRemote.OnClientEvent, effect, hit.HitPos, LP.UserId)
		end
	end))
end

local okOutfits, Outfits = pcall(function() return require(RS:WaitForChild("CatalogueGardeRobe", 30)) end)
restoreIdentity()
local NO_OUTFIT = "Ninguna"
local outfitNames, outfitIds = { NO_OUTFIT }, {}
if okOutfits and type(Outfits) == "table" and type(Outfits.objets) == "table" and game.GetObjects then
	local rows = {}
	for id, item in pairs(Outfits.objets) do
		if type(item) == "table" and (item.category == "Mods" or item.pack) and not item.bundle and item.name then table.insert(rows, { id = id, name = tostring(item.name) }) end
	end
	table.sort(rows, function(a, b) return a.name:lower() < b.name:lower() end)
	for _, row in ipairs(rows) do
		local name = outfitIds[row.name] and (row.name .. " [" .. row.id .. "]") or row.name
		table.insert(outfitNames, name)
		outfitIds[name] = tostring(row.id)
	end
end

local outfitCache, worn = {}, { items = {}, hidden = {} }

local function outfitParts(id)
	if outfitCache[id] then return outfitCache[id] end
	local item = Outfits.objets[tonumber(id)]
	local parts = {}
	if item then
		local ids = { item.asset or math.abs(tonumber(id)) }
		for _, extra in ipairs(type(item.with) == "table" and item.with or {}) do table.insert(ids, extra) end
		for _, asset in ipairs(ids) do
			local ok, got = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(asset)) end)
			if ok and type(got) == "table" and got[1] then
				local info = type(item.withInfo) == "table" and item.withInfo[asset]
				table.insert(parts, { object = got[1], scale = info and info.accScale, offset = info and info.accPos })
			end
		end
	end
	if #parts > 0 then outfitCache[id] = parts end
	return parts
end

local looksFound = {}

local function findLook(name)
	if looksFound[name] then return looksFound[name] end
	for _, item in ipairs(workspace:GetDescendants()) do
		if item:IsA("SurfaceAppearance") and item.Name == name and not item:IsDescendantOf(LP.Character or workspace.Terrain) then
			looksFound[name] = item:Clone()
			return looksFound[name]
		end
	end
	local saved = RS:FindFirstChild("ApercusSkins")
	for _, item in ipairs(saved and saved:GetDescendants() or {}) do
		if item:IsA("SurfaceAppearance") and item.Name == name then
			looksFound[name] = item:Clone()
			return looksFound[name]
		end
	end
end

local function meshOf(handle)
	if handle:IsA("MeshPart") then return handle.MeshId end
	local mesh = handle:FindFirstChildOfClass("SpecialMesh")
	return mesh and mesh.MeshId or ""
end

local function dressSkins(char, item)
	local skins = {}
	if type(item.peau) == "table" then table.insert(skins, item.peau) end
	for _, skin in ipairs(type(item.peaux) == "table" and item.peaux or {}) do table.insert(skins, skin) end
	local bodyCovered = false
	for _, skin in ipairs(skins) do
		local look = skin.sa and findLook(tostring(skin.sa))
		if look and skin.maillage then
			for _, acc in ipairs(worn.items) do
				local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
				if handle and handle:IsA("MeshPart") and meshOf(handle):match("%d+$") == tostring(skin.maillage) then
					for _, old in ipairs(handle:GetChildren()) do
						if old:IsA("SurfaceAppearance") then old:Destroy() end
					end
					look:Clone().Parent = handle
					if skin == item.peau then bodyCovered = true end
				end
			end
		end
	end
	if bodyCovered then
		for _, part in ipairs(char:GetChildren()) do
			if part:IsA("BasePart") and part.Name ~= "Head" and part.Name ~= "HumanoidRootPart" and not part:HasTag("ModsInvisible") then
				part:AddTag("ModsInvisible")
				part.LocalTransparencyModifier = 1
				table.insert(worn.tagged, part)
			end
		end
	end
end

local function takeOff()
	for _, part in ipairs(worn.items) do pcall(part.Destroy, part) end
	for _, part in ipairs(worn.tagged or {}) do
		if part.Parent then
			part:RemoveTag("ModsInvisible")
			part.LocalTransparencyModifier = 0
		end
	end
	worn.tagged = {}
	for acc, owner in pairs(worn.removed or {}) do
		if owner.Parent and not acc.Parent then acc.Parent = owner end
	end
	worn.removed = {}
	for part, transparency in pairs(worn.hidden) do
		if part.Parent then part.Transparency = transparency end
	end
	worn.items, worn.hidden, worn.char, worn.id = {}, {}, nil, nil
end

local function putOn(char, id)
	worn.removed = worn.removed or {}
	local hum, head = char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("Head")
	if not hum or not head then return end
	local item = Outfits.objets[tonumber(id)]
	local parts = outfitParts(id)
	if #parts == 0 then return end
	for _, acc in ipairs(char:GetChildren()) do
		local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") and handle:FindFirstChildOfClass("WrapLayer") and not acc:GetAttribute("EzeOutfit") then
			worn.removed[acc] = char
			acc.Parent = nil
		elseif handle and handle:IsA("BasePart") and (item.teteRemplacee or item.tenueComplete) then
			worn.hidden[handle] = handle.Transparency
			handle.Transparency = 1
		end
	end
	for _, part in ipairs(parts) do
		local copy = part.object:Clone()
		copy:SetAttribute("EzeOutfit", true)
		if copy:IsA("Accessory") then
			local handle = copy:FindFirstChild("Handle")
			if handle and part.scale then
				local mesh = handle:FindFirstChildOfClass("SpecialMesh")
				if mesh then mesh.Scale *= part.scale elseif handle:IsA("MeshPart") then handle.Size *= part.scale end
			end
			if handle and part.offset then
				for _, att in ipairs(handle:GetChildren()) do
					if att:IsA("Attachment") then att.Position -= part.offset end
				end
			end
			if handle then handle.CanCollide, handle.CanQuery, handle.CanTouch, handle.Massless = false, false, false, true end
			local wrap = handle and handle:FindFirstChildOfClass("WrapLayer")
			if wrap and wrap.Order < 900 then wrap.Order = 900 + wrap.Order end
			copy.Parent = char
			local att = handle and handle:FindFirstChildWhichIsA("Attachment")
			local target
			for _, body in ipairs(char:GetChildren()) do
				if att and body:IsA("BasePart") and body:FindFirstChild(att.Name) then target = body:FindFirstChild(att.Name) break end
			end
			if handle and att and target then
				local weld = Instance.new("Weld")
				weld.Name = "AccessoryWeld"
				weld.Part0, weld.Part1 = handle, target.Parent
				weld.C0, weld.C1 = att.CFrame, target.CFrame
				weld.Parent = handle
			elseif handle then
				local weld = Instance.new("WeldConstraint")
				handle.CFrame = head.CFrame
				weld.Part0, weld.Part1 = handle, head
				weld.Parent = handle
			end
		elseif copy:IsA("Decal") then
			copy.Parent = head
		else
			copy:Destroy()
			copy = nil
		end
		if copy then table.insert(worn.items, copy) end
	end
	worn.tagged = worn.tagged or {}
	local dressed, why = pcall(dressSkins, char, item)
	if not dressed then S.lastError = tostring(why) end
	worn.char, worn.id = char, id
end

S.outfitIds = outfitIds
local function refreshOutfit()
	local id = outfitIds[cfg.outfit]
	local char = LP.Character
	local broken = false
	for _, part in ipairs(worn.items) do
		if not part.Parent then broken = true break end
	end
	if worn.id == id and worn.char == char and not broken then return end
	takeOff()
	if id and char then putOn(char, id) end
end

local function safeOutfit()
	if not okOutfits or S.outfitBusy then return end
	S.outfitBusy = true
	local ok, err = pcall(refreshOutfit)
	S.outfitBusy = false
	restoreIdentity()
	if not ok then S.lastError = tostring(err) end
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

local win = Library:window({ name = "Eze Hub" })
local okAim, Look, Sight, Crew = pcall(function()
	return require(Weapons:WaitForChild("EtatLocal", 30)), require(Weapons:WaitForChild("LigneTir", 30)), require(RS:WaitForChild("EquipesPartage", 30))
end)
restoreIdentity()
if not alive() then return end
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local function fovSize()
	return cfg.aimFov * math.max(workspace.CurrentCamera.ViewportSize.Y, 1) / 1080
end
local function aimHeld()
	if cfg.aimKey == "Siempre" or (UIS.TouchEnabled and not UIS.MouseEnabled) then return true end
	return UIS:IsMouseButtonPressed(cfg.aimKey == "Clic Izquierdo" and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2)
end

local function aimTargets()
	local list = {}
	if cfg.aimPlayers then
		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= LP and player.Character and not Crew.memeEquipe(LP, player) then table.insert(list, player.Character) end
		end
	end
	if cfg.aimBots then
		for _, name in ipairs({ "Dummies", "HoodLocal" }) do
			local folder = workspace:FindFirstChild(name)
			for _, model in ipairs(folder and folder:GetChildren() or {}) do table.insert(list, model) end
		end
	end
	return list
end

local function aimPart(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not model:IsDescendantOf(workspace) or not hum or hum.Health <= 0 or model:GetAttribute("InSafeZone") then return nil end
	return cfg.aimPart == "Cabeza" and model:FindFirstChild("Head") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
end

local function screenGap(model)
	local cam = workspace.CurrentCamera
	local part = aimPart(model)
	if not part or (part.Position - cam.CFrame.Position).Magnitude > cfg.aimRange then return nil end
	local point, visible = cam:WorldToViewportPoint(part.Position)
	local gap = (Vector2.new(point.X, point.Y) - cam.ViewportSize / 2).Magnitude
	if not visible or gap > fovSize() then return nil end
	return gap, part
end

local function clearShot(model, part)
	if not cfg.wallCheck then return true end
	return Sight.MurEntre(workspace.CurrentCamera.CFrame.Position, part.Position, { LP.Character, model, workspace:FindFirstChild("FX") or model }) == nil
end

local function pickTarget()
	if S.target then
		local gap, part = screenGap(S.target)
		if gap and clearShot(S.target, part) then return part end
		S.target = nil
	end
	local found = {}
	for _, model in ipairs(aimTargets()) do
		local gap, part = screenGap(model)
		if gap then table.insert(found, { gap = gap, part = part, model = model }) end
	end
	table.sort(found, function(a, b) return a.gap < b.gap end)
	for _, hit in ipairs(found) do
		if clearShot(hit.model, hit.part) then
			S.target = hit.model
			return hit.part
		end
	end
end

local fovCircle
if Drawing then
	fovCircle = Drawing.new("Circle")
	fovCircle.Thickness = 1
	fovCircle.NumSides = 64
	fovCircle.Filled = false
	fovCircle.Color = Color3.fromRGB(255, 255, 255)
	fovCircle.Transparency = 0.7
	fovCircle.Visible = false
	S.fovCircle = fovCircle
end

local function wrapAngle(a) return (a + math.pi) % (2 * math.pi) - math.pi end

local function aimStep(dt)
	local cam = workspace.CurrentCamera
	local armed = cfg.aim and ready and heldModel() ~= nil and not LP.Character:GetAttribute("InSafeZone")
	if fovCircle then
		fovCircle.Position = cam.ViewportSize / 2
		fovCircle.Radius = fovSize()
		fovCircle.Visible = cfg.aim and cfg.showFov
	end
	if not armed or Look.curseurLibre or not aimHeld() then
		S.target = nil
		return
	end
	local part = pickTarget()
	if not part then return end
	local want, now = (part.Position - cam.CFrame.Position).Unit, cam.CFrame.LookVector
	local yaw = wrapAngle(math.atan2(-want.X, -want.Z) - math.atan2(-now.X, -now.Z))
	local pitch = math.asin(math.clamp(want.Y, -1, 1)) - math.asin(math.clamp(now.Y, -1, 1))
	local step = cfg.aimSmooth <= 1 and 1 or 1 - math.exp(-60 * dt / cfg.aimSmooth)
	if yaw ~= yaw or pitch ~= pitch then return end
	Look.regardSupp = (Look.regardSupp or Vector2.zero) + Vector2.new(yaw, pitch) * step
end

local gunScript = LP.PlayerScripts:FindFirstChild("ArmesClient", true)
if okAim and hookmetamethod and getnamecallmethod and getcallingscript and gunScript and not G.EzeGWAimRay then
	G.EzeGWAimRay = true
	local old
	old = hookmetamethod(game, "__namecall", function(self, ...)
		if getnamecallmethod() ~= "ViewportPointToRay" or getcallingscript() ~= gunScript then return old(self, ...) end
		local ray = old(self, ...)
		local hub = G.EzeGW
		local pick = hub and hub.aimRay
		if pick then
			local ok, part = pcall(pick)
			if ok and typeof(part) == "Instance" then return Ray.new(ray.Origin, (part.Position - ray.Origin).Unit) end
		end
		return ray
	end)
end
S.aimRay = function()
	if not cfg.silentAim or not ready or Look.curseurLibre or LP.Character:GetAttribute("InSafeZone") then return end
	return pickTarget()
end

if okAim and type(Look) == "table" and type(Crew.memeEquipe) == "function" and type(Sight.MurEntre) == "function" then
	RunService:BindToRenderStep("EzeGWAim", Enum.RenderPriority.Camera.Value - 1, function(dt)
		if okAim and type(Look) == "table" then
			if cfg.noSpread then
				Look.HipSpreadMul = 0
				S.spreadOff = true
			elseif S.spreadOff then
				Look.HipSpreadMul = 1
				S.spreadOff = nil
			end
		end
		local ok, err = pcall(aimStep, dt)
		if not ok then S.lastError = tostring(err) end
	end)
end

local aimTab = win:Tab({ name = "Aimbot", icon = "lucide:crosshair" })
local function banner(tab)
	local sec = tab:Section({ name = "Dedicatoria", side = "left" })
	for _, row in ipairs({ { "TODO ESTO HECHO PARA DANIEL ROTAR", 24 }, { "LO CREÓ CRISTOPHER PA QUE SE LO DIGAS A TU AMIGO EL MIERDAS PAYO SKIBIDI TOILET", 18 }, { "DEJA DE PREGUNTAR POR JUEGOS COPIA DE URBAN RELOAD SEMIL MOTO KAEGBA APURINMOK", 18 } }) do
		local line = sec:Label({ name = row[1] }).instance
		line.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
		line.TextSize = row[2]
		line.TextColor3 = Color3.new(1, 1, 1)
	end
	for _, pic in ipairs({ { "banner", 207 }, { "banner2", 200 }, { "banner3", 149 }, { "banner4", 135 }, { "banner5", 147, true } }) do
		if pic[3] and not (isfile and isfile("guildwars_" .. pic[1] .. ".png")) then continue end
		local holder = sec:Label({ name = " " }).instance
		task.spawn(pcall, function()
			local file = "guildwars_" .. pic[1] .. ".png"
			if not (isfile and isfile(file)) then writefile(file, game:HttpGet(REPO .. "GW/" .. pic[1] .. ".png")) end
			local image = Instance.new("ImageLabel")
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromOffset(200, pic[2])
			image.ScaleType = Enum.ScaleType.Fit
			image.Image = getcustomasset(file)
			image.Parent = holder
		end)
	end
end
banner(aimTab)

local ab = aimTab:Section({ name = "Aimbot", side = "left" })
local function setCfg(key) return function(v) cfg[key] = v S.target = nil end end
ab:Toggle({ name = "Aimbot", default = cfg.aim, Callback = setCfg("aim") })
ab:Toggle({ name = "Apuntar a Jugadores", default = cfg.aimPlayers, Callback = setCfg("aimPlayers") })
ab:Toggle({ name = "Apuntar a Bots", default = cfg.aimBots, Callback = setCfg("aimBots") })
ab:Dropdown({ name = "Tecla de Apuntado", items = { "Clic Derecho", "Clic Izquierdo", "Siempre" }, default = cfg.aimKey, Callback = setCfg("aimKey") })
ab:Toggle({ name = "Silent Aim", default = cfg.silentAim, Callback = setCfg("silentAim") })
ab:Toggle({ name = "Sin Dispersión", default = cfg.noSpread, Callback = setCfg("noSpread") })
ab:Dropdown({ name = "Parte del Cuerpo", items = { "Cabeza", "Torso" }, default = cfg.aimPart, Callback = setCfg("aimPart") })
local at = aimTab:Section({ name = "Ajustes", side = "right" })
at:Slider({ name = "Radio del FOV", min = 20, max = 500, default = cfg.aimFov, decimals = 0, Callback = setCfg("aimFov") })
at:Slider({ name = "Suavidad", min = 1, max = 20, default = cfg.aimSmooth, decimals = 0, Callback = setCfg("aimSmooth") })
at:Slider({ name = "Distancia Máxima", min = 50, max = 2000, default = cfg.aimRange, decimals = 0, Callback = setCfg("aimRange") })
at:Toggle({ name = "Ignorar Detrás de Paredes", default = cfg.wallCheck, Callback = setCfg("wallCheck") })
at:Toggle({ name = "Mostrar Círculo FOV", default = cfg.showFov, Callback = setCfg("showFov") })
at:Label({ name = "No apunta a tus compañeros de guild ni a nadie en zona segura." })

local skinTab = win:Tab({ name = "Skins", icon = "lucide:palette" })
local sk = skinTab:Section({ name = "Desbloquear", side = "left" })
sk:Toggle({ name = "Desbloquear Todo", default = cfg.enabled, Callback = function(v)
	cfg.enabled = v
	safeRefresh()
	safeMenus()
end })
sk:Label({ name = "Camuflajes: ábrelos en el banco de armas del juego y equipa el que quieras. Se guardan por arma." })
sk:Label({ name = "Efectos: equípalos en el menú de Efectos del juego (kills, trazadoras, cielo, impactos y ojos)." })
sk:Label({ name = "Cierra y abre el menú del juego después de activarlo." })
if not ready or not canUnlock then
	sk:Label({ name = "El juego cambió sus archivos de skins o tu executor no es compatible, así que esto está apagado." })
end

local ps = skinTab:Section({ name = "Skin de Personaje", side = "left" })
ps:Dropdown({ name = "Skin de Personaje", items = outfitNames, default = outfitIds[cfg.outfit] and cfg.outfit or NO_OUTFIT, NoSave = true, Callback = function(v)
	cfg.outfit = outfitIds[v] and v or ""
	task.spawn(safeOutfit)
end })
ps:Label({ name = "Te pone cualquier skin de pago o de admin. Solo la ves tú. Algunas salen sin su brillo, porque el juego guarda esas texturas en su servidor." })

local gs = skinTab:Section({ name = "Armas de Pago", side = "right" })
gs:Dropdown({ name = "Aspecto del Arma", items = gunNames, default = gunIds[cfg.gunLook] and cfg.gunLook or NO_GUN, NoSave = true, Callback = function(v)
	cfg.gunLook = gunIds[v] and v or ""
	safeRefresh()
end })
gs:Dropdown({ name = "Trazadora de Pago", items = tracerNames, default = table.find(tracerNames, cfg.tracer) and cfg.tracer or NO_GUN, NoSave = true, Callback = function(v)
	cfg.tracer = v == NO_GUN and "" or v
	safeRefresh()
end })
gs:Label({ name = "Tu arma se ve y suena como el arma de pago que elijas. Solo lo ves y lo oyes tú. El daño, la munición y el retroceso siguen siendo los de tu arma." })

local okGarage, Garage = pcall(function() return require(RS:WaitForChild("GarageShared", 10)) end)
restoreIdentity()
local carParts = { { "Paint", "Pintura y Vinilo" }, { "RimColor", "Color de Llantas" }, { "Tint", "Vidrios" }, { "Headlights", "Faros" }, { "Neon", "Neón" } }
local carLists, carIds = {}, {}
if okGarage and type(Garage) == "table" and type(Garage.ITEMS) == "table" and type(Garage.Apply) == "function" then
	for _, part in ipairs(carParts) do
		local rows = {}
		for id, item in pairs(Garage.ITEMS) do
			if type(item) == "table" and item.Category == part[1] and not item.Stock then table.insert(rows, { id = id, name = tostring(item.Name or id), order = item.Order or 0 }) end
		end
		table.sort(rows, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.name < b.name end)
		local names, ids = { NO_GUN }, {}
		for _, row in ipairs(rows) do
			local name = ids[row.name] and (row.name .. " [" .. row.id .. "]") or row.name
			table.insert(names, name)
			ids[name] = row.id
		end
		carLists[part[1]], carIds[part[1]] = names, ids
	end
end

local carState = {}
local okCatalog, Catalog = pcall(function() return require(RS:WaitForChild("CatalogueVoitures", 10)) end)
local okIcons, Icons = pcall(function() return require(RS.Weapons:WaitForChild("ApercuObjets", 10)) end)
restoreIdentity()
local previews = RS:FindFirstChild("VoituresApercu")
local modelNames, modelIds = { NO_GUN }, {}
for _, preview in ipairs(previews and previews:GetChildren() or {}) do
	if preview:FindFirstChild("PackBody") and preview:FindFirstChild("RacineVoiture") then
		local info = okCatalog and type(Catalog.info) == "function" and select(2, pcall(Catalog.info, preview.Name))
		local name = type(info) == "table" and info.Name or preview.Name
		if modelIds[name] then name = name .. " (" .. preview.Name .. ")" end
		modelIds[name] = preview.Name
		table.insert(modelNames, name)
	end
end
table.sort(modelNames, function(a, b) if a == NO_GUN or b == NO_GUN then return a == NO_GUN end return a < b end)
local function myCar()
	local folder = workspace:FindFirstChild("Vehicles")
	for _, car in ipairs(folder and folder:GetChildren() or {}) do
		if car:GetAttribute("OwnerId") == LP.UserId and car:FindFirstChild("RacineVoiture") then return car end
	end
end

local carSaved = {}

local function keep(item, key, value)
	carSaved[item] = carSaved[item] or {}
	if carSaved[item][key] == nil then carSaved[item][key] = item[key] end
	item[key] = value
end

local function undoCar()
	for item, props in pairs(carSaved) do
		if item.Parent or props.Parent ~= nil then
			for key, value in pairs(props) do pcall(function() item[key] = value end) end
		end
	end
	table.clear(carSaved)
	if carState.glow then carState.glow:Destroy() carState.glow = nil end
	carState.body = nil
	for _, old in ipairs(workspace:GetChildren()) do
		if old.Name == "EzeCarBody" then old:Destroy() end
	end
	RunService:UnbindFromRenderStep("EzeGWCar")
end

local function swapBody(car, id)
	local preview = previews and previews:FindFirstChild(id)
	local root = car:FindFirstChild("RacineVoiture")
	local own = car:FindFirstChild("PackBody")
	if not preview or not root or not own then return end
	local body = preview.PackBody:Clone()
	local offset = preview.RacineVoiture.CFrame:ToObjectSpace(preview.PackBody:GetPivot())
	local spinning = {}
	for _, part in ipairs(body:GetDescendants()) do
		if part:IsA("BasePart") then
			for _, wheel in ipairs(preview:GetChildren()) do
				local hub = wheel.Name:find("^Voiture_Wheel") and wheel:FindFirstChild("Wheel")
				local real = hub and car:FindFirstChild(wheel.Name)
				real = real and real:FindFirstChild("Wheel")
				if real and (hub.Position - part.Position).Magnitude < 1.5 then
					table.insert(spinning, { part = part, real = real, offset = hub.CFrame:ToObjectSpace(part.CFrame) })
					break
				end
			end
		end
	end
	for _, part in ipairs(body:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = true, false, false, false, true
		elseif part:IsA("Script") or part:IsA("LocalScript") then
			part:Destroy()
		end
	end
	for _, part in ipairs(own:GetDescendants()) do
		if part:IsA("BasePart") then keep(part, "LocalTransparencyModifier", 1) end
	end
	body.Name = "EzeCarBody"
	body:PivotTo(root.CFrame * offset)
	body.Parent = workspace
	carState.body = body
	RunService:BindToRenderStep("EzeGWCar", Enum.RenderPriority.Last.Value, function()
		if root.Parent and body.Parent then
			body:PivotTo(root.CFrame * offset)
			for _, item in ipairs(spinning) do
				if item.real.Parent then item.part.CFrame = item.real.CFrame * item.offset end
			end
		end
	end)
	return body
end

local iconSaved = {}
local function carTool()
	for _, holder in ipairs({ LP.Character, LP:FindFirstChildOfClass("Backpack") }) do
		for _, tool in ipairs(holder and holder:GetChildren() or {}) do
			if tool:IsA("Tool") and tool:GetAttribute("Vehicle") then return tool end
		end
	end
end

local function applyCarIcon()
	local id = type(cfg.car) == "table" and modelIds[cfg.car.Model or ""]
	local tool = id and okIcons and carTool()
	if not tool then
		for label, old in pairs(iconSaved) do
			if label.Parent and label.Image == old.new then label.Image = old.image end
		end
		table.clear(iconSaved)
		return
	end
	local fake = Instance.new("Folder")
	fake:SetAttribute("Vehicle", id)
	local mine, new = Icons.iconeDe(tool), Icons.iconeDe(fake)
	fake:Destroy()
	if not mine or not new or mine == new then return end
	for _, label in ipairs(LP.PlayerGui:GetDescendants()) do
		if (label:IsA("ImageLabel") or label:IsA("ImageButton")) and label.Image == mine then
			iconSaved[label] = { image = mine, new = new }
			label.Image = new
		end
	end
end
S.carIcon = function() pcall(applyCarIcon) restoreIdentity() end

local function carKind(part)
	local name, class = part.Name, part:GetAttribute("GCls")
	if name == "Carrosserie" or name == "PorteCarrosserie" or name == "Caisse" or class == "paint" then return "body" end
	if name:find("^Livree") then return "livery" end
	if class == "rim" then return "rim" end
	if class == "glass" or name:find("^Vitre") or name == "PorteVitre" then return "glass" end
	if class == "light" or name:find("Phare") then return "light" end
end

local function paintCar(car, look)
	local paint, rim, tint, lights, neon = Garage.ITEMS[look.Paint or ""], Garage.ITEMS[look.RimColor or ""], Garage.ITEMS[look.Tint or ""], Garage.ITEMS[look.Headlights or ""], Garage.ITEMS[look.Neon or ""]
	for _, part in ipairs(car:GetDescendants()) do
		if part:IsA("BasePart") then
			local kind = carKind(part)
			if kind == "body" and paint then
				local skin = part:FindFirstChildOfClass("SurfaceAppearance")
				if skin then keep(skin, "Parent", nil) end
				keep(part, "Color", paint.Color or part.Color)
				keep(part, "Material", paint.Material or Enum.Material.SmoothPlastic)
				if part:IsA("MeshPart") then keep(part, "TextureID", paint.Texture or "") end
			elseif kind == "livery" and paint then
				keep(part, "LocalTransparencyModifier", 1)
			elseif kind == "rim" and rim then
				keep(part, "Color", rim.Color or part.Color)
				keep(part, "Material", rim.Material or part.Material)
			elseif kind == "glass" and tint then
				keep(part, "Color", Color3.new(0, 0, 0))
				keep(part, "Transparency", math.clamp(tint.Transparency or 0.5, 0, 0.95))
			elseif kind == "light" and lights then
				keep(part, "Color", lights.Color or part.Color)
				keep(part, "Material", Enum.Material.Neon)
			end
		end
	end
	local root = car:FindFirstChild("RacineVoiture")
	if neon and root and root:IsA("BasePart") then
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness = neon.Color or Color3.new(1, 1, 1), 14, 3
		glow.Parent = root
		carState.glow = glow
	end
end

local function refreshCar(force)
	if not okGarage or type(cfg.car) ~= "table" then return end
	local car = myCar()
	local look, key = {}, { modelIds[cfg.car.Model or ""] or "" }
	for _, part in ipairs(carParts) do
		local id = carIds[part[1]] and carIds[part[1]][cfg.car[part[1]] or ""]
		if id then
			look[part[1]] = id
			table.insert(key, id)
		end
	end
	key = table.concat(key, "|")
	if key == "" or key == "|" then key = "" end
	if not force and carState.car == car and carState.key == key and (not carState.glow or carState.glow.Parent) and (not carState.body or carState.body.Parent) then return end
	if carState.car ~= car then table.clear(carSaved) end
	undoCar()
	carState.car, carState.key = car, key
	if car and key ~= "" then
		local id = modelIds[cfg.car.Model or ""]
		local body = id and id ~= (car:GetAttribute("FicheVoiture") or car.Name) and swapBody(car, id)
		paintCar(car, look)
		if body then
			local glow = carState.glow
			paintCar(body, look)
			carState.glow = glow
		end
	end
end
S.refreshCar = function(force) pcall(refreshCar, force) restoreIdentity() end

if next(carLists) then
	local cs = skinTab:Section({ name = "Skin del Coche", side = "right" })
	if #modelNames > 1 then
		cs:Dropdown({ name = "Modelo del Coche", items = modelNames, default = table.find(modelNames, cfg.car.Model) and cfg.car.Model or NO_GUN, NoSave = true, Callback = function(v)
			cfg.car.Model = v ~= NO_GUN and v or nil
			S.refreshCar(true)
			S.carIcon()
		end })
	end
	for _, part in ipairs(carParts) do
		local names = carLists[part[1]]
		cs:Dropdown({ name = part[2], items = names, default = table.find(names, cfg.car[part[1]]) and cfg.car[part[1]] or NO_GUN, NoSave = true, Callback = function(v)
			cfg.car[part[1]] = v ~= NO_GUN and v or nil
			S.refreshCar(true)
		end })
	end
	cs:Label({ name = "Cambia el modelo de tu coche y píntalo con cualquier pintura, vinilo, vidrio, faro o neón. El icono de tu barra también cambia. Solo lo ves tú. Se aplica cuando sacas tu coche." })
end

local rs = skinTab:Section({ name = "Restablecer", side = "right" })
rs:Button({ name = "Restablecer Todo", Callback = function()
	eachMenuList(function(list, weapon)
		list[weapon] = table.clone(list[weapon] or {})
		list[weapon].Skin = S.realMods[weapon] and S.realMods[weapon].Skin
	end)
	table.clear(cfg.skins)
	table.clear(cfg.fx)
	safeRefresh()
	safeMenus()
end })
rs:Label({ name = "Lo bloqueado solo lo ves tú y nunca se envía al servidor. Lo que es tuyo o gratis se equipa de verdad." })
rs:Label({ name = "La pantalla de kill la ve el jugador que matas, así que una de pago no hace nada." })

local miscTab = win:Tab({ name = "Otros", icon = "lucide:settings" })
local okSlide, SlideAnim = pcall(function() return require(Weapons:WaitForChild("SlideAnim", 10)) end)
restoreIdentity()
local slideTune = okSlide and type(SlideAnim) == "table" and type(SlideAnim.Tune) == "table" and SlideAnim.Tune or nil
local slideOld = slideTune and { Cooldown = slideTune.Cooldown, WindCount = slideTune.WindCount }
local function applySlide()
	if not slideTune then return end
	if cfg.noSlideCooldown then
		slideTune.Cooldown, slideTune.WindCount = 0, math.huge
		if okAim then Look.WindedUntil = 0 end
	else
		slideTune.Cooldown, slideTune.WindCount = slideOld.Cooldown, slideOld.WindCount
	end
end
applySlide()
local Lighting = game:GetService("Lighting")
local lightOld, fogOld = nil, nil

local function applyLighting()
	if cfg.fullbright then
		lightOld = lightOld or { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, GlobalShadows = Lighting.GlobalShadows, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient }
		Lighting.Brightness, Lighting.ClockTime, Lighting.GlobalShadows = 2, 14, false
		Lighting.Ambient, Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 150), Color3.fromRGB(150, 150, 150)
	elseif lightOld then
		for key, value in pairs(lightOld) do Lighting[key] = value end
		lightOld = nil
	end
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if cfg.noFog then
		fogOld = fogOld or { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart, air = air, Density = air and air.Density, Haze = air and air.Haze }
		Lighting.FogEnd, Lighting.FogStart = 1e9, 1e9
		if air then air.Density, air.Haze = 0, 0 end
	elseif fogOld then
		Lighting.FogEnd, Lighting.FogStart = fogOld.FogEnd, fogOld.FogStart
		if fogOld.air and fogOld.air.Parent then fogOld.air.Density, fogOld.air.Haze = fogOld.Density, fogOld.Haze end
		fogOld = nil
	end
end

local jumpRules, jumpOld
local function findJumpRules()
	if jumpRules ~= nil then return jumpRules end
	jumpRules = false
	local script = LP.PlayerScripts:FindFirstChild("RouladeClient", true)
	if not script or not getgc then return false end
	for _, fn in ipairs(getgc()) do
		if type(fn) == "function" and islclosure(fn) and debug.info(fn, "n") == "updateJumpRules" then
			local ok, env = pcall(getfenv, fn)
			if ok and env.script == script and type(debug.getupvalue(fn, 3)) == "number" then
				jumpRules = fn
				jumpOld = debug.getupvalue(fn, 3)
				break
			end
		end
	end
	return jumpRules
end

local function applyMovement()
	if not okAim then return end
	if cfg.infStamina then
		Look.endurance = Look.enduranceMax or 150
		Look.WindedUntil = 0
	end
	if cfg.noJumpDelay or jumpRules then
		local fn = findJumpRules()
		if fn then debug.setupvalue(fn, 3, cfg.noJumpDelay and 0 or jumpOld) end
	end
end

local espFolder = Instance.new("Folder")
espFolder.Name = "EzeESP"
pcall(function() espFolder.Parent = gethui and gethui() or game:GetService("CoreGui") end)
local espItems = {}

local function espTargets()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LP and player.Character and not (okAim and Crew.memeEquipe(LP, player)) then list[player.Character] = player.DisplayName end
	end
	if cfg.espBots then
		for _, name in ipairs({ "Dummies", "HoodLocal" }) do
			local folder = workspace:FindFirstChild(name)
			for _, model in ipairs(folder and folder:GetChildren() or {}) do
				if model:IsA("Model") then list[model] = model.Name end
			end
		end
	end
	return list
end

local function clearEsp()
	for model, item in pairs(espItems) do
		item.glow:Destroy()
		item.tag:Destroy()
		espItems[model] = nil
	end
end

local function updateEsp()
	if not cfg.esp then return clearEsp() end
	local want = espTargets()
	for model, item in pairs(espItems) do
		if not want[model] or not model.Parent then
			item.glow:Destroy()
			item.tag:Destroy()
			espItems[model] = nil
		end
	end
	local me = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	for model, name in pairs(want) do
		local head = model:FindFirstChild("Head")
		local hum = model:FindFirstChildOfClass("Humanoid")
		if head and hum then
			local item = espItems[model]
			if not item then
				local glow = Instance.new("Highlight")
				glow.FillColor, glow.OutlineColor = Color3.fromRGB(255, 60, 60), Color3.new(1, 1, 1)
				glow.FillTransparency, glow.OutlineTransparency = 0.6, 0
				glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				glow.Adornee, glow.Parent = model, espFolder
				local tag = Instance.new("BillboardGui")
				tag.AlwaysOnTop, tag.Size, tag.StudsOffset = true, UDim2.fromOffset(200, 36), Vector3.new(0, 2.5, 0)
				local text = Instance.new("TextLabel")
				text.BackgroundTransparency, text.Size = 1, UDim2.fromScale(1, 1)
				text.TextColor3, text.TextStrokeTransparency = Color3.new(1, 1, 1), 0.3
				text.FontFace, text.TextSize = Font.fromEnum(Enum.Font.GothamBold), 13
				text.Parent = tag
				tag.Parent = espFolder
				item = { glow = glow, tag = tag, text = text }
				espItems[model] = item
			end
			item.tag.Adornee = head
			local distance = me and math.floor((head.Position - me.Position).Magnitude) or 0
			item.text.Text = string.format("%s\n%d HP  |  %d m", name, math.floor(hum.Health), distance)
		end
	end
end

local nameSaved = {}
local function applyStreamer()
	local names = { LP.Name, LP.DisplayName }
	if cfg.streamer then
		local char = LP.Character
		for _, gui in ipairs(char and char:GetDescendants() or {}) do
			if gui:IsA("BillboardGui") and gui.Enabled then
				nameSaved[gui] = true
				gui.Enabled = false
			end
		end
		for _, label in ipairs(LP.PlayerGui:GetDescendants()) do
			if label:IsA("TextLabel") or label:IsA("TextButton") then
				for _, name in ipairs(names) do
					if label.Text:find(name, 1, true) then
						if nameSaved[label] == nil then nameSaved[label] = label.Text end
						label.Text = label.Text:gsub(name:gsub("%p", "%%%0"), "Eze Hub")
					end
				end
			end
		end
	else
		for item, old in pairs(nameSaved) do
			if item.Parent then
				if old == true then item.Enabled = true else item.Text = old end
			end
		end
		table.clear(nameSaved)
	end
end

local soundIds = { ["Ninguno"] = false, ["Ping"] = "rbxasset://sounds/electronicpingshort.wav", ["Clic"] = "rbxasset://sounds/button.wav", ["Oof"] = "rbxasset://sounds/uuhhh.mp3", ["Espada"] = "rbxasset://sounds/swordlunge.wav" }
local soundNames = { "Ninguno", "Ping", "Clic", "Oof", "Espada" }
local function playSound(name)
	local id = soundIds[name]
	if not id then return end
	local sound = Instance.new("Sound")
	sound.SoundId, sound.Volume = id, 1
	sound.Parent = game:GetService("SoundService")
	sound:Play()
	sound.Ended:Once(function() sound:Destroy() end)
	task.delay(5, function() if sound.Parent then sound:Destroy() end end)
end
if HitRemote then
	table.insert(S.conns, HitRemote.OnClientEvent:Connect(function(hit)
		if type(hit) ~= "table" then return end
		if hit.Killed then playSound(cfg.killSound) else playSound(cfg.hitSound) end
	end))
end

local streamerTick = 0
function S.extras()
	pcall(applyMovement)
	pcall(applyLighting)
	pcall(updateEsp)
	streamerTick += 1
	if streamerTick % 10 == 1 or not cfg.streamer then pcall(applyStreamer) end
end

local vs = miscTab:Section({ name = "Visuales", side = "left" })
vs:Toggle({ name = "ESP", default = cfg.esp, Callback = function(v) cfg.esp = v S.extras() end })
vs:Toggle({ name = "ESP en Bots", default = cfg.espBots, Callback = function(v) cfg.espBots = v S.extras() end })
vs:Toggle({ name = "Fullbright", default = cfg.fullbright, Callback = function(v) cfg.fullbright = v S.extras() end })
vs:Toggle({ name = "Sin Niebla", default = cfg.noFog, Callback = function(v) cfg.noFog = v S.extras() end })
vs:Toggle({ name = "Modo Streamer", default = cfg.streamer, Callback = function(v) cfg.streamer = v S.extras() end })
vs:Dropdown({ name = "Sonido al Golpear", items = soundNames, default = soundIds[cfg.hitSound] ~= nil and cfg.hitSound or "Ninguno", Callback = function(v) cfg.hitSound = v playSound(v) end })
vs:Dropdown({ name = "Sonido al Matar", items = soundNames, default = soundIds[cfg.killSound] ~= nil and cfg.killSound or "Ninguno", Callback = function(v) cfg.killSound = v playSound(v) end })
vs:Label({ name = "Modo Streamer cambia tu nombre por Eze Hub en tu pantalla." })

local mv = miscTab:Section({ name = "Movimiento", side = "right" })
mv:Toggle({ name = "Stamina Infinita", default = cfg.infStamina, Callback = function(v) cfg.infStamina = v S.extras() end })
mv:Toggle({ name = "Saltar sin Espera", default = cfg.noJumpDelay, Callback = function(v) cfg.noJumpDelay = v S.extras() end })
mv:Toggle({ name = "Deslizar sin Cooldown", default = cfg.noSlideCooldown, Callback = function(v)
	cfg.noSlideCooldown = v
	applySlide()
end })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Cerrar Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - Control Derecho abre y cierra el menú." })

function S.Unload()
	pcall(takeOff)
	pcall(dropLook)
	if undoCar then pcall(undoCar) end
	if S.carIcon then cfg.car = {} S.carIcon() end
	pcall(setSounds, nil, nil)
	save()
	if G.EzeGW == S then G.EzeGW = nil end
	cfg = table.clone(cfg)
	cfg.enabled = false
	cfg.tracer = ""
	pcall(refreshTracer)
	cfg.noSlideCooldown = false
	pcall(applySlide)
	cfg.infStamina, cfg.noJumpDelay, cfg.esp, cfg.fullbright, cfg.noFog, cfg.streamer = false, false, false, false, false, false
	pcall(S.extras)
	pcall(function() espFolder:Destroy() end)
	safeMenus()
	for _, conn in ipairs(S.conns) do conn:Disconnect() end
	pcall(function() RunService:UnbindFromRenderStep("EzeGWAim") end)
	if S.spreadOff and okAim then Look.HipSpreadMul = 1 end
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	for model in pairs(table.clone(S.painted)) do pcall(restore, model) end
	restoreIdentity()
	pcall(function() Library:Unload() end)
end

task.spawn(function()
	local tick = 0
	while alive() do
		safeRefresh()
		if S.extras then S.extras() end
		tick += 1
		if tick % 10 == 0 then
			if S.refreshCar then S.refreshCar() S.carIcon() end
			safeOutfit()
			safeMenus()
			save()
		end
		task.wait(0.1)
	end
end)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeGWQueued then
	G.EzeGWQueued = true
	pcall(qot, 'if not getgenv().EzeGW then loadstring(game:HttpGet("' .. REPO .. 'loader.lua"))() end')
end
