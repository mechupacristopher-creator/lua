local getgenv = getgenv or function() return _G end
local instance = {}
getgenv().TD_INSTANCE = instance
if getgenv().TD_UNLOAD then pcall(getgenv().TD_UNLOAD) task.wait(0.3) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer
local Net = RS:WaitForChild("GenericModules"):WaitForChild("Service"):WaitForChild("Network")

local G
do
	local function ready(g) return type(g) == "table" and g.data and g.serverType and g.FireNetwork and g or nil end
	local realEnv = select(2, pcall(function() return getrenv()._G ~= _G end)) == true
	local function find(deep)
		local ok, g = pcall(function() return ready(getrenv()._G) end)
		if ok and g then return g end
		if ready(_G) then return _G end
		if not deep or realEnv then return end
		ok, g = pcall(function()
			local module = require(Net)
			for _, f in pairs(type(module) == "table" and module or { module }) do
				local env = type(f) == "function" and getfenv(f)
				if env and ready(env._G) then return env._G end
			end
		end)
		return ok and g or nil
	end
	local started, told = os.clock(), false
	G = find()
	while not G do
		task.wait(0.5)
		G = find(os.clock() - started > 10)
		if not G and not told and os.clock() - started > 40 then
			told = true
			pcall(function()
				game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = "Your executor can't read this game's data (getrenv). Try another executor.", Duration = 15 })
			end)
		end
	end
end
if getgenv().TD_INSTANCE ~= instance then return end
if getgenv().TD_UNLOAD then pcall(getgenv().TD_UNLOAD) task.wait(0.3) end

local alive = true
local connections = {}
local function bind(c) table.insert(connections, c) return c end

local CFG_FILE = "td_macro_cfg_" .. lp.UserId .. ".json"
pcall(function() if not isfile(CFG_FILE) and isfile("td_macro_cfg.json") then writefile(CFG_FILE, readfile("td_macro_cfg.json")) end end)
local cfg = {
	enabled = true, autoStart = true, autoPlace = true,
	endAction = "replay",
	unknownMap = "auto",
	autoCards = true,
	autoDungeon = false,
	dungeonHardcore = true,
	dungeonStop = 20,
	christmas = false,
	christmasDiff = "Hard",
	frostvale = false,
	frostReplay = false,
	autoRejoin = false,
	gameSpeed = "max",
	hideWinter = true,
	autoStory = false,
	autoGuide = false,
	autoSummon = false,
	summonBanner = "",
	summonAmount = 1,
	summonKeep = 0,
	party = false,
	partyCode = "",
	partySize = 2,
	claimGifts = true,
	claimAttendance = true,
	claimCalendar = true,
	claimQuests = true,
	claimPass = true,
	claimPresent = true,
	claimLevels = true,
	claimPerks = true,
	claimGuide = true,
	recSlot = {},
	autoClaim = false,
	autoAbility = true,
	autoFish = false,
	infTower = false,
	autoBounty = false,
	autoGolden = true,
	autoShenron = true,
	cardOrder = {},
	recNames = {},
	mode = "auto",
	firstUnitCost = 350,
	units = {},
	recordings = {},
	stats = { matches = 0, wins = 0 },
}
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end end)
cfg.mode = (cfg.mode == "recorded") and "recorded" or "auto"
if cfg.autoReplay == false and not cfg.endAction then cfg.endAction = "none" end
cfg.endAction = cfg.endAction or "replay"
cfg.unknownMap = cfg.unknownMap or "auto"
cfg.cardOrder = cfg.cardOrder or {}
cfg.cards = nil
cfg.recNames = cfg.recNames or {}
if cfg.autoCards == nil then cfg.autoCards = true end
if cfg.autoAbility == nil then cfg.autoAbility = true end
if cfg.autoPath == nil then cfg.autoPath = true end
cfg.stats.wins = cfg.stats.wins or 0
cfg.stats.seconds = cfg.stats.seconds or 0
cfg.antiAfk = nil
local function save() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local setIdentity = setthreadidentity or setidentity or set_thread_identity
local function fixIdentity() if setIdentity then pcall(setIdentity, 8) end end
local function gameCall(f)
	local ok, r = pcall(f)
	fixIdentity()
	if ok then return r end
end

local function press(signal, only)
	local ok, conns = pcall(function() return getconnections and getconnections(signal) end)
	if ok and type(conns) == "table" and #conns > 0 then
		for _, c in ipairs(conns) do
			local f = c.Function
			if not only or (f and only(f)) then
				gameCall(function() if f then f() else c:Fire() end end)
			end
		end
		return true
	end
	if firesignal then return gameCall(function() firesignal(signal) return true end) == true end
	return false
end

local function inMatch() return G.serverType == "Match" end
local function gameStarted() return gameCall(function() return G.root.roundStats.gameStarted end) end

local function isGameOver()
	return G.gameover == true and not gameCall(function() return G.root.matchStartActive end)
end
local function cash() return G.data.cash or 0 end
local function wave() return gameCall(function() return G.root.wave.index end) or 0 end
local function fire(name, ...) local args = { ... } gameCall(function() G.FireNetwork(name, table.unpack(args)) end) end

local function equipped() return gameCall(function() return G.data:GetEquippedTowers() end) or {} end

local function slotOf(id)
	for i, t in pairs(equipped()) do if t and t.id == id then return i end end
end
local function stepTower(s) return s.slot and equipped()[s.slot] end

local OLD_IDS = { ["6076429612:1234"] = 2 }
do
	local changed = false
	for _, steps in pairs(cfg.recordings) do
		for _, s in ipairs(steps) do
			if s.t == "place" and not s.slot and s.id then
				s.slot = OLD_IDS[s.id] or slotOf(s.id)
				changed = true
			end
		end
	end
	if changed then save() end
end

for _, old in ipairs({ "Dungeon_-212_-278_-328", "DungeonHardcore_-212_-278_-328" }) do
	if cfg.recordings[old] then
		cfg.recordings.DungeonMap1 = cfg.recordings.DungeonMap1 or cfg.recordings[old]
		cfg.recNames.DungeonMap1 = cfg.recNames.DungeonMap1 or cfg.recNames[old]
		cfg.recordings[old], cfg.recNames[old] = nil, nil
		save()
	end
end
local function costs(t) return gameCall(function() return t:GetCashCosts() end) or {} end
local function limitOf(t) return gameCall(function() return t:GetPlacementLimit() end) or 1 end
local function unitName(t) return tostring(gameCall(function() return t.Name end) or t.id) end
local function isDragon(t)
	return gameCall(function() return t.Class:Is(G.Tower.BaseDrago) end) or tostring(t.id):find("Shenron") ~= nil
end

local function unitCfg(t)
	local u = cfg.units[t.id]
	if not u then
		u = { on = not isDragon(t), cap = limitOf(t) }
		cfg.units[t.id] = u
	end
	return u
end

local entities, lastScan = nil, 0
local function findEntities()
	if entities then return entities end

	local models = workspace:FindFirstChild("EntityModels")
	local towers = models and models:FindFirstChild("Towers")
	if towers and #towers:GetChildren() == 0 then return {} end
	if os.clock() - lastScan < 1 then return nil end
	lastScan = os.clock()
	local seen = {}
	local function scan(f, depth)
		if type(f) ~= "function" or depth > 3 or seen[f] then return end
		seen[f] = true
		local ok, ups = pcall(getupvalues or debug.getupvalues, f)
		if not ok then return end
		for _, u in pairs(ups) do
			if entities then return end
			if type(u) == "table" then
				local _, v = next(u)
				if type(v) == "table" and rawget(v, "classId") ~= nil and rawget(v, "model") ~= nil then entities = u end
			elseif type(u) == "function" then
				scan(u, depth + 1)
			end
		end
	end
	local ctm = G.ClientTowerManager
	if ctm then
		scan(ctm.updateHotbarSlots, 0)
		scan(ctm.DeselectTower, 0)
	end
	fixIdentity()
	return entities
end

local function myTowers()
	local set = {}
	local ents = findEntities()
	if ents then
		for eid, e in pairs(ents) do
			if type(e) == "table" and e.ownerId == lp.UserId and typeof(e.model) == "Instance" and e.model.Parent then
				set[tostring(eid)] = e
			end
		end
	end
	return set
end

local MAX_PHANTOMS = 3
local function myPhantoms()
	local list = {}
	local folder = workspace:FindFirstChild("PhantomTowers")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:GetAttribute("OwnerId") == lp.UserId then table.insert(list, m) end
		end
	end
	return list
end

local function countPlaced(towerId)
	local n = 0
	for _, e in pairs(myTowers()) do if e.id == towerId then n += 1 end end
	for _, m in ipairs(myPhantoms()) do if m:GetAttribute("TowerId") == towerId then n += 1 end end
	return n
end

local function waitCountUp(towerId, before, timeout)
	local t0 = os.clock()
	repeat
		if countPlaced(towerId) > before then return true end
		task.wait(0.1)
	until os.clock() - t0 > timeout
	return false
end

local function waitNewTower(towerId, before, timeout)
	local t0 = os.clock()
	repeat
		for eid, e in pairs(myTowers()) do
			if not before[eid] and e.id == towerId then return eid end
		end
		task.wait(0.1)
	until os.clock() - t0 > timeout
end

local function occupied(pos)
	local function near(p) return ((p - pos) * Vector3.new(1, 0, 1)).Magnitude < 3.2 end
	local ents = findEntities()
	if ents then
		for _, e in pairs(ents) do
			if type(e) == "table" and typeof(e.placementPoint) == "CFrame" and typeof(e.model) == "Instance" and e.model.Parent
				and near(e.placementPoint.Position) then
				return true
			end
		end
	end
	local folder = workspace:FindFirstChild("PhantomTowers")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") and near(m:GetPivot().Position) then return true end
		end
	end
	return false
end

local function canPlace(cost) return cash() >= cost or #myPhantoms() < MAX_PHANTOMS end

local rayParams = RaycastParams.new()
rayParams.CollisionGroup = "TowerPlacement"
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function floorAt(pos)
	rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("EntityColliders"), workspace:FindFirstChild("EntityModels") }
	local hit = workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), rayParams)
	if hit and hit.Instance.CollisionGroup == "Floor" then return hit.Position end
end

local function itStart()
	local folder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("StartPositions")
	if not folder then return end
	for _, p in ipairs(folder:GetChildren()) do
		if p:FindFirstChild("StartTag") then return p end
	end
end

local function mapKey()

	if G.isDungeon then
		local i = gameCall(function() return G.Item.DungeonFloor[G.root.matchData.mapId].Index end)
		if i then return "DungeonMap" .. math.ceil(i / 10) end
	end
	if G.gamemode == "InfiniteTower" then
		local s = itStart()
		return "InfiniteTower_" .. (s and string.format("%d_%d", math.floor(s.Position.X), math.floor(s.Position.Z)) or "?")
	end
	local map = workspace:FindFirstChild("Map")
	local tag = map and (map:FindFirstChild("StartTag") or map:FindFirstChild("DefendTag"))
	if not (tag and tag:IsA("BasePart")) then return "none" end
	local p = tag.Position
	local key = string.format("%d_%d_%d", math.floor(p.X), math.floor(p.Y), math.floor(p.Z))
	return tag.Name == "StartTag" and key or (tostring(G.gamemode) .. "_" .. key)
end

local function slotKey()
	local map = mapKey()
	local n = cfg.recSlot[map] or 1
	return n > 1 and map .. "#" .. n or map
end

local bad, noSpot = {}, {}
local cachedSpots, cachedKey
local function checkpointSpots(map)
	local lanes, far, zig, longest = {}, {}, 1, 0
	local lists = map and map:FindFirstChild("CheckpointLists")
	for _, l in ipairs(lists and lists:GetChildren() or {}) do
		local points, lane = {}, { spots = {}, path = {} }
		for _, p in ipairs(l:GetChildren()) do if p:IsA("BasePart") and tonumber(p.Name) then table.insert(points, p) end end
		table.sort(points, function(a, b) return tonumber(a.Name) < tonumber(b.Name) end)
		for i = 1, #points - 1 do
			local a, b = points[i].Position, points[i + 1].Position
			local along = (b - a) * Vector3.new(1, 0, 1)
			if along.Magnitude > 1 then
				local side = along.Unit:Cross(Vector3.yAxis)
				for d = 0, along.Magnitude, 2 do
					local at = a:Lerp(b, d / along.Magnitude)
					table.insert(lane.path, at)
					table.insert(lane.spots, at + side * zig * 5)
					zig = -zig
					if d % 4 == 0 then for _, off in ipairs({ 8, -8, 11, -11 }) do table.insert(far, at + side * off) end end
				end
			end
		end
		longest = math.max(longest, #lane.spots)
		table.insert(lanes, lane)
	end
	local function onEveryLane(spot)
		for _, lane in ipairs(lanes) do
			local close = false
			for _, at in ipairs(lane.path) do if (at - spot).Magnitude < 14 then close = true break end end
			if not close then return false end
		end
		return true
	end
	local shared, split = {}, {}
	for i = 1, longest do
		for _, lane in ipairs(lanes) do
			local spot = lane.spots[i]
			if spot then table.insert(onEveryLane(spot) and shared or split, spot) end
		end
	end
	table.move(split, 1, #split, #shared + 1, shared)
	return table.move(far, 1, #far, #shared + 1, shared)
end

local function pathSpots()
	local map = workspace:FindFirstChild("Map")

	local folder = map and (map:FindFirstChild("Path") or map:FindFirstChild("PathParts"))
	local parts = {}
	for _, p in ipairs(folder and folder:GetChildren() or {}) do
		if p:IsA("Model") then p = p.PrimaryPart or p:FindFirstChild("Primary") end
		if p and p:IsA("BasePart") then table.insert(parts, p) end
	end

	local key = mapKey() .. (parts[1] and tostring(parts[1].Position) or "")
	if cachedKey == key then return cachedSpots end

	local tag = G.gamemode == "InfiniteTower" and itStart() or map and map:FindFirstChild("StartTag")
	local base = map and map:FindFirstChild("DefendTag")
	if not tag and base and #parts > 0 then
		tag = parts[1]
		for _, p in ipairs(parts) do
			if (p.Position - base.Position).Magnitude > (tag.Position - base.Position).Magnitude then tag = p end
		end
	end
	if not tag or #parts == 0 then
		local spots = checkpointSpots(map)
		if #spots > 0 then cachedSpots, cachedKey = spots, key end
		return spots
	end

	local ordered, from = {}, tag.Position
	while #parts > 0 do
		local bi, bd = 1, math.huge
		for i, p in ipairs(parts) do
			local d = (p.Position - from).Magnitude
			if d < bd then bi, bd = i, d end
		end
		table.insert(ordered, table.remove(parts, bi))
		from = ordered[#ordered].Position
	end

	local close, far, zig = {}, {}, 1
	for _, p in ipairs(ordered) do
		local cf, size = p.CFrame, p.Size
		local alongX = size.X >= size.Z
		local len = alongX and size.X or size.Z
		local half = (alongX and size.Z or size.X) / 2
		local axis = alongX and cf.RightVector or cf.LookVector
		local side = alongX and cf.LookVector or cf.RightVector
		local nearEnd = ((cf.Position + axis * len / 2) - tag.Position).Magnitude < ((cf.Position - axis * len / 2) - tag.Position).Magnitude
		local sign = nearEnd and 1 or -1
		for d = len / 2, -len / 2, -2 do
			table.insert(close, cf.Position + axis * d * sign + side * zig * (half + 2))
			zig = -zig
		end
		for d = len / 2, -len / 2, -4 do
			for _, s in ipairs({ 1, -1 }) do
				for _, off in ipairs({ half + 5, half + 8 }) do
					table.insert(far, cf.Position + axis * d * sign + side * s * off)
				end
			end
		end
	end
	local spots = table.move(far, 1, #far, #close + 1, close)
	cachedSpots, cachedKey = spots, key
	return spots
end

local status = "Starting"
local notify = function() end

local function isBad(pos)
	for _, b in ipairs(bad) do if (b - pos).Magnitude < 2 then return true end end
	return false
end

local function tryPlace(t)
	for _, raw in ipairs(pathSpots()) do
		if not alive or not cfg.enabled then return false end
		local pos = floorAt(raw)
		if pos and not isBad(pos) and not occupied(pos) then
			local before = countPlaced(t.id)
			Net.PlayerPlaceTower:FireServer(t.id, pos, 0)
			if waitCountUp(t.id, before, 1) then return true end
			table.insert(bad, pos)
		end
	end
	return false
end

local function placementQueue()
	local first, rest = {}, {}
	for _, t in ipairs(equipped()) do
		if t and unitCfg(t).on and not isDragon(t) then
			if costs(t)[1] == cfg.firstUnitCost then table.insert(first, t) else table.insert(rest, t) end
		end
	end
	table.sort(rest, function(a, b) return (costs(a)[1] or 0) < (costs(b)[1] or 0) end)
	for _, t in ipairs(rest) do table.insert(first, t) end
	return first
end

local function placeTick()

	if not findEntities() then status = (getupvalues or debug.getupvalues) and "Reading game towers…" or "Your executor can't read placed towers" return true end
	for _, t in ipairs(placementQueue()) do
		local cap = math.min(unitCfg(t).cap, limitOf(t))
		local placed = countPlaced(t.id)
		if placed < cap and not noSpot[t.id] then
			local cost = costs(t)[1] or math.huge
			if not canPlace(cost) then
				status = string.format("3 ghosts pending; next: %s (%d/%d)", unitName(t), placed, cap)
			else
				status = string.format("%s %s (%d/%d)", cash() >= cost and "Placing" or "Ghost of", unitName(t), placed + 1, cap)
				if not tryPlace(t) then noSpot[t.id] = true end
			end
			return true
		end
	end
	return false
end

local canRecord = false
local recording, recSteps, entToStep, recKey = false, {}, {}, nil

local inserting, onInsertPlace

local function saveRecording()
	if not recKey then return 0 end
	local clean, remap = {}, {}
	for i, s in ipairs(recSteps) do
		if not s.failed then
			local copy = table.clone(s)
			if copy.ref then copy.ref = remap[copy.ref] end
			if copy.t == "place" or copy.ref then
				table.insert(clean, copy)
				remap[i] = #clean
			end
		end
	end
	if #clean > 0 then
		cfg.recordings[recKey] = clean
		save()
	end
	return #clean
end

local function pathAt(s)
	local pos = Vector3.new(s.pos[1], s.pos[2], s.pos[3])
	local function near(p) return ((p - pos) * Vector3.new(1, 0, 1)).Magnitude < 1.5 end
	for _, m in ipairs(myPhantoms()) do
		if m:GetAttribute("TowerId") == s.id and m:GetAttribute("SelectedPath") and near(m:GetPivot().Position) then return m:GetAttribute("SelectedPath") end
	end
	for _, e in pairs(myTowers()) do
		if e.id == s.id and e.SelectedPath and typeof(e.placementPoint) == "CFrame" and near(e.placementPoint.Position) then return e.SelectedPath end
	end
end

local askStep
local function recordPaths()
	local changed = false
	for _, s in ipairs(recording and recSteps or {}) do
		if s.t == "place" and not s.failed and not s.path then
			s.path = pathAt(s)
			changed = changed or s.path ~= nil
		end
	end
	if changed then saveRecording() end
	if askStep then
		askStep.path = pathAt(askStep)
		if askStep.path then askStep = nil save() end
	end
end

local function stopRecording()
	if not recording then return end
	recordPaths()
	recording = false
	local n = saveRecording()
	notify("Recording saved", n .. " steps for this map")
end

local function startRecording()
	if not canRecord then notify("Recording", "Your executor can't record placements. Replay and Auto still work.") return end
	recSteps, entToStep, recording, recKey = {}, {}, true, slotKey()
	notify("Recording", "Place your units; every step is saved")
end

local function recordCall(remote, args)
	fixIdentity()
	if remote == Net.PlayerPlaceTower then
		local id, pos, rot = args[1], args[2], args[3]
		if typeof(pos) ~= "Vector3" then return end
		local beforeCount, beforeTowers = countPlaced(id), myTowers()
		table.insert(recSteps, { t = "place", slot = slotOf(id), id = id, pos = { pos.X, pos.Y, pos.Z }, rot = rot or 0 })
		local idx = #recSteps
		if not waitCountUp(id, beforeCount, 2) then recSteps[idx].failed = true return end
		saveRecording()

		local eid = waitNewTower(id, beforeTowers, 300)
		if eid then entToStep[eid] = idx end
	elseif remote == Net.PlayerSellTower then
		local idx = entToStep[tostring(args[1])]
		if idx then
			table.insert(recSteps, { t = "sell", ref = idx })
			saveRecording()
		end
	end
end

local oldNamecall
if hookmetamethod and checkcaller and getnamecallmethod then
	canRecord = pcall(function()
		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			if alive and not checkcaller() and getnamecallmethod() == "FireServer"
				and ((recording and (self == Net.PlayerPlaceTower or self == Net.PlayerSellTower)) or (inserting and self == Net.PlayerPlaceTower)) then
				local args = { ... }
				local isRec = recording
				task.spawn(function()
					local ok, e = pcall(isRec and recordCall or onInsertPlace, isRec and self or args, args)
					if not ok then getgenv().TD_LASTERR = "recording: " .. tostring(e) end
				end)
			end
			return oldNamecall(self, ...)
		end)
	end)
end

local replay = { i = 1, ents = {}, tries = 0 }

local function replayTick()
	local steps = cfg.recordings[slotKey()]
	if not steps or #steps == 0 then status = "No recording for this map" return end
	local s = steps[replay.i]
	if not s then status = string.format("Recording finished (%d steps) ✔", #steps) return end
	local function nextStep() replay.i += 1 replay.tries = 0 end
	local function failed() replay.tries += 1 if replay.tries >= 3 then nextStep() end end
	local prefix = string.format("Step %d/%d: ", replay.i, #steps)

	if not findEntities() then status = (getupvalues or debug.getupvalues) and "Reading game towers…" or "Your executor can't read placed towers" return end
	if s.t == "place" then
		if replay.ents[replay.i] and myTowers()[replay.ents[replay.i]] then nextStep() return end
		local t = stepTower(s)
		if not t then nextStep() return end
		local id = t.id
		local cost = costs(t)[1] or 0
		if not canPlace(cost) then status = prefix .. "3 ghosts pending, waiting" return end
		status = prefix .. "placing " .. unitName(t)
		local beforeCount, beforeTowers, i = countPlaced(id), myTowers(), replay.i
		local pos = Vector3.new(s.pos[1], s.pos[2], s.pos[3])
		if occupied(pos) then

			local free
			for r = 4, 12, 4 do
				for a = 0, 315, 45 do
					local p = floorAt(pos + Vector3.new(math.cos(math.rad(a)) * r, 0, math.sin(math.rad(a)) * r))
					if p and not isBad(p) and not occupied(p) then free = p break end
				end
				if free then break end
			end
			if not free then failed() return end
			pos = free
		end
		Net.PlayerPlaceTower:FireServer(id, pos, s.rot or 0)
		if waitCountUp(id, beforeCount, 1.5) then
			task.spawn(function()
				local eid = waitNewTower(id, beforeTowers, 300)
				if eid then replay.ents[i] = eid end
			end)
			nextStep()
		else
			failed()
		end
	elseif s.t == "sell" then
		local eid = replay.ents[s.ref]
		if eid and myTowers()[eid] then Net.PlayerSellTower:FireServer(eid) end
		nextStep()
	else
		nextStep()
	end
end

local CARD_WORST = { "UselessArtifacts", "UselessTraits", "ElementalShield", "ShieldHealth", "Shielded", "TowerDegrading" }
local CARD_DEFAULT_ORDER = {
	"BleedingImmunity", "PoisonImmunity", "BurningImmunity", "SlowImmunity", "TimestopImmunity",
	"NoRefunds", "NoSelling", "UselessFarms",
	"Healer", "Tank", "EnemySpawnCount", "Explosive",
	"Stealth", "EnemySpeed", "EnemyHealth", "DoubleBosses",
	"TowerRange", "TowerDamage", "DoubleTowerCosts", "SinglePlacement",
	table.unpack(CARD_WORST),
}
local CARD_TOKENS = { Immunity = 15, Gameplay = 10, Special = 10, Enemy = 7, Repeatable = 4 }

local function cardInfo(id)
	return gameCall(function()
		local d = G.Item.Challenges[id]
		return { title = d.title, category = d.category, text = d.subText }
	end) or { title = id, category = "?", text = "" }
end

local function cardOrder()
	local order, seen = {}, {}
	local source = #cfg.cardOrder > 0 and cfg.cardOrder or CARD_DEFAULT_ORDER
	for _, id in ipairs(source) do
		if not seen[id] and RS.Modules.Item.Challenges:FindFirstChild(id) then table.insert(order, id) seen[id] = true end
	end

	for _, c in ipairs(RS.Modules.Item.Challenges:GetChildren()) do
		if not seen[c.Name] then table.insert(order, math.max(1, #order - #CARD_WORST + 1), c.Name) seen[c.Name] = true end
	end
	return order
end

local function pickCard(set)
	local rank = {}
	for i, id in ipairs(cardOrder()) do rank[id] = i end
	local bestI
	for i, id in ipairs(set) do
		if not bestI or (rank[id] or 999) < (rank[set[bestI]] or 999) then bestI = i end
	end
	return bestI
end

local function onCardVote(set)
	fixIdentity()
	if not alive or not cfg.enabled or not cfg.autoCards or type(set) ~= "table" or #set == 0 then return end
	local i = pickCard(set)
	local info = cardInfo(set[i])
	task.wait(1.5)
	fire("PlayerVoteForChallenge", i)
	notify("Card picked", tostring(info.title))
end

gameCall(function()
	G.OnNetworkEvent("ServerStartChallengeVote", function(set)
		task.spawn(onCardVote, set)
	end)
end)

local SHENRON_RANGE = 50

local function placeAt(t, spots)
	for _, pos in ipairs(spots) do
		if not occupied(pos) then
			local before = countPlaced(t.id)
			Net.PlayerPlaceTower:FireServer(t.id, pos, 0)
			if waitCountUp(t.id, before, 1.5) then return true end
		end
	end
	return false
end

local function validSpots()
	local out = {}
	for _, raw in ipairs(pathSpots()) do
		local pos = floorAt(raw)
		if pos and not isBad(pos) then table.insert(out, pos) end
	end
	return out
end

local function dragonTick()
	local golden, shenron
	for _, t in pairs(equipped()) do
		local name = t and tostring(gameCall(function() return t.Name end))
		if not t then
		elseif name == "GoldenDrago" then golden = t elseif tostring(t.id):find("Shenron") then shenron = t end
	end
	if cfg.autoShenron and shenron and countPlaced(shenron.id) == 0 and cash() >= (costs(shenron)[1] or 250000) then
		local mine = {}
		for _, e in pairs(myTowers()) do
			if typeof(e.placementPoint) == "CFrame" then table.insert(mine, e.placementPoint.Position) end
		end
		local spots, score = validSpots(), {}
		for _, pos in ipairs(spots) do
			local n = 0
			for _, p in ipairs(mine) do if ((p - pos) * Vector3.new(1, 0, 1)).Magnitude <= SHENRON_RANGE then n += 1 end end
			score[pos] = n
		end
		table.sort(spots, function(a, b) return score[a] > score[b] end)
		if placeAt(shenron, { spots[1], spots[2], spots[3], spots[4], spots[5] }) then
			notify("Shen Long", string.format("+200%% damage to %d towers", score[spots[1]] or 0))
		end
	end
end

local abilityTries, lastAbilityCheck = {}, 0
local function abilityTick()
	if not cfg.autoAbility or os.clock() - lastAbilityCheck < 2 then return end
	lastAbilityCheck = os.clock()
	for eid, e in pairs(myTowers()) do
		local tries = abilityTries[eid]
		if not tries or tries.level ~= e.level then
			tries = { n = 0, level = e.level }
			abilityTries[eid] = tries
		end
		if e.autoAbility == false and tries.n < 3 then
			tries.n += 1
			fire("PlayerToggleAutoAbility", e.entityId or tonumber(eid) or eid)
		end
	end
end

local function pathsOf(cls) return gameCall(function() return type(cls.UpgradePaths) == "table" and #cls.UpgradePaths > 0 and cls.UpgradePaths or nil end) end
local function classOf(classId) return classId and gameCall(function() return G.Item:FromId(classId) end) end

local function flatDist(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude end
local function recordedPath(id, pos)
	if cfg.mode ~= "recorded" then return end
	local steps = cfg.recordings[slotKey()] or {}
	local best, bestD
	for i = 1, math.min(replay.i, #steps) do
		local s = steps[i]
		local t = s.t == "place" and stepTower(s)
		if t and t.id == id then
			local d = flatDist(Vector3.new(s.pos[1], s.pos[2], s.pos[3]), pos)
			if d < 13 and (not bestD or d <= bestD) then best, bestD = s.path, d end
		end
	end
	return best
end

local lastPathPress, pathNoted = 0, {}
local function pathTick()
	if recording or os.clock() - lastPathPress < 1 then return end
	local ents = findEntities() or {}
	local folder = workspace:FindFirstChild("PhantomTowers")
	local function taken(classId, paths, i)
		if not paths[i].IsUnique then return false end
		for _, o in pairs(ents) do
			if type(o) == "table" and o.classId == classId and o.SelectedPath == i and typeof(o.model) == "Instance" and o.model.Parent then return true end
		end
		for _, o in ipairs(folder and folder:GetChildren() or {}) do
			if o:GetAttribute("ClassId") == classId and o:GetAttribute("SelectedPath") == i then return true end
		end
		return false
	end
	local function choose(id, classId, pos)
		local cls = classOf(classId)
		local paths = cls and pathsOf(cls)
		if not paths then return end
		if askStep and askStep.id == id and flatDist(Vector3.new(askStep.pos[1], askStep.pos[2], askStep.pos[3]), pos) < 1.5 then return end
		local name = unitName(cls)
		local want = recordedPath(id, pos) or (cfg.autoPath and (cfg["path_" .. name] or 1))
		if not want then return end
		if paths[want] and not taken(classId, paths, want) then return want, want, name end
		for i = 1, #paths do if not taken(classId, paths, i) then return i, want, name end end
	end
	local function note(key, pick, want, name)
		lastPathPress = os.clock()
		if pathNoted[key] then return end
		pathNoted[key] = true
		notify("Path", string.format("%s → Path %d%s", name, pick, pick ~= want and " (Path " .. want .. " is unique and taken)" or ""))
	end
	for _, m in ipairs(myPhantoms()) do
		if not m:GetAttribute("SelectedPath") then
			local pick, want, name = choose(m:GetAttribute("TowerId"), m:GetAttribute("ClassId"), m:GetPivot().Position)
			if pick then
				gameCall(function() G.Network.PlayerSelectPhantomPath:Fire(m, pick) end)
				note(m, pick, want, name)
				return
			end
		end
	end
	for eid, e in pairs(myTowers()) do
		if not e.SelectedPath and typeof(e.placementPoint) == "CFrame" then
			local pick, want, name = choose(e.id, e.classId, e.placementPoint.Position)
			if pick then
				gameCall(function()
					local sel = G.mainGui:FindFirstChild("UpgradePathSelection", true)
					if not (sel and sel.Visible) then return end
					sel.Visible = false
					G.mainGui.HUD.Visible = true
					G.mainGui.MainFrames.Visible = true
					G.screenShadowGui.Left.Visible = true
				end)
				gameCall(function() G.Network.PlayerUpgradeTower:Fire(eid, pick) end)
				note(eid, pick, want, name)
				return
			end
		end
	end
end

local BOUNTY_NAMES = { "Easy", "Hard", "Extreme" }
local lastBountyTry = 0
local function selectedBounty() return gameCall(function() return G.data.selectedBounty end) or 0 end
local function bountyInfo(i) return gameCall(function() return G.data.bountiesFinished[tostring(i)] end) end
local function bountyActive() return cfg.autoBounty and selectedBounty() > 0 end

local function onBountyMap()
	local sel = selectedBounty()
	if sel == 0 then return false end
	return gameCall(function() return G.BountyManager:GetBounty(sel).mapId == G.data.selectedMapId end) == true
end

local function claimBounty()
	local sel = selectedBounty()
	local info = sel > 0 and bountyInfo(sel)
	if info and info.canClaim then
		fire("ClaimBountyQuestReward")
		notify("Bounty", BOUNTY_NAMES[sel] .. " reward claimed")
		task.wait(3)
		return true
	end
end

local function freeTeleporter()
	local folder = workspace.Lobby:FindFirstChild("ClassicPartyTeleporters")
	if not folder then return end
	for _, t in ipairs(folder:GetChildren()) do
		local players = 0
		gameCall(function()
			for uid in G.root.teleporters[t.Name].playerList:Pairs() do
				if tostring(uid) ~= tostring(lp.UserId) then players += 1 end
			end
		end)
		if t:GetAttribute("originalName") == "Teleporter" and players == 0 then return t:FindFirstChild("hitbox", true) end
	end
end

local hold
local function releaseHold()
	local h = hold
	hold = nil
	if h and h.root.Parent then
		h.root.AssemblyLinearVelocity = Vector3.zero
		h.root.CFrame = CFrame.new(h.cf.Position + Vector3.new(0, 4, 0))
	end
end
bind(game:GetService("RunService").Heartbeat:Connect(function()
	if not hold then return end
	if not hold.root.Parent then hold = nil return end
	if os.clock() - hold.t > 3 then releaseHold() return end
	hold.root.AssemblyLinearVelocity = Vector3.zero
	hold.root.CFrame = hold.cf
end))

local function myRoot() return lp.Character and lp.Character:FindFirstChild("HumanoidRootPart") end
local function floorUnder(part)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { lp.Character }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(part.Position + Vector3.new(0, part.Size.Y / 2 + 2, 0), Vector3.new(0, -80, 0), params)
	return hit and hit.Position.Y
end
local function standOn(hrp, part)
	hold = nil
	local floor = floorUnder(part)
	local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	local y = floor and floor + (hum and hum.HipHeight or 2) + hrp.Size.Y / 2 or part.Position.Y
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(Vector3.new(part.Position.X, y, part.Position.Z)) * hrp.CFrame.Rotation
end
local function waitOnPad(hrp, part)
	local floor = cfg.hideWinter and floorUnder(part)
	if not floor then standOn(hrp, part) return end
	hold = { root = hrp, t = os.clock(), cf = CFrame.new(part.Position.X, floor - 0.75, part.Position.Z) * CFrame.Angles(math.rad(90), 0, 0) }
end

local function flatNear(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude < 14 end
local function partyInfo()
	local m = RS:FindFirstChild("Managers") and RS.Managers:FindFirstChild("PartyFinderManager")
	return m and m:GetAttribute("isPartyReservedServer") == true, m and m:GetAttribute("partyOwnerUserId")
end
local function padNear(pos)
	local lobby = workspace.Lobby
	local dungeon, winter = lobby:FindFirstChild("DungeonLobby"), lobby:FindFirstChild("ChristmasEventLobby")
	for _, folder in ipairs({ lobby:FindFirstChild("ClassicPartyTeleporters") or false, dungeon and dungeon:FindFirstChild("DungeonTeleporters") or false, winter and winter:FindFirstChild("EventTeleporters") or false }) do
		for _, d in ipairs(folder and folder:GetDescendants() or {}) do
			if d:IsA("BasePart") and (d.Name == "hitbox" or d.Name == "DungeonCollider") and flatNear(d.Position, pos) and math.abs(d.Position.Y - pos.Y) < 40 then
				return d, winter ~= nil and d:IsDescendantOf(winter)
			end
		end
	end
end
local lastPartyJoin, partyPad, lastPadMove = -60, nil, 0
local function partyTick()
	if not cfg.party or cfg.partyCode == "" then return false end
	local reserved, owner = partyInfo()
	if not reserved then
		status = "Party: joining " .. cfg.partyCode
		if os.clock() - lastPartyJoin > 30 then
			lastPartyJoin = os.clock()
			fire("ClientQuickJoinServer", cfg.partyCode)
		end
		return true
	end
	if owner == lp.UserId then return false end
	local host = Players:GetPlayerByUserId(owner or 0)
	local root, hrp = host and host.Character and host.Character:FindFirstChild("HumanoidRootPart"), myRoot()
	local pad, winter
	if root and hrp then pad, winter = padNear(root.Position) end
	if not pad then
		partyPad = nil
		status = host and "Party: waiting for " .. host.Name .. " to pick a teleporter" or "Party: waiting for the host"
		return true
	end
	status = "Party: on " .. host.Name .. "'s teleporter"
	if hold then hold.t = os.clock() end
	if pad ~= partyPad or (not flatNear(hrp.Position, pad.Position) and os.clock() - lastPadMove > 3) then
		partyPad, lastPadMove = pad, os.clock()
		if winter then waitOnPad(hrp, pad) else standOn(hrp, pad) end
	end
	return true
end
local function waitParty(pad)
	local reserved, owner = partyInfo()
	if not (cfg.party and reserved and owner == lp.UserId) then return end
	local started = os.clock()
	while alive and cfg.party and os.clock() - started < 40 do
		local n = 0
		for _, p in ipairs(Players:GetPlayers()) do
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root and flatNear(root.Position, pad.Position) then n += 1 end
		end
		if n >= cfg.partySize then task.wait(1) return end
		status = string.format("Party: %d/%d on the teleporter", n, cfg.partySize)
		task.wait(0.5)
	end
end

local function startClassic(stage, mapId, difficulty, waves)
	local hrp, pad = myRoot(), freeTeleporter()
	if not (hrp and pad) then return false end
	hrp.CFrame = pad.CFrame + Vector3.new(0, 3, 0)
	task.wait(2)
	fire("PlayerSelectedStage", stage)
	task.wait(0.4)
	fire("PlayerSelectedMap", mapId)
	task.wait(0.4)
	fire("PlayerSelectedDifficulty", difficulty)
	task.wait(0.4)
	fire("PlayerSelectedWaveCount", waves)
	task.wait(0.6)
	waitParty(pad)
	if hrp.Parent then hrp.CFrame = pad.CFrame + Vector3.new(0, 3, 0) end
	fire("PlayerQuickstartTeleport")
	return true
end

local lastStoryTry = -60
local function storyDone() return gameCall(function() return G.data.graduatedTutorial end) == true end
local function isStory() return G.gamemode == "Classic" and gameCall(function() return G.Item.Gamemode.Classic:IsTutorial() end) == true end
local function nextStoryMap()
	return gameCall(function()
		local maps = {}
		for _, m in G.Item.Map:GetGamemodeMaps("Classic") do table.insert(maps, m) end
		table.sort(maps, function(a, b) return a.Index < b.Index end)
		for _, m in ipairs(maps) do if not G.Item.Stage.Tutorial:IsMapCleared(G.data, m.Id) then return m end end
	end)
end
local function storyLobbyTick()
	local m = nextStoryMap()
	if not m then status = "Story: every map is cleared" return end
	status = "Story: " .. tostring(m.DisplayName)
	if os.clock() - lastStoryTry < 30 then return end
	lastStoryTry = os.clock()
	if startClassic("Tutorial", m.Id, "BeginnerDifficulty", 5) then notify("Story", tostring(m.DisplayName))
	else status = "Story: no free teleporter" end
end

local function bountyLobbyTick()
	if claimBounty() then return end
	local sel = selectedBounty()
	if sel == 0 then
		for i = 3, 1, -1 do
			local info = bountyInfo(i)
			if info and not info.hasFinished then
				status = "Bounty: taking " .. BOUNTY_NAMES[i]
				fire("PlayerRequestSelectBounty", i)
				task.wait(3)
				return
			end
		end
		status = "Today's bounties done ✔"
		return
	end
	local b = gameCall(function() return G.BountyManager:GetBounty(sel) end)
	if not b then return end
	status = string.format("Bounty %s: %s (Hard, 30 waves)", BOUNTY_NAMES[sel], tostring(b.mapId))
	if os.clock() - lastBountyTry < 30 then return end
	lastBountyTry = os.clock()
	if startClassic("Casual", b.mapId, "HardDifficulty", 30) then notify("Bounty " .. BOUNTY_NAMES[sel], tostring(b.mapId) .. " · Hard · 30 waves")
	else status = "Bounty: no free teleporter" end
end

local function dragoAutoTick()
	if not cfg.autoGolden then return end
	local hotbar = gameCall(function() return G.mainGui.HUD.Toolbox.Hotbar end)
	for _, slot in ipairs(hotbar and hotbar:GetChildren() or {}) do
		local b = slot:FindFirstChild("Button") and slot.Button:FindFirstChild("ToggleAuto")
		local bg = b and b.Visible and b:FindFirstChild("Background")
		if bg and bg.BackgroundColor3.G < 0.5 then
			press(b.Activated, function(f) return debug.info(f, "s"):find("ClientTowerManager") ~= nil end)
		end
	end
end

local function floorIndex(id) return id and gameCall(function() return G.Item.DungeonFloor[id].Index end) end
local function dungeonFloor()
	return floorIndex(gameCall(function() return G.root.matchData.mapId end)) or gameCall(function() return G.matchMap.Index end)
end
local lastDungeonTry, lastDungeonClaim = 0, 0
local function dungeonLobbyTick()
	if (gameCall(function() return G.data.level end) or 0) < 70 then status = "Dungeon: needs level 70" return end
	local sel = gameCall(function() return G.data.selectedFloorId end) or "Floor1"

	if (floorIndex(sel) or 1) > cfg.dungeonStop or gameCall(function() return G.data.hasClearedFloor40 end) then
		status = "Dungeon: claiming rewards → Floor 1"
		if os.clock() - lastDungeonClaim > 8 then
			lastDungeonClaim = os.clock()
			fire("PlayerClaimDungeonReward")
			notify("Dungeon", "Rewards claimed, run reset to Floor 1")
		end
		return
	end
	status = string.format("Dungeon: entering %s (reset after %d)", sel, cfg.dungeonStop)
	if os.clock() - lastDungeonTry < 30 then return end
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local folder = workspace.Lobby:FindFirstChild("DungeonLobby") and workspace.Lobby.DungeonLobby:FindFirstChild("DungeonTeleporters")
	local pad
	for _, t in ipairs(folder and folder:GetChildren() or {}) do
		local c, st = t:FindFirstChild("DungeonCollider"), t:FindFirstChild("Status", true)
		if c and (not pad or (st and st.Text:match("^0/"))) then pad = c end
	end
	if not (hrp and pad) then status = "Dungeon: no teleporter found" return end
	lastDungeonTry = os.clock()
	local mode = cfg.dungeonHardcore and "DungeonHardcore" or "Dungeon"
	hrp.CFrame = CFrame.new(pad.Position + Vector3.new(0, 3, 0))
	task.wait(1)

	fire("PlayerSelectedMap", sel)
	task.wait(0.5)
	fire("PlayerSelectedGamemode", mode)
	task.wait(1)
	if gameCall(function() return G.data.selectedMapGamemode end) ~= mode then
		fire("PlayerSelectedGamemode", mode)
		task.wait(1)
	end
	waitParty(pad)
	status = "Dungeon: server mode " .. tostring(gameCall(function() return G.data.selectedMapGamemode end))
	if hrp.Parent then hrp.CFrame = CFrame.new(pad.Position + Vector3.new(0, 3, 0)) end
	fire("PlayerQuickstartTeleport")
	notify("Dungeon", "Entering " .. sel)
end

local lastChristmasTry, christmasPad = 0, 0
local function christmasPads(kind)
	local area = workspace.Lobby:FindFirstChild("ChristmasEventLobby")
	local folder = area and area:FindFirstChild("EventTeleporters")
	local pads = {}
	for _, t in ipairs(folder and folder:GetChildren() or {}) do
		local hitbox = t:FindFirstChild("hitbox")
		if hitbox and t.Name:match("^ChristmasEvent" .. kind .. "Teleporter%d+$") then table.insert(pads, hitbox) end
	end
	table.sort(pads, function(a, b) return a:GetFullName() < b:GetFullName() end)
	return pads
end

local function christmasTick()
	local pads = christmasPads(cfg.christmasDiff)
	if #pads == 0 then status = "Christmas: no " .. cfg.christmasDiff .. " teleporters in this lobby" return end
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	status = string.format("Christmas %s: waiting for teleport", cfg.christmasDiff)
	if hold then hold.t = os.clock() end
	if os.clock() - lastChristmasTry < 20 then return end
	lastChristmasTry = os.clock()
	christmasPad = christmasPad % #pads + 1
	waitOnPad(hrp, pads[christmasPad])
	notify("Christmas Map", string.format("%s teleporter %d/%d", cfg.christmasDiff, christmasPad, #pads))
end

local lastFrostTry, frostPad = 0, 0
local function frostJoinTick()
	local pads = christmasPads("Frostvale")
	if #pads == 0 then status = "Frostvale: no teleporters in this lobby" return end
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	status = "Frostvale: waiting for teleport"
	if hold then hold.t = os.clock() end
	if os.clock() - lastFrostTry < 45 then return end
	lastFrostTry = os.clock()
	frostPad = frostPad % #pads + 1
	waitOnPad(hrp, pads[frostPad])
	notify("Frostvale", string.format("Teleporter %d/%d", frostPad, #pads))
end

local frostTick
do
	local FC, A, state, conn, loadedMap, votedStart, waitingAt, waitSig, runOver, lastLeave, overAt
	local function stateSig(s)
		if not s then return "" end
		local n = 0
		for _, u in ipairs(s.units or {}) do n += (u.prestige or 0) * 100 + (u.rank or 0) + (u.options and 1000 or 0) end
		for _, o in pairs(s.shop or {}) do if type(o) == "table" then n += (o.uid or 0) * 7 end end
		return table.concat({ #(s.units or {}), tostring(s.locked), tostring(s.level), tostring(s.xp), tostring(s.blessed), tostring(s.options ~= nil), tostring(s.ballot ~= nil), n }, "|")
	end
	local frostLogs = {}
	getgenv().TD_FROSTLOG = frostLogs
	local function frostLog(s) table.insert(frostLogs, os.date("%H:%M:%S ") .. s) if #frostLogs > 60 then table.remove(frostLogs, 1) end end
	local function frostAct(action, ...)
		if action ~= "Move" then waitingAt, waitSig = os.clock(), stateSig(state) end
		A:FireServer(action, ...)
	end
	local RARITY = { Common = 1, Rare = 2, Legendary = 3, Mythical = 4, Godly = 5, Divine = 6 }
	local CARD_TIER = { Bronze = 1, Silver = 2, Gold = 3, Platinum = 4 }
	local BLESS = { 6, 14, 11, 2, 13, 12, 5, 15, 9, 3, 10, 8, 7, 1, 4 }
	local CURSE = { "BleedingImmunity", "BurningImmunity", "SlowImmunity", "Runner", "Healer", "Explosive", "Shielded", "Tank", "EnemySpeed", "EnemySpawnCount", "TowerRange", "Stealth", "EnemyHealth", "DoubleBosses", "TowerDamage" }
	local GOOD_EFFECT = { [20] = 9, [16] = 9, [18] = 8, [19] = 8, [17] = 8, [21] = 10, [14] = 6, [13] = 5, [12] = 5, [9] = 4, [7] = 3, [2] = 3, [10] = 2, [11] = 2 }
	local function rank(list, v) for i, x in ipairs(list) do if x == v then return #list - i + 1 end end return 0 end


	local path, pathLen = {}, 0
	local valid
	local function loadPath()
		local map = workspace:FindFirstChild("Map")
		local lists = map and map:FindFirstChild("CheckpointLists")
		local list = lists and lists:FindFirstChild("1")
		if not list then return false end
		local pts = {}
		for _, p in ipairs(list:GetChildren()) do if p:IsA("BasePart") then table.insert(pts, p) end end
		table.sort(pts, function(a, b) return tonumber(a.Name) < tonumber(b.Name) end)
		path, pathLen = {}, 0
		for i, p in ipairs(pts) do
			local pos = Vector3.new(p.Position.X, 6, p.Position.Z)
			if i > 1 then pathLen += (pos - path[i - 1].pos).Magnitude end
			path[i] = { pos = pos, d = pathLen }
		end
		valid = FC.Placement(map)
		loadedMap = map
		return #path > 1
	end

	local function progress(pos)
		pos = Vector3.new(pos.X, 6, pos.Z)
		local best, bestD = math.huge, 0
		for i = 1, #path - 1 do
			local a, b = path[i].pos, path[i + 1].pos
			local ab = b - a
			local t = math.clamp((pos - a):Dot(ab) / ab:Dot(ab), 0, 1)
			local dist = (a + ab * t - pos).Magnitude
			if dist < best then best, bestD = dist, path[i].d + ab.Magnitude * t end
		end
		return bestD
	end

	local function pointAt(d)
		d = math.clamp(d, 0, pathLen)
		for i = 1, #path - 1 do
			local a, b = path[i], path[i + 1]
			if d <= b.d then
				local dir = (b.pos - a.pos).Unit
				return a.pos + dir * (d - a.d), dir
			end
		end
		return path[#path].pos, (path[#path].pos - path[#path - 1].pos).Unit
	end

	local function towers() return workspace:FindFirstChild("EntityModels") and workspace.EntityModels:FindFirstChild("Towers") end
	local function towerPos(key)
		local t = towers() and towers():FindFirstChild(tostring(key))
		return t and t.PrimaryPart and t.PrimaryPart.Position
	end

	local function freeSpot(near, dir, skipKey)
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for _, along in ipairs({ 0, -2.5, 2.5, -5, 5, -7.5, 7.5 }) do
			for _, lat in ipairs({ 4.3, -4.3, 4.8, -4.8, 5.5, -5.5, 6.5, -6.5, 8, -8 }) do
				local q = near + dir * along + side * lat
				local v = valid and valid(q)
				if v then
					local ok = true
					for _, t in ipairs(towers() and towers():GetChildren() or {}) do
						if t.Name ~= tostring(skipKey) and t.PrimaryPart and ((v - t.PrimaryPart.Position) * Vector3.new(1, 0, 1)).Magnitude < 4.2 then ok = false break end
					end
					if ok then return v end
				end
			end
		end
	end

	local function frontProgress()
		local em = workspace:FindFirstChild("EntityModels")
		local best
		for _, e in ipairs(em and em.Enemies:GetChildren() or {}) do
			local p = e.PrimaryPart or e:FindFirstChild("HumanoidRootPart")
			if p then
				local d = progress(p.Position)
				if not best or d > best then best = d end
			end
		end
		return best
	end

	local function unitScore(u)
		return (RARITY[u.rarity] or u.tier or 1) * 1e6 + (u.prestige or 1) * 1e4 + (u.damage or 0) / math.max(u.cooldown or 1, 0.1)
	end
	local CARRY = { Killua = 1.4, Gon = 1.4, Megumin = 1.4, ChristmasMegumin = 1.4, Piccolo = 1.4 }
	local function unitDps(u) return (u.damage or 0) / math.max(u.cooldown or 1, 0.1) * (CARRY[u.id] or 1) end
	local function carryOf(units)
		local c
		for _, u in ipairs(units) do
			local rare = (RARITY[u.rarity] or 1) > 1
			local cRare = c and (RARITY[c.rarity] or 1) > 1
			if not c or (rare and not cRare) or (rare == cRare and unitDps(u) > unitDps(c)) then c = u end
		end
		return c
	end
	local function offerTier(o) return RARITY[o.stats and o.stats.rarity] or o.tier or 1 end
	local function offerScore(o)
		local u = FC.Units[o.id] or { Power = 1, Cooldown = 2, Hits = 1 }
		return offerTier(o) * 1e6 + (CARRY[o.id] and 500 or 0) + u.Power * (u.Hits or 1) / u.Cooldown * 1000
	end

	local function cardScore(u, c)
		local s = (CARD_TIER[c.tier] or 0) * 1000
		if c.trait then
			local slow = (u.cooldown or 1) >= 1.5
			local pref = slow and { Majestic = 3, Savior = 2, Sovereign = 4 } or { Gambler = 3, Savior = 2, Sovereign = 4 }
			s += 500 + (pref[c.trait] or 0) * 50
		elseif c.stats then
			local str, agi = (u.attributes or {}).Strength or 0, (u.attributes or {}).Agility or 0
			local v = (c.stats.Strength or 0) * (str <= agi and 120 or 100) + (c.stats.Agility or 0) * (agi < str and 120 or 100)
				+ (c.stats.Luck or 0) * 60 + (c.stats.Intelligence or 0) * 40
			s += 300 + v
		elseif c.effect then
			s += 200 + (GOOD_EFFECT[c.effect] or 0) * 30
		end
		return s
	end

	local function bestIndex(list, score)
		local bi, bs
		for i, v in ipairs(list) do
			local sc = score(v)
			if not bs or sc > bs then bi, bs = i, sc end
		end
		return bi
	end

	local lastMove, lastAct, votedAt, usedUid, moves, swapFor, swapAt = {}, 0, -1, {}, 0, nil, 0
	local function busy() return os.clock() - lastAct < 0.35 or (waitingAt and os.clock() - waitingAt < 2) end
	local function did(msg) lastAct = os.clock() frostLog(msg) end

	local function picks(s)
		for _, u in ipairs(s.units) do
			if u.options and #u.options > 0 then
				local i = bestIndex(u.options, function(c) return cardScore(u, c) end)
				frostAct("Train", u.key, i, u.rank)
				local c = u.options[i]
				did("card " .. u.id .. " " .. tostring(c.tier) .. " " .. tostring(c.trait or c.effect or next(c.stats or {})))
				return true
			end
		end
		if s.options and #s.options > 0 then
			local i = bestIndex(s.options, function(b) return rank(BLESS, b) end)
			frostAct("Choose", i, nil, s.blessed or s.checkpoint)
			did("blessing " .. tostring(FC.Boosts[s.options[i]] and FC.Boosts[s.options[i]][1]))
			return true
		end
		if s.ballot and #s.ballot > 0 and votedAt ~= s.checkpoint then
			local i = bestIndex(s.ballot, function(c) return rank(CURSE, FC.Curses[c] and FC.Curses[c][1] or c) end)
			frostAct("Vote", i, nil, s.checkpoint)
			votedAt = s.checkpoint
			did("vote curse " .. tostring(s.ballot[i]))
			return true
		end
	end

	local function shopTick(s)
		local units, cash = s.units, s.cash
		local offers = {}
		for _, o in pairs(s.shop or {}) do if type(o) == "table" and o.uid and not usedUid[o.uid] then table.insert(offers, o) end end

		local ownedIds, lowest = {}, math.huge
		local carryNow = carryOf(units)
		for _, u in ipairs(units) do
			ownedIds[u.id] = true
			if u ~= carryNow then lowest = math.min(lowest, RARITY[u.rarity] or 1) end
		end
		if swapFor and ownedIds[swapFor] then swapFor = nil end
		local bigUpgrade = false
		if #units >= s.limit then
			for _, o in ipairs(offers) do
				if not ownedIds[o.id] and offerTier(o) >= 4 and offerTier(o) > lowest then bigUpgrade = true end
			end
		end

		for _, o in ipairs(bigUpgrade and {} or offers) do
			for _, u in ipairs(units) do
				if u.id == o.id and (u.prestige or 1) < FC.MaxPrestige and o.cost > cash and (RARITY[u.rarity] or 1) >= 3 then
					if not s.locked then
						frostAct("Lock", true, nil, s.checkpoint)
						did("lock shop, saving to prestige " .. o.id)
					end
					return
				end
				if u.id == o.id and (u.prestige or 1) < FC.MaxPrestige and o.cost <= cash then
					frostAct("Buy", o.uid, u.key, s.checkpoint)
					usedUid[o.uid] = true
					did("prestige " .. o.id)
					return
				end
			end
		end

		table.sort(offers, function(a, b) return offerScore(a) > offerScore(b) end)
		local best = offers[1]
		local front = frontProgress() or 12
		if #units < s.limit then
			local have = {}
			for _, u in ipairs(units) do have[u.id] = true end
			if swapFor and os.clock() - swapAt < 40 then
				for _, o in ipairs(offers) do
					if o.id == swapFor then
						if o.cost > cash then return end
						local near, dir = pointAt(front + 3)
						local spot = freeSpot(near, dir)
						if not spot then return end
						frostAct("Buy", o.uid, spot, s.checkpoint)
						did("buy " .. o.id .. " $" .. o.cost)
						return
					end
				end
			end
			swapFor = nil
			for _, o in ipairs(offers) do
				if o.cost <= cash and not have[o.id] then
					local near, dir = pointAt(front + 3)
					local spot = freeSpot(near, dir)
					if spot then
						frostAct("Buy", o.uid, spot, s.checkpoint)
						usedUid[o.uid] = true
						did("buy " .. o.id .. " $" .. o.cost)
						return
					end
				end
			end
			return
		end

		local carry = carryOf(units)
		local worst
		for _, u in ipairs(units) do
			if (u ~= carry or #units == 1) and (not worst or unitScore(u) < unitScore(worst)) then worst = u end
		end
		local top = 0
		for _, u in ipairs(units) do top = math.max(top, RARITY[u.rarity] or u.tier or 1) end
		local owned = false
		for _, u in ipairs(units) do if best and u.id == best.id then owned = true end end
		local upgrade = best and worst and not owned and offerTier(best) > (RARITY[worst.rarity] or worst.tier or 1)
		local save = upgrade and (offerTier(best) > top or offerTier(best) >= 3)
		if upgrade and (save or cash + (worst.refund or 0) >= best.cost) then
			if cash + (worst.refund or 0) >= best.cost then
				frostAct("Sell", worst.key, nil, s.checkpoint)
				swapFor, swapAt = best.id, os.clock()
				did("sell " .. worst.id .. " for " .. best.id)
				return
			elseif not s.locked then
				frostAct("Lock", true, nil, s.checkpoint)
				did("lock shop, saving for " .. best.id)
				return
			end
			return
		end
		if s.locked then frostAct("Lock", false, nil, s.checkpoint) did("unlock shop") return end

		if carry and carry.price and carry.price > 0 and carry.price <= cash then
			frostAct("Forge", carry.key, nil, s.checkpoint)
			did("level carry " .. carry.id .. " $" .. carry.price)
			return
		end
		local cheapest
		for _, u in ipairs(units) do
			if u.price and u.price > 0 and u.price <= cash and (not cheapest or u.price < cheapest.price) then cheapest = u end
		end
		if cheapest and cheapest.price <= math.max(60, cash * 0.5) then
			frostAct("Forge", cheapest.key, nil, s.checkpoint)
			did("level " .. cheapest.id .. " $" .. cheapest.price)
			return
		end
		if cash >= FC.XPPrice + 100 and FC.Levels[s.level + 1] then
			frostAct("BuyXP", nil, nil, s.checkpoint)
			did("buy xp, level " .. s.level)
			return
		end
		if cash >= FC.RefreshPrice + 400 then
			frostAct("Refresh", nil, nil, s.checkpoint)
			did("refresh shop")
		end
	end

	local function moveTick(s)
		local front = frontProgress()
		if not front then return end
		local list = {}
		for _, u in ipairs(s.units) do table.insert(list, u) end
		table.sort(list, function(a, b) return (a.range or 10) < (b.range or 10) end)
		for i, u in ipairs(list) do
			local cur = towerPos(u.key)
			if cur and os.clock() - (lastMove[u.key] or 0) > 0.8 then
				local lead = math.min((u.range or 10) * 0.4, 5)
				local near, dir = pointAt(front + lead - (i - 1) * 4.5)
				if ((cur - near) * Vector3.new(1, 0, 1)).Magnitude > (u.range or 10) * 0.6 then
					local spot = freeSpot(near, dir, u.key)
					if spot then
						frostAct("Move", u.key, spot, s.checkpoint)
						lastMove[u.key] = os.clock()
					end
				end
			end
		end
	end

	frostTick = function()
		A = A or RS:FindFirstChild("FrostvaleAction")
		if not A then status = "Frostvale: loading the run" return end
		FC = FC or require(RS:WaitForChild("FrostvaleConfig"))
		if not conn then
			conn = A.OnClientEvent:Connect(function(s)
				state = s
				if waitingAt and stateSig(s) ~= waitSig then waitingAt = nil end
			end)
			gameCall(function() G.OnNetworkEvent("Gameover", function() runOver = true end) end)
			A:FireServer("Sync", nil, nil, 0)
		end
		if runOver or isGameOver() then
			overAt = overAt or os.clock()
			local again = cfg.frostReplay and os.clock() - overAt < 40
			status = again and "Frostvale: run over, starting another one" or "Frostvale: run over, going back to the lobby"
			if os.clock() - (lastLeave or 0) > (again and 60 or 3) then
				lastLeave = os.clock()
				fire(again and "PlayerVoteReplay" or "PlayerVoteReturn")
			end
			return
		end
		if workspace:FindFirstChild("Map") ~= loadedMap and not loadPath() then status = "Frostvale: loading the map" return end
		local vote = gameCall(function() return G.root.matchStartActive and G.root.matchStartVoteId end)
		if vote and votedStart ~= vote then votedStart = vote fire("PlayerVoteToStartMatch", vote) end
		local s = state
		if not s then status = "Frostvale: waiting for the run" return end
		status = string.format("Frostvale wave %d  ·  %d/%d units  ·  $%d", s.wave or 0, #s.units, s.limit or 0, s.cash or 0)
		moveTick(s)
		if busy() then return end
		if picks(s) then return end
		shopTick(s)
	end
end

local claimSent = {}
local function claimOnce(key, label, ...)
	if os.clock() - (claimSent[key] or -60) < 30 then return end
	claimSent[key] = os.clock()
	fire(...)
	notify("Claimed", label)
	task.wait(0.4)
end

local function claimTick()
	local data = G.data
	local function each(list, f) if list then for k in list:Pairs() do f(k, list[k]) end end end
	local function try(key, f)
		if not cfg[key] then return end
		local ok, e = pcall(f)
		fixIdentity()
		if not ok then getgenv().TD_LASTERR = "claim: " .. tostring(e) end
	end
	try("claimGifts", function()
		local gm = G.GiftManager
		local tr = gm and gm:GetPrimaryTrack()
		if not tr then return end
		local id = tr.Config.TrackId
		if gm:CanClaim(data, tr) then claimOnce("gift" .. id, "Daily gift", "PlayerClaimGift", id) end
		for i in ipairs(tr:GetStreakRewards()) do
			if gm:CanClaimStreak(data, tr, i) then claimOnce("streak" .. i, "Gift streak reward " .. i, "PlayerClaimGiftStreak", id, i) end
		end
	end)
	try("claimAttendance", function()
		local am = G.AttendanceManager
		local tr = am and am:GetActiveTrack()
		if not tr then return end
		for i = 1, tr:GetTierCount() do
			if am:CanClaimTier(data, tr, i) then claimOnce("att" .. i, "Attendance reward " .. i, "PlayerClaimAttendanceTier", i) end
		end
	end)
	try("claimCalendar", function()
		local cm = G.CalendarManager
		local tr = cm and cm:GetActiveTrack()
		if not tr then return end
		for d = 1, tr:GetDayCount() do
			if cm:CanClaimDay(data, tr, d) then claimOnce("cal" .. d, "Calendar day " .. d, "PlayerClaimCalendarReward", d) end
		end
	end)
	try("claimQuests", function()
		each(data.questboardSlots, function(k, s)
			if not s.claimed and (s.times or 0) >= (s.neededTimes or math.huge) then
				claimOnce("qb" .. k, "Quest board quest", "PlayerClaimQuestboardSlot", tonumber(k))
			end
		end)
	end)
	try("claimPass", function()
		for _, kind in ipairs({ "daily", "weekly" }) do
			each(data.battlepassQuests[kind], function(_, q)
				if q.completed and not q.claimed then claimOnce("bpq" .. q.uiId, "Battle pass quest", "BPQ_Claim", kind, q.uiId) end
			end)
		end
	end)
	try("claimPass", function()
		local passes = data:GetBattlepasses()
		for _, id in ipairs({ "ChristmasBattlepass26", "MainBattlepass" }) do
			local bp = passes[id]
			if bp then bp:SetFallback(G.Item.Battlepass[id]) end
			local premium = bp and select(2, pcall(function() return data:HasBattlepassPremium(id) end)) == true
			local ready = false
			for i = 1, bp and bp:GetLevel() or 0 do
				for _, p in ipairs(premium and { false, true } or { false }) do
					if not bp:IsRewardClaimed(i, p) and bp:GetRewardForLevel(i, p) then ready = true end
				end
			end
			if ready then claimOnce("bp" .. id, "Battle pass rewards", "PlayerClaimAllRewards", id) end
		end
	end)
	try("claimLevels", function()
		for _, range in ipairs({ { 5, 150, 5 }, { 152, 200, 2 } }) do
			for lvl = range[1], math.min(range[2], data.level), range[3] do
				if not data.levelRewardsClaimed[tostring(lvl)] then claimOnce("levels", "Level rewards", "PlayerClaimAllLevelRewards") return end
			end
		end
	end)
	try("claimPerks", function()
		local day = os.date("!*t")
		local free = data.BlackmarketDaily and data.BlackmarketDaily.PerkReroll
		if free and free.date == string.format("%04d-%02d-%02d", day.year, day.month, day.day + 2) and (free.count or 0) >= 1 then return end
		if os.clock() - (claimSent.perks or -600) < 600 then return end
		claimOnce("perks", "Free perk rerolls", "PlayerBuyBlackmarketConsumable", "PerkReroll", 5)
	end)
	try("claimGuide", function()
		each(data.storyQuestData.quests, function(k, q)
			if q.hasCompleted and not q.hasClaimed then claimOnce("guide" .. k, "Guidebook quest", "PlayerClaimStoryQuest", k) end
		end)
	end)
	try("claimPresent", function()
		local present = workspace.Lobby:FindFirstChild("ChristmasPresent")
		local box = present and present:FindFirstChild("Box")
		local prompt = box and box:FindFirstChild("Claim")
		local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
		if not (prompt and prompt.Enabled and hrp and fireproximityprompt) then return end
		if os.clock() - (claimSent.present or -60) < 30 then return end
		claimSent.present = os.clock()
		local held = hold
		hold = nil
		local back = hrp.CFrame
		standOn(hrp, box)
		task.wait(0.6)
		fireproximityprompt(prompt)
		task.wait(1)
		if hrp.Parent then hrp.AssemblyLinearVelocity = Vector3.zero hrp.CFrame = back end
		if held and not hold then held.t = os.clock() hold = held end
		notify("Claimed", "Christmas Present")
	end)
end

local lastSpeedTry, speedTries = 0, 0
local function speedTick()
	local fastest = gameCall(function() return G.Item.Gamepass.GameSpeed3x:IsOwnedBy(G.player) end) and 2 or 1.5
	local want = tonumber(cfg.gameSpeed) or fastest
	if (gameCall(function() return G.root.gameSpeedMultiplier end) or 1) == want then speedTries = 0 return end
	if os.clock() - lastSpeedTry < (speedTries < 3 and 5 or 60) then return end
	lastSpeedTry = os.clock()
	speedTries += 1
	fire("ClientRequestGameSpeed", tostring(want))
end

local summonNote = "Off"
local function banners()
	return gameCall(function()
		local found = {}
		for _, b in G.Item.Banner:GetSelectableBanners() do
			if b:IsUnlocked(G.data) and not b:IsExpired(G.data) and G.data.level >= (b.MinLevel or 0) and G.data.level <= (b.MaxLevel or math.huge) and b:GetSpinCost(1) then table.insert(found, b) end
		end
		table.sort(found, function(a, b) return tostring(a.DisplayName) < tostring(b.DisplayName) end)
		return found
	end) or {}
end
local function currencyName(id) return gameCall(function() return G.Item.Currency[id].DisplayName end) or tostring(id) end
local function summonTick()
	local n = cfg.summonAmount
	local banner
	for _, b in ipairs(banners()) do if b.Id == cfg.summonBanner then banner = b end end
	if not banner then summonNote = "Pick an open banner" return end
	local price, currency = banner:GetSpinCost(n), banner:GetSpinCurrency()
	local have = G.data:GetItemAmount(currency) or 0
	if not price then summonNote = "This banner has no x" .. n .. " summon" return end
	if have < price or have - price < cfg.summonKeep then summonNote = "Not enough " .. currencyName(currency) return end
	if G.data:GetInventoryLimit() - G.data:GetInventoryCount() < n then summonNote = "Inventory full" return end
	if banner.RequiresActivation and (G.data.bannerSpinsLeft[banner.Id] or banner.AutoActivate and banner.SpinCap or 0) < n then summonNote = "Not enough spins left on this banner" return end
	if G.TowerShopManager.animating then return end
	summonNote = "Summoning x" .. n
	fire("PlayerRequestBannerPull", banner.Id, n)
end


local ended = false
local lastFloor
local guideActivity, guideLobbyTick
do
	local tried, lastTower = {}, -60
	local function classOf(v) return G.Item:FromId(v.classId) end
	local function owned(kind)
		local found = {}
		for id, v in G.data.objectInventory:Pairs() do
			local c = classOf(v)
			if c and c:Is(kind) then table.insert(found, { id = id, v = v, c = c }) end
		end
		return found
	end
	local function towers()
		local found = owned(G.Tower)
		for _, t in ipairs(found) do
			t.value = t.v:GetGoldSellValue() or 0
			t.spare = not t.v.isFavorite and not t.v:IsEquipped(G.data)
		end
		table.sort(found, function(a, b) return a.value < b.value end)
		return found
	end
	local function canLevel(t) return t.v:GetLevel() < t.v:GetMaxTowerLevel() end
	local function goku()
		for _, t in ipairs(towers()) do if t.v.classId == "Goku" then return t end end
	end
	local function usePrompt(part, prompt)
		local hrp = myRoot()
		if not (hrp and part and prompt and fireproximityprompt) then return false end
		local back = hrp.CFrame
		hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 4))
		task.wait(0.8)
		fireproximityprompt(prompt)
		task.wait(1)
		if hrp.Parent then hrp.CFrame = back end
		return true
	end
	local function promptIn(root)
		local prompt = root and root:FindFirstChildWhichIsA("ProximityPrompt", true)
		local part = prompt and prompt:FindFirstAncestorWhichIsA("BasePart")
		return part, prompt
	end
	local function goldBanner()
		local pick
		for _, b in ipairs(banners()) do
			if b:GetSpinCurrency() == "Credit" and (not pick or b.Id == "GoldAmateurBanner") then pick = b end
		end
		return pick
	end
	local function summonTen()
		local b = goldBanner()
		local price = b and b:GetSpinCost(10)
		if not price or G.data:GetItemAmount("Credit") < price or G.data:GetInventoryLimit() - G.data:GetInventoryCount() < 10 then return false end
		fire("PlayerRequestBannerPull", b.Id, 10)
		return true
	end
	local function affordable(need)
		for id, n in pairs(need.currency or {}) do if G.data:GetItemAmount(id) < n then return false end end
		for id, n in pairs(need.materials or {}) do if G.data:GetMaterialAmount(id) < n then return false end end
		return not need.objects
	end

	local actions = {
		SelectStarterUnit = function() fire("ClientPickStarterUnit", 2) return true end,
		FavoriteTower = function()
			local all = towers()
			if #all == 0 then return false end
			fire("PlayerSetTowerFavorite", all[#all].id, true)
			return true
		end,
		MorphTower = function()
			local all = towers()
			if #all == 0 then return false end
			fire("PlayerTransformIntoUnit", all[#all].id)
			return true
		end,
		CreateLoadout = function()
			for i = 1, 5 do
				local slot = G.data.loadouts[tostring(i)]
				local used = false
				if slot then for _ in slot:Pairs() do used = true break end end
				if not used then fire("PlayerUpdateLoadout", i) return true end
			end
			return false
		end,
		OpenCrate = function()
			local crate = owned(G.Item.Crate)[1]
			if not crate then return false end
			fire("PlayerOpenCrate", crate.id, 1)
			return true
		end,
		SummonTower = summonTen,
		MergeTower = function()
			local seen = {}
			for _, t in ipairs(towers()) do
				local first = seen[t.v.classId]
				if first and (first.spare and first.value <= 100 or t.spare and t.value <= 100) and first.v:GetPrestige() < 6 and t.v:GetPrestige() < 6 then
					local keep, used = t, first
					if not used.spare or used.value > 100 then keep, used = first, t end
					fire("PlayerMergeTowers", keep.id, used.id)
					return true
				end
				seen[t.v.classId] = first or t
			end
			return summonTen()
		end,
		RerollTower = function()
			for _, t in ipairs(towers()) do
				if t.spare and G.data:GetItemAmount("RerollToken") >= t.v:GetRerollCost() then
					gameCall(function() G.Invoke("PlayerRerollTower", t.id) end)
					return true
				end
			end
			return false
		end,
		SacrificeTower = function()
			for _, t in ipairs(towers()) do
				if t.spare and t.value <= 100 and not t.v.broken then fire("PlayerSacrificeTower", t.id) return true end
			end
			return false
		end,
		ClaimLevelRewards = function() fire("PlayerClaimAllLevelRewards") return true end,
		OpenLeaderboardRewards = function() return usePrompt(promptIn(workspace.Lobby.Leaderboards.InfiniteTower)) end,
		PurchaseElementalDust = function()
			if G.data:GetMaterialAmount("ElementalOrb") < 2 then return false end
			fire("PlayerConvertElementalDust")
			return true
		end,
		CraftLuckPotion = function()
			local potion = G.Item.Currency.BannerLuckPotion
			if not affordable(potion.CraftingRequirements) or G.data:GetItemAmount("ElementalDust") < potion.DustCost then return false end
			fire("PlayerBrewPotion", "BannerLuckPotion")
			return true
		end,
		CraftArtifact = function()
			for id, c in pairs(G.Item.Artifact) do
				local need = type(c) == "table" and type(id) == "string" and rawget(c, "CraftingRequirements")
				if need and not (need.materials and (need.materials.SenzuBeans or need.materials.Capsules))
					and not (c.RequiresRecipe and not G.data.recipesLearnt[c.Id]) and affordable(need) then
					fire("PlayerCraftArtifact", c.Id, 2)
					return true
				end
			end
			return false
		end,
		RefineArtifact = function()
			for _, a in ipairs(owned(G.Item.Artifact)) do
				if not a.v.isFavorite and G.data:GetItemAmount("PerkReroll") >= 1 then fire("PlayerRerollArtifact", a.id) return true end
			end
			return false
		end,
		VisitDungeonStore = function() return usePrompt(promptIn(workspace.Lobby.DungeonLobby.DungeonStoreNPC)) end,
		ExchangeMaterials = function()
			local best, most
			for id, n in G.data.materialInventory:Pairs() do
				local m = G.Item.Collectables.Materials[id]
				if m and m.CanExchange and id ~= "SenzuBeans" and id ~= "Capsules" and id ~= "ElementalOrb" and n > (most or 0) then best, most = id, n end
			end
			if not best then return false end
			fire("PlayerExchangeMaterials", { [best] = 1 })
			return true
		end,
		ClaimDungeonPoolReward = function() fire("PlayerClaimDungeonReward") return true end,
		UnlockTraining = function()
			if G.data:GetItemAmount("Credit") < 100000 then return false end
			fire("PlayerUnlockTowerTraining")
			return true
		end,
		AssignTrainingTower = function()
			local all = towers()
			for i = #all, 1, -1 do if canLevel(all[i]) then fire("PlayerSelectTrainingTower", all[i].id) return true end end
			return false
		end,
		UseEXPTome = function()
			local target = goku()
			if not (target and canLevel(target)) then
				for _, t in ipairs(towers()) do if canLevel(t) then target = t end end
			end
			if not (target and canLevel(target)) then return false end
			for _, id in ipairs({ "EXPTome", "EXPTome2", "EXPTome3" }) do
				if G.data:GetItemAmount(id) >= 1 then fire("PlayerUseEXPTome", target.id, 1, id) return true end
			end
			return false
		end,
		EvolveGoku = function()
			local g = goku()
			if not g then return false end
			if g.v:CanEvolve(G.data, "GokuEvolution1", false) then fire("PlayerEvolveUnit", g.id, "GokuEvolution1", false) return true end
			for id, n in pairs({ SenzuBeans = 250, Capsules = 150 }) do
				local m = G.Item.Collectables.Materials[id]
				if G.data:GetMaterialAmount(id) < n and G.data:GetItemAmount("DungeonToken") >= m:GetMaterialCost() * m:GetSellAmount() then
					fire("PlayerPurchaseDungeonItem", id, "Material")
					return true
				end
			end
			return false
		end,
	}
	for quest, item in pairs({ BuySenzuBeans = "SenzuBeans", BuyCapsules = "Capsules" }) do
		actions[quest] = function()
			local m = G.Item.Collectables.Materials[item]
			if G.data:GetItemAmount("DungeonToken") < m:GetMaterialCost() * m:GetSellAmount() then return false end
			fire("PlayerPurchaseDungeonItem", item, "Material")
			return true
		end
	end
	local activities = {
		DefeatMap1 = "kame", DefeatMapStory = "story", KillsStory = "story", ReachLevel = "level",
		CatchFish = "fish", CollectUniqueFish = "fish", ObtainElementalOrb = "fish", PurchaseElementalDust = "fish",
		BeatInfinityCastle = "tower", KillsInfiniteTower = "tower",
		DefeatFloor1 = "dungeon", ClaimDungeonPoolReward = "dungeon", BuySenzuBeans = "dungeon", BuyCapsules = "dungeon", EvolveGoku = "dungeon",
	}

	local function openQuests()
		local store = G.data.storyQuestData
		local quests = require(RS.Managers.BeginnerQuestsManager.Quests).phases
		local open = {}
		if store.quests["10_3"] and store.quests["10_3"].hasCompleted then return open, true end
		for phase = 1, 10 do
			if phase == 1 or store.unlockedPhases[tostring(phase)] then
				for i, q in ipairs(quests[phase].quests) do
					local mine = store.quests[phase .. "_" .. i]
					if not (mine and mine.hasCompleted) then table.insert(open, { phase = phase, q = q }) end
				end
			end
		end
		return open, false
	end
	local function outOfFish()
		local limit = gameCall(function() return G.Item.Gamepass.MoreFishing:IsOwnedBy(G.player) end) and 200 or 100
		return (gameCall(function() return G.data.recentFishCaught end) or 0) >= limit
	end

	guideActivity = function()
		if not cfg.autoGuide then return end
		return gameCall(function()
			local want = {}
			for _, o in ipairs((openQuests())) do
				local a = activities[o.q.id]
				if a and not want[a] then want[a] = o end
			end
			for _, a in ipairs({ "fish", "kame", "story", "tower", "dungeon", "level" }) do
				local usable = want[a] and not (a == "fish" and outOfFish()) and not (a == "dungeon" and G.data.level < 70)
				if usable then return a end
			end
			return "level"
		end)
	end

	local function equipBest()
		if G.data:IsHotbarFull() then return end
		local used, all = {}, towers()
		for _, t in ipairs(all) do if t.v:IsEquipped(G.data) then used[t.v.classId] = true end end
		for i = #all, 1, -1 do
			if not used[all[i].v.classId] then fire("PlayerEquipTower", all[i].id) task.wait(0.4) return end
		end
	end

	guideLobbyTick = function()
		local ok, open, done = pcall(openQuests)
		if not ok then status = "Guidebook: reading quests" return true end
		if done then status = "Guidebook: Goku evolved, all done" return false end
		pcall(equipBest)
		for k, q in G.data.storyQuestData.quests:Pairs() do
			if q.hasCompleted and not q.hasClaimed and os.clock() - (tried[k] or -60) > 10 then
				tried[k] = os.clock()
				fire("PlayerClaimStoryQuest", k)
				task.wait(0.6)
				status = "Guidebook: claiming"
				return true
			end
		end
		for _, o in ipairs(open) do
			local id = o.q.id
			local action = actions[id] or id:match("^QuickTeleport") and function() fire("PlayerUsedQuickTeleport", (id:gsub("^QuickTeleport", ""))) return true end
			if action and (o.phase < 8 or G.data.level >= 70) and os.clock() - (tried[id] or -60) > 25 then
				tried[id] = os.clock()
				status = "Guidebook " .. o.phase .. ": " .. o.q.desc
				local worked, sent = pcall(action)
				if not worked then getgenv().TD_LASTERR = "guide " .. id .. ": " .. tostring(sent) end
				if worked and sent then task.wait(2) return true end
			end
		end
		local activity = guideActivity()
		if activity == "fish" then
			status = "Guidebook: fishing"
		elseif activity == "tower" then
			status = "Guidebook: entering the Tower"
			if os.clock() - lastTower > 30 then
				lastTower = os.clock()
				usePrompt(promptIn(workspace.Lobby.InfiniteTowerTeleporter))
			end
		elseif activity == "dungeon" then
			dungeonLobbyTick()
		elseif not storyDone() and not (activity == "kame" and gameCall(function() return G.Item.Stage.Tutorial:IsMapCleared(G.data, "KameIsland") end)) then
			storyLobbyTick()
		elseif activity == "level" and G.data.level >= 70 then
			dungeonLobbyTick()
		else
			status = "Guidebook: playing Kame Island"
			if os.clock() - lastStoryTry > 30 then
				lastStoryTry = os.clock()
				startClassic("Casual", "KameIsland", "NormalDifficulty", 10)
			end
		end
		return true
	end
end

local lastUpgradeSetting = -60
local function autoUpgradeTick()
	if cfg.mode ~= "auto" or not cfg.autoPlace or os.clock() - lastUpgradeSetting < 30 then return end
	if gameCall(function() return G.data.settings.toggleAutoUpgrade end) == true then return end
	lastUpgradeSetting = os.clock()
	fire("PlayerSetSetting", "toggleAutoUpgrade", true)
end

local END_VOTES = { replay = "PlayerVoteReplay", next = "PlayerVoteNext", lobby = "PlayerVoteReturn" }
local END_NAMES = { replay = "Replay", next = "Next", none = "nothing", lobby = "return to lobby" }
local endVoteAt, endStart, gameoverVotes = 0, 0, nil

gameCall(function() G.OnNetworkEvent("GameoverVote", function(votes) gameoverVotes = votes end) end)
local function myEndVote()
	if type(gameoverVotes) ~= "table" then return false end
	for _, voters in pairs(gameoverVotes) do
		if type(voters) == "table" then
			for k, v in pairs(voters) do
				if v == lp or k == lp or v == lp.UserId or k == lp.UserId or tostring(v) == tostring(lp.UserId) or tostring(k) == tostring(lp.UserId) then return true end
			end
		end
	end
	return false
end

local function replaysExhausted()
	return gameCall(function()
		if G.gamemode == "InfiniteTower" or G.isDungeon or G.Item.Gamemode.Classic:HasUnlimitedReplays() then return false end
		return (G.root.serverData.replayTimes or 0) >= 4
	end) == true
end

local rejoinTries, lastRejoin = 0, -60
local function rejoinTick()
	local prompt = gameCall(function() return G.mainGui.MainFrames.MatchRejoinPrompt end)
	if not (cfg.autoRejoin and prompt and prompt.Visible) then return false end
	status = "Going back to the match you were disconnected from"
	if os.clock() - lastRejoin < 15 then return true end
	lastRejoin = os.clock()
	rejoinTries += 1
	if rejoinTries > 2 then
		fire("PlayerDenyPreviousMatchTeleport")
		prompt.Visible = false
		G.mainGui.HUD.Visible = true
		return false
	end
	fire("PlayerRequestPreviousMatchTeleport")
	return true
end

local function step()
	if not cfg.enabled then status = "Paused" return end
	if not inMatch() and not workspace:FindFirstChild("Lobby") then status = "Go to the lobby to farm" return end
	if G.gamemode == "ChristmasRun" then
		speedTick()
		if cfg.frostvale then frostTick() else status = "Frostvale: turn on Auto Frostvale in Christmas" end
		return
	end
	if not inMatch() then
		if rejoinTick() then return
		elseif partyTick() then return
		elseif cfg.autoGuide and guideLobbyTick() then return
		elseif cfg.autoStory and not storyDone() then storyLobbyTick()
		elseif cfg.autoBounty then bountyLobbyTick()
		elseif claimBounty() then return
		elseif cfg.autoDungeon then dungeonLobbyTick()
		elseif cfg.christmas then christmasTick()
		elseif cfg.frostvale then frostJoinTick()
		else status = "In lobby: join a match" end
		return
	end
	if G.gamemode == "InfiniteTower" and not cfg.infTower and guideActivity() ~= "tower" and not G.gameover then status = "Infinite Tower: enable it in Main" return end
	if G.gamemode ~= "Battlemode" then speedTick() end
	dragoAutoTick()
	autoUpgradeTick()

	local floor = gameCall(function() return G.root.currentFloor end)
	if floor ~= lastFloor then
		if lastFloor then
			bad, noSpot, abilityTries = {}, {}, {}
			replay = { i = 1, ents = {}, tries = 0 }
		end
		lastFloor = floor
	end

	if recording and slotKey() ~= recKey then stopRecording() end
	recordPaths()
	if isGameOver() then
		stopRecording()

		local action = (bountyActive() or onBountyMap()) and "lobby" or cfg.endAction

		if cfg.autoStory and isStory() then
			local won = gameCall(function() return G.root.roundStats.health > 0 end)
			action = not won and "replay" or gameCall(function() return G.Item.Gamemode.Classic:GetNextTutorialMap() end) and "next" or "lobby"
		end
		if cfg.autoDungeon and G.isDungeon then
			local won = gameCall(function() return G.root.roundStats.health > 0 end)
			action = (won and (dungeonFloor() or 0) < cfg.dungeonStop) and "replay" or "lobby"
		end

		local want = guideActivity()
		if want and G.gamemode ~= "Battlemode" and not cfg.autoDungeon then
			local won = gameCall(function() return G.root.roundStats.health > 0 end)
			local playing = G.isDungeon and "dungeon" or G.gamemode == "InfiniteTower" and "tower" or "story"
			if want == "level" then want = playing end
			if want ~= playing then action = "lobby"
			elseif playing == "dungeon" then action = won and (dungeonFloor() or 0) < cfg.dungeonStop and "replay" or "lobby"
			elseif playing == "tower" then action = "replay"
			elseif not isStory() then action = "replay" end
			if isStory() then action = want ~= playing and "lobby" or not won and "replay" or gameCall(function() return G.Item.Gamemode.Classic:GetNextTutorialMap() end) and "next" or "lobby" end
		end

		local roundOver = gameCall(function() return G.mainGui.MainFrames.RoundOver end)
		if action == "next" and roundOver and roundOver.Visible and not (roundOver:FindFirstChild("Next") and roundOver.Next.Visible) then
			action = "replay"
		end
		if action == "replay" and replaysExhausted() then action = "lobby" end
		if not ended then
			ended, endVoteAt, endStart, gameoverVotes = true, os.clock() + 1, os.clock(), nil
			cfg.stats.matches += 1
			if gameCall(function() return G.root.roundStats.health > 0 end) then cfg.stats.wins += 1 end
			save()
		end

		if END_VOTES[action] and os.clock() >= endVoteAt and not myEndVote()
			and (roundOver == nil or roundOver.Visible or os.clock() - endStart > 10) then
			fire(END_VOTES[action])
			notify("Match over", "Voted: " .. END_NAMES[action])
			endVoteAt = os.clock() + 5
		end
		status = "Match over → " .. END_NAMES[action]
		return
	end
	if ended then

		ended = false
		bad, noSpot, abilityTries = {}, {}, {}
		replay = { i = 1, ents = {}, tries = 0 }
	end

	local recordUnknown = cfg.unknownMap == "record" and not bountyActive()
	if cfg.mode == "recorded" and recordUnknown and canRecord and not recording and not cfg.recordings[slotKey()]
		and (not gameStarted() or wave() <= 1) then
		startRecording()
	end
	if not gameStarted() then
		status = recording and string.format("⏺ Recording (before start)… %d steps", #recSteps) or "Waiting for start"

		if cfg.autoStart then fire("PlayerVoteToStartMatch", gameCall(function() return G.root.matchStartVoteId end)) task.wait(2) end
		return
	end
	abilityTick()
	pathTick()
	if recording then
		status = string.format("⏺ Recording… %d steps", #recSteps)
	elseif cfg.mode == "recorded" and cfg.recordings[slotKey()] then
		local rec = cfg.recordings[slotKey()]
		replayTick()
		if replay.i > #rec then dragonTick() end
	elseif cfg.mode == "recorded" and recordUnknown then
		status = "Map not recorded: will record next match"
	elseif not (cfg.autoPlace and placeTick()) then
		local placed = next(myTowers()) or #myPhantoms() > 0
		status = placed and "Everything placed ✔" or not cfg.autoPlace and "Auto place is off (Units)" or #pathSpots() == 0 and "Auto can't read this map: record it" or "No unit could be placed: check Units"
		dragonTick()
	end
end

local queue = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)

if queue and not getgenv().TD_QUEUED then
	getgenv().TD_QUEUED = true

	pcall(queue, 'getgenv().EzeDiscordShown = true if isfile and isfile("td_macro.lua") then loadstring(readfile("td_macro.lua"))() else loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/UTD/eze_hub_utd.lua"))() end')
end

local function startUi()
	local C = {
		panel = Color3.fromRGB(6, 10, 20), bg = Color3.fromRGB(19, 29, 54), side = Color3.fromRGB(10, 16, 32), card = Color3.fromRGB(13, 21, 40),
		hover = Color3.fromRGB(30, 45, 80), line = Color3.fromRGB(42, 58, 96),
		text = Color3.fromRGB(238, 244, 255), sub = Color3.fromRGB(139, 157, 189), mute = Color3.fromRGB(100, 115, 145),
		accent = Color3.fromRGB(47, 123, 255), accent2 = Color3.fromRGB(79, 209, 255),
		on = Color3.fromRGB(74, 222, 128), off = Color3.fromRGB(8, 13, 26), red = Color3.fromRGB(239, 68, 90), gold = Color3.fromRGB(245, 190, 80),
	}
	local FONT, BOLD, BLACK = Enum.Font.Gotham, Enum.Font.GothamBold, Enum.Font.GothamBlack

	local function new(class, props, parent)
		local o = Instance.new(class)
		for k, v in pairs(props) do o[k] = v end
		o.Parent = parent
		return o
	end
	local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
	local function outline(o, color) return new("UIStroke", { Color = color or C.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o) end
	local function list(o, gap) return new("UIListLayout", { Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder }, o) end
	local function tween(o, p, t) TweenService:Create(o, TweenInfo.new(t or 0.16, Enum.EasingStyle.Quad), p):Play() end
	local function text(parent, props)
		local base = { BackgroundTransparency = 1, TextColor3 = C.text, Font = FONT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center }
		for k, v in pairs(props) do base[k] = v end
		return new("TextLabel", base, parent)
	end
	local function hoverable(btn, normal)
		bind(btn.MouseEnter:Connect(function() tween(btn, { BackgroundColor3 = C.hover }) end))
		bind(btn.MouseLeave:Connect(function() tween(btn, { BackgroundColor3 = normal }) end))
	end

	local okGui, guiParent = pcall(function()
		local p = (gethui and gethui()) or game:GetService("CoreGui")
		p:GetChildren()
		return p
	end)
	if not okGui then guiParent = lp:WaitForChild("PlayerGui") end
	for _, o in ipairs(guiParent:GetChildren()) do if o.Name == "TDMacro" then o:Destroy() end end
	local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
	local window = Library:window({ name = "Eze Hub" })
	local screen = guiParent:FindFirstChild("MonolithUI")

	local function addTab(name, _, order)
		local icons = { Main = "lucide:home", Units = "lucide:users", Recording = "lucide:circle-dot", Cards = "lucide:layers", Dungeon = "lucide:swords", Christmas = "lucide:gift", Summon = "lucide:sparkles", Party = "lucide:handshake", Settings = "lucide:settings" }
		return { tab = window:Tab({ name = name, icon = icons[name] or "lucide:folder", wide = true }), wrappers = {} }
	end
	local function clearPage(page)
		for _, w in ipairs(page.wrappers) do w:Destroy() end
		table.clear(page.wrappers)
	end

	local function section(page, title, order)
		local card = page.tab:Section({ name = title or "Status", side = "left" }).elements
		card.LayoutOrder = order or 0
		table.insert(page.wrappers, card)
		return card
	end

	local function hint(parent, str)
		return text(parent, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = str, TextSize = 11, TextColor3 = C.sub, TextWrapped = true })
	end

	local function toggle(parent, title, desc, key, onChange)
		local row = new("TextButton", { Size = UDim2.new(1, 0, 0, desc and 44 or 32), BackgroundColor3 = C.bg, Text = "", AutoButtonColor = false }, parent)
		round(row, 6) outline(row) hoverable(row, C.bg)
		text(row, { Size = UDim2.new(1, -52, 0, 16), Position = UDim2.fromOffset(10, desc and 6 or 8), Text = title, TextSize = 13 })
		if desc then text(row, { Size = UDim2.new(1, -52, 0, 14), Position = UDim2.fromOffset(10, 23), Text = desc, TextSize = 11, TextColor3 = C.sub, TextTruncate = Enum.TextTruncate.AtEnd }) end
		local box = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.new(1, -26, 0.5, -8), BackgroundColor3 = C.off }, row)
		round(box, 4) outline(box)
		local function render() tween(box, { BackgroundColor3 = cfg[key] and C.accent or C.off }) end
		bind(row.Activated:Connect(function() cfg[key] = not cfg[key] save() render() if onChange then onChange() end end))
		render()
	end

	local function segmented(parent, title, desc, key, options, onChange)
		local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
		list(holder, 6)
		text(holder, { Size = UDim2.new(1, 0, 0, 16), Text = title, TextSize = 13 })
		if desc then hint(holder, desc) end
		local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.bg }, holder)
		round(bar, 6) outline(bar)
		local btns = {}
		local function render()
			for k, b in pairs(btns) do
				local active = cfg[key] == k
				tween(b, { BackgroundTransparency = active and 0 or 1, TextColor3 = active and C.panel or C.sub })
			end
		end
		for i, opt in ipairs(options) do
			local b = new("TextButton", { Size = UDim2.new(1 / #options, -4, 1, -4), Position = UDim2.new((i - 1) / #options, 2, 0, 2), Text = opt[2], Font = BOLD, TextSize = 12, BackgroundColor3 = C.accent, BackgroundTransparency = 1, TextColor3 = C.sub, AutoButtonColor = false }, bar)
			round(b, 5)
			btns[opt[1]] = b
			bind(b.Activated:Connect(function() cfg[key] = opt[1] save() render() if onChange then onChange() end end))
		end
		render()
	end

	local function button(parent, label, style, cb)
		local colors = { primary = C.accent, danger = C.red, normal = C.bg }
		local color = colors[style or "normal"]
		local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = color, Text = label, Font = BOLD, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false }, parent)
		round(b, 6) outline(b)
		bind(b.MouseEnter:Connect(function() tween(b, { BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.1) }) end))
		bind(b.MouseLeave:Connect(function() tween(b, { BackgroundColor3 = color }) end))
		bind(b.Activated:Connect(cb))
		return b, function(newColor)
			if newColor ~= color then color = newColor b.BackgroundColor3 = newColor end
		end
	end

	local function infoRow(parent, label)
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
		text(row, { Size = UDim2.new(0.5, 0, 1, 0), Text = label, TextSize = 12, TextColor3 = C.sub })
		return text(row, { Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromScale(0.5, 0), Text = "—", Font = BOLD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right })
	end

	notify = function(title, body)
		Library:create_notification({ name = (body and body ~= "") and (title .. " - " .. body) or title, duration = 3.5 })
	end

	local panel = addTab("Main", "◉", 1)
	local statusDot, statusLabel, subtitle
	do
		local card = section(panel, nil, 1)
		subtitle = text(card, { Size = UDim2.new(1, 0, 0, 14), Text = "", TextSize = 11, TextColor3 = C.mute })
		local line = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.bg }, card)
		round(line, 6) outline(line)
		statusDot = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(12, 13), BackgroundColor3 = C.on }, line)
		round(statusDot, 4)
		statusLabel = text(line, { Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(28, 0), Text = "", Font = BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
	end
	local tiles = {}
	do
		local grid = new("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1 }, section(panel, "Match", 2))
		new("UIGridLayout", { CellSize = UDim2.new(0.25, -6, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
		for i, def in ipairs({ { "wave", "WAVE", C.text }, { "cash", "CASH", C.on }, { "towers", "TOWERS", C.accent2 }, { "wins", "WINS", C.gold } }) do
			local tile = new("Frame", { BackgroundColor3 = C.card, LayoutOrder = i }, grid)
			round(tile, 10) outline(tile)
			text(tile, { Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 8), Text = def[2], Font = BOLD, TextSize = 10, TextColor3 = C.mute })
			tiles[def[1]] = text(tile, { Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 26), Text = "0", Font = BLACK, TextSize = 18, TextColor3 = def[3], TextTruncate = Enum.TextTruncate.AtEnd })
		end
	end
	do
		local card = section(panel, "Macro", 3)
		toggle(card, "Macro enabled", "Pause or resume everything the macro does", "enabled", function()
			notify(cfg.enabled and "Macro resumed" or "Macro paused", "")
		end)
		segmented(card, "Mode", "Auto: the macro picks spots. Recorded: replays what you recorded on this map.", "mode",
			{ { "auto", "🤖  Auto" }, { "recorded", "🎬  Recorded" } }, function() notify("Mode", cfg.mode == "auto" and "Auto" or "Recorded") end)
		segmented(card, "Unrecorded map", "In Recorded mode, what to do if this map has no recording yet.", "unknownMap",
			{ { "auto", "🤖  Auto" }, { "record", "⏺  Record it myself" } })
		segmented(card, "When the match ends", nil, "endAction", { { "replay", "🔁  Replay" }, { "next", "⏭  Next" }, { "none", "✋  Nothing" } })
		toggle(card, "Auto Start Match", "Votes to start the match automatically", "autoStart")
		toggle(card, "Auto rejoin", "After a disconnect, goes back to the match you were in", "autoRejoin")
		segmented(card, "Game speed", "Fastest is 2x with the game's speed gamepass and 1.5x without it. Also works in winter modes.", "gameSpeed",
			{ { "max", "⏩  Fastest" }, { "1.5", "1.5x" }, { "1", "1x" } })
		toggle(card, "Auto Story", "New accounts: clears every story map in order, then goes on", "autoStory")
		toggle(card, "Auto Guidebook", "New accounts: does the guidebook quests, chapter by chapter, until Goku evolves", "autoGuide")
		hint(card, "Auto Guidebook spends gold, tokens and rubies on what each quest asks, and merges or sacrifices only cheap units that aren't favorites or equipped. Use Auto mode with it.")
		toggle(card, "Auto Bounty", "Takes the hardest bounty, plays its map on Hard 30 waves, returns and claims it", "autoBounty")
		toggle(card, "Infinite Tower", "Also play Infinite Tower: reads each floor's spawn and places from the start", "infTower")
		toggle(card, "Auto fish (lobby)", "Perfect catch every 5 s until the daily limit", "autoFish")
	end

	local unitsPage = addTab("Units", "▦", 2)
	local unitRows = {}
	local function buildUnits()
		clearPage(unitsPage)
		unitRows = {}
		local autoCard = section(unitsPage, "Auto mode", 1)
		toggle(autoCard, "Auto place", "Places next to the path; uses ghosts when short on cash", "autoPlace")
		toggle(autoCard, "Auto dragons", "Turns on the game's auto button (⟳) on every dragon: they re-summon when the effect ends", "autoGolden")
		toggle(autoCard, "Auto Shen Long", "At 250k, places it where it covers most of your towers (+200% dmg)", "autoShenron")
		toggle(autoCard, "Auto ability", "Turns on auto ability for every tower that has one", "autoAbility")
		local card = section(unitsPage, "Equipped units", 2)
		hint(card, "The $" .. cfg.firstUnitCost .. " unit goes first, then cheapest to most expensive.")
		for _, t in ipairs(equipped()) do if t then
			local u, limit = unitCfg(t), limitOf(t)
			local row = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.bg }, card)
			round(row, 8) outline(row)
			local check = new("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(9, 9), Text = "", Font = BOLD, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false }, row)
			round(check, 6)
			text(row, { Size = UDim2.new(1, -150, 0, 16), Position = UDim2.fromOffset(38, 4), Text = unitName(t) .. (isDragon(t) and "  🐉" or ""), Font = BOLD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd })
			text(row, { Size = UDim2.new(1, -150, 0, 14), Position = UDim2.fromOffset(38, 20), Text = "$" .. tostring(costs(t)[1] or "?") .. "  ·  limit " .. limit, TextSize = 11, TextColor3 = C.sub })
			local stepper = new("Frame", { Size = UDim2.fromOffset(98, 24), Position = UDim2.new(1, -106, 0.5, -12), BackgroundColor3 = C.card }, row)
			round(stepper, 6) outline(stepper)
			local minus = new("TextButton", { Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Text = "−", Font = BOLD, TextSize = 14, TextColor3 = C.sub }, stepper)
			local capL = text(stepper, { Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(24, 0), Text = "", Font = BOLD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center })
			local plus = new("TextButton", { Size = UDim2.fromOffset(24, 24), Position = UDim2.new(1, -24, 0, 0), BackgroundTransparency = 1, Text = "+", Font = BOLD, TextSize = 14, TextColor3 = C.sub }, stepper)
			local function renderCheck()
				tween(check, { BackgroundColor3 = u.on and C.accent or C.off })
				check.Text = u.on and "✓" or ""
			end
			renderCheck()
			bind(check.Activated:Connect(function() u.on = not u.on save() renderCheck() end))
			bind(minus.Activated:Connect(function() u.cap = math.max(0, math.min(u.cap, limit) - 1) save() end))
			bind(plus.Activated:Connect(function() u.cap = math.min(limit, u.cap + 1) save() end))
			unitRows[t.id] = { capL = capL, u = u, limit = limit }
		end end
		button(card, "↻  Reload units", "normal", buildUnits)

		local pathCard = section(unitsPage, "Unit paths", 3)
		toggle(pathCard, "Auto pick path", "For units with paths (Bomb Girl, Krumi, Claudius…), placed or ghost", "autoPath")
		local any = false
		for _, t in ipairs(equipped()) do
			if t and pathsOf(t.Class) then
				any = true
				local key = "path_" .. unitName(t)
				cfg[key] = cfg[key] or cfg.pathPick or 1
				local options = {}
				for i in ipairs(pathsOf(t.Class)) do options[i] = { i, "Path " .. i } end
				segmented(pathCard, unitName(t), nil, key, options)
			end
		end
		hint(pathCard, any and "Each unit uses its own path. A unique path can only be on one unit per match: if another one already has it, another path is used. Recordings save the path you pick for each unit and use that one instead."
			or "None of your equipped units has paths. Equip one and press Reload units.")
	end
	buildUnits()

	local recPage = addTab("Recording", "⏺", 3)
	local recState, recMap, recCount, recBtn, setRecColor, savedList, editTitle, stepsList
	local editKey
	local editVersion = 0

	local function recName(key, index)
		if cfg.recNames[key] and cfg.recNames[key] ~= "" then return cfg.recNames[key] end
		local base, n = key:match("^(.+)#(%d+)$")
		if base then return (cfg.recNames[base] or base:match("^DungeonMap%d+$") and "Dungeon map " .. base:match("%d+") or base:match("^(%a+)_") or "Classic") .. " · v" .. n end
		if key:match("^DungeonMap%d+$") then return "Dungeon map " .. key:match("%d+") end
		return (key:match("^(%a+)_") or "Classic") .. " #" .. tostring(index or "")
	end

	do
		local card = section(recPage, "Record macro", 1)
		hint(card, "Press Record and play: your placements, sells and unit paths are saved with their exact position (the game handles upgrades). Saved to disk on every step, so it survives leaving the game.")
		recState = infoRow(card, "Status")
		recMap = infoRow(card, "Gamemode")
		recCount = infoRow(card, "Steps on this map")
		recBtn, setRecColor = button(card, "⏺  Record", "primary", function()
			if recording then stopRecording() else startRecording() end
		end)
		button(card, "+  Another recording for this map", "normal", function()
			local map = mapKey()
			if recording or map == "none" then notify("Recording", recording and "Stop recording first" or "Join a match first") return end
			local n = 1
			while cfg.recordings[n > 1 and map .. "#" .. n or map] do n += 1 end
			cfg.recSlot[map], editKey = n, nil
			save()
			notify("Recording", "Empty recording " .. n .. " picked: press Record")
		end)

		local savedCard = section(recPage, "Saved recordings", 2)
		hint(savedCard, "Click a name to rename it. A map can have several: press Use to pick which one plays.")
		savedList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, savedCard)
		list(savedList, 4)

		local stepsCard = section(recPage, nil, 3)
		editTitle = text(stepsCard, { Size = UDim2.new(1, 0, 0, 16), Text = "STEPS", Font = BOLD, TextSize = 11, TextColor3 = C.sub })
		stepsList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, stepsCard)
		list(stepsList, 2)
	end

	local function smallButton(parent, label, color, x, cb)
		local b = new("TextButton", { Size = UDim2.fromOffset(22, 20), Position = UDim2.new(1, x, 0.5, -10), BackgroundColor3 = color or C.card, Text = label, Font = BOLD, TextSize = 11, TextColor3 = C.text, AutoButtonColor = false }, parent)
		round(b, 5)
		hoverable(b, color or C.card)
		bind(b.Activated:Connect(cb))
		return b
	end

	local function deleteStep(steps, i)
		table.remove(steps, i)
		for j = #steps, 1, -1 do
			local s = steps[j]
			if s.ref == i then table.remove(steps, j) end
		end
		for _, s in ipairs(steps) do if s.ref and s.ref > i then s.ref -= 1 end end
	end
	local function swapSteps(steps, a, b)
		if a < 1 or b < 1 or a > #steps or b > #steps then return end
		steps[a], steps[b] = steps[b], steps[a]
		for _, s in ipairs(steps) do
			if s.ref == a then s.ref = b elseif s.ref == b then s.ref = a end
		end
	end
	local function edited()
		editVersion += 1
		save()
	end

	local savedSig
	local function renderSaved()
		local keys = {}
		for k, v in pairs(cfg.recordings) do table.insert(keys, k) end
		table.sort(keys)
		local here = slotKey()
		local sig = here .. "|" .. tostring(editKey) .. "|" .. editVersion
		for _, k in ipairs(keys) do sig ..= k .. #cfg.recordings[k] .. tostring(cfg.recNames[k]) end
		if sig == savedSig then return end
		savedSig = sig
		for _, c in ipairs(savedList:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		if #keys == 0 then
			text(savedList, { Size = UDim2.new(1, 0, 0, 16), Text = "No recordings yet", TextSize = 11, TextColor3 = C.mute })
			return
		end
		for i, key in ipairs(keys) do
			local isHere, isEditing = key == here, key == (editKey or here)
			local row = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = isEditing and C.hover or C.bg }, savedList)
			round(row, 8)
			local st = outline(row, isEditing and C.accent or C.line)
			st.Transparency = isEditing and 0.3 or 0
			local nameBox = new("TextBox", { Size = UDim2.new(1, -160, 0, 18), Position = UDim2.fromOffset(10, 3), BackgroundTransparency = 1, Text = recName(key, i), PlaceholderText = "Name", ClearTextOnFocus = false, Font = BOLD, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, row)
			bind(nameBox.FocusLost:Connect(function()
				cfg.recNames[key] = nameBox.Text
				edited()
				notify("Recording renamed", nameBox.Text)
			end))
			text(row, { Size = UDim2.new(1, -160, 0, 14), Position = UDim2.fromOffset(10, 21), RichText = true, TextSize = 11, TextColor3 = C.sub,
				Text = string.format("%d steps%s", #cfg.recordings[key], isHere and "  ·  <font color='#FFFFFF'><b>this map</b></font>" or "") })
			local del = smallButton(row, "🗑", C.card, -30, function() end)
			local armed = false
			bind(del.Activated:Connect(function()
				if not armed then
					armed = true
					del.Text, del.BackgroundColor3 = "?", C.red
					task.delay(2, function() if del.Parent then armed = false del.Text, del.BackgroundColor3 = "🗑", C.card end end)
					return
				end
				cfg.recordings[key], cfg.recNames[key] = nil, nil
				if editKey == key then editKey = nil end
				local map = key:gsub("#%d+$", "")
				local n = cfg.recSlot[map] or 1
				if (n > 1 and map .. "#" .. n or map) == key then
					cfg.recSlot[map] = nil
					for other in pairs(cfg.recordings) do
						if other:gsub("#%d+$", "") == map then cfg.recSlot[map] = tonumber(other:match("#(%d+)$")) or 1 end
					end
				end
				edited()
				notify("Recording deleted", recName(key, i))
			end))
			local editBtn = new("TextButton", { Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -96, 0.5, -10), BackgroundColor3 = isEditing and C.accent or C.card, Text = isEditing and "Editing" or "Edit", Font = BOLD, TextSize = 11, TextColor3 = C.text, AutoButtonColor = false }, row)
			round(editBtn, 5)
			bind(editBtn.Activated:Connect(function() editKey = key edited() end))
			local map, n = key:gsub("#%d+$", ""), tonumber(key:match("#(%d+)$")) or 1
			if (cfg.recSlot[map] or 1) ~= n then
				local use = smallButton(row, "Use", C.accent, -144, function()
					if recording or (inMatch() and gameStarted() and map == mapKey() and cfg.mode == "recorded") then notify("Recording", "Finish this match first") return end
					cfg.recSlot[map], editKey = n, nil
					edited()
					notify("Recording", "Now using " .. recName(key, i))
				end)
				use.Size = UDim2.fromOffset(42, 20)
			end
		end
	end

	local moving
	local function setMoving(s)
		moving = s
		editVersion += 1
		if s then notify("Move placement", "Click on the map · right click cancels") end
	end
	bind(UIS.InputBegan:Connect(function(input, processed)
		if not moving or processed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			setMoving(nil)
			notify("Move placement", "Cancelled")
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			local m = UIS:GetMouseLocation()
			local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
			rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("EntityColliders"), workspace:FindFirstChild("EntityModels") }
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rayParams)
			local pos = hit and floorAt(hit.Position)
			if not pos then notify("Move placement", "No ground there, try again") return end
			moving.pos = { pos.X, pos.Y, pos.Z }
			setMoving(nil)
			edited()
			notify("Move placement", "Position saved")
		end
	end))

	local function armInsert(key, at)
		if not canRecord then notify("Add step", "Your executor can't record placements") return end
		if inserting and inserting.key == key and inserting.at == at then
			inserting = nil
			notify("Add step", "Cancelled")
		else
			inserting = { key = key, at = at }
			notify("Add step", "Place the unit in-game now: it becomes step " .. at)
		end
		editVersion += 1
	end

	onInsertPlace = function(args)
		fixIdentity()
		local ins = inserting
		local id, pos, rot = args[1], args[2], args[3]
		if not ins or typeof(pos) ~= "Vector3" then return end
		local steps = cfg.recordings[ins.key]
		if not steps then inserting = nil return end
		local beforeCount, beforeTowers = countPlaced(id), myTowers()
		if not waitCountUp(id, beforeCount, 2) then notify("Add step", "That placement failed, place it again") return end
		if inserting ~= ins then return end
		inserting = nil
		local at = math.clamp(ins.at, 1, #steps + 1)
		askStep = { t = "place", slot = slotOf(id), id = id, pos = { pos.X, pos.Y, pos.Z }, rot = rot or 0 }
		table.insert(steps, at, askStep)
		for j, st in ipairs(steps) do if j ~= at and st.ref and st.ref >= at then st.ref += 1 end end
		if ins.key == slotKey() then

			local ents = {}
			for k, v in pairs(replay.ents) do ents[k >= at and k + 1 or k] = v end
			replay.ents = ents
			if at < replay.i then replay.i += 1 end
			task.spawn(function()
				local eid = waitNewTower(id, beforeTowers, 300)
				if eid then replay.ents[at] = eid end
			end)
		end
		edited()
		local t = slotOf(id) and equipped()[slotOf(id)]
		notify("Step added", string.format("%d. %s", at, t and unitName(t) or tostring(id)))
	end

	local stepsSig
	local function renderSteps()
		local key = editKey or slotKey()
		local live = recording and key == recKey
		local steps = live and recSteps or cfg.recordings[key]
		local picked = 0
		for _, s in ipairs(steps or {}) do picked += s.path or 0 end
		local sig = key .. ":" .. picked .. ":" .. tostring(steps and #steps) .. ":" .. replay.i .. ":" .. tostring(live) .. cfg.mode .. editVersion .. tostring(inMatch())
		if sig == stepsSig then return end
		stepsSig = sig
		editTitle.Text = "STEPS · " .. string.upper(recName(key, "")) .. (live and "  (recording)" or "")
		for _, c in ipairs(stepsList:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		if not steps or #steps == 0 then
			text(stepsList, { Size = UDim2.new(1, 0, 0, 16), Text = "No steps", TextSize = 11, TextColor3 = C.mute })
			return
		end
		local canInsert = not live and inMatch() and key == slotKey()
		for i, s in ipairs(steps) do
			if i > 60 then
				text(stepsList, { Size = UDim2.new(1, 0, 0, 16), Text = "… and " .. (#steps - 60) .. " more", TextSize = 11, TextColor3 = C.mute })
				break
			end
			local place = s.t == "place"
			local t = place and stepTower(s)
			local what = place and string.format("Slot %s · %s%s", tostring(s.slot or "?"), t and unitName(t) or "empty", s.path and " · P" .. s.path or "")
				or s.t == "sell" and ("Sell the one from step " .. tostring(s.ref)) or s.t
			local active = cfg.mode == "recorded" and not live and key == slotKey() and i == replay.i
			local row = new("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = active and C.hover or C.bg, BackgroundTransparency = active and 0 or 1 }, stepsList)
			round(row, 5)
			text(row, { Size = UDim2.new(1, live and -10 or -172, 1, 0), Position = UDim2.fromOffset(6, 0), Text = string.format("%s%d.  %s", active and "▶  " or "", i, what), TextSize = 11, TextColor3 = active and C.accent2 or C.sub, Font = active and BOLD or FONT, TextTruncate = Enum.TextTruncate.AtEnd })
			if not live and place then
				local slotBtn = smallButton(row, "S" .. tostring(s.slot or "?"), nil, -164, function()
					local slots = 0
					for k in pairs(equipped()) do slots = math.max(slots, k) end
					s.slot = (s.slot or 0) % math.max(slots, 7) + 1
					edited()
				end)
				slotBtn.Size = UDim2.fromOffset(30, 20)
				smallButton(row, "📍", moving == s and C.accent or nil, -130, function() setMoving(moving ~= s and s or nil) end)
			end
			if not live then
				if canInsert then
					smallButton(row, "+", (inserting and inserting.at == i + 1) and C.accent or nil, -104, function() armInsert(key, i + 1) end)
				end
				smallButton(row, "↑", nil, -78, function() swapSteps(steps, i, i - 1) edited() end)
				smallButton(row, "↓", nil, -52, function() swapSteps(steps, i, i + 1) edited() end)
				smallButton(row, "✕", nil, -26, function() deleteStep(steps, i) edited() end)
			end
		end
		if canInsert then
			local atEnd = #steps + 1
			local armed = inserting and inserting.at == atEnd
			button(stepsList, armed and "Place the unit in-game now · click to cancel" or "+  Add a step at the end", armed and "primary" or "normal", function() armInsert(key, atEnd) end)
		end
	end

	local dungeonPage = addTab("Dungeon", "⚔", 4)
	local dungeonFloorL, dungeonPoolL
	do
		local farm = dungeonPage.tab:Section({ name = "Auto Farm Dungeon", side = "left" })
		farm.elements.LayoutOrder = 1
		table.insert(dungeonPage.wrappers, farm.elements)
		toggle(farm.elements, "Auto Farm Dungeon", "Enters the dungeon from the lobby and climbs floors", "autoDungeon")
		toggle(farm.elements, "Hardcore", "On: Hardcore runs. Off: Normal runs", "dungeonHardcore")
		farm:Slider({ name = "Reset after floor", min = 1, max = 40, default = cfg.dungeonStop, decimals = 0, NoSave = true, Callback = function(v)
			cfg.dungeonStop = math.floor(v) save()
		end })
		toggle(farm.elements, "Auto pick cards", "Votes for the highest-priority card (order in the Cards tab)", "autoCards")
		hint(farm.elements, "After clearing the reset floor it returns to the lobby, claims the reward pool (back to Floor 1) and starts again. Losing goes back to the lobby: in Hardcore the run restarts at Floor 1 with an empty pool, in Normal it retries from your checkpoint.")

		local info = section(dungeonPage, "Run", 2)
		dungeonFloorL = infoRow(info, "Floor")
		dungeonPoolL = infoRow(info, "Rubies in pool")
	end

	local christmasPage = addTab("Christmas", "🎄", 5)
	local snowL, attendL, streakL
	do
		local farm = section(christmasPage, "Christmas Map", 1)
		toggle(farm, "Farm Christmas Map", "Joins a Christmas Map teleporter from the lobby", "christmas")
		segmented(farm, "Difficulty", "Snowflakes per win: Easy 125, Normal 250, Hard 500. Pick the hardest one you can win", "christmasDiff", { { "Easy", "❄  Easy" }, { "Normal", "🎄  Normal" }, { "Hard", "🎅  Hard ★" } })
		hint(farm, "Plays the match with your Auto or Recorded mode and your \"When the match ends\" choice. Back in the lobby, it joins a teleporter again. Auto Farm Dungeon goes first, so turn it off to farm Christmas.")
		toggle(farm, "Hide under the teleporter", "Waits below the floor so players can't see you (winter)", "hideWinter")
		local frost = section(christmasPage, "Frostvale", 2)
		toggle(frost, "Auto Frostvale", "Joins Christmas Expedition and plays it for you", "frostvale")
		toggle(frost, "Replay when a run ends", "Starts another run without going back to the lobby", "frostReplay")
		hint(frost, "Buys and prestiges the best units, sells the weakest for a rarer one (locks the shop while it saves up), levels units, picks the rarest cards, money and damage blessings and the mildest curse, buys XP with spare cash, and keeps every unit next to the leading enemy. When the run ends it goes back to the lobby and joins again, or replays right away if you turn that on.")
		local claim = section(christmasPage, "Auto claim", 3)
		toggle(claim, "Auto claim", "Claims everything ticked below when it is ready", "autoClaim")
		for _, c in ipairs({ { "claimGifts", "Daily gift and streak" }, { "claimAttendance", "Attendance (playtime)" }, { "claimCalendar", "Calendar days" }, { "claimQuests", "Quest board" },
			{ "claimPass", "Battle pass quests and levels" }, { "claimPresent", "Daily Christmas Present" }, { "claimLevels", "Level rewards" }, { "claimPerks", "Free daily perk rerolls (shop)" }, { "claimGuide", "Guidebook quests" } }) do
			toggle(claim, c[2], nil, c[1])
		end
		hint(claim, "Checked in the lobby every 15 seconds.")
		local info = section(christmasPage, "Event", 4)
		snowL = infoRow(info, "Snowflakes")
		attendL = infoRow(info, "Playtime today")
		streakL = infoRow(info, "Gift streak")
	end

	local summonL
	do
		local page = addTab("Summon", "✦", 5)
		local function build()
			clearPage(page)
			local card = section(page, "Auto summon", 1)
			toggle(card, "Auto summon", "Spends your currency on the banner you pick", "autoSummon")
			segmented(card, "Summons at a time", nil, "summonAmount", { { 1, "x1" }, { 10, "x10" } })
			summonL = infoRow(card, "Status")
			local api = page.tab:Section({ name = "Always keep", side = "left" })
			api.elements.LayoutOrder = 2
			table.insert(page.wrappers, api.elements)
			api:Textbox({ name = "Currency to keep", placeholder = "Amount to never spend", default = tostring(cfg.summonKeep), NoSave = true, Callback = function(v)
				cfg.summonKeep = math.max(0, tonumber((v:gsub("[^%d]", ""))) or 0)
				save()
				notify("Auto summon", "Always keeps " .. cfg.summonKeep)
			end })
			local options = section(page, "Open banners", 3)
			for _, b in ipairs(banners()) do
				local picked = cfg.summonBanner == b.Id
				button(options, string.format("%s  ·  %s %s", tostring(b.DisplayName), tostring(b:GetSpinCost(1)), currencyName(b:GetSpinCurrency())), picked and "primary" or "normal", function()
					cfg.summonBanner = b.Id
					save()
					build()
				end)
			end
			button(options, "↻  Reload banners", "normal", build)
		end
		build()
	end

	local partyL
	do
		local page = addTab("Party", "⚑", 6)
		local card = section(page, "Party sync", 1)
		toggle(card, "Party sync", "Friends or alts share a lobby and join the same matches", "party")
		partyL = infoRow(card, "Role")
		hint(card, "Main account: press Create party code and send it to the others. Everyone pastes that code below and turns on Party sync with the same farm settings. The main account picks the teleporter and the others follow. Dungeon floors must be unlocked on every account.")
		local api = page.tab:Section({ name = "Code", side = "left" })
		api.elements.LayoutOrder = 2
		local box = api:Textbox({ name = "Party code", placeholder = "Party code", default = cfg.partyCode, NoSave = true, Callback = function(v)
			cfg.partyCode = v:gsub("%s", "")
			save()
		end })
		api:Slider({ name = "Accounts in the party", min = 2, max = 6, default = cfg.partySize, decimals = 0, NoSave = true, Callback = function(v)
			cfg.partySize = math.floor(v) save()
		end })
		button(api.elements, "Create party code", "primary", function()
			if G.serverType ~= "Lobby" then notify("Party", "Go to the lobby first") return end
			local before = gameCall(function() return G.data.lastSavedServer end)
			fire("ClientReserveLobby")
			notify("Party", "Creating the code")
			for _ = 1, 20 do
				task.wait(0.5)
				local code = gameCall(function() return G.data.lastSavedServer end)
				if code and code ~= "" and code ~= before then
					box:set(code)
					local copied = pcall(setclipboard or toclipboard, code)
					notify("Party code " .. code, copied and "Copied" or "")
					return
				end
			end
			notify("Party", "The game didn't give a code, wait 30 seconds and try again")
		end)
	end

	local cardsPage = addTab("Cards", "🃏", 5)
	do
		local card = section(cardsPage, "Dungeon cards", 1)
		hint(card, "Of the 3 cards offered, votes for the one highest in the list. Use ↑ ↓ to reorder.")

		local tableCard = section(cardsPage, "Priority list", 2)
		local rows = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, tableCard)
		list(rows, 3)
		local infos = {}

		local function renderTable()
			for _, c in ipairs(rows:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
			local order = cardOrder()
			for i, id in ipairs(order) do
				infos[id] = infos[id] or cardInfo(id)
				local info = infos[id]
				local tier = i <= 5 and C.on or i > #order - #CARD_WORST and C.red or C.mute
				local row = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.bg }, rows)
				round(row, 7)
				local badge = new("Frame", { Size = UDim2.fromOffset(24, 20), Position = UDim2.fromOffset(6, 7), BackgroundColor3 = tier }, row)
				round(badge, 5)
				text(badge, { Size = UDim2.fromScale(1, 1), Text = tostring(i), Font = BOLD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.new(1, 1, 1) })
				text(row, { Size = UDim2.new(1, -96, 0, 15), Position = UDim2.fromOffset(38, 2), Text = tostring(info.title), Font = BOLD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd })
				text(row, { Size = UDim2.new(1, -96, 0, 13), Position = UDim2.fromOffset(38, 18), Text = string.format("%s · %d tokens", tostring(info.category), CARD_TOKENS[info.category] or 0), TextSize = 10, TextColor3 = C.sub })
				local function move(delta)
					local j = i + delta
					if j < 1 or j > #order then return end
					order[i], order[j] = order[j], order[i]
					cfg.cardOrder = order
					save()
					renderTable()
				end
				smallButton(row, "↑", nil, -54, function() move(-1) end)
				smallButton(row, "↓", nil, -28, function() move(1) end)
			end
		end
		renderTable()
		button(tableCard, "Restore default order", "normal", function()
			cfg.cardOrder = {}
			save()
			renderTable()
			notify("Cards", "Default order restored")
		end)
	end

	local settingsPage = addTab("Settings", "⚙", 7)
	local runtimeL, matchesL, lifetimeL
	do
		local card = section(settingsPage, "Session", 1)
		runtimeL = infoRow(card, "This server")
		lifetimeL = infoRow(card, "Total time used")
		matchesL = infoRow(card, "Wins / matches")
		button(card, "Reset stats", "normal", function()
			cfg.stats = { matches = 0, wins = 0, seconds = 0 }
			save()
			notify("Stats reset", "")
		end)
		local discord = section(settingsPage, "Discord", 2)
		hint(discord, "Help, updates and suggestions: " .. Library.discord:gsub("https://", ""))
		button(discord, "Copy Discord link", "primary", function()
			local copied = pcall(setclipboard or toclipboard, Library.discord)
			notify(copied and "Discord link copied" or "Your executor can't copy", copied and "" or Library.discord)
		end)
		local ui = section(settingsPage, "Interface", 3)
		hint(ui, "UI size, colors, blur and the toggle key are in the UI Settings tab. On phones the window fits the screen by itself, and the EH button opens or hides it.")
		local card2 = section(settingsPage, "Script", 4)
		hint(card2, "RightControl shows/hides the window (change it in UI Settings). If Replay/Next teleports you, the macro reloads by itself.")
		button(card2, "Unload macro", "danger", function() getgenv().TD_UNLOAD() end)
	end

	if screen then
		bind(screen.AncestryChanged:Connect(function(_, parent)
			if parent == nil and getgenv().TD_UNLOAD then getgenv().TD_UNLOAD() end
		end))
	end

	local startTime = os.clock()
	local function refresh()
		subtitle.Text = string.format("%s  ·  %s", tostring(G.gamemode or "Lobby"), cfg.mode == "auto" and "Auto" or "Recorded")
		statusLabel.Text = status
		statusDot.BackgroundColor3 = (not cfg.enabled or recording) and C.red or status:find("Error") and C.gold or C.on

		local n = 0
		for _ in pairs(myTowers()) do n += 1 end
		local phantoms = #myPhantoms()
		tiles.wave.Text = tostring(math.floor(wave()))
		tiles.cash.Text = "$" .. tostring(math.floor(cash()))
		tiles.towers.Text = tostring(n) .. (phantoms > 0 and (" +" .. phantoms .. "👻") or "")
		tiles.wins.Text = string.format("%d/%d", cfg.stats.wins, cfg.stats.matches)

		for id, r in pairs(unitRows) do
			r.capL.Text = string.format("%d / %d", countPlaced(id), math.min(r.u.cap, r.limit))
		end

		local rec = cfg.recordings[slotKey()]
		recState.Text = recording and "● Recording" or (cfg.mode == "recorded" and "Replaying" or "Stopped")
		recState.TextColor3 = recording and C.red or C.text
		recMap.Text = tostring(G.gamemode or "—")
		recCount.Text = recording and (#recSteps .. " (recording)") or tostring(rec and #rec or 0)
		recBtn.Text = recording and "⏹  Stop and save" or "⏺  Record"
		setRecColor(recording and C.red or C.accent)
		renderSaved()
		renderSteps()

		local t = math.floor(os.clock() - startTime)
		runtimeL.Text = string.format("%d:%02d:%02d", t // 3600, t // 60 % 60, t % 60)
		local total = math.floor(cfg.stats.seconds)
		lifetimeL.Text = string.format("%dd %dh %dm", total // 86400, total // 3600 % 24, total // 60 % 60)
		summonL.Text = cfg.autoSummon and (G.serverType == "Lobby" and summonNote or "Waits for the lobby") or "Off"
		local inParty, partyOwner = partyInfo()
		partyL.Text = not cfg.party and "Off" or not inParty and "Not in the party lobby" or partyOwner == lp.UserId and "Main account" or "Following"
		matchesL.Text = string.format("%d / %d", cfg.stats.wins, cfg.stats.matches)
		dungeonFloorL.Text = string.format("%s / reset after %d", tostring(G.isDungeon and dungeonFloor() or floorIndex(gameCall(function() return G.data.selectedFloorId end)) or "—"), cfg.dungeonStop)
		dungeonPoolL.Text = tostring(gameCall(function() return G.data.dungeonRewardPool.DungeonToken end) or 0)
		snowL.Text = tostring(gameCall(function() return G.data:GetItemAmount("ChristmasEventCurrency26") end) or 0)
		attendL.Text = tostring(gameCall(function() return math.floor(G.AttendanceManager:GetProgress(G.data, G.AttendanceManager:GetActiveTrack()) / 60) .. " min" end) or "—")
		streakL.Text = tostring(gameCall(function() local tr = G.GiftManager:GetPrimaryTrack() return G.GiftManager:GetStreak(G.data, tr) .. " / " .. tr:GetMaxStreakDay() end) or "—")
	end

	bind(lp.Idled:Connect(function()
		pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
	end))

	getgenv().TD_UNLOAD = function()
		alive = false
		releaseHold()
		save()
		for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
		pcall(function() Library:Unload() end)
		getgenv().TD_UNLOAD = nil
	end

	task.spawn(function()
		while alive do
			local ok, e = pcall(refresh)
			if not ok then getgenv().TD_LASTERR = "panel: " .. tostring(e) end
			task.wait(0.5)
		end
	end)

	task.spawn(function()
		while alive do
			local ok, e = pcall(step)
			fixIdentity()
			if not ok then
				getgenv().TD_LASTERR = "loop: " .. tostring(e)
				status = "Error: " .. tostring(e)
				task.wait(1)
			end
			task.wait(0.3)
		end
	end)

	task.spawn(function()
		local warnedFull = false
		while alive do
			if G.serverType == "Lobby" and (cfg.autoFish or guideActivity() == "fish") then
				local caught = gameCall(function() return G.data.recentFishCaught end) or 0
				local limit = gameCall(function() return G.Item.Gamepass.MoreFishing:IsOwnedBy(G.player) end) and 200 or 100
				if caught < limit then
					warnedFull = false
					fire("PlayerCatchFish")
				elseif not warnedFull then
					warnedFull = true
					notify("Fishing", string.format("Daily limit reached (%d/%d)", caught, limit))
				end
			end
			task.wait(5.5)
		end
	end)

	task.spawn(function()
		while alive do
			if cfg.autoClaim and G.serverType == "Lobby" then claimTick() end
			task.wait(15)
		end
	end)

	task.spawn(function()
		local last, saved = os.clock(), os.clock()
		while alive do
			task.wait(1)
			local now = os.clock()
			cfg.stats.seconds += now - last
			last = now
			if now - saved > 30 then saved = now save() end
		end
	end)
	bind(lp.OnTeleport:Connect(function(state) if state == Enum.TeleportState.Started then save() end end))

	task.spawn(function()
		while alive do
			if cfg.autoSummon and cfg.enabled and G.serverType == "Lobby" then
				local ok, e = pcall(summonTick)
				fixIdentity()
				if not ok then getgenv().TD_LASTERR = "summon: " .. tostring(e) end
			end
			task.wait(3)
		end
	end)

	notify("Eze Hub loaded", "RightControl to hide the window")
end
startUi()
