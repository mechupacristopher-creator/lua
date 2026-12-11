local VERSION = "1.2.1"
local URL = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/RMMA/ragdollmma_hub.lua"

local G = getgenv()
local TOKEN = {}
G.EzeRMMAToken = TOKEN
if G.EzeRMMA and G.EzeRMMA.Unload then pcall(G.EzeRMMA.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CS = game:GetService("CollectionService")
local Http = game:GetService("HttpService")
local LP = Players.LocalPlayer

local function req(m)
	local ok, r = pcall(require, m)
	pcall(setthreadidentity, 8)
	return ok and r or nil
end

local Combat = RS:WaitForChild("Combat")
local Remotes = Combat:WaitForChild("Remotes")
local CC = req(Combat:WaitForChild("CombatConfig"))
local TI = req(LP:WaitForChild("PlayerScripts"):WaitForChild("TouchInput"))
if not CC then
	warn("[Eze Hub] Technical Ragdoll MMA modules not found")
	return
end

local R = {
	strike = Remotes:WaitForChild("Strike"),
	aiStruck = Remotes:WaitForChild("AIStruck"),
	move = Remotes:WaitForChild("Move"),
	getUp = Remotes:WaitForChild("GetUp"),
	grapple = Remotes:WaitForChild("Grapple"),
	block = Remotes:WaitForChild("Block"),
}

if not G.EzeRMMABase then
	local base = {}
	for name, def in pairs(CC.Moves) do base[name] = def.HitRadius or false end
	G.EzeRMMABase = base
end
local BASE = G.EzeRMMABase

local CFG_FILE = "eze_ragdollmma.json"
local cfg = {
	reach = false, reachAdd = 0.6,
	power = false,
	autoDefense = false, defMode = "Smart", blockRange = 10, blockLow = true,
	autoCounter = false,
	autoFight = false, fightRange = 4.5, minStamina = 18, approach = true, autoLock = true, backOff = true,
	autoGrab = false, autoGrapple = false, autoPin = false, autoGround = false,
	aiGod = false,
	autoGetUp = false,
	esp = false, espInfo = true,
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

local S = { conns = {}, cfg = cfg, stats = { slams = 0, pins = 0, subTicks = 0, groundMoves = 0, groundPunches = 0, power = 0, aiDropped = 0, blocks = 0, slips = 0, threats = 0, counters = 0, strikes = 0, grabs = 0, getUps = 0 } }
G.EzeRMMA = S
local function alive() return G.EzeRMMA == S and G.EzeRMMAToken == TOKEN end
local function conn(c) table.insert(S.conns, c) return c end

local function myChar() return LP.Character end
local function rootOf(m) return m and m:FindFirstChild("HumanoidRootPart") end
local function stateOf(m) return m and m:GetAttribute("FightState") or "Active" end

local function applyReach()
	local add = cfg.reach and cfg.reachAdd or 0
	for name, def in pairs(CC.Moves) do
		local b = BASE[name]
		if b == nil then b = def.HitRadius or false BASE[name] = b end
		local base = b or 0
		if add > 0 then def.HitRadius = base + add else def.HitRadius = b or nil end
	end
end

local function boostStrike(args)
	local def = CC.Moves[args[1]]
	if not def or type(args[4]) ~= "number" then return false end
	local full = (def.FullSpeed or 20) * CC.Impact.Most
	args[4] = math.max(args[4], math.min(full, CC.MaxImpactSpeed or 80))
	if type(args[6]) == "number" then args[6] = math.max(args[6], 1) end
	return true
end

S.outgoing = function(remote, ...)
	if remote == R.aiStruck then
		if cfg.aiGod then
			S.stats.aiDropped += 1
			return "drop"
		end
	elseif remote == R.strike then
		if cfg.power then
			local args = table.pack(...)
			if boostStrike(args) then
				S.stats.power += 1
				return "args", args
			end
		end
	end
end

if not G.EzeRMMANC and hookmetamethod then
	G.EzeRMMANC = true
	local old
	old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		if not checkcaller() then
			local s = G.EzeRMMA
			if s and getnamecallmethod() == "FireServer" then
				local ok, act, a = pcall(s.outgoing, self, ...)
				if ok and act == "drop" then return nil end
				if ok and act == "args" then return old(self, table.unpack(a, 1, a.n)) end
			end
		end
		return old(self, ...)
	end))
end

local FA = req(Combat:WaitForChild("FighterAnim"))
local K = Enum.KeyCode
local BLOCK_KEY, LOW_KEY = K.Space, K.LeftShift
local SH, CT = K.LeftShift, K.LeftControl
local ST = {
	jab = { cost = "Jab", key = K.ButtonL2 },
	cross = { cost = "Cross", key = K.ButtonR2 },
	bjab = { cost = "Jab", key = K.ButtonL2, mod = SH },
	bcross = { cost = "Cross", key = K.ButtonR2, mod = SH },
	lhook = { cost = "LeftSwing", key = K.ButtonL1 },
	rhook = { cost = "RightSwing", key = K.ButtonR1 },
	blhook = { cost = "LeftSwing", key = K.ButtonL1, mod = SH },
	brhook = { cost = "RightSwing", key = K.ButtonR1, mod = SH },
	lup = { cost = "LeftUppercut", key = K.Z },
	rup = { cost = "RightUppercut", key = K.C },
	lover = { cost = "LeftOverhand", key = K.ButtonL1, dur = 0.2 },
	rover = { cost = "RightOverhand", key = K.ButtonR1, dur = 0.2 },
	lelbow = { cost = "LeftElbow", key = K.ButtonL1, double = true },
	relbow = { cost = "RightElbow", key = K.ButtonR1, double = true },
	hkick = { cost = "RearRound", key = K.F, far = true },
	lhkick = { cost = "LeadRound", key = K.V, far = true },
	bkick = { cost = "RearRound", key = K.F, mod = SH },
	legkick = { cost = "RearRound", key = K.F, mod = CT },
	llegkick = { cost = "LeadRound", key = K.V, mod = CT },
	teep = { cost = "RearTeep", key = K.F, dur = 0.2 },
	sig = { cost = "Jab", key = K.R, sig = true },
}
local POOLS = {
	head = { setup = { "jab", "cross" }, power = { "lhook", "rhook", "rover", "lover", "rup", "lup", "lhkick" }, heavy = { "relbow", "lelbow", "hkick", "lhkick", "hkick" } },
	body = { setup = { "bjab", "bcross" }, power = { "blhook", "brhook" }, heavy = { "bkick", "teep" } },
	legs = { setup = { "jab", "cross" }, power = { "legkick", "llegkick" }, heavy = { "legkick", "llegkick" } },
}
local function zoneOf(step)
	if step.mod == CT then return "legs" end
	if step.mod == SH or (step.dur and step.key == K.F) then return "body" end
	return "head"
end
local brain = {}
local function resetBrain(foe)
	brain = {
		foe = foe,
		zone = { head = { n = 0, ok = 0 }, body = { n = 0, ok = 0 }, legs = { n = 0, ok = 0 } },
		guardHigh = 0, guardLow = 0, recent = {}, zoneHist = {}, def = {}, pendingDef = nil, pendingHit = {}, foeStrikes = {}, headBlocked = 0,
	}
end
resetBrain(nil)

local held = {}
local function hold(key, on)
	if not TI or not TI.hold then return end
	if on and not held[key] then held[key] = true pcall(TI.hold, key, "eze")
	elseif not on and held[key] then held[key] = nil pcall(TI.let, key, "eze") end
end
local function tap(key, dur)
	task.spawn(function()
		hold(key, true)
		task.wait(dur or 0.06)
		hold(key, false)
	end)
end
local WALK_KEYS = { K.W, K.A, K.S, K.D }
local walking = {}
local function setWalk(dir)
	if not TI or not TI.down then return end
	local want = {}
	if dir and dir.Magnitude > 0.01 then
		local cam = workspace.CurrentCamera.CFrame
		local look = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
		local right = Vector3.new(cam.RightVector.X, 0, cam.RightVector.Z)
		local d = Vector3.new(dir.X, 0, dir.Z).Unit
		local f = look.Magnitude > 0.01 and look.Unit:Dot(d) or 0
		local r = right.Magnitude > 0.01 and right.Unit:Dot(d) or 0
		want[K.W], want[K.S] = f > 0.38, f < -0.38
		want[K.D], want[K.A] = r > 0.38, r < -0.38
	end
	for _, key in ipairs(WALK_KEYS) do
		local on = want[key] == true
		if on ~= (walking[key] == true) then
			walking[key] = on or nil
			if on then TI.down[key] = (TI.down[key] or 0) + 1
			elseif not UIS:IsKeyDown(key) then TI.down[key] = nil end
		end
	end
end
local function releaseAll()
	for key in pairs(held) do hold(key, false) end
	setWalk(nil)
end

local threat = { untilT = 0, low = false, from = nil, overAt = 0 }
local queue, nextAt, lastSlip = {}, 0, 0
local function myAnim() local ok, a = pcall(FA.of, myChar()) return ok and a or nil end
local function busy() local a = myAnim() return a and a.move ~= nil end
local function gasOf(m) return m and m:GetAttribute("Stamina") or 100 end

local function slip(kind)
	local me, cam = myChar(), workspace.CurrentCamera
	local root = me and rootOf(me)
	if not root or not cam then return false end
	local f = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if f.Magnitude < 0.01 then return false end
	f = f.Unit
	local r = f:Cross(Vector3.new(0, 1, 0))
	local want = kind == "Back" and -f or kind == "Duck" and f or kind == "Right" and r or -r
	local look = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z).Unit
	local right = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z).Unit
	local best, bestDot
	for key, v in pairs({ [K.W] = look, [K.S] = -look, [K.D] = right, [K.A] = -right }) do
		local d = v:Dot(want)
		if not bestDot or d > bestDot then best, bestDot = key, d end
	end
	if bestDot < 0.55 then return false end
	lastSlip = os.clock()
	task.spawn(function()
		tap(best, 0.03)
		task.wait(0.07)
		tap(best, 0.03)
	end)
	return true
end

conn(R.move.OnClientEvent:Connect(function(model, name, _, aimPart)
	if not cfg.autoDefense or typeof(model) ~= "Instance" or type(name) ~= "string" then return end
	local me = myChar()
	if not me or model == me then return end
	local def = CC.Moves[name]
	if name ~= "LowKick" and not def then return end
	local a, b = rootOf(me), rootOf(model)
	if not a or not b or (a.Position - b.Position).Magnitude > cfg.blockRange then return end
	if CC.teammates and select(2, pcall(CC.teammates, me, model)) == true then return end
	local part = typeof(aimPart) == "Instance" and aimPart.Name or ""
	local body = part == "UpperTorso" or part == "LowerTorso" or (def and def.Zone == "Body")
	local legs = name == "LowKick" or part:find("Leg") ~= nil
	local life = def and ((def.Windup or 0.3) + (def.Active or 0.2)) or 0.5
	local now = os.clock()
	threat.from, threat.overAt = model, now + life
	S.stats.threats += 1
	local path = def and def.Path
	local gas = gasOf(me)
	table.insert(brain.foeStrikes, now)
	if def and def.Grab then
		threat.untilT = math.max(threat.untilT, now + life + 0.1)
		threat.low = false
		S.lastRead = name .. " grab: block"
		return
	end
	local kick = path == "Round" or path == "Front" or (def and def.Leg ~= nil and path ~= "Knee")
	local zone = legs and "legs" or body and "body" or "head"
	local slipKind = (kick or path == "Uppercut") and "Back" or path == "Swing" and "Duck"
		or (path == "Straight" or path == "Overhand") and (math.random() < 0.5 and "Left" or "Right") or nil
	if zone ~= "head" and not kick then slipKind = nil end
	local canSlip = slipKind and cfg.defMode ~= "Block Only" and not busy() and gas > 15 and now - lastSlip > 0.6 and stateOf(me) == "Active"
	local key = name .. "|" .. zone
	local mem = brain.def[key]
	if not mem then
		mem = {
			high = { n = 2, ok = zone == "head" and 1.7 or 0.6 },
			low = { n = 2, ok = zone == "head" and 0.3 or 1.7 },
			slip = { n = 2, ok = kick and 1.1 or 0.9 },
		}
		brain.def[key] = mem
	end
	local opts = {}
	if cfg.defMode ~= "Slip Only" then
		if zone == "head" then table.insert(opts, "high")
		else table.insert(opts, cfg.blockLow and "low" or "high") end
	end
	if canSlip then table.insert(opts, "slip") end
	if #opts == 0 then return end
	local best, bestScore
	for _, o in ipairs(opts) do
		local m = mem[o]
		local score = (m.ok + 0.5) / (m.n + 1)
		if o == "slip" and gas < 45 then score -= 0.12 end
		score += (math.random() - 0.5) * 0.08
		if not bestScore or score > bestScore then best, bestScore = o, score end
	end
	if brain.pendingDef and not brain.pendingDef.done then
		local pd = brain.pendingDef
		pd.done = true
		pd.mem.n += 1
		pd.mem.ok += 1
	end
	if best == "slip" and slip(slipKind) then
		S.stats.slips += 1
		threat.overAt = now + 0.25
		S.lastRead = name .. " " .. zone .. ": slip " .. slipKind
	else
		if best == "slip" then best = zone == "head" and "high" or "low" end
		threat.untilT = math.max(threat.untilT, now + life + 0.15)
		threat.low = best == "low"
		S.lastRead = name .. " " .. zone .. ": block " .. best
		S.stats.blocks += 1
	end
	brain.pendingDef = { mem = mem[best] or mem.high, action = best, zone = zone, untilT = now + life + 0.35, hp0 = nil, done = false }
end))

local function canAttack(me)
	local st = stateOf(me)
	return st == "Active" and me:GetAttribute("GuardBroken") ~= true and me:GetAttribute("MatchHold") ~= true
end

local function targetOf(me)
	local my = rootOf(me)
	if not my then return nil end
	local best, bestD
	for _, m in ipairs(CS:GetTagged("Fighter")) do
		if m ~= me and m.Parent and m:GetAttribute("InBout") == true then
			local st = stateOf(m)
			local r = rootOf(m)
			if r and st ~= "KO" and st ~= "Submitted" and m:GetAttribute("TeamOut") ~= true
				and not (CC.teammates and select(2, pcall(CC.teammates, me, m)) == true) then
				local d = (r.Position - my.Position).Magnitude
				if not bestD or d < bestD then best, bestD = m, d end
			end
		end
	end
	return best, bestD
end

local function pace(name)
	local def = CC.Moves[name]
	if not def then return 0.4 end
	return (def.Windup or 0.2) + (def.Active or 0.15) + 0.04
end

local function costOf(name, me)
	local d = CC.Moves[name]
	if not d then return 6 end
	local ok1, sg = pcall(CC.strikeGas, d)
	local ok2, gc = pcall(CC.gasCost, me)
	return (d.Stamina or 10) * (ok1 and type(sg) == "number" and sg or 0.8) * (ok2 and type(gc) == "number" and gc or 0.5)
end
local function stepCost(step, me) return step.sig and 0 or costOf(step.cost, me) end
local function afford(list, budget, me, dist)
	local out, sum = {}, 0
	for _, id in ipairs(list) do
		local step = ST[id]
		local c = stepCost(step, me)
		if sum + c > budget then break end
		local kick = step.key == K.F or step.key == K.V
		if not ((step.far and dist and dist < 3.1) or (kick and dist and dist > 4.1)) then
			sum += c
			table.insert(out, step)
		end
	end
	return out
end
local LIMBS = { "Head", "Body", "LeftLeg", "RightLeg" }
local function hpSum(m)
	local t = 0
	for _, k in ipairs(LIMBS) do t += m:GetAttribute(k) or 0 end
	return t
end
local function zoneHp(m, z)
	if z == "head" then return m:GetAttribute("Head") or 100 end
	if z == "body" then return m:GetAttribute("Body") or 100 end
	return math.min(m:GetAttribute("LeftLeg") or 100, m:GetAttribute("RightLeg") or 100)
end
local function hurt(foe)
	local st = stateOf(foe)
	return foe:GetAttribute("GuardBroken") == true or foe:GetAttribute("Rocked") == true or st == "Stunned"
end
local function chooseZone(foe, dist)
	local blocking, low = foe:GetAttribute("Blocking") == true, foe:GetAttribute("BlockLow") == true
	local best, bestScore
	for _, z in ipairs({ "head", "body", "legs" }) do
		local st = brain.zone[z]
		local score = (st.ok + 1) / (st.n + 2)
		score *= score * 2
		score *= 1 + (100 - zoneHp(foe, z)) / 130
		if z == "head" then
			score *= 1 - 0.75 * brain.guardHigh
			if blocking and not low then score *= 0.08 end
			if blocking and low then score *= 1.6 end
			if brain.headBlocked >= 2 then score *= 0.15 elseif brain.headBlocked == 1 then score *= 0.5 end
		else
			score *= 1 - 0.75 * brain.guardLow
			if blocking and low then score *= 0.1 end
			if blocking and not low then score *= z == "legs" and 1.8 or 1.4 end
			if z == "legs" and dist < 2.6 then score *= 0.5 end
		end
		if hurt(foe) and z == "head" then score *= 1.8 end
		if z == "legs" then score *= 1.25 end
		for _, h in ipairs(brain.zoneHist) do if h == z then score *= 0.55 end end
		score *= 0.8 + math.random() * 0.4
		if not bestScore or score > bestScore then best, bestScore = z, score end
	end
	table.insert(brain.zoneHist, 1, best)
	brain.zoneHist[4] = nil
	return best
end
local function pickFrom(pool, dist)
	local ok = {}
	for _, id in ipairs(pool) do
		local step = ST[id]
		local kick = step.key == K.F or step.key == K.V
		if not ((step.far and dist < 3.1) or (kick and dist > 4.1)) then
			local fresh = true
			for _, r in ipairs(brain.recent) do if r == id then fresh = false end end
			table.insert(ok, { id = id, w = (fresh and 3 or 1) * (kick and 2 or 1) })
		end
	end
	if #ok == 0 then return nil end
	local total = 0
	for _, o in ipairs(ok) do total += o.w end
	local r = math.random() * total
	for _, o in ipairs(ok) do
		r -= o.w
		if r <= 0 then return o.id end
	end
	return ok[#ok].id
end
local function buildCombo(foe, dist, budget, me, aggressive, counter)
	local zone = chooseZone(foe, dist)
	local P = POOLS[zone]
	local slots
	local roll = math.random()
	if counter then
		slots = { { P.power }, { P.heavy } }
	elseif zone == "legs" and roll < 0.6 then
		slots = { { POOLS.head.setup }, { P.power } }
	elseif zone == "head" and brain.guardLow > 0.4 and roll < 0.4 then
		slots = { { POOLS.body.power }, { P.power } }
	elseif aggressive then
		slots = roll < 0.5 and { { P.setup }, { P.power }, { P.heavy } } or { { P.power }, { P.power }, { P.heavy } }
	else
		slots = roll < 0.4 and { { P.setup }, { P.power } } or roll < 0.7 and { { P.power }, { P.heavy } } or roll < 0.85 and { { P.setup }, { P.heavy } } or { { P.heavy } }
	end
	local ids = {}
	for _, slot in ipairs(slots) do
		local id = pickFrom(slot[1], dist)
		if id then table.insert(ids, id) end
	end
	S.lastPlan = zone .. (counter and " counter" or aggressive and " press" or "")
	return afford(ids, budget, me, dist)
end
local resting = false

local function pressMove(step)
	task.spawn(function()
		if step.mod then hold(step.mod, true) task.wait(0.03) end
		hold(step.key, true)
		task.wait(step.dur or 0.06)
		hold(step.key, false)
		if step.double then
			task.wait(0.06)
			hold(step.key, true)
			task.wait(0.05)
			hold(step.key, false)
		end
		if step.mod then
			task.wait(0.1)
			if not (step.mod == LOW_KEY and os.clock() < threat.untilT) then hold(step.mod, false) end
		end
	end)
	S.stats.strikes += 1
	local id
	for k, v in pairs(ST) do if v == step then id = k end end
	if id then
		table.insert(brain.recent, 1, id)
		brain.recent[4] = nil
	end
	local foe = brain.foe
	if foe and not step.sig then
		local d = CC.Moves[step.cost]
		table.insert(brain.pendingHit, {
			zone = zoneOf(step), foe = foe, hp0 = hpSum(foe),
			at = os.clock() + (d and (d.Windup or 0.2) + (d.Active or 0.2) or 0.4) + 0.3,
		})
	end
	S.lastStrike = step.cost .. (step.mod == SH and " body" or step.mod == CT and " legs" or "") .. (step.double and " elbow" or "") .. (step.dur and " held" or "")
	local name = step.cost
	if step.dur and step.key == K.F then name = "RearTeep" end
	return pace(name) + (step.double and 0.12 or 0) + (step.mod and 0.03 or 0)
end

local lastGetUp, lastLock, lastGrab, lastCounter, blockHeld, lastSig, blockAt, blockLowSent = 0, 0, 0, 0, false, 0, 0, false
local GM = req(Combat:WaitForChild("Grapple"))
local DOWN_STATES = { Down = true, OpenGuard = true, Shelled = true, Turtle = true }
local gsent = {}
local function gsend(key, value)
	if gsent[key] == value then return end
	gsent[key] = value
	R.grapple:FireServer("ground", key, value)
end
local function gclear()
	if next(gsent) == nil then return end
	for key, v in pairs(gsent) do
		if v == true then pcall(function() R.grapple:FireServer("ground", key, false) end)
		elseif key == "subMove" and v ~= 0 then pcall(function() R.grapple:FireServer("ground", "subMove", 0) end) end
	end
	gsent = {}
end

local function subBar(me, s, width, t)
	local p = me:GetAttribute("GroundSub" .. s .. "P") or 0
	local v = me:GetAttribute("GroundSub" .. s .. "V") or 0
	local at = me:GetAttribute("GroundSub" .. s .. "T") or t
	return math.clamp(p + v * (t - at), width / 2, 1 - width / 2)
end

local lastKnuckle, knuckleLeft, lastUpkick = 0, true, 0
local function groundTick(me, top)
	local now = os.clock()
	local t = workspace:GetServerTimeNow()
	local myRole = top and "top" or "bottom"
	if me:GetAttribute("GroundSub") ~= nil then
		gsend("side", false)
		gsend("keyW", false)
		gsend("keyShift", false)
		local wa = me:GetAttribute("GroundSubWA") or 0.2
		local wd = me:GetAttribute("GroundSubWD") or 0.15
		local a, d = subBar(me, "A", wa, t), subBar(me, "D", wd, t)
		local attacker = (me:GetAttribute("GroundSubBy") == "top") == top
		local diff = d - a
		local dir = 0
		if attacker then
			if math.abs(diff) > 0.015 then dir = diff > 0 and 1 or -1 end
		else
			dir = diff >= 0 and 1 or -1
			if (dir > 0 and d >= 1 - wd / 2 - 0.01) or (dir < 0 and d <= wd / 2 + 0.01) then dir = -dir end
		end
		gsend("subMove", dir)
		S.stats.subTicks += 1
		return
	end
	gsend("subMove", 0)
	gsend("side", false)
	local gas = gasOf(me)
	local pos = me:GetAttribute("GroundPos")
	local push = me:GetAttribute("GroundPush") or 0
	local pass = me:GetAttribute("GroundPass") or 0
	if top then
		local brace = push > 0.45 and gas > 15
		local passing = not brace and pos ~= "Mount" and pos ~= "Back" and pos ~= "Side" and gas >= math.max(cfg.minStamina, 35) and push < 0.05
		gsend("keyS", brace)
		gsend("keyShift", passing)
		gsend("keyW", not brace and not passing and pos ~= "Back")
		S.groundMode = brace and "brace" or passing and "pass" or "punch"
		local postured = pos == "Back" or me:GetAttribute("GroundPosture") == "Up"
		if not brace and not passing and postured and gas > 6 and now - lastKnuckle > 0.5 and not busy() then
			lastKnuckle = now
			knuckleLeft = not knuckleLeft
			tap(knuckleLeft and K.ButtonL2 or K.ButtonR2, 0.06)
			S.stats.groundPunches += 1
		end
	else
		gsend("keyW", false)
		if gas > 6 and now - lastKnuckle > 0.45 then
			lastKnuckle = now
			knuckleLeft = not knuckleLeft
			R.grapple:FireServer("ground", "knuckle", knuckleLeft and "Left" or "Right")
		end
		gsend("keyS", gas > 2)
		gsend("keyShift", false)
		S.groundMode = "push off"
		if gas > 8 then S.stats.groundMoves += 1 end
		if stateOf(me) == "OpenGuard" and gas > 8 and now - lastUpkick > 0.8 then
			lastUpkick = now
			R.grapple:FireServer("ground", "upkick", math.random() < 0.5 and "Left" or "Right")
		end
	end
end

local shotUntil, gripHeld, lastPin = 0, false, 0
local function releaseGrip()
	if gripHeld then hold(K.G, false) hold(LOW_KEY, false) gripHeld = false end
end
local function grappleTick(me, target, dist)
	local now = os.clock()
	local ok, other, role = pcall(GM.of, me)
	if not ok then other, role = nil, nil end
	if role == "Held" and cfg.autoGrapple then
		releaseGrip()
		hold(BLOCK_KEY, true)
		local a, b = rootOf(me), other and rootOf(other)
		setWalk(a and b and (a.Position - b.Position) or nil)
		S.grappleHeld = true
		return true
	end
	if S.grappleHeld then
		S.grappleHeld = false
		hold(BLOCK_KEY, false)
		setWalk(nil)
	end
	if role == "Holding" and cfg.autoGrapple and gasOf(me) < 8 then
		releaseGrip()
		return false
	end
	if role == "Holding" and cfg.autoGrapple then
		local tgt, kind = GM.holding(me)
		hold(K.G, true)
		gripHeld = true
		setWalk(nil)
		if kind == "Legs" or me:GetAttribute("SingleLeg") == true then
			local liftOk, lifting = pcall(GM.lifting, me)
			if liftOk and lifting then
				local rOk, raised = pcall(GM.raised, me, tgt)
				if rOk and raised >= (CC.Grapple.SlamHeight or 0) then
					hold(K.G, false)
					gripHeld = false
					S.stats.slams += 1
				end
				hold(LOW_KEY, false)
			else
				local tip = me:GetAttribute("GrappleTip") or 0
				local zOk, lo, hi = pcall(GM.liftZone, me)
				if zOk and lo and hi and tip >= lo and tip <= hi and not me:GetAttribute("Lifting") then
					hold(LOW_KEY, false)
				else
					hold(LOW_KEY, true)
				end
			end
		else
			hold(LOW_KEY, gasOf(me) > 6)
		end
		return true
	end
	if now < shotUntil and gripHeld then return true end
	releaseGrip()
	if not target or not canAttack(me) or busy() then return false end
	if cfg.autoPin and DOWN_STATES[stateOf(target)] and dist < 4.5 and now - lastPin > 1.2 then
		lastPin = now
		tap(K.G, 0.08)
		S.stats.pins += 1
		return true
	end
	if cfg.autoGrab and now - lastGrab > 3 and dist < 3.4 and gasOf(me) >= 45 then
		local tst = stateOf(target)
		if tst == "Stunned" or (target:GetAttribute("Rocked") or 0) > 0 or gasOf(target) < 20 then
			lastGrab = now
			queue = {}
			hold(LOW_KEY, true)
			hold(K.G, true)
			gripHeld = true
			shotUntil = now + 1.2
			S.stats.grabs += 1
			return true
		end
	end
	return false
end

conn(RunService.Heartbeat:Connect(function()
	if not alive() then return end
	local me = myChar()
	if not me then releaseAll() blockHeld = false queue = {} gclear() return end
	local now = os.clock()
	local gTop, gBottom = me:FindFirstChild("GroundUnder") ~= nil, me:FindFirstChild("GroundOver") ~= nil
	if cfg.autoGround and (gTop or gBottom) and me:GetAttribute("InBout") == true then
		queue = {}
		releaseGrip()
		setWalk(nil)
		if blockHeld then R.block:FireServer(false, false, workspace:GetServerTimeNow()) blockHeld = false end
		groundTick(me, gTop)
		return
	end
	gclear()
	local defending = cfg.autoDefense and now < threat.untilT and (stateOf(me) == "Active" or stateOf(me) == "Turtle") and me:GetAttribute("GuardBroken") ~= true
	if defending then
		queue = {}
		local low = threat.low == true
		if not blockHeld or blockLowSent ~= low or (now - blockAt > 0.1 and (me:GetAttribute("Blocking") ~= true or (me:GetAttribute("BlockLow") == true) ~= low)) then
			blockAt = now
			blockLowSent = low
			local a = myAnim()
			local feint = a and a.move and not a.move.def.Grab and FA.feint and select(2, pcall(FA.feint, a, os.clock())) == true
			if feint then S.stats.feints = (S.stats.feints or 0) + 1 end
			R.block:FireServer(true, low, workspace:GetServerTimeNow(), feint or nil)
		end
		blockHeld = true
	elseif blockHeld then
		R.block:FireServer(false, false, workspace:GetServerTimeNow())
		blockHeld = false
	end

	if cfg.autoGetUp and DOWN_STATES[stateOf(me)] and now - lastGetUp > 0.4 then
		local rise = me:GetAttribute("RiseAt")
		if not rise or workspace:GetServerTimeNow() >= rise then
			lastGetUp = now
			S.stats.getUps += 1
			R.getUp:FireServer()
		end
	end

	local fighting = (cfg.autoFight or cfg.autoCounter or cfg.autoGrab or cfg.autoGrapple or cfg.autoPin) and me:GetAttribute("InBout") == true
	local target, dist = nil, math.huge
	if fighting then target, dist = targetOf(me) end
	if fighting and not defending and grappleTick(me, target, dist or math.huge) then return end
	if not target then
		setWalk(nil)
		queue = {}
		return
	end

	if cfg.autoFight and cfg.autoLock and me:GetAttribute("LockedOn") == nil and now - lastLock > 1.5 then
		lastLock = now
		tap(K.T, 0.05)
	end

	local gas = gasOf(me)
	local foeTired = gasOf(target) < 25 or stateOf(target) == "Stunned"
	local reserve = foeTired and math.max(8, cfg.minStamina * 0.5) or cfg.minStamina
	if gas < reserve then resting = true
	elseif gas >= math.min(reserve + 12, 95) or foeTired then resting = false end
	S.resting = resting

	local free = not defending and canAttack(me)
	local tr, mr = rootOf(target), rootOf(me)
	local walkDir
	if cfg.autoFight and free and tr and mr and dist < 40 then
		local to = tr.Position - mr.Position
		if resting and cfg.backOff then
			if dist < cfg.fightRange + 0.8 then walkDir = -to
			elseif dist > cfg.fightRange + 2.5 then walkDir = to end
		elseif cfg.approach and dist > cfg.fightRange - 1.2 then
			walkDir = to
		end
	end
	setWalk(walkDir)

	if not free or dist > cfg.fightRange then
		if dist > cfg.fightRange + 2 then queue = {} end
		return
	end


	if brain.foe ~= target then resetBrain(target) end
	local dt = 1 / 60
	local fb, fl = target:GetAttribute("Blocking") == true, target:GetAttribute("BlockLow") == true
	brain.guardHigh += (((fb and not fl) and 1 or 0) - brain.guardHigh) * dt * 0.25
	brain.guardLow += (((fb and fl) and 1 or 0) - brain.guardLow) * dt * 0.25
	brain.guardHigh = math.clamp(brain.guardHigh, 0, 1)
	brain.guardLow = math.clamp(brain.guardLow, 0, 1)
	for i = #brain.pendingHit, 1, -1 do
		local h = brain.pendingHit[i]
		if fb and not fl then h.sawHigh = true end
		if fb and fl then h.sawLow = true end
		if now >= h.at then
			table.remove(brain.pendingHit, i)
			local guarded = (h.zone == "head" and h.sawHigh) or (h.zone ~= "head" and h.sawLow)
			local landed = h.foe.Parent and hpSum(h.foe) < h.hp0 - 0.2 and not guarded
			local z = brain.zone[h.zone]
			z.n = z.n * 0.85 + 1
			z.ok = z.ok * 0.85 + (landed and 1 or 0)
			if not landed and h.sawHigh then brain.guardHigh = math.min(1, brain.guardHigh + 0.3) end
			if not landed and h.sawLow then brain.guardLow = math.min(1, brain.guardLow + 0.3) end
			if h.zone == "head" then
				brain.headBlocked = landed and 0 or brain.headBlocked + (h.sawHigh and 1 or 0)
			elseif landed and brain.headBlocked > 0 then
				brain.headBlocked -= 1
			end
		end
	end
	local pd = brain.pendingDef
	if pd and not pd.done then
		pd.hp0 = pd.hp0 or hpSum(me)
		if hpSum(me) < pd.hp0 - 0.2 then
			pd.done = true
			local blk, low = me:GetAttribute("Blocking") == true, me:GetAttribute("BlockLow") == true
			if pd.action ~= "slip" and blk and (pd.zone == "head") ~= low then
				pd.mem.n += 1
				pd.mem.ok += 1
				S.stats.defOk = (S.stats.defOk or 0) + 1
			elseif pd.action ~= "slip" and not blk then
				S.stats.unguarded = (S.stats.unguarded or 0) + 1
			else
				pd.mem.n += 1
				S.stats.defFails = (S.stats.defFails or 0) + 1
			end
		elseif now >= pd.untilT then
			pd.done = true
			pd.mem.n += 1
			pd.mem.ok += 1
			S.stats.defOk = (S.stats.defOk or 0) + 1
		end
	end
	for i = #brain.foeStrikes, 1, -1 do if now - brain.foeStrikes[i] > 6 then table.remove(brain.foeStrikes, i) end end
	local foeGas = gasOf(target)
	local aggressive = foeGas < 30 or hurt(target)
	local foeBusy = #brain.foeStrikes >= 5 and foeGas > 45

	if #queue == 0 then
		local counterReady = cfg.autoCounter and threat.from == target and now >= threat.overAt and now - threat.overAt < 0.7 and now - lastCounter > 1
		if counterReady then
			lastCounter = now
			threat.from = nil
			queue = buildCombo(target, dist, gas - math.max(6, reserve * 0.6), me, aggressive, true)
			nextAt = now
			if #queue > 0 then S.stats.counters += 1 end
		elseif cfg.autoFight and not resting and now >= nextAt then
			local sigReady = (me:GetAttribute("Signature") or 0) >= 1 and now - lastSig > 3
			if sigReady and (aggressive or math.random() < 0.3) then
				lastSig = now
				queue = { ST.sig }
				S.lastPlan = "signature"
			elseif foeBusy and math.random() < 0.6 then
				nextAt = now + 0.3
			else
				queue = buildCombo(target, dist, gas - reserve, me, aggressive, false)
			end
		end
	end

	local foeAnim = select(2, pcall(FA.of, target))
	local foeMove = type(foeAnim) == "table" and foeAnim.move
	if foeMove and foeMove.def and not foeMove.def.Grab and not foeMove.whiff and not foeMove.scored then
		queue = {}
		return
	end
	if #queue > 2 and not aggressive then
		for i = #queue, 3, -1 do table.remove(queue, i) end
	end
	if #queue > 0 and now >= nextAt then
		if gas < stepCost(queue[1], me) + 2 then queue = {} return end
		local step = table.remove(queue, 1)
		nextAt = now + pressMove(step)
		if #queue == 0 then nextAt += 0.45 + math.random() * 0.35 end
	end
end))

S.espRoot = Instance.new("Folder")
S.espRoot.Name = "EzeRMMAEsp"
pcall(function() S.espRoot.Parent = gethui and gethui() or game:GetService("CoreGui") end)
local esp = {}
local function clearEsp(m)
	local e = esp[m]
	if e then pcall(function() e.hl:Destroy() e.bb:Destroy() end) esp[m] = nil end
end
local function makeEsp(m)
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 0.75
	hl.OutlineColor = Color3.fromRGB(90, 170, 255)
	hl.FillColor = Color3.fromRGB(90, 170, 255)
	hl.Adornee = m
	hl.Parent = S.espRoot
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 40)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = m:FindFirstChild("Head") or rootOf(m)
	bb.Parent = S.espRoot
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Size = UDim2.fromScale(1, 1)
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.TextStrokeTransparency = 0.4
	tl.Parent = bb
	esp[m] = { hl = hl, bb = bb, tl = tl }
	return esp[m]
end
conn(RunService.RenderStepped:Connect(function()
	if not alive() then return end
	local me = myChar()
	local seen = {}
	if cfg.esp then
		local myRoot = rootOf(me)
		for _, m in ipairs(CS:GetTagged("Fighter")) do
			if m ~= me and m.Parent and rootOf(m) then
				seen[m] = true
				local e = esp[m] or makeEsp(m)
				local hum = m:FindFirstChildOfClass("Humanoid")
				local plr = Players:GetPlayerFromCharacter(m)
				local name = plr and plr.DisplayName or (m:GetAttribute("AI") and ("AI " .. m.Name) or m.Name)
				local hp = hum and math.floor(hum.Health / math.max(hum.MaxHealth, 1) * 100) or 100
				local gas = math.floor(m:GetAttribute("Stamina") or CC.MaxStamina or 100)
				local d = myRoot and math.floor((rootOf(m).Position - myRoot.Position).Magnitude) or 0
				local col = Color3.fromHSV(math.clamp(hp / 100, 0, 1) * 0.33, 0.8, 1)
				e.hl.FillColor, e.hl.OutlineColor = col, col
				e.tl.Visible = cfg.espInfo
				e.tl.Text = string.format("%s\nHP %d%%  Stamina %d  %s  %dm", name, hp, gas, stateOf(m), d)
			end
		end
	end
	for m in pairs(esp) do if not seen[m] then clearEsp(m) end end
end))

applyReach()

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local win = Library:window({ name = "Eze Hub" })
local tab = win:Tab({ name = "Combat", icon = "lucide:swords" })

local atk = tab:Section({ name = "Attack", side = "left" })
atk:Toggle({ name = "Reach Extender", default = cfg.reach, Callback = function(v) cfg.reach = v applyReach() save() end })
atk:Slider({ name = "Extra Hit Radius (studs)", min = 0, max = 1.5, default = cfg.reachAdd, decimals = 1, Callback = function(v) cfg.reachAdd = v applyReach() save() end })
atk:Toggle({ name = "Max Power Strikes", default = cfg.power, Callback = function(v) cfg.power = v save() end })
atk:Label({ name = "Max Power sends every landed strike at full speed and square." })

local fsec = tab:Section({ name = "Auto Fight", side = "left" })
fsec:Toggle({ name = "Auto Fight (combos)", default = cfg.autoFight, Callback = function(v) cfg.autoFight = v save() end })
fsec:Toggle({ name = "Walk To Opponent", default = cfg.approach, Callback = function(v) cfg.approach = v save() end })
fsec:Toggle({ name = "Auto Lock On", default = cfg.autoLock, Callback = function(v) cfg.autoLock = v save() end })
fsec:Slider({ name = "Attack Range (studs)", min = 2, max = 7, default = cfg.fightRange, decimals = 1, Callback = function(v) cfg.fightRange = v save() end })
fsec:Slider({ name = "Stamina Reserve", min = 0, max = 90, default = cfg.minStamina, decimals = 0, Callback = function(v) cfg.minStamina = v save() end })
fsec:Toggle({ name = "Back Off To Recover Stamina", default = cfg.backOff, Callback = function(v) cfg.backOff = v save() end })
fsec:Label({ name = "Learns the foe during the fight: aims at the zones that land and his weakest body part, goes low when he guards high and high when he guards low, mixes jabs into power shots into kicks, uses your signature, presses when he is tired and counters when he is busy." })
fsec:Label({ name = "Combos are cut to what your stamina can pay for. Below the reserve it rests just outside his reach and comes back 12 stamina later. When the foe is tired or stunned it keeps only half the reserve." })

local gsec = tab:Section({ name = "Grappling", side = "left" })
gsec:Toggle({ name = "Auto Grapple (clinch, shots, when grabbed)", default = cfg.autoGrapple, Callback = function(v) cfg.autoGrapple = v save() end })
gsec:Toggle({ name = "Auto Takedown (stunned or tired foe)", default = cfg.autoGrab, Callback = function(v) cfg.autoGrab = v save() end })
gsec:Toggle({ name = "Auto Pin (jump on a downed foe)", default = cfg.autoPin, Callback = function(v) cfg.autoPin = v save() end })
gsec:Toggle({ name = "Auto Ground Game", default = cfg.autoGround, Callback = function(v) cfg.autoGround = v save() end })
gsec:Label({ name = "Holding: drives, lifts in the gold, slams. Grabbed: sprawls, pummels, turns in and steps away. Ground top: posture up and punch, pass to mount, brace against escapes. Ground bottom: escapes, reversals, upkicks. Submissions: plays the bar either way." })

local def = tab:Section({ name = "Defense", side = "right" })
def:Toggle({ name = "Auto Defense", default = cfg.autoDefense, Callback = function(v) cfg.autoDefense = v save() end })
def:Dropdown({ name = "Defense Mode", items = { "Smart", "Block Only", "Slip Only" }, default = cfg.defMode, Callback = function(v) cfg.defMode = v save() end })
def:Label({ name = "Smart: learns which answer works for each of his moves (block high, block low or slip) and switches when one keeps getting hit. Body and leg shots start on the low block." })
def:Slider({ name = "Defense Range (studs)", min = 4, max = 16, default = cfg.blockRange, decimals = 0, Callback = function(v) cfg.blockRange = v save() end })
def:Toggle({ name = "Low Block Body And Leg Shots", default = cfg.blockLow, Callback = function(v) cfg.blockLow = v save() end })
def:Toggle({ name = "Auto Counter", default = cfg.autoCounter, Callback = function(v) cfg.autoCounter = v save() end })
def:Toggle({ name = "No AI Damage", default = cfg.aiGod, Callback = function(v) cfg.aiGod = v save() end })
def:Toggle({ name = "Auto Get Up", default = cfg.autoGetUp, Callback = function(v) cfg.autoGetUp = v save() end })

local vtab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esec = vtab:Section({ name = "ESP", side = "left" })
esec:Toggle({ name = "Fighter ESP", default = cfg.esp, Callback = function(v) cfg.esp = v save() end })
esec:Toggle({ name = "Show Name / HP / Stamina / State", default = cfg.espInfo, Callback = function(v) cfg.espInfo = v save() end })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeRMMAQueued then
	G.EzeRMMAQueued = true
	pcall(qot, 'if not getgenv().EzeRMMA then local src = isfile and isfile("ragdollmma_hub.lua") and readfile("ragdollmma_hub.lua") if not src then local ok, r = pcall(game.HttpGet, game, "' .. URL .. '") src = ok and r and r:sub(1, 3) ~= "404" and r end if src then loadstring(src)() end end')
end

function S.Unload()
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	S.conns = {}
	releaseAll()
	gclear()
	cfg.reach = false
	applyReach()
	for m in pairs(esp) do clearEsp(m) end
	pcall(function() S.espRoot:Destroy() end)
	if G.EzeRMMA == S then G.EzeRMMA = nil end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
