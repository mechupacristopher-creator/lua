local VERSION = "1.0.0"
local CFG_FILE = "kol_hub_cfg.json"
local LOADER = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"

local G = getgenv()
local autoload = G.EzeKOLAutoload
G.EzeKOLAutoload = nil
local TOKEN = {}
G.EzeKOLToken = TOKEN
if G.EzeKOL and G.EzeKOL.Unload then pcall(G.EzeKOL.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end
if G.EzeKOLToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Http = game:GetService("HttpService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

while not (LP:GetAttribute("DataLoaded") and LP:FindFirstChild("PlayerGui") and LP.PlayerGui:FindFirstChild("Meter")) do
	task.wait(0.5)
	if G.EzeKOLToken ~= TOKEN then return end
end

local MeterUI = require(LP:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("MeterUI"))
local Meter = require(RS:WaitForChild("Shared"):WaitForChild("Meter"))
local Remotes = RS:WaitForChild("Remotes")
local KORemotes = RS:WaitForChild("Knockout"):WaitForChild("Remotes")
pcall(setthreadidentity, 8)

local cfg = {
	green = false, humanize = 24, offset = 0,
	autoShoot = false, shootDelay = 0.35,
	stayActive = false, antiAfk = false,
}
local TOGGLES = { "green", "autoShoot", "stayActive", "antiAfk" }
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end end)
if not autoload then
	for _, k in ipairs(TOGGLES) do cfg[k] = false end
end
local function saveCfg() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local S = { conns = {}, cur = nil, last = "No shot yet", released = 0, shots = 0, cfg = cfg }
G.EzeKOL = S
local function alive() return G.EzeKOL == S end
local function conn(c) table.insert(S.conns, c) return c end

local hooks = MeterUI.hooks
local own = { onPress = hooks.onPress, onStart = hooks.onStart }
local wrapped = {}

local function track(st)
	if type(st) == "table" and type(st.stages) == "table" then
		if S.cur ~= st then st.ezeJitter = nil end
		S.cur = st
	end
end

wrapped.onPress = function(st, ...)
	track(st)
	if own.onPress then return own.onPress(st, ...) end
end
wrapped.onStart = function(t8, st, ...)
	track(st)
	if own.onStart then return own.onStart(t8, st, ...) end
end

local function rewrap()
	for name, fn in pairs(wrapped) do
		local now = hooks[name]
		if now ~= fn then
			own[name] = now
			hooks[name] = fn
		end
	end
end
rewrap()

local function gauss()
	local u1 = math.max(math.random(), 1e-9)
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * math.random())
end

local function jitterFor(st)
	if st.ezeJitter == nil then
		local sd = (cfg.humanize or 0) / 1000
		st.ezeJitter = math.clamp(gauss() * sd, -3 * sd, 3 * sd)
	end
	return st.ezeJitter
end

local function hasBall()
	local ch = LP.Character
	return ch ~= nil and ch:FindFirstChild("DribbleBall") ~= nil
end

conn(RunService.Heartbeat:Connect(function(dt)
	rewrap()
	local st = S.cur
	if not st or st.locked then return end
	local sg = st.stages[st.idx]
	if not sg or sg.mode ~= "hold" then return end

	if st.pressAt then
		if not cfg.green then return end
		local target = Meter.timeTo(sg, sg.center) + (cfg.offset or 0) / 1000 + jitterFor(st)
		if target <= 0 then return end
		local held = os.clock() - st.pressAt
		if held + dt * 0.5 >= target then
			st.pressAt = os.clock() - target
			st.ezeJitter = nil
			S.released += 1
			MeterUI.testRelease()
		end
	elseif cfg.autoShoot and not st.gatherAt and hasBall() then
		local since = os.clock() - (st.stageStart or os.clock())
		if since >= (cfg.shootDelay or 0.35) and not st.ezeAutoPressed then
			st.ezeAutoPressed = true
			MeterUI.testPress()
		end
	end
end))

conn(Remotes.ShotResult.OnClientEvent:Connect(function(t9)
	if type(t9) ~= "table" or t9.cancelled then return end
	local r = type(t9.results) == "table" and t9.results[1]
	local st = S.cur
	local sg = st and st.id == t9.id and st.stages and st.stages[1]
	if t9.timedOut then
		S.last = "Shot clock"
	elseif type(r) == "table" then
		local ms = sg and type(r.off) == "number" and r.off * (sg.cycle / 2) * 1000
		S.last = tostring(r.tier or r.grade or "?") .. (ms and string.format(" (%+.0f ms)", ms) or "")
	end
	S.shots += 1
end))

local afkRemote = KORemotes:FindFirstChild("AfkSet")
local function keepActive()
	if cfg.stayActive and afkRemote and LP:GetAttribute("AFK") == true then
		pcall(afkRemote.FireServer, afkRemote, false)
	end
end
conn(LP:GetAttributeChangedSignal("AFK"):Connect(keepActive))

local VirtualUser = game:GetService("VirtualUser")
conn(LP.Idled:Connect(function()
	if not cfg.antiAfk then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end))

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeKOLQueued then
	G.EzeKOLQueued = true
	pcall(qot, 'if not getgenv().EzeKOL then getgenv().EzeKOLAutoload = true loadstring(game:HttpGet("' .. LOADER .. '"))() end')
end

local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key, after)
	return function(v)
		if cfg[key] ~= v then cfg[key] = v saveCfg() end
		if after then after(v) end
	end
end
local function toggle(sec, name, key, after)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key, after) })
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

local winProps = { name = "Eze Hub" }
if autoload then winProps.discord = false end
local win = Library:window(winProps)

local shootTab = win:Tab({ name = "Shooting", icon = "lucide:crosshair" })
local ag = shootTab:Section({ name = "Auto Green", side = "left" })
toggle(ag, "Auto Green", "green")
ag:Label({ name = "Hold shoot as usual. The hub lets go on the green for jumpers, threes and layups." })
slider(ag, "Humanize (ms)", 0, 60, "humanize")
ag:Label({ name = "Random spread on each release. The game flags players whose timing is too steady over 20 or more shots, so keep it at 21 ms or higher. 0 means perfect every time." })
slider(ag, "Timing Offset (ms)", -40, 40, "offset")
ag:Label({ name = "Moves the release earlier (negative) or later (positive)." })

local as = shootTab:Section({ name = "Auto Shoot", side = "right" })
toggle(as, "Auto Shoot", "autoShoot")
slider(as, "Shoot Delay (s)", 0, 1.5, "shootDelay", 2)
as:Label({ name = "Starts your shot by itself once the meter is ready and you have the ball. Pairs with Auto Green." })

local st = shootTab:Section({ name = "Status", side = "right" })
liveLabel(st, function() return "Last shot: " .. S.last end)
liveLabel(st, function() return "Auto releases: " .. S.released end)
liveLabel(st, function() return "Shots this session: " .. S.shots end)

local miscTab = win:Tab({ name = "Misc", icon = "lucide:info" })
local mi = miscTab:Section({ name = "Lobby", side = "left" })
toggle(mi, "Stay Active", "stayActive", function(v) if v then keepActive() end end)
mi:Label({ name = "Turns the game's AFK mode back off so you keep getting put into games." })
toggle(mi, "Anti AFK", "antiAfk")
mi:Label({ name = "Stops Roblox from kicking you for being idle." })

local actions = miscTab:Section({ name = "Script", side = "right" })
actions:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI" })
actions:Button({ name = "Unload Script", Callback = function() S.Unload() end })

function S.Unload()
	if G.EzeKOL == S then G.EzeKOL = nil end
	for name, fn in pairs(wrapped) do
		if hooks[name] == fn then hooks[name] = own[name] end
	end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
end

Library:create_notification({ name = "Eze Hub loaded - RightControl to toggle", duration = 4 })
