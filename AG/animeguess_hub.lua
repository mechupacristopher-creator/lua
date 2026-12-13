local VERSION = "1.1.0"

local G = getgenv()
local TOKEN = {}
G.EzeAGToken = TOKEN
local prev = G.EzeAG and G.EzeAG.cfg
if G.EzeAG and G.EzeAG.Unload then pcall(G.EzeAG.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "animeguess_hub_cfg.json"
local DB_FILE = "animeguess_answers.json"
local MODES = { "CHARACTERS", "EYES", "SCENES", "FOOD", "FEET", "DESCRIPTIONS" }

local Quiz = RS:WaitForChild("QuizRemotes", 60)
local EconomyRemotes = RS:WaitForChild("EconomyRemotes", 60)
local Lobby = workspace:WaitForChild("Lobby", 60)
local Tables = Lobby and Lobby:WaitForChild("Tables", 60)
if G.EzeAGToken ~= TOKEN then return end

local cfg = {
	showAnswer = false, showHint = true,
	autoGuess = false, guessDelay = 4, guessRandom = 3, eliminate = false,
	autoJoin = false, joinMode = "Any", autoAgain = false,
	claimGifts = false, claimDaily = false, claimChallenges = false, claimIndex = false, autoSpin = false,
	indexMode = "CHARACTERS",
}

local function decode(text)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, text)
	return ok and type(data) == "table" and data or nil
end
local function readJson(file)
	if not (isfile and isfile(file)) then return nil end
	local ok, text = pcall(readfile, file)
	return ok and decode(text) or nil
end

if type(prev) ~= "table" then prev = readJson(CFG_FILE) end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, stats = { guessed = 0, right = 0 } }
G.EzeAG = S
local function alive() return G.EzeAG == S end
local function conn(c) table.insert(S.conns, c) return c end

local names = {}
do
	local value = Quiz:WaitForChild("AnimeNames", 30)
	for _, entry in ipairs(value and decode(value.Value) or {}) do
		if entry.n then table.insert(names, entry.n) end
	end
	table.sort(names)
end
if G.EzeAGToken ~= TOKEN then return end

local db = { img = {}, desc = {}, char = {}, modes = {} }
S.db = db
local dirty = false

local function learnChar(name, anime)
	if db.char[name] == nil then
		db.char[name] = anime
	elseif db.char[name] ~= anime then
		db.char[name] = false
	end
end

local function merge(data)
	if type(data) ~= "table" then return end
	for _, key in ipairs({ "img", "desc" }) do
		for clue, anime in pairs(data[key] or {}) do
			if db[key][clue] == nil then db[key][clue] = anime end
		end
	end
	for name, anime in pairs(data.char or {}) do learnChar(name, anime) end
	for anime, modes in pairs(data.modes or {}) do
		db.modes[anime] = db.modes[anime] or {}
		for mode in pairs(modes) do db.modes[anime][mode] = true end
	end
end

local function imageId(text)
	text = tostring(text or "")
	return text:match("[?&]id=(%d+)") or text:match("rbxassetid://(%d+)")
end

local function cardName(m, i)
	local name = m:GetAttribute("Char" .. i) or ""
	return name:find("[^%s%?]") and name or nil
end

local function namedCards(mode)
	return mode == "CHARACTERS" or mode == "EYES"
end

local function resolve(m)
	local desc = m:GetAttribute("DescText")
	if desc and db.desc[desc] then return db.desc[desc], "clue" end
	for i = 1, 4 do
		local id = imageId(m:GetAttribute("Img" .. i))
		if id and db.img[id] then return db.img[id], "clue" end
	end
	if namedCards(m:GetAttribute("PlayMode")) then
		local maybe
		for i = 1, 4 do
			local name = cardName(m, i)
			local anime = name and db.char[name]
			if anime and name:find(" ") then return anime, "character" end
			maybe = maybe or anime or nil
		end
		if maybe then return maybe, "maybe" end
	end
	return nil
end
S.resolve = resolve

local function learn(m)
	local anime = m:GetAttribute("Answer")
	if not anime or anime == "" then return end
	local mode = m:GetAttribute("PlayMode") or ""
	local desc = m:GetAttribute("DescText")
	if desc and desc ~= "" then db.desc[desc] = anime end
	for i = 1, 4 do
		local id = imageId(m:GetAttribute("Img" .. i))
		if id then db.img[id] = anime end
		local name = cardName(m, i)
		if name and namedCards(mode) then learnChar(name, anime) end
	end
	db.modes[anime] = db.modes[anime] or {}
	if mode ~= "" then db.modes[anime][mode] = true end
	dirty = true
end

local function save()
	if not dirty or not writefile then return end
	dirty = false
	local ok, text = pcall(HttpService.JSONEncode, HttpService, db)
	if ok then pcall(writefile, DB_FILE, text) end
end

merge(readJson(DB_FILE))
task.spawn(function()
	local ok, text = pcall(function() return game:HttpGet(REPO .. "AG/answers.json?t=" .. os.time()) end)
	if ok and alive() then merge(decode(text)) end
end)

local function watchTable(m)
	learn(m)
	conn(m:GetAttributeChangedSignal("Answer"):Connect(function()
		task.wait(0.3)
		if alive() then learn(m) end
	end))
end
if Tables then
	for _, m in ipairs(Tables:GetChildren()) do watchTable(m) end
	conn(Tables.ChildAdded:Connect(watchTable))
end

local function myTable()
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	local node = hum and hum.SeatPart
	while node and node.Parent ~= Tables do node = node.Parent end
	return node
end

local function answerBox()
	local gui = PlayerGui:FindFirstChild("QuizGui")
	local row = gui and gui.Enabled and gui:FindFirstChild("InputRow", true)
	return row and row:FindFirstChild("Answer", true)
end

local function canType(box)
	return box and box.TextEditable and box:GetAttribute("InputOpen")
		and not box:GetAttribute("SlowDown") and not box:GetAttribute("TipLock")
end

local gui = Instance.new("ScreenGui")
gui.Name = "EzeAnswer"
gui.ResetOnSpawn = false
gui.DisplayOrder = 900
gui.Enabled = false
gui.Parent = gethui and gethui() or game:GetService("CoreGui")
local card = Instance.new("Frame")
card.AnchorPoint = Vector2.new(0, 0.5)
card.Position = UDim2.new(0, 16, 0.4, 0)
card.Size = UDim2.fromOffset(260, 0)
card.AutomaticSize = Enum.AutomaticSize.Y
card.BackgroundColor3 = Color3.fromRGB(10, 14, 24)
card.BackgroundTransparency = 0.15
card.Active = true
card.Parent = gui
Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", card)
stroke.Color = Color3.fromRGB(70, 140, 255)
stroke.Transparency = 0.4
local padding = Instance.new("UIPadding", card)
padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
Instance.new("UIListLayout", card).Padding = UDim.new(0, 4)
Instance.new("UIDragDetector", card)
local function line(size, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Font, l.TextSize, l.TextColor3 = font, size, color
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = card
	return l
end
local answerLine = line(20, Color3.new(1, 1, 1), Enum.Font.GothamBold)
local hintLine = line(13, Color3.fromRGB(160, 180, 215), Enum.Font.Gotham)

local choice

local function resolveChoice(m)
	local anime, source = resolve(m)
	if not choice then return anime, source end
	local pick = anime and table.find(choice.options, anime)
	if pick and not choice.tried[anime] then
		return anime, source == "maybe" and "option" or source, pick
	end
	local mode = m:GetAttribute("PlayMode") or ""
	local left = {}
	for i, name in ipairs(choice.options) do
		if not choice.tried[name] and not (db.modes[name] and db.modes[name][mode]) then table.insert(left, i) end
	end
	if #left == 1 then return choice.options[left[1]], "elimination", left[1] end
	return nil, nil, nil, left
end
S.resolveChoice = resolveChoice

local function hintText(m, source, left)
	if source == "option" then return "Matched by character name and the options" end
	if source == "elimination" then return "The other options are already learned and don't match" end
	if left and #left > 1 and #left < #choice.options then
		local text = {}
		for _, i in ipairs(left) do table.insert(text, i .. ". " .. choice.options[i]) end
		return "Probably one of:\n" .. table.concat(text, "\n")
	end
	if source == "character" then return "Matched by character name" end
	if source == "maybe" then return "Another anime can have a character with this name, so Auto Guess skips it" end
	if source == "clue" then return "Matched by clue" end
	if cfg.showHint and namedCards(m:GetAttribute("PlayMode")) then
		local seen = {}
		for i = 1, 4 do
			local name = cardName(m, i)
			if name and not table.find(seen, name) then table.insert(seen, name) end
		end
		if #seen > 0 then return "Character: " .. table.concat(seen, ", ") end
	end
	return "It will be saved when the round ends"
end

local Library
local function notify(text)
	if Library then pcall(function() Library:create_notification({ name = text, duration = 4 }) end) end
end

local round = { key = nil, sent = false, at = nil }

local function submit(box, anime)
	box.Text = anime
	Quiz.SubmitAnswer:FireServer(anime)
	box:SetAttribute("Sends", (box:GetAttribute("Sends") or 0) + 1)
	S.stats.guessed += 1
end

local function submitChoice(pick)
	choice.tried[choice.options[pick]] = true
	Quiz.ChoiceAnswer:FireServer(pick, choice.card)
	S.stats.guessed += 1
end

local PREFIX = { maybe = "Maybe: ", elimination = "Likely: " }

local function step()
	local m = myTable()
	if not m or m:GetAttribute("Phase") ~= "question" then
		round.key = nil
		gui.Enabled = false
		return
	end
	local key = m.Name .. ":" .. tostring(m:GetAttribute("Round")) .. ":" .. tostring(m:GetAttribute("HostId"))
	if round.key ~= key then
		round.key, round.sent, round.at = key, false, nil
		return
	end
	local anime, source, pick, left = resolveChoice(m)
	gui.Enabled = cfg.showAnswer
	if cfg.showAnswer then
		answerLine.Text = anime and (PREFIX[source] or "") .. (pick and pick .. ". " or "") .. anime or "Not learned yet"
		hintLine.Text = hintText(m, source, left)
	end
	if not (cfg.autoGuess and anime) or source == "maybe" or round.sent or (source == "elimination" and not cfg.eliminate) then
		round.at = nil
		return
	end
	local box = answerBox()
	if choice then
		if choice.locked or not pick then return end
	elseif m:GetAttribute("EasyMode") or not canType(box) then
		return
	end
	if not round.at then
		round.at = os.clock() + cfg.guessDelay + math.random() * cfg.guessRandom
	elseif os.clock() >= round.at then
		round.sent = true
		if choice then submitChoice(pick) else submit(box, anime) end
	end
end

task.spawn(function()
	while alive() do
		local ok, err = pcall(step)
		if not ok then S.lastError = err end
		task.wait(0.1)
	end
end)

conn(Quiz.QuizEvent.OnClientEvent:Connect(function(kind, data)
	if kind == "Question" or kind == "Results" or kind == "GameEnd" or kind == "Abort" then choice = nil end
	if type(data) ~= "table" then return end
	if kind == "Choices" then
		choice = { options = data.options or {}, card = data.card, locked = data.locked == true, tried = choice and choice.tried or {} }
		round.sent, round.at = false, nil
	elseif kind == "ChoiceLocked" and choice and choice.card == data.card then
		choice.locked = true
		if choice.options[data.picked] then choice.tried[choice.options[data.picked]] = true end
	elseif kind == "AnswerResult" and data.correct then
		if choice then choice.locked = true end
		if round.sent then S.stats.right += 1 end
	elseif kind == "GameEnd" and data.playAgain and cfg.autoAgain then
		task.wait(1.5 + math.random())
		if alive() and cfg.autoAgain then Quiz.PlayAgain:FireServer() end
	end
end))

local function joinTarget()
	for _, t in ipairs(decode(RS:GetAttribute("WaitingTables") or "[]") or {}) do
		if t.hostId ~= LP.UserId and (t.minEps or 0) <= (LP:GetAttribute("Eps") or 0)
			and (cfg.joinMode == "Any" or t.mode == cfg.joinMode) then
			return t
		end
	end
end

task.spawn(function()
	while alive() do
		local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
		if cfg.autoJoin and hum and not hum.SeatPart then
			local t = joinTarget()
			if t then
				Quiz.QuickPlay:FireServer("join", t.id)
				task.wait(6)
			end
		end
		task.wait(1 + math.random())
	end
end)

local Economy
pcall(function()
	local module = RS:WaitForChild("Shared", 30):WaitForChild("Economy", 30)
	Economy = require(module)
	if setthreadidentity then setthreadidentity(8) end
end)

local retry = {}
local function claim(action, arg)
	local key = action .. tostring(arg)
	if (retry[key] or 0) > os.clock() then return end
	retry[key] = os.clock() + 60
	local ok, res = pcall(function() return EconomyRemotes.Action:InvokeServer(action, arg) end)
	S.lastClaim = key .. " " .. tostring(ok and type(res) == "table" and (res.ok or res.msg))
	if ok and type(res) == "table" and res.ok then notify("Claimed: " .. action:gsub("^Claim", "")) end
	task.wait(1 + math.random())
	return ok and res
end

local function claimGifts(now)
	local start = LP:GetAttribute("SessionStart")
	local claimed = LP:GetAttribute("GiftsClaimed") or ""
	if not start then return end
	for i, gift in ipairs(Economy.PlaytimeGifts) do
		if claimed:sub(i, i) ~= "1" and now >= start + gift.minutes * 60 + 2 then claim("ClaimGift", tostring(i)) end
	end
end

local function claimChallenges(day)
	local state = decode(LP:GetAttribute("Challenges") or "{}") or {}
	if state.Day ~= day then return end
	for _, c in ipairs(Economy.challengesFor(day)) do
		if not (state.Claimed or {})[c.id] and ((state.Progress or {})[c.stat] or 0) >= c.goal then claim("ClaimChallenge", c.id) end
	end
end

local index = {}
S.index = index
local function fetchIndex(mode)
	local ok, res = pcall(function() return Quiz.GetIndex:InvokeServer(mode) end)
	if not ok or type(res) ~= "table" or not res.tiers then return nil end
	local entry = { found = {}, count = 0, total = 0, claimed = res.claimed or {} }
	for _, tier in pairs(res.tiers) do
		entry.total += tier.total or 0
		for _, item in pairs(tier.found or {}) do
			entry.found[item.name] = true
			entry.count += 1
		end
	end
	index[mode] = entry
	return entry
end

local function claimIndex()
	local progress = decode(LP:GetAttribute("IndexProgress") or "{}") or {}
	for mode, p in pairs(progress) do
		local ready
		for _, reward in ipairs(Economy.IndexRewards) do
			if (p.t or 0) > 0 and (p.f or 0) * 100 >= reward.pct * p.t then ready = true end
		end
		if ready and (retry["index" .. mode] or 0) < os.clock() then
			retry["index" .. mode] = os.clock() + 120
			local entry = fetchIndex(mode)
			for _, reward in ipairs(entry and Economy.IndexRewards or {}) do
				if not entry.claimed[tostring(reward.pct)] and entry.count * 100 >= reward.pct * entry.total then
					claim("ClaimIndexReward", mode .. ":" .. reward.pct)
				end
			end
		end
	end
end

local function claimStep()
	if not Economy or not LP:GetAttribute("DataReady") then return end
	local now = workspace:GetServerTimeNow()
	local day = math.floor(now / 86400)
	if cfg.claimGifts then claimGifts(now) end
	if cfg.claimDaily and (LP:GetAttribute("DailyDay") or 0) ~= day then claim("ClaimDaily") end
	if cfg.claimChallenges then claimChallenges(day) end
	if cfg.claimIndex then claimIndex() end
	if cfg.autoSpin and not LP:GetAttribute("RandomItemsRestricted") then
		local free = now >= (LP:GetAttribute("SpinLast") or 0) + Economy.Spin.cooldown + 2
		if free or (LP:GetAttribute("SpinsExtra") or 0) > 0 then claim("Spin") end
	end
end
task.spawn(function()
	while alive() do
		local ok, err = pcall(claimStep)
		if not ok then S.lastError = err end
		task.wait(5)
	end
end)

Library = loadstring(game:HttpGet(REPO .. "lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function setCfg(key) return function(v) cfg[key] = v end end
local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function slider(sec, name, key, min, max)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = 0, Callback = setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local guessTab = win:Tab({ name = "Guess", icon = "lucide:eye" })
local sa = guessTab:Section({ name = "Show Answer", side = "left" })
toggle(sa, "Show Answer", "showAnswer")
toggle(sa, "Character Name Hint", "showHint")
sa:Label({ name = "Shows the anime during the question. If it isn't learned yet, you get the character's name. Drag the box to move it." })
local ag = guessTab:Section({ name = "Auto Guess", side = "left" })
toggle(ag, "Auto Guess", "autoGuess")
toggle(ag, "Guess by Elimination", "eliminate")
slider(ag, "Delay (Seconds)", "guessDelay", 1, 20)
slider(ag, "Random Extra (Seconds)", "guessRandom", 1, 10)
ag:Label({ name = "Only answers when it is sure, once per question. Elimination is for 4-option games: it picks the last option that isn't learned yet, which can sometimes be wrong." })
local le = guessTab:Section({ name = "Learner", side = "right" })
local learnLabel = le:Label({ name = "Loading answers" })
le:Label({ name = "The game only sends the answer when a round ends. The hub saves it from every table in your server, even while you sit in the lobby." })

local indexTab = win:Tab({ name = "Index", icon = "lucide:book" })
local ip = indexTab:Section({ name = "Progress", side = "left" })
local progressLabel = ip:Label({ name = "Pick a mode or press Refresh" })
local im = indexTab:Section({ name = "Missing", side = "right" })
local missingLabel = im:Label({ name = "Nothing loaded yet" })

local function showIndex()
	local mode = cfg.indexMode
	local entry = fetchIndex(mode)
	if not alive() or mode ~= cfg.indexMode then return end
	if not entry then progressLabel.set("Couldn't load the index. Try again.") return end
	progressLabel.set(mode .. ": " .. entry.count .. " / " .. entry.total .. " found")
	local sure, maybe = {}, {}
	for _, name in ipairs(names) do
		if not entry.found[name] then
			table.insert(db.modes[name] and db.modes[name][mode] and sure or maybe, name)
		end
	end
	missingLabel.set("Missing in this mode:\n" .. (#sure > 0 and table.concat(sure, "\n") or "None seen yet")
		.. "\n\nNot seen in this mode yet:\n" .. table.concat(maybe, "\n"))
end
ip:Dropdown({ name = "Mode", items = MODES, default = cfg.indexMode, Callback = function(v)
	cfg.indexMode = v
	if S.ready then task.spawn(showIndex) end
end })
ip:Button({ name = "Refresh", Callback = showIndex })

local autoTab = win:Tab({ name = "Auto", icon = "lucide:zap" })
local aj = autoTab:Section({ name = "Tables", side = "left" })
toggle(aj, "Auto Join", "autoJoin")
local joinModes = { "Any", "ALL" }
for _, mode in ipairs(MODES) do table.insert(joinModes, mode) end
aj:Dropdown({ name = "Join Mode", items = joinModes, default = cfg.joinMode, Callback = setCfg("joinMode") })
toggle(aj, "Auto Play Again", "autoAgain")
aj:Label({ name = "Auto Join sits you at a table that is waiting for players." })
local ac = autoTab:Section({ name = "Claim", side = "right" })
toggle(ac, "Auto Playtime Gifts", "claimGifts")
toggle(ac, "Auto Daily Reward", "claimDaily")
toggle(ac, "Auto Challenges", "claimChallenges")
toggle(ac, "Auto Index Rewards", "claimIndex")
toggle(ac, "Auto Free Spin", "autoSpin")

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI." })
S.ready = true

local function count(t)
	local n = 0
	for _ in pairs(t) do n += 1 end
	return n
end

function S.Unload()
	save()
	if G.EzeAG == S then G.EzeAG = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	gui:Destroy()
	pcall(function() Library:Unload() end)
end

task.spawn(function()
	while alive() do
		pcall(learnLabel.set, string.format("Anime: %d / %d\nImages: %d\nDescriptions: %d\nAuto guesses: %d (%d right)",
			count(db.modes), #names, count(db.img), count(db.desc), S.stats.guessed, S.stats.right))
		save()
		local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
		if ok and json ~= S.savedJson and writefile then
			S.savedJson = json
			pcall(writefile, CFG_FILE, json)
		end
		task.wait(2)
	end
end)
notify("Eze Hub loaded - RightControl to toggle")
