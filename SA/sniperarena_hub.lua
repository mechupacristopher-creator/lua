local VERSION = "1.0.6"
local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"

local G = getgenv()
local TOKEN = {}
G.EzeSAToken = TOKEN
if G.EzeSA and G.EzeSA.Unload then pcall(G.EzeSA.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = game:GetService("Players").LocalPlayer

local Remote = RS:WaitForChild("Remote", 60)
local Client = RS:WaitForChild("Client", 60)
if not Remote or not Client then return end
local WeaponConfig = require(RS:WaitForChild("Config"):WaitForChild("WeaponConfig"))
local WeaponService = require(Remote:WaitForChild("WeaponService"))
local BackpackService = require(Remote:WaitForChild("BackpackService"))
local ResultUtils = require(RS:WaitForChild("Util"):WaitForChild("ResultUtils"))
local KilledUnlock = require(RS.Config:WaitForChild("Config")).Weapon.KilledUnlock or {}
local CombatService = require(Remote:WaitForChild("CombatService"))
local EntityService = require(Remote:WaitForChild("EntityService"))
local waited = 0
while not WeaponService.Inited and waited < 60 do waited += task.wait(0.25) end
local Controllers = require(Client:WaitForChild("WeaponController"))
local AttrService = require(Remote:WaitForChild("AttrService"))
local WeaponGui = require(Client:WaitForChild("GuiFormatter"):WaitForChild("Weapon"))
local ClientMelee = require(Client:WaitForChild("CombatController"):WaitForChild("ClientWeapon"):WaitForChild("ClientMelee"))
if setthreadidentity then setthreadidentity(8) end
if G.EzeSAToken ~= TOKEN then return end

local CFG_FILE = "sniperarena_hub_cfg.json"
local cfg = { enabled = false, anyGun = true, guns = {}, lastGun = "", knife = "", glove = "" }
if isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then
		for k, v in pairs(saved) do
			if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end

local S = { cfg = cfg, conns = {}, saved = setmetatable({}, { __mode = "k" }), bad = {}, picks = {} }
G.EzeSA = S
local function alive() return G.EzeSA == S end

local OFF = "Ninguna"
local TYPES = { Sniper = "guns", Melee = "knives", Glove = "gloves" }
local SPECIAL = { BaseGunSniper = "Armas especiales", BaseMelee = "Cuchillos especiales" }
local groups = { guns = {}, knives = {}, gloves = {} }
local total = 0
for key, w in WeaponConfig do
	local group = groups[TYPES[w.WeaponType]]
	if group and w.Family then
		local fam = group[w.Family]
		if not fam then
			fam = { names = {}, byLabel = {}, byKey = {} }
			group[w.Family] = fam
		end
		local text = type(w.SubDisplay) == "string" and w.SubDisplay or type(w.Display) == "string" and w.Display or key
		local rarity = w.SecondaryRarity
		if rarity and rarity ~= w.Rarity then text = text .. " (" .. tostring(rarity) .. ")" end
		if fam.byLabel[text] then text = text .. " - " .. key end
		fam.byLabel[text] = key
		fam.byKey[key] = text
		table.insert(fam.names, text)
		total += 1
	end
end
for _, group in pairs(groups) do
	for _, fam in pairs(group) do
		table.sort(fam.names)
		table.insert(fam.names, 1, OFF)
	end
end

local function pickFor(weapon)
	if not cfg.enabled or not alive() then return end
	local real = weapon.Name and WeaponConfig[weapon.Name]
	if not real then return end
	local name
	if real.WeaponType == "Sniper" then
		name = cfg.anyGun and cfg.lastGun ~= "" and cfg.lastGun or cfg.guns[real.Family]
	elseif real.WeaponType == "Melee" then
		name = cfg.knife
	elseif real.WeaponType == "Glove" then
		name = cfg.glove
	end
	local skin = name and WeaponConfig[name]
	if not skin or skin.WeaponType ~= real.WeaponType or S.bad[name] then return end
	return name, skin, real
end

local LOOK = { "WearFactor", "Seed", "CustomModel", "SkinIndex", "Wrap", "Skin", "MuzzleFlashColor", "TrailColor" }
local function restore(weapon)
	local old = S.saved[weapon]
	if not old then return end
	for _, field in LOOK do weapon[field] = old[field] end
	S.saved[weapon] = nil
end

local function skinConfig(skin, real)
	local a, b = skin.MeleeSeq, real.MeleeSeq
	if type(a) ~= "table" or type(b) ~= "table" then return skin end
	local seq
	for i in pairs(b) do
		if a[i] == nil then
			seq = seq or table.clone(a)
			seq[i] = a[1]
		end
	end
	return seq and setmetatable({ MeleeSeq = seq }, { __index = skin }) or skin
end

local origCreate = Controllers.Create
local function create(entity, weapon)
	if entity ~= EntityService.LocalEntity or type(weapon) ~= "table" or weapon.Weapons then
		return origCreate(entity, weapon)
	end
	restore(weapon)
	local name, skin, real = pickFor(weapon)
	if not name then return origCreate(entity, weapon) end
	local old = {}
	for _, field in LOOK do old[field] = weapon[field] end
	S.saved[weapon] = old
	for _, field in LOOK do weapon[field] = nil end
	if not skin.Unwearable then weapon.WearFactor = 0.01 end
	weapon.Seed = 0.5
	local realName, realConfig = weapon.Name, weapon.Config
	weapon.Name, weapon.Config = name, skinConfig(skin, real)
	local ok, result = pcall(origCreate, entity, weapon)
	weapon.Name, weapon.Config = realName, realConfig
	if ok then return result end
	S.bad[name] = tostring(result)
	restore(weapon)
	if weapon.Controller then
		pcall(weapon.Controller.Destroy, weapon.Controller)
		weapon.Controller = nil
	end
	return origCreate(entity, weapon)
end
Controllers.Create = create

local function rebuild(weapon)
	local entity = EntityService.LocalEntity
	if not entity then return end
	restore(weapon)
	if weapon.Controller then
		pcall(weapon.Controller.Destroy, weapon.Controller)
		weapon.Controller = nil
	end
	local ok, err = pcall(Controllers.Create, entity, weapon)
	if not ok then S.lastError = tostring(err) end
end

local function syncGlove()
	local entity = EntityService.LocalEntity
	local box = entity and CombatService.GetCombatDataContainer(entity)
	if not box then return end
	local mine = box.ClientWeapons.Glove
	local want = cfg.enabled and alive() and cfg.glove ~= "" and not box.ServerWeapons.Glove and next(box.ServerWeapons) ~= nil and WeaponConfig[cfg.glove]
	if mine and not mine.EzeSkin then return end
	if want and not mine then
		mine = { Name = cfg.glove, Config = want, Slot = "Glove", Holder = LP, HolderEntity = entity, Components = {}, CustomData = {}, _Container = box, _AttrSet = AttrService.AttrSet:new(), _ClientCreate = true, EzeSkin = true }
		setmetatable(mine, ClientMelee)
		mine:OnCreated()
		box.ClientWeapons.Glove = mine
		box.Weapons.Glove = mine
		rebuild(mine)
	elseif mine and not want then
		if mine.Controller then pcall(mine.Controller.Destroy, mine.Controller) end
		box.ClientWeapons.Glove = nil
		if box.Weapons.Glove == mine then box.Weapons.Glove = box.ServerWeapons.Glove end
	end
end

local CORNER = "Hud.Game.Started.InGame.Padded.RightBottom."
local LOBBY = "Hud.Waiting.Bottom.Play.Default.Weapon."
local origApplyImage, origApplyName = WeaponGui.ApplyImage, WeaponGui.ApplyDisplayName
local function hudSkin(source, gui)
	if not source:find(CORNER, 1, true) and not source:find(LOBBY, 1, true) then return end
	local path = gui:GetFullName()
	local weapon = CombatService.GetWeapon(path:find(".Primary.", 1, true) and "Primary" or "Secondary")
	if weapon then return pickFor(weapon) end
end
local function applyImage(gui, name, ...)
	local ok, pick, skin = pcall(hudSkin, debug.info(2, "s"), gui)
	if ok and pick then name = skin.Image and pick or skin.Family and WeaponConfig[skin.Family] and skin.Family or pick end
	return origApplyImage(gui, name, ...)
end
local function paintName(gui, rarity)
	local slot = gui.Parent and gui.Parent.Parent
	local source = slot and slot:FindFirstChild("LocalScript")
	local color = source and source:FindFirstChild(rarity or "Common")
	local gradient = gui:FindFirstChildOfClass("UIGradient")
	if color and gradient then gradient.Color = color.Color end
end
local function applyName(gui, name, data, ...)
	local ok, pick, skin = pcall(hudSkin, debug.info(2, "s"), gui)
	if not ok or not pick then return origApplyName(gui, name, data, ...) end
	task.defer(function()
		if pickFor(CombatService.GetWeapon(gui:GetFullName():find(".Primary.", 1, true) and "Primary" or "Secondary") or {}) == pick then pcall(paintName, gui, skin.Rarity) end
	end)
	return origApplyName(gui, pick, nil, ...)
end
WeaponGui.ApplyImage = applyImage
WeaponGui.ApplyDisplayName = applyName

local function find(path)
	local node = LP:FindFirstChildOfClass("PlayerGui")
	for part in path:gmatch("[^.]+") do
		node = node and node:FindFirstChild(part)
	end
	return node
end
local function updateHud()
	for _, slot in { "Primary", "Secondary" } do
		local weapon = CombatService.GetWeapon(slot)
		if weapon then
			local pick, skin = pickFor(weapon)
			skin = skin or WeaponConfig[weapon.Name]
			local picture = skin.Image and (pick or weapon.Name) or skin.Family
			for _, path in { CORNER .. slot .. ".WeaponIcon.ImageLabel", LOBBY .. slot .. ".ImageLabel" } do
				local image = find(path)
				if image then origApplyImage(image, picture) end
			end
			local text = find(CORNER .. slot .. ".WeaponIcon.TextLabel")
			if text then
				origApplyName(text, pick or weapon.Name, not pick and weapon or nil)
				paintName(text, skin.Rarity)
			end
		end
	end
end

local function refresh()
	syncGlove()
	for _, weapon in pairs(CombatService.GetWeapons() or {}) do
		local real = WeaponConfig[weapon.Name]
		if real and TYPES[real.WeaponType] and not weapon.Weapons then
			local want = pickFor(weapon) or weapon.Name
			local shown = weapon.Controller and weapon.Controller.Name
			if shown ~= want and (shown or want ~= weapon.Name) then rebuild(weapon) end
		end
	end
	pcall(updateHud)
end
local pending = false
local function queueRefresh()
	if pending then return end
	pending = true
	task.defer(function()
		pending = false
		if alive() then refresh() end
	end)
end

local loaded = {}
local function preload(name)
	local w = WeaponConfig[name]
	if not w or not TYPES[w.WeaponType] or loaded[name] then return end
	loaded[name] = true
	task.spawn(function()
		local load = w.WeaponType == "Glove" and Controllers.API.LoadAccessoryModel or Controllers.API.LoadWeaponModel
		local data = { Seed = 0.5, WearFactor = not w.Unwearable and 0.01 or nil }
		local models = {}
		for _, kind in { "FirstPerson", "ThirdPerson" } do
			local ok, model = pcall(load, name, kind, { Data = data })
			if ok and model then table.insert(models, model) end
		end
		pcall(function() game:GetService("ContentProvider"):PreloadAsync(models) end)
		for _, model in models do model:Destroy() end
	end)
end

local PREFIX = "eze:"
local MENU = ".TabFrames.Inventory."
local SLOT = { Sniper = "Primary", Melee = "Secondary", Glove = "Glove" }
local content, menuOn = {}, false
local badges = {}

local origGetContent, origKeysByFamily = WeaponService.GetContent, WeaponService.GetKeysByFamily
local origWeaponCount, origBaseNeeded = WeaponService.GetWeaponCount, WeaponService.IsBaseWeaponNeedly
local origTryEquip, origTryUnequip = BackpackService.TryEquip, BackpackService.TryUnequip

local function realView(key)
	local real = origGetContent()
	local data = real and real[key]
	if data and data.EquippedOn and badges[data.EquippedOn.Slot] then
		data = table.clone(data)
		data.EquippedOn = nil
	end
	return data
end
setmetatable(content, {
	__index = function(_, key) return realView(key) end,
	__iter = function(self)
		local real, inReal = origGetContent() or {}, true
		return function(_, key)
			if inReal then
				local k = next(real, key)
				if k ~= nil then return k, realView(k) end
				inReal, key = false, nil
			end
			return next(self, key)
		end
	end,
})
local function fromMenu(source, part)
	return menuOn and source:find(MENU, 1, true) ~= nil and (not part or source:find(part, 1, true) ~= nil)
end

local function getContent()
	if fromMenu(debug.info(2, "s")) then return content end
	return origGetContent()
end
local function getKeysByFamily(family)
	local keys = origKeysByFamily(family)
	if next(keys) == nil and fromMenu(debug.info(2, "s"), "Filter") then return { [PREFIX] = true } end
	return keys
end
local function getWeaponCount(name, permanent)
	local count = origWeaponCount(name, permanent)
	if count == 0 and menuOn then
		local source = debug.info(2, "s")
		if fromMenu(source, "Filter") or fromMenu(source, "Panel") then return 1 end
	end
	return count
end
local function baseNeeded(config, extra)
	if fromMenu(debug.info(2, "s")) then return false end
	return origBaseNeeded(config, extra)
end

local function menuShared()
	if S.shared then return S.shared end
	local node = LP:FindFirstChildOfClass("PlayerGui")
	for part in ("Hud.Waiting.Inventory.Inner.TabFrames.Inventory.Shared"):gmatch("[^.]+") do
		node = node and node:FindFirstChild(part)
	end
	if not node then return end
	if setthreadidentity then setthreadidentity(2) end
	local ok, shared = pcall(require, node)
	if setthreadidentity then setthreadidentity(8) end
	S.shared = ok and shared or nil
	return S.shared
end
local function watchMenu()
	local node = LP.PlayerGui:FindFirstChild("Hud")
	for part in ("Waiting.Inventory.Inner.TabFrames.Inventory.Inner.Left.Panel.ModuleScript"):gmatch("[^.]+") do
		node = node and node:FindFirstChild(part)
	end
	if not node or S.panel then return end
	if setthreadidentity then setthreadidentity(2) end
	local ok, panel = pcall(require, node)
	if setthreadidentity then setthreadidentity(8) end
	if not ok then return end
	S.panel = panel
	table.insert(S.conns, panel.Event.SelectChanged:Connect(function()
		if alive() and menuOn then pcall(preload, panel.CurrentWeapon) end
	end))
end
local function menuHandlers()
	local list, seen, found = {}, {}, {}
	local function walk(v, depth)
		if depth > 6 or seen[v] then return end
		seen[v] = true
		if type(v) == "function" then
			local source = debug.info(v, "s")
			if source:find(MENU, 1, true) then
				if source:find("InventoryItem.Weapon", 1, true) then
					found.items = v
				elseif source:find("Filter.ModuleScript", 1, true) and source:find(".List.", 1, true) then
					table.insert(list, v)
				end
			end
			return
		end
		for _, x in pairs(v) do
			if type(x) == "function" or type(x) == "table" then walk(x, depth + 1) end
		end
	end
	walk(WeaponService.LocalWeaponStore.Event.DataUpdated, 0)
	return found.items, list
end

local function activePick(kind)
	if kind == "Sniper" then
		if cfg.anyGun and cfg.lastGun ~= "" then return cfg.lastGun end
		local key = (BackpackService.GetBackpack(1) or {}).Primary
		local data = key and origGetContent()[key]
		local real = data and WeaponConfig[data.Name]
		return real and cfg.guns[real.Family] or ""
	end
	return kind == "Melee" and cfg.knife or cfg.glove
end
local function syncBadges()
	local shared = menuShared()
	local backpack = BackpackService.GetBackpack(1) or {}
	for kind, slot in pairs(SLOT) do
		local name = menuOn and activePick(kind) or ""
		local key = name ~= "" and PREFIX .. name or nil
		if key and not rawget(content, key) then key = nil end
		local old = badges[slot]
		badges[slot] = key
		for _, k in { old or false, key or false } do
			local data = k and rawget(content, k)
			if data then
				data.EquippedOn = k == key and { Id = 1, Slot = slot } or nil
				local item = shared and shared.GetItem("Weapon", k)
				if item then pcall(item.Update, item) end
			end
		end
		local real = backpack[slot]
		local item = real and shared and shared.GetItem("Weapon", real)
		if item then
			item.Data = realView(real) or item.Data
			pcall(item.Update, item)
		end
	end
end

local menuJob = 0
local function setMenu(on)
	if on == menuOn then return end
	menuJob += 1
	local job = menuJob
	local items, filters = menuHandlers()
	local shared = menuShared()
	local store = WeaponService.LocalWeaponStore
	local function send(batch)
		if items then
			local ok, err = pcall(items, store, { Content = batch })
			if not ok then S.menuError = tostring(err) end
		end
	end
	local all = {}
	if on then
		local owned = {}
		for _, data in pairs(origGetContent() or {}) do owned[data.Name] = true end
		local families = {}
		menuOn = true
		pcall(watchMenu)
		for key, w in WeaponConfig do
			if SLOT[w.WeaponType] and not owned[key] and not KilledUnlock[key] then
				all[PREFIX .. key] = { Name = key, CreateTime = 0, Seed = 0.5, WearFactor = not w.Unwearable and 0.01 or nil, StarterWeapon = true, Untradeable = true, Unsellable = true }
			end
			if SLOT[w.WeaponType] then
				for _, f in { w.Family or false, w.SecondaryFamily or false } do
					if f and not families[f] then families[f] = { Name = key } end
				end
			end
		end
		for key in pairs(KilledUnlock) do families["base" .. key] = { Name = key } end
		for key, data in pairs(all) do rawset(content, key, data) end
		for _, f in ipairs(filters) do
			local ok, err = pcall(f, store, { Add = families })
			if not ok then S.menuError = tostring(err) end
		end
	else
		menuOn = false
		for key, data in pairs(content) do all[key] = data end
		table.clear(content)
	end
	local batch, n = {}, 0
	for key, data in pairs(all) do
		batch[key] = data
		n += 1
		if n % 60 == 0 then
			send(batch)
			if on and shared then
				for k in pairs(batch) do
					local item = shared.GetItem("Weapon", k)
					if item and item.New then pcall(item.SetTip, item) end
				end
			end
			batch = {}
			if alive() then task.wait() end
			if job ~= menuJob then return end
		end
	end
	send(batch)
	if on and shared then
		for k in pairs(batch) do
			local item = shared.GetItem("Weapon", k)
			if item and item.New then pcall(item.SetTip, item) end
		end
	end
	if shared then shared.RequestSort = true end
	syncBadges()
end

local setPick
local function tryEquip(id, slot, key, opts)
	if type(key) == "string" and key:sub(1, #PREFIX) == PREFIX then
		local name = key:sub(#PREFIX + 1)
		local w = WeaponConfig[name]
		if not w then return end
		setPick(w.WeaponType, w.Family, name)
		return ResultUtils.success()
	end
	if not badges[slot] then return origTryEquip(id, slot, key, opts) end
	local data = origGetContent()[key]
	local w = data and WeaponConfig[data.Name]
	local result
	if (BackpackService.GetBackpack(id) or {})[slot] == key then
		result = ResultUtils.success()
	else
		result = origTryEquip(id, slot, key, opts)
	end
	if w and result and result.Success then setPick(w.WeaponType, w.Family, "") end
	return result
end
local function tryUnequip(id, slot, opts)
	if slot == "Glove" and badges.Glove then
		setPick("Glove", "Glove", "")
		return ResultUtils.success()
	end
	return origTryUnequip(id, slot, opts)
end
WeaponService.GetContent = getContent
WeaponService.GetKeysByFamily = getKeysByFamily
WeaponService.GetWeaponCount = getWeaponCount
WeaponService.IsBaseWeaponNeedly = baseNeeded
BackpackService.TryEquip = tryEquip
BackpackService.TryUnequip = tryUnequip

local ready = false
local function show(family, key)
	local drop = S.picks[family]
	if not drop then return end
	local fam = groups.guns[family] or groups.knives[family] or groups.gloves[family]
	task.spawn(function()
		if setthreadidentity then setthreadidentity(8) end
		local was = ready
		ready = false
		pcall(drop.set, drop, fam.byKey[key or ""] or OFF)
		ready = was
	end)
end
function setPick(kind, family, key)
	if kind == "Sniper" then
		local old = cfg.guns[family]
		cfg.guns[family] = key ~= "" and key or nil
		if key ~= "" then
			cfg.lastGun = key
		else
			if cfg.lastGun ~= old then
				for f, k in pairs(cfg.guns) do
					if k == cfg.lastGun then cfg.guns[f] = nil show(f) end
				end
			end
			cfg.lastGun = ""
		end
	elseif kind == "Melee" then
		local old = WeaponConfig[cfg.knife]
		cfg.knife = key
		if old and old.Family ~= family then show(old.Family) end
	else
		cfg.glove = key
	end
	queueRefresh()
	syncBadges()
	show(family, key)
end

task.spawn(function()
	while alive() do
		pcall(syncGlove)
		task.wait(1)
	end
end)

local SPANISH = {
	[" to hide\""] = " para ocultar\"", ["\"None\""] = "\"Ninguno\"", ["\"Copy invite\""] = "\"Copiar invitación\"", ["\"Later\""] = "\"Más tarde\"",
	["Search features…"] = "Buscar…", ["\"Search…\""] = "\"Buscar…\"", ["press a key…"] = "pulsa una tecla…",
	["name = \"UI Settings\""] = "name = \"Ajustes\"", ["name = \"Look\""] = "name = \"Apariencia\"", ["name = \"Accent\""] = "name = \"Color\"",
	["name = \"Custom Accent\""] = "name = \"Color propio\"", ["name = \"Glass Opacity\""] = "name = \"Opacidad\"",
	["Blur Game Behind Menu"] = "Difuminar el fondo", ["name = \"Controls\""] = "name = \"Controles\"", ["name = \"Toggle Menu\""] = "name = \"Abrir menú\"",
	["UI Scale %"] = "Tamaño del menú %", ["Show EH Open Button"] = "Mostrar botón EH", ["name = \"Mobile Buttons\""] = "name = \"Botones móviles\"",
	["Pick toggles to get a floating button for each. Drag them anywhere."] = "Elige opciones para tener un botón flotante de cada una. Arrástralos a donde quieras.",
	["name = \"Floating Toggles\""] = "name = \"Botones flotantes\"", ["name = \"Misc\""] = "name = \"Otros\"", ["name = \"Reset UI Settings\""] = "name = \"Restablecer ajustes\"",
	["UI settings reset. Reopen the hub to refresh every control."] = "Ajustes restablecidos. Vuelve a abrir el hub para actualizar todo.", ["name = \"Close Menu\""] = "name = \"Cerrar menú\"",
	["Menu hidden. Tap the EH button to open it again."] = "Menú oculto. Toca el botón EH para abrirlo.", ["Menu hidden. Press "] = "Menú oculto. Pulsa ", [" to open it again."] = " para abrirlo.",
	["Join the Eze Discord"] = "Únete al Discord de Eze", ["Discord invite copied"] = "Invitación de Discord copiada", ["\"Copied ✓\""] = "\"Copiado ✓\"", ["\"Copy failed\""] = "\"No se pudo copiar\"",
	["Updates first, help when a script breaks, and script requests. Request your game and it's done in less than 5 days."] = "Entérate primero de las actualizaciones, recibe ayuda si un script falla y pide scripts. Pide tu juego y estará listo en menos de 5 días.",
}
local source = game:HttpGet(REPO .. "lib/eze_ui.lua")
for english, spanish in pairs(SPANISH) do
	local from, to = source:find(english, 1, true)
	while from do
		source = source:sub(1, from - 1) .. spanish .. source:sub(to + 1)
		from, to = source:find(english, from + #spanish, true)
	end
end
local Library = loadstring(source)()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local win = Library:window({ name = "Eze Hub" })

local mainTab = win:Tab({ name = "Skins", icon = "lucide:sparkles" })
local main = mainTab:Section({ name = "Cambiador de skins", side = "left" })
main:Toggle({ name = "Desbloquear todas las skins", default = cfg.enabled, Callback = function(v)
	if cfg.enabled == v then return end
	cfg.enabled = v
	queueRefresh()
	setMenu(v)
end })
main:Toggle({ name = "Usar skin en cualquier arma", default = cfg.anyGun, Callback = function(v)
	if cfg.anyGun == v then return end
	cfg.anyGun = v
	queueRefresh()
	syncBadges()
end })
local function bigLabel(text, size)
	local l = main:Label({ name = text }).instance
	l.FontFace = Library.bold
	l.TextSize = size
	l.TextColor3 = Color3.new(1, 1, 1)
end
bigLabel("DENIS HIJO DE PUTA", 40)
bigLabel("VIVA VOX", 40)
bigLabel("GG EZ WALLAHI", 28)
bigLabel("Hecho por Cristopher", 26)
main:Label({ name = total .. " skins. Solo tú las ves." })
main:Label({ name = "Elige skins en las pestañas Armas, Cuchillos y Guantes. Funcionan aunque no tengas ese cuchillo o arma." })
main:Label({ name = "También puedes equipar cualquier skin desde el inventario del juego. Las skins de este hub no se pueden vender ni intercambiar." })

local function skinDropdown(tab, title, side, kind, family, fam, current)
	local sec = tab:Section({ name = title, side = side })
	return sec:Dropdown({ name = title == "Guantes" and "Skin de guantes" or "Skin de " .. title, items = fam.names, default = fam.byKey[current or ""] or OFF, Callback = function(text)
		if not ready then return end
		local key = fam.byLabel[text] or ""
		if key == "" and kind == "Melee" and not fam.byKey[cfg.knife] then return end
		setPick(kind, family, key)
	end })
end
local function familyTab(title, icon, kind, group, current)
	local tab = win:Tab({ name = title, icon = icon })
	local order = {}
	for family in pairs(group) do
		local base = WeaponConfig[family]
		local name = SPECIAL[family] or base and type(base.Display) == "string" and base.Display or family
		table.insert(order, { family = family, name = name })
	end
	table.sort(order, function(a, b)
		local x, y = SPECIAL[a.family] ~= nil, SPECIAL[b.family] ~= nil
		if x ~= y then return x end
		return a.name < b.name
	end)
	for i, e in ipairs(order) do
		S.picks[e.family] = skinDropdown(tab, e.name, i % 2 == 1 and "left" or "right", kind, e.family, group[e.family], current(e.family))
	end
end

familyTab("Armas", "lucide:crosshair", "Sniper", groups.guns, function(family) return cfg.guns[family] end)
familyTab("Cuchillos", "lucide:sword", "Melee", groups.knives, function() return cfg.knife end)
local gloveTab = win:Tab({ name = "Guantes", icon = "lucide:hand" })
for family, fam in pairs(groups.gloves) do
	S.picks[family] = skinDropdown(gloveTab, "Guantes", "left", "Guantes", family, fam, cfg.glove)
end
ready = true

local miscTab = win:Tab({ name = "Otros", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Cerrar hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - Control derecho abre y cierra el menú." })

local function save()
	local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
	if ok and json ~= S.savedJson and writefile then
		S.savedJson = json
		pcall(writefile, CFG_FILE, json)
	end
end

function S.Unload()
	save()
	if G.EzeSA == S then G.EzeSA = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	if Controllers.Create == create then Controllers.Create = origCreate end
	pcall(setMenu, false)
	if WeaponService.GetContent == getContent then WeaponService.GetContent = origGetContent end
	if WeaponService.GetKeysByFamily == getKeysByFamily then WeaponService.GetKeysByFamily = origKeysByFamily end
	if WeaponService.GetWeaponCount == getWeaponCount then WeaponService.GetWeaponCount = origWeaponCount end
	if WeaponService.IsBaseWeaponNeedly == baseNeeded then WeaponService.IsBaseWeaponNeedly = origBaseNeeded end
	if BackpackService.TryEquip == tryEquip then BackpackService.TryEquip = origTryEquip end
	if BackpackService.TryUnequip == tryUnequip then BackpackService.TryUnequip = origTryUnequip end
	if WeaponGui.ApplyImage == applyImage then WeaponGui.ApplyImage = origApplyImage end
	if WeaponGui.ApplyDisplayName == applyName then WeaponGui.ApplyDisplayName = origApplyName end
	pcall(refresh)
	pcall(function() Library:Unload() end)
end
S.refresh = queueRefresh

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeSAQueued then
	G.EzeSAQueued = true
	pcall(qot, 'if not getgenv().EzeSA then loadstring(game:HttpGet("' .. REPO .. 'loader.lua"))() end')
end

task.spawn(function()
	while alive() do
		save()
		task.wait(2)
	end
end)
S.setMenu = setMenu
S.content = content
if cfg.enabled then
	queueRefresh()
	for _, name in { cfg.lastGun, cfg.knife, cfg.glove } do preload(name) end
	task.spawn(function()
		if not BackpackService.Inited then BackpackService.WaitInit() end
		local tries = 0
		while alive() and not menuHandlers() and tries < 60 do tries += task.wait(1) end
		if alive() and cfg.enabled then setMenu(true) end
	end)
end
Library:create_notification({ name = "Eze Hub cargado. Hecho por Cristopher. Control derecho para abrir y cerrar.", duration = 4 })
