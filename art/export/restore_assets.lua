-- Moves the model sets you inserted into Workspace (Insert from File) into ReplicatedStorage > Assets.
-- Paste the whole file into Studio's Command Bar and press Enter.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end
for _, name in { "WorldKit", "Pens", "Creatures", "Characters" } do
	local model = workspace:FindFirstChild(name)
	if model then
		local folder = assets:FindFirstChild(name)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = name
			folder.Parent = assets
		end
		folder:ClearAllChildren()
		model.Parent = folder
		print("[TinyZoo] " .. name .. " moved to ReplicatedStorage > Assets")
	else
		warn("[TinyZoo] " .. name .. " not found in Workspace. Insert assets/" .. name .. "/" .. name .. ".rbxm first.")
	end
end
