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

-- The Blender models come into Roblox facing -Z, so walking code turns them this much
-- extra to make them face the way they move.
Config.ModelFacingYaw = math.pi

-- Prototype: the Garden pen on plot 1 and the visitors who come to see it.
Config.GardenPenAnimals = { "Puffbun", "Bristle", "Pottle", "PipTheRobin" } -- max 4 per pen

-- Hand-built pens (pen kit). Plot number -> the name of a design saved with SavePen.lua into
-- ReplicatedStorage > Assets > PenDesigns. If that design isn't there, the plot keeps its normal pen.
-- Plot 1 is the Garden pen.
Config.PlotDesigns = {
	[1] = "Garden",
} :: { [number]: string }

Config.Animals = {
	WalkSpeed = 2.5, -- studs per second
	PauseMin = 1.5, -- seconds standing still between strolls
	PauseMax = 4,
	HopHeight = 0.35,
}

Config.Visitors = {
	SpawnEvery = 5, -- seconds between new visitors
	MaxVisitors = 8,
	WalkSpeed = 6,
	HopHeight = 0.3,
	EntryFee = 5, -- paid at the ticket booth
	LookSeconds = 3, -- time spent watching the animals at each view spot
	-- Tip paid at each view spot, by the rarity of the best animal in sight.
	TipByRarity = { Common = 1, Uncommon = 2, Rare = 4, Epic = 8, Legendary = 15 },
}

-- Studio-only test buttons (the dev panel never appears in a live server).
Config.Dev = {
	CoinButtons = { 1_000, 100_000 },
	-- Lines up every animal beside the zoo (Studio only) so you can walk round and inspect them.
	AnimalShowcase = true,
}

return Config
