local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeRRToken = TOKEN
local prev = G.EzeRR and G.EzeRR.cfg
if G.EzeRR and G.EzeRR.Unload then pcall(G.EzeRR.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local PFS = game:GetService("PathfindingService")
local LP = Players.LocalPlayer

local Weapons = RS:WaitForChild("RobRushWeapons", 60)
local GunFeel = Weapons and require(Weapons:WaitForChild("GunFeel"))
local Inventory = RS:WaitForChild("RobRushCharacter"):WaitForChild("Inventory", 30)
if G.EzeRRToken ~= TOKEN then return end

local cfg = {
	silent = false, silentFov = 150, silentChance = 100,
	aim = false, aimKey = "Right Mouse", aimFov = 150, aimSmooth = 5, aimButton = true,
	aimPart = "Head", teamCheck = true, wallCheck = true, showFov = true,
	esp = false, espCops = true, espRobbers = true, espCivs = true, espCars = true, espPlaces = true, espLoot = true,
	espBox = true, espNames = true, espHealth = true, espDist = true, espLootRange = 250,
	autoRob = false, robRange = 1500, robMulti = false,
	spin = false, spinSpeed = 30, fling = false, follow = false, followName = "", carFly = false, carFlySpeed = 120, speed = false, speedValue = 26,
}
local CFG_FILE = "robrush_hub_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, draw = {}, lastShot = 0 }
G.EzeRR = S
local function alive() return G.EzeRR == S end
local function conn(c) table.insert(S.conns, c) return c end
local function cam() return workspace.CurrentCamera end
local function role(p) return p:GetAttribute("RRRole") or "Civilian" end
local function myRoot()
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

local ROLE_COLOR = {
	Police = Color3.fromRGB(70, 150, 255),
	Criminal = Color3.fromRGB(255, 70, 70),
	Civilian = Color3.fromRGB(235, 235, 235),
}

local function enemies()
	local list = {}
	local mine = role(LP)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and not (cfg.teamCheck and role(p) == mine) then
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
	local vis = workspace:FindFirstChild("RRWeaponVisuals")
	if vis then table.insert(ex, vis) end
	rp.FilterDescendantsInstances = ex
	local o = cam().CFrame.Position
	local hit = workspace:Raycast(o, part.Position - o, rp)
	return hit == nil or hit.Instance:IsDescendantOf(c)
end

local function aimPoint()
	if UIS.TouchEnabled and not UIS.MouseEnabled then
		local vp = cam().ViewportSize
		return Vector2.new(vp.X / 2, vp.Y / 2)
	end
	return UIS:GetMouseLocation()
end

local function bestTarget(radius)
	local camera = cam()
	local center = aimPoint()
	local best, bestD
	for _, e in ipairs(enemies()) do
		local part = partOf(e.c)
		if part then
			local pos, on = camera:WorldToViewportPoint(part.Position)
			if on then
				local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
				if d <= radius and (not bestD or d < bestD) and (not cfg.wallCheck or visible(part, e.c)) then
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

if GunFeel then
	G.EzeRROrigShot = G.EzeRROrigShot or GunFeel.computeShot
	local orig = G.EzeRROrigShot
	GunFeel.computeShot = function(w, feet, crouch, camCF, aimed, filter, ...)
		local s = G.EzeRR
		if s then
			s.lastShot = os.clock()
			local part = s.silentPart
			if part and part.Parent and s.cfg.silent and typeof(camCF) == "CFrame" and math.random(1, 100) <= s.cfg.silentChance then
				camCF = CFrame.lookAt(camCF.Position, part.Position)
			end
		end
		return orig(w, feet, crouch, camCF, aimed, filter, ...)
	end
end

local holdBtn = false
local aimGui
if UIS.TouchEnabled then
	aimGui = Instance.new("ScreenGui")
	aimGui.Name = "EzeRRAim"
	aimGui.ResetOnSpawn = false
	aimGui.DisplayOrder = 50
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(70, 70)
	b.Position = UDim2.new(1, -170, 0.5, -35)
	b.BackgroundColor3 = Color3.fromRGB(20, 30, 50)
	b.BackgroundTransparency = 0.3
	b.TextColor3 = Color3.fromRGB(140, 190, 255)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 16
	b.Text = "AIM"
	b.Visible = false
	Instance.new("UICorner", b).CornerRadius = UDim.new(1, 0)
	b.Parent = aimGui
	b.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then holdBtn = true end
	end)
	b.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then holdBtn = false end
	end)
	aimGui.Parent = gethui and gethui() or game:GetService("CoreGui")
	S.aimBtn = b
end

local function aimHeld()
	if holdBtn then return true end
	local k = cfg.aimKey
	if k == "Always" then return true end
	if k == "While Shooting" then return os.clock() - S.lastShot < 0.35 end
	local btn = k == "Left Mouse" and Enum.UserInputType.MouseButton1 or Enum.UserInputType.MouseButton2
	return UIS:IsMouseButtonPressed(btn)
end

S.silentPart = nil
conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	local camera = cam()
	if fovCircle then
		fovCircle.Position = aimPoint()
		fovCircle.Radius = cfg.silent and cfg.silentFov or cfg.aimFov
		fovCircle.Visible = cfg.showFov and (cfg.silent or cfg.aim)
	end
	if S.aimBtn then S.aimBtn.Visible = cfg.aim and cfg.aimButton end
	S.silentPart = cfg.silent and bestTarget(cfg.silentFov) or nil
	if cfg.aim and aimHeld() and not UIS:GetFocusedTextBox() then
		local part = bestTarget(cfg.aimFov)
		if part then
			local cf = camera.CFrame
			local goal = CFrame.lookAt(cf.Position, part.Position)
			camera.CFrame = cf:Lerp(goal, 1 / math.max(cfg.aimSmooth, 1))
		end
	end
end))

local function getDraw(key, withBox)
	local d = S.draw[key]
	if not d then
		d = {
			text = newDrawing("Text", { Size = 13, Center = true, Outline = true, Color = Color3.new(1, 1, 1), Visible = false }),
			box = withBox and newDrawing("Square", { Thickness = 1, Filled = false, Visible = false }) or nil,
		}
		S.draw[key] = d
	end
	d.seen = true
	return d
end
local function hideDraw(d)
	if d.text then d.text.Visible = false end
	if d.box then d.box.Visible = false end
end
local function killDraw(key)
	local d = S.draw[key]
	if not d then return end
	if d.text then pcall(function() d.text:Remove() end) end
	if d.box then pcall(function() d.box:Remove() end) end
	S.draw[key] = nil
end

local function label(key, pos, text, color)
	local d = getDraw(key)
	local v, on = cam():WorldToViewportPoint(pos)
	if on and d.text then
		d.text.Text = text
		d.text.Color = color
		d.text.Position = Vector2.new(v.X, v.Y)
		d.text.Visible = true
	else
		hideDraw(d)
	end
end

local function dist(pos)
	return math.floor((pos - cam().CFrame.Position).Magnitude)
end

local PLACES = {}
pcall(function()
	local md = LP:WaitForChild("PlayerScripts"):WaitForChild("CityMapClient", 10):WaitForChild("MapData", 10)
	local data = require(md)
	if workspace:FindFirstChild("LS_Homes") then return end
	for i, p in ipairs(data.places or {}) do
		if type(p[3]) == "number" and type(p[4]) == "number" then
			table.insert(PLACES, { id = "place" .. i, name = p[1], kind = p[2], x = p[3], z = p[4] })
		end
	end
end)
local PLACE_COLOR = {
	bank = Color3.fromRGB(255, 215, 0), jewelry = Color3.fromRGB(0, 255, 200), gallery = Color3.fromRGB(255, 150, 60),
	fence = Color3.fromRGB(120, 255, 120), cargo_van = Color3.fromRGB(120, 255, 120), police = Color3.fromRGB(70, 150, 255),
}
local groundCache = {}
local function placePos(p)
	local y = groundCache[p.id]
	if not y then
		local hit = workspace:Raycast(Vector3.new(p.x, 800, p.z), Vector3.new(0, -1600, 0))
		if hit then
			y = hit.Position.Y + 8
			groundCache[p.id] = y
		else
			y = 30
		end
	end
	return Vector3.new(p.x, y, p.z)
end

local COP_CARS = { Guard = true, Outrider = true }

local lootSet = {}
local function trackPrompt(d)
	if d:IsA("ProximityPrompt") and (d.Name == "RRLootPrompt" or d.Name == "RRCargoPrompt") and d.Parent and d.Parent:IsA("Attachment") then
		lootSet[d] = true
	end
end
for _, d in ipairs(workspace:GetDescendants()) do trackPrompt(d) end
conn(workspace.DescendantAdded:Connect(trackPrompt))
conn(workspace.DescendantRemoving:Connect(function(d) lootSet[d] = nil end))
local lootList, lootAt = {}, 0
local function lootPrompts()
	if os.clock() - lootAt < 1 then return lootList end
	lootAt = os.clock()
	lootList = {}
	for d in pairs(lootSet) do
		if d.Parent then table.insert(lootList, d) else lootSet[d] = nil end
	end
	return lootList
end

local function lootColor(pr)
	if pr.ActionText == "Trade" then return Color3.fromRGB(120, 255, 120) end
	local node = pr.Parent and pr.Parent.Parent
	local kind = tostring(node and node:GetAttribute("Node") or "") .. " " .. pr.ObjectText:lower()
	if pr.Name == "RRCargoPrompt" or kind:find("cash") or kind:find("gold") or kind:find("money") then return Color3.fromRGB(255, 215, 0) end
	if kind:find("jewel") or kind:find("ring") or kind:find("necklace") or kind:find("earring") or kind:find("watch") or kind:find("glass") then return Color3.fromRGB(0, 255, 210) end
	return Color3.fromRGB(190, 120, 255)
end

conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	for _, d in pairs(S.draw) do d.seen = false end
	if cfg.esp then
		local camera = cam()
		for _, p in ipairs(Players:GetPlayers()) do
			local r = role(p)
			local want = (r == "Police" and cfg.espCops) or (r == "Criminal" and cfg.espRobbers) or (r == "Civilian" and cfg.espCivs)
			local c = p.Character
			local root = c and c:FindFirstChild("HumanoidRootPart")
			local h = c and c:FindFirstChildOfClass("Humanoid")
			if p ~= LP and want and root and h and h.Health > 0 then
				local d = getDraw(p, true)
				local color = ROLE_COLOR[r] or ROLE_COLOR.Civilian
				local top, on1 = camera:WorldToViewportPoint(root.Position + Vector3.new(0, 3, 0))
				local bot, on2 = camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3.2, 0))
				if on1 or on2 then
					local hgt = math.abs(bot.Y - top.Y)
					local w = hgt * 0.55
					if d.box then
						d.box.Color = color
						d.box.Size = Vector2.new(w, hgt)
						d.box.Position = Vector2.new(top.X - w / 2, top.Y)
						d.box.Visible = cfg.espBox
					end
					local parts = {}
					if cfg.espNames then table.insert(parts, p.DisplayName .. " [" .. r .. "]") end
					if cfg.espHealth then table.insert(parts, math.floor(h.Health) .. " HP") end
					if cfg.espDist then table.insert(parts, dist(root.Position) .. "m") end
					if d.text then
						d.text.Text = table.concat(parts, "  ")
						d.text.Color = color
						d.text.Position = Vector2.new(top.X, top.Y - 16)
						d.text.Visible = #parts > 0
					end
				else
					hideDraw(d)
				end
			end
		end
		if cfg.espCars then
			local folder = workspace:FindFirstChild("Cars")
			for _, car in ipairs(folder and folder:GetChildren() or {}) do
				local ch = car:FindFirstChild("Chassis")
				if ch then
					local key = car:GetAttribute("CarKey") or car.Name
					local owner = Players:GetPlayerByUserId(car:GetAttribute("RROwnerId") or 0)
					local isCop = COP_CARS[key] or (owner and role(owner) == "Police")
					local txt = (isCop and "Police " or "") .. key
					if owner then txt = txt .. " (" .. owner.DisplayName .. ")" end
					if cfg.espDist then txt = txt .. "  " .. dist(ch.Position) .. "m" end
					label(car, ch.Position + Vector3.new(0, 4, 0), txt, isCop and ROLE_COLOR.Police or Color3.fromRGB(255, 220, 90))
				end
			end
		end
		if cfg.espPlaces then
			for _, p in ipairs(PLACES) do
				local pos = placePos(p)
				label(p.id, pos, p.name .. (cfg.espDist and ("  " .. dist(pos) .. "m") or ""), PLACE_COLOR[p.kind] or Color3.fromRGB(200, 200, 255))
			end
		end
		if cfg.espLoot then
			local near = {}
			for _, pr in ipairs(lootPrompts()) do
				local a = pr.Parent
				local act = pr.ActionText
				if a and a.Parent and pr.Enabled and act ~= "Empty" and act ~= "Open" then
					local d = dist(a.WorldPosition)
					if d <= cfg.espLootRange then table.insert(near, { pr = pr, d = d }) end
				end
			end
			table.sort(near, function(x, y) return x.d < y.d end)
			for i = 1, math.min(#near, 80) do
				local pr, act = near[i].pr, near[i].pr.ActionText
				local name = (act == "Trade" and "Sell: " or "") .. (pr.ObjectText ~= "" and pr.ObjectText or act)
				if pr.HoldDuration > 0 and act ~= "Trade" then name = name .. " (" .. string.format("%.1f", pr.HoldDuration) .. "s)" end
				label(pr, pr.Parent.WorldPosition, name .. (cfg.espDist and ("  " .. near[i].d .. "m") or ""), lootColor(pr))
			end
		end
	end
	for key, d in pairs(S.draw) do
		if not d.seen then
			hideDraw(d)
			if typeof(key) == "Instance" and not key.Parent then killDraw(key) end
		end
	end
end))

S.robStatus = "Idle"
local tried = {}
local function planPath(pos)
	local root = myRoot()
	if not root then return nil end
	local tries = { pos }
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(tries, pos + Vector3.new(math.cos(a) * 3.5, 0, math.sin(a) * 3.5))
	end
	for _, goal in ipairs(tries) do
		local path = PFS:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 6 })
		local ok = pcall(function() path:ComputeAsync(root.Position, goal) end)
		if ok and path.Status == Enum.PathStatus.Success then return path:GetWaypoints() end
	end
	return nil
end

local function walkPoints(points, maxTime)
	local deadline = os.clock() + (maxTime or 40)
	local lastPos, lastMove = nil, os.clock()
	for _, wp in ipairs(points) do
		if not alive() or not cfg.autoRob or os.clock() > deadline then return false end
		local root, hum = myRoot()
		if not root or not hum or hum.Health <= 0 or hum.SeatPart then return false end
		if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
		hum:MoveTo(wp.Position)
		local t0 = os.clock()
		while alive() and root.Parent and ((root.Position - wp.Position) * Vector3.new(1, 0, 1)).Magnitude > 3 do
			if not lastPos or (root.Position - lastPos).Magnitude > 1 then
				lastPos, lastMove = root.Position, os.clock()
			elseif os.clock() - lastMove > 2.5 then
				hum:MoveTo(root.Position)
				return false
			end
			if os.clock() - t0 > 4 then
				hum.Jump = true
				break
			end
			task.wait(0.05)
		end
	end
	return true
end

local function walkTo(pos, maxTime)
	local points = planPath(pos)
	if not points then return false end
	return walkPoints(points, maxTime)
end

local ROB_ACTIONS = { Steal = true, Search = true, Break = true, Take = true }
local CharacterEvent = RS:WaitForChild("RobRushCharacter"):WaitForChild("CharacterEvent", 10)
local LootData
pcall(function() LootData = require(RS.RobRushCharacter.Loot) end)

local function usePrompt(pr)
	local node = pr.Parent and pr.Parent.Parent
	local hold = pr.HoldDuration
	pr:InputHoldBegin()
	if hold > 0 and node and Inventory then Inventory:FireServer("flow", node, true) end
	task.wait(hold + 0.4)
	pr:InputHoldEnd()
	if hold > 0 and node and Inventory then Inventory:FireServer("flow", node, false) end
	task.wait(0.8)
	if node and Inventory and (pr.ActionText == "Search" or pr.ActionText == "Open") then
		Inventory:FireServer("takeall", node)
		task.wait(0.5)
	end
end

local function inReach(pr, root)
	local a = pr.Parent
	return pr.Enabled and ROB_ACTIONS[pr.ActionText] and not pr:GetAttribute("RRNeedItem") and a and a.Parent
		and (a.WorldPosition - root.Position).Magnitude <= pr.MaxActivationDistance
end

local function robAll(first)
	local root = myRoot()
	local list = { first }
	if cfg.robMulti and root then
		for _, pr in ipairs(lootPrompts()) do
			if pr ~= first and inReach(pr, root) then table.insert(list, pr) end
		end
	end
	local left = #list
	for _, pr in ipairs(list) do
		task.spawn(function()
			pcall(usePrompt, pr)
			tried[pr] = os.clock() + 90
			left -= 1
		end)
	end
	local t0 = os.clock()
	while left > 0 and os.clock() - t0 < 15 do task.wait(0.1) end
	return #list
end



local function bagSlots()
	local inv = LP:GetAttribute("RRInv")
	local slots = {}
	if type(inv) ~= "string" then return slots, 0 end
	local free = 0
	local i = 0
	for entry in (inv .. ","):gmatch("([^,]*),") do
		i += 1
		if entry == "" then
			free += 1
		else
			slots[i] = entry:match("^([^*]+)")
		end
	end
	return slots, free
end

local KEEP_KINDS = { key = true, carkey = true, helikey = true, badge = true }
local function sellable()
	local list = {}
	local slots = bagSlots()
	for i, id in pairs(slots) do
		local it = LootData and LootData.ITEMS and LootData.ITEMS[id]
		if it and it.group ~= "gear" and it.group ~= "cash" and not KEEP_KINDS[it.kind] then table.insert(list, i) end
	end
	return list
end

local function nearestFence(root)
	local best, bestD
	for _, pr in ipairs(lootPrompts()) do
		if pr.ActionText == "Trade" and (pr.ObjectText == "Fence" or pr.ObjectText == "Money exchanger") and pr.Parent then
			local d = (pr.Parent.WorldPosition - root.Position).Magnitude
			if not bestD or d < bestD then best, bestD = pr, d end
		end
	end
	return best
end

local function sellLoot(root)
	local list = sellable()
	if #list == 0 then return false end
	local fence = nearestFence(root)
	if not fence then return false end
	S.robStatus = "Walking to " .. fence.ObjectText .. " to sell " .. #list .. " items"
	walkTo(fence.Parent.WorldPosition, 120)
	root = myRoot()
	if not (alive() and cfg.autoRob and root and fence.Parent) then return true end
	if (fence.Parent.WorldPosition - root.Position).Magnitude > fence.MaxActivationDistance + 2 then return true end
	S.robStatus = "Selling " .. #list .. " items"
	fence:InputHoldBegin()
	task.wait(0.2)
	fence:InputHoldEnd()
	task.wait(1)
	Inventory:FireServer("sell", fence.Parent.Parent, sellable())
	task.wait(1.5)
	return true
end

local maskAt = 0
local function putMask()
	if not CharacterEvent or os.clock() - maskAt < 8 then return end
	maskAt = os.clock()
	S.robStatus = "Putting on mask"
	CharacterEvent:FireServer("maskstart")
	task.wait(3.2)
	CharacterEvent:FireServer("mask")
	task.wait(1)
end

task.spawn(function()
	while alive() do
		if cfg.autoRob then
			local root, hum = myRoot()
			local _, free = bagSlots()
			if role(LP) == "Police" then
				S.robStatus = "Police can't rob. End duty first"
			elseif hum and hum.SeatPart then
				S.robStatus = "Get out of the car so Auto Rob can walk"
			elseif role(LP) ~= "Criminal" then
				if root and hum and hum.Health > 0 then putMask() end
			elseif root and hum and hum.Health > 0 and free <= 2 and #sellable() > 0 then
				sellLoot(root)
			elseif root and hum and hum.Health > 0 then
				local cands = {}
				for _, pr in ipairs(lootPrompts()) do
					local a = pr.Parent
					if pr.Enabled and ROB_ACTIONS[pr.ActionText] and not pr:GetAttribute("RRNeedItem") and a and a.Parent and (not tried[pr] or os.clock() > tried[pr]) then
						local d = (a.WorldPosition - root.Position).Magnitude
						if d <= cfg.robRange then table.insert(cands, { pr = pr, d = d }) end
					end
				end
				table.sort(cands, function(x, y) return x.d < y.d end)
				local best, points
				for i = 1, math.min(#cands, 5) do
					local pr = cands[i].pr
					S.robStatus = "Finding a way to " .. (pr.ObjectText ~= "" and pr.ObjectText or pr.ActionText)
					points = planPath(pr.Parent.WorldPosition)
					if points then
						best = pr
						break
					end
					tried[pr] = os.clock() + 300
				end
				if best then
					local name = best.ObjectText ~= "" and best.ObjectText or best.ActionText
					S.robStatus = "Going to " .. name
					local reached = walkPoints(points, 45)
					root = myRoot()
					if alive() and cfg.autoRob and root and best.Parent and best.Enabled and (best.Parent.WorldPosition - root.Position).Magnitude <= best.MaxActivationDistance + 1 then
						S.robStatus = "Robbing " .. name
						local n = robAll(best)
						if n > 1 then S.robStatus = "Robbed " .. n .. " things at once" end
					else
						tried[best] = os.clock() + (reached and 90 or 300)
					end
				elseif #cands > 0 then
					S.robStatus = "No walkable route to nearby loot, trying others"
				elseif not sellLoot(root) then
					S.robStatus = "Nothing to rob in range"
				end
			end
		else
			S.robStatus = "Idle"
		end
		task.wait(0.5)
	end
end)

local function findPlayer(name)
	name = name:lower()
	if name == "" then return nil end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and (p.Name:lower():sub(1, #name) == name or p.DisplayName:lower():sub(1, #name) == name) then return p end
	end
end

local function driverSeat()
	local _, hum = myRoot()
	local seat = hum and hum.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Name == "DriverSeat" then return seat end
end

conn(RunService.Heartbeat:Connect(function(dt)
	if not alive() then return end
	local root, hum = myRoot()
	if not root or not hum then return end
	if cfg.spin and not cfg.fling and not hum.SeatPart then
		hum.AutoRotate = false
		root.CFrame = root.CFrame * CFrame.Angles(0, math.rad(cfg.spinSpeed), 0)
	elseif S.spun then
		hum.AutoRotate = true
	end
	S.spun = cfg.spin
	if cfg.speed and not hum.SeatPart then
		local v = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		local base = math.max(hum.WalkSpeed, 8)
		if v.Magnitude > 2 and v.Magnitude < base * 1.5 and cfg.speedValue > base then
			root.CFrame = root.CFrame + v.Unit * (cfg.speedValue - base) * dt
		end
	end
	if cfg.carFly then
		local seat = driverSeat()
		if seat then
			local body = seat.AssemblyRootPart or seat
			local look = cam().CFrame.LookVector
			local throttle = seat.ThrottleFloat
			body.AssemblyLinearVelocity = look * cfg.carFlySpeed * throttle
			body.AssemblyAngularVelocity = Vector3.zero
		end
	end
end))

task.spawn(function()
	while alive() do
		RunService.Heartbeat:Wait()
		local root, hum = myRoot()
		if cfg.fling and root and hum and not hum.SeatPart then
			local v = root.AssemblyLinearVelocity
			if v.Magnitude > 60 then v = Vector3.new(0, math.clamp(v.Y, -60, 0), 0) end
			root.AssemblyAngularVelocity = Vector3.zero
			root.AssemblyLinearVelocity = v * 10000 + Vector3.new(0, 10000, 0)
			RunService.RenderStepped:Wait()
			if root.Parent then root.AssemblyLinearVelocity = v end
			RunService.Stepped:Wait()
			if root.Parent then root.AssemblyLinearVelocity = v + Vector3.new(0, 0.1, 0) end
		end
	end
end)

task.spawn(function()
	while alive() do
		if cfg.follow and not cfg.autoRob then
			local p = findPlayer(cfg.followName)
			local tr = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local _, hum = myRoot()
			if tr and hum and not hum.SeatPart then hum:MoveTo(tr.Position - tr.CFrame.LookVector * 2) end
		end
		task.wait(0.15)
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
local function dropdown(sec, name, key, items)
	return sec:Dropdown({ name = name, items = items, default = cfg[key], Callback = setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local combatTab = win:Tab({ name = "Combat", icon = "lucide:crosshair" })
local sa = combatTab:Section({ name = "Silent Aim", side = "left" })
toggle(sa, "Silent Aim", "silent")
slider(sa, "FOV Radius", "silentFov", 20, 600)
slider(sa, "Hit Chance %", "silentChance", 1, 100)
sa:Label({ name = "Your bullets go to the closest enemy inside the circle. Your camera doesn't move." })
local ts = combatTab:Section({ name = "Targeting", side = "left" })
dropdown(ts, "Target Part", "aimPart", { "Head", "Torso" })
toggle(ts, "Team Check", "teamCheck")
toggle(ts, "Visible Check", "wallCheck")
toggle(ts, "Show FOV Circle", "showFov")
ts:Label({ name = "Team Check skips players with your role (Police or Criminal)." })
local ab = combatTab:Section({ name = "Aimbot", side = "right" })
toggle(ab, "Aimbot", "aim")
dropdown(ab, "Aim Key", "aimKey", { "Right Mouse", "Left Mouse", "While Shooting", "Always" })
slider(ab, "FOV Radius", "aimFov", 20, 600)
slider(ab, "Smoothing", "aimSmooth", 1, 20)
toggle(ab, "Mobile AIM Button", "aimButton")
ab:Label({ name = "On phones, hold the AIM button to lock on, or pick While Shooting." })

local visTab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local es = visTab:Section({ name = "ESP", side = "left" })
toggle(es, "ESP", "esp")
toggle(es, "Cops", "espCops")
toggle(es, "Robbers", "espRobbers")
toggle(es, "Civilians", "espCivs")
toggle(es, "Cars", "espCars")
toggle(es, "Bank and Places", "espPlaces")
toggle(es, "Robbable Loot", "espLoot")
local eo = visTab:Section({ name = "ESP Options", side = "right" })
toggle(eo, "Boxes", "espBox")
toggle(eo, "Names", "espNames")
toggle(eo, "Health", "espHealth")
toggle(eo, "Distance", "espDist")
slider(eo, "Show Loot Within (studs)", "espLootRange", 25, 3000)
eo:Label({ name = "Players: Blue = Police, Red = Robbers, White = Civilians. Yellow = Cars. Loot: Gold = cash, gold and cargo, Cyan = jewelry, Purple = other loot, Green = where to sell. Loot shows its hold time." })

local robTab = win:Tab({ name = "Rob", icon = "lucide:banknote" })
local ar = robTab:Section({ name = "Auto Rob", side = "left" })
toggle(ar, "Auto Rob", "autoRob")
slider(ar, "Search Range (studs)", "robRange", 50, 4000)
local rx = robTab:Section({ name = "Rob Extender", side = "right" })
toggle(rx, "Rob All In Reach", "robMulti")
rx:Label({ name = "When Auto Rob reaches loot, it also steals every other loot spot in reach at the same time." })
local statusLbl = ar:Label({ name = "Status: Idle" })
ar:Label({ name = "Walks to the nearest loot and robs it the normal way, then sells it at the nearest Money exchanger or Fence when your bag is almost full. Puts your mask on for you. No teleporting." })

local trTab = win:Tab({ name = "Troll", icon = "lucide:laugh" })
local tr = trTab:Section({ name = "Character", side = "left" })
toggle(tr, "Spin", "spin")
slider(tr, "Spin Speed", "spinSpeed", 5, 90)
toggle(tr, "Touch Fling", "fling")
tr:Label({ name = "Touch Fling throws anyone you walk into. Spin pauses while it is on." })
local mv = trTab:Section({ name = "Movement", side = "left" })
toggle(mv, "Speed Boost", "speed")
slider(mv, "Walk Speed", "speedValue", 16, 60)
mv:Label({ name = "The game checks your position, so very high speeds can pause your actions for a while." })
local fo = trTab:Section({ name = "Follow", side = "right" })
fo:Textbox({ name = "Player Name", default = cfg.followName, Callback = setCfg("followName") })
toggle(fo, "Follow Player", "follow")
fo:Label({ name = "Walks right behind them. Use it with Touch Fling to fling them." })
local cf = trTab:Section({ name = "Car", side = "right" })
toggle(cf, "Car Fly", "carFly")
slider(cf, "Fly Speed", "carFlySpeed", 30, 300)
cf:Label({ name = "While driving, gas and brake fly where your camera looks." })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })

task.spawn(function()
	while alive() do
		if statusLbl and statusLbl.set then pcall(statusLbl.set, "Status: " .. S.robStatus) end
		task.wait(0.5)
	end
end)

function S.Unload()
	if G.EzeRR == S then G.EzeRR = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	if GunFeel and G.EzeRROrigShot then GunFeel.computeShot = G.EzeRROrigShot end
	for key in pairs(S.draw) do killDraw(key) end
	if fovCircle then pcall(function() fovCircle:Remove() end) end
	if aimGui then aimGui:Destroy() end
	local _, hum = myRoot()
	if hum then
		hum.AutoRotate = true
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
