--!strict
-- Coin counter and zoo rating in the top-left, and the current objective at the top.
-- Reads the Coins, ZooRating, GatesOpen and Objective attributes set by the server, and
-- Happiness / VisitorWish (how happy visitors are with the amenities) once the gates open.
-- Kept small and up out of the way of the thumbstick and jump button on phones.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local Hud = {}

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

-- A cream pill with a round badge poking out of its left end.
local function pill(parent: Instance, name: string, y: number, width: number, badgeColor: Color3, badgeText: string): (Frame, TextLabel, Frame)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = UDim2.fromOffset(30, y)
	frame.Size = UDim2.fromOffset(width, 48)
	frame.BackgroundColor3 = Theme.Panel
	frame.Parent = parent
	Theme.Round(frame, 999)
	Theme.Stroke(frame, 3)

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.new(0, 0, 0.5, 0)
	badge.Size = UDim2.fromOffset(54, 54)
	badge.BackgroundColor3 = badgeColor
	badge.Parent = frame
	Theme.Round(badge, 999)
	Theme.Stroke(badge, 3, Color3.new(1, 1, 1))
	-- An inner ring makes it read as a coin / medal.
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.68, 0.68)
	ring.BackgroundTransparency = 1
	ring.Parent = badge
	Theme.Round(ring, 999)
	Theme.Stroke(ring, 2.5, badgeColor:Lerp(Color3.new(1, 1, 1), 0.5))
	local glyph = Theme.Label(badge, badgeText, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.2, 0.18))
	glyph.TextColor3 = Color3.new(1, 1, 1)

	local amount = Instance.new("TextLabel")
	amount.Name = "Amount"
	amount.BackgroundTransparency = 1
	amount.Position = UDim2.fromOffset(36, 0)
	amount.Size = UDim2.new(1, -50, 1, 0)
	amount.Font = Theme.Font
	amount.TextSize = 28
	amount.TextColor3 = Theme.Text
	amount.TextXAlignment = Enum.TextXAlignment.Left
	amount.Text = "..."
	amount.Parent = frame
	return frame, amount, badge
end

local function bump(target: GuiObject)
	local scale = target:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = target
	scale.Scale = 1.18
	TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function Hud.Start()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Everything sits in one corner group that shrinks a little on short phone screens.
	local corner = Instance.new("Frame")
	corner.Name = "TopLeft"
	corner.BackgroundTransparency = 1
	corner.Position = UDim2.fromOffset(12, 12)
	corner.Size = UDim2.fromOffset(260, 190)
	corner.Parent = gui
	local fit = Instance.new("UIScale")
	fit.Parent = corner
	local camera = Workspace.CurrentCamera
	local function refit()
		fit.Scale = if camera.ViewportSize.Y < 500 then 0.85 else 1
	end
	refit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)

	-- Coins.
	local _coins, coinLabel, coinBadge = pill(corner, "Coins", 6, 190, Theme.Coin, "")
	local lastCoins: number? = nil
	local function update()
		local coins = player:GetAttribute("Coins")
		if type(coins) == "number" then
			coinLabel.Text = formatNumber(coins)
			if lastCoins and coins > lastCoins then
				bump(coinBadge)
			end
			lastCoins = coins
		else
			coinLabel.Text = "..."
		end
	end
	player:GetAttributeChangedSignal("Coins"):Connect(update)
	update()

	-- Zoo rating, under the coins. The rating is how many visitors arrive each minute.
	local rating, ratingLabel, ratingBadge = pill(corner, "Rating", 66, 190, Theme.Berry, "★")
	ratingLabel.Size = UDim2.new(1, -50, 0, 30)
	ratingLabel.Position = UDim2.fromOffset(36, 2)
	ratingLabel.TextSize = 24
	local visitorsLabel = Theme.Body(rating, "", 14, UDim2.new(1, -50, 0, 16), UDim2.fromOffset(36, 28))
	visitorsLabel.TextXAlignment = Enum.TextXAlignment.Left
	visitorsLabel.TextWrapped = false

	local lastRating: number? = nil
	local function updateRating()
		local value = player:GetAttribute("ZooRating")
		local n = if type(value) == "number" then value else 0
		ratingLabel.Text = "Rating " .. formatNumber(n)
		if player:GetAttribute("GatesOpen") == true then
			visitorsLabel.Text = ("%s visitor%s a minute"):format(formatNumber(n), if n == 1 then "" else "s")
		else
			visitorsLabel.Text = "Opens with a ticket office"
		end
		if lastRating and n > lastRating then
			bump(ratingBadge)
		end
		lastRating = n
	end
	player:GetAttributeChangedSignal("ZooRating"):Connect(updateRating)
	player:GetAttributeChangedSignal("GatesOpen"):Connect(updateRating)
	updateRating()

	-- Visitor happiness, under the rating (once the zoo is open). The small line says what
	-- they'd like next, so it's a gentle nudge to build toilets, snack stalls and so on.
	local happy, happyLabel, happyBadge = pill(corner, "Happiness", 126, 190, Theme.Leaf, "☺")
	happyLabel.Size = UDim2.new(1, -50, 0, 30)
	happyLabel.Position = UDim2.fromOffset(36, 2)
	happyLabel.TextSize = 24
	local wishLabel = Theme.Body(happy, "", 13, UDim2.new(1, -50, 0, 16), UDim2.fromOffset(36, 28))
	wishLabel.TextXAlignment = Enum.TextXAlignment.Left
	wishLabel.TextWrapped = false
	wishLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local lastHappy: number? = nil
	local function updateHappy()
		local value = player:GetAttribute("Happiness")
		local open = player:GetAttribute("GatesOpen") == true
		happy.Visible = open and type(value) == "number"
		if type(value) ~= "number" then
			return
		end
		happyLabel.Text = ("Happy %d%%"):format(value)
		local wish = player:GetAttribute("VisitorWish")
		wishLabel.Text = if type(wish) == "string" then wish else "Visitors are loving it!"
		happyBadge.BackgroundColor3 = if value >= 80 then Theme.Leaf elseif value >= 50 then Theme.Sun else Theme.Peach
		if lastHappy and value > lastHappy then
			bump(happyBadge)
		end
		lastHappy = value
	end
	player:GetAttributeChangedSignal("Happiness"):Connect(updateHappy)
	player:GetAttributeChangedSignal("VisitorWish"):Connect(updateHappy)
	player:GetAttributeChangedSignal("GatesOpen"):Connect(updateHappy)
	updateHappy()

	-- The current objective, in a ribbon at the top of the screen (only when there is one).
	local objective = Instance.new("TextLabel")
	objective.Name = "Objective"
	objective.AnchorPoint = Vector2.new(0.5, 0)
	objective.Position = UDim2.new(0.5, 0, 0, 12)
	objective.Size = UDim2.fromOffset(0, 44)
	objective.AutomaticSize = Enum.AutomaticSize.X
	objective.BackgroundColor3 = Theme.Panel
	objective.Font = Theme.Font
	objective.TextColor3 = Theme.Text
	objective.TextSize = 22
	objective.Visible = false
	objective.Parent = gui
	Theme.Round(objective, 999)
	Theme.Stroke(objective, 3)
	Theme.Pad(objective, 0, 20, 0, 52)
	local leaf = Instance.new("Frame")
	leaf.Name = "Leaf"
	leaf.AnchorPoint = Vector2.new(0, 0.5)
	leaf.Position = UDim2.new(0, -42, 0.5, 0)
	leaf.Size = UDim2.fromOffset(30, 30)
	leaf.Rotation = 45
	leaf.BackgroundColor3 = Theme.Leaf
	leaf.Parent = objective
	Theme.Round(leaf, 12)
	Theme.Stroke(leaf, 2.5, Color3.new(1, 1, 1))
	local tip = Instance.new("UISizeConstraint")
	tip.MaxSize = Vector2.new(620, 44)
	tip.Parent = objective
	objective.TextTruncate = Enum.TextTruncate.AtEnd

	local function updateObjective()
		local text = player:GetAttribute("Objective")
		if type(text) == "string" and text ~= "" then
			local changed = objective.Text ~= text
			objective.Text = text
			objective.Visible = true
			if changed then
				-- A little bounce so a new objective gets noticed.
				objective.Position = UDim2.new(0.5, 0, 0, 0)
				local info = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				TweenService:Create(objective, info, { Position = UDim2.new(0.5, 0, 0, 12) }):Play()
				bump(leaf)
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
