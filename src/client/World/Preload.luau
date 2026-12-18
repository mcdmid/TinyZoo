--!strict
-- Loads the game's 3D models and textures in the background as soon as the player joins,
-- so they're ready before they're needed (Cam, 16 Dec: models popped in late, and the toilet
-- took a while to appear when picked in the Build menu). Most-needed sets go first.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Preload = {}

-- Sets under ReplicatedStorage.Assets, in the order they're wanted.
local FIRST = { "Buildings", "Decor", "WorldKit", "PenKit", "Pens", "Paths", "Characters", "Visitors", "Scenery" }

local function contentOf(root: Instance, out: { Instance })
	for _, d in root:GetDescendants() do
		if d:IsA("MeshPart") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") or d:IsA("SpecialMesh") then
			table.insert(out, d)
		end
	end
end

local function load(list: { Instance })
	-- In batches, so one slow asset doesn't hold up the rest.
	local BATCH = 40
	for i = 1, #list, BATCH do
		local batch = table.move(list, i, math.min(i + BATCH - 1, #list), 1, {})
		pcall(function()
			ContentProvider:PreloadAsync(batch)
		end)
	end
end

function Preload.Start()
	task.spawn(function()
		local assets = ReplicatedStorage:WaitForChild("Assets", 30)
		if not assets then
			return
		end
		local done: { [Instance]: boolean } = {}
		for _, name in FIRST do
			local set = assets:FindFirstChild(name)
			if set then
				done[set] = true
				local list = {}
				contentOf(set, list)
				load(list)
			end
		end
		-- Then everything else (animals of every zone last: there are 200).
		for _, set in assets:GetChildren() do
			if not done[set] then
				local list = {}
				contentOf(set, list)
				load(list)
			end
		end
	end)
end

return Preload
