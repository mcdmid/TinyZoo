-- Tiny Zoo: SAVE A PEN. Select your plot (Workspace > PenWorkshop > Plots > <name>), paste this
-- whole file into the Command Bar and press Ctrl+Enter. It copies the pen into
-- ReplicatedStorage > Assets > PenDesigns > <name>. A design named "Garden" replaces the Garden
-- pen in the zoo next time you press Play. Press Ctrl+S afterwards to keep it.
local Selection = game:GetService("Selection")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CELL = 5

local plot = Selection:Get()[1]
if plot and not plot:FindFirstChild("PenBase") then
	plot = plot:FindFirstAncestorWhichIsA("Model")
	while plot and not plot:FindFirstChild("PenBase") do
		plot = plot.Parent and plot.Parent:FindFirstAncestorWhichIsA("Model")
	end
end
assert(plot and plot:FindFirstChild("PenBase"), "Select your plot (the Model with a PenBase inside) first")
local base = plot.PenBase

local copy = Instance.new("Model")
copy.Name = plot.Name
local baseCopy = base:Clone()
baseCopy.Parent = copy
copy.PrimaryPart = baseCopy
local pieces, outside, offGrid = 0, 0, 0
for _, child in plot:GetChildren() do
	if child:IsA("Model") and child.PrimaryPart then
		pieces += 1
		local rel = base.CFrame:PointToObjectSpace(child.PrimaryPart.Position)
		if math.abs(rel.X) > 2.5 * CELL or math.abs(rel.Z) > 2.5 * CELL then
			outside += 1
		end
		local s = child.PrimaryPart.Size
		local function bad(v, size)
			local edge = v - size / 2
			return math.abs(edge / CELL - math.round(edge / CELL)) > 0.05
		end
		local sx, sz = s.X, s.Z
		local _, yaw = child.PrimaryPart.CFrame:ToOrientation()
		if math.abs(math.sin(yaw)) > 0.5 then
			sx, sz = sz, sx
		end
		if bad(rel.X + 2.5 * CELL, sx) or bad(rel.Z + 2.5 * CELL, sz) then
			offGrid += 1
		end
		child:Clone().Parent = copy
	end
end
local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder", ReplicatedStorage)
assets.Name = "Assets"
local designs = assets:FindFirstChild("PenDesigns")
if not designs then
	designs = Instance.new("Folder")
	designs.Name = "PenDesigns"
	designs.Parent = assets
end
local old = designs:FindFirstChild(copy.Name)
if old then
	old:Destroy()
end
copy.Parent = designs
game:GetService("ChangeHistoryService"):SetWaypoint("Save pen " .. copy.Name)
print(("[TinyZoo] Saved pen \"%s\": %d pieces.%s%s Press Ctrl+S to keep it."):format(copy.Name, pieces,
	outside > 0 and (" WARNING: %d pieces are outside the 5 x 5 plot."):format(outside) or "",
	offGrid > 0 and (" WARNING: %d pieces are off the 5 stud grid (turn grid snap on and nudge them)."):format(offGrid) or ""))
