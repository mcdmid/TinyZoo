--!strict
-- A chunky little toy airplane built from blocks (cosy pastels), parked in the zoo's car park
-- and on Zoo Island's runway. Walk up to it to travel. Pivot: middle of its wheels on the
-- ground, nose facing -Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- The cosy Blender plane (blender/kit/buildings.py airplane(), Cam 16 Dec: squashed and cute),
-- once Buildings_All.fbx with Bld_Airplane is imported into ReplicatedStorage.Assets.Buildings.
-- Its mesh centre sits this far from the pivot (wheels' middle on the ground, nose -Z).
local MESH_OFFSET = Vector3.new(0, 5.47, -0.31)
local MESH_TURN = 0 -- degrees, in case the imported mesh faces the wrong way

local function meshPlane(): (Model?, BasePart?)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Buildings")
	local source = folder and folder:FindFirstChild("Bld_Airplane", true)
	if not source or not source:IsA("MeshPart") or source.MeshId == "" then
		return nil, nil
	end
	local model = Instance.new("Model")
	model.Name = "Airplane"
	local mesh = source:Clone()
	mesh.Anchored = true
	mesh.CFrame = CFrame.new(MESH_OFFSET) * CFrame.Angles(0, math.rad(MESH_TURN), 0)
	mesh.Parent = model
	model.PrimaryPart = mesh
	model.WorldPivot = CFrame.new(0, 0, 0)
	-- The prompt anchor, by the round door on the left side.
	local door = Instance.new("Part")
	door.Name = "Door"
	door.Anchored = true
	door.CanCollide = false
	door.CanQuery = false
	door.CanTouch = false
	door.Transparency = 1
	door.Size = Vector3.new(0.4, 3, 1.8)
	door.CFrame = CFrame.new(-4.1, 4.4, 5.4)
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
	local body = box(model, Vector3.new(16, 5.5, 5.5), Vector3.new(0, 4.2, 0), C.Body, Enum.PartType.Cylinder, CFrame.Angles(0, math.rad(90), 0))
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
	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	-- The prompt anchor, by the door on the left side.
	local door = box(model, Vector3.new(0.4, 3, 1.8), Vector3.new(-2.75, 4.2, 2.4), C.Stripe)
	door.Name = "Door"
	return model, door
end

return Airplane
