-- Tiny Zoo asset setup for the "Decor" set.
-- 1. Import Decor_All.fbx with Import 3D (Merge Meshes unticked).
-- 2. Select the imported model in the Explorer.
-- 3. Paste this whole file into the Command Bar and press Ctrl+Enter.
-- It tidies the pieces and moves them to ReplicatedStorage > Assets > Decor, then press Ctrl+S.
local SPECS = {
	["Dec_BlossomTree"] = { Size = Vector3.new(9.375, 10.625, 6.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_AutumnMaple"] = { Size = Vector3.new(6.5625, 11.25, 6.25), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_PalmTree"] = { Size = Vector3.new(6.5625, 10.9375, 5.9375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_FloweringBush"] = { Size = Vector3.new(6.25, 5.3125, 5.9375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_SunflowerBox"] = { Size = Vector3.new(8.125, 12.5, 2.8125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Toadstools"] = { Size = Vector3.new(6.5625, 5, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_MossyRocks"] = { Size = Vector3.new(6.5625, 3.125, 5.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BambooClump"] = { Size = Vector3.new(9.0625, 16.875, 6.25), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_PicnicTable"] = { Size = Vector3.new(8.75, 6.25, 9.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LogBench"] = { Size = Vector3.new(9.6875, 3.75, 3.4375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_ParasolTable"] = { Size = Vector3.new(10, 11.25, 9.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_HayBales"] = { Size = Vector3.new(8.4375, 6.5625, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Signpost"] = { Size = Vector3.new(10.9375, 13.4375, 1.5625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BunnyTopiary"] = { Size = Vector3.new(6.875, 13.4375, 6.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_AnimalFactBoard"] = { Size = Vector3.new(10.9375, 10.9375, 1.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_PandaPhotoBoard"] = { Size = Vector3.new(12.1875, 10.625, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BalloonCart"] = { Size = Vector3.new(6.875, 13.75, 4.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_CoinViewer"] = { Size = Vector3.new(3.4375, 8.125, 4.6875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BirdBath"] = { Size = Vector3.new(5.625, 7.1875, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LilyPond"] = { Size = Vector3.new(11.875, 1.25, 8.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_WishingWell"] = { Size = Vector3.new(9.375, 11.25, 7.5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_StringLights"] = { Size = Vector3.new(15.3125, 10.625, 1.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_PaperLanterns"] = { Size = Vector3.new(9.6875, 11.25, 2.1875), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting"] = { Size = Vector3.new(15.625, 10.3125, 1.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_FlowerArch"] = { Size = Vector3.new(10.9375, 11.25, 1.5625), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_PicketFence"] = { Size = Vector3.new(12.5, 5.625, 2.1875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_PinwheelBed"] = { Size = Vector3.new(9.375, 10, 3.125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_ZooBin"] = { Size = Vector3.new(4.375, 5.9375, 4.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LollipopTree"] = { Size = Vector3.new(6.25, 12.8125, 4.0625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_CupcakeSeat"] = { Size = Vector3.new(6.875, 5.9375, 6.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_GumdropBushes"] = { Size = Vector3.new(7.8125, 3.125, 6.5625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_CandyCaneLamp"] = { Size = Vector3.new(6.875, 14.0625, 2.8125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_IceCreamFountain"] = { Size = Vector3.new(9.0625, 14.375, 9.0625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_DonutArch"] = { Size = Vector3.new(11.25, 10.625, 2.5), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_BlossomSwingTree"] = { Size = Vector3.new(9.6875, 13.4375, 6.875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_FlowerCart"] = { Size = Vector3.new(10.625, 10, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LittleBridge"] = { Size = Vector3.new(12.5, 5, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_ButterflyTopiary"] = { Size = Vector3.new(7.5, 10, 3.75), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_TulipPlanter"] = { Size = Vector3.new(8.75, 6.5625, 3.75), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Birdhouse"] = { Size = Vector3.new(5, 13.125, 5.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BlossomArch"] = { Size = Vector3.new(11.25, 11.25, 3.125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_PicnicBlanket"] = { Size = Vector3.new(10, 3.75, 7.5), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_WateringCanFountain"] = { Size = Vector3.new(10.9375, 8.125, 10.3125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Beehive"] = { Size = Vector3.new(8.75, 9.6875, 7.5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BlossomLantern"] = { Size = Vector3.new(5.625, 11.25, 2.5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BlossomBunny"] = { Size = Vector3.new(5.625, 11.5625, 6.25), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_PineTree"] = { Size = Vector3.new(7.5, 14.6875, 7.5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_WeepingWillow"] = { Size = Vector3.new(7.8125, 10.625, 7.8125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BoxHedge"] = { Size = Vector3.new(5, 3.75, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_CactusPots"] = { Size = Vector3.new(8.75, 9.0625, 3.4375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_FernStump"] = { Size = Vector3.new(7.5, 3.125, 7.1875), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_TikiTorches"] = { Size = Vector3.new(8.125, 10, 1.25), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_StoneLantern"] = { Size = Vector3.new(5, 8.125, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_RockWaterfall"] = { Size = Vector3.new(9.0625, 8.75, 9.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_MushroomLamp"] = { Size = Vector3.new(5.625, 6.875, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_SwingSeat"] = { Size = Vector3.new(13.75, 13.75, 8.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Deckchairs"] = { Size = Vector3.new(10, 5.3125, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_GiantNest"] = { Size = Vector3.new(11.25, 6.25, 10.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Slide"] = { Size = Vector3.new(15, 15.3125, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_SeeSaw"] = { Size = Vector3.new(3.4375, 2.8125, 1.5625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_BunnyRider"] = { Size = Vector3.new(3.75, 0.3125, 3.75), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Sandpit"] = { Size = Vector3.new(10.625, 2.8125, 8.125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_TyreSwing"] = { Size = Vector3.new(8.75, 12.8125, 4.375), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Telescope"] = { Size = Vector3.new(4.375, 10.3125, 8.75), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_FlowerWheelbarrow"] = { Size = Vector3.new(12.5, 5, 4.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Scarecrow"] = { Size = Vector3.new(7.8125, 11.5625, 4.375), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_VeggiePatch"] = { Size = Vector3.new(10.625, 3.75, 5.625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_FlowerBed"] = { Size = Vector3.new(5, 3.125, 5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LampPost"] = { Size = Vector3.new(5.625, 15.3125, 3.125), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_RoundTree"] = { Size = Vector3.new(7.5, 10.3125, 6.25), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_LittleTree"] = { Size = Vector3.new(4.375, 6.875, 4.0625), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Bench"] = { Size = Vector3.new(6.875, 3.75, 2.5), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_Fountain"] = { Size = Vector3.new(8.75, 7.1875, 8.75), Collide = true, Precise = false, Transparency = 0.0 },
	["Dec_SwingSeat_Move"] = { Size = Vector3.new(9.0625, 7.8125, 5.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_SeeSaw_Move"] = { Size = Vector3.new(12.8125, 2.1875, 2.1875), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_BunnyRider_Move"] = { Size = Vector3.new(4.6875, 8.4375, 6.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_TyreSwing_Move"] = { Size = Vector3.new(3.75, 9.375, 4.0625), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_Post"] = { Size = Vector3.new(1.25, 10.3125, 1.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_1"] = { Size = Vector3.new(2.1875, 1.875, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_2"] = { Size = Vector3.new(2.1875, 1.875, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_3"] = { Size = Vector3.new(2.1875, 1.875, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_4"] = { Size = Vector3.new(2.1875, 1.875, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_Bunting_5"] = { Size = Vector3.new(2.1875, 1.875, 0.3125), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_StringLights_Post"] = { Size = Vector3.new(1.25, 10.625, 1.25), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_StringLights_1"] = { Size = Vector3.new(1.5625, 1.875, 0.9375), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_StringLights_2"] = { Size = Vector3.new(1.5625, 1.875, 0.9375), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_StringLights_3"] = { Size = Vector3.new(1.5625, 1.875, 0.9375), Collide = false, Precise = false, Transparency = 0.0 },
	["Dec_StringLights_4"] = { Size = Vector3.new(1.5625, 1.875, 0.9375), Collide = false, Precise = false, Transparency = 0.0 },
}
local Selection = game:GetService("Selection")
local model = Selection:Get()[1]
assert(model, "Select the imported Decor model first")
local out = Instance.new("Model")
out.Name = "Decor"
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
local folder = assets:FindFirstChild("Decor")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = assets
end
folder:ClearAllChildren()
out.Parent = folder
model:Destroy()
Selection:Set({ out })
print(("[TinyZoo] %s ready in ReplicatedStorage > Assets: %d pieces. Missing: %s"):format(out.Name, found, #missing > 0 and table.concat(missing, ", ") or "none"))
