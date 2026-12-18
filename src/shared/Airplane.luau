--!strict
-- A chunky little toy airplane built from blocks (cosy pastels), parked in the zoo's car park
-- and on Zoo Island's runway. Walk up to it to travel. Pivot: middle of its wheels on the
-- ground, nose facing -Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildingSet = require(script.Parent:WaitForChild("BuildingSet"))

local Airplane = {}

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

local C = {
	Body = rgb("fff4e0"),
	Stripe = rgb("8fd0f5"),
	Wing = rgb("ff9e8c"),
	WingDark = rgb("ec8170"),
	Glass = rgb("bfe6f7"),
	Prop = rgb("ffd66b"),
	Dark = rgb("4a3b45"),
	Hub = rgb("e8e3da"),
}

local function box(model: Model, size: Vector3, at: Vector3, colour: Color3, shape: Enum.PartType?, rot: CFrame?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanTouch = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = colour
	part.CFrame = CFrame.new(at) * (rot or CFrame.identity)
	part.Parent = model
	return part
end

-- The cosy Blender plane (blender/kit/buildings.py airplane(); second pass 18 Dec with long
-- wings and an upright propeller), once Buildings_All.fbx with Bld_Airplane is imported into
-- ReplicatedStorage.Assets.Buildings. BuildingSet.Airplane says where its mesh centre sits from
-- the pivot (main wheels' middle on the ground, nose -Z) and the mesh's own size.
local MESH_TURN = 0 -- degrees, in case the imported mesh faces the wrong way

-- Cam's 17 Dec play-test showed the first plane standing on its tail (nose up). If the imported
-- mesh's own box is taller than it is long, it came in tipped over: tip it back so the nose
-- points -Z again. MeshSize is the mesh's size as imported, whatever Size the setup gave it.
local function standUp(mesh: MeshPart): CFrame
	local ok, native = pcall(function()
		return mesh.MeshSize
	end)
	if ok and native and native.Magnitude > 0 and native.Y > native.Z * 1.15 then
		return CFrame.Angles(math.rad(-90), 0, 0)
	end
	return CFrame.identity
end

local function meshPlane(): (Model?, BasePart?)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local fit = BuildingSet.Airplane
	local source = folder and folder:FindFirstChild(fit.Mesh, true)
	if not source or not source:IsA("MeshPart") or source.MeshId == "" then
		return nil, nil
	end
	local model = Instance.new("Model")
	model.Name = "Airplane"
	local mesh = source:Clone() :: MeshPart
	mesh.Anchored = true
	local stand = standUp(mesh)
	if stand ~= CFrame.identity then
		-- Size is along the part's own axes, so it swaps Y and Z with the tip.
		mesh.Size = Vector3.new(fit.Size.X, fit.Size.Z, fit.Size.Y)
	else
		mesh.Size = fit.Size
	end
	mesh.CFrame = CFrame.new(fit.Offset) * CFrame.Angles(0, math.rad(MESH_TURN), 0) * stand
	mesh.Parent = model
	-- No PrimaryPart: with one, PivotTo would use the mesh's own middle and tilt, which sank the
	-- plane into the ground and undid standUp (Cam's 18 Dec play-test).
	model.WorldPivot = CFrame.new(0, 0, 0)
	-- The prompt anchor, by the round door on the left side, just behind the wing.
	local door = Instance.new("Part")
	door.Name = "Door"
	door.Anchored = true
	door.CanCollide = false
	door.CanQuery = false
	door.CanTouch = false
	door.Transparency = 1
	door.Size = Vector3.new(0.4, 3, 1.8)
	door.CFrame = CFrame.new(-4.2, 4.5, 4.7)
	door.Parent = model
	return model, door
end

function Airplane.Build(): (Model, BasePart)
	local cosy, cosyDoor = meshPlane()
	if cosy and cosyDoor then
		return cosy, cosyDoor
	end
	local model = Instance.new("Model")
	model.Name = "Airplane"
	-- Round body: a fat cylinder along Z with a rounded nose and a tapering tail.
	box(model, Vector3.new(16, 5.5, 5.5), Vector3.new(0, 4.2, 0), C.Body, Enum.PartType.Cylinder, CFrame.Angles(0, math.rad(90), 0))
	box(model, Vector3.new(5.6, 1.1, 14), Vector3.new(0, 4.2, 0.5), C.Stripe)
	box(model, Vector3.new(5.6, 5.6, 5.6), Vector3.new(0, 4.2, -7.6), C.Body, Enum.PartType.Ball)
	box(model, Vector3.new(4, 4, 5), Vector3.new(0, 4.8, 9.5), C.Body)
	box(model, Vector3.new(2.6, 2.6, 3), Vector3.new(0, 5.6, 12.6), C.Body)
	-- Windows: a big cockpit and round portholes.
	box(model, Vector3.new(4.4, 1.8, 2.2), Vector3.new(0, 6.2, -6), C.Glass)
	for i = 0, 3 do
		local z = -2 + i * 2.6
		box(model, Vector3.new(0.6, 1.4, 1.4), Vector3.new(2.62, 5, z), C.Glass, Enum.PartType.Cylinder)
		box(model, Vector3.new(0.6, 1.4, 1.4), Vector3.new(-2.62, 5, z), C.Glass, Enum.PartType.Cylinder)
	end
	-- Wings and tail.
	box(model, Vector3.new(20, 0.8, 4.2), Vector3.new(0, 3.6, -1), C.Wing)
	box(model, Vector3.new(20.4, 0.9, 1), Vector3.new(0, 3.6, -3.2), C.WingDark)
	box(model, Vector3.new(8, 0.6, 2.4), Vector3.new(0, 6, 13), C.Wing)
	box(model, Vector3.new(0.7, 4, 2.6), Vector3.new(0, 8.6, 13.2), C.Wing)
	-- Propeller on the nose.
	box(model, Vector3.new(1, 1.2, 1.2), Vector3.new(0, 4.2, -10.5), C.Dark, Enum.PartType.Ball)
	box(model, Vector3.new(0.5, 6, 0.6), Vector3.new(0, 4.2, -10.9), C.Prop)
	box(model, Vector3.new(6, 0.5, 0.6), Vector3.new(0, 4.2, -10.9), C.Prop)
	-- Wheels.
	for _, at in { Vector3.new(-3.6, 1.1, -2), Vector3.new(3.6, 1.1, -2), Vector3.new(0, 1.1, 10.5) } do
		box(model, Vector3.new(0.4, 2.2, 0.4), at + Vector3.new(0, 1.6, 0), C.Dark)
		box(model, Vector3.new(1.2, 2.2, 2.2), at, C.Dark, Enum.PartType.Cylinder)
		box(model, Vector3.new(1.3, 1, 1), at, C.Hub, Enum.PartType.Cylinder)
	end
	model.WorldPivot = CFrame.new(0, 0, 0)
	-- The prompt anchor, by the door on the left side.
	local door = box(model, Vector3.new(0.4, 3, 1.8), Vector3.new(-2.75, 4.2, 2.4), C.Stripe)
	door.Name = "Door"
	return model, door
end

return Airplane
