-- Tiny Zoo asset setup for the "Paths" set.
-- 1. Import Paths_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > Paths, then press Ctrl+S.
local SPECS = {
	["Path_Dirt_1"] = { Size = Vector3.new(5, 1.875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Dirt_2"] = { Size = Vector3.new(5, 1.875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Dirt_3"] = { Size = Vector3.new(5, 1.875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stepping_1"] = { Size = Vector3.new(5, 2.1875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stepping_2"] = { Size = Vector3.new(5, 2.1875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stepping_3"] = { Size = Vector3.new(5, 2.1875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stone_1"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stone_2"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Stone_3"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Boardwalk_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Boardwalk_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Terracotta_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Terracotta_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Paving_1"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Paving_2"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Path_Paving_3"] = { Size = Vector3.new(5, 1.5625, 5), Collide = false, Precise = false, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported Paths model first")
local out = Instance.new("Model")
out.Name = "Paths"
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
local folder = assets:FindFirstChild("Paths")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Paths"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
