-- Tiny Zoo asset setup for the "WorldKit" set.
-- 1. Import WorldKit_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > WorldKit, then press Ctrl+S.
local SPECS = {
	["Tile_Grass_1"] = { Size = Vector3.new(5, 1.875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Cobble_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Grass_2"] = { Size = Vector3.new(5, 1.875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Cobble_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Grass_3"] = { Size = Vector3.new(5, 2.1875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Cobble_3"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Tarmac_1"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Tarmac_2"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Pavement"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Tile_Lawn"] = { Size = Vector3.new(5, 1.25, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Block_Grass"] = { Size = Vector3.new(5, 5.625, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Block_Tarmac"] = { Size = Vector3.new(5, 5, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Block_Pavement"] = { Size = Vector3.new(5, 5, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Decal_BayLine"] = { Size = Vector3.new(0.625, 0.3125, 9.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Decal_LaneDash"] = { Size = Vector3.new(1.875, 0.3125, 0.625), Collide = false, Precise = false, Transparency = 0.0 },
	["Decal_SpawnPad"] = { Size = Vector3.new(7.5, 0.3125, 7.5), Collide = false, Precise = false, Transparency = 0.0 },
	["Kerb"] = { Size = Vector3.new(5, 0.3125, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["TallHedge_1"] = { Size = Vector3.new(5, 10, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["TallHedge_2"] = { Size = Vector3.new(5, 10, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["EntranceArch"] = { Size = Vector3.new(30.625, 16.875, 5.625), Collide = true, Precise = true, Transparency = 0.0 },
	["TicketBooth"] = { Size = Vector3.new(11.25, 12.8125, 9.0625), Collide = true, Precise = false, Transparency = 0.0 },
	["Turnstile"] = { Size = Vector3.new(5, 3.4375, 0.625), Collide = false, Precise = false, Transparency = 0.0 },
	["Railing_3"] = { Size = Vector3.new(15, 2.8125, 0.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Lamp"] = { Size = Vector3.new(1.875, 13.4375, 1.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Bench"] = { Size = Vector3.new(6.875, 3.4375, 2.1875), Collide = true, Precise = false, Transparency = 0.0 },
	["Planter"] = { Size = Vector3.new(5, 5.625, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["MapBoard"] = { Size = Vector3.new(6.25, 8.4375, 0.625), Collide = true, Precise = false, Transparency = 0.0 },
	["PlotMarker_Plus"] = { Size = Vector3.new(24.375, 6.875, 24.375), Collide = false, Precise = false, Transparency = 0.0 },
	["PlotMarker_Star"] = { Size = Vector3.new(24.375, 6.875, 24.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Fountain"] = { Size = Vector3.new(8.75, 4.0625, 8.75), Collide = true, Precise = false, Transparency = 0.0 },
	["FountainWater"] = { Size = Vector3.new(6.875, 5, 6.875), Collide = false, Precise = false, Transparency = 0.25 },
	["Tree_Round_1"] = { Size = Vector3.new(6.25, 9.6875, 6.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Tree_Round_2"] = { Size = Vector3.new(5.625, 9.0625, 5.625), Collide = false, Precise = false, Transparency = 0.0 },
	["Car_Mint"] = { Size = Vector3.new(5, 4.6875, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Car_Coral"] = { Size = Vector3.new(5, 4.6875, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Car_Sunny"] = { Size = Vector3.new(5, 4.6875, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Car_Sky"] = { Size = Vector3.new(5, 4.6875, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Car_Lilac"] = { Size = Vector3.new(5, 4.6875, 10), Collide = true, Precise = false, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported WorldKit model first")
local out = Instance.new("Model")
out.Name = "WorldKit"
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
local folder = assets:FindFirstChild("WorldKit")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "WorldKit"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
