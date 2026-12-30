--!strict
-- The animal gacha. A spin costs coins, picks a rarity by Config.Gacha.RarityWeights, then a
-- random animal of that rarity from the enclosure's zone. The animal is saved straight away;
-- it walks into the enclosure when the player presses Collect (or after a short wait, in
-- case they close the game mid-spin).
--
-- A full enclosure (PlayerData.Capacity) can still spin. The new animal waits in
-- Plots[n].Waiting until the player sells it or keeps it by setting one of the four free
-- (GachaChoose). Rarities ticked in Data.AutoSell are sold straight away. If the player
-- leaves before choosing, the waiting animal is sold the next time it matters.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Luck = require(Shared:WaitForChild("Luck"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Economy = require(Shared:WaitForChild("Economy"))
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local AnimalService = require(script.Parent:WaitForChild("AnimalService"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))

local GachaService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local spinRemote = remotes:WaitForChild("GachaSpin") :: RemoteFunction
local collectRemote = remotes:WaitForChild("GachaCollect") :: RemoteEvent
local chooseRemote = remotes:WaitForChild("GachaChoose") :: RemoteFunction

local AUTO_COLLECT_SECONDS = 20

local rng = Random.new()
local byZone: { [string]: { [string]: { AnimalCatalog.Animal } } } = {}
for _, animal in AnimalCatalog do
	local zone = byZone[animal.Zone] or {}
	byZone[animal.Zone] = zone
	local list = zone[animal.Rarity] or {}
	zone[animal.Rarity] = list
	table.insert(list, animal)
end

-- Won animals waiting for the reel to finish, per plot.
local pending: { [number]: { string } } = {}
local spinning: { [Player]: boolean } = {}

local function roll(zone: string, luck: number): AnimalCatalog.Animal?
	local pool = byZone[zone]
	if not pool then
		return nil
	end
	if StoreVideo.TikTok() then
		-- Filming TikToks (Studio only): the animals in shared/TikTokScenes' list, in order.
		local TikTokZoos = require(script.Parent.Parent:WaitForChild("StudioTools"):WaitForChild("TikTokZoos")) :: any
		local id = TikTokZoos.NextDrop(zone)
		for _, list in pool do
			for _, animal in list do
				if animal.Id == id then
					return animal
				end
			end
		end
	elseif StoreVideo.On() then
		-- Filming the store video (Studio only): the crate holds its star.
		for _, list in pool do
			for _, animal in list do
				if animal.Id == StoreVideo.Star then
					return animal
				end
			end
		end
	end
	local weights = Luck.Weights(luck)
	-- Only rarities this zone actually has.
	local total = 0
	for rarity, weight in weights do
		if pool[rarity] then
			total += weight
		end
	end
	local pick = rng:NextNumber(0, total)
	for _, rarity in Config.Rarities do
		local weight = weights[rarity] or 0
		local list = pool[rarity]
		if list then
			pick -= weight
			if pick <= 0 then
				return list[rng:NextInteger(1, #list)]
			end
		end
	end
	return nil
end

local function collect(plot: number)
	plot = ZooPlots.LeadOf(plot)
	local ids = pending[plot]
	pending[plot] = nil
	if not ids then
		return
	end
	local saved = PlotService.GetPlot(plot)
	for _, id in ids do
		-- Skip any that a rebuild of the plot already put in.
		if saved and AnimalService.Count(plot) < #saved.Animals then
			AnimalService.AddAnimal(plot, id, true)
		end
	end
	PlotService.UpdatePrompt(plot)
end

local rarityOf: { [string]: string } = {}
for _, animal in AnimalCatalog do
	rarityOf[animal.Id] = animal.Rarity
end

-- Sells a plot's waiting animal (if any) and returns the coins paid.
local function sellWaiting(player: Player, saved: PlayerData.Plot, zone: string): number
	local id = saved.Waiting
	if not id then
		return 0
	end
	saved.Waiting = nil
	local value = Economy.SellValue(rarityOf[id] or "Common", zone)
	PlayerData.AddCoins(player, value, "SellAnimal")
	EconomyLog.Count(player, "Sold_" .. (rarityOf[id] or "Common"))
	return value
end

-- auto: an Auto-roll spin. Auto-roll releases ticked rarities even while there's room, so it
-- fills an enclosure with the animals you're after, not whatever comes first (Cam, 18 Dec).
local function onSpin(player: Player, plot: unknown, auto: unknown): (boolean, any)
	if type(plot) ~= "number" then
		return false, "Something went wrong."
	end
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can spin here."
	end
	plot = ZooPlots.LeadOf(plot) -- a combined enclosure's animals all live with its lead half
	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	if not saved or not pen then
		return false, "Build an enclosure first."
	end
	if spinning[player] then
		if auto ~= true then
			return false, "Already spinning!"
		end
		-- Auto-roll asks for the next spin the moment the last animal moves in, which can
		-- arrive before its Collect message. Move it in now and carry on (it used to stop
		-- Auto-roll after the first new animal: Cam, 20 Dec).
		spinning[player] = nil
		collect(plot)
	end
	local data = PlayerData.Get(player)
	local full = #saved.Animals >= PlayerData.Capacity(saved)
	-- Left over from a spin they walked away from: sell it so it's never stuck.
	sellWaiting(player, saved, pen.Zone)
	-- The daily gift's lucky rolls add luck levels to this enclosure's next few spins.
	local lucky = if data then data.LuckyRolls else nil
	local isLucky = lucky ~= nil and lucky.Plot == tostring(plot) and lucky.Left > 0
	-- The daily gift (17 Dec): a few minutes of extra luck on every spin.
	local boosted = data ~= nil and (data.LuckBoostUntil or 0) > os.time()
	local luck = if data then data.Luck[pen.Zone] or 0 else 0
	if isLucky or boosted then
		luck += Config.DailyGift.LuckBonus
	end
	local animal = roll(pen.Zone, luck)
	if not animal then
		return false, "No animals for this zone yet."
	end
	local cost = Economy.SpinCost(pen.Zone)
	if not PlayerData.SpendCoins(player, cost, "GachaSpin") then
		return false, ("You need %s coins to spin."):format(Economy.Format(cost))
	end

	if isLucky and lucky then
		lucky.Left -= 1
		if lucky.Left <= 0 and data then
			data.LuckyRolls = nil
		end
		PlayerData.Refresh(player)
	end
	player:SetAttribute("SessionSpins", ((player:GetAttribute("SessionSpins") :: number?) or 0) + 1)
	local isNew = data ~= nil and not table.find(data.Found, animal.Id)
	PlayerData.MarkFound(player, animal.Id)
	EconomyLog.Count(player, "Got_" .. animal.Rarity)
	EconomyLog.Milestone(player, "FirstAnimal_" .. animal.Rarity)
	local won: { [string]: any } = { Id = animal.Id, Name = animal.Name, Rarity = animal.Rarity, New = isNew }
	local ticked = saved.AutoSell ~= nil and table.find(saved.AutoSell, animal.Rarity) ~= nil
	-- With every rarity ticked nothing could ever move in, so then fill the room first as usual.
	local picky = auto == true and saved.AutoSell ~= nil and #saved.AutoSell < #Config.Gacha.AutoSellChoices
	if full or (picky and ticked) then
		local value = Economy.SellValue(animal.Rarity, pen.Zone)
		if ticked then
			PlayerData.AddCoins(player, value, "SellAnimal")
			EconomyLog.Count(player, "AutoSold_" .. animal.Rarity)
			won.Sold = value
		else
			saved.Waiting = animal.Id
			won.Full = true
			won.Residents = table.clone(saved.Animals)
			won.SellValue = value
		end
		return true, won
	end
	-- Save it now so it's never lost, then wait for the reel before it appears.
	if data then
		local entry: PlayerData.Animal = { Id = animal.Id, Rarity = animal.Rarity }
		table.insert(data.Animals, entry)
		PlayerData.Refresh(player)
	end
	table.insert(saved.Animals, animal.Id)
	local list = pending[plot] or {}
	pending[plot] = list
	table.insert(list, animal.Id)
	spinning[player] = true
	task.delay(AUTO_COLLECT_SECONDS, function()
		spinning[player] = nil
		collect(plot)
	end)
	return true, won
end

-- What to do with a full enclosure's new animal: ("Sell") or ("Keep", idToSetFree).
-- Also ("AutoSell", rarity, on) to tick or untick a rarity for auto-releasing in this enclosure.
local function onChoose(player: Player, plot: unknown, action: unknown, arg: unknown, on: unknown): (boolean, any)
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can do that."
	end
	local data = PlayerData.Get(player)
	if type(plot) == "number" then
		plot = ZooPlots.LeadOf(plot)
	end
	if action == "AutoSell" then
		local saved = if type(plot) == "number" then PlotService.GetPlot(plot) else nil
		if not data or not saved or type(arg) ~= "string" or not table.find(Config.Gacha.AutoSellChoices, arg) then
			return false, "Something went wrong."
		end
		local list = saved.AutoSell or {}
		saved.AutoSell = list
		local at = table.find(list, arg)
		if on == true and not at then
			table.insert(list, arg)
		elseif on ~= true and at then
			table.remove(list, at)
		end
		PlayerData.Refresh(player)
		return true, nil
	end
	if type(plot) ~= "number" then
		return false, "Something went wrong."
	end
	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	if not saved or not pen or not saved.Waiting then
		return false, "Nothing to choose."
	end
	if action == "Sell" then
		return true, sellWaiting(player, saved, pen.Zone)
	elseif action == "Keep" and type(arg) == "string" then
		local at = table.find(saved.Animals, arg)
		if not at then
			return false, "That animal isn't in this enclosure."
		end
		local newId = saved.Waiting :: string
		saved.Waiting = nil
		saved.Animals[at] = newId
		AnimalService.RemoveAnimal(plot, arg)
		AnimalService.AddAnimal(plot, newId, true)
		if data then
			local entry: PlayerData.Animal = { Id = newId, Rarity = rarityOf[newId] or "Common" }
			table.insert(data.Animals, entry)
			PlayerData.Refresh(player)
		end
		EconomyLog.Count(player, "Released_" .. (rarityOf[arg] or "Common"))
		PlotService.UpdatePrompt(plot)
		return true, nil
	end
	return false, "Something went wrong."
end

function GachaService.Start()
	spinRemote.OnServerInvoke = onSpin
	chooseRemote.OnServerInvoke = onChoose
	collectRemote.OnServerEvent:Connect(function(player: Player, plot: unknown)
		if type(plot) == "number" and player == PlotService.GetOwner() then
			spinning[player] = nil
			collect(plot)
		end
	end)
end

return GachaService
