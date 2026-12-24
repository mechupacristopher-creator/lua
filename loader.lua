local BASE = "https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/"

local GAMES = {
	[10739112966] = { "Street Soccer Pro", "SSP/ssp_hub.lua" },
	[10155360168] = { "Illegal Soccer", "IS/illegalsoccer_hub.lua" },
	[7529591378] = { "Practical Basketball", "PB/pb_hub.lua" },
	[10772806181] = { "Volleyball: Spike Evolved", "VB/vb_hub.lua" },
	[10768996872] = { "PING A PONG", "PAP/pap_hub.lua" },
	[6035872082] = { "RIVALS", "RIVALS/rivals_hub.lua" },
	[3631977525] = { "Vantage", "Vantage/vantage_hub.lua" },
	[98929893] = { "Dragon Ball Rage", "DBR/dbr_hub.lua" },
	[2114144926] = { "Ultimate Tower Defense", "UTD/eze_hub_utd.lua" },
	[10773229738] = { "Basketball Duels", "BD/bd_hub.lua" },
	[6945584306] = { "Azure Latch", "AL/azurelatch_hub.lua" },
	[10708913337] = { "Anime Dice", "AD/animedice_hub.lua" },
	[5995470825] = { "Hypershot", "Hypershot/hypershot_hub.lua" },
	[10771760061] = { "AKAYUKI: Steel Blossoms Red", "AKY/akayuki_hub.lua" },
	[10775262400] = { "Brutal PVP", "BP/brutalpvp_hub.lua" },
	[10772689425] = { "Technical Ragdoll MMA", "RMMA/ragdollmma_hub.lua" },
	[3347009580] = { "fight in a town", "FIAT/fightinatown_hub.lua" },
	[10778875696] = { "Rob Rush", "RR/robrush_hub.lua" },
	[10774204862] = { "Volley Bomb", "VBOMB/volleybomb_hub.lua" },
	[10770063377] = { "Guess The Anime", "AG/animeguess_hub.lua" },
	[10773075885] = { "GUILD WARS", "GW/guildwars_hub.lua" },
	[9534705677] = { "Sniper Arena", "SA/sniperarena_hub.lua" },
	[10775514530] = { "Chess Battle", "CB/chessbattle_hub.lua" },
	[10773435967] = { "Shinobi Origins", "SO/shinobiorigins_hub.lua" },
	[2760462624] = { "Undisputed Combat", "UC/undisputed_hub.lua" },
	[10776816185] = { "Road to Area 51", "A51/area51_hub.lua" },
	[5361032378] = { "Sol's RNG", "SolsRNG/solsrng_hub.lua" },
	[10773721222] = { "Knockout Legends", "KOL/knockoutlegends_hub.lua" },
	[9938400315] = { "RUSH", "RUSH/rush_hub.lua" },
	[10779857170] = { "Parkour Fighting Game", "PFG/parkourfighting_hub.lua" },
}

local function notify(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Eze Hub", Text = text, Duration = 6 })
	end)
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local waited = 0
while game.GameId == 0 and waited < 10 do
	waited += task.wait(0.1)
end

local entry = GAMES[game.GameId]
if not entry then
	notify("This game isn't supported yet. Request it in the Discord: discord.gg/u9cDB4Vgw5")
	return
end

notify("Loading " .. entry[1] .. "...")

local ok, err = pcall(function()
	local fn, compileErr = loadstring(game:HttpGet(BASE .. entry[2] .. "?t=" .. os.time()))
	if not fn then
		error(compileErr)
	end
	fn()
end)

if not ok then
	local named, executor = pcall(identifyexecutor or getexecutorname)
	local report = "Eze Hub | " .. entry[1] .. " | " .. (named and tostring(executor) or "unknown executor") .. " | " .. tostring(err)
	warn(report)
	local copied = pcall(setclipboard or toclipboard, report)
	notify("Couldn't load " .. entry[1] .. ". " .. (copied and "The error was copied, paste it in the Discord." or "Press F9 and send a screenshot in the Discord."))
end
