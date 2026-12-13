local VERSION = "1.4.0"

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
local REAL = "Skin Original"
local OWN_MODEL = "Modelo Original"

local cfg = { enabled = false, effects = false, skins = {}, models = {}, fx = {},
	aim = false, aimPlayers = true, aimBots = true, aimKey = "Clic Derecho", aimPart = "Cabeza", aimFov = 120, aimSmooth = 5, aimRange = 600, wallCheck = true, showFov = true }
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
local Visuals = RS:WaitForChild("WeaponVisuals", 60)
local loaded, Mods, Data, Shown = pcall(function()
	return require(Weapons:WaitForChild("CatalogueMods", 30)), require(Weapons:WaitForChild("WeaponData", 30)), require(Weapons:WaitForChild("RegistreVisuels", 30))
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
local canUnlock = okCrates and getgc and debug.getupvalues and debug.setupvalue and true or false

local function hasVisual(id)
	local visual = Visuals and Visuals:FindFirstChild(id)
	return visual and visual.PrimaryPart and visual or nil
end

local function catalog(source, label)
	local rows, names, ids, byId = {}, {}, {}, {}
	for id, info in pairs(source) do
		local text, order = label(id, info)
		if text then table.insert(rows, { id = id, text = text, order = order or 0 }) end
	end
	table.sort(rows, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.text:lower() < b.text:lower()
	end)
	for _, row in ipairs(rows) do
		local text = ids[row.text] and (row.text .. " [" .. row.id .. "]") or row.text
		table.insert(names, text)
		ids[text], byId[row.id] = row.id, text
	end
	return { names = names, ids = ids, byId = byId }
end

local camos = catalog(ready and Mods.camos or {}, function(id, info)
	local tags = {}
	if info.Rarity and not info.Uni then table.insert(tags, (info.Rarity:gsub("^%l", string.upper))) end
	if info.Animated then table.insert(tags, "Animated") end
	local text = tostring(info.name or id)
	return #tags > 0 and text .. " (" .. table.concat(tags, ", ") .. ")" or text, info.Order
end)
local guns = catalog(ready and Data or {}, function(id, info)
	return type(info) == "table" and hasVisual(id) and tostring(info.Name or id) or nil
end)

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

local function dropSwap(entry)
	if entry.swap then entry.swap:Destroy() end
	for item, transparency in pairs(entry.hidden or {}) do item.Transparency = transparency end
	entry.swap, entry.hidden = nil, nil
end

local function addSwap(entry, model, gun, skin)
	local root = model.PrimaryPart
	local hidden = {}
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("BasePart") or item:IsA("Decal") then hidden[item] = item.Transparency end
	end
	local swap = hasVisual(gun):Clone()
	Mods.appliquer(swap, gun, { Skin = skin })
	for _, item in ipairs(swap:GetDescendants()) do
		if item:IsA("JointInstance") or item:IsA("WeldConstraint") then item:Destroy() end
	end
	local offset = root.CFrame * swap.PrimaryPart.CFrame:Inverse()
	for _, part in ipairs(swap:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CFrame = offset * part.CFrame
			part.Anchored, part.Massless = false, true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, part
			weld.Parent = part
		end
	end
	entry.swap, entry.hidden = swap, hidden
	for item in pairs(hidden) do item.Transparency = 1 end
	swap.Name = "Swap"
	swap.Parent = model
end

local function restore(model)
	local entry = S.painted[model]
	S.painted[model] = nil
	if not entry or not model.Parent then return end
	dropSwap(entry)
	if entry.skin then paint(model, entry.real) end
end

local function refresh()
	for model in pairs(S.painted) do
		if not model.Parent then S.painted[model] = nil end
	end
	local model = heldModel()
	if not model then return end
	local weapon = model.Name
	local skin = cfg.enabled and Mods.camos[cfg.skins[weapon]] and cfg.skins[weapon] or nil
	local gun = cfg.enabled and cfg.models[weapon] or nil
	if gun == weapon or gun and not hasVisual(gun) then gun = nil end

	local entry = S.painted[model]
	local key = tostring(skin) .. "|" .. tostring(gun)
	if entry and entry.key ~= key then
		restore(model)
		entry = nil
	end
	if not entry and (skin or gun) then
		entry = { key = key, skin = not gun and skin or nil, real = realMods(weapon) }
		S.painted[model] = entry
		if gun then
			addSwap(entry, model, gun, skin)
		else
			local mods = table.clone(entry.real)
			mods.Skin = skin
			paint(model, mods)
		end
	end
	if entry and entry.swap then
		local body
		for item in pairs(entry.hidden) do
			if item:IsA("BasePart") and item ~= model.PrimaryPart then body = item break end
		end
		local fade = body and body.LocalTransparencyModifier or 0
		for _, part in ipairs(entry.swap:GetDescendants()) do
			if part:IsA("BasePart") and part.LocalTransparencyModifier ~= fade then part.LocalTransparencyModifier = fade end
		end
	end
end

local function safeRefresh()
	if not ready then return end
	local ok, err = pcall(refresh)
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
	local result = Remotes.GetMods:InvokeServer()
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
		local result = Remotes.SetMods:InvokeServer(weapon, send)
		if type(result) ~= "table" then return result end
		real = result
	end
	S.realMods[weapon] = real
	if S.syncUi then task.spawn(S.syncUi) end
	return withSkin(weapon, real)
end
local gunRemotes = setmetatable({ GetMods = getMods, SetMods = setMods }, { __index = function(_, key) return Remotes[key] end })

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
		local want = cfg.effects and cfg.fx[cat.id] or nil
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
	if cfg.effects and not LP:GetAttribute("PassYeuxTueur") then
		S.fakePass = true
		LP:SetAttribute("PassYeuxTueur", true)
	elseif not cfg.effects and S.fakePass then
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
	local result = Remotes.Cosmetics:InvokeServer(action, cat, id, ...)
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

local function lockCamos()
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
	local gunScript = armory and armory:FindFirstChild("ArmurerieClient", true)
	if cfg.enabled and gunScript and S.gunScript ~= gunScript then
		lockCamos()
		if swapRemote(gunScript, Remotes, gunRemotes, "ArmurerieClient") > 0 then
			S.gunScript = gunScript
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
	if cfg.effects and fxScript and S.fxScript ~= fxScript then
		unswap("GWEffets")
		if swapRemote(fxScript, Remotes.Cosmetics, effectRemote, "GWEffets") > 0 then S.fxScript = fxScript end
	elseif not cfg.effects and S.fxScript then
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

if canUnlock and firesignal then
	table.insert(S.conns, Remotes.Hit.OnClientEvent:Connect(function(hit)
		local effect = cfg.effects and cfg.fx.KillFX
		if effect and type(hit) == "table" and hit.Killed and typeof(hit.HitPos) == "Vector3" then
			pcall(firesignal, Remotes.KillFX.OnClientEvent, effect, hit.HitPos, LP.UserId)
		end
	end))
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

local held = ready and heldModel()
local picked = held and guns.byId[held.Name] and held.Name or nil
local camoItems, modelItems = { REAL }, { OWN_MODEL }
table.move(camos.names, 1, #camos.names, 2, camoItems)
table.move(guns.names, 1, #guns.names, 2, modelItems)
local function camoText() return camos.byId[cfg.skins[picked]] or REAL end
local function modelText() return guns.byId[cfg.models[picked]] or OWN_MODEL end

local win = Library:window({ name = "Eze Hub" })
local okAim, Look, Sight, Crew = pcall(function()
	return require(Weapons:WaitForChild("EtatLocal", 30)), require(Weapons:WaitForChild("LigneTir", 30)), require(RS:WaitForChild("EquipesPartage", 30))
end)
restoreIdentity()
if not alive() then return end
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local function aimHeld()
	if cfg.aimKey == "Siempre" then return true end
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
	if not visible or gap > cfg.aimFov then return nil end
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
		fovCircle.Radius = cfg.aimFov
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

if okAim and type(Look) == "table" and type(Crew.memeEquipe) == "function" and type(Sight.MurEntre) == "function" then
	RunService:BindToRenderStep("EzeGWAim", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local ok, err = pcall(aimStep, dt)
		if not ok then S.lastError = tostring(err) end
	end)
end

local aimTab = win:Tab({ name = "Aimbot", icon = "lucide:crosshair" })
local function banner(tab)
	local sec = tab:Section({ name = "Dedicatoria", side = "left" })
	for _, row in ipairs({ { "TODO ESTO HECHO PARA DANIEL ROTAR", 24 }, { "LO CREÓ CRISTOPHER PA QUE SE LO DIGAS A TU AMIGO EL MIERDAS PAYO SKIBIDI TOILET", 18 } }) do
		local line = sec:Label({ name = row[1] }).instance
		line.FontFace = Font.fromEnum(Enum.Font.GothamBlack)
		line.TextSize = row[2]
		line.TextColor3 = Color3.new(1, 1, 1)
	end
end
banner(aimTab)

local ab = aimTab:Section({ name = "Aimbot", side = "left" })
local function setCfg(key) return function(v) cfg[key] = v S.target = nil end end
ab:Toggle({ name = "Aimbot", default = cfg.aim, Callback = setCfg("aim") })
ab:Toggle({ name = "Apuntar a Jugadores", default = cfg.aimPlayers, Callback = setCfg("aimPlayers") })
ab:Toggle({ name = "Apuntar a Bots", default = cfg.aimBots, Callback = setCfg("aimBots") })
ab:Dropdown({ name = "Tecla de Apuntado", items = { "Clic Derecho", "Clic Izquierdo", "Siempre" }, default = cfg.aimKey, Callback = setCfg("aimKey") })
ab:Dropdown({ name = "Parte del Cuerpo", items = { "Cabeza", "Torso" }, default = cfg.aimPart, Callback = setCfg("aimPart") })
local at = aimTab:Section({ name = "Ajustes", side = "right" })
at:Slider({ name = "Radio del FOV", min = 20, max = 500, default = cfg.aimFov, decimals = 0, Callback = setCfg("aimFov") })
at:Slider({ name = "Suavidad", min = 1, max = 20, default = cfg.aimSmooth, decimals = 0, Callback = setCfg("aimSmooth") })
at:Slider({ name = "Distancia Máxima", min = 50, max = 2000, default = cfg.aimRange, decimals = 0, Callback = setCfg("aimRange") })
at:Toggle({ name = "Ignorar Detrás de Paredes", default = cfg.wallCheck, Callback = setCfg("wallCheck") })
at:Toggle({ name = "Mostrar Círculo FOV", default = cfg.showFov, Callback = setCfg("showFov") })
at:Label({ name = "No apunta a tus compañeros de guild ni a nadie en zona segura." })

local skinTab = win:Tab({ name = "Skins", icon = "lucide:palette" })
local sk = skinTab:Section({ name = "Cambiador de Skins", side = "left" })
sk:Toggle({ name = "Cambiador de Skins", default = cfg.enabled, Callback = function(v) cfg.enabled = v safeRefresh() end })

local camoDrop, modelDrop
local function gunText() return "Arma en la mano: " .. (guns.byId[picked] or "ninguna") end
local gunLabel = sk:Label({ name = gunText() })
camoDrop = sk:Dropdown({ name = "Camuflaje", items = camoItems, default = camoText(), NoSave = true, Callback = function(v)
	if picked then cfg.skins[picked] = camos.ids[v] end
	safeRefresh()
end })
modelDrop = sk:Dropdown({ name = "Modelo Legendario", items = modelItems, default = modelText(), NoSave = true, Callback = function(v)
	if picked then cfg.models[picked] = guns.ids[v] end
	safeRefresh()
end })

S.syncUi = function()
	if picked and camoDrop:get_value() ~= camoText() then camoDrop:set(camoText()) end
	if picked and modelDrop:get_value() ~= modelText() then modelDrop:set(modelText()) end
end

local function followGun()
	local model = ready and heldModel()
	if not model or model.Name == picked or not guns.byId[model.Name] then return end
	picked = model.Name
	gunLabel.set(gunText())
	S.syncUi()
end

local ef = skinTab:Section({ name = "Efectos", side = "left" })
ef:Toggle({ name = "Desbloquear Todos los Efectos", default = cfg.effects, Callback = function(v) cfg.effects = v safeMenus() end })
ef:Button({ name = "Restablecer Efectos", Callback = function() table.clear(cfg.fx) safeMenus() end })
ef:Label({ name = "Abre el menú de Efectos del juego y equipa lo que quieras: efectos de kill, trazadoras, cielo, impactos y ojos. Cierra y abre el menú después de activarlo." })
ef:Label({ name = "Los efectos de pago solo los ves tú. Los que el juego da gratis se equipan de verdad y los ve todo el mundo. La pantalla de kill la ve el jugador que matas, así que una de pago no hace nada." })

local rs = skinTab:Section({ name = "Restablecer", side = "right" })
rs:Button({ name = "Restablecer Esta Arma", Callback = function()
	camoDrop:set(REAL)
	modelDrop:set(OWN_MODEL)
end })
rs:Button({ name = "Restablecer Todas las Armas", Callback = function()
	table.clear(cfg.skins)
	table.clear(cfg.models)
	camoDrop:set(REAL)
	modelDrop:set(OWN_MODEL)
end })
rs:Label({ name = "También desbloquea todos los camuflajes en el banco de armas del juego. Solo los ves tú y los bloqueados nunca se envían al servidor. Se guardan por arma." })
rs:Label({ name = "El modelo legendario solo cambia el aspecto. El daño, el retroceso y la munición son los de tu arma real, y el cargador no se mueve al recargar." })
if not ready then
	rs:Label({ name = "El juego cambió sus archivos de skins, así que el cambiador está apagado hasta que se actualice el hub." })
end

local miscTab = win:Tab({ name = "Otros", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Cerrar Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - Control Derecho abre y cierra el menú." })

function S.Unload()
	save()
	if G.EzeGW == S then G.EzeGW = nil end
	cfg = table.clone(cfg)
	cfg.enabled, cfg.effects = false, false
	safeMenus()
	for _, conn in ipairs(S.conns) do conn:Disconnect() end
	pcall(function() RunService:UnbindFromRenderStep("EzeGWAim") end)
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	for model in pairs(table.clone(S.painted)) do pcall(restore, model) end
	restoreIdentity()
	pcall(function() Library:Unload() end)
end

task.spawn(function()
	local tick = 0
	while alive() do
		pcall(followGun)
		safeRefresh()
		tick += 1
		if tick % 10 == 0 then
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
