--!strict
-- Builds the starter map at server start from MapLayout and the model pieces in
-- ReplicatedStorage.Assets. If pieces are missing (models not imported yet), the
-- place owner gets an on-screen warning listing them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapLayout = require(Shared:WaitForChild("MapLayout"))

local MapBuilder = {}

local MAP_ORIGIN = CFrame.new(0, 0, 0)

local function findPieces(): { [string]: BasePart }
	local pieces: { [string]: BasePart } = {}
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then
		return pieces
	end
	for _, inst in assets:GetDescendants() do
		-- A MeshPart with no mesh is invisible, so skip those and report them as missing.
		local hasMesh = not inst:IsA("MeshPart") or (inst :: MeshPart).MeshId ~= ""
		if inst:IsA("BasePart") and hasMesh and not pieces[inst.Name] then
			pieces[inst.Name] = inst
		end
	end
	return pieces
end

local function warnOwner(missing: { string })
	local text = ("Tiny Zoo: %d model pieces are missing or have no mesh, so parts of the map won't show. "
		.. "Re-import them (README: Importing new models into Studio). Missing: %s"):format(
		#missing,
		table.concat(missing, ", ", 1, math.min(#missing, 12)) .. (if #missing > 12 then ", ..." else "")
	)
	warn("[MapBuilder] " .. text)

	local function show(player: Player)
		local isOwner = RunService:IsStudio() or player.UserId == game.CreatorId
		if not isOwner then
			return
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "MissingModelsWarning"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -16)
		label.Size = UDim2.new(0.7, 0, 0, 64)
		label.BackgroundColor3 = Color3.fromRGB(255, 236, 200)
		label.TextColor3 = Color3.fromRGB(120, 60, 30)
		label.TextWrapped = true
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.Text = text
		label.Parent = gui
		local corner = Instance.new("UICorner")
		corner.Parent = label
		gui.Parent = player:WaitForChild("PlayerGui")
	end
	Players.PlayerAdded:Connect(show)
	for _, player in Players:GetPlayers() do
		task.spawn(show, player)
	end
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
	local pieces = findPieces()
	local map = Instance.new("Model")
	map.Name = "StarterMap"

	local missingSet: { [string]: boolean } = {}
	local built = 0
	for _, item in MapLayout.Items do
		local source = pieces[item.Name]
		if source then
			built += 1
			local part = source:Clone()
			part.Anchored = true
			part.CFrame = MAP_ORIGIN * CFrame.new(item.Position) * CFrame.Angles(0, math.rad(90 * item.Turn), 0)
			part.Parent = map
		else
			missingSet[item.Name] = true
		end
	end

	makeFloor(map)
	makeSpawn(map)
	map.Parent = Workspace

	local missing = {}
	for name in missingSet do
		table.insert(missing, name)
	end
	table.sort(missing)
	print(("[MapBuilder] Built %d of %d map pieces."):format(built, #MapLayout.Items))
	if #missing > 0 then
		warnOwner(missing)
	end
end

return MapBuilder
