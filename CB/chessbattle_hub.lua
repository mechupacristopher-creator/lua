local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeCBToken = TOKEN
local prev = G.EzeCB and G.EzeCB.cfg
if G.EzeCB and G.EzeCB.Unload then pcall(G.EzeCB.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local REPO = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"
local CFG_FILE = "chessbattle_hub_cfg.json"
local httpRequest = request or http_request or (syn and syn.request)

local Handlers = RS:WaitForChild("ClientHandlers", 60)
local ChessFolder = RS:WaitForChild("Shared", 60):WaitForChild("Modules", 60):WaitForChild("Chess", 60)
local ChessHandler = Handlers:WaitForChild("ChessHandler", 60)
if G.EzeCBToken ~= TOKEN then return end

local function need(m) local ok, v = pcall(require, m) return ok and v or nil end
local CM = need(ChessFolder:WaitForChild("ChessMove", 30))
local Fen = need(ChessFolder:WaitForChild("ChessFen", 30))
local Review = need(ChessFolder:WaitForChild("ChessReview", 30))
local Notation = need(ChessFolder:WaitForChild("ChessNotation", 30))
local LiveGame = need(ChessHandler:WaitForChild("LiveGame", 30))
local Annotations = need(ChessHandler:WaitForChild("BoardAnnotations", 30))
local Badge = need(ChessHandler:WaitForChild("ReviewBadge", 30))
local Style = need(RS.Shared:WaitForChild("Data", 30):WaitForChild("ChessReviewStyle", 30))
local Network = need(Handlers:WaitForChild("ClientNetwork", 30):WaitForChild("ClientNetwork", 30))
if setthreadidentity then setthreadidentity(8) end
if G.EzeCBToken ~= TOKEN then return end

local cfg = {
	showBest = false, candidates = 3, showQuality = false, onlyMyTurn = true,
	pcStockfish = true, bridgePort = 8765, ponder = true, council = true, depth = 14, thinkTime = 3, cloud = true, chessdb = true, stockfish = true, gameEngine = false,
	autoPlay = false, delayMin = 1, delayMax = 3, accuracy = 100, lowTime = 20,
	book = true, bookWhite = 1, bookBlack = 1, autoRematch = false,
}

local function decode(text)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, text)
	return ok and type(data) == "table" and data or nil
end
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, text = pcall(readfile, CFG_FILE)
	prev = ok and decode(text) or nil
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end

local S = { conns = {}, cfg = cfg, marks = {}, quality = {}, log = {}, chosenBy = {}, status = "Waiting for a game" }
G.EzeCB = S
local function alive() return G.EzeCB == S end
local function conn(c) table.insert(S.conns, c) return c end
local track = { match = nil, ply = 0, fen = nil, playedFen = nil, history = {} }

local BOOK = {
	{ "Ruy Lopez", "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 d7d6 c2c3 e8g8" },
	{ "Italian Game", "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6 d2d3 d7d6 e1g1 e8g8 f1e1 a7a6" },
	{ "Queen's Gambit Declined", "d2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7 e2e3 e8g8 g1f3 h7h6 g5h4 b7b6" },
	{ "London System", "d2d4 d7d5 c1f4 g8f6 e2e3 e7e6 g1f3 c7c5 c2c3 b8c6 b1d2 f8d6 f4g3 e8g8" },
	{ "English Opening", "c2c4 e7e5 b1c3 g8f6 g1f3 b8c6 g2g3 d7d5 c4d5 f6d5 f1g2 d5b6 e1g1 f8e7" },
	{ "Catalan", "d2d4 g8f6 c2c4 e7e6 g2g3 d7d5 f1g2 f8e7 g1f3 e8g8 e1g1 d5c4 d1c2 a7a6" },
	{ "Sicilian Najdorf", "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6 c1e3 e7e5 d4b3 c8e6" },
	{ "Caro-Kann", "e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5 e4g3 f5g6 h2h4 h7h6 g1f3 b8d7" },
	{ "Berlin Defense", "e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4 d2d4 e4d6 b5c6 d7c6 d4e5 d6f5" },
	{ "French Defense", "e2e4 e7e6 d2d4 d7d5 b1c3 g8f6 c1g5 f8e7 e4e5 f6d7 g5e7 d8e7 f2f4 e8g8" },
	{ "Petrov Defense", "e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4 d2d4 d6d5 f1d3 b8c6 e1g1 f8e7" },
	{ "Nimzo-Indian", "d2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8 f1d3 d7d5 g1f3 c7c5 e1g1 d5c4" },
	{ "King's Indian", "d2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6 g1f3 e8g8 f1e2 e7e5 e1g1 b8c6" },
	{ "Slav Defense", "d2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4 a2a4 c8f5 e2e3 e7e6 f1c4 f8b4" },
	{ "Queen's Gambit Declined", "d2d4 d7d5 c2c4 e7e6 g1f3 g8f6 b1c3 f8e7 c1f4 e8g8 e2e3 c7c5 d4c5 e7c5" },
	{ "Symmetrical English", "c2c4 c7c5 g1f3 g8f6 b1c3 b8c6 g2g3 d7d5 c4d5 f6d5 f1g2 d5c7 e1g1 e7e5" },
	{ "Reti Opening", "g1f3 d7d5 g2g3 g8f6 f1g2 e7e6 e1g1 f8e7 d2d3 e8g8 b1d2 c7c5 e2e4 b8c6" },
	{ "Dutch Stonewall", "d2d4 e7e6 c2c4 f7f5 g2g3 g8f6 f1g2 d7d5 g1f3 c7c6 e1g1 f8d6 b2b3 d8e7" },
}
for _, b in ipairs(BOOK) do
	local moves = {}
	for m in b[2]:gmatch("%S+") do table.insert(moves, m) end
	b.moves = moves
end

local function findLive()
	local g = S.live
	if g and g.Replica and g._mount then return g end
	S.live = nil
	for _, v in ipairs(getgc(true)) do
		if type(v) == "table" and getmetatable(v) == LiveGame and rawget(v, "Replica") then
			S.live = v
			return v
		end
	end
end

local function legalMoves(pos)
	local list = {}
	local n = pos:GenerateLegalMoves(list)
	local out = {}
	for i = 1, n do out[i] = list[i] end
	return out
end

local function findMove(pos, uci)
	for _, m in ipairs(legalMoves(pos)) do
		if CM.ToUci(m) == uci then return m end
	end
end

local CASTLE = { e1h1 = "e1g1", e1a1 = "e1c1", e8h8 = "e8g8", e8a8 = "e8c8" }
local function fixCastle(pos, uci)
	local to = CASTLE[uci]
	if not to then return uci end
	local sq = CM.ParseUci(uci).From
	return CM.PieceType(pos.Board[sq] or 0) == CM.KING and to or uci
end

local function label(class)
	local st = Style and Style.Classifications and Style.Classifications[class]
	return st and st.Label or tostring(class)
end

local function sanOf(pos, uci)
	local m = findMove(pos, uci)
	local ok, san = pcall(Notation.ToSan, pos, m)
	return ok and san or uci
end

local function getJson(url)
	if not httpRequest then return nil end
	local ok, r = pcall(httpRequest, { Url = url, Method = "GET" })
	if not ok or not r then return nil end
	if r.StatusCode ~= 200 then return nil, r.StatusCode end
	return decode(r.Body)
end

local engineResults = {}
local engineId = 1900000000 + math.random(1, 50000000)
local netHandlers = Network and debug.getupvalue(Network.BindEvent, 1)
local oldAnalysis = netHandlers and netHandlers.Chess_AnalysisResult
if oldAnalysis then
	netHandlers.Chess_AnalysisResult = function(r, ...)
		if type(r) == "table" and engineResults[r.RequestId] then
			local box = engineResults[r.RequestId]
			if not r.Error and r.Line and r.Line[1] and (r.Depth or 0) >= (box.depth or 0) then
				box.depth, box.line, box.score, box.mate = r.Depth, r.Line, r.Score, r.Mate
			end
			if r.IsFinal or r.Error then box.done = true end
			return
		end
		return oldAnalysis(r, ...)
	end
end

local function gameEngine(fen)
	if not oldAnalysis then return nil end
	engineId += 1
	local id = engineId
	local box = {}
	engineResults[id] = box
	Network:FireServerEvent("Chess_Analyze", id, fen)
	local t = os.clock()
	while not box.done and os.clock() - t < 4 do task.wait(0.1) end
	if not box.done then pcall(function() Network:FireServerEvent("Chess_AnalyzeCancel", id) end) end
	engineResults[id] = nil
	if not box.line then return nil end
	return { src = "Game Engine", depth = box.depth, lines = { { uci = box.line[1], cp = box.score, mate = box.mate, pv = table.concat(box.line, " ") } } }
end

local VAL = { 100, 320, 330, 500, 900, 0 }
local SQUARES, CENTER = {}, {}
for r = 0, 7 do
	for f = 0, 7 do
		local sq = r * 16 + f
		table.insert(SQUARES, sq)
		CENTER[sq] = 7 - (math.abs(f - 3.5) + math.abs(r - 3.5))
	end
end
local MATE = 100000

local function evaluate(pos)
	local board = pos.Board
	local score, material = 0, 0
	local wk, bk
	for i = 1, 64 do
		local sq = SQUARES[i]
		local p = board[sq]
		if p and p ~= 0 then
			local t = p % 8
			local black = p >= 8
			local rank = sq // 16
			local rel = black and 7 - rank or rank
			local c = CENTER[sq]
			local v = VAL[t]
			if t == 1 then
				v += rel * rel * 2 + (c >= 5 and 12 or 0)
			elseif t == 2 then
				v += c * 8 - 20
			elseif t == 3 then
				v += c * 4
			elseif t == 4 then
				v += rel == 6 and 20 or 0
			elseif t == 5 then
				v += c * 2
			elseif black then
				bk = sq
			else
				wk = sq
			end
			if t > 1 and t < 6 then material += VAL[t] end
			score += black and -v or v
		end
	end
	local endgame = material < 2600
	for _, k in ipairs({ { wk, 1, 0 }, { bk, -1, 7 } }) do
		local sq = k[1]
		if sq then
			local c = CENTER[sq]
			local home = sq // 16 == k[3]
			score += k[2] * (endgame and c * 10 or (-c * 8 + (home and 15 or 0)))
		end
	end
	return pos.SideToMove == CM.WHITE and score or -score
end

local function newSearch(fen, budget, history)
	local pos = Fen.Parse(fen)
	local tt, path = {}, {}
	for k, n in pairs(history or {}) do path[k] = n end
	local nodes, aborted = 0, false
	local deadline, slice = os.clock() + budget, os.clock()

	local function tick()
		nodes += 1
		if nodes % 256 == 0 then
			local now = os.clock()
			if now > deadline then aborted = true end
			if now - slice > 0.01 then
				task.wait()
				slice = os.clock()
			end
		end
	end

	local function order(moves, ttMove)
		local board = pos.Board
		local score = {}
		for _, m in ipairs(moves) do
			local s = 0
			if m == ttMove then
				s = 1e7
			else
				local victim = board[bit32.extract(m, 7, 7)]
				if victim and victim ~= 0 then
					s = 10000 + VAL[victim % 8] * 10 - VAL[(board[bit32.band(m, 127)] or 1) % 8] // 10
				end
				if CM.Promotion(m) > 0 then s += 9000 end
			end
			score[m] = s
		end
		table.sort(moves, function(a, b) return score[a] > score[b] end)
	end

	local function quiesce(alpha, beta)
		tick()
		if aborted then return 0 end
		local stand = evaluate(pos)
		if stand >= beta then return beta end
		if stand > alpha then alpha = stand end
		local moves = {}
		pos:GenerateSearchCaptures(moves)
		order(moves)
		for _, m in ipairs(moves) do
			pos:MakeMove(m)
			if pos:WasLastMoveIllegal() then
				pos:UnmakeMove()
			else
				local s = -quiesce(-beta, -alpha)
				pos:UnmakeMove()
				if aborted then return 0 end
				if s >= beta then return beta end
				if s > alpha then alpha = s end
			end
		end
		return alpha
	end

	local function negamax(depth, alpha, beta, ply)
		tick()
		if aborted then return 0 end
		local key = pos:GetKey()
		if ply > 0 and ((path[key] or 0) > 0 or pos.Halfmove >= 100) then return 0 end
		local inCheck = pos:IsInCheck()
		if inCheck then depth += 1 end
		if depth <= 0 then return quiesce(alpha, beta) end
		local entry = tt[key]
		if entry and ply > 0 and entry.depth >= depth then
			if entry.flag == 0 or (entry.flag == 1 and entry.score >= beta) or (entry.flag == 2 and entry.score <= alpha) then
				return entry.score
			end
		end
		local moves = {}
		pos:GenerateSearchMoves(moves, false)
		order(moves, entry and entry.move)
		local legal, bestScore, bestMove, start = 0, -MATE * 2, nil, alpha
		path[key] = (path[key] or 0) + 1
		for _, m in ipairs(moves) do
			pos:MakeMove(m)
			if pos:WasLastMoveIllegal() then
				pos:UnmakeMove()
			else
				legal += 1
				local s = -negamax(depth - 1, -beta, -alpha, ply + 1)
				pos:UnmakeMove()
				if aborted then
					path[key] -= 1
					return 0
				end
				if s > bestScore then bestScore, bestMove = s, m end
				if s > alpha then alpha = s end
				if alpha >= beta then break end
			end
		end
		path[key] -= 1
		if legal == 0 then return inCheck and -(MATE - ply) or 0 end
		tt[key] = { depth = depth, score = bestScore, move = bestMove, flag = bestScore >= beta and 1 or (bestScore <= start and 2 or 0) }
		return bestScore
	end

	local function toLine(m, s)
		local sign = pos.SideToMove == CM.WHITE and 1 or -1
		local line = { uci = CM.ToUci(m) }
		if math.abs(s) > MATE - 200 then
			line.mate = sign * (s > 0 and 1 or -1) * math.max(1, math.ceil((MATE - math.abs(s)) / 2))
		else
			line.cp = sign * s
		end
		return line
	end

	local self = {}
	function self.best()
		local started = os.clock()
		local bestMove, bestScore, done
		for d = 1, 40 do
			local s = negamax(d, -MATE * 2, MATE * 2, 0)
			if aborted then break end
			local e = tt[pos:GetKey()]
			if e and e.move then bestMove, bestScore, done = e.move, s, d end
			if math.abs(s) > MATE - 200 or os.clock() - started > budget * 0.45 then break end
		end
		if not bestMove then return nil end
		return { src = "Local Engine", depth = done, lines = { toLine(bestMove, bestScore) } }
	end
	function self.score(uci, depth)
		local m
		for _, mv in ipairs(legalMoves(pos)) do
			if CM.ToUci(mv) == uci then m = mv break end
		end
		if not m then return nil end
		aborted, deadline = false, os.clock() + budget
		pos:MakeMove(m)
		local s = -negamax(depth, -MATE * 2, MATE * 2, 1)
		pos:UnmakeMove()
		if aborted then return nil end
		return toLine(m, s)
	end
	return self
end

local remote, localCache, pending, cloudWait, sfBlocked, sfBusy, pcDown = {}, {}, {}, 0, 0, false, 0
local deepest = {}

local function depthOf(res)
	return tonumber(res and res.depth) or (res and res.src == "ChessDB" and 30) or 0
end

local function mateFromDb(s, sign)
	if math.abs(s) < 20000 then return nil, s * sign end
	return sign * (s > 0 and 1 or -1) * math.max(1, math.ceil((30000 - math.abs(s)) / 2)), nil
end

local sources = {}

function sources.cloud(fen, multi, pos)
	if not cfg.cloud or os.clock() < cloudWait then return nil end
	local data, code = getJson("https://lichess.org/api/cloud-eval?multiPv=" .. multi .. "&fen=" .. HttpService:UrlEncode(fen))
	if code == 429 then cloudWait = os.clock() + 60 end
	if not (data and data.pvs and #data.pvs > 0) then return nil end
	local res = { src = "Lichess Cloud", depth = data.depth, lines = {} }
	for _, pv in ipairs(data.pvs) do
		local first = pv.moves and pv.moves:match("^%S+")
		if first then table.insert(res.lines, { uci = fixCastle(pos, first), cp = pv.cp, mate = pv.mate, pv = pv.moves }) end
	end
	return #res.lines > 0 and res or nil
end

function sources.pc(fen, multi, pos, budget, moves)
	if not cfg.pcStockfish or os.clock() < pcDown then return nil end
	local url = "http://127.0.0.1:" .. cfg.bridgePort .. "/analyze?multipv=" .. multi .. "&movetime=" .. math.floor(budget * 1000)
		.. (moves and ("&moves=" .. table.concat(moves, ",")) or "") .. "&fen=" .. HttpService:UrlEncode(fen)
	local data = getJson(url)
	if not data and S.pcOnline then
		task.wait(0.5)
		data = getJson(url)
	end
	if data and type(data.lines) == "table" and #data.lines > 0 then
		S.pcOnline = true
		return { src = "Stockfish (PC)", depth = data.depth, lines = data.lines }
	end
	if not data then
		S.pcOnline = false
		pcDown = os.clock() + 5
	end
end

function sources.chessdb(fen, multi, pos)
	if not cfg.chessdb then return nil end
	local data = getJson("https://www.chessdb.cn/cdb.php?action=queryall&json=1&board=" .. HttpService:UrlEncode(fen))
	if not (data and data.status == "ok" and type(data.moves) == "table" and #data.moves > 0) then return nil end
	local sign = pos.SideToMove == CM.WHITE and 1 or -1
	table.sort(data.moves, function(a, b) return (tonumber(a.score) or -99999) > (tonumber(b.score) or -99999) end)
	local res = { src = "ChessDB", depth = "db", lines = {} }
	for i = 1, math.min(#data.moves, 8) do
		local m = data.moves[i]
		local sc = tonumber(m.score)
		if sc and m.uci then
			local mate, cp = mateFromDb(sc, sign)
			table.insert(res.lines, { uci = fixCastle(pos, m.uci), cp = cp, mate = mate, pv = m.uci })
		end
	end
	return #res.lines > 0 and res or nil
end

function sources.online(fen)
	if not cfg.stockfish or os.clock() < sfBlocked or sfBusy then return nil end
	sfBusy = true
	local data, code = getJson("https://stockfish.online/api/s/v2.php?depth=" .. math.clamp(cfg.depth, 1, 15) .. "&fen=" .. HttpService:UrlEncode(fen))
	sfBusy = false
	if code == 429 then sfBlocked = os.clock() + 20 end
	local best = data and data.success and tostring(data.bestmove or ""):match("bestmove (%S+)")
	if not best or best == "(none)" then return nil end
	return { src = "Stockfish Online", depth = cfg.depth, lines = { { uci = best, cp = tonumber(data.evaluation) and math.floor(tonumber(data.evaluation) * 100 + 0.5), mate = tonumber(data.mate), pv = data.continuation } } }
end

function sources.game(fen)
	if cfg.gameEngine then return gameEngine(fen) end
end

function sources.luau(fen, multi, pos, budget)
	local ok, r = pcall(function() return newSearch(fen, budget, track.history).best() end)
	if not ok then S.lastError = r end
	return ok and r or nil
end

local function remoteAnalyze(fen, multi, pos, budget)
	return sources.cloud(fen, multi, pos) or sources.pc(fen, multi, pos, budget) or sources.chessdb(fen, multi, pos)
		or sources.online(fen) or sources.game(fen)
end

local function valid(res, pos)
	if not res then return nil end
	for _, l in ipairs(res.lines) do
		if not findMove(pos, l.uci) then return nil end
	end
	return res
end

local function council(fen, multi, pos, budget)
	local order = { "pc", "cloud", "chessdb", "online", "game", "luau" }
	local got, running, pcDone = {}, 0, false
	for _, name in ipairs(order) do
		running += 1
		task.spawn(function()
			local ok, r = pcall(sources[name], fen, math.max(multi, 2), pos, budget * (name == "luau" and 0.5 or 0.6))
			got[name] = ok and valid(r, pos) or nil
			running -= 1
			if name == "pc" then pcDone = true end
		end)
	end
	local start = os.clock()
	while running > 0 do
		local t = os.clock() - start
		if t > budget + 1 or (pcDone and t > budget * 0.6 + 0.4) then break end
		task.wait(0.05)
	end
	local picks, union, seen = {}, {}, {}
	local function add(uci)
		if uci and not seen[uci] and #union < 16 then
			seen[uci] = true
			table.insert(union, uci)
		end
	end
	for _, name in ipairs(order) do
		local r = got[name]
		if r then
			table.insert(picks, { src = r.src, uci = r.lines[1].uci })
			for i = 1, name == "pc" and #r.lines or 1 do add(r.lines[i].uci) end
		end
	end
	if #picks == 0 then return nil end
	local first, outside = got.pc, false
	if first then
		local own = {}
		for _, l in ipairs(first.lines) do own[l.uci] = true end
		for _, uci in ipairs(union) do
			if not own[uci] then outside = true end
		end
	end
	local verdict = first and not outside and first
		or valid(sources.pc(fen, math.min(#union, 8), pos, math.max(0.5, budget * 0.5), union), pos)
	if not verdict then
		for _, name in ipairs(order) do
			local r = got[name]
			if r and (not verdict or depthOf(r) > depthOf(verdict)) then verdict = r end
		end
	end
	local top, votes, list = verdict.lines[1].uci, 0, {}
	for _, p in ipairs(picks) do
		if p.uci == top then votes += 1 end
		table.insert(list, p.src .. " " .. sanOf(pos, p.uci))
	end
	S.council = string.format("%d of %d engines picked %s. %s", votes, #picks, sanOf(pos, top), table.concat(list, ", "))
	return { src = "Council " .. votes .. "/" .. #picks, depth = verdict.depth, lines = verdict.lines }
end

local function analyze(fen, multi, budget, full)
	full = full and cfg.council or false
	local key = fen .. "|" .. multi .. "|" .. budget .. (full and "|c" or "")
	local lkey = fen .. "|" .. budget
	if remote[key] then return remote[key] end
	if not full and localCache[lkey] then return localCache[lkey] end
	if pending[key] then
		while pending[key] do task.wait(0.05) end
		return remote[key] or localCache[lkey]
	end
	pending[key] = true
	local pos = Fen.Parse(fen)
	local res = valid(full and council(fen, multi, pos, budget) or remoteAnalyze(fen, multi, pos, budget), pos)
	if res then
		remote[key] = res
		if depthOf(res) >= depthOf(deepest[fen]) then deepest[fen] = res end
	else
		res = valid(sources.luau(fen, multi, pos, budget), pos)
		localCache[lkey] = res
	end
	pending[key] = nil
	return res
end

local function est(line) return { Score = line.cp or 0, Mate = line.mate } end
local function moverScore(line, side) return Review.ScoreFor(est(line), side) end

local function classify(pos, best, line, count)
	local side = pos.SideToMove
	local winBest = Review.WinPercent(moverScore(best, side))
	local win = Review.WinPercent(moverScore(line, side))
	local loss = math.max(0, winBest - win)
	local m = findMove(pos, line.uci)
	local sac = m and select(2, pcall(Review.IsSacrifice, pos, m)) == true
	if line == best then
		if sac and win >= 50 and winBest < 97 then return "Brilliant" end
		if count == 1 and winBest > 15 and winBest < 90 then return "Great" end
		return "Best"
	end
	if loss < 3 then return "Excellent" end
	if loss < 5 then return "Good" end
	if loss < 11 then return "Inaccuracy" end
	if loss < 20 then return "Mistake" end
	return "Blunder"
end

local function candidates(fen, want, budget)
	local pos = Fen.Parse(fen)
	local res = analyze(fen, want, budget, true)
	if not res then return nil end
	local side = pos.SideToMove
	local lines, seen = {}, {}
	for _, l in ipairs(res.lines) do
		table.insert(lines, { uci = l.uci, cp = l.cp, mate = l.mate, pv = l.pv })
		seen[l.uci] = true
	end
	if #lines < want then
		local extra = {}
		for _, m in ipairs(legalMoves(pos)) do
			local uci = CM.ToUci(m)
			if not seen[uci] then
				local score = math.random()
				local victim = pos.Board[bit32.extract(m, 7, 7)]
				if victim and victim ~= 0 then score += 10 + victim % 8 end
				if CM.Promotion(m) > 0 then score += 20 end
				local okc, chk = pcall(pos.GivesCheck, pos, m)
				if okc and chk then score += 8 end
				table.insert(extra, { uci = uci, score = score })
			end
		end
		table.sort(extra, function(a, b) return a.score > b.score end)
		local search = newSearch(fen, math.min(1.5, budget), track.history)
		local ref = search.score(lines[1].uci, 2)
		if ref then
			local refScore = moverScore(ref, side)
			local baseScore = moverScore(lines[1], side)
			local sign = side == CM.WHITE and 1 or -1
			for i = 1, math.min(want - #lines, #extra) do
				local l = search.score(extra[i].uci, 2)
				if l then
					local s = moverScore(l, side)
					local line = { uci = extra[i].uci, pv = extra[i].uci }
					if l.mate and l.mate * sign < 0 then
						line.mate = l.mate
					else
						line.cp = sign * (baseScore - math.max(0, refScore - s))
					end
					table.insert(lines, line)
				end
			end
		end
	end
	table.sort(lines, function(a, b) return moverScore(a, side) > moverScore(b, side) end)
	local best = lines[1]
	local close = 0
	for _, l in ipairs(lines) do
		if Review.WinPercent(moverScore(best, side)) - Review.WinPercent(moverScore(l, side)) < 10 then close += 1 end
	end
	for _, l in ipairs(lines) do l.class = classify(pos, best, l, #lines > 1 and close or 2) end
	return { src = res.src, depth = res.depth, best = best, lines = lines, pos = pos, fen = fen }
end
S.candidates = candidates

local drawArrow
if Annotations then
	for i = 1, 4 do
		local ok, v = pcall(debug.getupvalue, Annotations.SetEngineArrow, i)
		if ok and type(v) == "function" then drawArrow = v end
	end
end

local function clearMarks()
	for _, f in ipairs(S.marks) do pcall(function() f:Destroy() end) end
	table.clear(S.marks)
	S.markFen = nil
end

local function classColor(class)
	local c = Style.Classifications[class]
	return c and c.Color or Color3.new(1, 1, 1)
end

local function badgeAt(board, sq, class)
	local tpl = board._moveBadge
	if not tpl then return end
	local b = tpl:Clone()
	b.Name = "EzeMark"
	b.Visible = true
	b.Size = board._moveBadgeSize
	b.Position = board:_getSquarePosition(sq) + UDim2.fromScale(0.135, -0.01)
	Badge.Apply(b, class)
	b.Parent = tpl.Parent
	table.insert(S.marks, b)
	return b
end

local function drawMarks(g, info)
	clearMarks()
	local board = g._mount and g._mount.Board
	if not board then return end
	local layers = board.Annotations and board.Annotations._layers
	for i = #info.lines, 1, -1 do
		local l = info.lines[i]
		if i <= cfg.candidates then
			local mv = CM.ParseUci(l.uci)
			if mv then
				if drawArrow and layers then
					local ok, frames = pcall(drawArrow, layers, layers.EngineArrows, classColor(l.class), mv.From, mv.To)
					if ok and type(frames) == "table" then
						for _, f in ipairs(frames) do
							if i > 1 and f:IsA("GuiObject") then f.BackgroundTransparency = math.max(f.BackgroundTransparency, 0.35) end
							table.insert(S.marks, f)
						end
					end
				end
				badgeAt(board, mv.To, l.class)
			end
		end
	end
	S.markFen = info.fen
	S.markBottom = board._bottomColor
end

local function fmtScore(line, pos)
	if not line then return "?" end
	if line.mate then return (line.mate > 0 and "+M" or "-M") .. math.abs(line.mate) end
	return string.format("%+.2f", (line.cp or 0) / 100)
end

local function bookMove(g)
	if not cfg.book then return nil end
	local R = g.Replica
	if R.StartFen ~= Fen.START or #R.Moves >= 16 then return nil end
	local hist = {}
	for i, m in ipairs(R.Moves) do hist[i] = m.Uci end
	local key = R.PlayerColor == CM.WHITE and "bookWhite" or "bookBlack"
	local start = cfg[key]
	for k = 0, #BOOK - 1 do
		local idx = (start + k - 1) % #BOOK + 1
		local line = BOOK[idx].moves
		local nextMove = line[#hist + 1]
		if nextMove then
			local match = true
			for i, u in ipairs(hist) do
				if line[i] ~= u then match = false break end
			end
			if match then
				if k > 0 and #hist <= 1 then cfg[key] = idx end
				return nextMove, BOOK[idx][1]
			end
		end
	end
end

local function myClock(g)
	local c = g.Replica.Clock
	if type(c) ~= "table" then return nil end
	local color = g.Replica.PlayerColor == CM.WHITE and "White" or "Black"
	local mine = c[color .. "Remaining"]
	if type(mine) ~= "number" or mine > 1e6 then return nil end
	if c.RunningColor == color and type(c.TurnStartedAt) == "number" then
		mine -= math.max(0, workspace:GetServerTimeNow() - c.TurnStartedAt)
	end
	return mine
end

local function thinkFor(g)
	local left = myClock(g)
	if not left then return cfg.thinkTime end
	return math.floor(math.clamp(left / 30, 0.3, cfg.thinkTime) * 10 + 0.5) / 10
end

local function pickMove(info)
	local best = info.best
	if best.class == "Brilliant" or cfg.accuracy >= 100 or math.random(1, 100) <= cfg.accuracy then return best end
	local side = info.pos.SideToMove
	local winBest = Review.WinPercent(moverScore(best, side))
	local ok = {}
	for _, l in ipairs(info.lines) do
		if l ~= best and winBest - Review.WinPercent(moverScore(l, side)) < 6 then table.insert(ok, l) end
	end
	return #ok > 0 and ok[math.random(1, #ok)] or best
end

local function playUci(g, uci)
	local mv = CM.ParseUci(uci)
	if not mv then return false end
	g:_onBoardMove(mv.From, mv.To, mv.Promotion or 0)
	return true
end

local Library
local function notify(text)
	if Library then pcall(function() Library:create_notification({ name = text, duration = 4 }) end) end
end

local function recordQuality(g, ply)
	local R = g.Replica
	local move = R.Moves[ply]
	local before, after = R:GetPosition(ply - 1), R:GetPosition(ply)
	if not (move and before and after) then return end
	local matchId = R.MatchId
	local fenBefore, fenAfter = Fen.Serialize(before), Fen.Serialize(after)
	local a = deepest[fenBefore] or analyze(fenBefore, 1, 0.6)
	local afterCheckmate = after:IsInCheck() and not after:HasLegalMove({})
	local b = not afterCheckmate and after:HasLegalMove({}) and (deepest[fenAfter] or analyze(fenAfter, 1, 0.6)) or nil
	if not a or R.MatchId ~= matchId then return end
	local side = before.SideToMove
	local bestLine = a.lines[1]
	local beforeEst = est(bestLine)
	local afterEst = b and est(b.lines[1]) or { Score = afterCheckmate and (side == CM.WHITE and 100000 or -100000) or 0 }
	local m = findMove(before, move.Uci)
	local winBefore = Review.WinPercent(Review.ScoreFor(beforeEst, side))
	local winAfter = afterCheckmate and 100 or Review.WinPercent(Review.ScoreFor(afterEst, side))
	local okS, sac = pcall(Review.IsSacrifice, before, m)
	local inBook = false
	if R.StartFen == Fen.START and ply <= 14 then
		for _, bk in ipairs(BOOK) do
			local match = true
			for i = 1, ply do
				if bk.moves[i] ~= (R.Moves[i] and R.Moves[i].Uci) then match = false break end
			end
			if match then inBook = true break end
		end
	end
	local okC, class = pcall(Review.Classify, {
		LegalMoveCount = before:GenerateLegalMoves({}),
		IsBook = inBook,
		IsBestMove = bestLine.uci == move.Uci,
		WinBefore = winBefore,
		WinAfter = winAfter,
		OpponentLoss = 0,
		MateBefore = Review.MateFor(beforeEst, side),
		MateAfter = b and Review.MateFor(afterEst, side) or nil,
		IsSacrifice = okS and sac == true,
		CandidateCount = 2,
		IsRecapture = false,
		IsCheckmate = afterCheckmate,
	})
	if not okC then return end
	local mine = side == R.PlayerColor
	S.quality[ply] = { class = class, to = CM.ParseUci(move.Uci).To, mine = mine, san = move.San or move.Uci, acc = Review.MoveAccuracy(winBefore, winAfter) }
	local via = mine and S.chosenBy[fenBefore]
	table.insert(S.log, 1, (mine and "You" or "Opponent") .. ": " .. tostring(move.San or move.Uci) .. " - " .. label(class)
		.. (class ~= "Best" and class ~= "Book" and class ~= "Forced" and bestLine.uci ~= move.Uci and (" (best " .. sanOf(before, bestLine.uci) .. ")") or "")
		.. (via and (" [" .. via .. "]") or ""))
	while #S.log > 8 do table.remove(S.log) end
end


local function onNewMatch(g)
	local R = g.Replica
	track.match, track.ply, track.fen, track.playedFen = R.MatchId, #R.Moves, nil, nil
	table.clear(S.quality)
	table.clear(S.log)
	clearMarks()
	local key = R.PlayerColor == CM.WHITE and "bookWhite" or "bookBlack"
	if #R.Moves < 2 then cfg[key] = cfg[key] % #BOOK + 1 end
	S.opening = nil
end

local function step()
	local g = findLive()
	if not g then S.status = "Game modules not found yet" return end
	local R = g.Replica
	if not R:HasMatch() then
		if track.match then
			track.match = nil
			clearMarks()
		end
		S.status = "Waiting for a game"
		return
	end
	if R.MatchId ~= track.match then onNewMatch(g) end
	local board = g._mount and g._mount.Board

	if cfg.showQuality then
		for p = track.ply + 1, #R.Moves do
			task.spawn(recordQuality, g, p)
		end
		local q = S.quality[#R.Moves]
		if board and q and g._viewPly == nil and board._moveBadgeSquare ~= q.to then
			pcall(board.SetMoveBadge, board, q.to, q.class)
			pcall(board.PlayMoveBadge, board, q.class == "Brilliant" or q.class == "Great")
		end
	end
	track.ply = #R.Moves

	local active = R:IsActive()
	local pos = R:GetPosition()
	local fen = Fen.Serialize(pos)
	local myTurn = active and R:IsPlayerTurn() and not g._isSpectating
	local wantView = cfg.showBest and active and (myTurn or g._isSpectating or not cfg.onlyMyTurn) and g._viewPly == nil
	if not wantView or (S.markFen and S.markFen ~= fen) or (board and S.markBottom ~= board._bottomColor) then clearMarks() end

	if not active then
		S.status = "Game over"
		return
	end
	if cfg.ponder and active and not myTurn and not g._isSpectating and (cfg.autoPlay or cfg.showBest) and track.ponderFen ~= fen then
		track.ponderFen = fen
		task.spawn(analyze, fen, 1, thinkFor(g))
	end
	if track.fen == fen or not (wantView or (cfg.autoPlay and myTurn)) then return end
	track.fen = fen
	local history = {}
	for i = 1, #R.Positions - 1 do
		local ok, k = pcall(R.Positions[i].GetKey, R.Positions[i])
		if ok then history[k] = (history[k] or 0) + 1 end
	end
	track.history = history
	local started = os.clock()
	task.spawn(function()
		local bookUci, bookName
		if myTurn and cfg.book then bookUci, bookName = bookMove(g) end
		if bookUci and not findMove(pos, bookUci) then bookUci = nil end
		local info
		if not bookUci or cfg.showBest then
			local want = math.max(cfg.showBest and cfg.candidates or 1, cfg.accuracy < 100 and 3 or 1)
			info = candidates(fen, want, thinkFor(g))
		end
		if not alive() or track.fen ~= fen then return end
		if bookName then S.opening = bookName end
		if info then
			local cls = info.best.class
			local flair = cls == "Brilliant" and "!!" or cls == "Great" and "!" or ""
			S.status = string.format("%s depth %s: %s%s %s", info.src, tostring(info.depth), sanOf(pos, info.best.uci), flair, fmtScore(info.best, pos))
			if myTurn and flair ~= "" and S.alertFen ~= fen then
				S.alertFen = fen
				notify(label(cls) .. " move available: " .. sanOf(pos, info.best.uci) .. flair)
			end
			if wantView and cfg.showBest then drawMarks(g, info) end
		elseif bookUci then
			S.status = "Book: " .. tostring(bookName) .. " - " .. sanOf(pos, bookUci)
		else
			S.status = "No engine answer yet, trying again. If this stays, turn on Game Engine Fallback."
			task.wait(1.5)
			if track.fen == fen then track.fen = nil end
			return
		end
		if not (cfg.autoPlay and myTurn) or track.playedFen == fen then return end
		local genius = info and info.best.class == "Brilliant"
		local uci = genius and info.best.uci or bookUci or (info and pickMove(info).uci)
		if not uci then return end
		local wait = cfg.delayMin + math.random() * math.max(0, cfg.delayMax - cfg.delayMin)
		local left = myClock(g)
		if left and left < cfg.lowTime then wait = math.min(wait, 0.2) end
		if left then wait = math.min(wait, math.max(0.1, left / 40)) end
		wait -= os.clock() - started
		if wait > 0 then task.wait(wait) end
		if not alive() or not cfg.autoPlay or track.fen ~= fen then return end
		if not (R:IsActive() and R:IsPlayerTurn() and g:_canMoveNow() and Fen.Serialize(R:GetPosition()) == fen) then return end
		track.playedFen = fen
		S.chosenBy[fen] = (not genius and bookUci) and "Book" or (info.src .. " " .. tostring(info.depth))
		playUci(g, uci)
	end)
end

task.spawn(function()
	while alive() do
		local ok, err = pcall(step)
		if not ok then S.lastError = err end
		task.wait(0.1)
	end
end)

task.spawn(function()
	local hooked
	while alive() do
		local g = findLive()
		if g and g ~= hooked and g.MatchEnded then
			hooked = g
			conn(g.MatchEnded:Connect(function()
				if not cfg.autoRematch then return end
				task.wait(3 + math.random() * 2)
				if alive() and cfg.autoRematch and not g.Replica:IsActive() then pcall(g._rematch, g) end
			end))
		end
		task.wait(2)
	end
end)

Library = loadstring(game:HttpGet(REPO .. "lib/eze_ui.lua"))()
if not alive() then pcall(function() Library:Unload() end) return end
S.lib = Library

local function saveCfg()
	local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
	if ok and json ~= S.savedJson and writefile then
		S.savedJson = json
		pcall(writefile, CFG_FILE, json)
	end
end
local function setCfg(key) return function(v) cfg[key] = v track.fen = nil saveCfg() end end
local function toggle(sec, name, key)
	return sec:Toggle({ name = name, default = cfg[key], Callback = setCfg(key) })
end
local function slider(sec, name, key, min, max)
	return sec:Slider({ name = name, min = min, max = max, default = cfg[key], decimals = 0, Callback = setCfg(key) })
end

local win = Library:window({ name = "Eze Hub" })

local engineTab = win:Tab({ name = "Engine", icon = "lucide:brain" })
local se = engineTab:Section({ name = "Best Moves", side = "left" })
toggle(se, "Show Best Moves", "showBest")
slider(se, "Moves Shown", "candidates", 1, 5)
toggle(se, "Only On My Turn", "onlyMyTurn")
se:Label({ name = "Draws arrows for the top moves with the game's own quality badges. The star is the best move, !! is Genius and ! is Skilled." })
local sk = engineTab:Section({ name = "Thinking", side = "right" })
toggle(sk, "Engine Council", "council")
toggle(sk, "Stockfish On This PC", "pcStockfish")
toggle(sk, "Lichess Cloud (Depth 30+)", "cloud")
toggle(sk, "ChessDB (Every Move Scored)", "chessdb")
toggle(sk, "Stockfish Online", "stockfish")
slider(sk, "Stockfish Depth", "depth", 8, 15)
toggle(sk, "Game Engine Fallback", "gameEngine")
slider(sk, "Think Time (Seconds)", "thinkTime", 1, 15)
toggle(sk, "Think On Opponent's Turn", "ponder")
sk:Label({ name = "Order: Lichess cloud for known positions, then Stockfish on this PC (start stockfish_bridge.bat first), then ChessDB, then Stockfish Online (only a few requests a minute), then the game's engine if you turn it on, then the built-in engine, which always answers. The game's engine runs on their server, so they can see you asked. Think Time is the most it thinks per move; on a clock it uses about a thirtieth of your time left. Fewer Moves Shown makes Stockfish a little stronger, since it splits its time between the lines it shows." })
local statusLabel = sk:Label({ name = "Waiting for a game" })
local councilLabel = sk:Label({ name = "Engine Council: every engine above thinks at the same time, then Stockfish on this PC checks all their picks side by side and the best one wins." })

local playTab = win:Tab({ name = "Auto Play", icon = "lucide:zap" })
local ap = playTab:Section({ name = "Auto Play", side = "left" })
toggle(ap, "Auto Play", "autoPlay")
slider(ap, "Min Delay (Seconds)", "delayMin", 0, 15)
slider(ap, "Max Delay (Seconds)", "delayMax", 0, 30)
slider(ap, "Accuracy %", "accuracy", 50, 100)
slider(ap, "Low Time (Seconds)", "lowTime", 0, 60)
ap:Label({ name = "Plays through the board like a click. Below 100% accuracy it sometimes picks a move that is almost as good, so you don't play like an engine every move. Genius (!!) moves are always played, whatever the accuracy. Under Low Time left on your clock it moves right away." })
local bk = playTab:Section({ name = "Openings", side = "right" })
toggle(bk, "Opening Book", "book")
toggle(bk, "Auto Rematch", "autoRematch")
local openingLabel = bk:Label({ name = "Rotates through " .. #BOOK .. " strong openings, a new one every game." })

local reviewTab = win:Tab({ name = "Review", icon = "lucide:star" })
local rv = reviewTab:Section({ name = "Move Quality", side = "left" })
toggle(rv, "Rate Every Move", "showQuality")
rv:Label({ name = "Rates each move with the game's review rules (Brilliant, Great, Best, Excellent, Good, Book, Inaccuracy, Mistake, Miss, Blunder) and shows the badge on the board." })
local rl = reviewTab:Section({ name = "This Game", side = "right" })
local logLabel = rl:Label({ name = "No moves yet" })

local miscTab = win:Tab({ name = "Misc", icon = "lucide:settings" })
local hub = miscTab:Section({ name = "Hub", side = "left" })
hub:Button({ name = "Unload Hub", Callback = function() S.Unload() end })
hub:Label({ name = "v" .. VERSION .. " - RightControl toggles the UI. The hub reloads by itself when you change servers." })

function S.Unload()
	if G.EzeCB == S then G.EzeCB = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	clearMarks()
	if netHandlers and oldAnalysis then netHandlers.Chess_AnalysisResult = oldAnalysis end
	pcall(function() Library:Unload() end)
end

local qot = queue_on_teleport or queueonteleport
if qot and not G.EzeCBQueued then
	G.EzeCBQueued = true
	pcall(qot, 'if not game:IsLoaded() then game.Loaded:Wait() end task.wait(1) if getgenv().EzeCB then return end '
		.. 'local src = isfile and isfile("chessbattle_hub.lua") and readfile("chessbattle_hub.lua") or game:HttpGet("' .. REPO .. 'CB/chessbattle_hub.lua") '
		.. 'loadstring(src)()')
end

local function summary()
	local mine, theirs, accMine, accTheirs, nm, nt = {}, {}, 0, 0, 0, 0
	for _, q in pairs(S.quality) do
		if q.mine then
			mine[q.class] = (mine[q.class] or 0) + 1
			accMine += q.acc nm += 1
		else
			theirs[q.class] = (theirs[q.class] or 0) + 1
			accTheirs += q.acc nt += 1
		end
	end
	local function line(t)
		local parts = {}
		for _, c in ipairs(Review.CLASSIFICATIONS) do
			if t[c] then table.insert(parts, t[c] .. " " .. label(c)) end
		end
		return #parts > 0 and table.concat(parts, ", ") or "-"
	end
	return string.format("You: %s accuracy\n%s\nOpponent: %s accuracy\n%s",
		nm > 0 and string.format("%.0f%%", accMine / nm) or "-", line(mine),
		nt > 0 and string.format("%.0f%%", accTheirs / nt) or "-", line(theirs))
end

task.spawn(function()
	while alive() do
		pcall(statusLabel.set, S.status)
		if S.council then pcall(councilLabel.set, S.council) end
		pcall(openingLabel.set, "Rotates through " .. #BOOK .. " strong openings, a new one every game."
			.. (S.opening and ("\nPlaying: " .. S.opening) or ""))
		pcall(logLabel.set, (#S.log > 0 and table.concat(S.log, "\n") or "No moves yet") .. "\n\n" .. summary())
		saveCfg()
		task.wait(1)
	end
end)
notify("Eze Hub loaded - RightControl to toggle")
