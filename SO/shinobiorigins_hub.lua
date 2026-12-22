local VERSION = "1.0.6"

local G = getgenv and getgenv() or _G
local TOKEN = {}
G.EzeSOToken = TOKEN
local prev = G.EzeSO and G.EzeSO.cfg
if G.EzeSO and G.EzeSO.Unload then pcall(G.EzeSO.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local LP = Players.LocalPlayer

local setId = setthreadidentity or setidentity or setthreadcontext
local getId = getthreadidentity or getidentity or getthreadcontext
local gotId, startId = pcall(getId)
if not gotId or type(startId) ~= "number" then startId = 8 end

local function giveUp(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = text, Duration = 15 })
	end)
	error(text, 0)
end

local function load(mod)
	local ok, res = pcall(require, mod)
	if ok or not setId then return ok, res end
	pcall(setId, 2)
	local ok2, res2 = pcall(require, mod)
	pcall(setId, startId)
	if ok2 then return ok2, res2 end
	return false, res
end

local function fetch(parent, ...)
	local cur = parent
	for _, name in ipairs({ ... }) do
		cur = cur:WaitForChild(name, 60)
		if not cur then return nil, "Shinobi Origins changed (" .. table.concat({ ... }, ".") .. " is gone). The hub needs an update." end
	end
	local ok, res = load(cur)
	if ok and type(res) == "table" then return res end
	return nil, "Your executor can't open the game's scripts (require). Try another executor. " .. table.concat({ ... }, ".") .. ": " .. tostring(res)
end

local function need(...)
	local mod, problem = fetch(...)
	if not mod then giveUp(problem) end
	return mod
end

local client = LP:WaitForChild("PlayerScripts"):WaitForChild("client", 120)
if G.EzeSOToken ~= TOKEN then return end
if not client then giveUp("Shinobi Origins hasn't finished loading. Press Play, then run the hub again.") end
local N = need(RS, "network")
local St = need(client, "ui", "state")
local Combat = need(client, "combat")
local CombatFx = need(client, "combat_fx")
local Aim = need(client, "aim")
local QuestNpcs = need(client, "quest_npcs")
local Chakra = need(client, "chakra")
local Dash = need(client, "dash")
local CM = need(RS, "shared", "config", "combat")
local Quests = need(RS, "shared", "config", "quests")
local Progression = need(RS, "shared", "config", "progression")
local BossConfig = fetch(RS, "shared", "config", "bosses")
local SkillTree = fetch(RS, "shared", "config", "skill_tree")
pcall(setId, 8)
if G.EzeSOToken ~= TOKEN then return end
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if G.EzeSOToken ~= TOKEN then pcall(function() Library:Unload() end) return end

local cfg = {
	autoQuest = false, autoFarm = false, bossFarm = false, bossName = "Any",
	farmDist = 3, travelSpeed = 55, retreat = false, retreatPct = 30,
	fromAbove = false, aboveHeight = 5, farmJutsu = false, hops = false,
	killAura = false, auraPlayers = false, hitbox = false, hitboxSize = 6,
	autoJutsu = false, jutsuRange = 60, jutsuPlayers = false,
	silent = false, silentPlayers = true, silentNpcs = true, silentFov = 200, silentMode = "Nearest Enemy",
	aimlock = false, aimlockFov = 200,
	autoBlock = false, autoDash = false, reactRange = 10,
	autoChakra = false, chakraPct = 40,
	autoStats = false, statName = "strength",
	autoTree = false, treeBranch = "Any",
	walkSpeed = false, walkValue = 28, jump = false, jumpValue = 70, noclip = false,
	espPlayers = false, espBosses = false, espItems = false,
	antiAfk = true,
}
local CFG_FILE = "shinobiorigins_hub_cfg.json"
if type(prev) ~= "table" then
	local ok, saved = pcall(function() return isfile(CFG_FILE) and HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, status = "Idle", esp = {}, bossIds = {} }
G.EzeSO = S
local function alive() return G.EzeSO == S end
local function conn(c) table.insert(S.conns, c) return c end
local function farmOn() return alive() and (cfg.autoQuest or cfg.autoFarm or cfg.bossFarm) end

local function inGame()
	local ok, scr = pcall(St.screen)
	return not ok or scr == "game"
end

local function me()
	if not inGame() then return end
	local c = LP.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return c, r, h end
end

local function rootOf(m)
	local h = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
	local r = m and m:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r, h end
end

local function hittable(m, myChar)
	if m == myChar or not rootOf(m) then return false end
	if CollectionService:HasTag(m, CM.DEAD_TAG) then return false end
	local ok, bad = pcall(function() return CM.untouchable(m, myChar) or CM.protected(myChar, m) end)
	return ok and not bad
end

local function isPlayerChar(m) return Players:GetPlayerFromCharacter(m) ~= nil end

local function myQuestEnemies(myChar)
	local list = {}
	local folder = workspace:FindFirstChild("quest_enemies")
	if not folder then return list end
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("owner") == LP.UserId and hittable(m, myChar) then table.insert(list, m) end
	end
	return list
end

local function bosses(myChar)
	local list = {}
	local folder = workspace:FindFirstChild("bosses")
	if not folder then return list end
	for _, m in ipairs(folder:GetChildren()) do
		local wanted = cfg.bossName == "Any" or m.Name == cfg.bossName or S.bossIds[m:GetAttribute("boss") or ""] == cfg.bossName
		if wanted and hittable(m, myChar) then table.insert(list, m) end
	end
	return list
end

local function fighters(myChar, withPlayers, withNpcs)
	local list = {}
	for _, m in ipairs(CollectionService:GetTagged(CM.TAG)) do
		if m:IsA("Model") then
			local pl = isPlayerChar(m)
			if ((pl and withPlayers) or (not pl and withNpcs)) and hittable(m, myChar) then table.insert(list, m) end
		end
	end
	return list
end

local function nearest(list, pos, maxDist)
	local best, bd
	for _, m in ipairs(list) do
		local r = rootOf(m)
		if r then
			local d = (r.Position - pos).Magnitude
			if d <= (maxDist or math.huge) and (not bd or d < bd) then best, bd = m, d end
		end
	end
	return best, bd
end

local function cursorTarget(withPlayers, withNpcs, fov)
	local myChar = me()
	if not myChar then return nil end
	local cam = workspace.CurrentCamera
	local center = UIS:GetMouseLocation()
	if UIS.TouchEnabled and not UIS.MouseEnabled then center = cam.ViewportSize / 2 end
	local best, bd
	for _, m in ipairs(fighters(myChar, withPlayers, withNpcs)) do
		local r = rootOf(m)
		local p, on = cam:WorldToViewportPoint(r.Position)
		if on then
			local d = (Vector2.new(p.X, p.Y) - center).Magnitude
			if d <= fov and (not bd or d < bd) then best, bd = m, d end
		end
	end
	return best
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundY(pos, myChar, fromY)
	local ex = { myChar }
	for _, n in ipairs({ "quest_npcs", "quest_enemies", "bosses", "quest_items" }) do
		local f = workspace:FindFirstChild(n)
		if f then table.insert(ex, f) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(ex, p.Character) end
	end
	groundParams.FilterDescendantsInstances = ex
	local origin = fromY and Vector3.new(pos.X, fromY + 6, pos.Z) or pos + Vector3.new(0, 80, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -300, 0), groundParams)
	return hit and hit.Position.Y
end

local function placeAt(pos, lookAt, fromY)
	local myChar, root, hum = me()
	if not myChar then return end
	local gy = groundY(pos, myChar, fromY)
	local y = gy and (gy + hum.HipHeight + root.Size.Y / 2) or pos.Y
	local p = Vector3.new(pos.X, y, pos.Z)
	local l = lookAt and Vector3.new(lookAt.X, y, lookAt.Z) or p + root.CFrame.LookVector
	if (l - p).Magnitude < 0.05 then l = p + root.CFrame.LookVector end
	root.CFrame = CFrame.lookAt(p, l)
	root.AssemblyLinearVelocity = Vector3.zero
end

local function travelTo(getPos, stopDist, stillOn)
	local t0 = os.clock()
	S.traveling = true
	local result = false
	while alive() and stillOn() and os.clock() - t0 < 90 do
		local myChar, root = me()
		local goal = getPos()
		if not myChar or not goal then break end
		local flat = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
		if flat.Magnitude <= stopDist then
			if math.abs(goal.Y - root.Position.Y) > 6 then placeAt(root.Position, goal, goal.Y) end
			result = true
			break
		end
		local dt = RunService.Heartbeat:Wait()
		local now = os.clock()
		S.budget = math.min(160, (S.budget or 0) + (now - (S.budgetAt or now)) * 75)
		S.budgetAt = now
		local step = math.min(flat.Magnitude - stopDist + 0.1, math.clamp(cfg.travelSpeed, 16, 85) * dt)
		if cfg.hops then
			if S.budget < 1 then continue end
			step = math.min(flat.Magnitude - stopDist + 0.1, S.budget)
			S.budget -= step
		end
		placeAt(root.Position + flat.Unit * step, goal, flat.Magnitude < 30 and goal.Y or nil)
	end
	S.traveling = false
	return result
end

local function ensureFists()
	local ok, eq = pcall(St.melee_equipped)
	if ok and not eq then pcall(Combat.toggle) end
end

local function casting()
	local ok, c = pcall(St.cast)
	return ok and c ~= nil and c ~= false
end

S.aimTarget = nil

local blocked = {}
local function put(mod, key, fn)
	local function set() mod[key] = fn end
	if pcall(set) then return true end
	pcall(setreadonly, mod, false)
	return (pcall(set))
end
local function hook(mod, key, feature, fn)
	if type(mod[key]) ~= "function" or not put(mod, key, fn) then table.insert(blocked, feature) end
end

G.EzeSOOrigHitbox = G.EzeSOOrigHitbox or CM.targets_in_hitbox
local origHitbox = G.EzeSOOrigHitbox
hook(CM, "targets_in_hitbox", "Hitbox Expander", function(myChar, root, style, move, ...)
	local list = origHitbox(myChar, root, style, move, ...)
	local s = G.EzeSO
	local above = s and s.cfg.fromAbove and s.aimTarget
	if not s or not (s.cfg.hitbox or above) or myChar ~= LP.Character or typeof(root) ~= "Instance" then return list end
	local seen = {}
	for _, m in ipairs(list) do seen[m] = true end
	local reach = math.clamp(s.cfg.hitbox and s.cfg.hitboxSize or 4, 4, 7)
	if above then reach = math.min(math.max(reach, s.cfg.aboveHeight + 1), 7) end
	for _, m in ipairs(fighters(myChar, s.cfg.auraPlayers, true)) do
		if #list >= 8 then break end
		local r = rootOf(m)
		if r and not seen[m] and (r.Position - root.Position).Magnitude <= reach then table.insert(list, m) end
	end
	return list
end)

G.EzeSOOrigPoint = G.EzeSOOrigPoint or Aim.point
local origPoint = G.EzeSOOrigPoint
hook(Aim, "point", "Jutsu Aim", function(...)
	local s = G.EzeSO
	local t = s and s.aimTarget
	local r = t and rootOf(t)
	if r then return r.Position end
	return origPoint(...)
end)

local function react(model)
	local myChar, root = me()
	if not myChar or model == myChar then return end
	local r = rootOf(model)
	if not r or (r.Position - root.Position).Magnitude > cfg.reactRange then return end
	if isPlayerChar(model) and not (cfg.auraPlayers or cfg.jutsuPlayers or cfg.silentPlayers) then return end
	if cfg.autoBlock then
		if S.blocking then return end
		S.blocking = true
		task.delay(0.03 + math.random() * 0.07, function()
			if alive() then pcall(Combat.block, true) end
			task.wait(0.45)
			pcall(Combat.block, false)
			S.blocking = false
		end)
	elseif cfg.autoDash then
		if S.dashAt and os.clock() - S.dashAt < 1 then return end
		S.dashAt = os.clock()
		pcall(Dash.go)
	end
end

G.EzeSOOrigUse = G.EzeSOOrigUse or St.use_skill
local origUse = G.EzeSOOrigUse
hook(St, "use_skill", "Turn To Target", function(id, ...)
	local s = G.EzeSO
	local r = s and s.aimTarget and rootOf(s.aimTarget)
	local _, root = me()
	if r and root then
		local flat = Vector3.new(r.Position.X, root.Position.Y, r.Position.Z)
		if (flat - root.Position).Magnitude > 0.1 then root.CFrame = CFrame.lookAt(root.Position, flat) end
	end
	return origUse(id, ...)
end)

G.EzeSOOrigSwing = G.EzeSOOrigSwing or CombatFx.swing
local origSwing = G.EzeSOOrigSwing
hook(CombatFx, "swing", "Auto Block and Auto Dash", function(character, ...)
	local s = G.EzeSO
	if s and (s.cfg.autoBlock or s.cfg.autoDash) and typeof(character) == "Instance" then
		task.spawn(react, character)
	end
	return origSwing(character, ...)
end)

local function swing(target)
	local myChar, root = me()
	local r = rootOf(target)
	if not myChar or not r or S.blocking then return end
	ensureFists()
	local flat = Vector3.new(r.Position.X, root.Position.Y, r.Position.Z)
	if (flat - root.Position).Magnitude > 0.1 then root.CFrame = CFrame.lookAt(root.Position, flat) end
	pcall(Combat.attack, true)
end

local function castJutsus(target)
	if not target or S.jutsuBusy or casting() then return end
	local ok, skills = pcall(St.skills)
	if not ok or type(skills) ~= "table" then return end
	S.jutsuBusy = true
	for slot = 1, 9 do
		local sk = skills[slot]
		if type(sk) == "table" and sk.id and rootOf(target) and alive() and (cfg.autoJutsu or cfg.farmJutsu) then
			local okc, left = pcall(St.cooldown_left, sk.id)
			if okc and type(left) == "number" and left <= 0 then
				S.aimTarget = target
				pcall(St.use_skill, sk.id)
				task.wait(0.7)
				while casting() and alive() do task.wait(0.1) end
			end
		end
	end
	S.jutsuBusy = false
	if not farmOn() and not cfg.silent then S.aimTarget = nil end
end

local function chakraLow()
	local ok, c, mx = pcall(function() return St.player.chakra(), St.player.chakra_max() end)
	return ok and mx and mx > 0 and c / mx < cfg.chakraPct / 100
end

local function chargeChakra(abort)
	local t0 = os.clock()
	pcall(Chakra.hold, true)
	while alive() and os.clock() - t0 < 10 and not abort() do
		local ok, c, mx = pcall(function() return St.player.chakra(), St.player.chakra_max() end)
		if not ok or c >= mx * 0.98 then break end
		task.wait(0.2)
	end
	pcall(Chakra.hold, false)
end

local function retreatFrom(target, stillOn)
	local _, root, hum = me()
	local r = rootOf(target)
	if not root or not r then return end
	local away = Vector3.new(root.Position.X - r.Position.X, 0, root.Position.Z - r.Position.Z)
	if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
	local spot = root.Position + away.Unit * 120
	S.status = "Retreating to heal"
	travelTo(function() return spot end, 4, stillOn)
	local t0 = os.clock()
	while alive() and stillOn() and os.clock() - t0 < 40 do
		local _, _, h = me()
		if not h or h.Health >= h.MaxHealth * 0.9 then break end
		task.wait(0.5)
	end
end

local function fight(target, stillOn)
	S.aimTarget = target
	while alive() and stillOn() do
		local myChar, root, hum = me()
		local r = rootOf(target)
		if not myChar or not r or not hittable(target, myChar) then break end
		if cfg.retreat and hum.Health < hum.MaxHealth * cfg.retreatPct / 100 then
			retreatFrom(target, stillOn)
			break
		end
		local flat = Vector3.new(r.Position.X - root.Position.X, 0, r.Position.Z - root.Position.Z).Magnitude
		if flat > 25 then
			S.status = "Going to " .. target.Name
			travelTo(function() local rr = rootOf(target) return rr and rr.Position end, 12, stillOn)
		else
			S.status = "Fighting " .. target.Name
			if not casting() then
				if cfg.fromAbove then
					local p = r.Position + Vector3.new(0, math.clamp(cfg.aboveHeight, 4, 6), 0) - r.CFrame.LookVector * 0.5
					root.CFrame = CFrame.lookAt(p, Vector3.new(r.Position.X, p.Y, r.Position.Z))
					root.AssemblyLinearVelocity = Vector3.zero
				else
					local back = r.CFrame.LookVector * -cfg.farmDist
					placeAt(r.Position + back, r.Position, r.Position.Y)
				end
			end
			swing(target)
			if cfg.autoJutsu or cfg.farmJutsu then task.spawn(castJutsus, target) end
		end
		RunService.Heartbeat:Wait()
	end
	S.aimTarget = nil
end

local function giverPos(id)
	for _, g in ipairs(QuestNpcs.list()) do
		if g.id == id then return g.at end
	end
end

local function bestGiver(root)
	local profile = St.profile()
	local lvl = profile and profile.level or 1
	local best, bd
	for _, g in ipairs(QuestNpcs.list()) do
		local q = Quests.get(g.quest)
		if q and q.kind ~= "boss" and q.kind ~= "special" and Quests.recommended(q, lvl) then
			local d = (g.at - root.Position).Magnitude
			if not bd or d < bd then best, bd = g, d end
		end
	end
	return best
end

local function myItems()
	local list = {}
	local folder = workspace:FindFirstChild("quest_items")
	if not folder then return list end
	for _, m in ipairs(folder:GetChildren()) do
		if m:GetAttribute("owner") == LP.UserId and m:FindFirstChildWhichIsA("ProximityPrompt", true) then table.insert(list, m) end
	end
	return list
end

local function questStep(stillOn)
	local myChar, root = me()
	if not myChar then return end
	local q = St.quest()
	if not q or q.id == nil or q.id == "" then
		local g = bestGiver(root)
		if not g then S.status = "No mission for your level nearby" return end
		local qd = Quests.get(g.quest)
		S.status = "Taking mission: " .. ((qd and qd.title) or g.quest)
		if not travelTo(function() return giverPos(g.id) end, 4, stillOn) then return end
		pcall(N.quest_talk.Fire, g.id)
		task.wait(0.5)
		pcall(N.quest_accept.Fire, g.id)
		task.wait(1.2)
		pcall(N.quest_talk.Fire, 0)
		S.waitSince = os.clock()
		return
	end
	local items = myItems()
	if #items > 0 then
		local it = nearest(items, root.Position) or items[1]
		S.status = "Collecting " .. it.Name
		local function itemPos() return it.Parent and it:GetPivot().Position end
		if travelTo(itemPos, 3, stillOn) then
			local pr = it:FindFirstChildWhichIsA("ProximityPrompt", true)
			if pr and not (fireproximityprompt and pcall(fireproximityprompt, pr)) then
				pr:InputHoldBegin()
				task.wait(pr.HoldDuration + 0.2)
				pr:InputHoldEnd()
			end
			task.wait(0.8)
		end
		return
	end
	local enemy = nearest(myQuestEnemies(myChar), root.Position)
	if enemy then
		fight(enemy, stillOn)
		return
	end
	S.status = "Waiting for mission targets"
	if S.waitSince and os.clock() - S.waitSince > 25 then
		S.waitSince = os.clock()
		pcall(N.quest_abandon.Fire)
	end
	task.wait(0.5)
end


task.spawn(function()
	while alive() do
		local myChar, root = me()
		if not farmOn() or not myChar then
			if not farmOn() then S.status = "Idle" elseif not inGame() then S.status = "Press Play first" end
			task.wait(0.3)
		else
			local ok, err = pcall(function()
				local target
				if cfg.autoFarm then target = nearest(myQuestEnemies(myChar), root.Position) end
				if not target and cfg.bossFarm then target = nearest(bosses(myChar), root.Position) end
				if cfg.autoChakra and chakraLow() and not nearest(fighters(myChar, false, true), root.Position, 30) then
					S.status = "Charging chakra"
					chargeChakra(function() return not farmOn() end)
				elseif target then
					fight(target, farmOn)
				elseif cfg.autoQuest then
					questStep(farmOn)
				else
					S.status = "Waiting for targets"
					task.wait(0.5)
				end
			end)
			if not ok then S.status = "Error: " .. tostring(err) task.wait(1) end
			task.wait()
		end
	end
end)

task.spawn(function()
	while alive() do
		pcall(function()
			local myChar, root = me()
			if myChar and not farmOn() then
				if cfg.killAura then
					local t = nearest(fighters(myChar, cfg.auraPlayers, true), root.Position, cfg.hitbox and math.clamp(cfg.hitboxSize, 4, 7) or 5)
					if t then swing(t) end
				end
				if cfg.autoJutsu then
					local t = nearest(fighters(myChar, cfg.jutsuPlayers, true), root.Position, cfg.jutsuRange)
					if t then castJutsus(t) end
				end
				if cfg.autoChakra and chakraLow() and root.AssemblyLinearVelocity.Magnitude < 2 and not nearest(fighters(myChar, true, true), root.Position, 30) then
					chargeChakra(function()
						local _, r = me()
						return not cfg.autoChakra or farmOn() or not r or r.AssemblyLinearVelocity.Magnitude > 4
					end)
				end
			end
			if cfg.autoStats then
				local p = St.profile()
				if p and (p.stat_points or 0) > 0 then
					local add = Progression.new_stats()
					if add[cfg.statName] ~= nil then
						add[cfg.statName] = p.stat_points
						pcall(N.stats_add.Fire, add)
						task.wait(1)
					end
				end
			end
			if cfg.autoTree and SkillTree then
				local p = St.profile()
				if p and (p.skill_points or 0) > 0 then
					local ranks = {}
					for _, e in ipairs(p.skill_nodes or {}) do ranks[e.id] = e.rank end
					local pick
					for _, n in ipairs(SkillTree.NODES) do
						local branchOk = (cfg.treeBranch == "Any" and (n.branch == "taijutsu" or n.branch == "ninjutsu" or n.branch == "chakra")) or n.branch == string.lower(cfg.treeBranch)
						if branchOk and (ranks[n.id] or 0) < n.max_rank and n.cost <= p.skill_points
							and SkillTree.unlocked(ranks, n) and SkillTree.level_missing(n, p.level or 1) == 0
							and (not pick or n.row < pick.row or (n.row == pick.row and n.cost < pick.cost)) then
							pick = n
						end
					end
					if pick then
						St.send.skill_unlock(pick.id)
						task.wait(1.5)
					end
				end
			end
		end)
		task.wait(0.1)
	end
end)

conn(RunService.RenderStepped:Connect(function()
	if not farmOn() then
		if cfg.silent then
			if cfg.silentMode == "Nearest Enemy" then
				local myChar, root = me()
				S.aimTarget = myChar and nearest(fighters(myChar, cfg.silentPlayers, cfg.silentNpcs), root.Position, cfg.jutsuRange) or nil
			else
				S.aimTarget = cursorTarget(cfg.silentPlayers, cfg.silentNpcs, cfg.silentFov)
			end
		elseif not cfg.autoJutsu then
			S.aimTarget = nil
		end
	end
	if cfg.aimlock then
		local t = cursorTarget(cfg.silentPlayers, cfg.silentNpcs, cfg.aimlockFov)
		local r = t and rootOf(t)
		if r then
			local cam = workspace.CurrentCamera
			cam.CFrame = CFrame.lookAt(cam.CFrame.Position, r.Position)
		end
	end
end))

conn(RunService.Stepped:Connect(function()
	local myChar, _, hum = me()
	if not myChar then return end
	if cfg.walkSpeed and hum.WalkSpeed < cfg.walkValue then hum.WalkSpeed = cfg.walkValue end
	if cfg.jump then
		if hum.UseJumpPower then hum.JumpPower = cfg.jumpValue else hum.JumpHeight = cfg.jumpValue / 7 end
	end
	if cfg.noclip or S.traveling then
		for _, p in ipairs(myChar:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
		end
	end
end))

conn(LP.Idled:Connect(function()
	if not cfg.antiAfk then return end
	local vu = game:GetService("VirtualUser")
	pcall(function()
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end))

local function guiParent()
	local ok, p = pcall(function() return gethui() end)
	if ok and p then return p end
	ok, p = pcall(function() local c = game:GetService("CoreGui") c:GetChildren() return c end)
	return ok and p or LP:WaitForChild("PlayerGui")
end

local function espFor(m, color, text)
	local e = S.esp[m]
	if not e then
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 0.75
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(220, 40)
		bb.StudsOffset = Vector3.new(0, 3.5, 0)
		bb.AlwaysOnTop = true
		bb.ResetOnSpawn = false
		local tl = Instance.new("TextLabel")
		tl.BackgroundTransparency = 1
		tl.Size = UDim2.fromScale(1, 1)
		tl.Font = Enum.Font.GothamBold
		tl.TextSize = 13
		tl.TextStrokeTransparency = 0.4
		tl.TextWrapped = true
		tl.Parent = bb
		e = { hl = hl, bb = bb, tl = tl }
		S.esp[m] = e
	end
	e.hl.Adornee = m
	e.hl.OutlineColor = color
	e.hl.FillColor = color
	S.gui = S.gui or guiParent()
	e.hl.Parent = S.gui
	e.bb.Adornee = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
	e.bb.Parent = e.hl.Parent
	e.tl.TextColor3 = color
	e.tl.Text = text
	e.seen = true
end

local function clearEsp(all)
	for m, e in pairs(S.esp) do
		if all or not e.seen or not m.Parent then
			e.hl:Destroy()
			e.bb:Destroy()
			S.esp[m] = nil
		else
			e.seen = false
		end
	end
end

task.spawn(function()
	while alive() do
		local myChar, root = me()
		if myChar then
			if cfg.espPlayers then
				for _, p in ipairs(Players:GetPlayers()) do
					local r, h = rootOf(p.Character)
					if p ~= LP and r then
						espFor(p.Character, Color3.fromRGB(255, 80, 80), string.format("%s  Lv %s\n%d HP  %d studs", p.DisplayName, tostring(p:GetAttribute("level") or "?"), h.Health, (r.Position - root.Position).Magnitude))
					end
				end
			end
			if cfg.espBosses and workspace:FindFirstChild("bosses") then
				for _, m in ipairs(workspace.bosses:GetChildren()) do
					local r, h = rootOf(m)
					if r then espFor(m, Color3.fromRGB(255, 200, 60), string.format("%s\n%d / %d HP  %d studs", m.Name, h.Health, h.MaxHealth, (r.Position - root.Position).Magnitude)) end
				end
			end
			if cfg.espItems then
				for _, m in ipairs(myItems()) do espFor(m, Color3.fromRGB(90, 255, 140), m.Name .. "\n" .. math.floor((m:GetPivot().Position - root.Position).Magnitude) .. " studs") end
				for _, m in ipairs(myQuestEnemies(myChar)) do
					local r, h = rootOf(m)
					espFor(m, Color3.fromRGB(90, 200, 255), string.format("%s\n%d HP  %d studs", m.Name, h.Health, (r.Position - root.Position).Magnitude))
				end
			end
		end
		clearEsp(false)
		task.wait(0.5)
	end
end)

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

local bossNames = { "Any" }
for _, b in ipairs(BossConfig and BossConfig.LIST or {}) do
	if type(b) == "table" and b.name and not table.find(bossNames, b.name) then
		table.insert(bossNames, b.name)
		if b.id then S.bossIds[b.id] = b.name end
	end
end
if workspace:FindFirstChild("bosses") then
	for _, m in ipairs(workspace.bosses:GetChildren()) do
		if not table.find(bossNames, m.Name) then table.insert(bossNames, m.Name) end
	end
end
if not table.find(bossNames, cfg.bossName) then cfg.bossName = "Any" end

local win = Library:window({ name = "Eze Hub" })

local farmTab = win:Tab({ name = "Farm", icon = "lucide:swords" })
local fq = farmTab:Section({ name = "Auto Farm", side = "left" })
toggle(fq, "Auto Quest", "autoQuest")
toggle(fq, "Farm Mission Enemies", "autoFarm")
local statusLbl = fq:Label({ name = "Status: Idle" })
fq:Label({ name = "Auto Quest takes the closest mission for your level, collects the items or beats the enemies, then takes the next one. Missions unlock once you are Chunin (finish the Academy exam first)." })
local fb = farmTab:Section({ name = "Bosses", side = "left" })
toggle(fb, "Farm Bosses", "bossFarm")
dropdown(fb, "Boss", "bossName", bossNames)
fb:Label({ name = "Bosses hit hard. Use it once your level is close to the boss." })
local fs = farmTab:Section({ name = "Farm Settings", side = "right" })
slider(fs, "Distance Behind Target", "farmDist", 2, 5, 1)
toggle(fs, "Attack From Above", "fromAbove")
slider(fs, "Height Above Target", "aboveHeight", 4, 6, 1)
toggle(fs, "Use Jutsus While Farming", "farmJutsu")
fs:Label({ name = "Attack From Above floats over the target and slams down. You still hit just as hard, but enemies can still reach you at this height, so it only cuts damage taken a little." })
slider(fs, "Travel Speed", "travelSpeed", 30, 85)
toggle(fs, "Teleport Hops", "hops")
toggle(fs, "Retreat When Low HP", "retreat")
slider(fs, "Retreat Below HP %", "retreatPct", 10, 70)
fs:Label({ name = "The game checks how fast you move. Keep Travel Speed under 85. Teleport Hops jumps up to 160 studs at once, then waits for the game's movement limit to refill. Retreat walks away from the fight and waits until you heal." })
local fl = farmTab:Section({ name = "Level Up", side = "right" })
toggle(fl, "Auto Stats", "autoStats")
dropdown(fl, "Stat", "statName", { "strength", "power", "defense", "stamina", "weapon" })
toggle(fl, "Auto Skill Tree", "autoTree")
dropdown(fl, "Skill Tree Branch", "treeBranch", { "Any", "Taijutsu", "Ninjutsu", "Chakra" })
fl:Label({ name = "Spends skill points on the closest open node in the branch you pick. Any splits them between Taijutsu, Ninjutsu and Chakra. Kuromu and bloodline nodes are left for you." })
toggle(fl, "Auto Chakra", "autoChakra")
slider(fl, "Charge Below %", "chakraPct", 10, 90)
fl:Label({ name = "Auto Chakra charges when no enemy is close and you stand still." })

local combatTab = win:Tab({ name = "Combat", icon = "lucide:crosshair" })
local ka = combatTab:Section({ name = "Melee", side = "left" })
toggle(ka, "Kill Aura", "killAura")
toggle(ka, "Hitbox Expander", "hitbox")
slider(ka, "Hitbox Reach (studs)", "hitboxSize", 4, 7, 1)
toggle(ka, "Include Players", "auraPlayers")
ka:Label({ name = "Kill Aura swings at the closest enemy in reach. The server rejects hits from further than about 7 studs." })
local jt = combatTab:Section({ name = "Jutsus", side = "left" })
toggle(jt, "Auto Jutsu", "autoJutsu")
slider(jt, "Jutsu Range (studs)", "jutsuRange", 15, 150)
toggle(jt, "Use On Players", "jutsuPlayers")
jt:Label({ name = "Casts your equipped jutsus at the target as soon as their cooldown ends and you have the chakra." })
local sa = combatTab:Section({ name = "Aim", side = "right" })
toggle(sa, "Silent Aim (Jutsus)", "silent")
toggle(sa, "Aimlock (Camera)", "aimlock")
dropdown(sa, "Silent Aim Target", "silentMode", { "Nearest Enemy", "Closest To Cursor" })
slider(sa, "Silent Aim FOV", "silentFov", 30, 800)
slider(sa, "Aimlock FOV", "aimlockFov", 30, 800)
toggle(sa, "Target Players", "silentPlayers")
toggle(sa, "Target NPCs", "silentNpcs")
sa:Label({ name = "Silent Aim sends your jutsus at the nearest enemy in Jutsu Range, or the one closest to your cursor, and turns you to face it when you cast." })
local df = combatTab:Section({ name = "Defense", side = "right" })
toggle(df, "Auto Block", "autoBlock")
toggle(df, "Auto Dash", "autoDash")
slider(df, "React Range (studs)", "reactRange", 5, 20)
df:Label({ name = "Blocks (or dashes away from) swings aimed at you. Auto Block wins over Auto Dash when both are on. Auto Dash is best in manual fights, the farm walks you back in anyway." })

local plTab = win:Tab({ name = "Player", icon = "lucide:user" })
local mv = plTab:Section({ name = "Movement", side = "left" })
toggle(mv, "Walk Speed", "walkSpeed")
slider(mv, "Speed", "walkValue", 16, 60)
toggle(mv, "High Jump", "jump")
slider(mv, "Jump Power", "jumpValue", 50, 150)
toggle(mv, "Noclip", "noclip")
mv:Label({ name = "The game logs very fast movement and walking through walls. Stay modest around other players." })
local es = plTab:Section({ name = "ESP", side = "right" })
toggle(es, "Players", "espPlayers")
toggle(es, "Bosses", "espBosses")
toggle(es, "Mission Items and Enemies", "espItems")
toggle(es, "Anti AFK", "antiAfk")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })

task.spawn(function()
	while alive() do
		if statusLbl and statusLbl.set then pcall(statusLbl.set, "Status: " .. S.status) end
		task.wait(0.4)
	end
end)

function S.Unload()
	if G.EzeSO == S then G.EzeSO = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	if G.EzeSOOrigHitbox then put(CM, "targets_in_hitbox", G.EzeSOOrigHitbox) end
	if G.EzeSOOrigPoint then put(Aim, "point", G.EzeSOOrigPoint) end
	if G.EzeSOOrigSwing then put(CombatFx, "swing", G.EzeSOOrigSwing) end
	if G.EzeSOOrigUse then put(St, "use_skill", G.EzeSOOrigUse) end
	pcall(Chakra.hold, false)
	clearEsp(true)
	local myChar = LP.Character
	if myChar then
		for _, p in ipairs(myChar:GetDescendants()) do
			if p:IsA("BasePart") and (p.Name == "HumanoidRootPart" or p.Name:find("Torso") or p.Name == "Head") then p.CanCollide = true end
		end
	end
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
if #blocked > 0 then
	Library:create_notification({ name = "Won't work here: " .. table.concat(blocked, ", "), duration = 10 })
end
