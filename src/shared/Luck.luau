--!strict
-- Gacha luck: each zone has its own luck level (0 to #Config.Luck.Costs), bought in the
-- Enclosure upgrades menu. Higher luck moves weight from Common to the rarer animals.

local Config = require(script.Parent:WaitForChild("Config"))

local Luck = {}

Luck.MaxLevel = #Config.Luck.Costs

-- Rarity weights (out of 100) at a luck level.
function Luck.Weights(level: number): { [string]: number }
	local weights = {}
	for _, rarity in Config.Rarities do
		local base = Config.Gacha.RarityWeights[rarity] or 0
		local shift = Config.Luck.ShiftPerLevel[rarity] or 0
		weights[rarity] = math.max(0, base + shift * level)
	end
	return weights
end

-- Price of the next level, or nil at max luck.
function Luck.NextCost(level: number): number?
	return Config.Luck.Costs[level + 1]
end

-- Player attribute that mirrors a zone's luck level, e.g. "Luck_01_Garden".
function Luck.Attribute(zone: string): string
	return "Luck_" .. zone
end

return Luck
