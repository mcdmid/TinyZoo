--!strict
-- Builds the starter map at server start from MapLayout and the model pieces in
-- ReplicatedStorage.Assets (missing pieces are reported by AssetLibrary).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local MapBuilder = {}

local MAP_ORIGIN = CFrame.new(0, 0, 0)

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

	local built, skipped = 0, 0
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
		local source = AssetLibrary.Get(name)
		if source then
			built += 1
			local part = source:Clone()
			part.Anchored = true
			part.CFrame = MAP_ORIGIN * CFrame.new(position) * CFrame.Angles(0, math.rad(90 * turn), 0)
			part.Parent = map
		end
	end

	makeFloor(map)
	makeSpawn(map)
	map.Parent = Workspace
	print(("[MapBuilder] Built %d of %d map pieces."):format(built, #MapLayout.Items - skipped))
end

-- Stud position of the map's origin, for other services.
function MapBuilder.Origin(): CFrame
	return MAP_ORIGIN
end

return MapBuilder
