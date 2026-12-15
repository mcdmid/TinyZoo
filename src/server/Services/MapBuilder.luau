--!strict
-- Builds the starter map at server start from MapLayout and the model pieces in
-- ReplicatedStorage.Assets (missing pieces are reported by AssetLibrary).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local MapBuilder = {}

local MAP_ORIGIN = CFrame.new(0, 0, 0)

-- Pens Cam designed by hand with the pen kit, by plot number (see PlaceDesign).
local plotDesigns: { [number]: Model } = {}

local function findDesign(name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local designs = assets and assets:FindFirstChild("PenDesigns")
	local design = designs and designs:FindFirstChild(name)
	if design and design:IsA("Model") and design:FindFirstChild("PenBase") then
		return design
	end
	return nil
end

local function inPlot(position: Vector3, plot): boolean
	return position.X > plot.Min.X and position.X < plot.Max.X and position.Z > plot.Min.Z and position.Z < plot.Max.Z
end

-- Puts a saved pen design on a plot, in place of that plot's ground and generated pen.
-- Designs are built with the visitors' path on the east (+X) side, so west-facing plots turn it round.
local function placeDesign(source: Model, plot, parent: Instance): Model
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
	local centre = (plot.Min + plot.Max) / 2
	local turn = if plot.PathSide == "W" then math.pi else 0
	design:PivotTo(MAP_ORIGIN * CFrame.new(centre.X, -base.Size.Y / 2, centre.Z) * CFrame.Angles(0, turn, 0))
	design.Name = "Pen_" .. source.Name
	design.Parent = parent
	return design
end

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

local function makeSpawn(parent: Instance)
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
end

function MapBuilder.Start()
	local map = Instance.new("Model")
	map.Name = "StarterMap"

	-- The pen workshop is only for building pens in Studio; it never appears in the game.
	local workshop = Workspace:FindFirstChild("PenWorkshop")
	if workshop then
		workshop:Destroy()
	end

	-- Plots that have a hand-built design skip their generated ground and pen pieces.
	local designed = {}
	for index, name in Config.PlotDesigns do
		local plot = MapLayout.Plots[index]
		local source = plot and findDesign(name)
		if source then
			designed[index] = plot
			plotDesigns[index] = placeDesign(source, plot, map)
			print(("[MapBuilder] Plot %d uses your pen design \"%s\"."):format(index, name))
		end
	end

	local built, skipped = 0, 0
	for _, item in MapLayout.Items do
		local covered = false
		for _, plot in designed do
			if inPlot(item.Position, plot) then
				covered = true
			end
		end
		if covered then
			skipped += 1
			continue
		end
		local source = AssetLibrary.Get(item.Name)
		if source then
			built += 1
			local part = source:Clone()
			part.Anchored = true
			part.CFrame = MAP_ORIGIN * CFrame.new(item.Position) * CFrame.Angles(0, math.rad(90 * item.Turn), 0)
			part.Parent = map
		end
	end

	makeFloor(map)
	makeSpawn(map)
	map.Parent = Workspace
	print(("[MapBuilder] Built %d of %d map pieces (%d replaced by pen designs)."):format(built, #MapLayout.Items - skipped, skipped))
end

-- The hand-built pen on a plot (1 = Garden), or nil if it uses the generated one.
function MapBuilder.GetPlotDesign(index: number): Model?
	return plotDesigns[index]
end

-- Stud position of the map's origin, for other services.
function MapBuilder.Origin(): CFrame
	return MAP_ORIGIN
end

return MapBuilder
