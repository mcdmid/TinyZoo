--!strict
-- Shows game models inside UI using ViewportFrames: one animal, or a whole enclosure.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PenCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PenCatalog"))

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
function ModelView.Pen(parent: GuiObject, pen: PenCatalog.Pen): ViewportFrame
	local vp, camera = newViewport(parent)
	local design = if pen.Design then ModelView.Design(pen.Design) else nil
	local ground = 0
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

return ModelView
