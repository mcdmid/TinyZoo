--!strict
-- Studio-only "Dev" dropdown with test buttons. Never shown in a live game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local DevPanel = {}

function DevPanel.Start()
	if not RunService:IsStudio() then
		return
	end

	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevAction") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = Instance.new("TextButton")
	toggle.Name = "Toggle"
	toggle.AnchorPoint = Vector2.new(1, 0)
	toggle.Position = UDim2.new(1, -16, 0, 16)
	toggle.Size = UDim2.new(0, 120, 0, 40)
	toggle.BackgroundColor3 = Theme.Accent
	toggle.Font = Theme.Font
	toggle.TextColor3 = Color3.new(1, 1, 1)
	toggle.TextScaled = true
	toggle.Text = "Dev ▼"
	toggle.Parent = gui
	Theme.Round(toggle, 10)

	local list = Instance.new("Frame")
	list.Name = "List"
	list.AnchorPoint = Vector2.new(1, 0)
	list.Position = UDim2.new(1, -16, 0, 62)
	list.Size = UDim2.new(0, 200, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundColor3 = Theme.Panel
	list.Visible = false
	list.Parent = gui
	Theme.Round(list, 10)
	Theme.Stroke(list, 2)

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = list

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local order = 0
	local function addButton(text: string, onClick: () -> ())
		order += 1
		local button = Instance.new("TextButton")
		button.LayoutOrder = order
		button.Size = UDim2.new(1, 0, 0, 34)
		button.BackgroundColor3 = Color3.new(1, 1, 1)
		button.Font = Theme.Font
		button.TextColor3 = Theme.Text
		button.TextScaled = true
		button.Text = text
		button.Parent = list
		Theme.Round(button, 8)
		button.Activated:Connect(onClick)
	end

	for _, amount in Config.Dev.CoinButtons do
		addButton(("+%s coins"):format(tostring(amount)), function()
			remote:FireServer("AddCoins", amount)
		end)
	end
	if Config.Dev.AnimalShowcase then
		addButton("Animal showcase", function()
			remote:FireServer("Teleport", "Showcase")
		end)
		addButton("Back to the zoo", function()
			remote:FireServer("Teleport", "Zoo")
		end)
	end
	addButton("Economy report", function()
		remote:FireServer("EconomyReport")
	end)
	addButton("Reset my data", function()
		remote:FireServer("ResetData")
	end)

	toggle.Activated:Connect(function()
		list.Visible = not list.Visible
		toggle.Text = if list.Visible then "Dev ▲" else "Dev ▼"
	end)
end

return DevPanel
