local VERSION = "1.11.2"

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

local cfg = { enabled = false, skins = {}, fx = {}, outfit = "", gunLook = "", tracer = "",
	aim = false, aimPlayers = true, aimBots = true, aimKey = "Clic Derecho", aimPart = "Cabeza", aimFov = 120, aimSmooth = 5, aimRange = 600, wallCheck = true, showFov = true, noSpread = false, silentAim = false, noSlideCooldown = false, infStamina = false, noJumpDelay = false, shareSkins = false, legitAssist = false, legitStrength = 3, legitFov = 90, recoilControl = false, recoilAmount = 60, legitPart = "Torso", legitMouseOnly = true, trigger = false, triggerDelay = 90, triggerAimOnly = true, esp = false, espBots = true, streamer = false, hitSound = "Ninguno", killSound = "Ninguno" }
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

local function dropLook(state)
	state = state or gunLook
	if state.copy then pcall(state.copy.Destroy, state.copy) end
	for part in pairs(state.hidden or {}) do
		if part.Parent then part.LocalTransparencyModifier = 0 end
	end
	state.copy, state.hidden, state.model, state.id = nil, nil, nil, nil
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

local function lookOn(state, model, id)
	if state.model == model and state.id == id and state.copy and state.copy.Parent then
		for part in pairs(state.hidden) do part.LocalTransparencyModifier = 1 end
		return
	end
	dropLook(state)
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
	state.copy, state.hidden, state.model, state.id = copy, hidden, model, id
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
	lookOn(gunLook, model, id)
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
		local want = cfg.fx[cat.id] or nil
		local now = LP:GetAttribute(attr)
		if want then
			if now ~= want then
				S.realFx[attr] = S.realFx[attr] or { now }
				LP:SetAttribute(attr, want)
			end
		elseif S.realFx[attr] then
			LP:SetAttribute(attr, S.realFx[attr][1])
			S.realFx[attr] = nil
		end
	end
	local eyes = cfg.enabled or cfg.fx.Eyes ~= nil
	if eyes and not LP:GetAttribute("PassYeuxTueur") then
		S.fakePass = true
		LP:SetAttribute("PassYeuxTueur", true)
	elseif not eyes and S.fakePass then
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
		local effect = cfg.fx.KillFX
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

local function dressSkins(char, item, w)
	local skins = {}
	if type(item.peau) == "table" then table.insert(skins, item.peau) end
	for _, skin in ipairs(type(item.peaux) == "table" and item.peaux or {}) do table.insert(skins, skin) end
	local bodyCovered = false
	for _, skin in ipairs(skins) do
		local look = skin.sa and findLook(tostring(skin.sa))
		if look and skin.maillage then
			for _, acc in ipairs(w.items) do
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
				table.insert(w.tagged, part)
			end
		end
	end
end

local function takeOff(w)
	w = w or worn
	for _, part in ipairs(w.items) do pcall(part.Destroy, part) end
	for _, part in ipairs(w.tagged or {}) do
		if part.Parent then
			part:RemoveTag("ModsInvisible")
			part.LocalTransparencyModifier = 0
		end
	end
	w.tagged = {}
	for acc, owner in pairs(w.removed or {}) do
		if owner.Parent and not acc.Parent then acc.Parent = owner end
	end
	w.removed = {}
	for part, transparency in pairs(w.hidden) do
		if part.Parent then part.Transparency = transparency end
	end
	w.items, w.hidden, w.char, w.id = {}, {}, nil, nil
end

local function bodyFit(char)
	for _, acc in ipairs(char:GetChildren()) do
		local handle = acc:IsA("Accessory") and not acc:GetAttribute("EzeOutfit") and acc:FindFirstChild("Handle")
		local original = handle and handle:FindFirstChild("OriginalSize")
		if original and original:IsA("Vector3Value") and not handle:FindFirstChildOfClass("WrapLayer") and original.Value.Magnitude > 0 then
			local ratio = handle.Size / original.Value
			if ratio.Magnitude > 0.3 and ratio.Magnitude < 3 then return ratio end
		end
	end
	return Vector3.one
end

local function putOn(char, id, w)
	w = w or worn
	w.removed = w.removed or {}
	local hum, head = char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("Head")
	if not hum or not head then return end
	local item = Outfits.objets[tonumber(id)]
	local parts = outfitParts(id)
	if #parts == 0 then return end
	local fit = bodyFit(char)
	for _, acc in ipairs(char:GetChildren()) do
		local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
		if handle and handle:IsA("BasePart") and handle:FindFirstChildOfClass("WrapLayer") and not acc:GetAttribute("EzeOutfit") then
			w.removed[acc] = char
			acc.Parent = nil
		elseif handle and handle:IsA("BasePart") and (item.teteRemplacee or item.tenueComplete) then
			w.hidden[handle] = handle.Transparency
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
			if handle and fit ~= Vector3.one and not handle:FindFirstChildOfClass("WrapLayer") then
				local mesh = handle:FindFirstChildOfClass("SpecialMesh")
				if mesh then mesh.Scale *= fit end
				if handle:IsA("MeshPart") or not mesh then handle.Size *= fit end
				for _, att in ipairs(handle:GetChildren()) do
					if att:IsA("Attachment") then att.Position *= fit end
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
		if copy then table.insert(w.items, copy) end
	end
	w.tagged = w.tagged or {}
	local dressed, why = pcall(dressSkins, char, item, w)
	if not dressed then S.lastError = tostring(why) end
	w.char, w.id = char, id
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

local DB = "https://eze-hub-default-rtdb.europe-west1.firebasedatabase.app/gw/"
local http = request or http_request or (syn and syn.request)
local shared, others = {}, {}

local function call(method, path, body)
	if not http or game.JobId == "" then return end
	local ok, res = pcall(http, { Url = DB .. game.JobId .. path .. ".json", Method = method, Body = body, Headers = { ["Content-Type"] = "application/json" } })
	if ok and type(res) == "table" and res.StatusCode == 200 then return res.Body or "" end
end

local function myCard()
	if not cfg.shareSkins then return nil end
	local skins = {}
	if cfg.enabled then
		for weapon, skin in pairs(cfg.skins) do skins[weapon] = skin end
	end
	return { u = LP.UserId, o = cfg.outfit, g = cfg.gunLook, t = cfg.tracer, s = skins }
end

local function syncCards()
	local card = myCard()
	local key = card and HttpService:JSONEncode(card) or ""
	if key ~= S.sentKey or (card and os.clock() - (S.sentAt or 0) > 30) then
		if card then
			card.at = os.time()
			local text = HttpService:JSONEncode(card)
			if #text < 2000 and call("PUT", "/" .. LP.UserId, HttpService:JSONEncode(text)) then S.sentKey, S.sentAt = key, os.clock() end
		elseif call("DELETE", "/" .. LP.UserId) then
			S.sentKey = key
		end
	end
	if not cfg.shareSkins then
		shared = {}
		return
	end
	local got = call("GET", "")
	if not got then return end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, got)
	local fresh = {}
	for _, raw in pairs(ok and type(list) == "table" and list or {}) do
		local good, entry = pcall(HttpService.JSONDecode, HttpService, raw)
		local uid = good and type(entry) == "table" and tonumber(entry.u)
		if uid and uid ~= LP.UserId and os.time() - (tonumber(entry.at) or 0) < 75 then fresh[uid] = entry end
	end
	shared = fresh
end

local function undressOther(st)
	pcall(takeOff, st.worn)
	pcall(dropLook, st.look)
	for model, entry in pairs(st.painted) do
		if model.Parent then pcall(paint, model, entry.real) end
	end
	st.painted = {}
	for tool, old in pairs(st.tracers) do
		if tool.Parent then tool:SetAttribute("TracerArme", old ~= false and old or nil) end
	end
	st.tracers = {}
end

local function dressOther(player, card, st)
	local char = player.Character
	local w = st.worn
	local id = card and outfitIds[card.o]
	local broken = false
	for _, part in ipairs(w.items) do
		if not part.Parent then broken = true break end
	end
	if w.id ~= id or w.char ~= char or broken then
		takeOff(w)
		if id and char and char:FindFirstChild("Head") then putOn(char, id, w) end
	end
	local model = char and Shown[char]
	model = model and model.Parent and model.PrimaryPart and model or nil
	local tool = char and char:FindFirstChildOfClass("Tool")
	local skins = card and type(card.s) == "table" and card.s or {}
	for painted, entry in pairs(st.painted) do
		if painted ~= model or skins[painted.Name] ~= entry.skin then
			if painted.Parent then paint(painted, entry.real) end
			st.painted[painted] = nil
		end
	end
	local skin = model and skins[model.Name]
	if ready and skin and Mods.camos[skin] and not st.painted[model] then
		local real = tool and tool:GetAttribute("Weapon") == model.Name and Mods.decoder(tool:GetAttribute("Mods")) or {}
		st.painted[model] = { skin = skin, real = real }
		local mods = table.clone(real)
		mods.Skin = skin
		paint(model, mods)
	end
	local look = card and gunIds[card.g]
	if okGuns and Looks and look and model and model.Name ~= look then
		lookOn(st.look, model, look)
	elseif st.look.copy then
		dropLook(st.look)
	end
	local want = card and type(card.t) == "string" and card.t ~= "" and card.t ~= NO_GUN and card.t .. "Arme" or nil
	if tool and want and tool:GetAttribute("TracerArme") ~= want then
		if st.tracers[tool] == nil then st.tracers[tool] = tool:GetAttribute("TracerArme") or false end
		tool:SetAttribute("TracerArme", want)
	end
end

local function dressOthers()
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LP then
			local card = shared[player.UserId]
			local st = others[player]
			if card and not st then
				st = { worn = { items = {}, hidden = {} }, look = {}, painted = {}, tracers = {} }
				others[player] = st
			end
			if st then
				local ok, err = pcall(dressOther, player, card, st)
				if not ok then S.lastError = tostring(err) end
				if not card then
					undressOther(st)
					others[player] = nil
				end
			end
		end
	end
	for player, st in pairs(others) do
		if not player.Parent then
			undressOther(st)
			others[player] = nil
		end
	end
	restoreIdentity()
end
S.shared, S.others = function() return shared end, others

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

local function legitPick(radius)
	local cam = workspace.CurrentCamera
	local center = cam.ViewportSize / 2
	local best, bestGap
	for _, model in ipairs(aimTargets()) do
		local hum = model:FindFirstChildOfClass("Humanoid")
		local part = hum and hum.Health > 0 and model:IsDescendantOf(workspace) and not model:GetAttribute("InSafeZone")
			and (cfg.legitPart == "Cabeza" and model:FindFirstChild("Head") or model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart"))
		if part and (part.Position - cam.CFrame.Position).Magnitude <= cfg.aimRange then
			local point, visible = cam:WorldToViewportPoint(part.Position)
			local gap = (Vector2.new(point.X, point.Y) - center).Magnitude
			if model == S.legitTarget then gap *= 0.6 end
			if visible and gap < radius and (not bestGap or gap < bestGap)
				and Sight.MurEntre(cam.CFrame.Position, part.Position, { LP.Character, model, workspace:FindFirstChild("FX") or model }) == nil then
				best, bestGap = part, gap
			end
		end
	end
	return best, bestGap
end

local function legitStep(dt)
	if not cfg.legitAssist or cfg.aim or not ready or not heldModel() or Look.curseurLibre or LP.Character:GetAttribute("InSafeZone") then
		S.legitTarget = nil
		return
	end
	if not (UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)) then
		S.legitTarget = nil
		return
	end
	if cfg.legitMouseOnly and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and UIS:GetMouseDelta().Magnitude < 0.5 then return end
	local cam = workspace.CurrentCamera
	local radius = cfg.legitFov * math.max(cam.ViewportSize.Y, 1) / 1080
	local part, gap = legitPick(radius)
	if not part then
		S.legitTarget = nil
		return
	end
	S.legitTarget = part.Parent
	if os.clock() > (S.legitShiftAt or 0) then
		S.legitShiftAt = os.clock() + 0.4 + math.random() * 0.5
		local size = part.Size * 0.25
		S.legitShift = Vector3.new((math.random() - 0.5) * size.X, (math.random() - 0.5) * size.Y, 0)
	end
	local aimAt = part.CFrame:PointToWorldSpace(S.legitShift or Vector3.zero)
	local want, now = (aimAt - cam.CFrame.Position).Unit, cam.CFrame.LookVector
	local yaw = wrapAngle(math.atan2(-want.X, -want.Z) - math.atan2(-now.X, -now.Z))
	local pitch = math.asin(math.clamp(want.Y, -1, 1)) - math.asin(math.clamp(now.Y, -1, 1))
	if yaw ~= yaw or pitch ~= pitch then return end
	local pull = (1 - (gap / radius) ^ 2) * (0.8 + math.random() * 0.4)
	local step = math.clamp((1 - math.exp(-cfg.legitStrength * 5 * dt)) * pull, 0, 0.4)
	Look.regardSupp = (Look.regardSupp or Vector2.zero) + Vector2.new(yaw, pitch) * step
end

local recoilOld = {}
local function setRecoil(cut)
	if not okGuns or type(Data) ~= "table" or not setreadonly then return end
	for _, stats in pairs(Data) do
		local recoil = type(stats) == "table" and type(stats.Recoil) == "table" and stats.Recoil
		if recoil and type(recoil.Up) == "number" then
			local old = recoilOld[recoil]
			local frozen = table.isfrozen(recoil)
			if frozen then setreadonly(recoil, false) end
			if cut then
				if not old then
					old = { Up = recoil.Up, Side = recoil.Side }
					recoilOld[recoil] = old
				end
				recoil.Up = old.Up * cut
				if type(old.Side) == "number" then recoil.Side = old.Side * cut end
			elseif old then
				recoil.Up, recoil.Side = old.Up, old.Side
				recoilOld[recoil] = nil
			end
			if frozen then setreadonly(recoil, true) end
		end
	end
end
S.applyRecoil = function()
	local cut = cfg.recoilControl and math.clamp(1 - cfg.recoilAmount / 100, 0, 1) or nil
	if cut ~= S.recoilCut then
		local ok, err = pcall(setRecoil, cut)
		if ok then S.recoilCut = cut else S.lastError = tostring(err) end
	end
end

local function triggerTarget()
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LP.Character, cam, workspace:FindFirstChild("FX") }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * cfg.aimRange, params)
	if not hit then return end
	for _, model in ipairs(aimTargets()) do
		if hit.Instance:IsDescendantOf(model) then
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and not model:GetAttribute("InSafeZone") then return model end
			return
		end
	end
end

local function triggerLoop()
	local seen, seenAt, nextShot = nil, 0, 0
	while alive() do
		local armed = cfg.trigger and ready and mouse1press and heldModel() and not Look.curseurLibre and not LP.Character:GetAttribute("InSafeZone")
			and (not cfg.triggerAimOnly or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2))
			and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
		local ok, model = false, nil
		if armed then ok, model = pcall(triggerTarget) end
		model = ok and model or nil
		if model ~= seen then
			seen, seenAt = model, os.clock() + (cfg.triggerDelay + math.random(0, 45)) / 1000
		end
		if model and os.clock() >= seenAt and os.clock() >= nextShot then
			mouse1press()
			task.wait(0.03 + math.random() * 0.04)
			mouse1release()
			nextShot = os.clock() + 0.09 + math.random() * 0.08
		end
		task.wait()
	end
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
		ok, err = pcall(legitStep, dt)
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
	for _, pic in ipairs({ { "foto1", 260 }, { "foto2", 260 }, { "foto3", 260 } }) do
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

local legitTab = win:Tab({ name = "Legit", icon = "lucide:shield-check" })
local la = legitTab:Section({ name = "Asistencia de Apuntado", side = "left" })
la:Toggle({ name = "Asistencia de Apuntado", default = cfg.legitAssist, Callback = setCfg("legitAssist") })
la:Slider({ name = "Fuerza", min = 1, max = 10, default = cfg.legitStrength, decimals = 0, Callback = setCfg("legitStrength") })
la:Slider({ name = "Radio", min = 20, max = 200, default = cfg.legitFov, decimals = 0, Callback = setCfg("legitFov") })
la:Dropdown({ name = "Parte del Cuerpo", items = { "Torso", "Cabeza" }, default = cfg.legitPart, Callback = setCfg("legitPart") })
la:Toggle({ name = "Solo al Mover el Ratón", default = cfg.legitMouseOnly, Callback = setCfg("legitMouseOnly") })
la:Label({ name = "Ayuda suave mientras apuntas o disparas, como en consola. No funciona con el Aimbot activado." })
local lr = legitTab:Section({ name = "Control de Retroceso", side = "left" })
lr:Toggle({ name = "Control de Retroceso", default = cfg.recoilControl, Callback = setCfg("recoilControl") })
lr:Slider({ name = "Reducción (%)", min = 10, max = 100, default = cfg.recoilAmount, decimals = 0, Callback = setCfg("recoilAmount") })
lr:Label({ name = "100% es sin retroceso. Entre 40% y 70% parece un buen control de spray." })
local lt = legitTab:Section({ name = "Triggerbot", side = "right" })
lt:Toggle({ name = "Triggerbot", default = cfg.trigger, Callback = setCfg("trigger") })
lt:Slider({ name = "Retraso (ms)", min = 30, max = 300, default = cfg.triggerDelay, decimals = 0, Callback = setCfg("triggerDelay") })
lt:Toggle({ name = "Solo Apuntando", default = cfg.triggerAimOnly, Callback = setCfg("triggerAimOnly") })
lt:Label({ name = "Dispara solo cuando la mira ya está sobre un enemigo, con un retraso humano." })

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

local fxLabels = { KillFX = "Efecto al Matar", HeadshotFX = "Efecto de Headshot", KillMsg = "Pantalla de Kill", Tracer = "Trazadora", Sky = "Cielo", Eyes = "Ojos" }
if okCrates and type(Cosmetics.categories) == "table" and type(Cosmetics.objets) == "table" then
	local fs = skinTab:Section({ name = "Efectos", side = "left" })
	for _, cat in ipairs(Cosmetics.categories) do
		local names, ids, current = { NO_GUN }, {}, NO_GUN
		for _, effect in ipairs(Cosmetics.objets[cat.id] or {}) do
			if type(effect) == "table" and effect.id then
				local name = tostring(effect.name or effect.id)
				if ids[name] then name = name .. " (" .. effect.id .. ")" end
				ids[name] = effect.id
				table.insert(names, name)
				if effect.id == cfg.fx[cat.id] then current = name end
			end
		end
		if #names > 1 then
			fs:Dropdown({ name = fxLabels[cat.id] or tostring(cat.name or cat.id), items = names, default = current, NoSave = true, Callback = function(v)
				cfg.fx[cat.id] = ids[v]
				refreshFx()
				local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
				if cat.id == "KillFX" and ids[v] and root and firesignal and KillRemote then
					pcall(firesignal, KillRemote.OnClientEvent, ids[v], root.Position + root.CFrame.LookVector * 8, LP.UserId)
				end
			end })
		end
	end
	fs:Label({ name = "Efectos de kill, headshot, pantalla de kill, trazadora, cielo y ojos. Solo los ves tú. El efecto de kill se ve delante de ti al elegirlo." })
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

local es = skinTab:Section({ name = "Usuarios de Eze Hub", side = "right" })
es:Toggle({ name = "Compartir Skins", default = cfg.shareSkins, Callback = function(v)
	cfg.shareSkins = v
	task.spawn(pcall, syncCards)
end })
es:Label({ name = "Ves las skins de otros usuarios de Eze Hub en tu servidor y ellos ven las tuyas. Solo funciona entre usuarios con esto activado." })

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

local nameSaved, nameConns = {}, {}
local function hideName(label)
	if not (label:IsA("TextLabel") or label:IsA("TextButton")) then return end
	for _, name in ipairs({ LP.Name, LP.DisplayName }) do
		if label.Text:find(name, 1, true) then
			if nameSaved[label] == nil then nameSaved[label] = label.Text end
			label.Text = label.Text:gsub(name:gsub("%p", "%%%0"), "Eze Hub")
		end
	end
end

local function watchLabel(label)
	if not (label:IsA("TextLabel") or label:IsA("TextButton")) then return end
	hideName(label)
	table.insert(nameConns, label:GetPropertyChangedSignal("Text"):Connect(function() hideName(label) end))
end

local function applyStreamer()
	if cfg.streamer then
		if #nameConns == 0 then
			for _, label in ipairs(LP.PlayerGui:GetDescendants()) do watchLabel(label) end
			table.insert(nameConns, LP.PlayerGui.DescendantAdded:Connect(watchLabel))
		end
		local char = LP.Character
		for _, gui in ipairs(char and char:GetDescendants() or {}) do
			if gui:IsA("BillboardGui") and gui.Enabled then
				nameSaved[gui] = true
				gui.Enabled = false
			end
		end
	elseif #nameConns > 0 or next(nameSaved) then
		for _, conn in ipairs(nameConns) do conn:Disconnect() end
		table.clear(nameConns)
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

function S.extras()
	pcall(applyMovement)
	pcall(updateEsp)
	pcall(applyStreamer)
end

local vs = miscTab:Section({ name = "Visuales", side = "left" })
vs:Toggle({ name = "ESP", default = cfg.esp, Callback = function(v) cfg.esp = v S.extras() end })
vs:Toggle({ name = "ESP en Bots", default = cfg.espBots, Callback = function(v) cfg.espBots = v S.extras() end })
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
	for _, st in pairs(others) do pcall(undressOther, st) end
	table.clear(others)
	if S.sentKey and S.sentKey ~= "" then task.spawn(pcall, call, "DELETE", "/" .. LP.UserId) end
	pcall(takeOff)
	pcall(dropLook)
	pcall(setSounds, nil, nil)
	save()
	if G.EzeGW == S then G.EzeGW = nil end
	cfg = table.clone(cfg)
	cfg.enabled = false
	cfg.fx = {}
	pcall(refreshFx)
	cfg.tracer = ""
	pcall(refreshTracer)
	cfg.noSlideCooldown = false
	pcall(applySlide)
	cfg.infStamina, cfg.noJumpDelay, cfg.esp, cfg.streamer = false, false, false, false
	pcall(S.extras)
	pcall(function() espFolder:Destroy() end)
	safeMenus()
	for _, conn in ipairs(S.conns) do conn:Disconnect() end
	pcall(function() RunService:UnbindFromRenderStep("EzeGWAim") end)
	if S.spreadOff and okAim then Look.HipSpreadMul = 1 end
	pcall(setRecoil, nil)
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	for model in pairs(table.clone(S.painted)) do pcall(restore, model) end
	restoreIdentity()
	pcall(function() Library:Unload() end)
end

task.spawn(triggerLoop)

task.spawn(function()
	while alive() do
		pcall(syncCards)
		task.wait(5)
	end
end)

task.spawn(function()
	local tick = 0
	while alive() do
		safeRefresh()
		pcall(S.applyRecoil)
		if S.extras then S.extras() end
		tick += 1
		if tick % 10 == 0 then
			safeOutfit()
			if okOutfits then pcall(dressOthers) end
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
