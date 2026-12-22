local VERSION = "1.6.0"
local CFG_FILE = "vb_hub_cfg.json"

local G = getgenv and getgenv() or _G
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
local AimR = Remotes:FindFirstChild("Aim")
local function say(text)
	warn("[Eze Hub] " .. text)
	pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = text, Duration = 12 }) end)
end
local loaded, IC, Config, BallMath = pcall(function()
	return require(RS:WaitForChild("VBClient"):WaitForChild("InputCtl")), require(RS:WaitForChild("VB"):WaitForChild("Config")), require(RS.VB:WaitForChild("BallMath"))
end)
if not loaded then
	say("Your executor can't load this game's modules (require), so the hub can't run on it.")
	return
end

local cfg = { silentAim = false, aimServe = true, curve = true, redirect = true, autoSpike = false, minCloseness = 0.6, autoThunderTap = false, thunderTapT = 0.43, azureHold = true, longReach = false, reachRange = 24, autoBump = false, autoDive = false, autoMove = false, jumpBoost = 1, instantTurn = false, autoApproach = false, jumpLead = 0.62, aimStyle = "Open Spot", autoReload = true, infStamina = false, snipeTech = false }
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do if cfg[k] ~= nil then cfg[k] = v end end end)
local function saveCfg() pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end) end

local S = { conns = {}, cfg = cfg, aimed = 0, autoSwings = 0, reachHits = 0, bumps = 0, dives = 0, spikeSpeed = 75, scanCost = 0, lastSpot = "-", lastLand = "-" }
G.EzeVB = S
local function alive() return G.EzeVB == S end
local function conn(c) table.insert(S.conns, c) return c end

local function geo()
	local M = IC.Match
	if not M or not M.origin then return end
	return M, M.origin, M.myTeam == 1 and 1 or -1, M.depth or 33.5, (M.width or 37.5) / 2
end

local INSET = 0.6
local SAFE = 0.3
local RUN = 24
local REACT = 0.25

local function enemies(o, side, depth, hw)
	local list = {}
	local function scan(parent)
		for _, m in ipairs(parent:GetChildren()) do
			local r = m ~= LP.Character and m:IsA("Model") and m:FindFirstChild("HumanoidRootPart")
			if r then
				local v = r.AssemblyLinearVelocity
				local d = r.Position + Vector3.new(v.X, 0, v.Z) * REACT - o
				if d.X * side > -1 and math.abs(d.X) < depth + 12 and math.abs(d.Z) < hw + 12 and math.abs(d.Y) < 40 then
					table.insert(list, { x = d.X * side, z = d.Z, air = r.Position.Y - o.Y > 5 })
				end
			end
		end
	end
	scan(workspace)
	local vc = workspace:FindFirstChild("VBCharacters")
	if vc then scan(vc) end
	return list
end

local function contactY(root, o)
	local ok, bi = pcall(IC.BallInfo)
	local mode = IC.GetMode and IC.GetMode()
	if ok and type(bi) == "table" and bi.traj and (mode == "air" or mode == "serveAir") then
		return BallMath.PosAt(bi.traj, workspace:GetServerTimeNow()).Y - o.Y
	end
	return math.max(root.Position.Y - o.Y + 4, IC.Serving and 0 or 16)
end

local candX, candZ, candS = {}, {}, {}
local function computeSpot()
	local M, o, side, depth, hw = geo()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not M or not root then S.spot = nil return end
	local foes = enemies(o, side, depth, hw)
	local ex, sz = depth - INSET, hw - INSET
	local cy = contactY(root, o)
	local meters = Config.StudsToContactMeters(cy)
	local minX = meters >= 4 and 2.5 or meters >= 3.6 and 4 or 7.6
	local mx, mz = (root.Position.X - o.X) * side, root.Position.Z - o.Z
	local speed = math.max(S.spikeSpeed, 30)
	local netClear = Config.NetHeight + Config.Ball.Radius + 1.6
	local serving = IC.Serving == true
	if serving then minX = 16 end
	local classic = serving or cfg.aimStyle == "Corners & Lines"
	local high = not serving and meters >= 3.6
	if S.scanCost > 0.003 then S.coarse = true end
	local step = S.coarse and 2 or 1
	local n, bestI, bestScore = 0, nil, nil
	local x = minX
	while x <= ex + 0.001 do
		local clears = serving or mx >= -0.5 or cy * x / (x - mx) >= netClear
		local depthPart = (x - minX) / (ex - minX)
		local z = -sz
		while z <= sz + 0.001 do
			local flight = math.sqrt((x - mx) ^ 2 + (z - mz) ^ 2 + cy * cy) / speed
			local reach, gap = 99, 60
			for i = 1, #foes do
				local e = foes[i]
				local d = math.sqrt((e.x - x) ^ 2 + (e.z - z) ^ 2)
				if d < gap then gap = d end
				local t = REACT + math.max(0, d - 4.5) / RUN
				if e.air and e.x < 5 then
					local f = (e.x - mx) / (x - mx)
					if f > 0 and f < 1 then
						local miss = math.abs(mz + (z - mz) * f - e.z)
						if miss < 3 then t = -1 end
						gap = math.min(gap, miss * 2)
					end
				end
				if t < reach then reach = t end
			end
			local score
			if classic then
				score = math.min(gap, 16) + gap * 0.1 + 1.5 * (math.abs(z) / sz) ^ 4
				if high then
					score += 4 * (1 - depthPart)
				else
					score += 1.5 * (x / ex) ^ 4
				end
			else
				score = math.min(reach - flight, SAFE) * 4 - flight
				if high then score += 1.2 * (1 - depthPart) end
			end
			if not clears then score -= 100 end
			n += 1
			candX[n], candZ[n], candS[n] = x, z, score
			if not bestScore or score > bestScore then bestI, bestScore = n, score end
			if z >= sz then break end
			z = math.min(z + step, sz)
		end
		if x >= ex then break end
		x = math.min(x + step, ex)
	end
	if not bestI then S.spot = nil return end
	local floor = bestScore - (classic and 2.5 or 0.25)
	local jump = S.jumpId or 0
	if S.pickJump ~= jump or not S.pickSpot then
		local pool, fresh = {}, {}
		for i = 1, n do
			if candS[i] >= floor then
				table.insert(pool, i)
				if not S.lastPick or (candX[i] - S.lastPick.X) ^ 2 + (candZ[i] - S.lastPick.Y) ^ 2 > 64 then table.insert(fresh, i) end
			end
		end
		local from = #fresh > 0 and fresh or pool
		local i = from[math.random(1, #from)]
		S.pickSpot = Vector2.new(candX[i], candZ[i])
		S.pickJump = jump
	end
	local px, pz, near, nd = S.pickSpot.X, S.pickSpot.Y, bestI, math.huge
	for i = 1, n do
		if candS[i] >= floor then
			local d = (candX[i] - px) ^ 2 + (candZ[i] - pz) ^ 2
			if d < nd then near, nd = i, d end
		end
	end
	local bx, bz = candX[near], candZ[near]
	S.pickSpot = Vector2.new(bx, bz)
	local out = bz >= 0 and 1 or -1
	S.spot = Vector3.new(o.X + bx * side, o.Y, o.Z + bz)
	S.pitch = Config.ComputeAimPitchRad(root.Position, S.spot)
	S.curveFrom = bx >= 12 and Vector3.new(o.X + (bx - 12) * side, o.Y, o.Z + bz + out * 10) or nil
	S.lastSpot = string.format("depth %.1f, side %.1f, contact %.2fm", bx, bz, meters)
end

local function faceDir()
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local spot = S.spot
	if not root or not spot then return end
	local d = Vector3.new(spot.X - root.Position.X, 0, spot.Z - root.Position.Z)
	return d.Magnitude > 0.1 and d.Unit or nil, root
end

local canAim = hookmetamethod ~= nil and getnamecallmethod ~= nil

local function attacking()
	if IC.GetMode() ~= "ground" then return true end
	local M, bi = IC.Match, IC.BallInfo()
	return M and type(bi) == "table" and bi.live and bi.team == M.myTeam and bi.toPlay == M.myTeam and (bi.touches or 0) >= 1 and (bi.touches or 0) < 3 and bi.lastHitter ~= LP.Character
end

conn(RunService.Heartbeat:Connect(function()
	if not cfg.silentAim or not canAim then S.attacking = false return end
	local now = os.clock()
	local grounded = not IC.GetMode or IC.GetMode() == "ground"
	local okA, att = pcall(attacking)
	att = okA and att and true or false
	if att and not S.attacking then
		S.lastPick = S.pickSpot
		S.jumpId = (S.jumpId or 0) + 1
		S.scanT = 0
	end
	if not grounded and S.wasGrounded then S.scanT = 0 end
	S.attacking = att
	S.wasGrounded = grounded
	local serving = IC.Serving == true
	if serving and not S.wasServing then
		S.lastPick = S.pickSpot
		S.jumpId = (S.jumpId or 0) + 1
		S.scanT = 0
	end
	S.wasServing = serving
	local rate = math.max(grounded and 0.25 or 0.05, S.scanCost * 20)
	if (S.attacking or serving) and now - (S.scanT or 0) >= rate then
		S.scanT = now
		pcall(computeSpot)
		S.scanCost = S.scanCost * 0.5 + (os.clock() - now) * 0.5
	end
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

local swung, peak, azHold = false, 0, nil
local function swing()
	swung = true
	S.autoSwings += 1
	task.spawn(function()
		IC.PrimaryDown()
		task.wait()
		IC.PrimaryUp()
	end)
end

local function reachBounds(char, root, M)
	local mods = Config.ComputeTraitModifiers(char) or {}
	local reach, low, high = Config.GetSpikeReachBounds(mods, M.mode, false, false, root.Position.Y - M.origin.Y, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad", 0, 0)
	return mods, reach, low, high
end

local reaching = false
local function sniping() return cfg.snipeTech and S.hasSnipe == true end
local function useReach() return cfg.longReach or sniping() end
local function reachSwing(root, traj, M, mods, reach, low, high, press)
	reaching = true
	swung = true
	S.reachHits += 1
	local side = M.myTeam == 1 and 1 or -1
	local dir = S.dir or Vector3.new(side, 0, 0)
	local back = root.CFrame
	local function place()
		local bp = BallMath.PosAt(traj, workspace:GetServerTimeNow())
		local pos = Vector3.new(bp.X - side * 1.5, root.Position.Y, bp.Z)
		root.CFrame = CFrame.lookAt(pos, pos + dir)
	end
	task.spawn(function()
		for _ = 1, 5 do place() RunService.Heartbeat:Wait() end
		pcall(press)
		for _ = 1, 4 do place() RunService.Heartbeat:Wait() end
		root.CFrame = back
		reaching = false
	end)
end

local function longReachReady(traj, root, M, reach, low, high)
	local now = workspace:GetServerTimeNow()
	local function inNormal(t)
		local r = BallMath.PosAt(traj, t) - root.Position
		return Vector3.new(r.X, 0, r.Z).Magnitude <= reach + 0.35 and r.Y >= low and r.Y <= high
	end
	for i = 0, 18 do
		if inNormal(now + i / 30) then return false end
	end
	local bp = BallMath.PosAt(traj, now)
	local dy = bp.Y - root.Position.Y
	return Vector3.new(bp.X - root.Position.X, 0, bp.Z - root.Position.Z).Magnitude <= (sniping() and 30 or cfg.reachRange) and dy >= low and dy <= high, dy
end

local origDown, origUp = IC.PrimaryDown, IC.PrimaryUp
local heldUp = false
IC.PrimaryDown = function(...)
	local args = table.pack(...)
	if alive() and useReach() and not cfg.autoSpike and not reaching and IC.GetMode and IC.GetMode() == "air" then
		local ok, bi = pcall(IC.BallInfo)
		local M = IC.Match
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if ok and type(bi) == "table" and bi.traj and bi.live and M and M.origin and root and bi.toPlay == M.myTeam then
			local mods, reach, low, high = reachBounds(char, root, M)
			if longReachReady(bi.traj, root, M, reach, low, high) then
				heldUp = false
				reachSwing(root, bi.traj, M, mods, reach, low, high, function()
					origDown(table.unpack(args, 1, args.n))
					task.wait()
					if heldUp then heldUp = false origUp() end
				end)
				return
			end
		end
	end
	return origDown(...)
end
IC.PrimaryUp = function(...)
	if reaching then heldUp = true return end
	return origUp(...)
end

conn(RunService.Heartbeat:Connect(function()
	local mode = IC.GetMode and IC.GetMode()
	if mode ~= "air" and mode ~= "serveAir" and mode ~= "serveToss" then
		swung, peak = false, 0
		if azHold then azHold = nil pcall(IC.PrimaryUp) end
		return
	end
	if swung or not IC.Enabled or not (cfg.autoSpike or useReach()) then return end
	local ok, bi = pcall(IC.BallInfo)
	if not ok or type(bi) ~= "table" then return end
	local M = IC.Match
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not M or not M.origin then return end
	if mode == "serveToss" then
		local traj = bi.traj or IC._lastTossTraj
		if not cfg.autoSpike or not traj or not IC.Tossed then return end
		local mods = Config.ComputeTraitModifiers(char) or {}
		local reach, _, _, ideal = Config.GetServeReachBounds(mods, M.mode, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad")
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
	local traj = bi.traj or (mode == "serveAir" and IC._lastTossTraj)
	if not traj then return end
	local now = workspace:GetServerTimeNow()
	if mode == "serveAir" then
		if not IC.Serving or not cfg.autoSpike then return end
		local H = Config.Hit
		local function inReach(t)
			local r = BallMath.PosAt(traj, t) - root.Position
			return Vector3.new(r.X, 0, r.Z).Magnitude <= H.JumpServeReachH and r.Y >= H.JumpServeLow and r.Y <= H.JumpServeHigh
		end
		if inReach(now) and (ready or not inReach(now + 1 / 20)) then swing() end
		if close > peak then peak = close end
		return
	end
	if not bi.live or bi.toPlay ~= M.myTeam or bi.team == nil or bi.lastHitter == char then return end
	if bi.team == M.myTeam and (bi.touches or 0) >= 3 then return end
	local mods = Config.ComputeTraitModifiers(char) or {}
	local reach, low, high = Config.GetSpikeReachBounds(mods, M.mode, false, false, root.Position.Y - M.origin.Y, IC.DeviceMode == "touch", IC.DeviceMode == "gamepad", 0, 0)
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
	local best = ideal or (q >= cfg.minCloseness and qn < q)
	local leaving = q > 0.05 and qn <= 0.01

	if useReach() and cfg.autoSpike and q <= 0 and not reaching and longReachReady(traj, root, M, reach, low, high) then
		local mid = (low + high) / 2
		local nx = BallMath.PosAt(traj, now + 1 / 30).Y - (root.Position.Y + vel.Y / 30)
		local _, dy = longReachReady(traj, root, M, reach, low, high)
		if dy <= mid or nx < low or nx > high then
			if azHold then
				reachSwing(root, traj, M, mods, reach, low, high, function() azHold = nil origUp() end)
			else
				reachSwing(root, traj, M, mods, reach, low, high, function() origDown() task.wait() origUp() end)
			end
			return
		end
	end
	if not cfg.autoSpike then return end

	if cfg.azureHold and mods.hasAngelicGrace then
		local A = Config.AzureDragon or {}
		local full = (Config.Charge and Config.Charge.Spike or 0.44) * (mods.spikeChargeMult or 1)
		local dragon = full + (A.ChargeTime or 0.38) * (A.HardHitOvercharge or 0.36) + 0.03
		local limit = full + (A.HoverLimit or 0.74) - 0.08
		if not azHold then
			azHold = os.clock()
			IC.PrimaryDown()
			return
		end
		local held = os.clock() - azHold
		if held >= limit or leaving or (held >= dragon and best) then
			azHold = nil
			swung = true
			S.autoSwings += 1
			IC.PrimaryUp()
		end
		return
	end
	if best or leaving then swing() end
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

local function redirect()
	task.wait(0.085)
	if not alive() or not cfg.silentAim or not AimR or not S.spot then return end
	AimR:FireServer("curveAim", S.spot, { airFaceXZ = S.dir, airPitchRad = S.pitch })
	S.redirects = (S.redirects or 0) + 1
end

local function trackSpeed()
	task.wait(0.12)
	local ok, bi = pcall(IC.BallInfo)
	if ok and type(bi) == "table" and bi.traj and bi.traj.V and bi.lastHitter == LP.Character then
		local v = bi.traj.V.Magnitude
		if v > 20 and v < 400 then S.spikeSpeed = S.spikeSpeed * 0.6 + v * 0.4 end
	end
end

local function rewrite(self, verb, vec, opts)
	local spot = S.spot
	if not alive() or not cfg.silentAim or not spot or typeof(vec) ~= "Vector3" then return end
	if not AIM_VERBS[verb] and not (cfg.aimServe and verb == "bump" and IC.Serving and IC.Tossed) then return end
	if type(opts) == "table" and verb ~= "bump" then
		if S.dir then opts.airFaceXZ = S.dir end
		if S.pitch then opts.airPitchRad = S.pitch end
	end
	if verb == "spike" or verb == "bump" then
		S.aimed += 1
		if type(opts) == "table" and not opts.dumpSpike then
			opts.curveFrom = cfg.curve and S.hasCurve and S.curveFrom or nil
		end
		if verb == "spike" then
			task.defer(trackSpeed)
			if cfg.redirect and S.hasCurve then task.defer(redirect) end
		end
	end
	return spot
end

if canAim then
	local box = G.EzeVBBox
	if not box then
		box = {}
		local wrap = newcclosure or function(f) return f end
		local oldNC
		local ok, err = pcall(function()
			oldNC = hookmetamethod(game, "__namecall", wrap(function(self, ...)
				if box.rewrite and (self == box.input or self == box.aim) and getnamecallmethod() == "FireServer" then
					local verb, vec, opts = ...
					local good, spot = pcall(box.rewrite, self, verb, vec, opts)
					if good and spot then return oldNC(self, verb, spot, opts, select(4, ...)) end
				end
				return oldNC(self, ...)
			end))
		end)
		if ok and oldNC then G.EzeVBBox = box else canAim = false warn("[Eze Hub] hook failed: " .. tostring(err)) end
	end
	box.input, box.aim, box.rewrite = InputR, AimR, rewrite
end
if not canAim then say("Silent Aim is off: your executor doesn't support hookmetamethod. Everything else still works.") end

local moveGoal, moveT = nil, 0
RunService:BindToRenderStep("EzeVBMove", Enum.RenderPriority.Last.Value, function()
	if not moveGoal or os.clock() - moveT > 0.3 then return end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	local d = Vector3.new(moveGoal.X - root.Position.X, 0, moveGoal.Z - root.Position.Z)
	if d.Magnitude > 0.8 then hum:Move(d.Unit) end
end)

local approachJumped = 0
conn(RunService.Heartbeat:Connect(function()
	if not cfg.autoApproach or not IC.Enabled or IC.Serving then return end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local M = IC.Match
	local ok, bi = pcall(IC.BallInfo)
	if not root or not M or not M.origin or not ok or type(bi) ~= "table" or not bi.live or not bi.traj then return end
	if bi.toPlay ~= M.myTeam or bi.team ~= M.myTeam or (bi.touches or 0) < 1 or (bi.touches or 0) >= 3 or bi.lastHitter == char then return end
	if IC.GetMode() ~= "ground" or os.clock() - approachJumped < 1.2 then return end
	local side = M.myTeam == 1 and 1 or -1
	local tc = BallMath.TimeToHeight(bi.traj, M.origin.Y + 16)
	if not tc then return end
	local p = BallMath.PosAt(bi.traj, bi.traj.T + tc)
	if (p.X - M.origin.X) * side > 0 then return end
	local dt = bi.traj.T + tc - workspace:GetServerTimeNow()
	if dt <= 0 then return end
	local mods = Config.ComputeTraitModifiers(char) or {}
	local thunder = mods.hasThunder and not mods.hasJumpControl
	local spot = Vector3.new(p.X - side * 1, 0, p.Z)
	local snipe = sniping()
	if snipe then spot = Vector3.new(M.origin.X - side * math.min((M.depth or 33.5) - 1, math.abs(p.X - M.origin.X) + 27), 0, p.Z) end
	local lead = cfg.jumpLead + (thunder and 0.44 or 0)
	local runUp = mods.hasBeastPounce and 14 or 0
	local goal = (runUp > 0 and dt > lead + 0.75) and spot - Vector3.new(side * runUp, 0, 0) or spot
	moveGoal, moveT = goal, os.clock()
	local flat = Vector2.new(spot.X - root.Position.X, spot.Z - root.Position.Z).Magnitude
	if dt <= lead and (flat < 4 or snipe and (M.origin.X - root.Position.X) * side > 13) then
		approachJumped = os.clock()
		task.spawn(function()
			local fwd = S.dir or Vector3.new(side, 0, 0)
			for _ = 1, 3 do
				moveGoal = nil
				root.CFrame = CFrame.lookAt(root.Position, root.Position + fwd)
				RunService.Heartbeat:Wait()
			end
			IC.JumpDown()
			task.wait()
			IC.JumpUp()
			if thunder and not cfg.autoThunderTap then
				task.wait(cfg.thunderTapT)
				IC.JumpDown()
				task.wait()
				IC.JumpUp()
			end
		end)
	end
end))

local origStep = Config.StepAirFacingXZ
Config.StepAirFacingXZ = function(cur, desired, ...)
	if S.attacking and S.dir and alive() and cfg.silentAim and not IC.Serving then desired = S.dir end
	return origStep(cur, desired, ...)
end

local busy, lastDive, boosted = false, 0, false
local TURN_KEYS = { "GroundTurnSpeed", "AirTurnSpeed", "AirPitchSpeed" }
local turnBackup = {}
local function applyTurn()
	local P = Config.Player
	if not P then return end
	for _, k in ipairs(TURN_KEYS) do
		if turnBackup[k] == nil then turnBackup[k] = P[k] end
		P[k] = cfg.instantTurn and 1000 or turnBackup[k]
	end
end
applyTurn()

local function incoming(M, bi, o)
	local side = M.myTeam == 1 and -1 or 1
	if bi.team == M.myTeam or (bi.team == nil and M.mode ~= "practice") then return end
	local mates = M.teams and M.teams[M.myTeam]
	for _, m in ipairs(mates and mates.members or {}) do
		if m.char and m.char == bi.lastHitter then return end
	end
	local now = workspace:GetServerTimeNow()
	if bi.team == nil and (BallMath.PosAt(bi.traj, now).X - o.X) * side > 0 then return end
	for _, h in ipairs({ 2.45, 1.35, 0.85, 3.6 }) do
		local tt = BallMath.TimeToHeight(bi.traj, o.Y + h)
		local left = tt and bi.traj.T + tt - now
		if left and left >= -0.07 then
			local p = BallMath.PosAt(bi.traj, math.max(now, now + left))
			if (p.X - o.X) * side >= 0.45 then return p, math.max(left, 0) end
			return
		end
	end
end

conn(RunService.Heartbeat:Connect(function()
	if cfg.infStamina and IC.GetStamina and IC.SetStaminaForTest and IC.GetStamina() < 1 then IC.SetStaminaForTest(1) end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	if os.clock() - (S.modsT or 0) > 0.5 then
		S.modsT = os.clock()
		local mods = Config.ComputeTraitModifiers(char) or {}
		S.hasCurve, S.hasSnipe = mods.hasCurve == true, mods.hasSnipe == true
	end
	if cfg.instantTurn ~= S.turnOn then S.turnOn = cfg.instantTurn applyTurn() end

	if cfg.jumpBoost > 1 then
		local v = root.AssemblyLinearVelocity
		if not boosted and v.Y > 20 and hum.FloorMaterial == Enum.Material.Air then
			boosted = true
			root.AssemblyLinearVelocity = Vector3.new(v.X, v.Y * cfg.jumpBoost, v.Z)
		elseif hum.FloorMaterial ~= Enum.Material.Air then
			boosted = false
		end
	end

	if not IC.Enabled or IC.Serving or busy or not (cfg.autoBump or cfg.autoDive or cfg.autoMove) then return end
	local M = IC.Match
	local ok, bi = pcall(IC.BallInfo)
	if not M or not M.origin or not ok or type(bi) ~= "table" or not bi.live or not bi.traj then return end
	if bi.toPlay ~= M.myTeam or IC.GetMode() ~= "ground" then return end
	local land, left = incoming(M, bi, M.origin)
	if not land then return end
	if cfg.autoMove and left <= 3 then moveGoal, moveT = land, os.clock() end
	local near = left <= 0.42 and land
	local flat = function(p) return Vector2.new(p.X - root.Position.X, p.Z - root.Position.Z).Magnitude end
	if cfg.autoBump and near and flat(near) < 4.6 then
		busy = true
		task.spawn(function()
			pcall(IC.PrimaryDown)
			local t0 = os.clock()
			repeat
				task.wait()
				local b = IC.BallInfo()
			until os.clock() - t0 > 0.55 or (b and b.team == M.myTeam and (b.touches or 0) > 0)
			pcall(IC.PrimaryUp)
			S.bumps += 1
			task.wait(0.35)
			busy = false
		end)
		return
	end
	if cfg.autoDive and left <= 1.2 and os.clock() - lastDive > 0.8 then
		local d = flat(land)
		local walk = hum.WalkSpeed * math.max(left - 0.05, 0)
		if d < 5 or d - 4.5 <= walk or d > 28 then return end
		moveGoal, moveT = land, os.clock()
		if left <= 0.42 then
			lastDive = os.clock()
			busy = true
			local dir = Vector3.new(land.X - root.Position.X, 0, land.Z - root.Position.Z).Unit
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			task.spawn(function()
				task.wait()
				pcall(IC.Dive)
				S.dives += 1
				task.wait(0.6)
				busy = false
			end)
		end
	end
end))

local queueTp = queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
if queueTp then
	conn(LP.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then S.queued = false end
		if state == Enum.TeleportState.Started and cfg.autoReload and alive() and not S.queued then
			S.queued = true
			pcall(queueTp, 'loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"))()')
		end
	end))
end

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
		local shown
		while alive() do
			local ok, text = pcall(getText)
			if ok and text ~= shown then
				shown = text
				pcall(l.set, text)
			end
			task.wait(0.3)
		end
	end)
end

local win = Library:window({ name = "Eze Hub" })

local atk = win:Tab({ name = "Attack", icon = "lucide:crosshair" })
local sa = atk:Section({ name = "Silent Aim", side = "left" })
toggle(sa, "Silent Aim", "silentAim")
toggle(sa, "Aim Serves Too", "aimServe")
sa:Dropdown({ name = "Aim Style", items = { "Open Spot", "Corners & Lines" }, default = cfg.aimStyle, Callback = function(v)
	if type(v) == "table" then v = v[1] end
	if v and cfg.aimStyle ~= v then cfg.aimStyle = v saveCfg() end
end })
sa:Label({ name = "Open Spot: the quickest spot nobody can reach in time. Corners & Lines: the corner, line or cut furthest from everyone, steep past the net when your contact is high." })
toggle(sa, "Curve", "curve")
toggle(sa, "Mid-Spike Redirect", "redirect")
sa:Label({ name = "Curve trait only: bends deep spikes out and back in, then re-aims the ball right after contact to wherever is most open at that moment." })
toggle(sa, "Instant Turn", "instantTurn")
sa:Label({ name = "Your character snaps to where it should face instead of turning slowly." })
local st = atk:Section({ name = "Spike", side = "right" })
toggle(st, "Auto Spike Timing", "autoSpike")
st:Slider({ name = "Min Contact Quality", min = 0.2, max = 1, default = cfg.minCloseness, decimals = 2, Callback = setCfg("minCloseness") })
st:Label({ name = "Jump as usual. Swings at the best contact for your style when the ball is yours. For serves, just toss." })
toggle(st, "Auto Approach + Jump", "autoApproach")
st:Slider({ name = "Jump Lead (s)", min = 0.35, max = 0.9, default = cfg.jumpLead, decimals = 2, Callback = setCfg("jumpLead") })
st:Label({ name = "Runs under your set and jumps on time for your style: Thunder taps early for the perfect double-tap, Beast Pounce starts from the back to build momentum." })
toggle(st, "Long Reach", "longReach")
st:Slider({ name = "Reach Range", min = 8, max = 30, default = cfg.reachRange, decimals = 0, Callback = setCfg("reachRange") })
st:Label({ name = "Hits the ball from far away in the air by snapping next to it for the contact and back. With Auto Spike Timing on it waits for the highest contact in range; otherwise it fires when you click." })
liveLabel(st, function() return "Target: " .. S.lastSpot end)
liveLabel(st, function() return "Last ball landed: " .. S.lastLand end)
liveLabel(st, function() return string.format("Contact quality: %.2f  |  Spike speed: %.0f", S.lastQ or 0, S.spikeSpeed) end)
liveLabel(st, function() return "Aimed: " .. S.aimed .. "  |  Auto swings: " .. S.autoSwings .. "  |  Long reach: " .. S.reachHits .. "  |  Redirects: " .. (S.redirects or 0) end)

local def = win:Tab({ name = "Defense", icon = "lucide:shield" })
local dsec = def:Section({ name = "Receive", side = "left" })
toggle(dsec, "Auto Bump", "autoBump")
toggle(dsec, "Auto Dive", "autoDive")
toggle(dsec, "Auto Move To Ball", "autoMove")
toggle(dsec, "Infinite Stamina", "infStamina")
dsec:Label({ name = "Bump passes the ball when it reaches you, Dive throws you at balls you can't walk to, Move runs you to where the ball will drop." })
liveLabel(dsec, function() return "Bumps: " .. S.bumps .. "  |  Dives: " .. S.dives end)

local styleTab = win:Tab({ name = "Style", icon = "lucide:zap" })
local th = styleTab:Section({ name = "Thunder", side = "left" })
toggle(th, "Auto Double-Tap (perfect)", "autoThunderTap")
th:Slider({ name = "Second Tap Delay (s)", min = 0.36, max = 0.52, default = cfg.thunderTapT, decimals = 2, Callback = setCfg("thunderTapT") })
th:Label({ name = "Tap jump once. The hub presses the second tap at the perfect moment for the +48% Thunder jump." })
local sn = styleTab:Section({ name = "Snipe", side = "left" })
toggle(sn, "Snipe Tech", "snipeTech")
sn:Label({ name = "Snipe trait only: jump far from the net and the hub snaps you to the ball for the hit, so you get the long-distance power up close. With Auto Approach on it runs back and jumps for you." })
local az = styleTab:Section({ name = "Azure / Movement", side = "right" })
toggle(az, "Azure Charge + Release", "azureHold")
az:Label({ name = "With Auto Spike Timing on: starts charging as you take off and releases in the Dragon zone at the best contact, before the hover runs out." })
az:Slider({ name = "Jump Boost", min = 1, max = 1.5, default = cfg.jumpBoost, decimals = 2, Callback = setCfg("jumpBoost") })
liveLabel(az, function()
	local char = LP.Character
	local mods = char and Config.ComputeTraitModifiers(char) or {}
	local list = {}
	for _, k in ipairs({ "hasThunder", "hasAngelicGrace", "hasCurve", "hasBeastPounce", "hasRazorWind", "hasSnipe" }) do
		if mods[k] then table.insert(list, (k:gsub("has", ""))) end
	end
	return "Your traits: " .. (#list > 0 and table.concat(list, ", ") or "none") .. "  |  Thunder taps: " .. S.thunderTaps
end)

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local actions = miscTab:Section({ name = "Script", side = "left" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
toggle(actions, "Auto Load After Teleport", "autoReload")
actions:Label({ name = "Loads the hub again by itself when you move to another server, like joining a casual match from the lobby." })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	if G.EzeVB == S then G.EzeVB = nil end
	if G.EzeVBBox and G.EzeVBBox.rewrite == rewrite then G.EzeVBBox.rewrite = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() RunService:UnbindFromRenderStep("EzeVBMove") end)
	IC.PrimaryDown, IC.PrimaryUp = origDown, origUp
	Config.StepAirFacingXZ = origStep
	cfg.instantTurn = false
	pcall(applyTurn)
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
