-- Tiny Zoo asset setup for the "OpenFences" set.
-- 1. Import OpenFences_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > OpenFences, then press Ctrl+S.
local SPECS = {
	["Garden_OpenFence"] = { Size = Vector3.new(24.6875, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Farm_OpenFence"] = { Size = Vector3.new(24.6875, 3.75, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Pond_OpenFence"] = { Size = Vector3.new(24.6875, 5.3125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Woodland_OpenFence"] = { Size = Vector3.new(24.6875, 3.75, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Mountain_OpenFence"] = { Size = Vector3.new(24.6875, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Savanna_OpenFence"] = { Size = Vector3.new(24.6875, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Jungle_OpenFence"] = { Size = Vector3.new(24.6875, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Desert_OpenFence"] = { Size = Vector3.new(24.6875, 3.4375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["BambooForest_OpenFence"] = { Size = Vector3.new(24.6875, 5, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Outback_OpenFence"] = { Size = Vector3.new(24.6875, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Arctic_OpenFence"] = { Size = Vector3.new(24.6875, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Seashore_OpenFence"] = { Size = Vector3.new(24.6875, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["CoralReef_OpenFence"] = { Size = Vector3.new(24.6875, 6.5625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["CoralReef_OpenGlass"] = { Size = Vector3.new(24.6875, 5, 24.375), Collide = true, Precise = true, Transparency = 0.55 },
	["Swamp_OpenFence"] = { Size = Vector3.new(24.6875, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["NightHouse_OpenFence"] = { Size = Vector3.new(24.6875, 5.3125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["DinoValley_OpenFence"] = { Size = Vector3.new(24.6875, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["IceAge_OpenFence"] = { Size = Vector3.new(24.6875, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["FairyGlade_OpenFence"] = { Size = Vector3.new(25, 3.125, 25), Collide = true, Precise = true, Transparency = 0.0 },
	["Volcano_OpenFence"] = { Size = Vector3.new(24.6875, 3.125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["SkyIslands_OpenFence"] = { Size = Vector3.new(24.6875, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported OpenFences model first")
local out = Instance.new("Model")
out.Name = "OpenFences"
local found, missing = 0, {}
local seen = {}
for _, part in model:GetDescendants() do
	local spec = part:IsA("MeshPart") and SPECS[part.Name]
	if spec and not seen[part.Name] then
		seen[part.Name] = true
		found += 1
		local pivot = part.Position
		part.Size = spec.Size
		part.Position = pivot
		part.Anchored = true
		part.CanCollide = spec.Collide
		part.CanQuery = spec.Collide
		part.CanTouch = false
		part.CollisionFidelity = if spec.Precise then Enum.CollisionFidelity.PreciseConvexDecomposition else Enum.CollisionFidelity.Box
		part.Transparency = spec.Transparency
		part.CastShadow = spec.Transparency == 0
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = out
	end
end
for name in SPECS do
	if not seen[name] then table.insert(missing, name) end
end
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end
local folder = assets:FindFirstChild("OpenFences")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "OpenFences"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
