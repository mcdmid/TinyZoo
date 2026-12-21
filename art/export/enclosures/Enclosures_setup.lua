-- Tiny Zoo asset setup for the "Enclosures" set.
-- 1. Import Enclosures_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > Enclosures, then press Ctrl+S.
local SPECS = {
	["Garden_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Garden_EnclosureFence"] = { Size = Vector3.new(24.375, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Farm_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Farm_EnclosureFence"] = { Size = Vector3.new(24.375, 3.75, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Pond_EnclosureTile_0_4"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_0_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_0_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_0_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_0_0"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_1_4"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_1_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_1_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_1_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_1_0"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_2_4"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_2_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_2_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_2_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_2_0"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_3_4"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_3_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_3_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_3_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_3_0"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_4_4"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_4_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_4_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_4_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureTile_4_0"] = { Size = Vector3.new(5, 1.25, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Pond_PoolBed"] = { Size = Vector3.new(5, 0.9375, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Pond_PoolWater"] = { Size = Vector3.new(5, 0.3125, 5), Collide = false, Precise = false, Transparency = 0.35 },
	["Pond_PoolWall"] = { Size = Vector3.new(5, 4.375, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Pond_EnclosureFence"] = { Size = Vector3.new(24.375, 5.3125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Woodland_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Woodland_EnclosureFence"] = { Size = Vector3.new(24.375, 3.75, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Mountain_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Mountain_EnclosureFence"] = { Size = Vector3.new(24.375, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Savanna_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Savanna_EnclosureFence"] = { Size = Vector3.new(24.375, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Jungle_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Jungle_EnclosureFence"] = { Size = Vector3.new(24.375, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Desert_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Desert_EnclosureFence"] = { Size = Vector3.new(24.375, 3.4375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["BambooForest_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["BambooForest_EnclosureFence"] = { Size = Vector3.new(24.375, 5, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Outback_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Outback_EnclosureFence"] = { Size = Vector3.new(24.375, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Arctic_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Arctic_EnclosureFence"] = { Size = Vector3.new(24.375, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["Seashore_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Seashore_EnclosureFence"] = { Size = Vector3.new(24.375, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["CoralReef_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["CoralReef_EnclosureFence"] = { Size = Vector3.new(24.375, 6.5625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["CoralReef_EnclosureGlass"] = { Size = Vector3.new(24.375, 5, 24.375), Collide = true, Precise = true, Transparency = 0.55 },
	["Swamp_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Swamp_EnclosureFence"] = { Size = Vector3.new(24.375, 4.6875, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["NightHouse_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["NightHouse_EnclosureFence"] = { Size = Vector3.new(24.375, 5.3125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["DinoValley_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["DinoValley_EnclosureFence"] = { Size = Vector3.new(24.375, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["IceAge_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["IceAge_EnclosureFence"] = { Size = Vector3.new(24.375, 4.0625, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["FairyGlade_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["FairyGlade_EnclosureFence"] = { Size = Vector3.new(25, 3.125, 25), Collide = true, Precise = true, Transparency = 0.0 },
	["Volcano_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["Volcano_EnclosureFence"] = { Size = Vector3.new(24.375, 3.125, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
	["SkyIslands_EnclosureFloor"] = { Size = Vector3.new(25, 1.25, 25), Collide = true, Precise = false, Transparency = 0.0 },
	["SkyIslands_EnclosureFence"] = { Size = Vector3.new(24.375, 4.375, 24.375), Collide = true, Precise = true, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported Enclosures model first")
local out = Instance.new("Model")
out.Name = "Enclosures"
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
local folder = assets:FindFirstChild("Enclosures")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Enclosures"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
