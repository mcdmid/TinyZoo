--!strict
-- Finds model pieces in ReplicatedStorage.Assets by name, and tells the place owner
-- (on screen) about any that are missing, so a forgotten import is easy to spot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AssetLibrary = {}

local pieces: { [string]: BasePart }? = nil
local missing: { [string]: boolean } = {}

local function index(): { [string]: BasePart }
	if pieces then
		return pieces
	end
	local found: { [string]: BasePart } = {}
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if assets then
		for _, inst in assets:GetDescendants() do
			-- A MeshPart with no mesh is invisible, so treat it as missing.
			local hasMesh = not inst:IsA("MeshPart") or (inst :: MeshPart).MeshId ~= ""
			if inst:IsA("BasePart") and hasMesh and not found[inst.Name] then
				found[inst.Name] = inst
			end
		end
	end
	pieces = found
	return found
end

-- Returns the template part, or nil (and remembers the name) if it isn't imported.
function AssetLibrary.Get(name: string): BasePart?
	local part = index()[name]
	if not part then
		missing[name] = true
	end
	return part
end

-- Like Get, but for optional pieces: a missing one isn't reported.
function AssetLibrary.Find(name: string): BasePart?
	return index()[name]
end

-- Call once after every service has started.
function AssetLibrary.ReportMissing()
	local names = {}
	for name in missing do
		table.insert(names, name)
	end
	if #names == 0 then
		return
	end
	table.sort(names)
	local text = ("Tiny Zoo: %d model pieces are missing, so parts of the game won't show. "
		.. "Import them (README). Missing: %s"):format(
		#names,
		table.concat(names, ", ", 1, math.min(#names, 12)) .. (if #names > 12 then ", ..." else "")
	)
	warn("[AssetLibrary] " .. text)

	local function show(player: Player)
		if not (RunService:IsStudio() or player.UserId == game.CreatorId) then
			return
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "MissingModelsWarning"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -16)
		label.Size = UDim2.new(0.7, 0, 0, 64)
		label.BackgroundColor3 = Color3.fromRGB(255, 236, 200)
		label.TextColor3 = Color3.fromRGB(120, 60, 30)
		label.TextWrapped = true
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.Text = text
		label.Parent = gui
		local corner = Instance.new("UICorner")
		corner.Parent = label
		gui.Parent = player:WaitForChild("PlayerGui")
	end
	Players.PlayerAdded:Connect(show)
	for _, player in Players:GetPlayers() do
		task.spawn(show, player)
	end
end

return AssetLibrary
