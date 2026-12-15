--!strict
-- The zoo rating: Config.Rating.PerEnclosure for every enclosure, plus every animal by its
-- rarity. The rating is how many visitors arrive each minute (once the ticket office is built).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))

local ZooRating = {}

local rarityById: { [string]: string } = {}
for _, animal in AnimalCatalog do
	rarityById[animal.Id] = animal.Rarity
end

function ZooRating.Compute(data: PlayerData.Data): number
	local rating = 0
	for _, plot in data.Plots do
		rating += Config.Rating.PerEnclosure
		for _, id in plot.Animals do
			rating += Config.Rating.PerAnimal[rarityById[id] or "Common"] or 0
		end
	end
	return rating
end

return ZooRating
