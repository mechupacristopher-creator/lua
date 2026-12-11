local VERSION = "1.2.1"
local URL = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/VBOMB/volleybomb_hub.lua"

local G = getgenv()
local TOKEN = {}
G.EzeVBOMBToken = TOKEN
local prev = G.EzeVBOMB and G.EzeVBOMB.cfg
if G.EzeVBOMB and G.EzeVBOMB.Unload then pcall(G.EzeVBOMB.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

repeat task.wait(0.5) until LP:GetAttribute("ClientLoaded") or G.EzeVBOMBToken ~= TOKEN
if G.EzeVBOMBToken ~= TOKEN then return end

local Shared = RS:WaitForChild("Shared")
local BC = require(Shared.Controllers.BallController)
local Ball = require(Shared.Modules.Ball)
local Replion = require(RS.Packages.replion)
local Retention = require(Shared.Modules.RetentionExperiments)
local AbilityInfo = require(RS.Data.Info.Abilities)
local PackInfo = require(RS.Data.Info.Packs)
local NetFolder = RS.Packages.Net
local function remote(name) return NetFolder:FindFirstChild(name) end

local cfg = {
	autoHit = false, hitMode = "Spike", aim = true, serve = true, autoDive = false, autoAbility = false, dodgeShock = false, lift = false,
	autoFarm = false, marker = false,
	speed = false, speedMult = 1.3, jump = false, jumpMult = 1.3,
	buyAbilities = false, abilityList = {}, buyPacks = false, packList = {}, keepCoins = 0,
	antiAfk = false,
}
local CFG_FILE = "volleybomb_hub_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, status = "Idle", lastServe = 0, lastBuy = 0 }
G.EzeVBOMB = S
local function alive() return G.EzeVBOMB == S end
local function conn(c) table.insert(S.conns, c) return c end

local function myChar()
	local c = LP.Character
	return c, c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end

local function data()
	local ok, r = pcall(function() return Replion:GetReplion("PlayerData") end)
	return ok and r and r.Data
end

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function zones()
	local b = BC._balls[LP:GetAttribute("InRound") or "Main"]
	return b and b.Zones
end

local function aimPoint(zs, mine)
	local best, bestScore
	for _, z in ipairs(zs) do
		if z ~= mine and z:GetAttribute("Occupied") then
			local foes = {}
			for _, p in ipairs(Players:GetPlayers()) do
				local r = p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if r and Ball.ZoneAt({ z }, r.Position) then table.insert(foes, r.Position) end
			end
			for ix = -1, 1 do
				for iz = -1, 1 do
					local pt = z.CFrame:PointToWorldSpace(Vector3.new(ix * (z.Size.X / 2 - 3), 0, iz * (z.Size.Z / 2 - 3)))
					local score = 100
					for _, f in ipairs(foes) do score = math.min(score, (flat(pt) - flat(f)).Magnitude) end
					if not bestScore or score > bestScore then best, bestScore = pt, score end
				end
			end
		end
	end
	return best
end

local function hit(kind, root, dir)
	if dir then
		local p = root.Position
		root.CFrame = CFrame.lookAt(p, p + dir)
	elseif cfg.aim and kind ~= "Toss" then
		local zs = zones()
		local target = zs and aimPoint(zs, Ball.ZoneAt(zs, root.Position))
		if target then
			local p = root.Position
			root.CFrame = CFrame.lookAt(p, Vector3.new(target.X, p.Y, target.Z))
		end
	end
	pcall(debug.setmemorycategory, "BallController")
	local ok, res = pcall(BC.Hit, BC, kind)
	if ok and res and BC._tracks and BC._tracks[kind] then pcall(function() BC._tracks[kind]:Play() end) end
	return ok and res
end

local function ballInfo()
	local st = BC._state
	if not st or st.Dead or not LP:GetAttribute("InRound") then return end
	local zs = zones()
	if not zs then return end
	return st, zs
end

local function jumpSpeed(hum)
	if hum.UseJumpPower then return hum.JumpPower end
	return math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
end

local landing
local function jumpWindow(st, now, root, head, hum)
	local v0, g = jumpSpeed(hum), workspace.Gravity
	local top = v0 / g
	local _, _, seg = landing(st, now)
	for t = top * 0.6, top * 1.15, 0.02 do
		local s = (seg and now + t > (st.EndTime or now)) and seg or st
		local hp = head.Position + Vector3.new(0, v0 * t - 0.5 * g * t * t, 0)
		local bp = Ball.Contain(Ball.At(s, now + t))
		local rel = bp.Y - hp.Y
		if rel >= 0 and rel <= Ball.SpikeSweetSpot - 1 and Ball.VelocityAt(s, now + t).Y < 0 and (bp - hp).Magnitude <= Ball.Ranges.Spike + Ball.Radius - 0.5 then
			return true
		end
	end
	return false
end

local function spikeSpot(st, now, root, head, hum, zone)
	local v0, g = jumpSpeed(hum), workspace.Gravity
	local apex = head.Position.Y + v0 * v0 / (2 * g) + 1.5
	if (st.EndTime or now) - now > 6 then return end
	for t = math.max((st.Time or now) - now, 0), math.min((st.EndTime or now) - now, 6), 0.03 do
		local bp = Ball.At(st, now + t)
		if bp.Y <= apex and Ball.VelocityAt(st, now + t).Y < 0 and (not zone or Ball.ZoneAt({ zone }, bp, -2)) then return bp, t end
	end
end

local function walkReach(st, now, root, hum, mine, slack)
	slack = slack or 0
	local left = math.min((st.EndTime or now) - now, 4)
	local r = Ball.Ranges.Bump + Ball.Radius - 0.7
	for t = 0, left, 0.03 do
		local b = Ball.Contain(Ball.At(st, now + t))
		local dy = b.Y - root.Position.Y
		if math.abs(dy) < r and Ball.ZoneAt({ mine }, b, 1) then
			local need = (flat(b) - flat(root.Position)).Magnitude - math.sqrt(r * r - dy * dy)
			if need + slack <= hum.WalkSpeed * math.max(t - 0.1 - slack / 20, 0) then return b, t end
		end
	end
end

local function divePlan(st, now, root, hum)
	local lift = Vector3.new(0, 2.5 - root.Size.Y / 2 - hum.HipHeight, 0)
	local ext = Vector3.new(3.2, 4, 1.6) + Vector3.one * Ball.Radius - Vector3.one * 0.6
	local lead = LP:GetNetworkPing() / 2
	for aim = 0.05, 0.5, 0.05 do
		local gap = flat(Ball.At(st, now + aim)) - flat(root.Position)
		if gap.Magnitude > 0.5 then
			local dir = gap.Unit
			local p, moved = root.Position, 0
			for t = 0.02, 0.5, 0.02 do
				local a = t / 0.5
				local ease = 1 - (1 - a) * (1 - a)
				moved += (120 + (30 - 120) * ease) * 0.02
				p = root.Position + dir * moved
				local box = CFrame.lookAt(p + lift, p + lift + dir) + dir * 2
				local bp = Ball.Contain(Ball.At(st, now + t + lead))
				local rel = box:PointToObjectSpace(bp)
				local low = bp.Y - (root.Position.Y - root.Size.Y / 2 - hum.HipHeight) < 5
				if low and math.abs(rel.X) <= ext.X and math.abs(rel.Y) <= ext.Y and math.abs(rel.Z) <= ext.Z then
					return dir, moved
				end
			end
		end
	end
end

local function simBump(st, now, dir, zs)
	local pos = Ball.Contain(Ball.At(st, now))
	local mods = { Boost = require(Shared.Utils.AbilityUtils).HitScale(LP), Zones = zs }
	local p, d = Ball.Inside(zs, pos, dir)
	local ok, s = pcall(Ball.Hits.Bump, st.Multipliers, p, d, now, 1, mods)
	if not ok or not s then return end
	for _ = 1, 3 do
		if not s.Reflect then break end
		local ok2, nxt = pcall(Ball.Bounce, s)
		if not ok2 or not nxt then break end
		s = nxt
	end
	return s
end

local function liftDir(st, now, root, hum, mine, zs)
	local used = st.HitZone == mine and (st.Hits or 0) or 0
	if used + 2 > Ball.GetMaxHits() then return end
	local head = root.Parent:FindFirstChild("Head")
	if not head then return end
	local best, bestCost
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local s = simBump(st, now, dir, zs)
		if s and (s.EndTime - now) > 1.1 then
			local land = Ball.At(s, s.EndTime)
			local spot, t = spikeSpot(s, now, root, head, hum, mine)
			if spot and t > 0.8 and Ball.ZoneAt({ mine }, land, -1) then
				local cost = (flat(spot) - flat(root.Position)).Magnitude - hum.WalkSpeed * (t - 0.4)
				if cost < 0 and (not bestCost or cost < bestCost) then best, bestCost = dir, cost end
			end
		end
	end
	return best
end

local function tryAutoHit(now)
	local st, zs = ballInfo()
	if not st then return end
	local char, root, hum = myChar()
	if not root or not hum or hum.Health <= 0 then return end
	if st.Server == LP then
		if cfg.serve and now - S.lastServe > 1.2 then
			S.lastServe = now
			hit("Toss", root)
		end
		return
	end
	if st.Server then return end
	local mine = Ball.ZoneAt(zs, root.Position)
	local pos = Ball.Contain(Ball.At(st, now))
	if not mine or Ball.ZoneAt(zs, pos) ~= mine then return end
	if not Ball.CanTouch(st, mine, LP) then return end
	if st.HitZone == mine and st.HitBy ~= LP and st.HitAt and now - st.HitAt < Ball.TeamCooldown then return end
	local head = char:FindFirstChild("Head")
	if not head then return end
	local airborne = hum.FloorMaterial == Enum.Material.Air
	if cfg.hitMode == "Spike" then
		if not airborne then
			local shock = S.shockEta
			if (not shock or shock < 0.5 or shock > 2.5) and jumpWindow(st, now, root, head, hum) then
				hum:ChangeState(Enum.HumanoidStateType.Jumping)
				return
			end
			if pos.Y - head.Position.Y > -0.5 and (st.Reflect or (st.EndTime or now) - now > 0.45) then return end
		else
			local rel = pos.Y - head.Position.Y
			local falling = Ball.VelocityAt(st, now).Y < 0
			local missed = falling and (rel < Ball.SpikeFloor + 0.1 or root.AssemblyLinearVelocity.Y < 0 and Ball.Jump(char, root.Position) < Ball.SpikeMinJump + 0.05)
			if not missed then
				if not Ball.InRange("Spike", head.Position, pos) then return end
				if rel > Ball.SpikeSweetSpot - 0.5 or rel < Ball.SpikeFloor + 0.1 then return end
				if Ball.Jump(char, root.Position) < Ball.SpikeMinJump + 0.05 then return end
			end
		end
	end
	local kind = airborne and "Spike" or "Bump"
	if now - (BC._lastHit or 0) < Ball.Cooldown(kind) then return end
	if not Ball.InRange(kind, Ball.Reach(kind, root.Position, char), pos) then return end
	local dir
	if kind == "Bump" and cfg.lift and cfg.hitMode == "Spike" and not (st.HitBy == LP and st.HitZone == mine) then
		dir = liftDir(st, now, root, hum, mine, zs)
		if dir then S.lifts = (S.lifts or 0) + 1 end
	end
	hit(kind, root, dir)
end

local landCache = setmetatable({}, { __mode = "k" })
landing = function(st, now)
	if st.Magnet or st.Tornado then return Ball.At(st, now), now end
	local c = landCache[st]
	if not c then
		local s = st
		for _ = 1, 3 do
			if not s.Reflect then break end
			local ok, nxt = pcall(Ball.Bounce, s)
			if not ok or not nxt then break end
			s = nxt
		end
		c = { Ball.At(s, s.EndTime or now), s.EndTime or now, s }
		landCache[st] = c
	end
	return c[1], c[2], c[3]
end

conn(LP:GetAttributeChangedSignal("InRound"):Connect(function() S.zone = nil end))

local shocks = {}
conn(workspace.ChildAdded:Connect(function(c)
	if c.Name == "Shockwave" and c:IsA("BasePart") then shocks[c] = { r = c.Size.X / 2, t = os.clock(), rate = 14.5 } end
end))
local function shockDanger(root, hum)
	local feet = root.Position.Y - root.Size.Y / 2 - hum.HipHeight
	local soonest
	for part, info in pairs(shocks) do
		if not part.Parent then
			shocks[part] = nil
		else
			local r = part.Size.X / 2
			local dt = os.clock() - info.t
			if dt > 0.05 and r > info.r then info.rate = (r - info.r) / dt end
			info.r, info.t = r, os.clock()
			local d = (flat(part.Position) - flat(root.Position)).Magnitude
			if r < 29.5 and d < 31 and d > r * 0.65 - 1 and math.abs(part.Position.Y - feet) < 6 then
				local eta = math.max(d - r, 0) / math.max(info.rate, 1)
				if not soonest or eta < soonest then soonest = eta end
			end
		end
	end
	return soonest
end

local function dodgeShock()
	local _, root, hum = myChar()
	if not root or not hum or hum.Health <= 0 then return end
	local eta = shockDanger(root, hum)
	S.shockEta = eta
	if eta and eta < 0.2 + LP:GetNetworkPing() and hum.FloorMaterial ~= Enum.Material.Air then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end

local marker
local function setMarker(pos)
	if not cfg.marker or not pos then
		if marker then marker.Parent = nil end
		return
	end
	if not marker then
		marker = Instance.new("Part")
		marker.Name = "EzeLanding"
		marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
		marker.Shape = Enum.PartType.Cylinder
		marker.Material = Enum.Material.Neon
		marker.Color = Color3.fromRGB(60, 160, 255)
		marker.Transparency = 0.35
		marker.Size = Vector3.new(0.2, 5, 5)
	end
	marker.CFrame = CFrame.new(Ball.Ground(pos) + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	marker.Parent = workspace
end

local afkRemote, exitRemote = remote("RE/ToggleAFK"), remote("RE/ExitPractice")
local function autoFarm(now)
	local _, root, hum = myChar()
	local round = LP:GetAttribute("InRound")
	if LP:GetAttribute("AFK") and (S.lastAfk or 0) + 3 < now then
		S.lastAfk = now
		afkRemote:FireServer()
	end
	if round == "Practice" and (S.lastExit or 0) + 3 < now then
		S.lastExit = now
		exitRemote:FireServer()
	end
	if not root or not hum or round ~= "Main" then
		S.status = round == "Main" and "Waiting" or "Waiting for the next round"
		return
	end
	local st = ballInfo()
	local zs = zones()
	if not zs then
		S.status = "In round"
		return
	end
	local mine = Ball.ZoneAt(zs, root.Position)
	if not mine and S.zone and table.find(zs, S.zone) then mine = S.zone end
	if not mine then
		local bestD
		for _, z in ipairs(zs) do
			local d = (flat(z.Position) - flat(root.Position)).Magnitude
			if z:GetAttribute("Occupied") and (not bestD or d < bestD) then mine, bestD = z, d end
		end
	end
	if not mine then
		S.status = "In round"
		return
	end
	S.zone = mine
	local goal = mine.Position
	if st and not st.Server then
		local land, _, seg = landing(st, now)
		if Ball.ZoneAt({ mine }, land) then
			local head = LP.Character:FindFirstChild("Head")
			local spot, st2 = nil, nil
			if cfg.hitMode == "Spike" and head then
				spot, st2 = spikeSpot(st, now, root, head, hum, mine)
				if not spot and seg ~= st then spot, st2 = spikeSpot(seg, now, root, head, hum, mine) end
			end
			if spot and (flat(spot) - flat(root.Position)).Magnitude > hum.WalkSpeed * st2 + 6 then spot = nil end
			goal = spot or walkReach(st, now, root, hum, mine) or land
			S.status = "Chasing the bomb"
		else
			S.status = "Holding the middle"
		end
	elseif st and st.Server == LP then
		S.status = "Serving"
		return
	else
		S.status = "Holding the middle"
	end
	if S.status == "Holding the middle" then
		if os.clock() > (S.wanderAt or 0) then
			local a = math.random() * math.pi * 2
			S.wander = Vector3.new(math.cos(a), 0, math.sin(a)) * (1.5 + math.random() * 2.5)
			S.wanderAt = os.clock() + 1.5 + math.random() * 2
		end
		goal = mine.Position + S.wander
	end
	local inside = mine.CFrame:PointToObjectSpace(goal)
	local hx, hz = mine.Size.X / 2 - 1.5, mine.Size.Z / 2 - 1.5
	goal = mine.CFrame:PointToWorldSpace(Vector3.new(math.clamp(inside.X, -hx, hx), 0, math.clamp(inside.Z, -hz, hz)))
	if os.clock() > (S.diveHold or 0) and (flat(goal) - flat(root.Position)).Magnitude > 1.5 then
		hum:MoveTo(Vector3.new(goal.X, root.Position.Y, goal.Z))
	end
end

local AbilityCtl = require(Shared.Controllers.AbilityController)
local function autoDive(now)
	local st, zs = ballInfo()
	if not st or st.Server or st.Magnet or st.Tornado then return end
	local _, root, hum = myChar()
	if not root or not hum or hum.FloorMaterial == Enum.Material.Air or BC:Busy() then return end
	if S.shockEta and S.shockEta < 2.5 then return end
	local mine = Ball.ZoneAt(zs, root.Position) or S.zone
	local land, landT, seg = landing(st, now)
	if not mine or not Ball.ZoneAt({ mine }, land) then return end
	if not Ball.CanTouch(st, mine, LP) then return end
	local left = landT - now
	if left > 0.6 or left < 0.03 or seg.Time > now + 0.05 then return end
	if walkReach(seg, now, root, hum, mine, 3) then return end
	local dir, stopAt = divePlan(seg, now, root, hum)
	if not dir then return end
	S.diveHold = os.clock() + 0.15
	hum:MoveTo(root.Position + dir * 30)
	local md = hum.MoveDirection
	if md.Magnitude > 0.1 and md.Unit:Dot(dir) < 0.9 then return end
	S.dives = (S.dives or 0) + 1
	root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
	pcall(debug.setmemorycategory, "BallController")
	local start = root.Position
	pcall(AbilityCtl.Activate, AbilityCtl, "Dive")
	if not BC._diving then return end
	local stopConn
	stopConn = RunService.Heartbeat:Connect(function()
		if not BC._diving or not root.Parent then stopConn:Disconnect() return end
		if (flat(root.Position) - flat(start)).Magnitude >= stopAt then
			for _, c in ipairs(root:GetChildren()) do
				if c:IsA("LinearVelocity") then c:Destroy() end
			end
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
			stopConn:Disconnect()
		end
	end)
end

local AbilityUtils = require(Shared.Utils.AbilityUtils)
local SAVES = { Frozen = true, Forcefield = true, Magnet = true }
local SPIKES = { Superspike = true, GoldenSpike = true, Curveball = true, Nullify = true }
local function autoAbility(now)
	local name = AbilityUtils.Equipped(LP)
	local mod = name and Shared.Modules.Abilities:FindFirstChild(name)
	if not mod or AbilityCtl._active[name] or AbilityCtl:Remaining(name) > 0 then return end
	if require(mod).Type == "Passive" or AbilityUtils.UsedUp(LP, name) then return end
	local st, zs = ballInfo()
	if not st or st.Server or st.Magnet then return end
	local _, root, hum = myChar()
	if not root or not hum then return end
	local mine = Ball.ZoneAt(zs, root.Position)
	local land, landT = landing(st, now)
	if not mine or not Ball.ZoneAt({ mine }, land) or not Ball.CanTouch(st, mine, LP) then return end
	if st.HitBy == LP and st.HitZone == mine then return end
	local left = landT - now
	local use
	if SAVES[name] then
		local dist = (flat(land) - flat(root.Position)).Magnitude
		local near = (Ball.At(st, now) - root.Position).Magnitude
		use = left < 1 and dist > hum.WalkSpeed * left + 3 and (name ~= "Frozen" or near < 15) and (name ~= "Magnet" or near < 30)
	elseif SPIKES[name] then
		local head = LP.Character:FindFirstChild("Head")
		use = hum.FloorMaterial == Enum.Material.Air and head and Ball.InRange("Spike", head.Position, Ball.Contain(Ball.At(st, now)), 3)
	else
		use = left < 1.2
	end
	if use then
		pcall(debug.setmemorycategory, "BallController")
		pcall(AbilityCtl.ActivateEquipped, AbilityCtl)
	end
end

local base = {}
local function applyMovement()
	local _, _, hum = myChar()
	if not hum then return end
	if base.hum ~= hum then base = { hum = hum } end
	local function apply(prop, on, mult)
		local cur = hum[prop]
		if base[prop .. "Set"] == nil or math.abs(cur - base[prop .. "Set"]) > 0.01 then base[prop] = cur end
		local want = on and base[prop] * mult or base[prop]
		if math.abs(cur - want) > 0.01 then hum[prop] = want end
		base[prop .. "Set"] = want
	end
	apply("WalkSpeed", cfg.speed, cfg.speedMult)
	if hum.UseJumpPower then apply("JumpPower", cfg.jump, cfg.jumpMult) else apply("JumpHeight", cfg.jump, cfg.jumpMult) end
end

local abilityNames, packNames = {}, {}
for name, info in pairs(AbilityInfo) do
	if info.Price then table.insert(abilityNames, name) end
end
table.sort(abilityNames, function(a, b) return AbilityInfo[a].Price < AbilityInfo[b].Price end)
for name, info in pairs(PackInfo) do
	if type(info) == "table" and info.Price then table.insert(packNames, name) end
end
table.sort(packNames)

local buyAbility, buyPack = remote("RE/BuyAbility"), remote("RF/BuyPack")
local function autoBuy()
	local d = data()
	if not d then return end
	local money = d.Money or 0
	if cfg.buyAbilities then
		for _, name in ipairs(cfg.abilityList) do
			local info = AbilityInfo[name]
			if info and info.Price and not (d.OwnedAbilities and d.OwnedAbilities[name]) then
				local price = Retention.Price(info.Price, LP:GetAttribute("VB_AbilityPrices"))
				if money - price >= cfg.keepCoins then
					buyAbility:FireServer(name, price)
					return
				end
			end
		end
	end
	if cfg.buyPacks then
		for _, name in ipairs(cfg.packList) do
			local info = PackInfo[name]
			if info and info.Price and money - info.Price >= cfg.keepCoins then
				task.spawn(pcall, buyPack.InvokeServer, buyPack, name)
				return
			end
		end
	end
end

conn(RunService.Heartbeat:Connect(function()
	if not alive() then return end
	local now = workspace:GetServerTimeNow()
	if cfg.autoFarm then pcall(autoFarm, now) else S.status = "Idle" end
	if cfg.autoDive then pcall(autoDive, now) end
	if (cfg.autoHit or cfg.autoFarm) and not BC._diving and os.clock() > (S.diveHold or 0) then pcall(tryAutoHit, now) end
	if cfg.autoAbility then pcall(autoAbility, now) end
	pcall(applyMovement)
	if cfg.marker then
		local st = ballInfo()
		pcall(setMarker, st and not st.Server and landing(st, now))
	elseif marker then
		marker.Parent = nil
	end
	if cfg.dodgeShock then pcall(dodgeShock) end
	if (cfg.buyAbilities or cfg.buyPacks) and os.clock() - S.lastBuy > 2 then
		S.lastBuy = os.clock()
		pcall(autoBuy)
	end
end))

conn(LP.Idled:Connect(function()
	if cfg.antiAfk then
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end
end))

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key) return function(v) cfg[key] = v end end
local function toggle(sec, name, key) return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) }) end
local function slider(sec, name, key, min, max, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local mainTab = win:Tab({ name = "Main", icon = "lucide:home" })
local hs = mainTab:Section({ name = "Auto Hit", side = "left" })
toggle(hs, "Auto Hit", "autoHit")
hs:Dropdown({ name = "Hit Type", items = { "Spike", "Bump" }, default = cfg.hitMode, Callback = setCfg("hitMode") })
toggle(hs, "Aim Away From Opponents", "aim")
toggle(hs, "Auto Serve", "serve")
toggle(hs, "Auto Dive", "autoDive")
toggle(hs, "Smart Lift", "lift")
hs:Label({ name = "Auto Dive only dives when walking can't reach the bomb and the dive is sure to connect. Smart Lift: when a bomb comes in too low to spike, it bumps it off your own wall or up into your square, then spikes it, if you have the touches." })
toggle(hs, "Smart Auto Ability", "autoAbility")
hs:Label({ name = "Smart Auto Ability fires your equipped ability when it helps: attack abilities right before you hit the bomb, Frozen, Forcefield and Magnet only when the bomb is about to land somewhere you can't reach." })
hs:Label({ name = "Reads the bomb's flight path. Spike times your jump so you hit it at the perfect height. Auto Dive dives for bombs you can't run to in time. Aim turns you toward the spot of the enemy square that is farthest from them." })
local fs = mainTab:Section({ name = "Auto Farm", side = "right" })
toggle(fs, "Auto Farm", "autoFarm")
local statusLbl = fs:Label({ name = "Status: Idle" })
fs:Label({ name = "Turns AFK off, leaves practice, then in every round walks to where the bomb will land in your square and hits it back. Wins and eliminations give coins." })
toggle(fs, "Landing Marker", "marker")
toggle(fs, "Dodge Shockwaves", "dodgeShock")
fs:Label({ name = "Jumps over other players' Shockwave rings right as the edge reaches you, and holds off dives and spike jumps that would land you in it." })

local plTab = win:Tab({ name = "Player", icon = "lucide:user" })
local mv = plTab:Section({ name = "Movement", side = "left" })
toggle(mv, "Speed Multiplier", "speed")
slider(mv, "Speed", "speedMult", 1, 3, 1)
toggle(mv, "Jump Multiplier", "jump")
slider(mv, "Jump", "jumpMult", 1, 3, 1)
mv:Label({ name = "Multiplies the game's own speed and jump, so abilities like Adrenaline still stack." })

local shopTab = win:Tab({ name = "Shop", icon = "lucide:shopping-cart" })
local ab = shopTab:Section({ name = "Abilities", side = "left" })
toggle(ab, "Auto Buy Abilities", "buyAbilities")
ab:Dropdown({ name = "Abilities", items = abilityNames, multi = true, default = cfg.abilityList, Callback = setCfg("abilityList") })
ab:Label({ name = "Buys each picked ability you don't own yet, cheapest first, as soon as you have the coins." })
local pk = shopTab:Section({ name = "Packs", side = "right" })
toggle(pk, "Auto Buy Packs", "buyPacks")
pk:Dropdown({ name = "Packs", items = packNames, multi = true, default = cfg.packList, Callback = setCfg("packList") })
slider(pk, "Keep Coins", "keepCoins", 0, 10000)
pk:Label({ name = "Opens the picked packs again and again while your coins stay above Keep Coins." })
local coinsLbl = pk:Label({ name = "Coins: 0" })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
toggle(hub, "Anti AFK", "antiAfk")
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })

task.spawn(function()
	while alive() do
		if statusLbl and statusLbl.set then pcall(statusLbl.set, "Status: " .. S.status) end
		local d = data()
		if d and coinsLbl and coinsLbl.set then pcall(coinsLbl.set, "Coins: " .. tostring(d.Money or 0)) end
		task.wait(0.5)
	end
end)

function S.Unload()
	if G.EzeVBOMB == S then G.EzeVBOMB = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	cfg.speed, cfg.jump = false, false
	pcall(applyMovement)
	if marker then marker:Destroy() end
	pcall(function() Library:Unload() end)
end

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeVBOMBQueued then
	G.EzeVBOMBQueued = true
	pcall(qot, 'if not getgenv().EzeVBOMB then loadstring(game:HttpGet("' .. URL .. '"))() end')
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
