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

-- How many times a second the server sends out where walking animals, visitors and Nikki are.
-- Each device glides them in between (client/World/SmoothMoves.luau).
Config.MoveSendRate = 20
Config.MaxAnimalsPerPen = 4
-- Combining two matching enclosures side by side costs this many times that enclosure's price
-- (Cam, 30 Dec: something to save for). The combined one holds both enclosures' animals.
Config.CombineCostTimes = 2

-- The Blender models come into Roblox facing -Z, so walking code turns them this much
-- extra to make them face the way they move.
Config.ModelFacingYaw = math.pi

-- Prices that grow zone by zone (see src/shared/Economy.luau and tools/economy_sim.py).
-- Zone 1 (Garden) costs First, zone 2 costs Second, and every zone after that costs Growth
-- times the one before. Viewing fees grow by ViewFeeGrowth per zone.
-- Tuned with the simulator (15 Dec 2026): Garden full in ~5 min, Farm at ~20 min, Pond at
-- ~40 min, all 20 zones after ~44 hours of play.
Config.ZonePrices = {
	-- Cam (16 Dec): Farm enclosure 300, Farm spins 150. Building a Farm opens zones 1-10,
	-- each pricier than the last, so the 10th (now 153,000) is something to save for.
	-- Cam (16 Dec 23:05): all 20 zones should take about 40 hours, leaving time to decorate
	-- and roll the gacha. From zone 12 the curve grows 2.4x a zone. (30 Dec's higher prices
	-- below take that to roughly 90 hours.)
	-- Cam (30 Dec), after Nikki's play-test ("progression was too quick"): Pond costs double and
	-- Woodland and everything after it triple. Times multiplies the curve above from zone From
	-- on: First times at zone From, rising evenly to Last times at zone Until and staying there.
	-- Prices then round up to the next hundred (Cam, 30 Dec), apart from Garden: at 100 a new
	-- player couldn't afford it and an animal.
	-- Income isn't tied to these prices, so this really does slow things down (compare old and
	-- new with tools/economy_sim.py).
	Enclosure = {
		First = 10, Second = 300, Growth = 1.9, LateFrom = 11, LateGrowth = 2.4,
		Times = { From = 3, First = 2, Until = 4, Last = 3 },
		RoundUpTo = 100,
	},
	Spin = { First = 60, Second = 150, Growth = 1.6 },
	-- Visitors pay more to watch animals in pricier enclosures (zone by zone), on top of rarity.
	ViewFeeGrowth = 1.5,
	-- Gacha luck level n costs this many spins of that zone.
	LuckInSpins = { 2, 5, 10, 20, 40 },
}

-- The animal gacha. Each spin picks a rarity with these weights (out of 100), then one
-- animal of that rarity from the enclosure's zone. Spin prices are in Config.ZonePrices.
Config.Gacha = {
	RarityWeights = { Common = 50, Uncommon = 30, Rare = 14, Epic = 5, Legendary = 1 } :: { [string]: number },
	SpinSeconds = 4, -- how long the reel of crates spins (the suspense is in the crate opening)
	-- A full enclosure can still spin. The new animal is then released for a few coins, or
	-- kept by setting one of the four free. Cam (16 Dec): the same small amount for every
	-- animal of a rarity, whatever the zone, so it's never a way of making money.
	ReleaseValue = { Common = 15, Uncommon = 25, Rare = 50, Epic = 100, Legendary = 200 } :: { [string]: number },
	AutoSellChoices = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }, -- rarities the player can tick to always release (tap the odds chips)
}

Config.Animals = {
	-- Sea animals swim when they live in a water tank (the coral reef, Cam 20 Dec): studs above
	-- the floor they glide at. The water is about 6 studs deep, so taller animals swim lower.
	Swim = {
		Clownfish = 1.0, Pufferfish = 1.0, Seahorse = 0.6, Octopus = 1.0, Stingray = 1.6,
		SeaTurtle = 1.6, Dolphin = 1.2, CoralCrownSeaTurtle = 1.0, WhaleShark = 0.6,
	} :: { [string]: number },
	WalkSpeed = 2.5, -- studs per second
	PauseMin = 1.5, -- seconds standing still between strolls
	PauseMax = 4,
	HopHeight = 0.35,
	-- Climbing (Cam, 17 Dec): animals hop up onto climb blocks, wander on top and hop down.
	-- One hop goes up or down at most ClimbStep studs (one block), so a stack of two
	-- needs a one-block step beside it. The fence always keeps them in.
	ClimbStep = 5.6,
	ClimbChance = 0.35, -- how often a stroll heads for the top of a climb block
	JumpTime = 0.4, -- seconds for a hop up or down
	JumpArc = 1.6, -- studs above the higher level at the top of the hop
	-- Dens (Cam, 17 Dec): now and then an animal pops into a den on the floor and only its
	-- eyes peep out of the dark doorway, then it pops back out and won't do it again for a while.
	DenHideTime = 30, -- seconds inside
	DenCooldown = 600, -- seconds before that animal hides again
	DenFirstMin = 30, -- a new animal's first hide comes this many seconds after it arrives...
	DenFirstMax = 150, -- ...at most this many
	DenChance = 0.5, -- chance a stroll heads for a den once the animal is allowed to hide
	DenDoorTurn = 0, -- quarter turns from the den model's front to its doorway (fix if it's wrong)
}

-- The ticket office at the zoo entrance. Visitors only come once it's built. It's free:
-- Nikki pays for it out of Grandma's tin, so the player keeps all their coins.
Config.TicketOffice = {
	Cost = 0,
}

-- Zoo rating = visitors per minute. Every enclosure adds PerEnclosure, and every animal adds
-- by its rarity, so rare animals make the zoo much more popular.
Config.Rating = {
	PerEnclosure = 2,
	PerAnimal = { Common = 1, Uncommon = 2, Rare = 4, Epic = 7, Legendary = 12 } :: { [string]: number },
}

Config.Visitors = {
	-- Resting on benches (Cam, 18 Dec): after watching an enclosure, this share of visitors
	-- sits on a free seat within SitRadius studs for SitMin-SitMax seconds.
	SitChance = 0.2,
	SitRadius = 16,
	SitMin = 6,
	SitMax = 14,
	SitStandOff = 2, -- studs in front of the seat where they step up from
	-- Most visitors walking round at once: Base + PerArea for each bought land area, up to Max
	-- (Cam, 16 Dec: about 15 until you expand; fewer visitors who each pay more).
	Cap = { Base = 15, PerEnclosure = 0, PerArea = 6, Max = 60 },
	-- Each visitor walks the starter area plus up to this many other bought areas (at random),
	-- so a big zoo doesn't make every walk round take ages.
	ExtraAreasPerVisit = 2,
	WalkSpeed = 6,
	HopHeight = 0.3,
	EntryFee = 5, -- paid at the ticket office...
	EntryFeePerAnimal = 0.5, -- ...plus this for every animal in the zoo (rounded down)
	LookSeconds = 3, -- time spent watching each enclosure's animals
	-- Word of mouth (Cam, 16 Dec): happy visitors tell their friends. Happiness (0-1) scales how
	-- often new visitors arrive (RateAtZero..RateAtFull times the zoo rating) and how many can be
	-- in the zoo at once (CapAtZero..1 times the cap).
	WordOfMouth = { RateAtZero = 0.5, RateAtFull = 1.15, CapAtZero = 0.6 },
	-- Paid for every animal a visitor watches, by its rarity.
	ViewFeeByRarity = { Common = 2, Uncommon = 3, Rare = 5, Epic = 8, Legendary = 15 } :: { [string]: number },
	-- Speech bubbles (lines in src/shared/VisitorLines.luau). Kept few for phones.
	Chatter = {
		WatchChance = 0.25, -- chance a visitor says something at an enclosure (before paying)
		NeedChance = 0.6, -- times how unmet a need is: chance they mention it on the way in
		TagalogShare = 0.35, -- share of lines in Tagalog
		MaxBubbles = 5, -- most bubbles showing at once
		Seconds = 3.5,
	},
}

-- The zookeeper who greets you in the car park. Her lines are in src/shared/Story.luau.
Config.Zookeeper = {
	Name = "Zookeeper Nikki",
	BusyRating = 60, -- zoo rating at which she chats about how popular the zoo is
	GreetDelay = 2, -- seconds after a new player spawns before she says hello
	-- After the tutorial she walks the paths: stands at the entrance for a while, then
	-- sometimes goes to check on an enclosure or two.
	WalkSpeed = 7, -- studs per second
	EntranceWait = { 25, 50 }, -- seconds standing at the entrance
	CheckWait = { 12, 20 }, -- seconds watching an enclosure
	CheckChance = 0.7, -- chance she goes to check on the animals after each entrance stint
	-- If a player hasn't used the Build button after this many seconds of play (this visit),
	-- she walks over and suggests it (once per visit; only if they can afford a piece).
	BuildNudgeAfter = 600,
	-- Feature tips after the tutorial (daily gift, passport, Auto-roll), once each ever.
	TipQuietSeconds = 45, -- she waits this long after her last chat before the next tip
	PassportTipAfter = 180, -- seconds after the gift tip before the passport tip
	AutoRollTipSpins = 15, -- spins in one visit before she mentions Auto-roll
}

-- Studio-only test buttons (the dev panel never appears in a live server).
-- Enclosure upgrades menu (press F at a built enclosure).
-- Luck: each level moves gacha weight from Common to the rarer animals, for that zone only.
-- At level 5 the odds are Common 25, Uncommon 37.5, Rare 24, Epic 10, Legendary 3.5.
-- Prices are Config.ZonePrices.LuckInSpins (its length is the max level).
Config.Luck = {
	ShiftPerLevel = { Common = -5, Uncommon = 1.5, Rare = 2, Epic = 1, Legendary = 0.5 } :: { [string]: number },
}

-- Decor pieces players buy and place inside their enclosures. Purely for looks.
Config.Decor = {
	MaxHeight = 3, -- blocks: nothing may poke above 3 blocks over the enclosure floor
	MaxPieces = 30, -- per enclosure
	-- Pool blocks are free.
	PriceByKind = { Decor = 5, Prop = 10, Climb = 10, Den = 30, Platform = 40, Pool = 0 } :: { [string]: number },
	RefundShare = 1, -- share of the price given back when a piece is picked up again
	MaxPoolShare = 0.5, -- at most this share of an enclosure's 25 cells can be pool (Cam: at least half stays floor)
}

-- Free-build land (Cam, 16 Dec round 4): past the starter area, bought land is plain grass.
-- The player lays paths (5-stud grid), places enclosures on the same grid, buildings on a
-- grid half that size (they may sit on paths), and decor anywhere (src/shared/ZooLand.luau).
-- An enclosure only earns when a path touches one of its sides.
Config.Land = {
	-- Path styles: every kind of item has a free option plus ones that cost coins. Price is
	-- per tile, all back when it's taken up. Laying a different style over a path swaps it.
	PathStyles = {
		{ Id = "Dirt", Name = "Dirt track", Icon = "🟫", Price = 0, Blurb = "Soft packed earth with pebbles" },
		{ Id = "Brick", Name = "Brick path", Icon = "🧱", Price = 5, Blurb = "Warm red bricks" },
		{ Id = "Stepping", Name = "Stepping stones", Icon = "🪨", Price = 3, Blurb = "Round stones and daisies in the grass" },
		{ Id = "Boardwalk", Name = "Boardwalk", Icon = "🪵", Price = 6, Blurb = "Chunky wooden planks" },
		{ Id = "Stone", Name = "Stone slabs", Icon = "⬜", Price = 8, Blurb = "Pale flagstones with a little moss" },
		{ Id = "Terracotta", Name = "Terracotta tiles", Icon = "🟧", Price = 10, Blurb = "Sunny clay tiles with blue stars" },
		{ Id = "Paving", Name = "Paving slabs", Icon = "🔲", Price = 7, Blurb = "One big square concrete slab per tile" }, -- Cam, 21 Dec
	},
	DefaultPathStyle = "Brick", -- paths saved before styles existed
	MaxPaths = 1500,
	-- Nikki walks over when an enclosure with animals has had no path beside it this long.
	NoPathNudgeAfter = 300,
}

-- Zoo decor placed freely on the grass (build mode > Decor). Models are WorldKit pieces.
-- Radius is how much room each needs (studs), so they don't sit inside each other.
-- Benches you can sit on (Cam, 18 Dec): decor id -> its seats, in studs from the middle of the
-- piece (X along it, Z across it), Y = seat height above the ground, FX/FZ = the way a sitter
-- faces. The plain "Bench" works its seats out from its size (server Benches).
Config.Benches = {
	Dec_LogBench = { { X = -2.2, Z = 0, Y = 3.5, FX = 0, FZ = -1 }, { X = 2.2, Z = 0, Y = 3.5, FX = 0, FZ = -1 } },
	Dec_HayBales = { { X = -3.3, Z = 0, Y = 3.1, FX = 0, FZ = -1 }, { X = 3.3, Z = 0, Y = 3.1, FX = 0, FZ = -1 } },
	Dec_PicnicTable = {
		{ X = -1.6, Z = -3.9, Y = 2.5, FX = 0, FZ = 1 }, { X = 1.6, Z = -3.9, Y = 2.5, FX = 0, FZ = 1 },
		{ X = -1.6, Z = 3.9, Y = 2.5, FX = 0, FZ = -1 }, { X = 1.6, Z = 3.9, Y = 2.5, FX = 0, FZ = -1 },
	},
	Dec_CupcakeSeat = { { X = 0, Z = 0, Y = 5.7, FX = 0, FZ = -1 } },
} :: { [string]: { { X: number, Z: number, Y: number, FX: number, FZ: number } } }

Config.ZooDecor = {
	MaxPlaced = 200,
	RefundShare = 1,
	TurnStep = 45, -- degrees per press of Turn
	-- Bunting and string lights: how far apart their two posts can be, in squares (Cam, 21 Dec).
	SpanMin = 2,
	SpanMax = 7,
	Items = {
		{ Id = "Tree_Round_1", Name = "Round tree", Icon = "🌳", Price = 0, Radius = 2.6, Mesh = "Dec_RoundTree" },
		{ Id = "Tree_Round_2", Name = "Little tree", Icon = "🌲", Price = 10, Radius = 2.4, Mesh = "Dec_LittleTree" },
		{ Id = "Planter", Name = "Flower bed", Icon = "🌷", Price = 15, Radius = 2.4, Mesh = "Dec_FlowerBed" }, -- half a block tall (Cam, 18 Dec)
		{ Id = "Bench", Name = "Bench", Icon = "🪑", Price = 20, Radius = 2.2, Mesh = "Dec_Bench" },
		{ Id = "Lamp", Name = "Lamp post", Icon = "💡", Price = 25, Radius = 0.9, Mesh = "Dec_LampPost" }, -- redone 21 Dec
		-- Extra parts only go with the old WorldKit model: the Dec_Fountain mesh has its own water.
		{ Id = "Fountain", Name = "Fountain", Icon = "⛲", Price = 150, Radius = 4.4, Mesh = "Dec_Fountain", Extra = { "FountainWater" } },
	},
}

-- Economy log (server/Services/EconomyLog.luau): coins in/out by reason, milestones and
-- per-minute samples, printed to Output for tuning. Dev panel > "Economy report" prints it all.
Config.EconomyLog = {
	Enabled = true,
	InLiveGames = false, -- Studio only unless this is true
	SampleSeconds = 60,
	SummarySeconds = 60,
}

-- Visitor amenities (src/shared/Amenities.luau), placed on the zoo's grass in build mode.
-- Each need starts once this many visitors are in the zoo at once; each amenity looks after
-- Serves visitors. Happiness (how well the started needs are met) scales what visitors pay,
-- from PayAtZero to PayAtFull. Food amenities also sell snacks on the way out.
Config.Amenities = {
	Needs = {
		-- (Lower start points since Cam's 16 Dec visitor cap of ~15 before expanding.)
		{ Id = "Toilet", Name = "Toilets", Icon = "🚻", StartAt = 5, Wish = "Visitors would love some toilets" },
		{ Id = "Food", Name = "Snacks", Icon = "🥨", StartAt = 8, Wish = "Visitors are getting peckish" },
		{ Id = "Drink", Name = "Drinks", Icon = "🥤", StartAt = 10, Wish = "Visitors are thirsty" },
		{ Id = "Clean", Name = "Tidiness", Icon = "🧹", StartAt = 12, Wish = "The paths could do with a tidy" },
	},
	Kinds = {
		{ Id = "Toilets", Name = "Toilets", Icon = "🚻", Need = "Toilet", W = 2, D = 2, Price = 150, Serves = 12, Blurb = "Looks after 12 visitors" },
		{ Id = "SnackStall", Name = "Snack stall", Icon = "🥨", Need = "Food", W = 2, D = 2, Price = 250, Serves = 12, Blurb = "Feeds 12 visitors and sells snacks" },
		{ Id = "IceCream", Name = "Ice cream cart", Icon = "🍦", Need = "Food", W = 1, D = 1, Price = 120, Serves = 5, Blurb = "Feeds 5 visitors and sells ice creams" },
		{ Id = "Lemonade", Name = "Lemonade stand", Icon = "🥤", Need = "Drink", W = 1, D = 1, Price = 140, Serves = 8, Blurb = "Cold drinks for 8 visitors" },
		-- More variety (Cam, 21 Dec): a big building, a van or kiosk and a cart for each need.
		{ Id = "BurgerShack", Name = "Burger shack", Icon = "🍔", Need = "Food", W = 2, D = 2, Price = 300, Serves = 14, Blurb = "Feeds 14 visitors with giant burgers" },
		{ Id = "PizzaVan", Name = "Pizza van", Icon = "🍕", Need = "Food", W = 2, D = 1, Price = 220, Serves = 10, Blurb = "Feeds 10 visitors from its hatch" },
		{ Id = "PopcornCart", Name = "Popcorn cart", Icon = "🍿", Need = "Food", W = 1, D = 1, Price = 110, Serves = 5, Blurb = "Fresh popcorn for 5 visitors" },
		{ Id = "SmoothieHut", Name = "Smoothie hut", Icon = "🍓", Need = "Drink", W = 2, D = 2, Price = 280, Serves = 14, Blurb = "Fruit smoothies for 14 visitors" },
		{ Id = "CocoaKiosk", Name = "Hot cocoa kiosk", Icon = "☕", Need = "Drink", W = 2, D = 1, Price = 200, Serves = 10, Blurb = "Warm cocoa for 10 visitors" },
		{ Id = "BubbleTea", Name = "Bubble tea stand", Icon = "🧋", Need = "Drink", W = 1, D = 1, Price = 150, Serves = 6, Blurb = "Bubble tea for 6 visitors" },
		-- Not for visitors: where animals rest when you take an enclosure down (Config.Storage).
		{ Id = "AnimalHouse", Name = "Animal House", Icon = "🏠", Need = "", W = 2, D = 2, Price = 400, Serves = 0, Max = 1, Blurb = "Keeps up to 10 animals from enclosures you take down" },
		{ Id = "CleanerShed", Name = "Cleaner's shed", Icon = "🧹", Need = "Clean", W = 1, D = 1, Price = 150, Serves = 15, Blurb = "A cleaner keeps the paths tidy for 15 visitors" },
	},
	PayAtZero = 0.75, -- visitors pay 75% when none of their needs are met...
	PayAtFull = 1.1, -- ...and 110% when they all are
	-- A snack costs this many of the top zone's Common viewing fees; a drink a bit less.
	-- Visitors walk to a stall to buy them (a small extra income, Cam 16 Dec).
	SnackInViewFees = 2,
	DrinkInViewFees = 1.5,
	MaxPlaced = 80,
	RefundShare = 1, -- picked-up amenities give all their coins back
}

-- Daily boost (Enclosure upgrades menu > Boost): once a day (UTC), the player picks one
-- enclosure and its viewing fees are multiplied for a while.
-- The Animal House (an amenity, one per zoo): taking an enclosure down moves its animals
-- here instead of releasing them, up to Max. Put them back from the enclosure's gacha box.
Config.Storage = {
	Max = 10,
}

-- Bronze tokens (Cam, 16 Dec): every visitor to someone else's zoo gets one bronze token per
-- zoo per day, to spend on an enclosure of their choice. That enclosure earns xMultiplier for
-- Minutes; another token on the same enclosure adds Minutes more (up to MaxMinutes). A token
-- spent while the owner is offline waits until they're back, then its timer runs normally.
-- A daily gift (Cam, 16 Dec): once per UTC day, a present to open. Which gift it is changes
-- from day to day: the whole zoo earns xIncomeMultiplier for IncomeMinutes, or the next
-- LuckyRolls spins in one of your enclosures (picked at random) get LuckBonus extra luck levels.
Config.DailyGift = {
	IncomeMultiplier = 2,
	IncomeMinutes = 5,
	LuckyRolls = 5, -- (old gift, kept for saves that still have lucky rolls left)
	-- Cam (17 Dec): the gift is now always 5 minutes of boosted luck on every spin.
	LuckMinutes = 5,
	LuckBonus = 3, -- luck levels added on top of the enclosure's own (can go past the luck max)
}

-- The zoo passport: a stamp for each different zoo you visit (and Zoo Island). Every
-- milestone gives a present: the daily gift's x2 zoo income, for longer.
Config.Passport = {
	MaxStamps = 200,
	Milestones = { 1, 3, 5, 10, 20, 35, 50, 75, 100, 150, 200 },
	RewardMinutes = 10, -- x2 zoo income per milestone
}

-- Robux game passes. Id 0 = not made on the Creator Hub yet (Dev.AutoRollInStudio lets you
-- test it in Studio anyway).
Config.GamePasses = {
	AutoRoll = { Id = 2128872358, Price = 249 },
	-- One-time starter pack (Cam, 17 Dec): see Config.StarterPack.
	StarterPack = { Id = 2130368361, Price = 249 },
	-- Robux decor packs (Cam, 17 Dec; passes made on Creator Hub 20 Dec).
	SweetTreats = { Id = 2130779228, Price = 299 },
	SpringBlossom = { Id = 2130395502, Price = 399 },
}

-- The decor packs as the Shop and Build menu show them. Key = the game pass above; the pieces
-- are the DecorSet entries with Pack = Key. Once owned, they cost no coins to place. Packs are
-- shown whole, with the pass's own picture (Image = "rbxassetid://..." uses another one), and a
-- "See items" button lists the pieces (Cam, 21 Dec; client UI/PackItems).
export type DecorPack = { Key: string, Name: string, Icon: string, Blurb: string, Image: string? }
Config.DecorPacks = {
	{ Key = "SweetTreats", Name = "Sweet Treats", Icon = "🍭",
		Blurb = "6 candy land pieces to place as often as you like." },
	{ Key = "SpringBlossom", Name = "Spring Blossom", Icon = "🌸",
		Blurb = "12 springtime pieces to place as often as you like." },
} :: { DecorPack }

-- The starter pack game pass: a free Garden enclosure the player places from the Build
-- menu, with these four animals already inside (a full pen: 1 Epic, 2 Rare, 1 Uncommon).
-- Fixed animals, not random, so players know exactly what they're buying.
Config.StarterPack = {
	Pen = "Garden_Enclosure",
	Animals = { "SunflowerOwl", "TulipShellTortoise", "PetalTailHummingbird", "PipTheRobin" },
}

-- The VIP visitor (Cam, 17 Dec): a developer product (buy as often as you like). A sparkly
-- visitor in a gold hat tours your zoo, and the whole zoo earns double while they're there.
-- Buying more adds time to any double income already running (never more than x2).
-- Created on Creator Hub 17 Dec (Studio purchases are free test purchases).
Config.Vip = {
	ProductId = 3747302735,
	Price = 99,
	Minutes = 10, -- Cam (17 Dec)
}

Config.Boost = {
	Multiplier = 2,
	Minutes = 10,
	MaxMinutes = 60,
}

-- Offline earnings (Cam, 22 Dec): while the keeper is away from their zoo it keeps making Share
-- of its usual coins, for up to MaxHours. The usual coins are measured while they play
-- (server OfflineEarnings), without any boosts. Nikki tells them the total when they're back.
Config.OfflineEarnings = {
	Share = 0.05, -- Cam (22 Dec): 20% for 4 hours was far too much
	MaxHours = 2,
	MinMinutes = 10, -- shorter trips earn nothing, so she doesn't greet you after every flight
	-- The usual coins a minute is a running average over about this many minutes of play.
	AverageMinutes = 5,
	-- A zoo starts each visit empty, so for this long a slow minute doesn't lower the average.
	WarmUpMinutes = 3,
}

-- Visiting other zoos by code (VisitService, client VisitMenu).
Config.Visiting = {
	CodeLength = 5,
	CodeChars = "BCDFGHJKLMNPQRSTVWXZ23456789", -- no vowels (no accidental words), no 0/O 1/I
	MinAccountDays = 3, -- Boost Tickets and Likes need an account at least this old (no alt farming)
	OnlineSeconds = 150, -- an open zoo re-registers itself every minute; it's gone this long after
	HubZoos = 16, -- billboards on Zoo Island (10-20, Cam)
	HubPlayers = 20, -- a hub server takes this many before a new one opens
	-- A zoo holds its keeper + 5 visitors (Cam, 21 Dec). The place's Max players on Creator
	-- Hub is 20 so Zoo Island can fill up; zoo servers turn extras away themselves.
	ZooPlayers = 6,
	-- The default billboard photo (isometric): camera direction from the zoo's middle.
	PhotoYaw = 45,
	PhotoPitch = 35,
}

-- Background music (client/World/Music.luau): Cam's royalty-free pack "Towball's Crossing
-- Deluxe!" (credit the artist in the game description: see Credit). Each part of the day has
-- its own tracks, chosen to match the hour; they play shuffled, with a gap between tracks,
-- and crossfade when the time of day moves on. All 10 are uploaded to Cam's account (15 Dec).
-- To add a track: upload it (Asset Manager > Import), paste its id. Id 0 = skipped. Players
-- can turn music off in Settings.
Config.Music = {
	Volume = 0.35,
	FadeSeconds = 4,
	GapSeconds = 6, -- quiet between tracks
	Periods = {
		{
			Name = "Morning", From = 5.5, To = 11,
			Tracks = {
				{ File = "Deluxe Loopable/02 Enjoying the Sunrise (Loopable Version).mp3", Id = 119917592452580 },
				{ File = "Towball's Crossing/05 9am _ Towballs Crossing.mp3", Id = 112941783270363 },
			},
		},
		{
			Name = "Midday", From = 11, To = 15,
			Tracks = {
				{ File = "Towball's Crossing/08 Noon _ Towball's Crossing.mp3", Id = 76589582627222 },
				{ File = "Towball's Crossing/10 2pm _ Towball's Crossing.mp3", Id = 120442552831001 },
				{ File = "Deluxe Standard/03 Spring is in the Air!.mp3", Id = 128817561311316 },
			},
		},
		{
			Name = "Afternoon", From = 15, To = 19.5,
			Tracks = {
				{ File = "Deluxe Loopable/07 Afternoon Boredom (Loopable Version).mp3", Id = 132265043820565 },
				-- The 5pm track failed Roblox moderation twice (16 + 17 Dec: "Violation"), so Island
				-- Life from the same pack plays in its place (uploaded 17 Dec).
				{ File = "Deluxe Standard/04 Island Life.mp3", Id = 86630400752660 },
			},
		},
		{
			Name = "Night", From = 19.5, To = 5.5, -- wraps past midnight
			Tracks = {
				{ File = "Towball's Crossing/18 9pm _ Towball's Crossing.mp3", Id = 111318430036819 },
				{ File = "Towball's Crossing/21 Midnight _ Towball's Crossing.mp3", Id = 98880397250270 },
				{ File = "Deluxe Loopable/10 Goodnight and Sweet Dreams (Loopable Version).mp3", Id = 117419191775758 },
			},
		},
	} :: { { Name: string, From: number, To: number, Tracks: { { File: string, Id: number } } } },
	-- Credit line for the game description (required by the music licence).
	Credit = "Music: Towball's Crossing Deluxe! by Timothy Willis",
}

-- Day and night (client/World/DayNight.luau). Daytime (6:00-18:00) lasts DayMinutes of real
-- time and dusk-night-dawn NightMinutes. Everyone in a server sees the same time.
Config.DayNight = {
	Enabled = false, -- Cam (16 Dec): the zoo is always daytime. The clock still runs for the music.
	DayMinutes = 14,
	NightMinutes = 6,
	FixedHour = 14, -- used when Enabled is false
}

-- Land the player can buy to grow the zoo (src/shared/ZooAreas.luau has the layout).
-- Each area adds 4 enclosure plots. Prices from the simulator.
Config.Areas = {
	-- Cam, 30 Dec: every area costs double what it did (the first was 5,000, West Field 100,000,
	-- East Field 500,000), because Nikki's play-test found expanding too easy. In
	-- tools/economy_sim.py (real play earns about half the sim, so double these times):
	-- North ~20 min, West ~1.3 h, East ~3 h, Orchard ~11 h, and the last five after zone 20.
	North = 10_000,
	West = 200_000,
	East = 1_000_000,
	NorthWest = 12_400_000,
	NorthEast = 60_000_000,
	FarWest = 80_000_000,
	FarEast = 100_000_000,
	NorthFarWest = 130_000_000,
	NorthFarEast = 160_000_000,
} :: { [string]: number }

Config.Dev = {
	CoinButtons = { 1_000, 100_000, 10_000_000, 1_000_000_000 },
	-- Studio only: the build menu offers all 20 zone enclosures, not just the ones unlocked.
	AllEnclosures = false,
	-- Lines up every animal beside the zoo (Studio only) so you can walk round and inspect them.
	AnimalShowcase = false,
	-- Studio only: start the test as Zoo Island (the visiting hub) instead of your zoo.
	HubInStudio = false,
	-- Studio only: start the test as a TOUR of your own saved zoo, as a guest would see it
	-- while you're offline (look-only; bronze tokens and likes wait in ZooGifts for next time).
	TourInStudio = false,
	-- Studio only: show the "visit your friend's zoo?" card in your car park, as if you'd just
	-- joined a friend from Roblox (there's no friend to fly to, so Fly just says so).
	JoinAskInStudio = false,
	-- Studio only: act as if you own the Auto-roll game pass (it's free to test).
	AutoRollInStudio = true,
}

-- Collection book (Cam's plan, built 17 Dec): every animal a player has ever got, a page per
-- zone. Finding all 10 animals in a zone gives a reward worth this many of that zone's spins.
Config.Book = {
	RewardSpins = 25,
}

-- Christmas hats on every animal, visitor and Nikki (Cam, 25 Dec: "available for about 5 days"). They
-- come off by themselves at Until, in games that are already running too (World/ChristmasHats).
Config.Christmas = {
	Until = DateTime.fromUniversalTime(2026, 12, 30, 12).UnixTimestamp, -- 30 December, noon UTC
}

-- Enclosures that are water tanks (Cam, 20 Dec), by gacha zone: the water inside the glass.
Config.WaterTanks = {
	["13_CoralReef"] = {
		Depth = 6, -- studs; the glass walls are a little taller
		Colour = Color3.fromHex("1a8fd6"),
		Transparency = 0.72,
		Surface = Color3.fromHex("5cc8f5"),
		SurfaceTransparency = 0.82,
	},
} :: { [string]: { Depth: number, Colour: Color3, Transparency: number, Surface: Color3, SurfaceTransparency: number } }

return Config
