local VERSION = "1.4.0"
local CFG_FILE = "vb_hub_cfg.json"

local G = getgenv()
local TOKEN = {}
G.EzeVBToken = TOKEN
if G.EzeVB and G.EzeVB.Unload then pcall(G.EzeVB.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end
if G.EzeVBToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local Remotes = RS:WaitForChild("VBRemotes")
local InputR = Remotes:WaitForChild("Input")
local IC = require(RS:WaitForChild("VBClient"):WaitForChild("InputCtl"))
local Config = require(RS:WaitForChild("VB"):WaitForChild("Config"))
local BallMath = require(RS.VB:WaitForChild("BallMath"))

local cfg = { silentAim = false, aimServe = true, lineInset = 0.3, clearCap = 16, edgeBias = 1.5, steepBias = 4, autoThunderTap = false, thunderTapT = 0.43, netGap = 2.5, lead = 0.35, reachBoost = false, curve = true, curveWidth = 10, curveBack = 12, autoSpike = false, minCloseness = 0.6 }
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do if cfg[k] ~= nil then cfg[k] = v end end end)
local function saveCfg() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local S = { conns = {}, cfg = cfg, aimed = 0, autoSwings = 0, lastSpot = "-", lastLand = "-" }
G.EzeVB = S
local function alive() return G.EzeVB == S end
local function conn(c) table.insert(S.conns, c) return c end

local function geo()
	local M = IC.Match
	if not M or not M.origin then return end
	return M, M.origin, M.myTeam == 1 and 1 or -1, M.depth or 33.5, (M.width or 37.5) / 2
end

local function enemies(o, side, depth, hw)
	local list = {}
	local function scan(parent)
		for _, m in ipairs(parent:GetChildren()) do
			local r = m ~= LP.Character and m:IsA("Model") and m:FindFirstChild("HumanoidRootPart")
			if r then
				local d = r.Position + r.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * cfg.lead - o
				if d.X * side > -1 and math.abs(d.X) < depth + 12 and math.abs(d.Z) < hw + 12 and math.abs(d.Y) < 40 then
					table.insert(list, Vector2.new(d.X * side, d.Z))
				end
			end
		end
	end
	scan(workspace)
	local vc = workspace:FindFirstChild("VBCharacters")
	if vc then scan(vc) end
	return list
end

local function gapTo(foes, p)
	local gap = 60
	for _, e in ipairs(foes) do
		local d = (e - p).Magnitude
		if d < gap then gap = d end
	end
	return gap
end

local function contactY(root, o)
	local ok, bi = pcall(IC.BallInfo)
	local mode = IC.GetMode and IC.GetMode()
	if ok and type(bi) == "table" and bi.traj and (mode == "air" or mode == "serveAir") then
		return BallMath.PosAt(bi.traj, workspace:GetServerTimeNow()).Y - o.Y
	end
	return root.Position.Y - o.Y + 4
end

local function computeSpot()
	local M, o, side, depth, hw = geo()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not M or not root then S.spot = nil return end
	local foes = enemies(o, side, depth, hw)
	local ex, sz = depth - cfg.lineInset, hw - cfg.lineInset
	local meters = Config.StudsToContactMeters(contactY(root, o))
	local minX = meters >= 4 and cfg.netGap or meters >= 3.6 and math.max(cfg.netGap, 4) or 8.5
	local high = meters >= 3.6
	local me = Vector2.new((root.Position.X - o.X) * side, root.Position.Z - o.Z)
	local blockers = {}
	for _, e in ipairs(foes) do if e.X < 5 then table.insert(blockers, e) end end
	local best, bestScore, bestGap
	for x = minX, ex + 0.01, 1 do
		for z = -sz, sz + 0.01, 1 do
			local p = Vector2.new(math.min(x, ex), z)
			local g = gapTo(foes, p)
			for _, b in ipairs(blockers) do
				local f = (b.X - me.X) / (p.X - me.X)
				if f > 0 and f < 1 then g = math.min(g, math.abs(me.Y + (p.Y - me.Y) * f - b.Y) * 2) end
			end
			local zEdge = (math.abs(z) / sz) ^ 4
			local score = math.min(g, cfg.clearCap) + g * 0.1 + cfg.edgeBias * zEdge
			if high then
				score += cfg.steepBias * (1 - (p.X - minX) / (ex - minX))
			else
				score += cfg.edgeBias * (p.X / ex) ^ 4
			end
			if not bestScore or score > bestScore then best, bestScore, bestGap = p, score, g end
		end
	end
	local deepEdge = best.X >= ex - 0.5
	local sideEdge = math.abs(best.Y) >= sz - 0.5
	local kind = best.X < 10 and "short" or deepEdge and sideEdge and "corner" or (deepEdge or sideEdge) and "line" or "open"
	local out = best.Y >= 0 and 1 or -1
	S.spot = Vector3.new(o.X + best.X * side, o.Y, o.Z + best.Y)
	S.pitch = Config.ComputeAimPitchRad(root.Position, S.spot)
	S.curveFrom = math.abs(best.Y) >= sz - 4 and best.X >= 18 and Vector3.new(o.X + (best.X - cfg.curveBack) * side, o.Y, o.Z + best.Y + out * cfg.curveWidth) or nil
	S.lastSpot = string.format("%s (depth %.1f, side %.1f, clear %.1f, contact %.2fm)", kind, best.X, best.Y, bestGap, meters)
end

local function faceDir()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local spot = S.spot
	if not root or not spot then return end
	local d = Vector3.new(spot.X - root.Position.X, 0, spot.Z - root.Position.Z)
	return d.Magnitude > 0.1 and d.Unit or nil, root
end

conn(RunService.Heartbeat:Connect(function()
	if not cfg.silentAim then return end
	pcall(computeSpot)
	local dir, root = faceDir()
	S.dir = dir
	if IC.GetMode and IC.GetMode() ~= "ground" and not (IC.Serving and not IC.Tossed) then
		if dir then
			IC._airFacingXZ = dir
			if S.pitch then IC._airPitchRad = S.pitch end
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
		end
	end
end))

local swung, peak = false, 0
local function swing()
	swung = true
	S.autoSwings += 1
	task.spawn(function()
		IC.PrimaryDown()
		task.wait()
		IC.PrimaryUp()
	end)
end

conn(RunService.Heartbeat:Connect(function()
	if not cfg.autoSpike or not IC.Enabled then return end
	local mode = IC.GetMode and IC.GetMode()
	if mode ~= "air" and mode ~= "serveAir" and mode ~= "serveToss" then swung, peak = false, 0 return end
	if swung then return end
	local ok, bi = pcall(IC.BallInfo)
	if not ok or type(bi) ~= "table" then return end
	if mode == "serveToss" then
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local traj = bi.traj or IC._lastTossTraj
		if not root or not traj or not IC.Tossed then return end
		local mods = Config.ComputeTraitModifiers(char) or {}
		local reach, _, _, ideal = Config.GetServeReachBounds(mods, IC.Match and IC.Match.mode, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad")
		local now = workspace:GetServerTimeNow()
		local rel = BallMath.PosAt(traj, now) - root.Position
		local nxt = BallMath.PosAt(traj, now + 1 / 30) - root.Position
		local flat = Vector3.new(rel.X, 0, rel.Z).Magnitude
		local off, nextOff = math.abs(rel.Y - ideal), math.abs(nxt.Y - ideal)
		if flat <= reach * 0.85 and off <= 1.1 and (nextOff >= off or nextOff > 1.1) then swing() end
		return
	end
	local close = tonumber(bi.reticleCloseness) or 0
	local ready = bi.reticleIdeal == true or (peak >= cfg.minCloseness and close < peak - 0.04)
	local M = IC.Match
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local traj = bi.traj or (mode == "serveAir" and IC._lastTossTraj)
	if not root or not traj or not M or not M.origin then return end
	if mode == "air" then
		if not bi.live or bi.toPlay ~= M.myTeam or bi.team == nil or bi.lastHitter == char then return end
		if bi.team == M.myTeam and (bi.touches or 0) >= 3 then return end
	elseif not IC.Serving then
		return
	end
	local now = workspace:GetServerTimeNow()
	if mode == "serveAir" then
		local H = Config.Hit
		local function inReach(t)
			local r = BallMath.PosAt(traj, t) - root.Position
			return Vector3.new(r.X, 0, r.Z).Magnitude <= H.JumpServeReachH and r.Y >= H.JumpServeLow and r.Y <= H.JumpServeHigh
		end
		if inReach(now) and (ready or not inReach(now + 1 / 20)) then swing() end
		if close > peak then peak = close end
		return
	end
	local mods = Config.ComputeTraitModifiers(char) or {}
	local touch = cfg.reachBoost or IC.DeviceMode == "touch"
	local reach, low, high = Config.GetSpikeReachBounds(mods, M.mode, false, false, root.Position.Y - M.origin.Y, touch, IC.DeviceMode == "gamepad", 0, 0)
	local vel = root.AssemblyLinearVelocity
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local g = Config.WorldGravity
	local function quality(dt)
		local bp = BallMath.PosAt(traj, now + dt)
		local rp = root.Position + Vector3.new(vel.X * dt, vel.Y * dt - 0.5 * g * dt * dt, vel.Z * dt)
		local r = bp - rp
		local flat = Vector3.new(r.X, 0, r.Z)
		if flat.Magnitude > reach + 0.35 or r.Y < low or r.Y > high then return 0, false end
		local fwd = look.Magnitude > 0.05 and flat:Dot(look.Unit) or 0
		local ok2, q, ideal = pcall(Config.EvalSpikeSweetSpot, flat.Magnitude, r.Y, fwd, vel.Y - g * dt, reach, low, high, mods, nil, bp.Y - M.origin.Y, 0, false)
		if not ok2 then return 0, false end
		return tonumber(q) or 0, ideal == true
	end
	local q, ideal = quality(0)
	local qn = quality(1 / 30)
	S.lastQ = q
	if ideal or (q >= cfg.minCloseness and qn < q) or (q > 0.05 and qn <= 0.01) then swing() end
end))

S.thunderTaps = 0
local function hookChar(char)
	conn(char:GetAttributeChangedSignal("ApproachAnim"):Connect(function()
		if not cfg.autoThunderTap or char:GetAttribute("ApproachAnim") ~= "twoTap" then return end
		local mods = Config.ComputeTraitModifiers(char) or {}
		if not mods.hasThunder or mods.hasJumpControl then return end
		S.tapSeq = (S.tapSeq or 0) + 1
		local seq = S.tapSeq
		task.delay(cfg.thunderTapT, function()
			if not alive() or S.tapSeq ~= seq or char:GetAttribute("ApproachAnim") ~= "twoTap" then return end
			IC.JumpDown()
			task.wait()
			IC.JumpUp()
			S.thunderTaps += 1
		end)
	end))
end
if LP.Character then hookChar(LP.Character) end
conn(LP.CharacterAdded:Connect(hookChar))

local AIM_VERBS = { spike = true, spikeAim = true, spikeStart = true, curveAim = true }

local oldNC
oldNC = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
	if self == InputR and alive() and not checkcaller() and getnamecallmethod() == "FireServer" then
		local verb, vec, opts = ...
		if cfg.reachBoost and type(opts) == "table" then
			opts.assist = true
			opts.pc = nil
		end
		local spot = S.spot
		if cfg.silentAim and spot and typeof(vec) == "Vector3" and (AIM_VERBS[verb] or (cfg.aimServe and verb == "bump" and IC.Serving and IC.Tossed)) then
			if type(opts) == "table" and verb ~= "bump" then
				if S.dir then opts.airFaceXZ = S.dir end
				if S.pitch then opts.airPitchRad = S.pitch end
			end
			if verb == "spike" or verb == "bump" then
				S.aimed += 1
				if cfg.curve and type(opts) == "table" and not opts.dumpSpike and S.curveFrom then opts.curveFrom = S.curveFrom end
			end
			return oldNC(self, verb, spot, opts, select(4, ...))
		end
	end
	return oldNC(self, ...)
end))

conn(Remotes:WaitForChild("Event").OnClientEvent:Connect(function(kind, data)
	if kind ~= "point" or type(data) ~= "table" or typeof(data.at) ~= "Vector3" then return end
	local M, o, side = geo()
	if not M then return end
	S.lastLand = string.format("depth %.1f, side %.1f (%s)", (data.at.X - o.X) * side, data.at.Z - o.Z, data.inCourt and "in" or "out")
end))

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key)
	return function(v) if cfg[key] ~= v then cfg[key] = v saveCfg() end end
end
local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function liveLabel(sec, getText)
	local l = sec:Label({ name = getText() })
	task.spawn(function()
		while alive() do
			pcall(l.set, getText())
			task.wait(0.25)
		end
	end)
end

local win = Library:window({ name = "Eze Hub" })

local atk = win:Tab({ name = "Attack", icon = "lucide:crosshair" })
local sa = atk:Section({ name = "Silent Aim", side = "left" })
toggle(sa, "Silent Aim", "silentAim")
toggle(sa, "Aim Serves Too", "aimServe")
sa:Slider({ name = "Line Inset", min = 0, max = 3, default = cfg.lineInset, decimals = 1, Callback = setCfg("lineInset") })
sa:Slider({ name = "Clear Distance", min = 4, max = 20, default = cfg.clearCap, decimals = 1, Callback = setCfg("clearCap") })
sa:Slider({ name = "Prefer Steep (near net)", min = 0, max = 10, default = cfg.steepBias, decimals = 1, Callback = setCfg("steepBias") })
sa:Slider({ name = "Prefer Sidelines", min = 0, max = 8, default = cfg.edgeBias, decimals = 1, Callback = setCfg("edgeBias") })
sa:Slider({ name = "Net Gap", min = 1, max = 6, default = cfg.netGap, decimals = 1, Callback = setCfg("netGap") })
sa:Slider({ name = "Predict Movement (s)", min = 0, max = 1, default = cfg.lead, decimals = 2, Callback = setCfg("lead") })
sa:Label({ name = "Scans the whole court and spikes the spot furthest from every enemy, using where they are running to. Prefers hitting steep, just past the net, when your contact is high enough (4.0 m for straight down, 3.6 m inside the 10-foot line); low contacts aim past the 10-foot line. Raise Line Inset if balls land out." })
toggle(sa, "Curve Into Corners", "curve")
sa:Slider({ name = "Curve Width", min = 2, max = 20, default = cfg.curveWidth, decimals = 1, Callback = setCfg("curveWidth") })
sa:Label({ name = "Bends the ball out and back in when the target is deep near a sideline. Needs the Curve trait equipped." })
local st = atk:Section({ name = "Status", side = "right" })
toggle(st, "Auto Spike Timing", "autoSpike")
toggle(st, "Reach Boost (hitbox)", "reachBoost")
st:Label({ name = "Jump as usual. The hub swings only when the ball is yours to play and inside your reach, at the best contact. For serves, just toss. Reach Boost sends the mobile assist flag, which gives a bigger hitbox and wider aim." })
st:Slider({ name = "Min Contact Quality", min = 0.2, max = 1, default = cfg.minCloseness, decimals = 2, Callback = setCfg("minCloseness") })
liveLabel(st, function() return "Target: " .. S.lastSpot end)
liveLabel(st, function() return "Last ball landed: " .. S.lastLand end)
liveLabel(st, function() return string.format("Contact quality: %.2f", S.lastQ or 0) end)
liveLabel(st, function() return "Aimed hits: " .. S.aimed .. "  |  Auto swings: " .. S.autoSwings end)

local styleTab = win:Tab({ name = "Style", icon = "lucide:zap" })
local th = styleTab:Section({ name = "Thunder", side = "left" })
toggle(th, "Auto Double-Tap (perfect)", "autoThunderTap")
th:Slider({ name = "Second Tap Delay (s)", min = 0.36, max = 0.52, default = cfg.thunderTapT, decimals = 2, Callback = setCfg("thunderTapT") })
th:Label({ name = "Tap jump once. The hub presses the second tap at the perfect moment for the +48% Thunder jump. Needs the Thunder style equipped." })
liveLabel(th, function()
	local char = LP.Character
	local mods = char and Config.ComputeTraitModifiers(char) or {}
	return (mods.hasThunder and "Thunder equipped" or "Thunder not equipped") .. "  |  Auto taps: " .. S.thunderTaps
end)

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local actions = miscTab:Section({ name = "Script", side = "left" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	if G.EzeVB == S then G.EzeVB = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
