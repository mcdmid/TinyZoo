--!strict
-- Builds the amenity models from plain blocks (cheap on phones: 8-16 parts each), so the
-- server and the build-mode ghost use the same shapes. Each model's pivot is the middle of
-- its footprint at ground level, with its front facing -Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingSet = require(script.Parent:WaitForChild("BuildingSet"))
local Config = require(script.Parent:WaitForChild("Config"))

local AmenityModels = {}

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

local C = {
	Cream = rgb("fff4e0"),
	White = rgb("ffffff"),
	Stone = rgb("d9cbb4"),
	Wood = rgb("b9824f"),
	WoodDark = rgb("8f6040"),
	Teal = rgb("5cc2b8"),
	TealLight = rgb("8fded4"),
	Blue = rgb("6aa6e8"),
	Pink = rgb("f59fb8"),
	Peach = rgb("ffc59a"),
	Red = rgb("ee6f6f"),
	Mint = rgb("a8e6c2"),
	Yellow = rgb("ffd84d"),
	Green = rgb("6fbf62"),
	Grey = rgb("9aa3ad"),
	Dark = rgb("4a3b45"),
	Tan = rgb("e2b46c"),
}

type Builder = { Model: Model, Root: BasePart }

local function start(name: string, w: number, d: number): Builder
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.Transparency = 1
	root.Size = Vector3.new(w * 5 - 0.4, 0.4, d * 5 - 0.4)
	root.CFrame = CFrame.new(0, 0.2, 0)
	root.Parent = model
	model.PrimaryPart = root
	return { Model = model, Root = root }
end

local function box(b: Builder, size: Vector3, at: Vector3, color: Color3, rot: number?, collide: boolean?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = collide ~= false
	part.CanTouch = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.Color = color
	part.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(rot or 0))
	part.Parent = b.Model
	return part
end

local function sign(part: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = C.Dark
	label.Text = text
	label.Parent = gui
	gui.Parent = part
end

local function toilets(): Model
	local b = start("Toilets", 2, 2)
	box(b, Vector3.new(9.6, 0.4, 9.6), Vector3.new(0, 0.2, 0), C.Stone)
	box(b, Vector3.new(8, 6, 6), Vector3.new(0, 3.4, 1), C.Cream)
	box(b, Vector3.new(9, 0.8, 7.4), Vector3.new(0, 6.8, 1), C.Teal)
	box(b, Vector3.new(7, 0.6, 5.4), Vector3.new(0, 7.5, 1), C.TealLight)
	box(b, Vector3.new(2, 3.6, 0.25), Vector3.new(-1.9, 2.2, -2.1), C.Blue)
	box(b, Vector3.new(2, 3.6, 0.25), Vector3.new(1.9, 2.2, -2.1), C.Pink)
	box(b, Vector3.new(0.3, 0.3, 0.2), Vector3.new(-1.3, 2.2, -2.3), C.Yellow, nil, false)
	box(b, Vector3.new(0.3, 0.3, 0.2), Vector3.new(1.3, 2.2, -2.3), C.Yellow, nil, false)
	local board = box(b, Vector3.new(5, 1.4, 0.3), Vector3.new(0, 5.1, -2.2), C.White, nil, false)
	sign(board, "🚻 Toilets")
	-- A little hedge either side of the doors.
	box(b, Vector3.new(1.4, 1.2, 1.4), Vector3.new(-3.9, 1, -3.2), C.Green, nil, false)
	box(b, Vector3.new(1.4, 1.2, 1.4), Vector3.new(3.9, 1, -3.2), C.Green, nil, false)
	return b.Model
end

local function snackStall(): Model
	local b = start("SnackStall", 2, 2)
	box(b, Vector3.new(9.6, 0.4, 9.6), Vector3.new(0, 0.2, 0), C.Stone)
	box(b, Vector3.new(8, 3.4, 5), Vector3.new(0, 2.1, 1), C.Peach)
	box(b, Vector3.new(8.6, 0.4, 2.2), Vector3.new(0, 3.9, -1.6), C.Wood)
	for _, x in { -3.9, 3.9 } do
		for _, z in { -2.4, 3.2 } do
			box(b, Vector3.new(0.4, 4.4, 0.4), Vector3.new(x, 6.1, z), C.WoodDark)
		end
	end
	-- Striped awning.
	for i = 0, 4 do
		box(b, Vector3.new(1.8, 0.35, 6.6), Vector3.new(-3.6 + i * 1.8, 8.4, 0.4), if i % 2 == 0 then C.Red else C.White, nil, false)
	end
	local board = box(b, Vector3.new(6, 1.4, 0.3), Vector3.new(0, 9.4, -2.8), C.Yellow, nil, false)
	sign(board, "🥨 Snacks")
	-- Treats on the counter.
	box(b, Vector3.new(0.9, 0.9, 0.9), Vector3.new(-2.5, 4.55, -1.6), C.Tan, nil, false)
	box(b, Vector3.new(0.9, 1.2, 0.9), Vector3.new(-1, 4.7, -1.6), C.Pink, nil, false)
	box(b, Vector3.new(0.9, 0.7, 0.9), Vector3.new(2.4, 4.45, -1.6), C.Mint, nil, false)
	return b.Model
end

local function iceCream(): Model
	local b = start("IceCream", 1, 1)
	box(b, Vector3.new(3.6, 2.2, 2.4), Vector3.new(0, 1.9, 0), C.Pink)
	box(b, Vector3.new(3.8, 0.3, 2.6), Vector3.new(0, 3.15, 0), C.White)
	box(b, Vector3.new(0.4, 1.3, 1.3), Vector3.new(-1.9, 0.65, 0), C.Dark)
	box(b, Vector3.new(0.4, 1.3, 1.3), Vector3.new(1.9, 0.65, 0), C.Dark)
	box(b, Vector3.new(0.25, 3.4, 0.25), Vector3.new(0.6, 4.9, 0.6), C.White, nil, false)
	box(b, Vector3.new(4.2, 0.4, 4.2), Vector3.new(0.6, 6.7, 0.6), C.Mint, nil, false)
	box(b, Vector3.new(2.8, 0.4, 2.8), Vector3.new(0.6, 7.05, 0.6), C.White, nil, false)
	-- A giant cone on the lid.
	box(b, Vector3.new(0.8, 1.2, 0.8), Vector3.new(-1, 3.9, -0.4), C.Tan, nil, false)
	box(b, Vector3.new(1.1, 1, 1.1), Vector3.new(-1, 4.95, -0.4), C.Pink, nil, false)
	return b.Model
end

local function cleanerShed(): Model
	local b = start("CleanerShed", 1, 1)
	box(b, Vector3.new(4, 4.2, 3.4), Vector3.new(0, 2.1, 0.5), C.Green)
	box(b, Vector3.new(4.6, 0.6, 4.2), Vector3.new(0, 4.5, 0.4), C.WoodDark)
	box(b, Vector3.new(1.6, 3, 0.2), Vector3.new(0, 1.5, -1.25), C.Cream)
	box(b, Vector3.new(0.2, 3.6, 0.2), Vector3.new(1.75, 1.9, -1.7), C.Wood, 12, false)
	box(b, Vector3.new(0.9, 0.7, 0.45), Vector3.new(2.05, 0.35, -1.7), C.Yellow, nil, false)
	box(b, Vector3.new(1.1, 1.5, 1.1), Vector3.new(-1.6, 0.75, -1.7), C.Grey)
	box(b, Vector3.new(1.2, 0.2, 1.2), Vector3.new(-1.6, 1.6, -1.7), C.Dark, nil, false)
	return b.Model
end

-- A little lemonade cart: a yellow stand with a striped canopy and a big jug on top.
local function lemonade(): Model
	local b = start("Lemonade", 1, 1)
	box(b, Vector3.new(3.8, 2.4, 2.4), Vector3.new(0, 1.6, 0.2), C.Yellow)
	box(b, Vector3.new(4, 0.3, 2.6), Vector3.new(0, 2.95, 0.2), C.White)
	box(b, Vector3.new(0.3, 3.2, 0.3), Vector3.new(-1.75, 4.6, 1.2), C.White, nil, false)
	box(b, Vector3.new(0.3, 3.2, 0.3), Vector3.new(1.75, 4.6, 1.2), C.White, nil, false)
	box(b, Vector3.new(4.4, 0.35, 3), Vector3.new(0, 6.3, 0.4), C.Mint, nil, false)
	box(b, Vector3.new(4.4, 0.35, 1), Vector3.new(0, 6.65, 0.4), C.White, nil, false)
	-- The jug and two cups on the counter.
	box(b, Vector3.new(0.9, 1.1, 0.9), Vector3.new(-0.9, 3.65, -0.4), C.TealLight, nil, false)
	box(b, Vector3.new(0.7, 0.2, 0.7), Vector3.new(-0.9, 4.3, -0.4), C.Yellow, nil, false)
	box(b, Vector3.new(0.45, 0.6, 0.45), Vector3.new(0.5, 3.4, -0.5), C.Pink, nil, false)
	box(b, Vector3.new(0.45, 0.6, 0.45), Vector3.new(1.2, 3.4, -0.5), C.Pink, nil, false)
	-- A wheel at each end.
	box(b, Vector3.new(0.4, 1, 1), Vector3.new(-2, 0.5, 0.2), C.Dark)
	box(b, Vector3.new(0.4, 1, 1), Vector3.new(2, 0.5, 0.2), C.Dark)
	return b.Model
end

-- The Animal House: a little red barn with a white-trimmed door and a hay loft.
local function animalHouse(): Model
	local b = start("AnimalHouse", 2, 2)
	box(b, Vector3.new(8.4, 5.4, 7.4), Vector3.new(0, 2.7, 0.3), C.Red)
	box(b, Vector3.new(9.2, 0.6, 8.2), Vector3.new(0, 5.7, 0.3), C.WoodDark)
	box(b, Vector3.new(7.6, 1.4, 7.4), Vector3.new(0, 6.7, 0.3), C.Red)
	box(b, Vector3.new(5.6, 1.2, 7.4), Vector3.new(0, 8, 0.3), C.Red)
	box(b, Vector3.new(6.4, 0.5, 8.2), Vector3.new(0, 8.7, 0.3), C.WoodDark)
	-- Big doors with a white X frame.
	box(b, Vector3.new(3.6, 4, 0.3), Vector3.new(0, 2, -3.5), C.Cream)
	box(b, Vector3.new(3.2, 3.6, 0.2), Vector3.new(0, 2, -3.62), C.WoodDark)
	box(b, Vector3.new(0.35, 4.6, 0.15), Vector3.new(0, 2, -3.72), C.White, 38)
	box(b, Vector3.new(0.35, 4.6, 0.15), Vector3.new(0, 2, -3.72), C.White, -38)
	-- The loft window with hay.
	box(b, Vector3.new(1.8, 1.4, 0.3), Vector3.new(0, 6.8, -3.5), C.Cream)
	box(b, Vector3.new(1.4, 1, 0.2), Vector3.new(0, 6.75, -3.62), C.Tan)
	-- A heart sign over the doors.
	box(b, Vector3.new(1.2, 1, 0.2), Vector3.new(0, 4.7, -3.62), C.Pink, 45)
	return b.Model
end

-- Kinds that only have a Blender mesh (Cam, 21 Dec): a simple labelled stall until it's imported.
local function plainFor(id: string): (() -> Model)?
	for _, info in Config.Amenities.Kinds do
		if info.Id == id then
			return function()
				local w, d = info.W * 5, info.D * 5
				local b = start(id, info.W, info.D)
				box(b, Vector3.new(w - 1, 3.4, d - 1), Vector3.new(0, 1.7, 0), C.Peach)
				box(b, Vector3.new(w - 0.6, 0.5, d - 0.6), Vector3.new(0, 6, 0), C.Red)
				for _, side in { -1, 1 } do
					box(b, Vector3.new(0.3, 2.6, 0.3), Vector3.new(side * (w / 2 - 0.8), 4.6, 0), C.Wood)
				end
				local board = box(b, Vector3.new(w - 1.4, 1.2, 0.2), Vector3.new(0, 2, 0.4 - d / 2), C.White, nil, false)
				sign(board, info.Icon .. " " .. info.Name)
				return b.Model
			end
		end
	end
	return nil
end

local BUILDERS: { [string]: () -> Model } = {
	AnimalHouse = animalHouse,
	Lemonade = lemonade,
	Toilets = toilets,
	SnackStall = snackStall,
	IceCream = iceCream,
	CleanerShed = cleanerShed,
}

-- A new model of this amenity (not parented), or nil for an unknown kind.
-- The cosy Blender mesh for this kind (ReplicatedStorage.Assets.Buildings), if it's imported.
local function meshFor(kind: string): BasePart?
	local fit = BuildingSet.Amenities[kind]
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local part = if fit and folder then folder:FindFirstChild(fit.Mesh, true) else nil
	if part and part:IsA("MeshPart") and part.MeshId ~= "" then
		return part
	end
	return nil
end

-- A new model of this amenity (not parented), or nil for an unknown kind. Uses the cosy
-- mesh when it's imported, otherwise the block model.
function AmenityModels.Build(kind: string): Model?
	local build = BUILDERS[kind] or plainFor(kind)
	if not build then
		return nil
	end
	local model = build()
	local mesh = meshFor(kind)
	local fit = BuildingSet.Amenities[kind]
	if mesh and fit and model.PrimaryPart then
		local root = model.PrimaryPart
		for _, child in model:GetChildren() do
			if child ~= root then
				child:Destroy()
			end
		end
		local part = mesh:Clone()
		part.Name = "Building"
		part.Anchored = true
		-- The mesh's front faces +Z; amenities face -Z, so turn it round.
		part.CFrame = root.CFrame * CFrame.new(0, -root.Size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0) * CFrame.new(fit.Offset)
		part.Parent = model
	end
	return model
end

return AmenityModels
