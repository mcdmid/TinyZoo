--!strict
-- The animal gacha. A spin costs coins, picks a rarity by Config.Gacha.RarityWeights, then a
-- random animal of that rarity from the enclosure's zone. The animal is saved straight away;
-- it walks into the enclosure when the player presses Collect (or after a short wait, in
-- case they close the game mid-spin).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Luck = require(Shared:WaitForChild("Luck"))
local Economy = require(Shared:WaitForChild("Economy"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local AnimalService = require(script.Parent:WaitForChild("AnimalService"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))

local GachaService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local spinRemote = remotes:WaitForChild("GachaSpin") :: RemoteFunction
local collectRemote = remotes:WaitForChild("GachaCollect") :: RemoteEvent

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

local function onSpin(player: Player, plot: unknown): (boolean, any)
	if type(plot) ~= "number" then
		return false, "Something went wrong."
	end
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can spin here."
	end
	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	if not saved or not pen then
		return false, "Build an enclosure first."
	end
	if spinning[player] then
		return false, "Already spinning!"
	end
	if #saved.Animals >= Config.MaxAnimalsPerPen then
		return false, "This enclosure is full."
	end
	local data = PlayerData.Get(player)
	local animal = roll(pen.Zone, if data then data.Luck[pen.Zone] or 0 else 0)
	if not animal then
		return false, "No animals for this zone yet."
	end
	local cost = Economy.SpinCost(pen.Zone)
	if not PlayerData.SpendCoins(player, cost, "GachaSpin") then
		return false, ("You need %s coins to spin."):format(Economy.Format(cost))
	end

	EconomyLog.Count(player, "Got_" .. animal.Rarity)
	EconomyLog.Milestone(player, "FirstAnimal_" .. animal.Rarity)
	-- Save it now so it's never lost, then wait for the reel before it appears.
	if data then
		table.insert(data.Animals, { Id = animal.Id, Rarity = animal.Rarity })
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
	return true, { Id = animal.Id, Name = animal.Name, Rarity = animal.Rarity }
end

function GachaService.Start()
	spinRemote.OnServerInvoke = onSpin
	collectRemote.OnServerEvent:Connect(function(player: Player, plot: unknown)
		if type(plot) == "number" and player == PlotService.GetOwner() then
			spinning[player] = nil
			collect(plot)
		end
	end)
end

return GachaService
