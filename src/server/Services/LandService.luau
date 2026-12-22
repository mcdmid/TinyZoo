--!strict
-- The land round the zoo. Fields stretch out on every side (crops, trees, hay), and five areas
-- next to the zoo are for sale (ZooAreas, prices in Config.Areas). A field for sale has a
-- wooden fence round it and a For Sale sign at its gate; buying it lays plain zoo grass and
-- opens a gap in the zoo's edge. After that the player builds on it freely (ZooLand): the
-- path tiles they lay, and the lawn under placed enclosures, are swapped in here cell by cell.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local PathSet = require(Shared:WaitForChild("PathSet"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local IslandKit = require(script.Parent:WaitForChild("IslandKit"))
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local WoodSign = require(script.Parent:WaitForChild("WoodSign"))

local LandService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local landPrompt = remotes:WaitForChild("LandPrompt") :: RemoteEvent
local buyLand = remotes:WaitForChild("BuyLand") :: RemoteFunction

local GROUND = MapLayout.GroundHeight
-- The fields: everything from here to here is countryside, with invisible walls at the edge.
local WORLD = { MinX = -330, MaxX = 330, MinZ = -300, MaxZ = 170 }

local COLORS = {
	Grass = Color3.fromHex("7ccb5c"),
	GrassDark = Color3.fromHex("63b24a"),
	Soil = Color3.fromHex("a8744a"),
	SoilDark = Color3.fromHex("8f6040"),
	Wheat = Color3.fromHex("f1cf5c"),
	WheatDark = Color3.fromHex("dcb340"),
	Leafy = Color3.fromHex("66b85a"),
	Cabbage = Color3.fromHex("98dc72"),
	Wood = Color3.fromHex("c08549"),
	WoodDark = Color3.fromHex("8a5a33"),
	Hay = Color3.fromHex("f1cf5c"),
	Flower = { Color3.fromHex("ff9ec4"), Color3.fromHex("ffffff"), Color3.fromHex("ffd84d"), Color3.fromHex("8fb8ff") },
	Hedge = Color3.fromHex("3e8540"),
	HedgeLight = Color3.fromHex("4f9f4a"),
	Blossom = { Color3.fromHex("fff4f7"), Color3.fromHex("ff9ec4") },
}

local buildHedge: (parent: Instance, rng: Random) -> ()
local fieldsFolder: Folder
-- Scenery only for the view: field trees, beach palms and the islands at sea. It waits in
-- ReplicatedStorage and each device brings it in when it's running smoothly (Cam, 22 Dec;
-- client/World/Detail.luau). Nothing in here may matter to play or be bumped into.
local far: { [string]: Folder } = {}
local areasFolder: Folder
local areaModels: { [string]: Instance } = {}
-- The tile on each cell of bought land, so only cells that change are re-laid.
local cellTiles: { [string]: { Part: Instance?, Kind: string, Area: string } } = {}
local busy: { [Player]: boolean } = {}

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, collide: boolean?, shadow: boolean?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = collide == true
	part.CanTouch = false
	part.CanQuery = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.CastShadow = shadow ~= false
	part.Parent = parent
	return part
end

local function piece(parent: Instance, name: string, position: Vector3, turn: number): BasePart?
	local source = AssetLibrary.Get(name)
	if not source then
		return nil
	end
	local part = source:Clone()
	part.Anchored = true
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(90 * turn), 0)
	part.Parent = parent
	return part
end

local function tree(parent: Instance, rng: Random, x: number, z: number)
	local name = if rng:NextInteger(1, 3) == 1 then "Tree_Round_2" else "Tree_Round_1"
	local source = AssetLibrary.Get(name)
	if source then
		local part = source:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CFrame = CFrame.new(x, GROUND + part.Size.Y / 2, z) * CFrame.Angles(0, math.rad(90 * rng:NextInteger(0, 3)), 0)
		part.Parent = parent
	end
end

local function overlaps(r: ZooAreas.Rect, x: number, z: number, margin: number): boolean
	return x > r.MinX - margin and x < r.MaxX + margin and z > r.MinZ - margin and z < r.MaxZ + margin
end

-- Fields ------------------------------------------------------------------------------------

type Crop = { Rect: ZooAreas.Rect, Kind: string }
-- Patches of farmland round the zoo: rows of crops on brown soil. Rows run along Z.
local CROPS: { Crop } = {
	{ Rect = { MinX = -195, MaxX = -125, MinZ = 40, MaxZ = 100 }, Kind = "Wheat" },
	{ Rect = { MinX = -110, MaxX = -55, MinZ = 40, MaxZ = 100 }, Kind = "Cabbage" },
	{ Rect = { MinX = 55, MaxX = 120, MinZ = 40, MaxZ = 100 }, Kind = "Leafy" },
	{ Rect = { MinX = 135, MaxX = 195, MinZ = 40, MaxZ = 100 }, Kind = "Wheat" },
	{ Rect = { MinX = -200, MaxX = -90, MinZ = -235, MaxZ = -160 }, Kind = "Leafy" },
	{ Rect = { MinX = -60, MaxX = 60, MinZ = -235, MaxZ = -165 }, Kind = "Wheat" },
	{ Rect = { MinX = 90, MaxX = 200, MinZ = -235, MaxZ = -160 }, Kind = "Cabbage" },
}

local function buildCrop(parent: Instance, crop: Crop, rng: Random)
	local r = crop.Rect
	local w, d = r.MaxX - r.MinX, r.MaxZ - r.MinZ
	local cx, cz = (r.MinX + r.MaxX) / 2, (r.MinZ + r.MaxZ) / 2
	block(parent, "Soil", Vector3.new(w, 0.4, d), CFrame.new(cx, GROUND + 0.1, cz), COLORS.Soil)
	local color = if crop.Kind == "Wheat" then COLORS.Wheat elseif crop.Kind == "Cabbage" then COLORS.Cabbage else COLORS.Leafy
	local height = if crop.Kind == "Wheat" then 2.2 else 1.1
	local x = r.MinX + 2.5
	local i = 0
	while x < r.MaxX - 1 do
		i += 1
		local shade = if i % 2 == 0 then color else color:Lerp(Color3.new(0, 0, 0), 0.06)
		block(parent, "CropRow", Vector3.new(2.6, height, d - 3), CFrame.new(x, GROUND + 0.3 + height / 2, cz), shade)
		x += 5
	end
	if crop.Kind == "Wheat" then
		-- A few round-ish hay bales left out in the field.
		for _ = 1, 3 do
			local bx, bz = rng:NextNumber(r.MinX + 6, r.MaxX - 6), rng:NextNumber(r.MinZ + 6, r.MaxZ - 6)
			local turn = CFrame.Angles(0, rng:NextNumber(0, math.pi), 0)
			local base = CFrame.new(bx, GROUND + 1.9, bz) * turn
			block(parent, "HayBale", Vector3.new(4.2, 3.4, 3.4), base, COLORS.Hay)
			block(parent, "HayBaleBand", Vector3.new(0.4, 3.5, 3.5), base * CFrame.new(-1, 0, 0), COLORS.WheatDark)
			block(parent, "HayBaleBand", Vector3.new(0.4, 3.5, 3.5), base * CFrame.new(1, 0, 0), COLORS.WheatDark)
		end
	end
end

-- Farm pieces from the Scenery set (Cam, 18 Dec): a red barn and a windmill by the back
-- fields, scarecrows in the wheat and a rail fence along the front fields. Skipped until
-- Scenery_All.fbx is imported. Mesh name, X, Z, turn (degrees), clear radius, size multiplier.
local FARM: { { any } } = {
	{ "Farm_Barn", -262, -200, 90, 24, 1.6 },
	{ "Farm_Windmill", 262, -196, -90, 16, 1.8 },
	{ "Farm_Scarecrow", -160, 70, 20, 0, 1 },
	{ "Farm_Scarecrow", 165, 66, -15, 0, 1 },
	{ "Farm_Scarecrow", 0, -200, 0, 0, 1 },
}

local function placeScenery(parent: Instance, name: string, x: number, z: number, turn: number, grow: number): BasePart?
	local source = AssetLibrary.Find(name)
	if not source then
		return nil
	end
	local part = source:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.Size *= grow
	part.CFrame = CFrame.new(x, GROUND + part.Size.Y / 2, z) * CFrame.Angles(0, math.rad(turn), 0)
	part.Parent = parent
	return part
end

local function buildFarm(parent: Instance)
	for _, spot in FARM do
		placeScenery(parent, spot[1], spot[2], spot[3], spot[4], spot[6])
	end
	-- Rail fence along the far side of the front fields, one 10-stud run at a time.
	for _, crop in CROPS do
		local r = crop.Rect
		if r.MinZ > 0 then
			local x = r.MinX
			while x + 10 <= r.MaxX + 0.1 do
				placeScenery(parent, "Farm_Fence", x + 5, r.MaxZ + 2.5, 0, 1)
				x += 10
			end
		end
	end
end

-- The hedge round the biggest the zoo can grow (every area bought), joining the hedge
-- either side of the entrance arch. Built from plain blocks, not the TallHedge mesh: that
-- mesh is ~2,300 triangles per block and this hedge is ~250 blocks long, which would be
-- half a million triangles on a phone. This way it's one long solid block per straight run
-- (players can't jump it) plus a lumpy lighter top every 5 studs and a few blossoms, about
-- 300 simple parts in all.
local HEDGE_HEIGHT = 9 -- studs: taller than a jump (7.2), close to the entrance hedge
local HEDGE_RUNS: { { number } } = {
	-- x1, z1, x2, z2 along the middle of the hedge (2.5 studs outside the zoo's edge):
	-- one rectangle, with the starter map's own hedge and arch filling the front middle.
	{ -42.5, 27.5, -212.5, 27.5 },
	{ -212.5, 27.5, -212.5, -137.5 },
	{ -212.5, -137.5, 212.5, -137.5 },
	{ 212.5, -137.5, 212.5, 27.5 },
	{ 212.5, 27.5, 42.5, 27.5 },
}

buildHedge = function(parent: Instance, rng: Random)
	local hedge = Instance.new("Model")
	hedge.Name = "ZooHedge"
	for _, run in HEDGE_RUNS do
		local a, b = Vector3.new(run[1], GROUND, run[2]), Vector3.new(run[3], GROUND, run[4])
		local length = (b - a).Magnitude
		local along = (b - a).Unit
		local base = CFrame.lookAt((a + b) / 2, b)
		-- One solid block for the whole run (overlapping the corners so they close up).
		local body = block(hedge, "Hedge", Vector3.new(4.4, HEDGE_HEIGHT, length + 4.4), base + Vector3.new(0, HEDGE_HEIGHT / 2, 0), COLORS.Hedge, true)
		body.Material = Enum.Material.Grass -- leafy texture for free, no extra triangles
		-- Lumpy tops, a block long each, so it reads as a clipped voxel hedge.
		local steps = math.floor(length / 5 + 0.5)
		for i = 0, steps - 1 do
			local mid = a + along * (i * 5 + 2.5)
			local h = if i % 3 == 0 then 1.6 elseif i % 3 == 1 then 0.9 else 1.25
			local cap = CFrame.lookAt(mid, mid + along) + Vector3.new(0, HEDGE_HEIGHT + h / 2 - 0.2, 0)
			block(hedge, "HedgeTop", Vector3.new(4.0, h, 4.6), cap, COLORS.HedgeLight, false, false)
			if rng:NextInteger(1, 4) == 1 then
				local color = COLORS.Blossom[rng:NextInteger(1, #COLORS.Blossom)]
				local side = if rng:NextInteger(0, 1) == 0 then -1 else 1
				local dot = cap * CFrame.new(side * rng:NextNumber(0.4, 1.4), h / 2 + 0.2, rng:NextNumber(-1.6, 1.6))
				block(hedge, "Blossom", Vector3.new(0.6, 0.4, 0.6), dot, color, false, false)
			end
		end
	end
	hedge.Parent = parent
end

-- The zoo sits on an island (Cam, 16 Dec: "love the island, do that for our zoo as well").
-- Past the edge of the world: a sandy beach with palms and a lighthouse, a pale shallow
-- ring, then sea out to the horizon with a few small palm islands. Nothing out here collides.
-- Backdrop islands: mesh name, X, Z, turn (degrees). The zoo's back (-Z) faces the mountain.
-- Keep in step with LAYOUT in blender/build_scenery.py (the preview render).
local BACKDROP: { { any } } = {
	{ "Bk_IslandMountain", -120, -980, 0 },
	{ "Bk_IslandVillage", 520, -820, 200 },
	{ "Bk_IslandHills", -760, -640, 90 },
	{ "Bk_SeaStacks", 300, -560, 30 },
	{ "Bk_IslandHills", 820, -160, 250 },
	{ "Bk_IslandVillage", -860, 120, 120 },
	{ "Bk_SeaStacks", -560, 520, 0 },
	{ "Bk_IslandHills", 640, 640, 300 },
}
local COUNTRY = 2400 -- studs of sea past the world edge, on every side
local BEACH, SHALLOW = 34, 40
local function buildCountryside()
	local folder = Instance.new("Folder")
	folder.Name = "Coast"
	local K = IslandKit
	-- A rectangle ring of slabs (a part can be at most 2048 studs long) with round corners.
	local function ring(out: number, inner: number, top: number, thick: number, colour: Color3)
		local minX, maxX = WORLD.MinX - out, WORLD.MaxX + out
		local minZ, maxZ = WORLD.MinZ - out, WORLD.MaxZ + out
		local function slab(x0: number, x1: number, z0: number, z1: number)
			local x = x0
			while x < x1 do
				local nx = math.min(x + 2000, x1)
				local z = z0
				while z < z1 do
					local nz = math.min(z + 2000, z1)
					block(folder, "Coast", Vector3.new(nx - x, thick, nz - z), CFrame.new((x + nx) / 2, top - thick / 2, (z + nz) / 2), colour, false, false)
					z = nz
				end
				x = nx
			end
		end
		local iMinX, iMaxX = WORLD.MinX - inner, WORLD.MaxX + inner
		local iMinZ, iMaxZ = WORLD.MinZ - inner, WORLD.MaxZ + inner
		local r = out - inner
		slab(iMinX, iMaxX, minZ, iMinZ) -- far side
		slab(iMinX, iMaxX, iMaxZ, maxZ) -- near side
		slab(minX, iMinX, iMinZ, iMaxZ) -- left
		slab(iMaxX, maxX, iMinZ, iMaxZ) -- right
		if r > 0 and r < 400 then
			for _, c in { { iMinX, iMinZ }, { iMaxX, iMinZ }, { iMinX, iMaxZ }, { iMaxX, iMaxZ } } do
				local disc = K.Disc(folder, Vector3.new(c[1], 0, c[2]), r, top, thick, colour)
				disc.CastShadow = false
			end
		end
	end
	local top = GROUND - 0.1
	ring(BEACH, 0, top - 0.15, 2, IslandKit.Colors.Sand)
	ring(BEACH + 4, BEACH, top - 0.7, 1, IslandKit.Colors.Foam)
	ring(BEACH + SHALLOW, BEACH + 4, top - 0.9, 1, IslandKit.Colors.Shallow)
	ring(COUNTRY, BEACH + SHALLOW, top - 1.2, 1, IslandKit.Colors.Sea)
	-- Palms along the beach, and a lighthouse on the near right corner.
	local rng = Random.new(2412)
	local mid = BEACH * 0.55
	local function along(x0: number, z0: number, x1: number, z1: number, step: number)
		local n = math.floor(math.max(math.abs(x1 - x0), math.abs(z1 - z0)) / step)
		for i = 0, n do
			local t = (i + rng:NextNumber(-0.3, 0.3)) / math.max(1, n)
			local x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
			local off = rng:NextNumber(-8, 8)
			K.Palm(far.Palms, Vector3.new(x + (if x0 == x1 then off else 0), top - 0.15, z + (if z0 == z1 then off else 0)), rng:NextNumber(0, 6.28), rng:NextNumber(1.2, 1.7))
		end
	end
	along(WORLD.MinX - 10, WORLD.MinZ - mid, WORLD.MaxX + 10, WORLD.MinZ - mid, 46)
	along(WORLD.MinX - 10, WORLD.MaxZ + mid, WORLD.MaxX + 10, WORLD.MaxZ + mid, 46)
	along(WORLD.MinX - mid, WORLD.MinZ, WORLD.MinX - mid, WORLD.MaxZ, 46)
	along(WORLD.MaxX + mid, WORLD.MinZ, WORLD.MaxX + mid, WORLD.MaxZ, 46)
	K.Lighthouse(folder, Vector3.new(WORLD.MaxX + 8, top - 0.15, WORLD.MaxZ + 8))
	-- Islands out at sea: hand-built Blender scenery (Assets.Scenery, Cam 18 Dec) with a snowy
	-- mountain behind the zoo, or the old little palm islands until that set is imported.
	if AssetLibrary.Find(BACKDROP[1][1]) then
		for _, spot in BACKDROP do
			local source = AssetLibrary.Find(spot[1])
			if source then
				local part = source:Clone()
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				-- The shallow ring at the bottom of the mesh sits just above the sea.
				part.CFrame = CFrame.new(spot[2], top - 2.2 + part.Size.Y / 2, spot[3]) * CFrame.Angles(0, math.rad(spot[4]), 0)
				part.Parent = far.Islands
			end
		end
	else
		-- Little palm islands out at sea, where the hills used to be.
		local cx, cz = (WORLD.MinX + WORLD.MaxX) / 2, (WORLD.MinZ + WORLD.MaxZ) / 2
		for i = 1, 10 do
			local angle = (i / 10) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
			local radius = rng:NextNumber(560, 900)
			local at = Vector3.new(cx + math.cos(angle) * radius * 1.15, 0, cz + math.sin(angle) * radius)
			local size = rng:NextNumber(26, 60)
			K.Disc(far.Islands, at, size + 8, top - 0.8, 1, IslandKit.Colors.Shallow).CastShadow = false
			K.Disc(far.Islands, at, size, top - 0.2, 1.6, IslandKit.Colors.Sand).CastShadow = false
			K.Disc(far.Islands, at, size * 0.7, top + 0.4, 1.4, IslandKit.Colors.Grass).CastShadow = false
			for _ = 1, math.floor(size / 12) do
				local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(0, size * 0.6)
				K.Palm(far.Islands, at + Vector3.new(math.cos(a) * r, top + 0.4, math.sin(a) * r), rng:NextNumber(0, 6.28), 2)
			end
		end
	end
	folder.Parent = fieldsFolder
end

local function buildFields()
	fieldsFolder = Instance.new("Folder")
	fieldsFolder.Name = "Fields"
	local farFolder = Instance.new("Folder")
	farFolder.Name = "FarScenery"
	for _, name in { "Trees", "Palms", "Islands" } do
		local group = Instance.new("Folder")
		group.Name = name
		group.Parent = farFolder
		far[name] = group
	end
	local w, d = WORLD.MaxX - WORLD.MinX, WORLD.MaxZ - WORLD.MinZ
	local cx, cz = (WORLD.MinX + WORLD.MaxX) / 2, (WORLD.MinZ + WORLD.MaxZ) / 2
	-- Meadow grass round the zoo (a hair below ground level), and one big floor to walk on.
	-- Inside the zoo's footprint the meadow sits lower, under the path grout (the dark gaps
	-- between the bricks sit 0.31 studs down), so it can't show through the paths (Cam, 16 Dec).
	local function meadow(minX: number, maxX: number, minZ: number, maxZ: number, top: number)
		if maxX > minX and maxZ > minZ then
			block(fieldsFolder, "Meadow", Vector3.new(maxX - minX, 2, maxZ - minZ), CFrame.new((minX + maxX) / 2, top - 1, (minZ + maxZ) / 2), COLORS.Grass)
		end
	end
	-- Low inside the hedge (x +-212.5, z -137.5..27.5) and under the car park (x +-40, z 27.5..65).
	local high, low = GROUND - 0.05, GROUND - 0.45
	meadow(WORLD.MinX, WORLD.MaxX, WORLD.MinZ, -137.5, high)
	meadow(WORLD.MinX, WORLD.MaxX, 65, WORLD.MaxZ, high)
	meadow(WORLD.MinX, -212.5, -137.5, 27.5, high)
	meadow(212.5, WORLD.MaxX, -137.5, 27.5, high)
	meadow(WORLD.MinX, -40, 27.5, 65, high)
	meadow(40, WORLD.MaxX, 27.5, 65, high)
	meadow(-212.5, 212.5, -137.5, 27.5, low)
	meadow(-40, 40, 27.5, 65, low)
	local floor = block(fieldsFolder, "FieldFloor", Vector3.new(w, 1, d), CFrame.new(cx, GROUND - 0.5, cz), COLORS.Grass, true)
	floor.Transparency = 1
	-- Invisible walls at the edge of the world.
	for _, side in { { w, cx, WORLD.MinZ }, { w, cx, WORLD.MaxZ } } do
		block(fieldsFolder, "WorldEdge", Vector3.new(side[1], 60, 1), CFrame.new(side[2], GROUND + 30, side[3]), COLORS.Grass, true).Transparency = 1
	end
	for _, side in { { d, WORLD.MinX, cz }, { d, WORLD.MaxX, cz } } do
		block(fieldsFolder, "WorldEdge", Vector3.new(1, 60, side[1]), CFrame.new(side[2], GROUND + 30, side[3]), COLORS.Grass, true).Transparency = 1
	end

	buildCountryside()

	local rng = Random.new(1512)
	for _, crop in CROPS do
		buildCrop(fieldsFolder, crop, rng)
	end
	buildFarm(fieldsFolder)

	-- Trees: a thick line round the edge of the world, and others dotted about the meadows.
	local function clear(x: number, z: number): boolean
		if overlaps(ZooAreas.Footprint, x, z, 8) then
			return false
		end
		for _, crop in CROPS do
			if overlaps(crop.Rect, x, z, 5) then
				return false
			end
		end
		for _, spot in FARM do
			if math.abs(x - spot[2]) < spot[5] and math.abs(z - spot[3]) < spot[5] then
				return false
			end
		end
		return true
	end
	local placed = 0
	local tries = 0
	while placed < 45 and tries < 2000 do
		tries += 1
		local x, z = rng:NextNumber(WORLD.MinX + 6, WORLD.MaxX - 6), rng:NextNumber(WORLD.MinZ + 6, WORLD.MaxZ - 6)
		-- Most trees near the edge of the world.
		local edge = math.min(x - WORLD.MinX, WORLD.MaxX - x, z - WORLD.MinZ, WORLD.MaxZ - z)
		if clear(x, z) and (edge < 40 or rng:NextNumber() < 0.25) then
			tree(far.Trees, rng, x, z)
			placed += 1
		end
	end
	-- Flowers in the grass.
	for _ = 1, 160 do
		local x, z = rng:NextNumber(WORLD.MinX + 4, WORLD.MaxX - 4), rng:NextNumber(WORLD.MinZ + 4, WORLD.MaxZ - 4)
		if clear(x, z) then
			local color = COLORS.Flower[rng:NextInteger(1, #COLORS.Flower)]
			block(fieldsFolder, "Flower", Vector3.new(0.8, 0.5, 0.8), CFrame.new(x, GROUND + 0.25, z), color, false, false)
			block(fieldsFolder, "FlowerLeaf", Vector3.new(1.2, 0.2, 0.5), CFrame.new(x, GROUND + 0.1, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), COLORS.GrassDark, false, false)
		end
	end
	buildHedge(fieldsFolder, rng)
	fieldsFolder.Parent = Workspace
	farFolder.Parent = ReplicatedStorage
end

-- Areas -------------------------------------------------------------------------------------

local function ownerData(): (Player?, PlayerData.Data?)
	return PlotService.GetOwner(), PlotService.ZooData()
end

local function owned(): { [string]: boolean }
	local _, data = ownerData()
	return ZooAreas.Owned(if data then data.Areas else nil)
end

local function cellsOf(r: ZooAreas.Rect): { Vector3 }
	local list = {}
	local x = r.MinX + 2.5
	while x < r.MaxX do
		local z = r.MinZ + 2.5
		while z < r.MaxZ do
			table.insert(list, Vector3.new(x, 0, z))
			z += 5
		end
		x += 5
	end
	return list
end

local COBBLE = { "Tile_Cobble_1", "Tile_Cobble_2", "Tile_Cobble_3" }
local GRASS = { "Tile_Grass_1", "Tile_Grass_1", "Tile_Grass_2", "Tile_Grass_2", "Tile_Grass_3" }

-- What a cell of bought land should show: "Path", "Lawn" (under an enclosure that has no
-- floor of its own), "None" (under one that does) or "Grass".
local openEdge: { [string]: boolean } = {} -- starter edge cells opened onto bought land

local function cellKind(state: ZooLand.State, data: PlayerData.Data?, cx: number, cz: number): string
	local k = ZooLand.Key(cx, cz)
	if state.Paths[k] then
		local turn = state.PathTurns[k]
		return "Path:" .. ZooLand.StyleOf(state, k) .. (if turn then "@" .. turn else "")
	end
	local plot = ZooLand.PlotAtCell(state, cx, cz)
	if plot then
		local saved = if data then data.Plots[tostring(plot)] else nil
		local pen = if saved then PenCatalog.ById[saved.Pen] else nil
		return if pen and (pen.OwnFloor or pen.Design) then "None" else "Lawn"
	end
	-- The starter garden's own paths are dirt (Cam, 20 Dec: "dirt floor, not brick"), and so
	-- are the gaps in its edge where bought land joins on.
	if ZooLand.StarterCells[k] == "Path" or openEdge[k] then
		return "Path:Dirt"
	end
	return "Grass"
end

local PATH = {
	Dirt = Color3.fromHex("c99a62"),
	DirtDark = Color3.fromHex("b0844f"),
	Pebble = { Color3.fromHex("e6d6bd"), Color3.fromHex("cdbb9c"), Color3.fromHex("a89a86") },
	Stone = { Color3.fromHex("efe7da"), Color3.fromHex("e2d8c6"), Color3.fromHex("d6cab4") },
	Wood = Color3.fromHex("c98f58"),
	Clay = Color3.fromHex("e9855a"),
}

local function layTile(parent: Instance, kind: string, cx: number, cz: number): Instance?
	local x, z = (cx + 0.5) * 5, (cz + 0.5) * 5
	-- A steady pick per cell, so re-laying the land never shuffles the tiles.
	local h = (cx * 73856093 + cz * 19349663) % 997
	-- "Path:Brick@1": a tile the player turned (else each tile faces its own way).
	local base, turnText = string.match(kind, "^(.-)@(%d)$")
	local turned = tonumber(turnText)
	if base then
		kind = base
	end
	local face = turned or h % 4
	local function grass(into: Instance): BasePart?
		local name = GRASS[h % #GRASS + 1]
		return piece(into, name, Vector3.new(x, if name == "Tile_Grass_3" then 4.844 else 4.688, z), (h // 7) % 4)
	end
	-- The reworked path styles (Cam, 18 Dec): Blender tiles from blender/build_paths.py, when
	-- Paths_All.fbx is imported (Assets.Paths). Until then the simple block versions below show.
	local style = string.match(kind, "^Path:(.+)$")
	local tiles = if style and style ~= "Brick" then PathSet[style] else nil
	if tiles then
		local tile = tiles[h % #tiles + 1]
		local source = AssetLibrary.Find(tile.Mesh)
		if source then
			local part = source:Clone()
			part.Anchored = true
			-- Boardwalk planks must run across the path, so only turn those by half turns
			-- unless the player picked a way round.
			local turn = if style == "Boardwalk" and not turned then (h % 2) * 2 else face
			part.CFrame = CFrame.new(x, tile.Y, z) * CFrame.Angles(0, math.rad(90 * turn), 0)
			part.Parent = parent
			return part
		end
	end
	if kind == "Path:Brick" then
		return piece(parent, COBBLE[h % #COBBLE + 1], Vector3.new(x, 4.375, z), face)
	elseif kind == "Path:Stone" then
		return piece(parent, "Tile_Pavement", Vector3.new(x, 4.375, z), face)
	elseif kind == "Path:Dirt" then
		-- A trodden track: soft brown earth with a few pebbles (plain blocks, cheap on phones).
		local model = Instance.new("Model")
		model.Name = "DirtPath"
		block(model, "Dirt", Vector3.new(5, 1, 5), CFrame.new(x, 4.45, z), if h % 3 == 0 then PATH.DirtDark else PATH.Dirt, false, false)
		local rng = Random.new(h)
		for _ = 1, 3 do
			local px, pz = x + rng:NextNumber(-2, 2), z + rng:NextNumber(-2, 2)
			block(model, "Pebble", Vector3.new(rng:NextNumber(0.4, 0.8), 0.25, rng:NextNumber(0.4, 0.7)),
				CFrame.new(px, 4.98, pz) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), PATH.Pebble[rng:NextInteger(1, #PATH.Pebble)], false, false)
		end
		model.Parent = parent
		return model
	elseif kind == "Path:Stepping" then
		-- Grass with two big flat stones to step on.
		local model = Instance.new("Model")
		model.Name = "SteppingPath"
		grass(model)
		local rng = Random.new(h)
		for i = 0, 1 do
			local px, pz = x + (i - 0.5) * 2.4 + rng:NextNumber(-0.3, 0.3), z + (i - 0.5) * 2.4 * (if h % 2 == 0 then 1 else -1)
			local stone = block(model, "Stone", Vector3.new(0.35, 2.3, 2.3), CFrame.new(px, 5.7, pz) * CFrame.Angles(0, 0, math.rad(90)), PATH.Stone[rng:NextInteger(1, #PATH.Stone)], false, false)
			stone.Shape = Enum.PartType.Cylinder
		end
		model.Parent = parent
		return model
	elseif kind == "Path:Boardwalk" or kind == "Path:Terracotta" then
		-- New styles before Paths_All.fbx is imported: a plain coloured slab.
		local model = Instance.new("Model")
		model.Name = kind == "Path:Boardwalk" and "BoardwalkPath" or "TerracottaPath"
		block(model, "Path", Vector3.new(5, 1, 5), CFrame.new(x, 4.45, z), if kind == "Path:Boardwalk" then PATH.Wood else PATH.Clay, false, false)
		model.Parent = parent
		return model
	elseif kind == "Lawn" then
		return piece(parent, "Tile_Lawn", Vector3.new(x, 4.375, z), 0)
	elseif kind == "Grass" then
		return grass(parent)
	end
	return nil
end

local function popTile(tile: Instance?, at: number)
	if not tile then
		return
	end
	local parts = if tile:IsA("BasePart") then { tile } else tile:GetDescendants()
	for _, part in parts do
		if part:IsA("BasePart") then
			part:SetAttribute("PopAt", at)
			part:SetAttribute("PopFromGround", true)
		end
	end
end

-- Bought land: zoo grass, the player's paths, lawn under enclosures. pop ripples newly
-- bought land in from its gate; changed cells always pop.
local function layArea(area: ZooAreas.Area, parent: Instance, state: ZooLand.State, data: PlayerData.Data?, pop: boolean)
	local startAt = Workspace:GetServerTimeNow()
	for _, cell in cellsOf(area.Bounds) do
		local cx, cz = ZooLand.CellOf(cell.X, cell.Z)
		local k = ZooLand.Key(cx, cz)
		local kind = cellKind(state, data, cx, cz)
		local current = cellTiles[k]
		if not current or current.Kind ~= kind then
			if current and current.Part then
				current.Part:Destroy()
			end
			local part = layTile(parent, kind, cx, cz)
			cellTiles[k] = { Part = part, Kind = kind, Area = area.Id }
			if pop then
				local dist = (Vector3.new(cell.X, 0, cell.Z) - Vector3.new(area.Entry.X, 0, area.Entry.Z)).Magnitude
				popTile(part, startAt + math.min(1.6, dist / 70))
			elseif current then
				popTile(part, startAt)
			end
		end
	end
end

-- The starter garden's grass and paths (ZooLand.StarterCells), so players can build there.
local starterModel: Model? = nil
local function layStarter(state: ZooLand.State?, data: PlayerData.Data?)
	local model = starterModel
	if not model then
		local m = Instance.new("Model")
		m.Name = "Land_Starter"
		m.Parent = areasFolder
		starterModel = m
		model = m
	end
	local land = state or ZooLand.FromData({ Areas = {} })
	for k in ZooLand.StarterCells do
		local cx, cz = ZooLand.ParseKey(k)
		if cx and cz then
			local kind = cellKind(land, data, cx, cz)
			local current = cellTiles[k]
			if not current or current.Kind ~= kind then
				if current and current.Part then
					current.Part:Destroy()
				end
				local part = layTile(model :: Model, kind, cx, cz)
				cellTiles[k] = { Part = part, Kind = kind, Area = "Starter" }
				if current then
					popTile(part, Workspace:GetServerTimeNow())
				end
			end
		end
	end
end

local function buildOwned(area: ZooAreas.Area, parent: Instance, pop: boolean)
	-- Forget this area's old tiles (its model was just replaced).
	for k, entry in table.clone(cellTiles) do
		if entry.Area == area.Id then
			cellTiles[k] = nil
		end
	end
	local data = PlotService.ZooData()
	local state = PlotService.LandState() or ZooLand.FromData({ Areas = { area.Id } })
	layArea(area, parent, state, data, pop)
	-- Swap the zoo's edge blocks for path where the land joins the starter garden, so the
	-- player has somewhere to start their paths from.
	local edgeChanged = false
	for _, at in area.Opens do
		MapBuilder.SetEdgeOpen(at, true)
		local ocx, ocz = ZooLand.CellOf(at.X, at.Z)
		local ok = ZooLand.Key(ocx, ocz)
		if ZooLand.StarterCells[ok] then
			-- The garden's edge is laid by layStarter now (Cam, 21 Dec), so paths show on it.
			if not openEdge[ok] then
				openEdge[ok] = true
				edgeChanged = true
			end
		else
			local tile = layTile(parent, "Path:Dirt", ocx, ocz) -- dirt like the garden's paths (Cam, 20 Dec)
			if tile and pop then
				popTile(tile, Workspace:GetServerTimeNow())
			end
		end
	end
	if edgeChanged and starterModel then
		layStarter(PlotService.LandState(), data)
	end
end

-- Re-lays whichever cells of bought land changed (paths laid or taken up, enclosures placed
-- or taken down).
function LandService.Refresh()
	local data = PlotService.ZooData()
	local state = PlotService.LandState()
	if not state then
		return
	end
	for _, area in ZooAreas.List do
		local model = areaModels[area.Id]
		if area.Id ~= "Starter" and state.Owned[area.Id] and model then
			layArea(area, model, state, data, false)
		end
	end
	layStarter(state, data)
end

local function fence(parent: Instance, r: ZooAreas.Rect)
	local inset = 1
	local minX, maxX, minZ, maxZ = r.MinX + inset, r.MaxX - inset, r.MinZ + inset, r.MaxZ - inset
	local function run(a: Vector3, b: Vector3)
		local length = (b - a).Magnitude
		local mid = (a + b) / 2
		local look = CFrame.lookAt(mid, b)
		for _, h in { 1.3, 2.6 } do
			block(parent, "FenceRail", Vector3.new(0.35, 0.45, length), look + Vector3.new(0, h, 0), COLORS.Wood)
		end
		local steps = math.max(1, math.floor(length / 5 + 0.5))
		for i = 0, steps do
			local p = a:Lerp(b, i / steps)
			block(parent, "FencePost", Vector3.new(0.7, 3.4, 0.7), CFrame.new(p + Vector3.new(0, 1.7, 0)), COLORS.WoodDark)
		end
	end
	local g = GROUND
	run(Vector3.new(minX, g, minZ), Vector3.new(maxX, g, minZ))
	run(Vector3.new(maxX, g, minZ), Vector3.new(maxX, g, maxZ))
	run(Vector3.new(maxX, g, maxZ), Vector3.new(minX, g, maxZ))
	run(Vector3.new(minX, g, maxZ), Vector3.new(minX, g, minZ))
end

local function priceText(area: ZooAreas.Area): string
	return Economy.Format(Config.Areas[area.Id] or 0) .. " coins"
end

-- Land for sale: fenced meadow with a few trees and a For Sale sign.
local function buildForSale(area: ZooAreas.Area, parent: Instance, own: { [string]: boolean })
	for _, at in area.Opens do
		MapBuilder.SetEdgeOpen(at, false)
		local ocx, ocz = ZooLand.CellOf(at.X, at.Z)
		openEdge[ZooLand.Key(ocx, ocz)] = nil
	end
	fence(parent, area.Bounds)
	local rng = Random.new(#area.Id * 31 + 7)
	for _ = 1, 5 do
		local b = area.Bounds
		tree(parent, rng, rng:NextNumber(b.MinX + 8, b.MaxX - 8), rng:NextNumber(b.MinZ + 8, b.MaxZ - 8))
	end
	local ready = ZooAreas.CanBuy(own, area.Id)
	local requires = if area.Requires then ZooAreas.ById[area.Requires] else nil
	local subtitle = if ready then ("%s  ·  %s"):format(area.Name, priceText(area))
		else ("%s  ·  buy %s first"):format(area.Name, if requires then requires.Name else "")
	local sign, board = WoodSign.Build(area.Entry, area.EntryFacing, "For sale!", subtitle, true)
	sign.Name = "ForSaleSign"
	sign.Parent = parent
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = area.Name
	prompt.ActionText = "Buy this land"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = board
	prompt.Triggered:Connect(function(player)
		LandService.OnPrompt(player, area.Id)
	end)
end

local function renderArea(area: ZooAreas.Area, own: { [string]: boolean }, pop: boolean)
	local old = areaModels[area.Id]
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Land_" .. area.Id
	if own[area.Id] then
		buildOwned(area, model, pop)
	else
		buildForSale(area, model, own)
	end
	model.Parent = areasFolder
	areaModels[area.Id] = model
end

local function renderAll()
	layStarter(PlotService.LandState(), PlotService.ZooData())
	local own = owned()
	for _, area in ZooAreas.List do
		if area.Id ~= "Starter" then
			renderArea(area, own, false)
		end
	end
end

function LandService.OnPrompt(player: Player, id: string)
	local owner, data = ownerData()
	if player ~= owner or not data then
		PlotService.Notify(player, if owner then ("This is %s's zoo."):format(owner.DisplayName) else "Loading the zoo...")
		return
	end
	local area = ZooAreas.ById[id]
	local own = ZooAreas.Owned(data.Areas)
	if not ZooAreas.CanBuy(own, id) then
		local requires = if area.Requires then ZooAreas.ById[area.Requires] else nil
		PlotService.Notify(player, ("Buy the %s first!"):format(if requires then requires.Name else "land next to it"))
		return
	end
	landPrompt:FireClient(player, id, area.Name, Config.Areas[id] or 0, #area.Plots)
end

local function onBuyLand(player: Player, id: unknown): (boolean, string?)
	local owner, data = ownerData()
	if player ~= owner or not data then
		return false, "Only the zoo's owner can buy land."
	end
	if type(id) ~= "string" or not ZooAreas.ById[id] then
		return false, "Something went wrong."
	end
	if busy[player] then
		return false, "One moment..."
	end
	local own = ZooAreas.Owned(data.Areas)
	if not ZooAreas.CanBuy(own, id) then
		return false, "You can't buy that land yet."
	end
	local price = Config.Areas[id] or 0
	if not PlayerData.SpendCoins(player, price, "Land") then
		return false, ("You need %s coins for this land."):format(Economy.Format(price))
	end
	busy[player] = true
	table.insert(data.Areas, id)
	PlayerData.Refresh(player)
	EconomyLog.Milestone(player, "Land_" .. id)
	own[id] = true
	PlotService.SyncLand()
	renderArea(ZooAreas.ById[id], own, true)
	-- Neighbouring land that can now be bought updates its sign.
	for _, area in ZooAreas.List do
		if area.Requires == id and not own[area.Id] then
			renderArea(area, own, false)
		end
	end
	busy[player] = nil
	return true, nil
end

-- Must start before PlotService so the land is there when the plots are built.
function LandService.Start()
	areasFolder = Instance.new("Folder")
	areasFolder.Name = "Land"
	areasFolder.Parent = Workspace
	buildFields()
	layStarter(nil, nil)
	PlotService.SetBeforeRender(renderAll)
	PlotService.OnLandChanged(LandService.Refresh)
	buyLand.OnServerInvoke = onBuyLand
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return LandService
