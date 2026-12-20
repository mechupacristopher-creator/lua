local VERSION = "1.0.0"

local G = getgenv()
local autoload = G.EzeSolsAutoload
G.EzeSolsAutoload = nil
local TOKEN = {}
G.EzeSolsToken = TOKEN
local prev = G.EzeSols and G.EzeSols.cfg
if G.EzeSols and G.EzeSols.Unload then pcall(G.EzeSols.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

while LP:GetAttribute("Loaded") ~= true or not getactors()[1] do
	if G.EzeSolsToken ~= TOKEN then return end
	task.wait(0.5)
end
task.wait(1)
if G.EzeSolsToken ~= TOKEN then return end

local cfg = { fakeSlots = false, fakeAura = "", biomeNotify = false, antiAfk = false, spoofRolls = false, fakeRolls = 0, onlyCopied = false, pose = false }
local CFG_FILE = "solsrng_hub_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg }
G.EzeSols = S
local function alive() return G.EzeSols == S end
local function conn(c) table.insert(S.conns, c) return c end

local ACTOR_SRC = [==[
local chId = ...
local G = getgenv()
if G.EzeSolsA and G.EzeSolsA.stop then pcall(G.EzeSolsA.stop) end
local A = { conns = {}, restore = {}, items = {}, byIdx = {}, seeded = {}, templates = {}, clones = {}, hidden = {}, cur = nil, aliasHooked = {}, display = {}, busy = {}, tracks = {}, nameSet = {}, threads = {}, follow = {}, sconns = {} }
G.EzeSolsA = A

local ch = get_comm_channel(chId)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Utility = require(RS.Modules.Utility)
local Quad = require(RS.Modules.UI.Quad)
local ASUI = require(RS.Modules.UI.AuraStorageUI)
local RDB = require(RS.Storage.RarityDB)
local SP = require(RS.Packets.Storage)
local AuraP = require(RS.Packets.Aura)
local TierList = RS:WaitForChild("TierList")
local rep = Utility.Replica.WaitForReplica(LP)
local Store = ASUI.Store
local cache = debug.getupvalue(RDB.GetValue, 1)
local FAKE0 = 900000

local function toMain(...) ch:Fire("M", ...) end
local function on(sig, f) local c = sig:Connect(f) table.insert(A.conns, c) return c end
local function isFake(i) return type(i) == "number" and i >= FAKE0 end

local LIMBS = { Head = true, Torso = true, ["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true, HumanoidRootPart = true }
local SKIP = { face = true, roblox = true, Mesh = true, AFK = true, RightGrip = true, LeftGrip = true }
local BODY = {}
for _, n in ipairs({ "RootAttachment", "LeftFootAttachment", "RightFootAttachment", "RightShoulderAttachment", "RightGripAttachment",
	"LeftShoulderAttachment", "LeftGripAttachment", "HairAttachment", "HatAttachment", "FaceCenterAttachment", "FaceFrontAttachment",
	"LeftCollarAttachment", "RightCollarAttachment", "WaistFrontAttachment", "WaistBackAttachment", "WaistCenterAttachment",
	"NeckAttachment", "BodyFrontAttachment", "BodyBackAttachment", "Climbing", "Died", "FreeFalling", "GettingUp", "Jumping",
	"Landing", "Running", "Splash", "Swimming" }) do BODY[n] = true end

local function auraJoint(j, model)
	if j:IsA("Motor6D") then return false end
	for _, p in ipairs({ "Part0", "Part1" }) do
		local ok, v = pcall(function() return j[p] end)
		if ok and v and v:IsA("BasePart") and not (LIMBS[v.Name] and v.Parent == model) and not v:FindFirstAncestorOfClass("Accessory") then
			return true
		end
	end
	return false
end

local function auraBits(model)
	local out = {}
	for _, top in ipairs(model:GetChildren()) do
		if top:GetAttribute("EzeFake") then continue end
		if LIMBS[top.Name] and top:IsA("BasePart") then
			for _, c in ipairs(top:GetChildren()) do
				if SKIP[c.Name] or BODY[c.Name] or c:GetAttribute("EzeFake") then continue end
				if c:IsA("JointInstance") or c:IsA("WeldConstraint") then
					if auraJoint(c, model) then out[#out + 1] = { top.Name, c } end
					continue
				end
				if c:IsA("DataModelMesh") or c:IsA("Decal") then continue end
				out[#out + 1] = { top.Name, c }
			end
		elseif ((top:IsA("BasePart") or top:IsA("Model") or top:IsA("Folder")) and not LIMBS[top.Name] and top.Name ~= "float") or top:IsA("Highlight") then
			out[#out + 1] = { "", top }
		end
	end
	return out
end

local function cloneAll(inst)
	for _, d in ipairs(inst:GetDescendants()) do pcall(function() d.Archivable = true end) end
	inst.Archivable = true
	return inst:Clone()
end

local REFS = { "Part0", "Part1", "Attachment0", "Attachment1", "Adornee" }
local DIR = "eze_auras_saved"

local function relPath(inst, model)
	local t, x = {}, inst
	while x and x ~= model do table.insert(t, 1, x.Name) x = x.Parent end
	if x ~= model then return nil end
	return table.concat(t, "/")
end

local function resolve(model, path)
	local x = model
	for seg in path:gmatch("[^/]+") do x = x and x:FindFirstChild(seg) end
	return x
end

local function fileOf(name) return DIR .. "/" .. name:gsub("[^%w_%- ]", "_") end

local function setMeta(inst, key, val)
	local s = inst:FindFirstChild("__" .. key) or Instance.new("StringValue")
	s.Name = "__" .. key
	s.Value = val
	s.Parent = inst
end
local function getMeta(inst, key)
	local s = inst:FindFirstChild("__" .. key)
	return s and s:IsA("StringValue") and s.Value or nil
end

local function defaultAnims()
	local s = {}
	local an = game:GetService("StarterPlayer").StarterCharacterScripts:FindFirstChild("Animate")
	if an then for _, d in ipairs(an:GetDescendants()) do if d:IsA("Animation") then s[d.AnimationId] = true end end end
	return s
end

local function bound(obj, f) return function(_, ...) return f(obj, ...) end end
local function wrapSignal(sig)
	return setmetatable({}, { __index = function(_, k)
		if k == "Connect" or k == "connect" or k == "Once" or k == "ConnectParallel" then
			return function(_, fn)
				local c = sig[k](sig, fn)
				table.insert(A.sconns, c)
				return c
			end
		end
		local v = sig[k]
		return type(v) == "function" and bound(sig, v) or v
	end })
end
local function wrapService(svc)
	return setmetatable({}, { __index = function(_, k)
		local v = svc[k]
		if typeof(v) == "RBXScriptSignal" then return wrapSignal(v) end
		return type(v) == "function" and bound(svc, v) or v
	end })
end
local gameProxy = setmetatable({}, { __index = function(_, k)
	if k == "GetService" or k == "getService" or k == "FindService" then
		return function(_, n) local s = game:GetService(n) return s and wrapService(s) end
	end
	local v = game[k]
	if typeof(v) == "Instance" and v:IsA("RunService") then return wrapService(v) end
	return type(v) == "function" and bound(game, v) or v
end })
local function track(th) table.insert(A.threads, th) return th end
local taskProxy = setmetatable({
	spawn = function(f, ...) return track(task.spawn(f, ...)) end,
	defer = function(f, ...) return track(task.defer(f, ...)) end,
	delay = function(t, f, ...) return track(task.delay(t, f, ...)) end,
}, { __index = task })
function sandboxEnv(s)
	return setmetatable({
		script = s, game = gameProxy, Game = gameProxy, task = taskProxy,
		spawn = function(f) return track(task.spawn(f)) end,
		delay = function(t, f) return track(task.delay(t, f)) end,
	}, { __index = getfenv() })
end

FIXGUI = { "Size", "Position", "CanvasSize", "CornerRadius", "Padding", "PaddingTop", "PaddingBottom", "PaddingLeft",
	"PaddingRight", "CellSize", "CellPadding", "TextTransparency", "TextStrokeTransparency", "BackgroundTransparency", "ImageTransparency" }

local function num(n) return string.format("%.17g", n) end
function ser(v)
	local t = typeof(v)
	if t == "UDim2" then return "U2:" .. num(v.X.Scale) .. "," .. num(v.X.Offset) .. "," .. num(v.Y.Scale) .. "," .. num(v.Y.Offset) end
	if t == "UDim" then return "U1:" .. num(v.Scale) .. "," .. num(v.Offset) end
	if t == "number" then return "N:" .. num(v) end
	if t == "CFrame" then
		local c = { v:GetComponents() }
		for i, x in ipairs(c) do c[i] = num(x) end
		return "CF:" .. table.concat(c, ",")
	end
	if t == "Color3" then return "C3:" .. num(v.R) .. "," .. num(v.G) .. "," .. num(v.B) end
	return nil
end
function deser(s)
	local kind, rest = s:match("^(%w+):(.*)$")
	if not kind then return nil end
	local n = rest:split(",")
	for i, x in ipairs(n) do n[i] = tonumber(x) or 0 end
	if kind == "U2" and #n == 4 then return UDim2.new(n[1], n[2], n[3], n[4]) end
	if kind == "U1" and #n == 2 then return UDim.new(n[1], n[2]) end
	if kind == "N" then return n[1] end
	if kind == "CF" and #n == 12 then return CFrame.new(table.unpack(n)) end
	if kind == "C3" and #n == 3 then return Color3.new(n[1], n[2], n[3]) end
	return nil
end

local function buildTemplate(model)
	local bits = auraBits(model)
	if #bits == 0 then return nil end
	local root = Instance.new("Folder")
	local map = {}
	for _, b in ipairs(bits) do
		local src = b[2]
		local ok, c = pcall(cloneAll, src)
		if ok and c then
			map[src] = c
			local sd, cd = src:GetDescendants(), c:GetDescendants()
			if #sd == #cd then for i = 1, #sd do map[sd[i]] = cd[i] end end
			local hn = b[1] == "" and "_char" or b[1]
			local holder = root:FindFirstChild(hn)
			if not holder then holder = Instance.new("Folder") holder.Name = hn holder.Parent = root end
			c.Parent = holder
		end
	end
	local nextId = 0
	local function idOf(target)
		local cur = getMeta(target, "EzeId")
		if cur then return cur end
		nextId += 1
		setMeta(target, "EzeId", tostring(nextId))
		return tostring(nextId)
	end
	for orig, c in pairs(map) do
		for _, p in ipairs(REFS) do
			local ok, v = pcall(function() return orig[p] end)
			if ok and typeof(v) == "Instance" then
				if map[v] then
					pcall(function() c[p] = map[v] end)
					setMeta(c, "EzeRef_" .. p, "@" .. idOf(map[v]))
				else
					local rp = relPath(v, model)
					if rp then setMeta(c, "EzeRef_" .. p, rp) end
					pcall(function() c[p] = nil end)
				end
			end
		end
	end
	local srcRoot = model:FindFirstChild("HumanoidRootPart")
	local drop = {}
	for orig, c in pairs(map) do
		if c:IsA("LuaSourceContainer") then
			local keep = c:IsA("LocalScript") or (c:IsA("Script") and orig.RunContext == Enum.RunContext.Client)
			if keep then
				local ok, src = pcall(decompile, orig)
				if ok and type(src) == "string" and #src > 0 then
					setMeta(c, "EzeSrc", src)
					pcall(function() c.Enabled = false end)
				else
					keep = false
				end
			end
			if not keep then drop[#drop + 1] = c end
		elseif c:IsA("BasePart") and orig.Anchored and srcRoot then
			local rel = srcRoot.CFrame:ToObjectSpace(orig.CFrame)
			setMeta(c, "EzeRel", table.concat({ rel:GetComponents() }, ","))
		end
	end
	for _, d in ipairs(drop) do pcall(function() d:Destroy() end) end
	for orig, c in pairs(map) do
		if c.Parent then
			local props = c:IsA("Attachment") and { "CFrame" } or c:IsA("BasePart") and { "Color" }
				or (c:IsA("GuiBase2d") or c:IsA("UIComponent")) and FIXGUI or nil
			if props then
				for _, p in ipairs(props) do
					local ok, v = pcall(function() return orig[p] end)
					local s = ok and ser(v)
					if s then setMeta(c, "EzeP_" .. p, s) end
				end
			end
		end
	end
	for _, c in pairs(map) do
		if c.Parent and c:IsA("LuaSourceContainer") and getMeta(c, "EzeSrc") then
			local groups = {}
			for _, s in ipairs(c.Parent:GetChildren()) do
				if s:IsA("GuiObject") then groups[s.Name] = groups[s.Name] or {} table.insert(groups[s.Name], s) end
			end
			for _, g in pairs(groups) do
				local hasHidden = false
				for _, s in ipairs(g) do if not s.Visible then hasHidden = true end end
				if hasHidden and #g > 1 then
					for _, s in ipairs(g) do if s.Visible then s:Destroy() end end
				end
			end
		end
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("LuaSourceContainer") and not getMeta(d, "EzeSrc") then d:Destroy() end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	local def = defaultAnims()
	local pose = Instance.new("Configuration")
	pose.Name = "_pose"
	local swapped = {}
	local srcAnimate = model:FindFirstChild("Animate")
	if srcAnimate then
		for _, d in ipairs(srcAnimate:GetDescendants()) do
			if d:IsA("Animation") and d.AnimationId ~= "" and not def[d.AnimationId] then
				local v = Instance.new("StringValue")
				v.Name = "swap"
				v.Value = d.AnimationId
				setMeta(v, "Path", relPath(d, srcAnimate))
				v.Parent = pose
				swapped[d.AnimationId] = true
			end
		end
	end
	if animator then
		for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
			local id = t.Animation and t.Animation.AnimationId
			if id and id ~= "" and not def[id] and not swapped[id] and t.Looped then
				local v = Instance.new("StringValue")
				v.Name = "track"
				v.Value = id
				setMeta(v, "Priority", t.Priority.Name)
				v.Parent = pose
			end
		end
	end
	if #pose:GetChildren() > 0 then pose.Parent = root else pose:Destroy() end
	return root
end

local TPLV = 5
local loadSaved
local function isSaved(name)
	if not A.templates[name] then loadSaved(name) end
	local t = A.templates[name]
	return t ~= nil and (tonumber(getMeta(t, "EzeV")) or 1) >= TPLV
end

local function pieceCount(model)
	local n = 0
	for _, b in ipairs(auraBits(model)) do n += 1 + #b[2]:GetDescendants() end
	return n
end

local function capture(name, model, force)
	if type(name) ~= "string" or name == "" or not model then return false end
	if not force and isSaved(name) then return true end
	if A.busy[name] then return false end
	A.busy[name] = true
	local a = pieceCount(model)
	task.wait(0.6)
	local b = pieceCount(model)
	if a == 0 or math.abs(a - b) > math.max(10, a * 0.2) or not model.Parent then A.busy[name] = nil return false end
	local ok, root = pcall(buildTemplate, model)
	A.busy[name] = nil
	if not ok or not root then return false end
	root.Name = name
	setMeta(root, "EzeV", tostring(TPLV))
	A.templates[name] = root
	pcall(makefolder, DIR)
	pcall(saveinstance, root, { FilePath = fileOf(name) })
	return true
end

function loadSaved(name)
	if A.templates[name] then return true end
	local f = fileOf(name) .. ".rbxm"
	if not (isfile and isfile(f)) then return false end
	local ok, objs = pcall(function() return game:GetObjects(getcustomasset(f)) end)
	if ok and objs and objs[1] then A.templates[name] = objs[1] return true end
	return false
end

local function loadAll()
	local n = 0
	local ok, files = pcall(listfiles, DIR)
	if not ok or type(files) ~= "table" then return 0 end
	for _, f in ipairs(files) do
		if f:sub(-5) == ".rbxm" then
			local ok2, objs = pcall(function() return game:GetObjects(getcustomasset(f)) end)
			local r = ok2 and objs and objs[1]
			if r and r.Name ~= "" and not A.templates[r.Name] then A.templates[r.Name] = r n += 1 end
		end
	end
	return n
end

local function copyAll()
	local new, skipped = 0, 0
	local done = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local name = p:GetAttribute("AuraName")
		local char = p.Character
		if name and name ~= "" and char and not done[name] and not (p == LP and A.cur) then
			done[name] = true
			if isSaved(name) then
				skipped += 1
			elseif capture(name, char) then
				new += 1
			end
		end
	end
	return new, skipped
end

local function prepare(inst, char)
	local list = inst:GetDescendants()
	table.insert(list, inst)
	for _, d in ipairs(list) do
		if d:IsA("LuaSourceContainer") then
			if getMeta(d, "EzeSrc") then
				pcall(function() d.Enabled = false end)
			else
				pcall(function() d:Destroy() end)
			end
			continue
		end
		for _, p in ipairs(REFS) do
			local rp = getMeta(d, "EzeRef_" .. p)
			if rp then pcall(function() d[p] = resolve(char, rp) end) end
		end
		if d:IsA("BasePart") then
			local rel = getMeta(d, "EzeRel")
			local nums = rel and rel:split(",")
			if nums and #nums == 12 then
				for i, n in ipairs(nums) do nums[i] = tonumber(n) or 0 end
				d.Anchored = true
				table.insert(A.follow, { d, CFrame.new(table.unpack(nums)) })
			else
				d.Anchored = false
			end
			d.Massless = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	for _, d in ipairs(list) do
		if d:IsA("StringValue") and d.Name:sub(1, 9) == "__EzeRef_" then pcall(function() d:Destroy() end) end
	end
end

function rebootAnimate(char)
	local rb = char and char:FindFirstChild("Animate") and char.Animate:FindFirstChild("Reboot")
	if rb and rb:IsA("BindableFunction") then task.spawn(pcall, rb.Invoke, rb) end
end

local function stopPose()
	for _, t in ipairs(A.tracks or {}) do pcall(function() t:Stop(0.2) t:Destroy() end) end
	A.tracks = {}
	local changed = false
	for anim, id in pairs(A.animRestore or {}) do
		if anim.Parent and anim:GetAttribute("EzeSwap") == anim.AnimationId then pcall(function() anim.AnimationId = id end) changed = true end
	end
	A.animRestore = {}
	if changed then rebootAnimate(LP.Character) end
end

local function playPose(root, char)
	stopPose()
	local pose = A.poseOn and root:FindFirstChild("_pose")
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not pose or not animator then return end
	local myAnimate = char:FindFirstChild("Animate")
	local swappedAny = false
	for _, v in ipairs(pose:GetChildren()) do
		if v.Name == "swap" and myAnimate then
			local a = resolve(myAnimate, getMeta(v, "Path") or "")
			if a and a:IsA("Animation") then
				if A.animRestore[a] == nil then A.animRestore[a] = a.AnimationId end
				a.AnimationId = v.Value
				a:SetAttribute("EzeSwap", v.Value)
				swappedAny = true
			end
		elseif v.Name ~= "swap" then
			local anim = Instance.new("Animation")
			anim.AnimationId = v.Value
			local ok, t = pcall(animator.LoadAnimation, animator, anim)
			if ok and t then
				t.Looped = true
				t.Priority = Enum.AnimationPriority[getMeta(v, "Priority") or "Action"] or Enum.AnimationPriority.Action
				t:Play(0.2)
				table.insert(A.tracks, t)
			end
		end
	end
	if swappedAny then rebootAnimate(char) end
end

local function clearClones()
	for _, t in ipairs(A.threads) do pcall(task.cancel, t) end
	A.threads = {}
	for _, c in ipairs(A.sconns) do pcall(function() c:Disconnect() end) end
	A.sconns = {}
	A.follow = {}
	for _, c in ipairs(A.clones) do pcall(function() c:Destroy() end) end
	A.clones = {}
	local char = LP.Character
	if char then
		for _, d in ipairs(char:GetDescendants()) do
			if d:GetAttribute("EzeFake") then pcall(function() d:Destroy() end) end
		end
	end
end

local function restoreReal()
	local char = LP.Character
	if char and A.hiddenChar == char and LP:GetAttribute("AuraName") == A.hiddenAura then
		for _, h in ipairs(A.hidden) do
			if h[2] and h[2].Parent then pcall(function() h[1].Parent = h[2] end) end
		end
	end
	A.hidden = {}
	A.hiddenChar = nil
end

local function hideReal(char)
	for _, b in ipairs(auraBits(char)) do
		local inst = b[2]
		table.insert(A.hidden, { inst, inst.Parent })
		pcall(function() inst.Parent = nil end)
	end
	A.hiddenChar = char
	A.hiddenAura = LP:GetAttribute("AuraName")
end

local function apply(name)
	local char = LP.Character
	local tpl = A.templates[name]
	if not char or not tpl then return false end
	clearClones()
	local realAura = LP:GetAttribute("AuraName")
	if realAura and not A.templates[realAura] and A.hiddenChar ~= char then
		local ok, r = pcall(buildTemplate, char)
		if ok and r then
			r.Name = realAura
			setMeta(r, "EzeV", tostring(TPLV))
			A.templates[realAura] = r
			task.spawn(function()
				if not (isfile and isfile(fileOf(realAura) .. ".rbxm")) then
					pcall(makefolder, DIR)
					pcall(saveinstance, r, { FilePath = fileOf(realAura) })
				end
			end)
		end
	end
	if A.hiddenChar ~= char then A.hidden = {} hideReal(char) end
	local copy = tpl:Clone()
	local ids = {}
	for _, d in ipairs(copy:GetDescendants()) do
		local id = getMeta(d, "EzeId")
		if id then ids[id] = d end
	end
	for _, d in ipairs(copy:GetDescendants()) do
		for _, p in ipairs(REFS) do
			local s = d:FindFirstChild("__EzeRef_" .. p)
			if s and s:IsA("StringValue") and s.Value:sub(1, 1) == "@" then
				pcall(function() d[p] = ids[s.Value:sub(2)] end)
				s:Destroy()
			end
		end
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("StringValue") and d.Name == "__EzeId" then
			d:Destroy()
		elseif d:IsA("StringValue") and d.Name:sub(1, 7) == "__EzeP_" then
			local v = deser(d.Value)
			local target, p = d.Parent, d.Name:sub(8)
			if v ~= nil then pcall(function() target[p] = v end) end
			d:Destroy()
		end
	end
	for _, holder in ipairs(copy:GetChildren()) do
		if holder:IsA("Folder") then
			local parent = holder.Name == "_char" and char or char:FindFirstChild(holder.Name)
			for _, c in ipairs(holder:GetChildren()) do
				if parent then
					c:SetAttribute("EzeFake", true)
					prepare(c, char)
					c.Parent = parent
					table.insert(A.clones, c)
				end
			end
		end
	end
	copy:Destroy()
	for _, c in ipairs(A.clones) do
		local list = c:GetDescendants()
		table.insert(list, c)
		for _, s in ipairs(list) do
			local src = s:IsA("LuaSourceContainer") and getMeta(s, "EzeSrc")
			if src then
				local fn = loadstring(src)
				if fn then
					setfenv(fn, sandboxEnv(s))
					table.insert(A.threads, task.spawn(function() pcall(fn) end))
				end
			end
		end
	end
	playPose(tpl, char)
	return true
end

local function discovered(name)
	if name == "Common" then return true end
	local d = rep.Data
	return d and type(d.DiscoveredAura) == "table" and table.find(d.DiscoveredAura, name) ~= nil
end

local function preview(name)
	if A.templates[name] or not discovered(name) then return A.templates[name] ~= nil end
	local holder = workspace.Map.Miscs:FindFirstChild(LP.Name)
	if not holder then return false end
	local function sig()
		local rig = holder:FindFirstChild("Rig")
		if not rig then return "" end
		local t = {}
		for _, b in ipairs(auraBits(rig)) do t[#t + 1] = b[1] .. "." .. b[2].Name end
		table.sort(t)
		return table.concat(t, "|")
	end
	local before = sig()
	if before:find("." .. name, 1, true) then return capture(name, holder.Rig) end
	AuraP.LoadPreview.send(name)
	local t0 = os.clock()
	local now = before
	repeat task.wait(0.25) now = sig() until (now ~= before and now ~= "") or os.clock() - t0 > 8
	if now == before then return false end
	task.wait(1)
	local rig = holder:FindFirstChild("Rig")
	return rig and capture(name, rig) or false
end

local function setEquipped(name)
	A.cur = name
	toMain("state", name or "")
	local item = Store.CurrentItem
	if item and isFake(Store.SelectedIndex) then Store.IsEquipped = A.byIdx[Store.SelectedIndex] == name end
end

local function equip(name)
	if not A.templates[name] then loadSaved(name) end
	if not A.templates[name] then preview(name) end
	if not A.templates[name] then
		toMain("notify", name .. " can't be shown yet: its look only loads when someone in your server wears it or you've discovered it.")
		return false
	end
	if apply(name) then setEquipped(name) return true end
	return false
end

local function unequip()
	stopPose()
	clearClones()
	restoreReal()
	setEquipped(nil)
end

local function infoFor(name)
	local v = cache[name]
	if type(v) == "table" then return v end
	local tl = TierList:FindFirstChild(name:split("_")[1])
	local r = tl and tl.Value or nil
	v = { Value = name, Index = 0, GeneralRarity = r, Rarity = r, Requirement = "",
		RarityString = r and ("1 in " .. Utility.FormatNumber(r)) or "Special", TierOverride = not r and "Event" or nil }
	local ui = RS.Assets.TiersUI:FindFirstChild(name)
	local txt = ui and ui:IsA("TextLabel") and ui.Text or ""
	if txt:find("[\128-\255]") and not txt:find("<") then
		v.DisplayValue = txt
		A.display[name] = txt
	end
	cache[name] = v
	A.seeded[name] = v
	return v
end

do
	local orig = RDB.GetValueName
	RDB.GetValueName = function(self, n, ...)
		if A.display[n] then return A.display[n] end
		return orig(self, n, ...)
	end
	table.insert(A.restore, function() RDB.GetValueName = orig end)
end

local function tierOf(info)
	return info.TierOverride or (info.Unobtainable and "Unobtainable") or (tostring(info.Requirement or ""):find("Required") and "Challenged")
		or (info.LimitedTimestamp and "Event") or Utility.GetTierByRarity(info.GeneralRarity)
end

local ALIAS = { Usseewa = "ado ussewa usewa", Show = "ado", Odo = "ado", Monstruo = "ado", Vivarium = "ado" }
local function aliasHit(name)
	local q = tostring(Store.SearchText or ""):gsub(" ", ""):lower()
	local al = (ALIAS[name:split("_")[1]] or "") .. (A.display[name] and (" " .. name:gsub(" ", ""):lower()) or "")
	return q ~= "" and al ~= "" and al:find(q, 1, true) ~= nil
end
function applyAlias()
	for name, it in pairs(A.items) do
		local obj = it.__object
		if obj and aliasHit(name) then
			obj.Visible = true
			if not A.aliasHooked[obj] then
				A.aliasHooked[obj] = true
				on(obj:GetPropertyChangedSignal("Visible"), function()
					if not obj.Visible and aliasHit(name) then obj.Visible = true end
				end)
			end
		end
	end
end
for _, d in ipairs(ASUI.Window:GetDescendants()) do
	if d:IsA("TextBox") and d.PlaceholderText == "Search..." then
		on(d:GetPropertyChangedSignal("Text"), function() task.delay(0.05, applyAlias) end)
	end
end

local function onFakeClick(item)
	local name = A.byIdx[item.AuraIndex]
	if not name then return end
	infoFor(name)
	Store.IsSpecialAura = false
	Store.CurrentItem = item
	Store.SelectedIndex = item.AuraIndex
	Store.IsEquipped = A.cur == name
	Store.IsLocked = false
	Store.SelectedName = name
	local rng = Random.new(#name * 7919 + string.byte(name, 1) * 31 + string.byte(name, -1))
	local total = math.max(tonumber(LP:GetAttribute("Rolls")) or 0, 50000)
	local rarity = tonumber(infoFor(name).GeneralRarity) or 1000000
	Store.Rolls = math.floor(total * rng:NextNumber(0.15, 0.95))
	Store.Luck = math.clamp(rarity / rng:NextNumber(20000, 400000), 1, 99) * rng:NextNumber(1, 3) + rng:NextNumber(0, 1)
	Store.DiscoverTime = os.time() - rng:NextInteger(2, 220) * 86400 - rng:NextInteger(0, 86399)
	Store.HasSerial = false
end

local function owned()
	local s = {}
	local d = rep.Data
	if d and type(d.InventoryAuras) == "table" then
		for _, a in ipairs(d.InventoryAuras) do if type(a) == "table" and a.Name then s[a.Name] = true end end
	end
	return s
end

local names = {}
do
	local seen = {}
	local function add(n)
		if seen[n] or n == "Archived" or n == "Test" or n:sub(1, 2) == "--" then return end
		seen[n] = true
		local tl = TierList:FindFirstChild(n:split("_")[1])
		names[#names + 1] = { Name = n, Value = tl and tl.Value or 0 }
	end
	for _, c in ipairs(TierList:GetChildren()) do add(c.Name) end
	for _, c in ipairs(RS.Assets.TiersUI:GetChildren()) do add(c.Name) end
	for _, f in ipairs(RS.Assets.TierSkinUIs:GetChildren()) do
		for _, s in ipairs(f:GetChildren()) do add(f.Name .. "_" .. s.Name) end
	end
	table.sort(names, function(a, b) if a.Value ~= b.Value then return a.Value > b.Value end return a.Name < b.Name end)
	A.nameSet = seen
end

local function injectSlots()
	local list = Store.RegularList
	if not list then return end
	local own = owned()
	for k in pairs(A.templates) do
		if not A.nameSet[k] then A.nameSet[k] = true names[#names + 1] = { Name = k, Value = 0 } end
	end
	for i, c in ipairs(names) do
		local name = c.Name
		local item = A.items[name]
		if own[name] or (A.onlyCopied and not A.templates[name]) then
			if item then
				if Store.CurrentItem == item then Store.SelectedIndex = nil Store.CurrentItem = nil end
				pcall(function() item:Destroy() end)
				A.items[name] = nil
			end
		elseif not item or not item.__object or not item.__object.Parent then
			local info = infoFor(name)
			local idx = FAKE0 + i
			local ok, it = pcall(ASUI.Item, {
				AuraName = name, AuraIndex = idx, SortIndex = 100000 + i, Locked = false,
				AuraTier = tierOf(info), Callback = onFakeClick, IsNew = false,
			})
			if ok and it then
				it._AuraData = { Name = name, Locked = false }
				it._AuraInfo = info
				it.__object:SetAttribute("EzeFake", true)
				A.items[name] = it
				A.byIdx[idx] = name
				Quad.Mount(list, it)
			end
		end
	end
end

local function removeSlots()
	local fakeCur = false
	for _, it in pairs(A.items) do
		if Store.CurrentItem == it then fakeCur = true end
		pcall(function() it:Destroy() end)
	end
	A.items = {}
	if fakeCur or isFake(Store.SelectedIndex) then Store.SelectedIndex = nil Store.CurrentItem = nil end
end

local function reply(resultPacket, data)
	local ok, ls = pcall(resultPacket.getListeners)
	if ok and type(ls) == "table" then
		for _, f in pairs(ls) do if type(f) == "function" then task.spawn(pcall, f, data) end end
	end
end
local function guard(pk, fakeIdx, onFake)
	local orig = pk.send
	pk.send = function(v, ...)
		local idx = fakeIdx(v)
		if isFake(idx) then return onFake(idx) end
		A.lastReal = os.clock()
		return orig(v, ...)
	end
	table.insert(A.restore, function() pk.send = orig end)
end
guard(SP.Equip, function(v) return type(v) == "table" and v.i end, function(idx)
	local name = A.byIdx[idx]
	if name and A.cur == name then
		unequip()
		reply(SP.EquipResult, { s = true, e = false })
	elseif name then
		task.spawn(function()
			local ok = equip(name)
			reply(SP.EquipResult, ok and { s = true, e = true } or { s = false, m = "This aura isn't copied yet." })
		end)
	end
end)
guard(SP.EquipSpecial, function(v) return v end, function() reply(SP.EquipResult, { s = false, m = "Not available." }) end)
guard(SP.Lock, function(v) return v end, function() reply(SP.LockResult, { s = false, m = "Copied auras can't be locked." }) end)
guard(SP.Remove, function(v) return type(v) == "table" and v.id end, function()
	reply(SP.RemoveResult, { s = false, m = "Copied auras can't be removed." })
end)

local stuckAt
function unstick()
	if A.loadInfo == nil then
		A.loadInfo, A.tryEquip = false, false
		for _, f in ipairs(getgc(false)) do
			if type(f) == "function" and islclosure(f) and debug.info(f, "s"):find("AuraStorageClient") then
				local n = debug.info(f, "n")
				if n == "LoadAuraInfo" then A.loadInfo = f
				elseif n == "TryEquip" and #debug.getupvalues(f) >= 4 then A.tryEquip = f end
			end
		end
	end
	local L, E = A.loadInfo, A.tryEquip
	local stuck = (L and debug.getupvalue(L, 1) == false) or (E and debug.getupvalue(E, 1) == false)
	if not stuck or os.clock() - (A.lastReal or 0) < 10 then stuckAt = nil return end
	stuckAt = stuckAt or os.clock()
	if os.clock() - stuckAt < 2 then return end
	stuckAt = nil
	if L and debug.getupvalue(L, 1) == false then debug.setupvalue(L, 1, true) end
	if E then
		if debug.getupvalue(E, 1) == false then debug.setupvalue(E, 1, true) end
		if debug.getupvalue(E, 4) == false then debug.setupvalue(E, 4, true) end
	end
	for _, b in ipairs({ Store.EquipButton, Store.LockButton, Store.RemoveButton }) do
		pcall(function() b.Processing = false end)
	end
end


local function watchPlayer(p)
	local function grab()
		task.wait(2)
		if not A.alive then return end
		local char = p.Character
		local name = p:GetAttribute("AuraName")
		if not char or not name or name == "" then return end
		if p == LP and A.cur then return end
		capture(name, char)
	end
	on(p:GetAttributeChangedSignal("AuraName"), function()
		task.spawn(grab)
		if p == LP and A.cur then
			task.spawn(function()
				task.wait(1.5)
				if not A.alive or not A.cur then return end
				local char = LP.Character
				if char then capture(LP:GetAttribute("AuraName"), char) end
				A.hidden = {}
				A.hiddenChar = nil
				apply(A.cur)
			end)
		end
	end)
	on(p.CharacterAdded, function()
		if p == LP and A.cur then
			task.spawn(function()
				task.wait(3)
				if A.alive and A.cur then A.hidden = {} A.hiddenChar = nil apply(A.cur) end
			end)
		else
			task.spawn(grab)
		end
	end)
	task.spawn(grab)
end
A.alive = true
on(game:GetService("RunService").RenderStepped, function()
	if #A.follow == 0 then return end
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local cf = hrp.CFrame
	for _, f in ipairs(A.follow) do
		if f[1].Parent then f[1].CFrame = cf * f[2] end
	end
end)
for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
on(Players.PlayerAdded, watchPlayer)

on(ch.Event, function(to, cmd, arg)
	if to ~= "A" then return end
	if cmd == "slots" then
		A.slots = arg
		if arg then pcall(injectSlots) else removeSlots() end
	elseif cmd == "equip" then
		task.spawn(equip, arg)
	elseif cmd == "unequip" then
		unequip()
	elseif cmd == "copyall" then
		task.spawn(function()
			local new, skipped = copyAll()
			toMain("notify", ("Copied %d new aura(s), %d already saved."):format(new, skipped))
		end)
	elseif cmd == "loadall" then
		task.spawn(function()
			local n = loadAll()
			local total = 0
			for _ in pairs(A.templates) do total += 1 end
			if arg then toMain("notify", ("Loaded %d saved aura(s). %d ready to use."):format(n, total)) end
		end)
	elseif cmd == "onlycopied" then
		A.onlyCopied = arg
	elseif cmd == "pose" then
		A.poseOn = arg
		local char = LP.Character
		if A.cur and char and A.templates[A.cur] then playPose(A.templates[A.cur], char) else stopPose() end
	elseif cmd == "stop" then
		A.stop()
	end
end)

task.spawn(function()
	while A.alive do
		if A.slots then pcall(injectSlots) pcall(applyAlias) end
		pcall(unstick)
		task.wait(1)
	end
end)

function A.stop()
	A.alive = false
	if G.EzeSolsA == A then G.EzeSolsA = nil end
	for _, c in ipairs(A.conns) do pcall(function() c:Disconnect() end) end
	for _, f in ipairs(A.restore) do pcall(f) end
	pcall(removeSlots)
	pcall(unequip)
	for name, v in pairs(A.seeded) do if cache[name] == v then cache[name] = nil end end
end

do
	local t = {}
	for _, c in ipairs(names) do t[#t + 1] = c.Name end
	toMain("ready", table.concat(t, "\n"))
end
]==]

local chId, ch = create_comm_channel()
S.ch = ch
local function toActor(...) ch:Fire("A", ...) end
local ready = false
local Library

local function notify(text)
	if Library then pcall(function() Library:create_notification({ name = text, duration = 5 }) end) end
end

local stateLabel
conn(ch.Event:Connect(function(to, cmd, arg)
	if to ~= "M" then return end
	if cmd == "ready" then
		S.names = arg
		ready = true
	elseif cmd == "notify" then
		notify(arg)
	elseif cmd == "state" then
		if stateLabel then pcall(stateLabel.set, "Showing: " .. (arg ~= "" and arg or "your real aura")) end
	end
end))
run_on_actor(getactors()[1], ACTOR_SRC, chId)
local t0 = os.clock()
repeat task.wait(0.1) until ready or os.clock() - t0 > 15
if not ready or not alive() then return end

local auraNames = string.split(S.names or "", "\n")

local biomeConn
local function setBiome(v)
	cfg.biomeNotify = v
	if biomeConn then biomeConn:Disconnect() biomeConn = nil end
	if v then
		local SI = RS:WaitForChild("ServerInfo")
		biomeConn = conn(SI:GetAttributeChangedSignal("CurrentBiome"):Connect(function()
			notify("Biome: " .. tostring(SI:GetAttribute("CurrentBiome")))
		end))
	end
end

local afkConn
local function setAfk(v)
	cfg.antiAfk = v
	if afkConn then afkConn:Disconnect() afkConn = nil end
	if v then
		local VU = game:GetService("VirtualUser")
		afkConn = conn(LP.Idled:Connect(function()
			pcall(function() VU:CaptureController() VU:ClickButton2(Vector2.new()) end)
		end))
	end
end

if cfg.fakeRolls <= 0 then cfg.fakeRolls = Random.new():NextInteger(1000000, 3500000) end
S.realRolls = LP:GetAttribute("Rolls")
local lastSet
local function pushRolls()
	if not cfg.spoofRolls then return end
	S.baseRolls = S.baseRolls or S.realRolls or 0
	lastSet = cfg.fakeRolls + math.max(0, (S.realRolls or 0) - S.baseRolls)
	LP:SetAttribute("Rolls", lastSet)
end
conn(LP:GetAttributeChangedSignal("Rolls"):Connect(function()
	local v = LP:GetAttribute("Rolls")
	if v == lastSet then return end
	S.realRolls = v
	pushRolls()
end))
local function setSpoof(v)
	cfg.spoofRolls = v
	if v then pushRolls() else lastSet = nil LP:SetAttribute("Rolls", S.realRolls) end
end

pcall(setthreadidentity, 8)
Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local winProps = { name = "Eze Hub" }
if autoload then winProps.discord = false end
local win = Library:window(winProps)

local auraTab = win:Tab({ name = "Auras", icon = "lucide:sparkles" })
local st = auraTab:Section({ name = "Aura Storage", side = "left" })
st:Toggle({ name = "Unlock All Auras", default = cfg.fakeSlots, Callback = function(v)
	cfg.fakeSlots = v
	toActor("slots", v)
end })
st:Toggle({ name = "Only Show Copied Auras", default = cfg.onlyCopied, Callback = function(v)
	cfg.onlyCopied = v
	toActor("onlycopied", v)
end })
st:Label({ name = "Every aura shows up in the game's Auras menu. Pick one and press Equip there. Only you see it." })

local cp = auraTab:Section({ name = "Copied Auras", side = "left" })
cp:Button({ name = "Copy All Auras In Server", Callback = function() toActor("copyall") end })
cp:Button({ name = "Load Saved Auras", Callback = function() toActor("loadall", true) end })
cp:Toggle({ name = "Copy Aura Pose", default = cfg.pose, Callback = function(v)
	cfg.pose = v
	toActor("pose", v)
end })
cp:Label({ name = "Copies the look of every aura people are wearing and saves it, so it works in any server, even private ones. Each aura is saved once. Pose: other players DO see the pose, but not the aura." })

local ch2 = auraTab:Section({ name = "Aura Changer", side = "right" })
ch2:Dropdown({ name = "Aura", items = auraNames, default = cfg.fakeAura ~= "" and cfg.fakeAura or auraNames[#auraNames], Callback = function(v)
	S.pick = v
end })
ch2:Button({ name = "Show Aura", Callback = function()
	local name = S.pick or cfg.fakeAura
	if name and name ~= "" then cfg.fakeAura = name toActor("equip", name) end
end })
ch2:Button({ name = "Back To Real Aura", Callback = function()
	cfg.fakeAura = ""
	toActor("unequip")
end })
stateLabel = ch2:Label({ name = "Showing: your real aura" })
ch2:Label({ name = "An aura's look loads once someone in your server wears it or you've discovered it." })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local ms = miscTab:Section({ name = "Utility", side = "left" })
ms:Toggle({ name = "Biome Notifier", default = cfg.biomeNotify, Callback = setBiome })
ms:Toggle({ name = "Anti-AFK", default = cfg.antiAfk, Callback = setAfk })
local sp = miscTab:Section({ name = "Roll Count", side = "left" })
sp:Toggle({ name = "Spoof Roll Count", default = cfg.spoofRolls, Callback = setSpoof })
sp:Textbox({ name = "Fake Rolls", default = tostring(cfg.fakeRolls), Callback = function(t)
	local n = tonumber((tostring(t):gsub("[^%d]", "")))
	if n and n > 0 then cfg.fakeRolls = n S.baseRolls = S.realRolls pushRolls() end
end })
sp:Label({ name = "Shows a bigger roll count on your stats and player list, and keeps counting up as you roll. Only on your screen: other players still see your real rolls." })
local actions = miscTab:Section({ name = "Hub", side = "right" })
actions:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI. Unload puts the game back to normal." })

function S.Unload()
	if G.EzeSols == S then G.EzeSols = nil end
	pcall(toActor, "stop")
	if cfg.spoofRolls then pcall(LP.SetAttribute, LP, "Rolls", S.realRolls) end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
end

toActor("onlycopied", cfg.onlyCopied)
toActor("pose", cfg.pose)
toActor("loadall", false)
if cfg.fakeSlots then toActor("slots", true) end
if cfg.biomeNotify then setBiome(true) end
if cfg.antiAfk then setAfk(true) end
if cfg.spoofRolls then setSpoof(true) end
if cfg.fakeAura ~= "" then toActor("equip", cfg.fakeAura) end

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeSolsQueued then
	G.EzeSolsQueued = true
	pcall(qot, 'if not getgenv().EzeSols then getgenv().EzeSolsAutoload = true loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"))() end')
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
