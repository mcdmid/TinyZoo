--!strict
-- Shows game models inside UI using ViewportFrames: animals, enclosures, and everything in the
-- Build menu. Always the very models the game places, so a card never promises something else.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local AmenityModels = require(Shared:WaitForChild("AmenityModels"))
local PathSet = require(Shared:WaitForChild("PathSet"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local DecorParts = require(Shared:WaitForChild("DecorParts"))

local ModelView = {}

local templates: { [string]: BasePart }? = nil

-- Finds a model piece by name in ReplicatedStorage.Assets (same rule as the server's AssetLibrary).
function ModelView.Template(name: string): BasePart?
	if not templates then
		local found: { [string]: BasePart } = {}
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		if assets then
			for _, inst in assets:GetDescendants() do
				local hasMesh = not inst:IsA("MeshPart") or (inst :: MeshPart).MeshId ~= ""
				if inst:IsA("BasePart") and hasMesh and not found[inst.Name] then
					found[inst.Name] = inst
				end
			end
		end
		templates = found
	end
	return (templates :: { [string]: BasePart })[name]
end

-- Downloading models ahead of time: Roblox otherwise fetches one only when it's first drawn, so
-- it pops in seconds late (Studio test, 23 Dec: a crate opened on nothing).
local loads: { [string]: "Loading" | "Loaded" } = {}

-- Starts fetching these models, without waiting. One that failed before is tried again.
function ModelView.Load(names: { string })
	for _, name in names do
		local template = if loads[name] then nil else ModelView.Template(name)
		if template then
			loads[name] = "Loading"
			task.spawn(function()
				local good = true
				local ok = pcall(function()
					ContentProvider:PreloadAsync({ template }, function(_, status: Enum.AssetFetchStatus)
						if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
							good = false
						end
					end)
				end)
				loads[name] = if ok and good then "Loaded" else nil
			end)
		end
	end
end

-- Whether there's still a download worth waiting for.
function ModelView.IsLoading(name: string): boolean
	return loads[name] == "Loading"
end

local function newViewport(parent: GuiObject): (ViewportFrame, Camera)
	local vp = Instance.new("ViewportFrame")
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(190, 190, 190)
	vp.LightColor = Color3.fromRGB(255, 250, 240)
	vp.LightDirection = Vector3.new(-0.6, -1, 0.8)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = vp
	vp.CurrentCamera = camera
	vp.Parent = parent
	return vp, camera
end

-- One animal, facing the camera at a slight angle. Returns the ViewportFrame
-- (set its ImageColor3 to black for a silhouette).
function ModelView.Animal(parent: GuiObject, id: string): ViewportFrame
	local vp, camera = newViewport(parent)
	local template = ModelView.Template(id)
	if template then
		local part = template:Clone()
		part.Anchored = true
		-- Models face -Z, so the camera sits on the -Z side to see their faces.
		part.CFrame = CFrame.new()
		part.Parent = vp
		local size = part.Size
		local radius = size.Magnitude / 2
		local dist = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.05
		local dir = Vector3.new(0.45, 0.3, -1).Unit
		camera.CFrame = CFrame.lookAt(dir * dist, Vector3.zero)
	end
	return vp
end

-- Behind an animal: a warm card with a soft dark glow and a faint shadow, so white animals stand
-- out as well as dark ones (Cam picked this look from a picture, 24 Dec). Put it in before the
-- animal itself. width: the card's; glow: how far the glow reaches; rings: how finely it fades.
ModelView.AnimalCard = Color3.fromRGB(240, 222, 190)
local GLOW_COLOR, SHADOW_COLOR = Color3.fromRGB(96, 66, 44), Color3.fromRGB(70, 44, 24)
local GLOW_IN = 30
local SHADOWS = { { X = 4, Y = 6, Clear = 0.82 }, { X = 2, Y = 3, Clear = 0.78 } }

function ModelView.Shade(holder: GuiObject, id: string, width: number, glow: number, rings: number)
	local strength = 16 / rings -- fewer rings, each darker: the same glow in the middle
	for i = 1, rings do
		local k = (i - 1) / (rings - 1) -- 0 at the outside, 1 in the middle
		local size = glow + (GLOW_IN - glow) * k
		local ring = Instance.new("Frame")
		ring.Name = "Glow"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(math.min(size, width), size)
		ring.BorderSizePixel = 0
		ring.BackgroundColor3 = GLOW_COLOR
		ring.BackgroundTransparency = 1 - (0.014 + 0.048 * k) * strength
		ring.Parent = holder
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 999)
		corner.Parent = ring
	end
	for _, s in SHADOWS do
		local shadow = ModelView.Animal(holder, id)
		shadow.Name = "Shadow"
		shadow.Position = UDim2.fromOffset(s.X, s.Y)
		shadow.ImageColor3 = SHADOW_COLOR
		shadow.ImageTransparency = s.Clear
	end
end

-- A hand-built pen design (Assets > PenDesigns > name), if it has been saved.
function ModelView.Design(name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local designs = assets and assets:FindFirstChild("PenDesigns")
	local design = designs and designs:FindFirstChild(name)
	if design and design:IsA("Model") and design:FindFirstChild("PenBase") then
		return design
	end
	return nil
end

-- A whole enclosure, seen from the front corner: its hand-built design if there is one,
-- otherwise its PenCatalog pieces on a patch of lawn.
-- double: two of them combined into one, with the fence between them open.
function ModelView.Pen(parent: GuiObject, pen: PenCatalog.Pen, double: boolean?): ViewportFrame
	local vp, camera = newViewport(parent)
	local design = if pen.Design then ModelView.Design(pen.Design) else nil
	local ground = 0
	if double then
		for _, side in { -1, 1 } do
			for _, piece in pen.Pieces do
				local name, at = PenCatalog.PieceAt(piece, Vector3.new(0, 0, side * 12.5), 0, if side < 0 then 3 else 1, ModelView.Template)
				local template = ModelView.Template(name)
				if template then
					local part = template:Clone()
					part.Anchored = true
					part.CFrame = at
					part.Parent = vp
				end
			end
		end
		camera.CFrame = CFrame.lookAt(Vector3.new(74, 58, 40), Vector3.new(0, 0, 0))
		return vp
	end
	if design then
		local copy = design:Clone()
		local base = copy:FindFirstChild("PenBase") :: BasePart
		copy.PrimaryPart = base
		-- Floors sit on top of the base and are a block tall, so the walking level is 5 up.
		copy:PivotTo(CFrame.new(0, -base.Size.Y / 2, 0))
		copy.Parent = vp
		ground = 5
	else
		for _, piece in pen.Pieces do
			local template = ModelView.Template(piece.Name)
			if template then
				local part = template:Clone()
				part.Anchored = true
				part.CFrame = CFrame.new(piece.Offset) * CFrame.Angles(0, math.rad(90 * piece.Turn), 0)
				part.Parent = vp
			end
		end
		if not pen.OwnFloor then
			local lawn = Instance.new("Part")
			lawn.Anchored = true
			lawn.Size = Vector3.new(25, 0.5, 25)
			lawn.CFrame = CFrame.new(0, -0.25, 0)
			lawn.Color = Color3.fromRGB(141, 196, 98)
			lawn.Material = Enum.Material.SmoothPlastic
			lawn.Parent = vp
		end
	end
	-- From the visitors' side (+X) and a little south, looking down into the pen.
	local target = Vector3.new(0, ground + 2, 0)
	camera.CFrame = CFrame.lookAt(target + Vector3.new(46, 34, 30), target)
	return vp
end

-- One pen kit piece (a Model from Assets > PenKit), fitted to the frame from the front corner.
function ModelView.Piece(parent: GuiObject, source: Model): ViewportFrame
	local vp, camera = newViewport(parent)
	local copy = source:Clone()
	local cell = copy:FindFirstChild("Cell")
	if cell then
		cell:Destroy() -- just the visible mesh, so the fit is tight
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = vp
	local cf, size = copy:GetBoundingBox()
	local radius = size.Magnitude / 2
	local dist = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.05
	local dir = Vector3.new(0.8, 0.55, 0.6).Unit
	camera.CFrame = CFrame.lookAt(cf.Position + dir * dist, cf.Position)
	return vp
end

-- Build menu cards (Cam, 18 Dec: the icon is literally the model you get) -----------------------

-- Moves the camera back along dir until every corner of every part is inside a frame of this
-- shape (aspect = width / height), so small and tall things both fill their card.
local function fit(camera: Camera, parts: { BasePart }, dir: Vector3, aspect: number)
	local corners: { Vector3 } = {}
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in parts do
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					local at = part.CFrame * (part.Size * Vector3.new(x, y, z))
					table.insert(corners, at)
					low, high = low:Min(at), high:Max(at)
				end
			end
		end
	end
	local target = (low + high) / 2
	local view = CFrame.lookAt(target + dir.Unit, target)
	local tanY = math.tan(math.rad(camera.FieldOfView / 2)) -- the box round a model already leaves some air
	local tanX = tanY * aspect
	local dist = 0
	for _, at in corners do
		local p = view:VectorToObjectSpace(at - target)
		dist = math.max(dist, p.Z + math.abs(p.Y) / tanY, p.Z + math.abs(p.X) / tanX)
	end
	camera.CFrame = CFrame.lookAt(target + dir.Unit * dist, target)
end

-- A viewport of these parts, or nil (nothing made) when there are none to show.
local function show(parent: GuiObject, parts: { BasePart }, dir: Vector3, aspect: number): ViewportFrame?
	if #parts == 0 then
		return nil
	end
	local vp, camera = newViewport(parent)
	-- Softer than the animals' light, so pale things (stone, the fountain) keep their detail.
	vp.Ambient = Color3.fromRGB(155, 155, 155)
	vp.LightColor = Color3.fromRGB(215, 210, 202)
	vp.LightDirection = Vector3.new(dir.X, -1, -dir.Z * 0.6) -- from over the camera's shoulder
	for _, part in parts do
		part.Anchored = true
		part.Parent = vp
	end
	fit(camera, parts, dir, aspect)
	return vp
end

-- A visitor building, the same model AmenityService places. The imported meshes have their
-- doors and counters on the +Z side once AmenityModels has turned them, so look from there.
function ModelView.Amenity(parent: GuiObject, id: string, aspect: number): ViewportFrame?
	local model = AmenityModels.Build(id)
	local parts: { BasePart } = {}
	for _, part in (if model then model:GetDescendants() else {}) do
		if part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(parts, part)
		end
	end
	return show(parent, parts, Vector3.new(0.55, 0.4, 1), aspect)
end

-- A zoo decoration with its extras (like the fountain's water), as ZooBuildService places it.
-- Decor faces -Z, so the camera sits on that side (the fact board's text, the panda's face).
function ModelView.Decor(parent: GuiObject, info: ZooLand.DecorInfo, aspect: number): ViewportFrame?
	local parts: { BasePart } = {}
	for _, entry in DecorParts.List(info, ModelView.Template) do
		local part = entry.Template:Clone()
		part.CFrame = entry.At
		table.insert(parts, part)
	end
	return show(parent, parts, Vector3.new(-0.55, 0.4, -1), aspect)
end

local BRICK = { { Mesh = "Tile_Cobble_1", Y = 4.375 }, { Mesh = "Tile_Cobble_2", Y = 4.375 }, { Mesh = "Tile_Cobble_3", Y = 4.375 } }
local GRASS = { { Mesh = "Tile_Grass_1", Y = 4.688 }, { Mesh = "Tile_Grass_2", Y = 4.688 }, { Mesh = "Tile_Grass_3", Y = 4.844 } }

-- A 2 x 2 patch of this path style, using every variant LandService mixes when it's laid, at
-- the same heights ("Grass" = what digging a path up leaves).
function ModelView.Path(parent: GuiObject, style: string, aspect: number): ViewportFrame?
	local tiles = if style == "Brick" then BRICK elseif style == "Grass" then GRASS else PathSet[style]
	local parts: { BasePart } = {}
	for i = 0, if tiles then 3 else -1 do
		local tile = tiles[i % #tiles + 1]
		local template = ModelView.Template(tile.Mesh)
		if template then
			local part = template:Clone()
			part.CFrame = CFrame.new((i % 2) * 5, tile.Y, (i // 2) * 5)
			table.insert(parts, part)
		end
	end
	return show(parent, parts, Vector3.new(0.6, 0.9, 1), aspect)
end

return ModelView
