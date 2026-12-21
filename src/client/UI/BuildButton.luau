--!strict
-- The round Build button on the right edge of the screen (clear of the phone's thumbstick
-- and jump button). It opens the Build menu: amenities for the visitors (ZooBuildMenu) and
-- the decor pieces for your nearest enclosure. Shown once you own an enclosure, hidden while
-- building or while a menu is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local UpgradesMenu = require(script.Parent:WaitForChild("UpgradesMenu"))
local ZooBuildMenu = require(script.Parent:WaitForChild("ZooBuildMenu"))

local BuildButton = {}

-- Built enclosures in the zoo: plot number -> its model.
local function builtPlots(): { [number]: Model }
	local list = {}
	local root = Workspace:FindFirstChild("ZooPlots")
	if not root then
		return list
	end
	for _, model in root:GetChildren() do
		local n = tonumber(string.match(model.Name, "^Plot(%d+)$") or "")
		if n and model:IsA("Model") and type(model:GetAttribute("Pen")) == "string" then
			list[n] = model
		end
	end
	return list
end

function BuildButton.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "BuildButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 2
	gui.Parent = player:WaitForChild("PlayerGui")

	local button = Theme.IconButton(gui, "🔨", nil, Theme.Sun, 72)
	button.Name = "Build"
	-- Just below Settings with a mouse; on touch, above the jump button, under your thumb. (The
	-- jump button comes and goes with the character, so this is checked again below.)
	local function dock()
		if Theme.IsTouch() then
			local size = if Theme.IsPhone() then 72 else 92
			button.Size = UDim2.fromOffset(size, size)
			HudLayout.AboveJump(gui, button)
		else
			button.AnchorPoint = Vector2.new(1, 0)
			button.Position = UDim2.new(1, -16, 0, 88)
			button.Size = UDim2.fromOffset(72, 72)
		end
	end
	HudLayout.Watch(dock)
	button.Visible = false

	-- Nikki suggested building: the button bobs until it's pressed.
	local hintScale = Instance.new("UIScale")
	hintScale.Parent = button
	local hintTween = TweenService:Create(hintScale, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.18 })
	local function updateHint()
		if player:GetAttribute("BuildHint") == true then
			hintTween:Play()
		else
			hintTween:Cancel()
			hintScale.Scale = 1
		end
	end
	player:GetAttributeChangedSignal("BuildHint"):Connect(updateHint)
	updateHint()
	local buildOpened = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuildOpened") :: RemoteEvent

	button.Activated:Connect(function()
		buildOpened:FireServer()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local best: number?, bestPen: string?, bestDist = nil, nil, math.huge
		for n, model in builtPlots() do
			local d = if root then (model:GetPivot().Position - root.Position).Magnitude else 0
			if d < bestDist then
				best, bestPen, bestDist = n, model:GetAttribute("Pen") :: string, d
			end
		end
		if not best then
			Popup.Toast("Build an enclosure first: walk up to an empty plot's sign.")
			return
		end
		local plot, pen = best :: number, bestPen
		ZooBuildMenu.Open(function()
			UpgradesMenu.Open(plot, pen, true)
		end)
	end)

	-- Show it only for the zoo's owner, once there's something to decorate, and never on
	-- top of build mode or a menu.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.25 then
			return
		end
		elapsed = 0
		dock()
		local root = Workspace:FindFirstChild("ZooPlots")
		local isOwner = root ~= nil and root:GetAttribute("OwnerId") == player.UserId
		local menuOpen = false
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			for _, name in { "UpgradesMenu", "GachaMenu", "BuildMenu", "LandMenu", "DecorPlacer", "ZooBuildMenu", "ZooPlacer" } do
				if playerGui:FindFirstChild(name) then
					menuOpen = true
				end
			end
			local dialogue = playerGui:FindFirstChild("Dialogue")
			if dialogue and dialogue:IsA("ScreenGui") and dialogue.Enabled then
				menuOpen = true
			end
		end
		button.Visible = isOwner and not menuOpen and next(builtPlots()) ~= nil
	end)
end

return BuildButton
