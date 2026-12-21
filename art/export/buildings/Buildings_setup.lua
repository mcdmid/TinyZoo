-- Tiny Zoo asset setup for the "Buildings" set.
-- 1. Import Buildings_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > Buildings, then press Ctrl+S.
local SPECS = {
	["Bld_TicketOffice"] = { Size = Vector3.new(11.25, 16.5625, 9.0625), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_Toilets"] = { Size = Vector3.new(10.625, 13.125, 10.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_SnackStall"] = { Size = Vector3.new(10, 11.5625, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_IceCream"] = { Size = Vector3.new(5.625, 14.375, 5.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_Lemonade"] = { Size = Vector3.new(5.625, 13.75, 5.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_CleanerShed"] = { Size = Vector3.new(5, 7.5, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_AnimalHouse"] = { Size = Vector3.new(10, 13.75, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_Airplane"] = { Size = Vector3.new(22.8125, 10.9375, 17.1875), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_BurgerShack"] = { Size = Vector3.new(10, 11.5625, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_PizzaVan"] = { Size = Vector3.new(10.625, 12.1875, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_PopcornCart"] = { Size = Vector3.new(5, 7.8125, 3.4375), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_SmoothieHut"] = { Size = Vector3.new(10, 15, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_CocoaKiosk"] = { Size = Vector3.new(10, 12.5, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Bld_BubbleTea"] = { Size = Vector3.new(5.625, 13.4375, 5.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["CarB_Mint"] = { Size = Vector3.new(5, 5, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["CarB_Coral"] = { Size = Vector3.new(5, 5, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["CarB_Sunny"] = { Size = Vector3.new(5, 5, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["CarB_Sky"] = { Size = Vector3.new(5, 5, 10), Collide = true, Precise = false, Transparency = 0.0 },
	["CarB_Lilac"] = { Size = Vector3.new(5, 5, 10), Collide = true, Precise = false, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported Buildings model first")
local out = Instance.new("Model")
out.Name = "Buildings"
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
local folder = assets:FindFirstChild("Buildings")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Buildings"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
