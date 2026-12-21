-- Tiny Zoo asset setup for the "Visitors" set.
-- 1. Import Visitors_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > Visitors, then press Ctrl+S.
local SPECS = {
	["Visitor_01"] = { Size = Vector3.new(4.375, 5.3125, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_02"] = { Size = Vector3.new(5.625, 8.75, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_03"] = { Size = Vector3.new(5.3125, 5, 3.4375), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_04"] = { Size = Vector3.new(4.375, 5.9375, 4.0625), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_05"] = { Size = Vector3.new(5.625, 5.3125, 4.0625), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_06"] = { Size = Vector3.new(4.375, 5.3125, 4.6875), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_07"] = { Size = Vector3.new(5, 5.9375, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_08"] = { Size = Vector3.new(5, 5.9375, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_09"] = { Size = Vector3.new(5.3125, 5.3125, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_10"] = { Size = Vector3.new(4.375, 5.625, 3.4375), Collide = false, Precise = false, Transparency = 0.0 },
	["Visitor_11"] = { Size = Vector3.new(5, 5.9375, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_01"] = { Size = Vector3.new(5.9375, 6.25, 3.4375), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_02"] = { Size = Vector3.new(5.3125, 5.625, 4.0625), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_03"] = { Size = Vector3.new(5.625, 6.25, 4.0625), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_04"] = { Size = Vector3.new(5.9375, 5, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_05"] = { Size = Vector3.new(5.625, 5.625, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_06"] = { Size = Vector3.new(5.625, 7.5, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_07"] = { Size = Vector3.new(4.375, 7.1875, 5), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_08"] = { Size = Vector3.new(5.625, 6.25, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_09"] = { Size = Vector3.new(5.625, 5.3125, 3.4375), Collide = false, Precise = false, Transparency = 0.0 },
	["Vip_10"] = { Size = Vector3.new(5.625, 8.125, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported Visitors model first")
local out = Instance.new("Model")
out.Name = "Visitors"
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
local folder = assets:FindFirstChild("Visitors")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Visitors"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
