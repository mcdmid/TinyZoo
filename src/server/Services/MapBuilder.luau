--!strict
-- Builds the starter map at server start from MapLayout and the model pieces in
-- ReplicatedStorage.Assets (missing pieces are reported by AssetLibrary).
-- Plots start empty: PlotService builds the player's enclosures on them, using the pen
-- helpers at the bottom of this file for hand-built pen kit designs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local EarlyArrivals = require(script.Parent:WaitForChild("EarlyArrivals"))
local BuildingSet = require(Shared:WaitForChild("BuildingSet"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))

local MapBuilder = {}

local MAP_ORIGIN = CFrame.new(0, 0, 0)

-- The lawn tiles on each plot, so a hand-built pen (which has its own floor) can hide them.
local plotGround: { [number]: { BasePart } } = {}
local groundHome: { [BasePart]: Instance } = {} -- where each plot lawn tile lives when shown
local edgeBlocks: { [string]: BasePart } = {} -- the map's grass edge blocks by cell, for paths into new land

local function cellKey(x: number, z: number): string
	return ("%d,%d"):format(math.floor(x + 0.5), math.floor(z + 0.5))
end
local mapModel: Model? = nil

local function makeFloor(parent: Instance)
	-- One flat invisible floor for walking on; the ground tiles themselves don't collide.
	local size = MapLayout.Size
	local floor = Instance.new("Part")
	floor.Name = "WalkFloor"
	floor.Anchored = true
	floor.Transparency = 1
	floor.CanTouch = false
	floor.Size = Vector3.new(size.X, 1, size.Z)
	floor.CFrame = MAP_ORIGIN * CFrame.new(0, MapLayout.GroundHeight - 0.5, 0)
	floor.Parent = parent
end

-- Invisible walls round the car park, so players can't wander off past it into the fields
-- (Cam, 16 Dec). The zoo side is the hedge; these close the far end and the two sides.
local function makeCarParkWalls(parent: Instance)
	local half = MapLayout.Size / 2
	local front, back = 25, half.Z -- from inside the hedge row to the far edge of the car park
	local height = 60
	local walls = {
		{ Size = Vector3.new(MapLayout.Size.X + 10, height, 2), At = Vector3.new(0, 0, back + 1) },
		-- 4 thick, so they also close the small gap to the field hedge (which starts at x 42.5)
		{ Size = Vector3.new(4, height, back - front), At = Vector3.new(-half.X - 2, 0, (back + front) / 2) },
		{ Size = Vector3.new(4, height, back - front), At = Vector3.new(half.X + 2, 0, (back + front) / 2) },
	}
	for i, w in walls do
		local wall = Instance.new("Part")
		wall.Name = "CarParkWall" .. i
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Size = w.Size
		wall.CFrame = MAP_ORIGIN * CFrame.new(w.At + Vector3.new(0, MapLayout.GroundHeight + height / 2 - 1, 0))
		wall.Parent = parent
	end
end

local function makeSpawn(parent: Instance): SpawnLocation
	for _, inst in Workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") then
			inst.Enabled = false
		end
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CarParkSpawn"
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.Duration = 0
	spawn.CFrame = MAP_ORIGIN * CFrame.new(MapLayout.Spawn + Vector3.new(0, 0.5, 0))
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	spawn.Parent = parent
	return spawn
end

function MapBuilder.Start()
	local map = Instance.new("Model")
	map.Name = "StarterMap"

	-- The pen workshop is only for building pens in Studio; it never appears in the game.
	local workshop = Workspace:FindFirstChild("PenWorkshop")
	if workshop then
		workshop:Destroy()
	end

	local built, skipped = 0, 0
	local turnstiles = 0
	for _, item in MapLayout.Items do
		local name, position, turn = item.Name, item.Position, item.Turn
		local plot = ZooPlots.At(position)
		if plot then
			if ZooPlots.BakedPenPieces[name] then
				-- Plots start empty: PlotService builds the player's enclosures.
				skipped += 1
				continue
			elseif string.sub(name, 1, 11) == "Tile_Grass_" then
				-- Plot 1 was grass under the old baked pen; make it plain lawn like the others.
				name, turn = "Tile_Lawn", 0
				position = Vector3.new(position.X, ZooPlots.GroundHeight - 0.625, position.Z)
			end
		end
		if string.sub(name, 1, 5) == "Tile_" or name == "Block_Grass" then
			-- The starter garden's free grass and its paths are laid by LandService, so players
			-- can build on them (Cam, 20 Dec).
			local cx, cz = ZooLand.CellOf(position.X, position.Z)
			if ZooLand.StarterCells[ZooLand.Key(cx, cz)] then
				skipped += 1
				continue
			end
		end
		if name == "TicketBooth" or name == "MapBoard" then
			-- The booth is built by TicketOfficeService once the player buys it. The map board
			-- (the signpost facing the hedge) is gone at Cam's request (16 Dec).
			skipped += 1
			continue
		end
		local clear = Landmarks.AirplaneClear
		if string.sub(name, 1, 4) == "Car_" and position.X > clear.MinX and position.X < clear.MaxX
			and position.Z > clear.MinZ and position.Z < clear.MaxZ then
			skipped += 1 -- the airplane parks here
			continue
		end
		if name == "Turnstile" then
			-- Moved into the gateway beside the ticket office (Landmarks.Turnstiles).
			turnstiles += 1
			position = Landmarks.Turnstiles[turnstiles] or position
		end
		-- The cosy redesign (16 Dec) replaces some pieces once its FBX is imported.
		local swap = BuildingSet.Swaps[name]
		local newer = if swap then AssetLibrary.Find(swap.Mesh) else nil
		local source = newer or AssetLibrary.Get(name)
		if source then
			built += 1
			local part = source:Clone()
			part.Anchored = true
			part.CFrame = MAP_ORIGIN * CFrame.new(position) * CFrame.Angles(0, math.rad(90 * turn), 0)
			if newer and swap then
				part.CFrame *= CFrame.new(swap.Shift)
			end
			part.Parent = map
			if plot and name == "Tile_Lawn" then
				local list = plotGround[plot] or {}
				plotGround[plot] = list
				table.insert(list, part)
				groundHome[part] = map
			end
			if name == "Block_Grass" then
				edgeBlocks[cellKey(position.X, position.Z)] = part
			end
		end
	end

	makeFloor(map)
	local spawn = makeSpawn(map)
	makeCarParkWalls(map)
	map.Parent = Workspace
	mapModel = map
	EarlyArrivals.MoveTo(spawn.CFrame)
	print(("[MapBuilder] Built %d of %d map pieces."):format(built, #MapLayout.Items - skipped))
end

-- Shows or hides a plot's lawn tiles (hidden under a hand-built pen, which has its own floor).
function MapBuilder.SetPlotGround(plot: number, visible: boolean)
	for _, tile in plotGround[plot] or {} do
		tile.Parent = if visible then groundHome[tile] or mapModel else nil
	end
end

-- LandService: the lawn tiles it laid on a plot in newly bought land.
function MapBuilder.RegisterPlotGround(plot: number, tiles: { BasePart })
	plotGround[plot] = tiles
	for _, tile in tiles do
		groundHome[tile] = tile.Parent :: Instance
	end
end

-- Hides (open) or shows the starter map's grass edge block at a cell, so a path can run
-- through into land the player has bought.
function MapBuilder.SetEdgeOpen(position: Vector3, open: boolean)
	local block = edgeBlocks[cellKey(position.X, position.Z)]
	if block then
		block.Parent = if open then nil else mapModel
	end
end

-- A pen saved with the pen kit's SavePen.lua into ReplicatedStorage > Assets > PenDesigns.
function MapBuilder.FindDesign(name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local designs = assets and assets:FindFirstChild("PenDesigns")
	local design = designs and designs:FindFirstChild(name)
	if design and design:IsA("Model") and design:FindFirstChild("PenBase") then
		return design
	end
	return nil
end

-- Copies a saved pen design onto a plot (not parented: the caller does that).
-- Designs are built with the visitors' path on the east (+X) side, so west-facing plots turn it round.
function MapBuilder.PlaceDesign(source: Model, plot: number): Model
	local info = MapLayout.Plots[plot]
	local design = source:Clone()
	local base = design:FindFirstChild("PenBase") :: BasePart
	design.PrimaryPart = base
	base.Transparency = 0
	base.CanCollide = false
	base.CanQuery = false
	for _, inst in design:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.Anchored = true
			inst.CanTouch = false
			if inst.Name == "Cell" then
				inst.CanQuery = false
				inst.CanCollide = false
			end
		end
	end
	local centre = (info.Min + info.Max) / 2
	local turn = if info.PathSide == "W" then math.pi else 0
	design:PivotTo(MAP_ORIGIN * CFrame.new(centre.X, -base.Size.Y / 2, centre.Z) * CFrame.Angles(0, turn, 0))
	design.Name = "Pen_" .. source.Name
	return design
end

-- Stud position of the map's origin, for other services.
function MapBuilder.Origin(): CFrame
	return MAP_ORIGIN
end

return MapBuilder
