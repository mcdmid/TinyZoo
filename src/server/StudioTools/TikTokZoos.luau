--!strict
-- The zoos the TikTok footage is filmed in (Cam, 30 Dec), Studio only: see shared/StoreVideo.
-- They live in memory and are never saved.
--   TikTok1  beautiful: a blossom avenue, an autumn avenue, a water garden, a zen garden and a
--            tropical corner. Its enclosures are also the stages for shared/TikTokScenes.
--   TikTok2  quirky: a smiley and a heart made of paths, an army of bunny statues staring at one
--            lion, a street of toilets, a hedge maze, a candy avenue and a zoo of only frogs.
--   TikTok3  the store video's showcase zoo with an empty spot in the enclosures where crates
--            are opened.
-- As in FilmZoo, everything goes through the game's own rules, so any player could build these
-- (the blossom and candy pieces are the two decor packs), and anything refused is left out with
-- a warning.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local TikTokScenes = require(Shared:WaitForChild("TikTokScenes"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local FilmZoo = require(script.Parent:WaitForChild("FilmZoo"))

local TikTokZoos = {}

local AREAS = { "Starter", "North", "West", "East", "NorthWest", "NorthEast" }

type Pen = {
	Key: string, -- what TikTokScenes calls it
	Theme: string,
	At: { number }?, -- middle x, middle z, sign side; nil = the starter garden's next fixed one
	Animals: { string },
	Dress: { { any } }, -- { piece, X, Z, turn } in the enclosure's cells: X 0 = the back, Z 0 = the right
}

local function warnOff(what: string, why: any)
	warn(("[TikTokZoos] Left out %s: %s"):format(what, tostring(why)))
end

local rarityOf: { [string]: string } = {}
for _, a in AnimalCatalog do
	rarityOf[a.Id] = a.Rarity
end

-- The building kit: adds things to a save, checking each with the game's rules.
local function builder(data: any)
	local b = {}
	local function state()
		return ZooLand.FromData(data)
	end
	local count = 0
	local where: { [string]: any } = {}

	function b.Pen(p: Pen)
		count += 1
		local at = nil
		if p.At then
			local cx, cz = ZooLand.PlotCornerNear(p.At[1], p.At[2])
			local ok, why = ZooLand.CheckEnclosure(state(), cx, cz, p.At[3])
			if not ok then
				warnOff(p.Key, why)
				return
			end
			at = { X = cx, Z = cz, T = p.At[3] }
		end
		local items: { DecorKit.Item } = {}
		for _, d in p.Dress do
			local info = DecorKit.Info(p.Theme .. "_" .. d[1])
			if not info then
				warnOff(p.Theme .. "_" .. d[1], "no such piece")
				continue
			end
			local ok, level = DecorKit.Check(items, info, d[2], d[3], d[4] or 0)
			if ok then
				table.insert(items, { P = info.Name, X = d[2], Z = d[3], L = level :: number, T = d[4] or 0 })
			else
				warnOff(("%s in %s"):format(info.Name, p.Key), level)
			end
		end
		data.Plots[tostring(count)] = { Pen = p.Theme .. "_Enclosure", Animals = table.clone(p.Animals), Decor = items, At = at }
		for _, id in p.Animals do
			table.insert(data.Animals, { Id = id, Rarity = rarityOf[id] })
		end
		local centre = if at then ZooLand.PlotCentre(at) else ZooPlots.Centres[count]
		where[p.Key] = { N = count, X = centre.X, Z = centre.Z, T = if at then at.T else ZooPlots.Turns[count], Pen = p.Theme .. "_Enclosure" }
	end

	function b.Path(minX: number, maxX: number, minZ: number, maxZ: number, style: string)
		local s = state()
		for cx = minX, maxX do
			for cz = minZ, maxZ do
				local k = ZooLand.Key(cx, cz)
				if ZooLand.CheckPath(s, cx, cz, style, 0) then
					if not s.Paths[k] then
						table.insert(data.Paths, k)
						s.Paths[k] = true
					end
					data.PathStyle[k] = style
				end
			end
		end
	end

	-- A picture in path tiles, one letter a tile. The top row is furthest from the entrance.
	function b.Picture(cx: number, cz: number, rows: { string }, styles: { [string]: string })
		for j, row in rows do
			for i = 1, #row do
				local style = styles[string.sub(row, i, i)]
				if style then
					b.Path(cx + i - 1, cx + i - 1, cz + j - 1, cz + j - 1, style)
				end
			end
		end
	end

	function b.Decor(id: string, x: number, z: number, turn: number?)
		local info = ZooLand.DecorById[id]
		local ok, why = ZooLand.CheckDecor(state(), info, x, z)
		if ok then
			table.insert(data.ZooDecor, { P = id, X = x, Z = z, R = (turn or 0) % 360 })
		else
			warnOff(("%s at %g, %g"):format(id, x, z), why)
		end
	end

	function b.Strung(id: string, x: number, z: number, x2: number, z2: number)
		local ok, why = ZooLand.CheckSpan(state(), ZooLand.DecorById[id], x, z, x2, z2)
		if ok then
			table.insert(data.ZooDecor, { P = id, X = x, Z = z, R = 0, X2 = x2, Z2 = z2 })
		else
			warnOff(("%s at %g, %g"):format(id, x, z), why)
		end
	end

	-- turn: 0 faces +Z, 1 faces -X, 2 faces -Z, 3 faces +X.
	function b.Building(id: string, x: number, z: number, turn: number)
		local kind = Amenities.ById[id]
		local hx, hz = Amenities.CornerNear(kind, turn, x, z)
		local ok, why = ZooLand.CheckAmenity(state(), kind, hx, hz, turn)
		if ok then
			table.insert(data.Amenities, { K = id, X = hx, Z = hz, T = turn })
		else
			warnOff(("%s at %g, %g"):format(id, x, z), why)
		end
	end

	function b.Done()
		Workspace:SetAttribute("FilmPlan", HttpService:JSONEncode({ Pens = where }))
	end
	return b
end

local function blank(data: any)
	data.Coins = 250_000
	data.ZooCode = "BK7RT"
	data.Settings.MusicVol = 0 -- Cam adds the sound on TikTok
	data.MetKeeper, data.TicketOffice, data.UsedBuild = true, true, true
	data.UnlockedZones = { "Garden" }
	data.Areas = table.clone(AREAS)
	data.GiftDay = os.time() // 86400
	data.Tips = { Gift = true, Passport = true, AutoRoll = true, Toilets = true }
end

-- Beautiful --------------------------------------------------------------------

-- An avenue across an area, with trees and lamps along both sides and enclosures behind them.
-- middle: x of the area's middle. z: the middle of the avenue.
local function avenue(b: any, middle: number, z: number, style: string, trees: { string }, small: { string })
	local cz = math.floor(z / 5 + 0.5)
	b.Path((middle - 42.5) // 5, (middle + 42.5) // 5 - 1, cz - 1, cz, style)
	-- The way to each enclosure's front.
	for _, x in { middle - 20, middle + 20 } do
		local cx = x // 5
		b.Path(cx - 1, cx + 1, cz - 2, cz - 2, "Stepping")
		b.Path(cx - 1, cx + 1, cz + 1, cz + 1, "Stepping")
	end
	local n = 0
	for _, dx in { -39.5, -31, -9, 0, 9, 31, 39.5 } do
		for _, side in { -1, 1 } do
			n += 1
			b.Decor(trees[(n // 2) % #trees + 1], middle + dx, z + side * 7.3, if side < 0 then 180 else 0)
		end
	end
	n = 0
	for _, dx in { -35.2, -26.5, -13, -4.5, 4.5, 13, 26.5, 35.2 } do
		for _, side in { -1, 1 } do
			n += 1
			b.Decor(small[n % #small + 1], middle + dx, z + side * 6.4, if side < 0 then 180 else 0)
		end
	end
end

local function beautiful(data: any)
	blank(data)
	local b = builder(data)
	-- The starter garden's four fixed enclosures come first.
	b.Pen({ Key = "Garden", Theme = "Garden", Animals = { "Peacock", "GardenFrog", "PetalTailHummingbird" }, Dress = { { "Tree", 0, 3 }, { "Flowers", 0, 0 }, { "Carrots", 0, 1.4 }, { "Hutch", 0, 1.6, 1 } } })
	b.Pen({ Key = "FairyGlade", Theme = "FairyGlade", Animals = { "Unicorn", "MushroomSprite" }, Dress = { { "Flowers", 0, 0 }, { "Flowers", 0, 4 } } })
	b.Pen({ Key = "Pond", Theme = "Pond", Animals = { "Axolotl", "OtterPup" }, Dress = { { "Reeds", 0, 0 }, { "Reeds", 0, 4 }, { "Flowers", 1.2, 4 }, { "Flowers", 3.6, 0 } } })
	b.Pen({ Key = "DinoValley", Theme = "DinoValley", Animals = { "TRex", "Compy" }, Dress = { { "Fern", 0, 0 }, { "Fern", 0, 4 } } })

	-- East: blossom.
	b.Pen({ Key = "Bamboo", Theme = "BambooForest", At = { 62.5, -52.5, 3 }, Animals = { "GiantPanda", "RedPanda" }, Dress = { { "Den", 2, 4, 3 }, { "Bamboo", 0, 0 }, { "Flowers", 0, 2 } } })
	b.Pen({ Key = "Farm", Theme = "Farm", At = { 102.5, -52.5, 3 }, Animals = { "HighlandCow", "PeepTheChick" }, Dress = { { "Trough", 0, 0 }, { "Tufts", 0, 4 } } })
	b.Pen({ Key = "Garden2", Theme = "Garden", At = { 62.5, -7.5, 1 }, Animals = { "SunflowerOwl", "PipTheRobin" }, Dress = { { "Tree", 0, 3 }, { "Flowers", 0, 0 } } })
	b.Pen({ Key = "FairyGlade2", Theme = "FairyGlade", At = { 102.5, -7.5, 1 }, Animals = { "ToadstoolTortoise", "MushroomSprite" }, Dress = { { "Flowers", 0, 0 } } })
	-- West: autumn.
	b.Pen({ Key = "Woodland", Theme = "Woodland", At = { -62.5, -52.5, 3 }, Animals = { "Lynx", "FoxKit" }, Dress = { { "Den", 1, 2, 3 }, { "Tree", 0, 3 }, { "Stump", 0, 0 }, { "LeafPile", 3.4, 4 } } })
	b.Pen({ Key = "Outback", Theme = "Outback", At = { -102.5, -52.5, 3 }, Animals = { "Quokka", "Koala" }, Dress = { { "Tufts", 0, 0 }, { "Tufts", 0, 4 } } })
	b.Pen({ Key = "Savanna", Theme = "Savanna", At = { -62.5, -7.5, 1 }, Animals = { "Lion", "Meerkat" }, Dress = { { "Acacia", 0, 3 }, { "Tufts", 0, 0 } } })
	b.Pen({ Key = "Farm2", Theme = "Farm", At = { -102.5, -7.5, 1 }, Animals = { "PumpkinPony", "WoollyLamb" }, Dress = { { "Trough", 0, 0 }, { "Tufts", 0, 4 } } })
	-- North: the water garden.
	b.Pen({ Key = "CoralReef", Theme = "CoralReef", At = { 27.5, -82.5, 2 }, Animals = { "WhaleShark", "Clownfish", "Dolphin" }, Dress = {} })
	b.Pen({ Key = "Swamp", Theme = "Swamp", At = { -27.5, -82.5, 0 }, Animals = { "Capybara", "Flamingo" }, Dress = { { "Reeds", 0, 0 }, { "Reeds", 0, 4 } } })
	b.Pen({ Key = "Seashore", Theme = "Seashore", At = { 27.5, -117.5, 2 }, Animals = { "SeaOtter", "HarbourSeal" }, Dress = { { "Palm", 0, 3 } } })
	b.Pen({ Key = "Pond2", Theme = "Pond", At = { -27.5, -117.5, 0 }, Animals = { "LilyPadTurtle", "MandarinDuck" }, Dress = { { "Reeds", 0, 0 }, { "Pool", 1, 1 }, { "Pool", 1, 2 }, { "Pool", 2, 1 }, { "Pool", 2, 2 }, { "Pool", 3, 2 }, { "LilyPad", 1, 1 } } })
	-- North west: the zen garden.
	b.Pen({ Key = "MountainTop", Theme = "Mountain", At = { -62.5, -122.5, 3 }, Animals = { "SnowLeopard" }, Dress = { { "Climb", 2, 2 }, { "Climb", 1, 2 }, { "Climb", 1, 2 }, { "Snowballs", 0, 4 }, { "Flowers", 0, 0 } } })
	b.Pen({ Key = "Mountain", Theme = "Mountain", At = { -102.5, -122.5, 3 }, Animals = { "Llama", "Pika" }, Dress = { { "Pine", 0, 3 }, { "Flowers", 0, 0 } } })
	b.Pen({ Key = "Bamboo2", Theme = "BambooForest", At = { -62.5, -77.5, 1 }, Animals = { "RedPanda", "MandarinDuck" }, Dress = { { "Bamboo", 0, 3 }, { "StoneLantern", 0, 0 } } })
	b.Pen({ Key = "IceAge", Theme = "IceAge", At = { -102.5, -77.5, 1 }, Animals = { "WoollyMammoth" }, Dress = { { "Snowballs", 0, 4 } } })
	-- North east: tropical.
	b.Pen({ Key = "Desert", Theme = "Desert", At = { 62.5, -122.5, 3 }, Animals = { "SandCat", "Armadillo" }, Dress = { { "Cactus", 0, 4 }, { "Cactus", 0, 0 }, { "Rock", 0, 2 } } })
	b.Pen({ Key = "Jungle", Theme = "Jungle", At = { 102.5, -122.5, 3 }, Animals = { "Orangutan", "Toucan" }, Dress = { { "Palm", 0, 3 }, { "Bush", 0, 0 } } })
	b.Pen({ Key = "Seashore2", Theme = "Seashore", At = { 62.5, -77.5, 1 }, Animals = { "Manatee", "Puffin" }, Dress = { { "Palm", 0, 3 } } })
	b.Pen({ Key = "Jungle2", Theme = "Jungle", At = { 102.5, -77.5, 1 }, Animals = { "OrchidParrot", "Sloth" }, Dress = { { "Palm", 0, 3 }, { "Flowers", 0, 0 } } })

	b.Path(-2, 1, -27, 4, "Stone") -- the main path
	b.Path(-8, 7, -7, -6, "Stone")
	b.Path(-8, 7, -21, -20, "Stone")
	for _, x in { 47.3, 78, 117.7 } do
		b.Strung("Dec_StringLights", x, -36, x, -24)
	end
	avenue(b, 82.5, -30, "Stone", { "Dec_BlossomTree" }, { "Planter", "Dec_BlossomLantern", "Lamp" })
	avenue(b, -82.5, -30, "Brick", { "Dec_AutumnMaple" }, { "Planter", "Lamp", "Dec_Toadstools", "Dec_MossyRocks" })
	avenue(b, -82.5, -100, "Boardwalk", { "Dec_BlossomTree", "Dec_PineTree" }, { "Dec_BambooClump", "Dec_StoneLantern" })
	avenue(b, 82.5, -100, "Boardwalk", { "Dec_PalmTree" }, { "Dec_TikiTorches", "Dec_FloweringBush" })
	-- The water garden, along the main path.
	for _, z in { -75, -87, -112, -124 } do
		for _, side in { -1, 1 } do
			b.Decor("Dec_LilyPond", side * 11.6, z, if side < 0 then 90 else 270)
		end
	end
	for _, z in { -67, -94.5, -105.5, -131 } do
		for _, side in { -1, 1 } do
			b.Decor("Dec_WeepingWillow", side * 12.2, z, 0)
		end
	end
	b.Decor("Dec_RockWaterfall", 0, -131, 180)
	-- The lawns by the entrance.
	for _, side in { -1, 1 } do
		local tree = if side > 0 then "Dec_BlossomTree" else "Dec_AutumnMaple"
		for _, x in { 45, 60, 104, 119 } do
			b.Decor(tree, side * x, 18, 0)
		end
		b.Decor(if side > 0 then "Dec_WateringCanFountain" else "Fountain", side * 82.5, 15, 180)
		b.Decor("Dec_PicnicBlanket", side * 70, 14, 0)
		b.Decor("Dec_SunflowerBox", side * 95, 13, 0)
	end
	b.Strung("Dec_Bunting", -9.65, 3, 9.65, 3)
	b.Building("IceCream", 45, -57.5, 0)
	b.Building("PopcornCart", -45, -57.5, 0)
	b.Building("Toilets", 45, -7.5, 1)
	b.Building("CleanerShed", -45, -7.5, 3)
	b.Done()
end

-- Quirky -----------------------------------------------------------------------

local SMILEY = {
	"....ooooo....",
	"..ooooooooo..",
	".ooooooooooo.",
	".ooxoooooxoo.",
	"oooxoooooxooo",
	"oooxoooooxooo",
	"ooooooooooooo",
	"ooxoooooooxoo",
	"oooxoooooxooo",
	".oooxxxxxooo.",
	".ooooooooooo.",
	"..ooooooooo..",
	"....ooooo....",
}
local HEART = {
	"..rrr...rrr..",
	".rrrrr.rrrrr.",
	"rrwwrrrrrrrrr",
	"rrwrrrrrrrrrr",
	"rrrrrrrrrrrrr",
	"rrrrrrrrrrrrr",
	".rrrrrrrrrrr.",
	"..rrrrrrrrr..",
	"...rrrrrrr...",
	"....rrrrr....",
	".....rrr.....",
	"......r......",
}
-- # = a hedge. The way in is at the bottom of the picture (the entrance side), the way out at the top.
local MAZE = {
	"######.######",
	"#...#...#...#",
	"#.#.###.#.#.#",
	"#.#.....#.#.#",
	"#.#####.#.#.#",
	"#.....#...#.#",
	"#####.#####.#",
	"#.....#.....#",
	"#####.#######",
}

local function quirky(data: any)
	blank(data)
	local b = builder(data)
	b.Pen({ Key = "Frogs1", Theme = "Garden", Animals = { "GardenFrog", "GardenFrog", "GardenFrog", "GardenFrog" }, Dress = { { "Tree", 0, 3 } } })
	b.Pen({ Key = "Frogs2", Theme = "Jungle", Animals = { "TreeFrog", "TreeFrog", "TreeFrog", "TreeFrog" }, Dress = { { "Palm", 0, 3 } } })
	b.Pen({ Key = "Frogs3", Theme = "Pond", Animals = { "SpottyToad", "MossyFrog", "SpottyToad", "MossyFrog" }, Dress = { { "Reeds", 0, 4 } } })
	b.Pen({ Key = "Frogs4", Theme = "Swamp", Animals = { "Toad", "Toad", "Toad", "Toad" }, Dress = { { "Reeds", 0, 4 } } })
	b.Pen({ Key = "Lion", Theme = "Savanna", At = { 82.5, -7.5, 1 }, Animals = { "Lion" }, Dress = { { "Acacia", 0, 3 } } })

	b.Path(-2, 1, -27, 4, "Paving")
	b.Path(-25, 24, -7, -6, "Paving")
	b.Path(-8, 7, -21, -20, "Paving")

	-- East: every bunny is looking at the lion.
	for _, z in { -40, -47, -54, -61 } do
		for i = -4, 4 do
			b.Decor("Dec_BunnyTopiary", 82.5 + i * 7, z, 180)
		end
	end
	-- North: the street of toilets.
	for _, z in { -70, -80, -90, -110, -120, -130 } do
		b.Building("Toilets", -12.5, z, 3)
		b.Building("Toilets", 12.5, z, 1)
	end
	b.Decor("Fountain", 0, -128, 0)

	-- North east and north west: pictures to see from the sky, with a way in for visitors.
	b.Path(8, 10, -21, -20, "Paving")
	b.Path(-11, -9, -21, -20, "Paving")
	b.Picture(10, -26, SMILEY, { o = "Brick", x = "Stone" })
	b.Picture(-23, -26, HEART, { r = "Terracotta", w = "Stone" })

	-- West front: the maze.
	for j, row in MAZE do
		for i = 1, #row do
			local cx, cz = -24 + i, -5 + j
			if string.sub(row, i, i) == "#" then
				b.Decor("Dec_BoxHedge", (cx + 0.5) * 5, (cz + 0.5) * 5, 0)
			else
				b.Path(cx, cx, cz, cz, "Stepping")
			end
		end
	end
	b.Path(-17, -17, -5, -5, "Stepping")

	-- West back: the candy avenue.
	b.Path(-25, -9, -11, -10, "Terracotta")
	b.Path(-9, -9, -9, -8, "Terracotta")
	for i = 0, 7 do
		for _, side in { -1, 1 } do
			b.Decor("Dec_LollipopTree", -121 + i * 10.5, -50 + side * 7.6, 0)
			if i < 7 then
				b.Decor(if i % 3 == 0 then "Dec_GumdropBushes" elseif i % 3 == 1 then "Dec_CandyCaneLamp" else "Dec_CupcakeSeat", -115.75 + i * 10.5, -50 + side * 7.6, if side < 0 then 180 else 0)
			end
		end
	end
	for _, x in { -105, -74 } do
		b.Decor("Dec_DonutArch", x, -50, 90)
	end
	b.Done()
end

-- Crates -----------------------------------------------------------------------

local function crates(data: any)
	FilmZoo.Fill(data)
	data.Coins = 5_000_000 -- enough for every spin
	-- The Bamboo Grove the store video builds on camera.
	data.Plots["40"] = { Pen = FilmZoo.Bamboo, Animals = {}, Decor = FilmZoo.Dress("BambooForest"), At = FilmZoo.BambooAt }
	local where = {}
	for _, drop in TikTokScenes.Drops do
		for key, plot in data.Plots do
			if plot.Pen == drop.Theme .. "_Enclosure" and not where[drop.Name] then
				local animals = {}
				for _, id in plot.Animals do
					if #drop.Ids == 1 and rarityOf[id] ~= "Legendary" and #animals < 2 then
						table.insert(animals, id)
					end
				end
				plot.Animals = animals
				local n = tonumber(key) :: number
				local centre = if plot.At then ZooLand.PlotCentre(plot.At) else ZooPlots.Centres[n]
				where[drop.Name] = { N = n, X = centre.X, Z = centre.Z, T = if plot.At then plot.At.T else ZooPlots.Turns[n], Pen = plot.Pen }
			end
		end
	end
	Workspace:SetAttribute("FilmPlan", HttpService:JSONEncode({ Pens = where }))
end

-- mode: a value of StoreVideo.Mode().
function TikTokZoos.Fill(data: any, mode: string): any
	if mode == "TikTok1" then
		beautiful(data)
	elseif mode == "TikTok2" then
		quirky(data)
	else
		crates(data)
	end
	return data
end

-- What the next crate opened in this zone holds (GachaService), or nil once it's had them all.
local opened: { [string]: number } = {}
function TikTokZoos.NextDrop(zone: string): string?
	for _, drop in TikTokScenes.Drops do
		if PenCatalog.ById[drop.Theme .. "_Enclosure"].Zone == zone then
			opened[zone] = (opened[zone] or 0) + 1
			return drop.Ids[opened[zone]]
		end
	end
	return nil
end

return TikTokZoos
