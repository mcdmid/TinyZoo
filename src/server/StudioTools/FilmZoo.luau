--!strict
-- The showcase zoo for the store page video (Cam, 24 Dec). Studio only: it's used while
-- shared/StoreVideo is on (PlayerData), lives in memory and is never saved.
--
-- It's a zoo any player could build: every path, enclosure and decoration goes through the
-- game's own rules (ZooLand, DecorKit), and anything they'd refuse is left out with a warning.
-- The Bamboo Grove isn't built here: the video builds it on camera (BambooAt).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local ZooCard = require(Shared:WaitForChild("ZooCard"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))

local FilmZoo = {}

-- Where the video places the Bamboo Grove (corner cell and sign side), east of the garden.
FilmZoo.BambooAt = { X = 10, Z = -5, T = 1 }
FilmZoo.Bamboo = "BambooForest_Enclosure"
-- The path tiles it lays on camera first, beside that spot, from the avenue inwards.
FilmZoo.Lane = { { 9, -5 }, { 9, -4 }, { 9, -3 }, { 9, -2 }, { 9, -1 } }

local AREAS = { "Starter", "North", "West", "East", "NorthWest", "NorthEast" }

-- Placed enclosures: zone, middle x, middle z, sign side (1 = -Z, 3 = +Z, 0 = +X, 2 = -X).
local PENS: { { any } } = {
	{ "Savanna", -62.5, -12.5, 1 }, { "Farm", -97.5, -12.5, 1 },
	{ "Jungle", -62.5, -47.5, 3 }, { "Desert", -97.5, -47.5, 3 },
	{ "CoralReef", 62.5, -47.5, 3 }, { "Seashore", 97.5, -12.5, 1 }, { "Arctic", 97.5, -47.5, 3 },
	{ "Mountain", -22.5, -82.5, 0 }, { "Woodland", 22.5, -82.5, 2 },
	{ "SkyIslands", -22.5, -117.5, 0 }, { "IceAge", 22.5, -117.5, 2 },
	{ "NightHouse", -62.5, -82.5, 1 }, { "Swamp", -97.5, -82.5, 1 },
	{ "Outback", -62.5, -117.5, 3 }, { "Volcano", -97.5, -117.5, 3 },
	{ "Garden", 62.5, -82.5, 1 }, { "Farm", 97.5, -82.5, 1 },
	{ "DinoValley", 62.5, -117.5, 3 }, { "Savanna", 97.5, -117.5, 3 },
}
-- The starter garden's four fixed enclosures.
local STARTER = { "Garden", "FairyGlade", "Pond", "DinoValley" }

local function warnOff(what: string, why: any)
	warn(("[FilmZoo] Left out %s: %s"):format(what, tostring(why)))
end

-- One animal of each of the four best rarities; `second` picks others for a zone's second pen.
local function residents(zone: string, second: boolean): { string }
	local by: { [string]: { string } } = {}
	for _, a in AnimalCatalog do
		if a.Zone == zone then
			by[a.Rarity] = by[a.Rarity] or {}
			table.insert(by[a.Rarity], a.Id)
		end
	end
	if second then
		return { by.Rare[2], by.Uncommon[2], by.Uncommon[3], by.Common[2] }
	end
	return { by.Legendary[1], by.Epic[1], by.Rare[1], by.Common[1] }
end

-- Dresses an enclosure with its own zone's pieces: the tall things along the back (X = 0),
-- little ones at the front, so visitors and the camera see in.
local function dress(theme: string, seed: number): { DecorKit.Item }
	local rng = Random.new(seed)
	local items: { DecorKit.Item } = {}
	local function put(short: string, x: number, z: number, turn: number): boolean
		local info = DecorKit.Info(theme .. "_" .. short)
		if not info then
			return false
		end
		local ok, level = DecorKit.Check(items, info, x, z, turn)
		if ok then
			table.insert(items, { P = info.Name, X = x, Z = z, L = level :: number, T = turn })
		end
		return ok
	end
	put("Platform", 0, 0, 0)
	put("Den", 0, 4, 1)
	put("Climb", 0, 3, 0)
	put("ClimbHalf", 0, 2, 0)
	if theme == "Pond" then
		for _, c in { { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 2 }, { 3, 3 }, { 1, 3 } } do
			put("Pool", c[1], c[2], 0)
		end
	end
	local tall: { DecorKit.Info }, little: { DecorKit.Info } = {}, {}
	for _, info in DecorKit.ForTheme(theme) do
		if info.Kind == "Prop" then
			table.insert(tall, info)
		elseif info.Kind == "Decor" then
			table.insert(little, info)
		end
	end
	-- Trees in the corners, other props along the sides.
	local corners = { { 3, 3.6 }, { 3.2, -0.1 }, { 1.4, 3.8 } }
	for i, info in tall do
		local at = corners[(i - 1) % #corners + 1]
		local w, d = DecorKit.Footprint(info, 0)
		local short = info.Short:gsub(" (%l)", string.upper)
		put(short, math.clamp(at[1], 0, 5 - w), math.clamp(at[2], 0, 5 - d), rng:NextInteger(0, 3))
	end
	for i = 1, 6 do
		if #little > 0 then
			local info = little[(i - 1) % #little + 1]
			put(info.Name:sub(#theme + 2), rng:NextNumber(1, 4), rng:NextNumber(0, 4), rng:NextInteger(0, 3))
		end
	end
	return items
end
FilmZoo.Dress = dress

function FilmZoo.Fill(data: any): any
	data.Coins = 250_000
	data.ZooCode = "BK7RT" -- no likes: a made-up count would look like real popularity. The code is the travel menu's own example code
	data.Settings.MusicVol = 0 -- the music is added in the edit
	data.MetKeeper, data.TicketOffice, data.UsedBuild = true, true, true
	data.UnlockedZones = { "Garden" }
	data.Areas = table.clone(AREAS)
	data.GiftDay = os.time() // 86400
	data.Tips = { Gift = true, Passport = true, AutoRoll = true, Toilets = true }
	local function state()
		return ZooLand.FromData(data)
	end

	-- Paths: pale stone avenues, with stepping stones between the rows.
	local function path(minX: number, maxX: number, minZ: number, maxZ: number, style: string)
		local s = state()
		for cx = minX, maxX do
			for cz = minZ, maxZ do
				local k = ZooLand.Key(cx, cz)
				if not s.Paths[k] and ZooLand.CheckPath(s, cx, cz, style, 0) then
					table.insert(data.Paths, k)
					data.PathStyle[k] = style
					s.Paths[k] = true
				end
			end
		end
	end

	local seen: { [string]: boolean } = {}
	local function stock(theme: string, at: any, n: number)
		local pen = PenCatalog.ById[theme .. "_Enclosure"]
		local animals = residents(pen.Zone, seen[theme] == true)
		seen[theme] = true
		data.Plots[tostring(n)] = { Pen = pen.Id, Animals = animals, Decor = dress(theme, n), At = at }
		for _, id in animals do
			table.insert(data.Animals, { Id = id, Rarity = "Common" })
		end
	end
	for i, theme in STARTER do
		stock(theme, nil, i)
	end
	for i, p in PENS do
		local cx, cz = ZooLand.PlotCornerNear(p[2], p[3])
		local ok, why = ZooLand.CheckEnclosure(state(), cx, cz, p[4])
		if ok then
			stock(p[1], { X = cx, Z = cz, T = p[4] }, 4 + i)
		else
			warnOff(p[1], why)
		end
	end
	path(-25, 24, -7, -6, "Stone") -- the front avenue
	path(-2, 1, -27, 4, "Stone") -- the main path, over the garden's dirt
	path(-25, 24, -21, -20, "Stone") -- the back avenue
	path(-17, -16, -19, -8, "Stepping")
	path(15, 16, -19, -8, "Stepping")
	-- The two lawns either side of the entrance.
	path(9, 24, 1, 1, "Stepping")
	path(-25, -10, 1, 1, "Stepping")
	path(8, 9, 1, 1, "Stepping") -- the video lays the rest on camera (Lane)
	path(-10, -9, -5, 1, "Stepping")

	local function building(k: string, x: number, z: number, turn: number)
		local kind = Amenities.ById[k]
		local hx, hz = Amenities.CornerNear(kind, turn, x, z)
		local ok, why = ZooLand.CheckAmenity(state(), kind, hx, hz, turn)
		if ok then
			table.insert(data.Amenities, { K = k, X = hx, Z = hz, T = turn })
		else
			warnOff(k, why)
		end
	end
	-- Food and drink in the gaps along the avenues, facing the path. Turn 2 faces -Z.
	building("BurgerShack", 80, -17.5, 2)
	building("SmoothieHut", 80, -42.5, 0)
	building("SnackStall", -80, -17.5, 2)
	building("BubbleTea", -77.5, -39, 0)
	building("IceCream", -82.5, -39, 0)
	building("PizzaVan", 45, -40, 0)
	building("PopcornCart", -42.5, -38, 0)
	building("Lemonade", -47.5, -38, 0)
	building("CocoaKiosk", 80, -89, 2)
	building("Toilets", -80, -87.5, 2)
	building("Toilets", 117.5, -40, 0)
	building("CleanerShed", 117.5, -20, 2)
	building("CleanerShed", -117.5, -20, 2)
	building("Toilets", -117.5, -40, 0)

	-- Quiet: whether to skip the warning (scattered planting tries lots of spots).
	local function decor(id: string, x: number, z: number, turn: number?, quiet: boolean?): boolean
		local info = ZooLand.DecorById[id]
		if not info then
			warnOff(id, "no such piece")
			return false
		end
		local ok, why = ZooLand.CheckDecor(state(), info, x, z)
		if ok then
			table.insert(data.ZooDecor, { P = id, X = x, Z = z, R = (turn or 0) % 360 })
		elseif not quiet then
			warnOff(("%s at %g, %g"):format(id, x, z), why)
		end
		return ok
	end
	local function span(id: string, x: number, z: number, x2: number, z2: number)
		local ok, why = ZooLand.CheckSpan(state(), ZooLand.DecorById[id], x, z, x2, z2)
		if ok then
			table.insert(data.ZooDecor, { P = id, X = x, Z = z, R = 0, X2 = x2, Z2 = z2 })
		else
			warnOff(("%s at %g, %g"):format(id, x, z), why)
		end
	end

	-- Lights and bunting across the avenues and the main path.
	for _, z in { -10, -50, -80, -115 } do
		span("Dec_StringLights", -7.5, z, 7.5, z)
	end
	span("Dec_Bunting", -7.5, 5, 7.5, 5)
	for _, x in { -80, -45, 45, 80 } do
		span(if math.abs(x) == 80 then "Dec_Bunting" else "Dec_StringLights", x, -35, x, -25)
		span("Dec_StringLights", x, -105, x, -95)
	end
	-- Lamps down both sides.
	for _, x in { -76.5, -49, -40, 40, 49, 76.5, 111.5, -111.5 } do
		if x ~= 49 then -- it would stand in front of the Bamboo Grove
			decor("Lamp", x, -26.2, 0, true)
		end
		decor("Lamp", x, -96.2, 0, true)
		decor("Lamp", x, -103.8, 0, true)
	end
	-- Blossom and colour in the gaps beside the enclosures.
	for _, side in { -1, 1 } do
		-- East of the garden, they leave room for the path the video lays.
		local gap = if side == 1 then 42 else 44.5
		decor("Dec_BlossomTree", side * gap, -17, 0, true)
		decor("Dec_BlossomTree", side * 44.5, -56, 90, true)
		decor("Dec_TulipPlanter", side * gap, -9, 0, true)
		decor("Dec_BlossomLantern", side * (gap + 0.5), -4, 0, true)
		decor("Dec_AutumnMaple", side * 116, -55, 0, true)
		decor("Dec_BlossomTree", side * 116, -8, 0, true)
		decor("Dec_FloweringBush", side * 78, -54, 0, true)
		decor("Dec_BunnyTopiary", side * 80, -5, 180, true)
		decor("Dec_FloweringBush", side * 45, -75, 0, true)
		decor("Dec_PineTree", side * 45, -85, 0, true)
		decor("Dec_PineTree", side * 116, -80, 0, true)
		decor("Dec_BlossomTree", side * 80, -112, 0, true)
		decor("Dec_WeepingWillow", side * 116, -118, 0, true)
		decor("Dec_AutumnMaple", side * 45, -115, 0, true)
		decor("Dec_StoneLantern", side * 82, -72, 0, true)
		-- The lawns by the entrance: little gardens to sit in.
		decor("Fountain", side * 62, 15, 0, true)
		decor("Dec_BlossomTree", side * 50, 19, 0, true)
		decor("Dec_BlossomTree", side * 75, 19, 90, true)
		decor("Dec_FlowerArch", side * 45, 11.5, 0, true)
		decor("Dec_ParasolTable", side * 88, 14, 0, true)
		decor("Dec_PicnicBlanket", side * 101, 15, 0, true)
		decor("Dec_LilyPond", side * 114, 15, 0, true)
		decor("Dec_BlossomSwingTree", side * 97, 3.5 + 19, 0, true)
		decor("Dec_SunflowerBox", side * 70, 11.5, 0, true)
		decor("Dec_TulipPlanter", side * 54, 11.5, 0, true)
		decor("Dec_RockWaterfall", side * 119, 22, 0, true)
		decor("Dec_BlossomTree", side * 107, 21, 0, true)
		decor("Planter", side * 82, 2.8, 0, true)
		decor("Planter", side * 60, 2.8, 0, true)
		decor("Planter", side * 95, 2.8, 0, true)
	end
	decor("Dec_BalloonCart", 34, -29, 90, true)
	decor("Dec_BalloonCart", -34, -31, 90, true)
	decor("Dec_WishingWell", 30, 12, 180, true)
	decor("Dec_WateringCanFountain", -30, 12, 180, true)
	decor("Dec_BlossomBunny", 30, 21, 0, true)
	decor("Dec_BlossomTree", -30, 22, 0, true)
	decor("Dec_FlowerCart", 15, 8, 30, true)
	decor("Dec_Signpost", -15, 8, -20, true)
	-- Hedges, bushes and flowers scattered over the grass that's left.
	local rng = Random.new(24)
	local scatter = { "Dec_FloweringBush", "Planter", "Dec_TulipPlanter", "Dec_PinwheelBed", "Dec_FloweringBush", "Dec_MossyRocks", "Dec_BoxHedge", "Dec_BlossomTree" }
	for _ = 1, 900 do
		if #data.ZooDecor >= 185 then
			break -- room for what the video places
		end
		local x, z = rng:NextNumber(-124, 124), rng:NextNumber(-134, 25)
		local cx, cz = ZooLand.CellOf(x, z)
		local s = state()
		local open = true
		for dx = -1, 1 do
			for dz = -1, 1 do
				local k = ZooLand.Key(cx + dx, cz + dz)
				if s.Paths[k] and (s.PathStyles[k] == "Stone" or (dx == 0 and dz == 0)) then
					open = false
				end
			end
		end
		-- Nothing in the way of the Bamboo Grove, or on the paths.
		local b = FilmZoo.BambooAt
		if cx >= b.X - 2 and cx <= b.X + 5 and cz >= b.Z - 1 and cz <= b.Z + 5 then
			open = false
		end
		if open and ZooLand.StarterCells[ZooLand.Key(cx, cz)] ~= "Path" then
			decor(scatter[rng:NextInteger(1, #scatter)], math.floor(x), math.floor(z), 90 * rng:NextInteger(0, 3), true)
		end
	end
	-- What the camera script (client/World/Film) builds itself.
	Workspace:SetAttribute("FilmPlan", HttpService:JSONEncode({
		Pen = FilmZoo.Bamboo,
		At = FilmZoo.BambooAt,
		Lane = FilmZoo.Lane,
		Dress = dress("BambooForest", 9),
	}))
	return data
end

-- Zoo Island's billboards while filming: this showcase zoo, photographed from different spots
-- named after the game's own characters (not players), with no likes.
local PHOTOS: { { any } } = {
	{ "Nikki", Vector3.new(-26, 30, 22), Vector3.new(4, 3, -42) },
	{ "Puffbun", Vector3.new(30, 34, 8), Vector3.new(2, 3, -45) },
	{ "Red Panda", Vector3.new(-122, 40, 14), Vector3.new(-80, 3, -38) },
	{ "Whale Shark", Vector3.new(122, 40, 14), Vector3.new(78, 3, -40) },
	{ "Unicorn", Vector3.new(0, 44, -62), Vector3.new(0, 3, -112) },
	{ "Lion", Vector3.new(-120, 40, -62), Vector3.new(-80, 3, -106) },
	{ "Giant Panda", Vector3.new(120, 40, -62), Vector3.new(80, 3, -106) },
	{ "Peacock", Vector3.new(-40, 30, -62), Vector3.new(-80, 3, -20) },
	{ "Axolotl", Vector3.new(40, 30, -62), Vector3.new(84, 3, -20) },
	{ "T-Rex", Vector3.new(0, 30, 24), Vector3.new(0, 3, -30) },
}

-- base: a blank save to fill.
function FilmZoo.Cards(base: any): { ZooCard.Card }
	local data = FilmZoo.Fill(base)
	local centres, turns = table.clone(ZooPlots.Centres), table.clone(ZooPlots.Turns)
	for key, saved in data.Plots do
		if saved.At then
			local n = tonumber(key) :: number
			centres[n], turns[n] = ZooLand.PlotCentre(saved.At), saved.At.T
		end
	end
	local list = {}
	for i, photo in PHOTOS do
		local from: Vector3, to: Vector3 = photo[2], photo[3]
		local look = (to - from).Unit
		data.Photo = { from.X, from.Y, from.Z, look.X, look.Y, look.Z }
		table.insert(list, ZooCard.FromData(data, -i, photo[1], centres, turns))
	end
	return list
end

return FilmZoo
