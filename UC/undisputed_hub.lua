local VERSION = "1.1.2"
local LOADER = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"

local G = getgenv()
local TOKEN = {}
G.EzeUCToken = TOKEN
if G.EzeUC and G.EzeUC.Unload then pcall(G.EzeUC.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local LP = Players.LocalPlayer

local function req(m)
	local ok, r = pcall(require, m)
	pcall(setthreadidentity, 8)
	return ok and r or nil
end

local Framework = RS:WaitForChild("Framework", 30)
local Shared = RS:WaitForChild("SharedModules", 30)
if not Framework or not Shared then
	warn("[Eze Hub] Undisputed Combat modules not found")
	return
end
local PV = Framework:WaitForChild("PlayerValues")
local Remote = Framework:WaitForChild("RemoteEvents"):WaitForChild(LP.UserId .. "MainFrame", 30)
local function subRemote() return Framework.RemoteEvents:FindFirstChild("UpdateSubmissionPosition") end
local Moves = req(Shared:WaitForChild("AnimationsUndisputed"))
if not Remote or not Moves then
	warn("[Eze Hub] Undisputed Combat fight remote not found")
	return
end

local CFG_FILE = "eze_undisputed.json"
local cfg = {
	autoBlock = false, blockChance = 100, blockHold = 0.45,
	autoDodge = false, dodgeChance = 25, dodgeOffset = 0, duckMix = false,
	autoDeny = false, denyChance = 100,
	autoSubmit = false, submitChance = 100, chaseSubs = true, autoMinigame = true,
	autoEscape = false, escapeChance = 100,
	reaction = 0, jitter = 40, range = 12, guessUnknown = true,
	esp = false, espOppOnly = true,
}
pcall(function()
	if isfile and isfile(CFG_FILE) then
		for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do
			if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
		end
	end
end)
local function save()
	pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end)
end

local S = { conns = {}, oppConns = {}, cfg = cfg, stats = { blocks = 0, dodges = 0, denies = 0, subs = 0, escapes = 0, seen = 0 }, tend = {}, impact = {}, pending = {} }
G.EzeUC = S
local function alive() return G.EzeUC == S and G.EzeUCToken == TOKEN end
local function conn(c) table.insert(S.conns, c) return c end
local function fire(t) if alive() then Remote:FireServer(t) end end
local function roll(pct) return math.random() * 100 < pct end
local function wait_react(extra)
	local d = cfg.reaction / 1000 + (extra or 0)
	if cfg.jitter > 0 then d = d + math.random() * cfg.jitter / 1000 end
	if d > 0 then task.wait(d) end
end

local strikeIndex = {}
local function index(t, path, depth)
	if depth > 4 then return end
	local a = t.Animations
	if type(a) == "table" and t.Target and a.Move then
		strikeIndex[tostring(a.Move)] = { def = t, name = path }
	end
	for k, v in pairs(t) do
		if type(v) == "table" and k ~= "Progression" then index(v, depth == 0 and path or (path .. " " .. tostring(k)), depth + 1) end
	end
end
for name, def in pairs(Moves) do
	if type(def) == "table" then index(def, name, 0) end
end

local function myFolder() return PV:FindFirstChild(tostring(LP.UserId)) end
local function myVals()
	local f = myFolder()
	return f and f:FindFirstChild("Values")
end
local function folderOf(model)
	if not model then return nil end
	local id = model:GetAttribute("BotID") or model:GetAttribute("ID")
	if not id then
		local p = Players:GetPlayerFromCharacter(model)
		id = p and p.UserId
	end
	return id and PV:FindFirstChild(tostring(id))
end
local lastNear
local function nearestFighter()
	local me = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not me then return nil end
	local function dist(m)
		local r = m and m.Parent and m:FindFirstChild("HumanoidRootPart")
		return r and (r.Position - me.Position).Magnitude or math.huge
	end
	if lastNear and dist(lastNear) <= cfg.range + 4 and folderOf(lastNear) then return lastNear end
	local best, bd = nil, cfg.range
	for _, m in ipairs(workspace:GetChildren()) do
		if m ~= LP.Character and m:IsA("Model") and (m:GetAttribute("BotID") or m:GetAttribute("ID") or Players:GetPlayerFromCharacter(m)) then
			local d = dist(m)
			if d < bd and folderOf(m) then best, bd = m, d end
		end
	end
	lastNear = best
	return best
end
local function opponent()
	local v = myVals()
	local o = v and v:FindFirstChild("Opponent")
	return (o and o.Value) or nearestFighter()
end
local function grappling(v) return v and v.IsGrappling.Value end
local function dominant(v) return v and v.IsGrappling:FindFirstChild("Dominant") and v.IsGrappling.Dominant.Value end
local function holdDef(v)
	local h = v and v.Hold.Value
	return h and h ~= "" and Moves[h] or nil
end

local function userHoldingBlock()
	return UIS:IsKeyDown(Enum.KeyCode.R) or UIS:IsKeyDown(Enum.KeyCode.F) or UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
end
local function userMoving()
	for _, k in ipairs({ Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right }) do
		if UIS:IsKeyDown(k) then return true end
	end
	return false
end

local releaseAt = 0
local blocking = false
local function releaseBlock()
	if blocking then
		blocking = false
		if not userHoldingBlock() then fire({ Type = "EndBlock" }) end
	end
end
conn(RunService.Heartbeat:Connect(function()
	if blocking and os.clock() >= releaseAt then releaseBlock() end
end))

local function canBlockHere(v)
	if not grappling(v) then return true end
	local d = holdDef(v)
	if not d then return false end
	if d.Type == "Clinch" then return true end
	if dominant(v) then return d.DominantBlockSlip == true end
	return d.NonDominantBlockSlip == true
end

local function inRange(model)
	local me = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local r = model and model:FindFirstChild("HumanoidRootPart")
	return me and r and (me.Position - r.Position).Magnitude <= cfg.range
end

local lastSeen = "none"
local lastAction = "none"

local function guessTarget()
	local best, n = "Head", 0
	for tgt, c in pairs(S.tend) do
		if c > n then best, n = tgt, c end
	end
	return best
end

local function defend(info, track, model)
	local v = myVals()
	if not v or not canBlockHere(v) then return end
	if not inRange(model) then return end
	local def = info and info.def
	local target = def and def.Target or guessTarget()
	if def then S.tend[target] = (S.tend[target] or 0) + 1 end
	lastSeen = (info and info.name or "unknown strike") .. " (" .. target .. ")"
	S.stats.seen += 1

	local name = info and info.name
	if name then S.pending = { name = name, t = os.clock() } end

	local dodgeable = def ~= nil and def.Dodge ~= false
	if cfg.autoDodge and dodgeable and target == "Head" and not grappling(v) and roll(cfg.dodgeChance) then
		local impact = S.impact[name] or 0.32
		local ping = 0
		pcall(function() ping = LP:GetNetworkPing() end)
		local d = math.clamp(impact - 0.12 - ping + cfg.dodgeOffset / 1000, 0, 1)
		if d > 0 then task.wait(d) end
		if not alive() or grappling(myVals()) then return end
		local mv = (cfg.duckMix and math.random() < 0.5) and "Duck" or "Dodge"
		fire({ Type = "Block", Move = mv })
		blocking = true
		releaseAt = os.clock() + 0.35
		S.stats.dodges += 1
		lastAction = mv
		return
	end

	if cfg.autoBlock and roll(cfg.blockChance) then
		wait_react()
		if not alive() or not canBlockHere(myVals()) then return end
		local mv = target == "Legs" and "LegCheck" or target == "Torso" and "BlockLow" or "BlockHigh"
		if not (blocking and v:GetAttribute("BlockType") == mv) then fire({ Type = "Block", Move = mv }) end
		blocking = true
		task.spawn(function()
			for _ = 1, 6 do
				task.wait(0.1)
				if not alive() or not blocking or v:GetAttribute("BlockType") == mv then return end
				local cur = v:GetAttribute("BlockType")
				if cur == "Dodge" or cur == "Duck" or cur == nil then fire({ Type = "Block", Move = mv }) end
			end
		end)
		local len = track and track.Length or 0
		local speed = track and math.max(track.Speed, 0.1) or 1
		releaseAt = math.max(releaseAt, os.clock() + math.max(cfg.blockHold, math.min(len / speed, 1.2) * 0.8))
		S.stats.blocks += 1
		lastAction = mv
	end
end

local function dirTo(def, prefix, want)
	local tr = def and def.Transitions
	if not tr then return nil end
	for _, d in ipairs({ "Up", "Left", "Right", "Down" }) do
		if tr[prefix .. d] == want then return d end
	end
	return nil
end

local transitioningSelf = false
local function stopAfter(t)
	transitioningSelf = true
	task.delay(t, function()
		transitioningSelf = false
		if alive() and not userMoving() then fire({ Type = "StopTransitioning" }) end
	end)
end

local function onOppTransition(ov)
	if not cfg.autoDeny then return end
	local to = ov.IsGrappling.Transitioning.To.Value
	if to == "" then return end
	local v = myVals()
	if not grappling(v) or not roll(cfg.denyChance) then return end
	wait_react()
	if not alive() or ov.IsGrappling.Transitioning.To.Value ~= to then return end
	fire({ Type = "Transition", Direction = to, Submission = false })
	S.stats.denies += 1
	lastAction = "Deny " .. to
	task.delay(0.15, function() lastAction = "Deny " .. to .. " (" .. ov.IsGrappling.Transitioning.Move.Value .. ")" end)
	stopAfter(math.clamp((ov:GetAttribute("TransitionLength") or 0.8) + 0.15, 0.4, 1.6))
end

local function onFastTransition(v)
	if not cfg.autoEscape or not v:GetAttribute("FastTransition") then return end
	if not grappling(v) or dominant(v) or v:GetAttribute("TransitionCooldown") then return end
	if v.Hold.Submission.Value then return end
	if not roll(cfg.escapeChance) then return end
	local d = holdDef(v)
	local dir = dirTo(d, "Bottom", "Get Up") or "Up"
	fire({ Type = "Transition", Direction = dir, Submission = false })
	S.stats.escapes += 1
	lastAction = "Escape " .. dir
	stopAfter(1)
end

local DIRS = { "Up", "Left", "Right", "Down" }
local function subOptions(hold, prefix)
	local d = Moves[hold]
	local subs = d and d.Submissions
	local out = {}
	if not subs then return out end
	for _, dir in ipairs(DIRS) do
		local s = subs[prefix .. dir]
		if s and s ~= "" and Moves[s] then table.insert(out, { dir, s }) end
	end
	return out
end

local function routeToSub(start, prefix)
	local seen = { [start] = true }
	local queue = {}
	local d0 = Moves[start]
	for _, dir in ipairs(DIRS) do
		local nxt = d0 and d0.Transitions and d0.Transitions[prefix .. dir]
		if nxt and nxt ~= "" and nxt ~= "Get Up" and Moves[nxt] and not seen[nxt] then
			seen[nxt] = true
			table.insert(queue, { nxt, dir, 1 })
		end
	end
	local i = 1
	local found, best = {}, nil
	while queue[i] do
		local hold, first, depth = queue[i][1], queue[i][2], queue[i][3]
		i += 1
		if best and depth > best + 1 then break end
		if #subOptions(hold, prefix) > 0 then
			best = best or depth
			table.insert(found, { first, hold })
		end
		local d = Moves[hold]
		if depth < 4 and d and d.Transitions then
			for _, dir in ipairs(DIRS) do
				local nxt = d.Transitions[prefix .. dir]
				if nxt and nxt ~= "" and nxt ~= "Get Up" and Moves[nxt] and not seen[nxt] then
					seen[nxt] = true
					table.insert(queue, { nxt, first, depth + 1 })
				end
			end
		end
	end
	if #found == 0 then return nil end
	local pick = found[math.random(#found)]
	return pick[1], pick[2]
end

local lastSubTry = 0
local function trySubmit()
	if not cfg.autoSubmit then return end
	local v = myVals()
	if not grappling(v) or v.Hold.Submission.Value then return end
	if v:GetAttribute("TransitionCooldown") or v.IsGrappling.Transitioning.Value then return end
	if os.clock() - lastSubTry < 1.2 then return end
	local prefix = dominant(v) and "Control" or "Bottom"
	local options = subOptions(v.Hold.Value, prefix)
	local len = math.clamp((v:GetAttribute("TransitionLength") or 0.8) + 0.2, 0.5, 1.8)
	if #options == 0 then
		if not cfg.chaseSubs then return end
		local dir, goal = routeToSub(v.Hold.Value, prefix)
		if not dir then return end
		lastSubTry = os.clock()
		fire({ Type = "Transition", Direction = dir, Submission = false })
		lastAction = "Working toward " .. goal
		stopAfter(len)
		return
	end
	lastSubTry = os.clock()
	if not roll(cfg.submitChance) then return end
	local pick = options[math.random(#options)]
	fire({ Type = "Transition", Direction = pick[1], Submission = true })
	S.stats.subs += 1
	lastAction = "Submit " .. pick[2]
	stopAfter(len)
end

local miniState = nil
local function runMinigame()
	if not cfg.autoMinigame then return end
	local gui = LP.PlayerGui:FindFirstChild("Submission")
	if not gui then
		if miniState ~= nil then miniState = nil end
		return
	end
	local color, subType = gui:GetAttribute("Color"), gui:GetAttribute("SubType")
	if not color or not subType then return end
	local holder = gui:FindFirstChild(subType)
	if not holder then return end
	local mine = holder:FindFirstChild(color, true)
	if not mine or not mine:IsA("GuiObject") then return end
	local other
	for _, d in ipairs(holder:GetDescendants()) do
		if d:IsA("GuiObject") and d ~= mine and (d.Name == "Red" or d.Name == "Blue") and d.Name ~= color then other = d break end
	end
	local myX = mine.AbsolutePosition.X + mine.AbsoluteSize.X / 2
	local want
	local v = myVals()
	local attacking = v and dominant(v)
	if other then
		local ox = other.AbsolutePosition.X + other.AbsoluteSize.X / 2
		local tol = math.max(4, other.AbsoluteSize.X * 0.15)
		if attacking then
			if ox > myX + tol then want = false elseif ox < myX - tol then want = true end
		else
			local left = holder.AbsolutePosition.X + 8
			local right = holder.AbsolutePosition.X + holder.AbsoluteSize.X - 8
			if ox >= myX then
				want = myX > left
			else
				want = not (myX < right)
			end
		end
	end
	if want ~= miniState then
		miniState = want
		pcall(function() subRemote():FireServer(mine, want) end)
	end
end

local trackedOpp
local function clearOpp()
	for _, c in ipairs(S.oppConns) do pcall(function() c:Disconnect() end) end
	S.oppConns = {}
	trackedOpp = nil
	table.clear(S.tend)
end

local function hookOpp(model)
	clearOpp()
	if not model then return end
	trackedOpp = model
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum and (hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 3))
	if animator then
		table.insert(S.oppConns, animator.AnimationPlayed:Connect(function(track)
			if not (cfg.autoBlock or cfg.autoDodge) then return end
			local id = track.Animation and track.Animation.AnimationId:match("%d+")
			local info = id and strikeIndex[id]
			if info then
				S.lastKnown = os.clock()
				task.spawn(defend, info, track, model)
			end
		end))
	end
	local f = folderOf(model)
	local ov = f and f:FindFirstChild("Values")
	if ov then
		table.insert(S.oppConns, ov.IsStriking.Changed:Connect(function(on)
			if not on or not cfg.guessUnknown or not (cfg.autoBlock or cfg.autoDodge) then return end
			local started = os.clock()
			task.delay(0.15, function()
				if (S.lastKnown or 0) < started - 0.05 and ov.IsStriking.Value then task.spawn(defend, nil, nil, model) end
			end)
		end))
		table.insert(S.oppConns, ov.IsGrappling.Transitioning.To.Changed:Connect(function() task.spawn(onOppTransition, ov) end))
	end
end

local hookedVals
local function hookMe()
	local v = myVals()
	if not v or v == hookedVals then return end
	hookedVals = v
	local bd = myFolder():FindFirstChild("BodyDamage")
	if bd then
		for _, part in ipairs({ "Head", "Torso", "Legs" }) do
			local nv = bd:FindFirstChild(part)
			if nv then
				local last = nv.Value
				conn(nv.Changed:Connect(function(x)
					local p = S.pending
					if x < last - 0.5 and p.name and os.clock() - p.t < 1 then
						local sample = os.clock() - p.t
						local old = S.impact[p.name]
						S.impact[p.name] = old and (old * 0.6 + sample * 0.4) or sample
						S.pending = {}
					end
					last = x
				end))
			end
		end
	end
	conn(v:GetAttributeChangedSignal("FastTransition"):Connect(function() task.spawn(onFastTransition, v) end))
	conn(v.Opponent.Changed:Connect(function(m) hookOpp(m) end))
	hookOpp(v.Opponent.Value)
end

hookMe()
conn(PV.ChildAdded:Connect(function() task.defer(hookMe) end))
conn(LP.CharacterAdded:Connect(function() task.wait(1) hookMe() hookOpp(opponent()) end))

local lastGetUp = 0
local function tryStandUp()
	if not cfg.autoEscape then return end
	local v = myVals()
	if not v or grappling(v) or not v.Position.Value:find("Grounded") then return end
	if os.clock() - lastGetUp < 0.6 then return end
	lastGetUp = os.clock()
	fire({ Type = "GetUp" })
	S.stats.escapes += 1
	lastAction = "Stand up"
end

task.spawn(function()
	while alive() do
		local o = opponent()
		if o ~= trackedOpp then hookOpp(o) end
		pcall(trySubmit)
		pcall(tryStandUp)
		task.wait(0.15)
	end
end)
conn(RunService.RenderStepped:Connect(function() pcall(runMinigame) end))

local espHolder = Instance.new("Folder")
espHolder.Name = "EzeUCEsp"
pcall(function() espHolder.Parent = gethui and gethui() or game:GetService("CoreGui") end)
if not espHolder.Parent then espHolder.Parent = LP.PlayerGui end
S.espHolder = espHolder
local espTags = {}

local function pct(nv)
	if not nv then return "?" end
	local mx = nv:FindFirstChild("Max")
	local m = mx and mx.Value or 100
	if m <= 0 then return "?" end
	return tostring(math.floor(nv.Value / m * 100 + 0.5)) .. "%"
end

local function fighters()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Character then table.insert(list, p.Character) end
	end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("BotID") then table.insert(list, m) end
	end
	return list
end

local function espText(model, opp)
	local f = folderOf(model)
	local v = f and f:FindFirstChild("Values")
	local bd = f and f:FindFirstChild("BodyDamage")
	if not v or not bd then return nil end
	local lines = {}
	table.insert(lines, (opp and "[Opponent] " or "") .. model.Name)
	table.insert(lines, "Stamina " .. pct(v:FindFirstChild("Energy")) .. "  Guard meter " .. pct(bd:FindFirstChild("Block")))
	table.insert(lines, "Head " .. pct(bd:FindFirstChild("Head")) .. "  Body " .. pct(bd:FindFirstChild("Torso")) .. "  Legs " .. pct(bd:FindFirstChild("Legs")))
	local state
	if v.IsGrappling.Value and v.Hold.Value ~= "" then
		state = v.Hold.Value .. (v.IsGrappling.Dominant.Value and " (top)" or " (bottom)")
	elseif v.IsBlocking.Value then
		state = "Guard " .. tostring(v:GetAttribute("BlockType") or "up")
	elseif v.IsStriking.Value then
		state = "Striking"
	else
		state = v.Position.Value
	end
	if v:GetAttribute("Gassed") then state = state .. "  GASSED" end
	if v.IsRocked.Value then state = state .. "  ROCKED" end
	table.insert(lines, state)
	if opp and lastSeen ~= "none" then table.insert(lines, "Last strike: " .. lastSeen) end
	return table.concat(lines, "\n")
end

local function clearEsp()
	for m, b in pairs(espTags) do
		pcall(function() b:Destroy() end)
		espTags[m] = nil
	end
end

local function updateEsp()
	if not cfg.esp then
		if next(espTags) then clearEsp() end
		return
	end
	local opp = opponent()
	local keep = {}
	for _, m in ipairs(fighters()) do
		local head = m:FindFirstChild("Head")
		if head and (not cfg.espOppOnly or m == opp) then
			local text = espText(m, m == opp)
			if text then
				keep[m] = true
				local b = espTags[m]
				if not b or not b.Parent then
					b = Instance.new("BillboardGui")
					b.Name = "EzeUCTag"
					b.AlwaysOnTop = true
					b.Size = UDim2.fromOffset(240, 92)
					b.StudsOffset = Vector3.new(0, 3.2, 0)
					b.LightInfluence = 0
					local t = Instance.new("TextLabel")
					t.Name = "Text"
					t.BackgroundTransparency = 1
					t.Size = UDim2.fromScale(1, 1)
					t.Font = Enum.Font.GothamMedium
					t.TextSize = 13
					t.TextWrapped = true
					t.TextStrokeTransparency = 0.4
					t.TextYAlignment = Enum.TextYAlignment.Bottom
					t.Parent = b
					b.Parent = espHolder
					espTags[m] = b
				end
				b.Adornee = head
				b.Text.TextColor3 = m == opp and Color3.fromRGB(255, 120, 120) or Color3.fromRGB(150, 200, 255)
				b.Text.Text = text
			end
		end
	end
	for m, b in pairs(espTags) do
		if not keep[m] then
			pcall(function() b:Destroy() end)
			espTags[m] = nil
		end
	end
end

task.spawn(function()
	while alive() do
		pcall(updateEsp)
		task.wait(0.2)
	end
end)

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local win = Library:window({ name = "Eze Hub" })
local tab = win:Tab({ name = "Combat", icon = "lucide:swords" })

local def = tab:Section({ name = "Defense", side = "left" })
def:Toggle({ name = "Auto Block", default = cfg.autoBlock, Callback = function(v) cfg.autoBlock = v save() end })
def:Slider({ name = "Block Chance (%)", min = 0, max = 100, default = cfg.blockChance, decimals = 0, Callback = function(v) cfg.blockChance = v save() end })
def:Slider({ name = "Minimum Block Hold (s)", min = 0.2, max = 1.2, default = cfg.blockHold, decimals = 2, Callback = function(v) cfg.blockHold = v save() end })
def:Toggle({ name = "Auto Dodge", default = cfg.autoDodge, Callback = function(v) cfg.autoDodge = v save() end })
def:Slider({ name = "Dodge Chance (%)", min = 0, max = 100, default = cfg.dodgeChance, decimals = 0, Callback = function(v) cfg.dodgeChance = v save() end })
def:Slider({ name = "Dodge Timing Offset (ms)", min = -150, max = 150, default = cfg.dodgeOffset, decimals = 0, Callback = function(v) cfg.dodgeOffset = v save() end })
def:Toggle({ name = "Mix Ducks Into Dodges", default = cfg.duckMix, Callback = function(v) cfg.duckMix = v save() end })
def:Label({ name = "Reads the opponent's strike animation, looks up what it hits (head, body or legs) and answers with the right guard: high block, low block or leg check. Dodge only fires on head shots that can be slipped and waits until just before the hit lands, learning each move's timing during the fight; when the dodge roll fails it falls back to the block." })

local grap = tab:Section({ name = "Grappling", side = "right" })
grap:Toggle({ name = "Auto Deny (block transitions)", default = cfg.autoDeny, Callback = function(v) cfg.autoDeny = v save() end })
grap:Slider({ name = "Deny Chance (%)", min = 0, max = 100, default = cfg.denyChance, decimals = 0, Callback = function(v) cfg.denyChance = v save() end })
grap:Toggle({ name = "Auto Submit", default = cfg.autoSubmit, Callback = function(v) cfg.autoSubmit = v save() end })
grap:Slider({ name = "Submit Chance (%)", min = 0, max = 100, default = cfg.submitChance, decimals = 0, Callback = function(v) cfg.submitChance = v save() end })
grap:Toggle({ name = "Transition Toward Submissions", default = cfg.chaseSubs, Callback = function(v) cfg.chaseSubs = v save() end })
grap:Toggle({ name = "Auto Submission Minigame", default = cfg.autoMinigame, Callback = function(v) cfg.autoMinigame = v save() end })
grap:Toggle({ name = "Auto Escape From Bottom / Stand Up", default = cfg.autoEscape, Callback = function(v) cfg.autoEscape = v save() end })
grap:Slider({ name = "Escape Chance (%)", min = 0, max = 100, default = cfg.escapeChance, decimals = 0, Callback = function(v) cfg.escapeChance = v save() end })
grap:Label({ name = "Deny moves the same way the opponent is transitioning the moment it starts. Submit goes for a submission your current position allows, or transitions toward the closest position that has one, and plays the submission bar for you either way. Escape stands you up from the bottom in the opening right after the opponent's ground strike lands." })

local det = tab:Section({ name = "Detection", side = "left" })
det:Slider({ name = "Reaction Delay (ms)", min = 0, max = 400, default = cfg.reaction, decimals = 0, Callback = function(v) cfg.reaction = v save() end })
det:Slider({ name = "Random Extra Delay (ms)", min = 0, max = 200, default = cfg.jitter, decimals = 0, Callback = function(v) cfg.jitter = v save() end })
det:Slider({ name = "Detection Range (studs)", min = 4, max = 25, default = cfg.range, decimals = 0, Callback = function(v) cfg.range = v save() end })
det:Toggle({ name = "Guard Unknown Strikes By Tendency", default = cfg.guessUnknown, Callback = function(v) cfg.guessUnknown = v save() end })

local info = tab:Section({ name = "Live", side = "right" })
local seenLabel = info:Label({ name = "Last opponent move: none" })
local actLabel = info:Label({ name = "Last action: none" })
local statLabel = info:Label({ name = "Blocks 0 | Dodges 0 | Denies 0 | Subs 0 | Escapes 0" })
task.spawn(function()
	while alive() do
		local st = S.stats
		pcall(function()
			seenLabel.set("Last opponent move: " .. lastSeen)
			actLabel.set("Last action: " .. lastAction)
			statLabel.set(("Blocks %d | Dodges %d | Denies %d | Subs %d | Escapes %d"):format(st.blocks, st.dodges, st.denies, st.subs, st.escapes))
		end)
		task.wait(0.25)
	end
end)

local vtab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esec = vtab:Section({ name = "ESP", side = "left" })
esec:Toggle({ name = "Fighter ESP", default = cfg.esp, Callback = function(v) cfg.esp = v save() end })
esec:Toggle({ name = "Only Show My Opponent", default = cfg.espOppOnly, Callback = function(v) cfg.espOppOnly = v save() end })
esec:Label({ name = "Shows stamina, guard meter, head/body/legs health, guard or grappling position, gassed and rocked state, and the last strike read from the opponent." })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeUCQueued then
	G.EzeUCQueued = true
	pcall(qot, 'if not getgenv().EzeUC then loadstring(game:HttpGet("' .. LOADER .. '"))() end')
end

function S.Unload()
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	S.conns = {}
	clearOpp()
	clearEsp()
	pcall(function() espHolder:Destroy() end)
	if blocking then pcall(function() Remote:FireServer({ Type = "EndBlock" }) end) end
	if G.EzeUC == S then G.EzeUC = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
