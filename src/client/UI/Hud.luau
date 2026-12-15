--!strict
-- Coin counter and zoo rating in the top-left, and the current objective at the top.
-- Reads the Coins, ZooRating, GatesOpen and Objective attributes set by the server.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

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

	-- Zoo rating, under the coins. The rating is how many visitors arrive each minute.
	local rating = Instance.new("Frame")
	rating.Name = "Rating"
	rating.Position = UDim2.new(0, 16, 0, 76)
	rating.Size = UDim2.new(0, 190, 0, 58)
	rating.BackgroundColor3 = Theme.Panel
	rating.Parent = gui
	Theme.Round(rating)
	Theme.Stroke(rating)

	local star = Theme.Label(rating, "★", UDim2.fromOffset(34, 34), UDim2.fromOffset(8, 4))
	star.TextColor3 = Theme.Coin
	star.TextStrokeColor3 = Theme.Text
	star.TextStrokeTransparency = 0.4
	local ratingLabel = Theme.Label(rating, "Zoo rating 0", UDim2.new(1, -54, 0, 30), UDim2.fromOffset(46, 6))
	ratingLabel.TextXAlignment = Enum.TextXAlignment.Left
	local visitorsLabel = Theme.Label(rating, "", UDim2.new(1, -20, 0, 16), UDim2.fromOffset(10, 37))
	visitorsLabel.TextXAlignment = Enum.TextXAlignment.Left
	visitorsLabel.TextTransparency = 0.3

	local function updateRating()
		local value = player:GetAttribute("ZooRating")
		local n = if type(value) == "number" then value else 0
		ratingLabel.Text = "Zoo rating " .. formatNumber(n)
		if player:GetAttribute("GatesOpen") == true then
			visitorsLabel.Text = ("%s visitor%s a minute"):format(formatNumber(n), if n == 1 then "" else "s")
		else
			visitorsLabel.Text = "Visitors come once you're open"
		end
	end
	player:GetAttributeChangedSignal("ZooRating"):Connect(updateRating)
	player:GetAttributeChangedSignal("GatesOpen"):Connect(updateRating)
	updateRating()

	-- The current objective, in a little pill at the top of the screen (only when there is one).
	local objective = Instance.new("TextLabel")
	objective.Name = "Objective"
	objective.AnchorPoint = Vector2.new(0.5, 0)
	objective.Position = UDim2.new(0.5, 0, 0, 16)
	objective.Size = UDim2.fromOffset(0, 40)
	objective.AutomaticSize = Enum.AutomaticSize.X
	objective.BackgroundColor3 = Theme.Panel
	objective.Font = Theme.Font
	objective.TextColor3 = Theme.Text
	objective.TextSize = 22
	objective.Visible = false
	objective.Parent = gui
	Theme.Round(objective, 20)
	Theme.Stroke(objective)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 18)
	pad.Parent = objective

	local function updateObjective()
		local text = player:GetAttribute("Objective")
		if type(text) == "string" and text ~= "" then
			local changed = objective.Text ~= "✦  " .. text
			objective.Text = "✦  " .. text
			objective.Visible = true
			if changed then
				-- A little bounce so a new objective gets noticed.
				objective.Position = UDim2.new(0.5, 0, 0, 4)
				local info = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				TweenService:Create(objective, info, { Position = UDim2.new(0.5, 0, 0, 16) }):Play()
			end
		else
			objective.Visible = false
			objective.Text = ""
		end
	end
	player:GetAttributeChangedSignal("Objective"):Connect(updateObjective)
	updateObjective()
end

return Hud
