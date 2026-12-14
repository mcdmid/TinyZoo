--!strict
-- Tuning numbers for Tiny Zoo. Change values here, not in the services.

local Config = {}

-- Bump the version to start everyone on a fresh save slot (handy for testing).
Config.DataStoreName = "TinyZoo_PlayerData_v1"

Config.AutosaveSeconds = 120

Config.StartingCoins = 100

-- Rarities, lowest to highest. Weights are used by each zone's egg.
Config.Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

-- Zones unlock in order with coins. Only Garden is filled in so far.
Config.Zones = {
	{
		Id = "Garden",
		DisplayName = "Garden",
		UnlockCost = 0,
	},
}

Config.MaxAnimalsPerPen = 4

-- Studio-only test buttons (the dev panel never appears in a live server).
Config.Dev = {
	CoinButtons = { 1_000, 100_000 },
}

return Config
