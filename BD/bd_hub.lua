local VERSION = "1.5.0"
local CFG_FILE = "bd_hub_cfg.json"

local G = getgenv()
local autoload = G.EzeBDAutoload
G.EzeBDAutoload = nil
local TOKEN = {}
G.EzeBDToken = TOKEN
if G.EzeBD and G.EzeBD.Unload then pcall(G.EzeBD.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end
if G.EzeBDToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local Iso = RS:WaitForChild("Iso")

local FX = require(Iso:WaitForChild("FX"))
local Input = require(Iso:WaitForChild("Input"))
local Config = require(Iso:WaitForChild("Config"))
local Profile = require(Iso:WaitForChild("Profile"))
local Core = require(RS:WaitForChild("Packages"):WaitForChild("Core"))
local Cosmetics = require(Iso:WaitForChild("Cosmetics"))
local Sim = require(Iso:WaitForChild("Sim"))
pcall(setthreadidentity, 8)

local FE = Config.FE or 0.8

local cfg = {
	green = false, noContest = false,
	steal = false, stealRange = 4.5, stealExt = false, stealExtFt = 4,
	block = false, blockRange = 7, blockLead = 300, blockExt = false, blockExtFt = 4,
	ankle = false, noDribbleCd = false,
	afkWorld = false, autoClaim = false, antiAfk = false,
	unlockAll = false, fakeEquip = {},
}
local TOGGLES = { "green", "noContest", "steal", "stealExt", "block", "blockExt", "ankle", "noDribbleCd", "afkWorld", "autoClaim", "antiAfk", "unlockAll" }
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end end)
if not autoload then
	for _, k in ipairs(TOGGLES) do
		if k ~= "unlockAll" then cfg[k] = false end
	end
end
if type(cfg.fakeEquip) ~= "table" then cfg.fakeEquip = {} end
local function saveCfg() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local S = { conns = {}, last = "No shot yet", shots = 0, cfg = cfg, hist = {} }
G.EzeBD = S
local function alive() return G.EzeBD == S end
local function conn(c) table.insert(S.conns, c) return c end

local function service(name)
	local ok, svc = pcall(Core.GetService, name)
	return ok and svc or nil
end

local ownCall = Profile.call
local fakeOwned = {}

local function cosmeticsData()
	local d = Profile.data
	local c = type(d) == "table" and d.cosmetics
	if type(c) == "table" and type(c.owned) == "table" and type(c.equipped) == "table" then return c end
end

local function reallyOwns(id)
	local c = cosmeticsData()
	return c and not fakeOwned[id] and (c.owned[id] or 0) > 0 or Cosmetics.DEFAULT[(Cosmetics.BY_ID[id] or {}).kind or ""] == id
end

local function applyFakeEquip()
	local c = cosmeticsData()
	for kind, id in pairs(cfg.fakeEquip) do
		local attr = Cosmetics.EQUIP_ATTR[kind]
		if attr and Cosmetics.BY_ID[id] then
			if LP:GetAttribute(attr) ~= id then LP:SetAttribute(attr, id) end
			if c and c.equipped[kind] ~= id then c.equipped[kind] = id end
		end
	end
end

local function syncUnlock()
	local c = cosmeticsData()
	if not c then return end
	local changed = false
	if cfg.unlockAll then
		for _, item in ipairs(Cosmetics.LIST) do
			if type(item) == "table" and item.id and Cosmetics.EQUIP_ATTR[item.kind] and (c.owned[item.id] or 0) <= 0 then
				c.owned[item.id] = 1
				fakeOwned[item.id] = true
				changed = true
			end
		end
		applyFakeEquip()
	elseif next(fakeOwned) then
		for id in pairs(fakeOwned) do
			if c.owned[id] == 1 then c.owned[id] = nil end
		end
		table.clear(fakeOwned)
		changed = true
	end
	if changed then pcall(function() Profile.changed:Fire(Profile.data) end) end
end

local function clearFakeEquip()
	local c = cosmeticsData()
	for kind in pairs(cfg.fakeEquip) do
		local attr = Cosmetics.EQUIP_ATTR[kind]
		if attr then LP:SetAttribute(attr, Cosmetics.DEFAULT[kind]) end
		if c then c.equipped[kind] = Cosmetics.DEFAULT[kind] end
	end
	table.clear(cfg.fakeEquip)
	saveCfg()
end

Profile.call = function(name, kind, id, ...)
	if name == "equipCosmetic" and cfg.unlockAll and type(id) == "string" and Cosmetics.BY_ID[id] and not reallyOwns(id) then
		cfg.fakeEquip[kind] = id
		saveCfg()
		applyFakeEquip()
		return { ok = true, profile = Profile.data }
	end
	if name == "equipCosmetic" and cfg.fakeEquip[kind] then
		cfg.fakeEquip[kind] = nil
		saveCfg()
	end
	return ownCall(name, kind, id, ...)
end

local ownPredict = Sim.predictOwn
local ownSim

Sim.predictOwn = function(st, own, ...)
	if type(own) == "table" then ownSim = own end
	return ownPredict(st, own, ...)
end

local ownMeter = FX.meter
local ownPoll = Input.poll
local ownFlash = FX.flash
local pending

FX.flash = function(ev, ...)
	if type(ev) == "table" and S.me and (ev.pi or ev.team) == S.me.idx and ev.grade then
		S.grade = tostring(ev.grade)
	end
	return ownFlash(ev, ...)
end

FX.meter = function(p, s, show, ...)
	if type(p) == "table" and type(s) == "table" and type(s.players) == "table" then
		S.state = s
		if not show then S.myIdx = p.idx end
		S.me = S.myIdx and s.players[S.myIdx]
		local g = p.gather
		if cfg.green and show and (S.myIdx == nil or p.idx == S.myIdx) and type(g) == "table" and not g.oop and type(g.fill) == "number" and Input.holding() then
			local ideal = FE * g.fill
			local dt = S.dt or 1 / 60
			if (g.t or 0) + dt * 0.5 >= ideal then
				pending = { ideal = ideal, fill = g.fill, fin = g.fin }
				Input.verbs.shootUp()
			end
		end
	end
	return ownMeter(p, s, show, ...)
end

Input.poll = function(...)
	local r = ownPoll(...)
	if pending and type(r) == "table" and type(r.actions) == "table" then
		for _, a in ipairs(r.actions) do
			if type(a) == "table" and a.t == "holdEnd" then
				a.held = pending.ideal
				if type(FX.shown) == "table" then
					FX.shown.t = pending.ideal
					FX.shown.at = os.clock()
				end
				S.shots += 1
				S.last = string.format("%s released at %.0f ms", tostring(pending.fin or "jumper"), pending.ideal * 1000)
				pending = nil
				break
			end
		end
	end
	return r
end

local function opponent(s, me)
	local best, bestD
	for _, pl in pairs(s.players) do
		if type(pl) == "table" and pl.idx ~= me.idx and pl.team ~= me.team and pl.x and me.x then
			local d = math.sqrt((pl.x - me.x) ^ 2 + (pl.y - me.y) ^ 2)
			if not bestD or d < bestD then best, bestD = pl, d end
		end
	end
	return best, bestD
end

local function hasBall(s, pl)
	return s.ball and s.ball.state == "held" and s.ball.owner == pl.idx
end

local function pickVt(farthest, hand)
	local s, me = S.state, S.me
	if not s or not me or not s.time then return nil end
	local bestT, bestD
	for _, h in ipairs(S.hist) do
		if s.time - h.t <= 0.45 then
			local x, y = h.x, h.y
			if hand then x, y = h.hx, h.hy end
			local d = (x - me.x) ^ 2 + (y - me.y) ^ 2
			if not bestD or (farthest and d > bestD) or (not farthest and d < bestD) then bestT, bestD = h.t, d end
		end
	end
	return bestT
end

local spoof = { stealUntil = 0, blockUntil = 0 }

local off = { x = 0, y = 0 }
local DRIFT = 18

local function offsetGoal(s, me, opp)
	local now = os.clock()
	local tx, ty, keep, maxFt
	local b = s.ball
	if cfg.stealExt and now < spoof.stealUntil and hasBall(s, opp) then
		local ok, hx, hy = pcall(Sim.handPos, opp)
		if not ok or type(hx) ~= "number" then hx, hy = opp.x, opp.y end
		tx, ty, keep, maxFt = hx, hy, 1, cfg.stealExtFt
	end
	if not tx then return 0, 0 end
	local dx, dy = tx - me.x, ty - me.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d <= keep then return 0, 0 end
	local move = math.min(d - keep, maxFt)
	return dx / d * move, dy / d * move
end

local function stepOffset(dt, s, me, opp)
	local gx, gy = 0, 0
	if s and me and opp and s.phase == "live" then gx, gy = offsetGoal(s, me, opp) end
	local dx, dy = gx - off.x, gy - off.y
	local d = math.sqrt(dx * dx + dy * dy)
	local step = DRIFT * dt
	if d <= step then
		off.x, off.y = gx, gy
	else
		off.x, off.y = off.x + dx / d * step, off.y + dy / d * step
	end
	local cur = math.sqrt(off.x * off.x + off.y * off.y)
	if cur > 0.5 then
		S.curPeak = math.max(S.curPeak or 0, cur)
	elseif cur == 0 and S.curPeak then
		S.reachPeak, S.curPeak = S.curPeak, nil
	end
end

local function editOwn(own)
	if type(own) ~= "table" or type(own[1]) ~= "number" then return own end
	if off.x == 0 and off.y == 0 then return own end
	local out = table.clone(own)
	out[1], out[2] = own[1] + off.x, own[2] + off.y
	return out
end

local function editActions(actions)
	if type(actions) ~= "table" then return end
	local s, me = S.state, S.me
	if not s or not me then return end
	local defending = not hasBall(s, me)
	for _, a in ipairs(actions) do
		if type(a) == "table" then
			if defending and a.t == "tap" then
				spoof.stealUntil = os.clock() + 0.3
				if cfg.stealExt then a.vt = pickVt(false, true) or a.vt end
			elseif defending and a.t == "jump" then
				spoof.blockUntil = os.clock() + 0.75
			elseif not defending and cfg.noContest and (a.t == "holdStart" or a.t == "holdEnd") then
				a.vt = pickVt(true) or a.vt
			end
		end
	end
end

local fireClass, ownFire, duelIn, duelMove
task.spawn(function()
	local svc
	while alive() and not svc do
		svc = service("S_DuelGame")
		if not svc then task.wait(0.5) end
	end
	if not svc or not svc.DuelIn then return end
	duelIn, duelMove = svc.DuelIn, svc.DuelMove
	local mt = getmetatable(duelIn)
	fireClass = mt and type(mt.__index) == "table" and mt.__index or nil
	if not fireClass or type(fireClass.Fire) ~= "function" then return end
	ownFire = fireClass.Fire
	fireClass.Fire = function(self, ...)
		if self == duelIn or (duelMove and self == duelMove) then
			local args = table.pack(...)
			local ok = pcall(function()
				if self == duelIn then
					editActions(args[3])
					args[6] = editOwn(args[6])
				else
					args[5] = editOwn(args[5])
				end
			end)
			if ok then return ownFire(self, table.unpack(args, 1, args.n)) end
		end
		return ownFire(self, ...)
	end
end)

local cdKeys = {}
local function setDribbleCd(off)
	if off then
		if next(cdKeys) then return end
		local function save(t, k, v)
			if type(t) == "table" and type(t[k]) == "number" then
				table.insert(cdKeys, { t, k, t[k] })
				t[k] = v
			end
		end
		save(Config.cross, "cd", 0)
		save(Config.play, "cdCap", 0)
		save(Config.play, "moveGap", 0)
		save(Config.play, "chainCut", 0)
		if type(Config.bagMove) == "table" then
			for _, m in pairs(Config.bagMove) do save(m, "cd", 0) end
		end
		if type(Config.bag) == "table" and type(Config.bag.cool) == "table" then
			for k in pairs(Config.bag.cool) do save(Config.bag.cool, k, 0) end
		end
	else
		for _, e in ipairs(cdKeys) do e[1][e[2]] = e[3] end
		table.clear(cdKeys)
	end
end

task.spawn(function()
	while alive() do
		pcall(syncUnlock)
		task.wait(1)
	end
end)

local reachBase = {}
local function setReach()
	local p = Config.play
	if type(p) ~= "table" then return end
	local want = {
		reach = cfg.stealExt and cfg.stealExtFt or 0,
		bRad = cfg.blockExt and cfg.blockExtFt or 0,
		bFull = cfg.blockExt and cfg.blockExtFt or 0,
	}
	for k, add in pairs(want) do
		if type(p[k]) == "number" then
			if reachBase[k] == nil then reachBase[k] = p[k] end
			local v = reachBase[k] + add
			if p[k] ~= v then p[k] = v end
		end
	end
end
local function resetReach()
	for k, v in pairs(reachBase) do Config.play[k] = v end
	table.clear(reachBase)
end

local lastSteal, lastBlock, lastAnkle = 0, 0, 0
conn(RunService.Heartbeat:Connect(function(dt)
	S.dt = dt
	setDribbleCd(cfg.noDribbleCd)
	setReach()
	local s, me = S.state, S.me
	local opp, d
	if s and me and type(s.players) == "table" then opp, d = opponent(s, me) end
	pcall(stepOffset, dt, s, me, opp)
	if not s or not me or s.phase ~= "live" or type(s.ball) ~= "table" then return end
	if not opp then return end
	if s.time then
		local ok, hx, hy = pcall(Sim.handPos, opp)
		if not ok or type(hx) ~= "number" then hx, hy = opp.x, opp.y end
		table.insert(S.hist, { t = s.time, x = opp.x, y = opp.y, hx = hx, hy = hy })
		while #S.hist > 0 and s.time - S.hist[1].t > 0.6 do table.remove(S.hist, 1) end
	end
	local now = os.clock()
	if hasBall(s, me) then
		if cfg.ankle and d <= 7.5 and not me.gather and now - lastAnkle > 0.35 and (opp.z or 0) < 0.5 and not opp.fall then
			local reaching = (opp.reach or 0) > 0 or (opp.reachCd or 0) > 0.6
			local sliding = type(opp.move) == "table" and opp.move.m == "slide"
			if reaching or sliding then
				lastAnkle = now
				Input.verbs.cross()
			end
		end
		return
	end
	local og = opp.gather
	if cfg.blockExt and type(og) == "table" and not og.oop and ownSim and d <= cfg.blockRange + cfg.blockExtFt and type(s.ball.x) == "number" then
		local bx, by = s.ball.x, s.ball.y
		local dx, dy = ownSim.x - bx, ownSim.y - by
		local m = math.sqrt(dx * dx + dy * dy)
		if m > 1 then
			ownSim.x, ownSim.y = bx + dx / m, by + dy / m
			ownSim.rx, ownSim.ry = ownSim.x, ownSim.y
			ownSim.vx, ownSim.vy = 0, 0
			S.tps = (S.tps or 0) + 1
		end
	end
	local blockR = cfg.blockRange + (cfg.blockExt and cfg.blockExtFt or 0)
	local stealR = cfg.stealRange + (cfg.stealExt and cfg.stealExtFt or 0)
	if cfg.block and type(og) == "table" and not og.oop and type(og.fill) == "number" and d <= blockR and now - lastBlock > 0.8 then
		if FE * og.fill - (og.t or 0) <= cfg.blockLead / 1000 then
			lastBlock = now
			Input.verbs.block()
		end
	elseif cfg.steal and not og and hasBall(s, opp) and (s.ball.secure or 0) <= 0 and d <= stealR and now - lastSteal > 0.8 then
		lastSteal = now
		Input.verbs.steal()
	end
end))

local function inAfkWorld() return RS:GetAttribute("ServerRole") == "Afk" end
local function inMatch() return LP:GetAttribute("InMatch") == true or LP:GetAttribute("MatchId") ~= nil end

local function claimAll()
	local a = Profile.call("loginClaim")
	local b = Profile.call("levelClaimAll")
	local got = {}
	if type(a) == "table" and a.ok then got[#got + 1] = "login day " .. tostring(a.day) end
	if type(b) == "table" and b.ok then got[#got + 1] = "level rewards" end
	return #got > 0 and table.concat(got, ", ") or nil
end

task.spawn(function()
	local lastClaim = 0
	while alive() do
		if cfg.afkWorld and not inAfkWorld() and not inMatch() then
			local svc = service("S_AfkWorld")
			if svc then
				pcall(function() svc.Afk:Fire("go") end)
				task.wait(10)
			end
		end
		if cfg.autoClaim and os.clock() - lastClaim > 120 then
			lastClaim = os.clock()
			pcall(claimAll)
		end
		task.wait(2)
	end
end)

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeBDQueued then
	G.EzeBDQueued = true
	pcall(qot, 'if not getgenv().EzeBD then getgenv().EzeBDAutoload = true loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/BD/bd_hub.lua"))() end')
end

local VirtualUser = game:GetService("VirtualUser")
conn(LP.Idled:Connect(function()
	if not cfg.antiAfk then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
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
local function slider(sec, name, min, max, key, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = setCfg(key) })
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
local function myStats()
	local s, me = S.state, S.me
	local st = s and me and type(s.stats) == "table" and s.stats[me.team]
	return type(st) == "table" and st or {}
end

local winProps = { name = "Eze Hub" }
if autoload then winProps.discord = false end
local win = Library:window(winProps)

local shootTab = win:Tab({ name = "Shooting", icon = "lucide:crosshair" })
local ag = shootTab:Section({ name = "Auto Green", side = "left" })
toggle(ag, "Auto Green", "green")
ag:Label({ name = "Hold shoot as usual. The hub lets go at the exact green point for jumpers, layups, floaters and dunks." })
toggle(ag, "Contest Immunity", "noContest")
ag:Label({ name = "Shots are judged as if the defender was at his farthest point of the last half second." })
local st = shootTab:Section({ name = "Status", side = "right" })
liveLabel(st, function() return "Last shot: " .. S.last end)
liveLabel(st, function() return "Last result: " .. (S.grade or "-") end)
liveLabel(st, function() return "Auto releases: " .. S.shots end)

local dribTab = win:Tab({ name = "Dribble", icon = "lucide:zap" })
local dr = dribTab:Section({ name = "Handles", side = "left" })
toggle(dr, "Auto Ankle Breaker", "ankle")
dr:Label({ name = "Crosses the moment the defender reaches or slides within 7.5 ft, which drops him." })
toggle(dr, "No Dribble Cooldown", "noDribbleCd")
dr:Label({ name = "Removes the wait between crossovers and combo moves." })
local ds = dribTab:Section({ name = "Status", side = "right" })
liveLabel(ds, function() return "Ankles this game: " .. tostring(myStats().ank or 0) end)

local defTab = win:Tab({ name = "Defense", icon = "lucide:shield" })
local df = defTab:Section({ name = "Auto Defense", side = "left" })
toggle(df, "Auto Steal", "steal")
slider(df, "Steal Range", 2, 6, "stealRange", 1)
toggle(df, "Auto Block", "block")
slider(df, "Block Range", 3, 10, "blockRange", 1)
slider(df, "Jump Before Release (ms)", 100, 500, "blockLead")
local hb = defTab:Section({ name = "Hitbox Extender", side = "right" })
toggle(hb, "Steal Hitbox", "stealExt")
slider(hb, "Steal Extra Reach (ft)", 1, 8, "stealExtFt", 1)
toggle(hb, "Block Teleport", "blockExt")
slider(hb, "Teleport Extra Range (ft)", 1, 15, "blockExtFt", 1)
hb:Label({ name = "Works for your own steals and blocks too, not only the auto ones." })
hb:Label({ name = "When the shooter goes up within block range plus this extra range, you are teleported right next to the ball. Use it with Auto Block." })
liveLabel(hb, function() return string.format("Last reach used: %.1f ft", S.reachPeak or 0) end)
liveLabel(hb, function() local t = myStats() return "Steals " .. tostring(t.stl or 0) .. " - Blocks " .. tostring(t.blk or 0) end)

local cosTab = win:Tab({ name = "Cosmetics", icon = "lucide:sparkles" })
local ua = cosTab:Section({ name = "Unlock All", side = "left" })
ua:Toggle({ name = "Unlock All Cosmetics", default = cfg.unlockAll, Callback = function(v)
	setCfg("unlockAll")(v)
	if not v then pcall(clearFakeEquip) end
	pcall(syncUnlock)
end })
ua:Label({ name = "Every ball, score effect and animation pack shows as owned in the Locker. Equip them there as usual." })
ua:Label({ name = "Only you see the items you don't really own." })
ua:Button({ name = "Reset Equipped Items", Callback = function()
	pcall(clearFakeEquip)
	Library:create_notification({ name = "Back to your own items", duration = 3 })
end })
local ce = cosTab:Section({ name = "Equipped", side = "right" })
liveLabel(ce, function() return "Ball: " .. tostring(LP:GetAttribute("Ball") or "-") end)
liveLabel(ce, function() return "Score effect: " .. tostring(LP:GetAttribute("ScoreFX") ~= "" and LP:GetAttribute("ScoreFX") or "default") end)
liveLabel(ce, function() return "Animations: " .. tostring(LP:GetAttribute("AnimPack") or "-") end)

local farmTab = win:Tab({ name = "Farm", icon = "lucide:coins" })
local fm = farmTab:Section({ name = "AFK Farm", side = "left" })
toggle(fm, "Auto Join AFK World", "afkWorld")
fm:Label({ name = "Sends you to the AFK World from the lobby: coins every minute plus free cosmetic rolls." })
toggle(fm, "Anti AFK", "antiAfk")
local cl = farmTab:Section({ name = "Rewards", side = "right" })
toggle(cl, "Auto Claim Rewards", "autoClaim")
cl:Button({ name = "Claim Rewards Now", Callback = function()
	local ok, got = pcall(claimAll)
	Library:create_notification({ name = ok and got and ("Claimed: " .. got) or "Nothing to claim", duration = 3 })
end })
local code = ""
cl:Textbox({ name = "Code", placeholder = "Enter a code", NoSave = true, Callback = function(t) code = t end })
cl:Button({ name = "Redeem Code", Callback = function()
	if code == "" then return end
	local ok, r = pcall(Profile.call, "questFrame", "code", code)
	local msg = ok and type(r) == "table" and (r.msg or (r.ok and "Code redeemed")) or "Invalid code"
	Library:create_notification({ name = tostring(msg), duration = 3 })
end })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local actions = miscTab:Section({ name = "Script", side = "left" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	if G.EzeBD == S then G.EzeBD = nil end
	if FX.meter ~= ownMeter then FX.meter = ownMeter end
	if Input.poll ~= ownPoll then Input.poll = ownPoll end
	if FX.flash ~= ownFlash then FX.flash = ownFlash end
	if Sim.predictOwn ~= ownPredict then Sim.predictOwn = ownPredict end
	if Profile.call ~= ownCall then Profile.call = ownCall end
	cfg.unlockAll = false
	pcall(syncUnlock)
	if fireClass and ownFire then fireClass.Fire = ownFire end
	setDribbleCd(false)
	resetReach()
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
