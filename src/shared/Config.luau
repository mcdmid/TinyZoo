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

-- The animal gacha. Each spin picks a rarity with these weights (out of 100), then one
-- animal of that rarity from the enclosure's zone. Enclosure prices are in PenCatalog.
Config.Gacha = {
	SpinCost = 20,
	RarityWeights = { Common = 50, Uncommon = 30, Rare = 14, Epic = 5, Legendary = 1 } :: { [string]: number },
	SpinSeconds = 4.5, -- how long the slot machine reel spins before it lands
}

Config.Animals = {
	WalkSpeed = 2.5, -- studs per second
	PauseMin = 1.5, -- seconds standing still between strolls
	PauseMax = 4,
	HopHeight = 0.35,
}

-- The ticket office at the zoo entrance. Visitors only come once it's built. The starting
-- coins cover a first enclosure and a first animal with just enough left over for this.
-- If a new player has spent too much, the zookeeper chips in the rest (it's never a dead end).
Config.TicketOffice = {
	Cost = 50,
}

-- Zoo rating = visitors per minute. Every enclosure adds PerEnclosure, and every animal adds
-- by its rarity, so rare animals make the zoo much more popular.
Config.Rating = {
	PerEnclosure = 2,
	PerAnimal = { Common = 1, Uncommon = 2, Rare = 4, Epic = 7, Legendary = 12 } :: { [string]: number },
}

Config.Visitors = {
	MaxVisitors = 20, -- most visitors walking round at once
	WalkSpeed = 6,
	HopHeight = 0.3,
	EntryFee = 5, -- paid at the ticket office
	LookSeconds = 3, -- time spent watching each enclosure's animals
	-- Paid for every animal a visitor watches, by its rarity.
	ViewFeeByRarity = { Common = 2, Uncommon = 3, Rare = 5, Epic = 8, Legendary = 15 } :: { [string]: number },
}

-- The zookeeper who greets you in the car park. Her lines are in src/shared/Story.luau.
Config.Zookeeper = {
	Name = "Zookeeper",
	GreetDelay = 2, -- seconds after a new player spawns before she says hello
}

-- Studio-only test buttons (the dev panel never appears in a live server).
-- Enclosure upgrades menu (press F at a built enclosure).
-- Luck: each level moves gacha weight from Common to the rarer animals, for that zone only.
-- At level 5 the odds are Common 25, Uncommon 37.5, Rare 24, Epic 10, Legendary 3.5.
Config.Luck = {
	Costs = { 40, 100, 200, 400, 800 }, -- price of level 1, 2, 3...; the list length is the max level
	ShiftPerLevel = { Common = -5, Uncommon = 1.5, Rare = 2, Epic = 1, Legendary = 0.5 } :: { [string]: number },
}

-- Decor pieces players buy and place inside their enclosures. Purely for looks.
Config.Decor = {
	MaxHeight = 3, -- blocks: nothing may poke above 3 blocks over the enclosure floor
	MaxPieces = 30, -- per enclosure
	-- Pool blocks are free.
	PriceByKind = { Decor = 5, Prop = 10, Climb = 10, Den = 30, Pool = 0 } :: { [string]: number },
	RefundShare = 1, -- share of the price given back when a piece is picked up again
	MaxPoolShare = 0.5, -- at most this share of an enclosure's 25 cells can be pool (Cam: at least half stays floor)
}

-- Economy log (server/Services/EconomyLog.luau): coins in/out by reason, milestones and
-- per-minute samples, printed to Output for tuning. Dev panel > "Economy report" prints it all.
Config.EconomyLog = {
	Enabled = true,
	InLiveGames = false, -- Studio only unless this is true
	SampleSeconds = 60,
	SummarySeconds = 60,
}

Config.Dev = {
	CoinButtons = { 1_000, 100_000 },
	-- Studio only: the build menu offers all 20 zone enclosures, not just the starter ones.
	AllEnclosures = true,
	-- Lines up every animal beside the zoo (Studio only) so you can walk round and inspect them.
	AnimalShowcase = false,
}

return Config
