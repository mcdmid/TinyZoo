--!strict
-- Coin counter in the top-left. Reads the Coins attribute set by the server.

local Players = game:GetService("Players")

local Theme = require(script.Parent:WaitForChild("Theme"))

local Hud = {}

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

function Hud.Start()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Coins"
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.new(0, 16, 0, 16)
	panel.Size = UDim2.new(0, 190, 0, 52)
	panel.BackgroundColor3 = Theme.Panel
	panel.Parent = gui
	Theme.Round(panel)
	Theme.Stroke(panel)

	local icon = Instance.new("Frame")
	icon.Name = "CoinIcon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Size = UDim2.new(0, 30, 0, 30)
	icon.BackgroundColor3 = Theme.Coin
	icon.Parent = panel
	Theme.Round(icon, 15)

	local label = Instance.new("TextLabel")
	label.Name = "Amount"
	label.BackgroundTransparency = 1
	label.Position = UDim2.new(0, 50, 0, 0)
	label.Size = UDim2.new(1, -60, 1, 0)
	label.Font = Theme.Font
	label.TextColor3 = Theme.Text
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = "..."
	label.Parent = panel

	local function update()
		local coins = player:GetAttribute("Coins")
		label.Text = if type(coins) == "number" then formatNumber(coins) else "..."
	end
	player:GetAttributeChangedSignal("Coins"):Connect(update)
	update()
end

return Hud
