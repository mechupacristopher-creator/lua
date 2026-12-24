local VERSION = "1.2.1"

local G = (getgenv and getgenv()) or _G
local TOKEN = {}
G.EzePfgToken = TOKEN
if G.EzePfg and G.EzePfg.Unload then pcall(G.EzePfg.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Tags = game:GetService("CollectionService")
local LP = Players.LocalPlayer
while not LP do task.wait() LP = Players.LocalPlayer end

local Visuals = workspace:WaitForChild("Visuals", 60)
local waited = 0
while Visuals and not Visuals:FindFirstChildOfClass("Model") and waited < 60 do waited += task.wait(0.25) end
if G.EzePfgToken ~= TOKEN then return end

local function req(parent, name)
	local m = parent and parent:WaitForChild(name, 20)
	if not m then return nil end
	local ok, r = pcall(require, m)
	if setthreadidentity then pcall(setthreadidentity, 8) end
	return ok and r or nil
end

local Shared = RS:WaitForChild("Shared", 30)
local Client = LP:WaitForChild("PlayerScripts"):WaitForChild("Client", 30)
local Actions = req(Shared, "Actions")
local Config = req(Shared, "Config")
local Step = req(Shared, "Step")
local Hitboxes = req(Shared, "Hitboxes")
local Quantize = req(Shared, "Quantize")
local Sampler = req(Client, "InputSampler")
local Predictor = req(Client, "Predictor")
local Interp = req(Client, "Interpolator")
local PingComp = req(Client, "PingComp")
local Clock = req(Client, "Clock")
local NetClient = req(Client, "NetClient")
local Downed = req(Client, "Downed")
local DownedCfg = req(Shared:WaitForChild("Configs"), "DownedConfig")
local TravCfg = req(Shared:WaitForChild("Configs"), "TraversalConfig")
local Traverse = req(Shared, "Traverse")
local LockOn = req(Client, "LockOn")
if not (Actions and Config and Step and Hitboxes and Quantize and Sampler and Predictor and Interp and PingComp and Clock and NetClient and Downed and DownedCfg and TravCfg and Traverse) then
	warn("[Eze Hub] Parkour Fighting modules not found")
	return
end

waited = 0
while not (PingComp.people and Sampler.aims and Predictor.command) and waited < 60 do waited += task.wait(0.25) end
if G.EzePfgToken ~= TOKEN then return end

local BTN = Config.BUTTON
local OPEN = Actions.GUARD_OPEN or 6
local M1_REACH = 5.5
local IFRAMES = Config.DODGE.iframeTicks or 27

local CFG_FILE = "eze_parkourfighting.json"
local cfg = {
	parry = false, dodge = false, lights = true, heavies = true,
	dodgeDir = "My Keys", lead = 2, margin = 0.5,
	punishParry = false, punishDodge = false, punishMove = "Smart",
	whiff = false, dashes = false, openGuard = false, range = 8,
	hit = false, hitMove = "Smart", fight = false, fightRange = 40,
	dropkick = false, lockOn = false, lockRange = 20,
	finish = false, finishMove = "Stomp",
	slideHop = false, roll = false, wallJump = false, edgeJump = false, bounce = false,
	esp = false, espInfo = true, espMax = 250,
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

local S = { conns = {}, cfg = cfg, diag = {}, stats = { parry = 0, dodge = 0, punish = 0, hit = 0, finish = 0, dropkick = 0 } }
G.EzePfg = S
local function alive() return G.EzePfg == S and G.EzePfgToken == TOKEN end
local function note(msg)
	table.insert(S.diag, string.format("%.2f %s", os.clock(), msg))
	if #S.diag > 120 then table.remove(S.diag, 1) end
end

local function myIndex()
	for i, p in pairs(PingComp.people) do
		if p.userId == LP.UserId then return i end
	end
end

local function has(n, b) return bit32.band(n, b) ~= 0 end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end

local function real(i, p)
	return p.visual and p.visual.shown and not p.body.dead and not (Interp.unreal and Interp.unreal(i))
end

local function safe(plr)
	return plr ~= nil and plr:GetAttribute("SafeZone") == true
end

local function fair(i, p)
	return real(i, p) and not safe(Players:GetPlayerByUserId(p.userId))
end

local function contactIn(i, act, start, view, st)
	for k = 0, cfg.lead do
		local t = view + k
		local into = t - start
		if into >= act.hitFrom and into <= act.hitTo then
			local from, yaw = Interp.where(i, t)
			if from then
				local me = st.position + st.velocity * (k / Config.TICK_RATE)
				local gap = flat(me - from)
				if cfg.margin > 0 and gap.Magnitude > 0.1 then
					from += gap.Unit * math.min(cfg.margin, gap.Magnitude)
				end
				if Hitboxes.contact(from, yaw, act, into, function() return me, st.yaw, "neutral" end) then
					return k
				end
			end
		end
	end
end

local function freeToAct(st, seq)
	if st.stunUntilTick > seq or st.pinned or st.busy then return false end
	local act = Actions.get(st.actionId)
	return not act or act.kind == "dodge" or act.kind == "brake" or seq - st.actionStartTick >= act.freeFrom
end

local function canParry(st, seq)
	if st.pinned or st.busy or not Step.parryReady(st.blockStartTick, seq) or st.posture < Config.PARRY_COST then return false end
	if st.stunUntilTick > seq or freeToAct(st, seq) then return true end
	local act = Actions.get(st.actionId)
	return act.kind == "strike" and Actions.slot(act) ~= nil and seq - st.actionStartTick < act.hitFrom and seq - st.stunUntilTick < (Config.PARRY_ESCAPE_TICKS or 0)
end

local function canDodge(st, seq)
	if st.stunUntilTick > seq or st.pinned or st.busy or not st.grounded or st.trav ~= 0 then return false end
	if seq < (st.dodgeReadyTick or 0) or Step.dashCost(st, seq, false) > st.posture then return false end
	local act = Actions.get(st.actionId)
	if not act or seq - st.actionStartTick >= act.duration then return true end
	if act.kind == "dodge" then return false end
	return seq - st.actionStartTick >= act.freeFrom or (Config.DODGE.feint and Actions.slot(act) ~= nil and seq - st.actionStartTick < act.hitFrom)
end

local answered = {}
local last
local aimAt
local dirPending
local walkTo
local nextPunish = 0
local stunTill, blockedMe = {}, {}

local function choose(act, st, seq)
	local parry, dodge = canParry(st, seq), canDodge(st, seq)
	local stunned = st.stunUntilTick > seq
	if act.breaksGuard and (not act.perfectParry or stunned) then parry = false end
	parry, dodge = parry and cfg.parry, dodge and cfg.dodge
	return parry and "parry" or dodge and "dodge" or nil
end

local function covered(act, st, tick)
	if act.breaksGuard then return act.perfectParry == true and Step.parryPerfect(st.blockStartTick, tick) end
	return Step.parryOpen(st.blockStartTick, tick)
end

local function defend(st, seq, view)
	local me = myIndex()
	for i, p in pairs(PingComp.people) do
		if i ~= me and fair(i, p) then
			local id, start = Interp.moveAt(i, view + cfg.lead)
			local act = id and id ~= 0 and Actions.get(id)
			if act and act.kind == "strike" and act.hitTo > 0 and ((act.breaksGuard and cfg.heavies) or (not act.breaksGuard and cfg.lights)) then
				local old = answered[i]
				if not (old and old.id == id and math.abs(old.start - start) <= 3) then
					local k = contactIn(i, act, start, view, st)
					if k and not Hitboxes.dodging(st, seq + k + 1) and not covered(act, st, seq + k + 1) then
						local how = choose(act, st, seq)
						if how == "parry" and act.breaksGuard and k > 2 then how = nil end
						if how then
							answered[i] = { id = id, start = start }
							last = { i = i, how = how, seq = seq, view = view }
							nextPunish = math.max(nextPunish, seq + 6)
							S.stats[how] += 1
							note(how .. " " .. act.name .. " contact in " .. k)
							if how == "parry" then return BTN.PARRY end
							dirPending = seq
							return BTN.WEAVE
						end
					end
				end
			end
		end
	end
	return 0
end

local function swing(why, heavy, pos, st, seq)
	local bit = heavy and BTN.HEAVY or BTN.ATTACK
	local d = pos - st.position
	if has(st.buttons, bit) or (not heavy and flat(d).Magnitude > M1_REACH) then return 0 end
	aimAt = math.atan2(-d.X, -d.Z)
	nextPunish = seq + (heavy and 30 or 9)
	S.stats[why] += 1
	note(why .. " " .. (heavy and "heavy" or "m1") .. " at " .. math.floor(d.Magnitude * 10) / 10)
	return bit
end

local function crowded(st, view)
	local me, n = myIndex(), 0
	for i, p in pairs(PingComp.people) do
		if i ~= me and fair(i, p) and not p.body.downed then
			local pos = Interp.where(i, view)
			if pos and (pos - st.position).Magnitude < 11 then n += 1 end
		end
	end
	return n > 1
end

local function smartHeavy(i, v, st, seq, view)
	local heavy, light = Actions.heavyOf(st.style, st.pace), Actions.opener(st.style, seq, st.pace)
	if not heavy or not light or v.health <= light.damage then return false end
	if v.weave == Actions.GUARD_PARRY then return true end
	if Step.countered(st, seq) then return crowded(st, view) end
	local mine = Actions.get(st.actionId)
	local left = (stunTill[i] or 0) - view
	if mine and mine.chain ~= 0 and seq - st.actionStartTick < mine.duration then
		local ender = Actions.get(mine.chain)
		local from = heavy.chainsFromLight and mine.chainFrom or mine.freeFrom
		local wait = math.max(from - (seq - st.actionStartTick), 0)
		return ender ~= nil and ender.chain == 0 and heavy.damage > ender.damage and left >= wait + heavy.hitFrom
	end
	if left > 0 then return left >= heavy.hitFrom and left < light.chainFrom + light.hitFrom end
	local act = Actions.get(v.actionId)
	if act and act.kind == "strike" and v.actionElapsed > act.hitTo then
		return act.freeFrom - v.actionElapsed >= heavy.hitFrom
	end
	return blockedMe[i] ~= nil and os.clock() - blockedMe[i] < 8 and not crowded(st, view)
end

local function strikeBits(why, move, i, pos, v, st, seq, view)
	local ready = seq >= st.heavyReadyTick
	if move == "Heavy" and not ready then return 0 end
	return swing(why, move == "Heavy" or (move == "Smart" and ready and smartHeavy(i, v, st, seq, view)), pos, st, seq)
end

local function canSwing(st, seq)
	if seq < nextPunish or st.trav ~= 0 or not st.grounded then return false end
	if freeToAct(st, seq) then return true end
	local act = Actions.get(st.actionId)
	return act ~= nil and st.stunUntilTick <= seq and act.chain ~= 0 and seq - st.actionStartTick >= act.chainFrom - 3
end

local function near(i, st, view)
	local pos = Interp.where(i, view)
	if not pos then return nil end
	local d = pos - st.position
	return math.abs(d.Y) < 4 and flat(d).Magnitude <= cfg.range and pos or nil
end

local function handsFull()
	return (Sampler.item and Sampler.item()) or (Sampler.holding and Sampler.holding())
end

local floorRay = RaycastParams.new()
local mapFolder = workspace:FindFirstChild(Config.WORLD_FOLDER)
if mapFolder then
	floorRay.FilterType = Enum.RaycastFilterType.Include
	local solid = Tags:GetTagged(TravCfg.trampoline.tag)
	table.insert(solid, mapFolder)
	floorRay.FilterDescendantsInstances = solid
	floorRay.RespectCanCollide = true
else
	floorRay.FilterType = Enum.RaycastFilterType.Exclude
	floorRay.FilterDescendantsInstances = { Visuals }
end

local function floorAlong(from, dir, studs)
	for d = 3, studs, 3 do
		if not workspace:Raycast(from + dir * d + Vector3.new(0, 2, 0), Vector3.new(0, -10, 0), floorRay) then return false end
	end
	return true
end

local function nearest(st, view, most, down)
	local me, best, at, dist, top = myIndex(), nil, nil, most, math.huge
	for i, p in pairs(PingComp.people) do
		if i ~= me and fair(i, p) and (p.body.downed == true) == (down == true) and not (down and Downed.finisherOn(i)) then
			local pos = Interp.where(i, view)
			local d = pos and pos - st.position
			if d and math.abs(d.Y) < 5 and flat(d).Magnitude <= most then
				local far = flat(d).Magnitude
				local v = not down and Interp.sample(i, Clock.renderTick())
				local score = v and far - (v.stunned and 3 or 0) - (1 - math.clamp(v.health / 100, 0, 1)) * 4 or far
				if LockOn and i == LockOn.target() then score -= 4 end
				if score < top then best, at, dist, top = i, pos, far, score end
			end
		end
	end
	return best, at, dist
end

local function autoHit(st, seq, view)
	if not canSwing(st, seq) or handsFull() then return 0 end
	local i, pos = nearest(st, view, cfg.range)
	local v = i and Interp.sample(i, Clock.renderTick())
	if not v or math.abs(pos.Y - st.position.Y) >= 4 then return 0 end
	local act = Actions.get(v.actionId)
	if act and act.kind == "dodge" and v.actionElapsed < 12 then return 0 end
	if (cfg.parry or cfg.dodge) and act and act.kind == "strike" and v.actionElapsed < act.hitTo and not v.stunned then return 0 end
	if v.weave == Actions.GUARD_PARRY and (cfg.hitMove == "M1" or seq < st.heavyReadyTick) then return 0 end
	local gap = flat(pos - st.position)
	if gap.Magnitude > 0.1 and not floorAlong(st.position, gap.Unit, gap.Magnitude + 3) then return 0 end
	return strikeBits("hit", cfg.hitMove, i, pos, v, st, seq, view)
end

local function motion(i)
	local v = Interp.sample(i, Clock.renderTick())
	return v and v.velocity and flat(v.velocity) or Vector3.zero
end

local function chase(st, seq, view)
	if not freeToAct(st, seq) or st.trav ~= 0 or not st.grounded or handsFull() then return end
	local i, pos, dist = nearest(st, view, cfg.fightRange)
	local vel = i and motion(i) or Vector3.zero
	if cfg.finish then
		local _, body, far = nearest(st, view, math.min(dist, cfg.fightRange), true)
		if body then pos, dist, vel = body, far, Vector3.zero end
	end
	if not pos or dist < 4 then return end
	local straight = flat(pos - st.position)
	local lead = straight
	for _ = 1, 3 do
		lead = straight + vel * math.min(lead.Magnitude / Config.SPRINT_SPEED, 0.8)
	end
	if lead.Magnitude < 1 or lead:Dot(straight) < 0 then lead = straight end
	local dir = lead.Unit
	if not floorAlong(st.position, dir, 9) then
		dir = straight.Unit
		if not floorAlong(st.position, dir, 9) then return end
	end
	walkTo = { yaw = math.atan2(-dir.X, -dir.Z), run = dist > 12 or vel.Magnitude > 14 }
end

local world
pcall(function()
	for _, v in pairs(debug.getupvalues(Predictor.start)) do
		if type(v) == "table" and rawget(v, "raycast") then world = v end
	end
end)

local flight
local nextKick = 0

local function kickLands(st, seq, pos, vel, yaw)
	local sim, touched = table.clone(st), 0
	local act = Actions.airOf(st.style)
	for n = 0, 45 do
		local bits = BTN.SPRINT + (n == 0 and BTN.JUMP or n == 1 and BTN.ATTACK or 0)
		sim = Step.step(sim, { seq = seq + n, moveX = 0, moveZ = -1, yaw = yaw, pitch = 0, buttons = bits, viewTick = 0 }, world)
		local into = seq + n - sim.actionStartTick
		if sim.actionId == act.id and into >= act.hitFrom and into <= act.hitTo then
			local at = pos + vel * (n / Config.TICK_RATE)
			if Hitboxes.contact(sim.position, sim.yaw, act, into, function() return at, yaw, "neutral" end) then touched += 1 end
		end
		if n > 6 and sim.grounded then
			return touched >= 3 and math.abs(sim.position.Y - st.position.Y) < 6 and floorAlong(sim.position, flat(sim.velocity).Magnitude > 1 and flat(sim.velocity).Unit or Vector3.zAxis, 6)
		end
	end
	return false
end

local function dropkick(st, seq, view)
	if flight then
		local n = seq - flight.seq
		if n > 45 or n < 0 or (n > 3 and st.grounded) or st.stunUntilTick > seq then flight = nil return 0 end
		local pos = Interp.where(flight.i, view)
		local d = pos and flat(pos + motion(flight.i) * (math.max(14 - n, 0) / Config.TICK_RATE) - st.position)
		if d and d.Magnitude > 2 then flight.yaw = Quantize.yaw(math.atan2(-d.X, -d.Z)) end
		return n == 1 and BTN.ATTACK or 0
	end
	if not world or seq < nextKick or not freeToAct(st, seq) or st.trav ~= 0 or not st.grounded or handsFull() then return 0 end
	if has(st.buttons, BTN.JUMP) or has(st.buttons, BTN.ATTACK) then return 0 end
	local speed = flat(st.velocity)
	if speed.Magnitude < 8 and not cfg.fight then return 0 end
	local i, pos, dist = nearest(st, view, 23)
	if not i or dist < 6 then return 0 end
	local vel = motion(i)
	local before = Interp.where(i, view - 9)
	if vel.Magnitude < 14 or not before or (flat(pos - before) * (Config.TICK_RATE / 9) - vel).Magnitude > 8 then return 0 end
	for _, n in ipairs({ 13, 19 }) do
		local d = flat(pos + vel * (n / Config.TICK_RATE) - st.position)
		if d.Magnitude > 4 and (speed.Magnitude < 8 or d.Unit:Dot(speed.Unit) > 0.85) then
			local yaw = Quantize.yaw(math.atan2(-d.X, -d.Z))
			if kickLands(st, seq, pos, vel, yaw) then
				flight = { i = i, seq = seq, yaw = yaw }
				nextKick = seq + 75
				S.stats.dropkick += 1
				note(string.format("dropkick at %.1f target speed %.0f", dist, vel.Magnitude))
				return BTN.JUMP
			end
		end
	end
	nextKick = seq + 3
	return 0
end
S.choose, S.covered = choose, covered
S.kickLands, S.motion = kickLands, motion

local KIND = Traverse.KIND
local FEET = Config.COLLIDER_SIZE.Y / 2 - Config.COLLIDER_OFFSET.Y
local TICK = 1 / Config.TICK_RATE
local SLIDE_REST = math.round(TravCfg.slide.restSeconds * Config.TICK_RATE) + 1
local RUN_END = math.round(TravCfg.wallRun.seconds * Config.TICK_RATE) - 8
local hopping = false

local function landing(st)
	if st.grounded or st.velocity.Y >= 0 then return nil end
	local hit = workspace:Raycast(st.position, Vector3.new(st.velocity.X * 0.05, -FEET - 14, st.velocity.Z * 0.05), floorRay)
	if not hit then return nil end
	local left, vy = st.position.Y - FEET - hit.Position.Y, st.velocity.Y
	for n = 1, 12 do
		vy -= Config.GRAVITY * TICK
		left += vy * TICK
		if left <= 0 then return n, vy, hit.Instance end
	end
end

local function springy(inst)
	while inst and inst ~= workspace do
		if Tags:HasTag(inst, TravCfg.trampoline.tag) then return true end
		inst = inst.Parent
	end
	return false
end

local function parkour(st, seq, cmd)
	if st.stunUntilTick > seq or st.pinned or st.busy then hopping = false return 0 end
	local canJump, canSlide = not has(st.buttons, BTN.JUMP), not has(st.buttons, BTN.SLIDE)
	if (cfg.roll or cfg.bounce) and (st.trav == 0 or st.trav == KIND.Leap) then
		local n, vy, inst = landing(st)
		if n and cfg.bounce and n <= 5 and springy(inst) then return BTN.JUMP end
		if n and cfg.roll and n <= 2 and canSlide and vy <= -TravCfg.landRoll.timed.fallSpeed and st.actionId == 0 then return BTN.SLIDE end
	end
	if cfg.wallJump and canJump and (st.trav == KIND.WallRunLeft or st.trav == KIND.WallRunRight) and seq - st.travStartTick >= RUN_END then
		return BTN.JUMP
	end
	if hopping and st.trav == KIND.Slide then
		hopping = false
		return canJump and BTN.JUMP or 0
	end
	hopping = false
	local speed = flat(st.velocity)
	if not st.grounded or st.trav ~= 0 or st.actionId ~= 0 or speed.Magnitude < 20 or not has(cmd.buttons, BTN.SPRINT) or (cmd.moveX == 0 and cmd.moveZ == 0) then return 0 end
	if cfg.edgeJump and canJump then
		local ahead = st.position + speed * 0.09
		if not workspace:Raycast(ahead, Vector3.new(0, -FEET - 4, 0), floorRay) then return BTN.JUMP end
	end
	if cfg.slideHop and canSlide and (st.travEndKind ~= KIND.Slide or seq - st.travEndTick >= SLIDE_REST) then
		hopping = true
		return BTN.SLIDE
	end
	return 0
end

S.parkour, S.floorRay = parkour, floorRay

local nextFinish = 0
local function finish(st, seq, view)
	if os.clock() < nextFinish or st.stunUntilTick > seq or st.pinned or st.busy or st.trav ~= 0 or not st.grounded then return end
	local i, pos = nearest(st, view, DownedCfg.stompRange - 1, true)
	if not i or (pos - st.position).Magnitude > DownedCfg.stompRange - 0.5 then return end
	nextFinish = os.clock() + math.max(DownedCfg.stompCooldownSeconds, 1) + 0.2
	S.stats.finish += 1
	note("finish " .. cfg.finishMove)
	NetClient.fire(cfg.finishMove == "Stomp" and "Stomp" or "Finish", i)
end

local function punish(st, seq, view)
	if not canSwing(st, seq) or handsFull() then return 0 end
	if last and seq - last.seq < 150 then
		local p = PingComp.people[last.i]
		local pos = p and fair(last.i, p) and not p.body.downed and near(last.i, st, view)
		if pos then
			local v = Interp.sample(last.i, Clock.renderTick())
			if last.how == "dodge" and v and cfg.punishDodge and Step.countered(st, seq) then
				return strikeBits("punish", cfg.punishMove, last.i, pos, v, st, seq, view)
			end
			if last.how == "parry" and cfg.punishParry and v and v.stunned then
				return strikeBits("punish", cfg.punishMove, last.i, pos, v, st, seq, view)
			end
		end
	end
	if not (cfg.whiff or cfg.dashes or cfg.openGuard) then return 0 end
	local mine = Actions.opener(st.style, seq, st.pace)
	local need = (mine and mine.hitFrom or 19) + 1
	local me = myIndex()
	for i, p in pairs(PingComp.people) do
		if i ~= me and fair(i, p) and not p.body.downed then
			local pos = near(i, st, view)
			local v = pos and Interp.sample(i, Clock.renderTick())
			local act = v and Actions.get(v.actionId)
			if v and v.weave == OPEN then
				if cfg.openGuard then return strikeBits("punish", cfg.punishMove, i, pos, v, st, seq, view) end
			elseif act and act.kind == "strike" then
				if cfg.whiff and v.actionElapsed > act.hitTo and act.freeFrom - v.actionElapsed >= need then
					return strikeBits("punish", cfg.punishMove, i, pos, v, st, seq, view)
				end
			elseif act and act.kind == "dodge" then
				local lands = v.actionElapsed + need
				if cfg.dashes and lands > IFRAMES and lands <= IFRAMES + 8 then
					return strikeBits("punish", cfg.punishMove, i, pos, v, st, seq, view)
				end
			end
		end
	end
	return 0
end

local function think()
	local st, cmd = Predictor.state, Predictor.command
	if not st or not cmd or cmd.viewTick <= 0 or st.downed or not Clock.synced then return 0 end
	local seq = cmd.seq + 1
	local view = cmd.viewTick + 1
	local bits = 0
	if safe(LP) then
		flight = nil
	else
		if cfg.parry or cfg.dodge then bits = defend(st, seq, view) end
		if bits ~= 0 then flight = nil end
		if bits == 0 and (cfg.dropkick or flight) then
			bits = dropkick(st, seq, view)
			if flight then return bits end
		end
		if bits == 0 and (cfg.punishParry or cfg.punishDodge or cfg.whiff or cfg.dashes or cfg.openGuard) then
			bits = punish(st, seq, view)
		end
		if bits == 0 and cfg.finish then finish(st, seq, view) end
		if bits == 0 and (cfg.hit or cfg.fight) then bits = autoHit(st, seq, view) end
		if bits == 0 and cfg.fight then chase(st, seq, view) end
	end
	if bits == 0 then bits = parkour(st, seq, cmd) end
	return bits
end

local DIRS = { Back = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }
local origBits, origSample = Sampler.extraBits, Sampler.sample
local lastErr
local ACTING = BTN.ATTACK + BTN.HEAVY + BTN.WEAVE + BTN.PARRY
local myBits = 0

local function extraBits(held)
	local bits = origBits and origBits(held) or 0
	return bit32.bor(bits, myBits)
end

local function sample(seq)
	myBits, aimAt, dirPending, walkTo = 0, nil, nil, nil
	local ok, r = pcall(think)
	if ok then
		myBits = r
	elseif r ~= lastErr then
		lastErr = r
		note("error " .. tostring(r))
	end
	local keep = Sampler.aim
	if aimAt then Sampler.aim = aimAt end
	local cmd = origSample(seq)
	if aimAt then Sampler.aim = keep end
	local dir = dirPending and DIRS[cfg.dodgeDir]
	if dir then
		cmd.moveX, cmd.moveZ = dir[1], dir[2]
		cmd.buttons = bit32.band(cmd.buttons, bit32.bnot(BTN.BACK))
		if dir[2] > 0 then cmd.buttons = bit32.bor(cmd.buttons, BTN.BACK) end
	end
	if walkTo and cmd.moveX == 0 and cmd.moveZ == 0 and bit32.band(cmd.buttons, ACTING) == 0 then
		cmd.yaw = Quantize.yaw(walkTo.yaw)
		cmd.moveX, cmd.moveZ = 0, -1
		if walkTo.run then cmd.buttons = bit32.bor(cmd.buttons, BTN.SPRINT) end
	end
	if flight then
		cmd.yaw = flight.yaw
		cmd.moveX, cmd.moveZ = 0, -1
		cmd.buttons = bit32.bor(bit32.band(cmd.buttons, bit32.bnot(BTN.BACK)), BTN.SPRINT)
	end
	myBits = 0
	return cmd
end
Sampler.extraBits = extraBits
Sampler.sample = sample

local espItems = {}
local function clearEsp(i)
	local e = espItems[i]
	if e then
		pcall(function() e.hl:Destroy() end)
		pcall(function() e.bb:Destroy() end)
		espItems[i] = nil
	end
end
local function espFor(i, vis)
	local e = espItems[i]
	if e and e.model == vis.model and e.hl.Parent then return e end
	clearEsp(i)
	local hl = Instance.new("Highlight")
	hl.Name = "EzePfgESP"
	hl.FillTransparency = 0.75
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = vis.model
	hl.Parent = vis.model
	local bb = Instance.new("BillboardGui")
	bb.Name = "EzePfgESP"
	bb.Size = UDim2.fromOffset(220, 34)
	bb.StudsOffset = Vector3.new(0, 3.6, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = vis.root
	bb.Parent = vis.model
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 12
	t.TextStrokeTransparency = 0.4
	t.Parent = bb
	e = { hl = hl, bb = bb, text = t, model = vis.model }
	espItems[i] = e
	return e
end

local function doing(v)
	if v.downed then return "Down" end
	if v.weave == Actions.GUARD_PARRY then return "Parrying" end
	if v.weave == OPEN then return "Open" end
	if v.stunned then return "Stunned" end
	local act = Actions.get(v.actionId)
	return act and act.name or ""
end

task.spawn(function()
	while alive() do
		local ok, err = pcall(function()
			local me = myIndex()
			for i, p in pairs(PingComp.people) do
				local v = cfg.esp and i ~= me and real(i, p) and Interp.sample(i, Clock.renderTick())
				local dist = v and (v.position - Predictor.state.position).Magnitude or math.huge
				if v and dist <= cfg.espMax then
					local e = espFor(i, p.visual)
					local col = Color3.fromHSV(0.33 * math.clamp(v.health / 100, 0, 1), 0.85, 1)
					e.hl.FillColor, e.hl.OutlineColor = col, col
					e.bb.Enabled = cfg.espInfo
					e.text.TextColor3 = col
					e.text.Text = string.format("%s  %d HP  %dm\n%s  %s", p.name, math.floor(v.health), math.floor(dist), p.style or "", doing(v))
				else
					clearEsp(i)
				end
			end
			for i in pairs(espItems) do if not PingComp.people[i] then clearEsp(i) end end
		end)
		if not ok then note("esp " .. tostring(err)) end
		task.wait(0.1)
	end
end)

local locked
local lockPause = 0
local setLock
if LockOn then
	pcall(function()
		for _, v in pairs(debug.getupvalues(LockOn.toggle)) do
			if type(v) == "function" and debug.info(v, "n") == "set" then setLock = v end
		end
	end)
end
local function lockStep()
	local st, now = Predictor.state, LockOn.target()
	if now and now ~= locked and locked then locked = now end
	local p = locked and PingComp.people[locked]
	local pos = p and fair(locked, p) and not p.body.downed and Interp.where(locked, Clock.renderTick())
	local good = cfg.lockOn and st and not st.downed and not safe(LP) and pos and (pos - st.position).Magnitude < cfg.lockRange + 10
	if locked and not good then
		if now == locked then LockOn.clear() end
		locked = nil
	elseif locked and not now then
		locked = nil
		lockPause = os.clock() + 3
	elseif not locked and not now and cfg.lockOn and st and not st.downed and not safe(LP) and os.clock() > lockPause then
		local i = nearest(st, Clock.renderTick(), cfg.lockRange)
		if i then
			if setLock then setLock(i) else LockOn.toggle() end
			locked = LockOn.target()
		end
	end
end
if LockOn then
	task.spawn(function()
		while alive() do
			local ok, err = pcall(lockStep)
			if not ok then note("error lock " .. tostring(err)) end
			task.wait(0.1)
		end
	end)
end

function S.Unload()
	if locked and LockOn.target() == locked then pcall(LockOn.clear) end
	if Sampler.extraBits == extraBits then Sampler.extraBits = origBits end
	if Sampler.sample == sample then Sampler.sample = origSample end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	for i in pairs(espItems) do clearEsp(i) end
	if G.EzePfg == S then G.EzePfg = nil end
	if S.lib then pcall(function() S.lib:Unload() end) end
end

local events = RS:FindFirstChild("Remotes") and RS.Remotes:FindFirstChild("Events")
if events then
	table.insert(S.conns, events.OnClientEvent:Connect(function(name, buf)
		if name ~= "Blows" or typeof(buf) ~= "buffer" then return end
		pcall(function()
			local at, size, me = 0, buffer.len(buf), myIndex()
			while at < size do
				local kind = buffer.readu8(buf, at)
				if kind == 1 then
					at += buffer.readu8(buf, at + 9) == 1 and 22 or 10
				elseif kind == 2 then
					local from, to = buffer.readu8(buf, at + 1), buffer.readu8(buf, at + 2)
					if from == me or to == me then
						local act = Actions.get(buffer.readu8(buf, at + 3))
						local tick, result = buffer.readu32(buf, at + 4), buffer.readu8(buf, at + 9)
						if from == me and result == 1 and act then
							stunTill[to] = tick + (act.stunTicks or 0)
						elseif from == me and result == 3 then
							blockedMe[to] = os.clock()
						elseif to == me and result == 3 then
							stunTill[from] = tick + (buffer.readu8(buf, at + 10) == 2 and Config.PARRY_STUN_TICKS or Config.PARRY_NORMAL_STUN_TICKS)
						end
						note((to == me and "on me " or "by me ") .. (act and act.name or "?") .. " result " .. buffer.readu8(buf, at + 9) .. " perfect " .. buffer.readu8(buf, at + 10) .. (last and to == me and from == last.i and string.format(" pressed %.1f before", buffer.readu32(buf, at + 4) + 1 - last.view) or ""))
					end
					at += 18
				else
					return
				end
			end
		end)
	end))
end

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = function(v) cfg[key] = v save() end })
end
local function slider(sec, name, key, min, max, dec)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = dec or 0, Callback = function(v) cfg[key] = v save() end })
end
local function dropdown(sec, name, key, items)
	return sec:Dropdown({ name = name, items = items, default = cfg[key], Callback = function(v) cfg[key] = v save() end })
end

local win = Library:window({ name = "Eze Hub" })
local tab = win:Tab({ name = "Combat", icon = "lucide:swords" })

local dsec = tab:Section({ name = "Auto Defense", side = "left" })
toggle(dsec, "Auto Parry", "parry")
toggle(dsec, "Auto Dodge", "dodge")
toggle(dsec, "Defend Light Attacks", "lights")
toggle(dsec, "Defend Heavy Attacks", "heavies")
dropdown(dsec, "Dodge Direction", "dodgeDir", { "My Keys", "Back", "Left", "Right" })
slider(dsec, "React Early (ticks)", "lead", 1, 3)
slider(dsec, "Extra Safety Range (studs)", "margin", 0, 3, 1)
dsec:Label({ name = "With both on: always parries first. Dodges only while the parry is not available, or against moves that cannot be parried." })

local psec = tab:Section({ name = "Punish", side = "right" })
toggle(psec, "Punish After Parry", "punishParry")
toggle(psec, "Punish After Perfect Dodge", "punishDodge")
toggle(psec, "Punish Missed Attacks", "whiff")
toggle(psec, "Punish Missed Parries", "openGuard")
toggle(psec, "Punish Wasted Dashes", "dashes")
dropdown(psec, "Punish Attack", "punishMove", { "Smart", "M1", "Heavy" })
slider(psec, "Hit / Punish Range (studs)", "range", 4, 12, 1)

local fsec = tab:Section({ name = "Auto Fight", side = "right" })
toggle(fsec, "Auto Hit", "hit")
dropdown(fsec, "Auto Hit Attack", "hitMove", { "Smart", "M1", "Heavy" })
toggle(fsec, "Auto Finish Downed Enemies", "finish")
dropdown(fsec, "Finish With", "finishMove", { "Stomp", "Finisher" })
toggle(fsec, "Auto Fight", "fight")
slider(fsec, "Auto Fight Chase Range (studs)", "fightRange", 10, 100)
toggle(fsec, "Dropkick Runners", "dropkick")
toggle(fsec, "Lock On While Fighting", "lockOn")
slider(fsec, "Lock On Range (studs)", "lockRange", 8, 40)
fsec:Label({ name = "Dropkick jumps to where a running player will be. Flick the camera to switch lock on target." })
fsec:Label({ name = "Auto Hit swings at anyone in range. Auto Fight also walks to the nearest player. Your movement keys take over." })

local ptab = win:Tab({ name = "Parkour", icon = "lucide:footprints" })
local ksec = ptab:Section({ name = "Movement", side = "left" })
toggle(ksec, "Slide Hop While Sprinting", "slideHop")
toggle(ksec, "Auto Jump At Edges", "edgeJump")
toggle(ksec, "Auto Wall Jump Before Wall Run Ends", "wallJump")
local tsec = ptab:Section({ name = "Perfect Timing", side = "right" })
toggle(tsec, "Perfect Landing Roll", "roll")
toggle(tsec, "Perfect Trampoline Bounce", "bounce")
tsec:Label({ name = "Rolls add speed after long falls. Timed bounces go higher." })

local vtab = win:Tab({ name = "Visuals", icon = "lucide:eye" })
local esec = vtab:Section({ name = "ESP", side = "left" })
toggle(esec, "Player ESP", "esp")
toggle(esec, "Show Name / HP / Style / Move", "espInfo")
slider(esec, "Max Distance", "espMax", 50, 400)

local mtab = win:Tab({ name = "Misc", icon = "lucide:settings" })
mtab:Section({ name = "Hub", side = "left" }):Button({ name = "Unload Hub", Callback = function() S.Unload() end })

Library:create_notification({ name = "Eze Hub " .. VERSION .. " loaded - RightControl to toggle", duration = 4 })
