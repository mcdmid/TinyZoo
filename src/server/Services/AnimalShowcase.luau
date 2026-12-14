--!strict
-- Studio-only: lines up every animal in AnimalCatalog beside the zoo, one row per zone,
-- with a name tag over each, so you can walk round and inspect them in Play.
-- Turn it off with Config.Dev.AnimalShowcase = false.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local AnimalShowcase = {}

local START_X = MapLayout.Size.X / 2 + 25 -- first animal, east of the map
local STEP_X = 11 -- between animals in a row
local STEP_Z = 16 -- between zone rows
local GROUND = MapLayout.GroundHeight

local RARITY_COLOURS: { [string]: Color3 } = {
	Common = Color3.fromRGB(150, 150, 150),
	Uncommon = Color3.fromRGB(90, 180, 90),
	Rare = Color3.fromRGB(70, 140, 230),
	Epic = Color3.fromRGB(170, 90, 220),
	Legendary = Color3.fromRGB(240, 170, 30),
}

local zoneCount = 0
for _, animal in AnimalCatalog do
	zoneCount = math.max(zoneCount, animal.ZoneNumber)
end
local firstZ = -((zoneCount - 1) * STEP_Z) / 2

local function tag(parent: BasePart, lines: string, colour: Color3, offsetY: number, width: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, width, 0, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = 80
	gui.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(255, 248, 231)
	label.BackgroundTransparency = 0.1
	label.TextColor3 = colour
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.RichText = true
	label.Text = lines
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.Parent = label
	gui.Parent = parent
end

-- Where a player should stand to start looking (front of the first row).
function AnimalShowcase.StartPosition(): Vector3
	return Vector3.new(START_X - 14, GROUND + 4, firstZ - STEP_Z / 2)
end

function AnimalShowcase.Start()
	if not (RunService:IsStudio() and Config.Dev.AnimalShowcase) then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "AnimalShowcase"
	folder.Parent = Workspace

	local width = STEP_X * 10 + 30
	local depth = STEP_Z * zoneCount + 10
	local floor = Instance.new("Part")
	floor.Name = "ShowcaseFloor"
	floor.Anchored = true
	floor.Size = Vector3.new(width, 1, depth)
	floor.CFrame = CFrame.new(START_X - 20 + width / 2, GROUND - 0.5, 0)
	floor.Color = Color3.fromRGB(196, 232, 170)
	floor.Material = Enum.Material.SmoothPlastic
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.Parent = folder

	local column: { [number]: number } = {}
	local shown = 0
	for _, animal in AnimalCatalog do
		local zone = animal.ZoneNumber
		column[zone] = (column[zone] or 0) + 1
		local z = firstZ + (zone - 1) * STEP_Z
		local x = START_X + (column[zone] - 1) * STEP_X

		if column[zone] == 1 then
			local sign = Instance.new("Part")
			sign.Name = "Zone_" .. animal.Zone
			sign.Anchored = true
			sign.CanCollide = false
			sign.Transparency = 1
			sign.Size = Vector3.new(1, 1, 1)
			sign.Position = Vector3.new(START_X - 12, GROUND + 3, z)
			sign.Parent = folder
			local zoneName = string.gsub(animal.Zone, "^%d+_", "")
			tag(sign, ("%d  %s"):format(zone, zoneName), Color3.fromRGB(92, 64, 51), 0, 180)
		end

		local template = AssetLibrary.Get(animal.Id)
		if template then
			local part = template:Clone()
			part.Anchored = true
			part.CanCollide = false
			-- Face the walkway on the -Z side of each row.
			part.CFrame = CFrame.new(x, GROUND + part.Size.Y / 2, z) * CFrame.Angles(0, math.pi + Config.ModelFacingYaw, 0)
			part.Parent = folder
			tag(
				part,
				("%s\n<font size=\"14\">%s</font>"):format(animal.Name, animal.Rarity),
				RARITY_COLOURS[animal.Rarity] or Color3.new(0, 0, 0),
				part.Size.Y / 2 + 1.8,
				130
			)
			shown += 1
		end
	end
	print(("[AnimalShowcase] Showing %d of %d animals east of the zoo. Dev > Animal showcase takes you there."):format(shown, #AnimalCatalog))
end

return AnimalShowcase
