--!strict
-- Coin counter, zoo rating and happiness in the top-left, and the current objective at the top.
-- On touch the three are small pills along the top bar, beside Roblox's own buttons (Cam's
-- phone test, 21 Dec: they covered a third of the screen); tap one for the details.
-- Reads the Coins, ZooRating, GatesOpen and Objective attributes set by the server, and
-- Happiness / VisitorWish (how happy visitors are with the amenities) once the gates open.
-- Kept small and up out of the way of the thumbstick and jump button on phones.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local Hud = {}

local function formatNumber(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

-- Short enough for a small pill: 98,500 stays, 4590299 is 4.59M.
local function shortNumber(n: number): string
	for _, unit in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e5, "K" } } do
		local size = unit[1] :: number
		if n >= size then
			local value = if unit[2] == "K" then n / 1000 else n / size
			local places = if value >= 100 then 0 elseif value >= 10 then 1 else 2
			-- Rounded down, so it never says you have more than you do.
			local scale = 10 ^ places
			return ("%." .. places .. "f%s"):format(math.floor(value * scale) / scale, unit[2] :: string)
		end
	end
	return formatNumber(n)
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
	local onIsland = Workspace:GetAttribute("ServerMode") == "Hub"

	-- Touch: the same pills, small, in the free part of the top bar.
	local topGui = Instance.new("ScreenGui")
	topGui.Name = "HudTopBar"
	topGui.ResetOnSpawn = false
	topGui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	topGui.Parent = player:WaitForChild("PlayerGui")
	local topRow = Instance.new("Frame")
	topRow.Name = "Pills"
	topRow.BackgroundTransparency = 1
	topRow.AnchorPoint = Vector2.new(0, 0.5)
	topRow.Position = UDim2.new(0, 30, 0.5, 0)
	topRow.Size = UDim2.fromOffset(0, 40)
	topRow.AutomaticSize = Enum.AutomaticSize.X
	topRow.Parent = topGui
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, 32) -- the next pill's badge pokes out into this
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topRow
	local topFit = Instance.new("UIScale")
	topFit.Parent = topRow
	local touch = Theme.IsTouch()

	-- Coins.
	local coinPill, coinLabel, coinBadge = pill(corner, "Coins", 6, 190, Theme.Coin, "")
	local lastCoins: number? = nil
	local function update()
		local coins = player:GetAttribute("Coins")
		if type(coins) == "number" then
			coinLabel.Text = if touch then shortNumber(coins) else formatNumber(coins)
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
		ratingLabel.Text = if touch then shortNumber(n) else "Rating " .. formatNumber(n)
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
		happy.Visible = open and type(value) == "number" and not HudLayout.Building()
		if type(value) ~= "number" then
			return
		end
		happyLabel.Text = (if touch then "%d%%" else "Happy %d%%"):format(value)
		local wish = player:GetAttribute("VisitorWish")
		local all = player:GetAttribute("VisitorWishes")
		local first = if type(all) == "string" then string.split(all, "\n")[1] else nil
		local firstText = if first then (string.split(first, "|")[2] or first) else nil
		wishLabel.Text = if type(wish) == "string" then wish elseif firstText then firstText else "Visitors are loving it!"
		happyBadge.BackgroundColor3 = if value >= 80 then Theme.Leaf elseif value >= 50 then Theme.Sun else Theme.Peach
		if lastHappy and value > lastHappy then
			bump(happyBadge)
		end
		lastHappy = value
	end
	-- Tap the pill to see everything visitors would like (Cam, 16 Dec): a cream card that
	-- drops down under it, one row per wish with its icon. Tap again (or the card) to close.
	local wishCard = Instance.new("TextButton")
	wishCard.Name = "Wishes"
	wishCard.Text = ""
	wishCard.AutoButtonColor = false
	wishCard.Position = UDim2.fromOffset(12, 182)
	wishCard.Size = UDim2.fromOffset(330, 0)
	wishCard.AutomaticSize = Enum.AutomaticSize.Y
	wishCard.BackgroundColor3 = Theme.Panel
	wishCard.Visible = false
	wishCard.Parent = corner
	Theme.Round(wishCard, 18)
	Theme.Stroke(wishCard, 3)
	Theme.Pad(wishCard, 10, 14, 12, 14)
	local wishLayout = Instance.new("UIListLayout")
	wishLayout.Padding = UDim.new(0, 6)
	wishLayout.SortOrder = Enum.SortOrder.LayoutOrder
	wishLayout.Parent = wishCard
	local function fillWishes()
		for _, child in wishCard:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local heading = Theme.Label(wishCard, "Visitors would love...", UDim2.new(1, 0, 0, 26), UDim2.new())
		heading.TextXAlignment = Enum.TextXAlignment.Left
		heading.LayoutOrder = 0
		Theme.MaxText(heading, 22)
		if touch then
			-- The small pills only have room for the number, so its meaning goes here.
			local open = player:GetAttribute("GatesOpen") == true
			local rated = player:GetAttribute("ZooRating")
			local about = Theme.Body(wishCard, if open and type(rated) == "number"
				then ("★ Rating %s brings %s visitors a minute"):format(formatNumber(rated), formatNumber(rated))
				else "★ Your rating counts once the zoo opens with a ticket office", 16, UDim2.new(1, 0, 0, 22), UDim2.new())
			about.TextXAlignment = Enum.TextXAlignment.Left
			about.LayoutOrder = 1000
		end
		local all = player:GetAttribute("VisitorWishes")
		local list = if type(all) == "string" and all ~= "" then string.split(all, "\n") else {}
		if #list == 0 then
			table.insert(list, "💚|Nothing! They're loving your zoo.")
		end
		for i, line in list do
			local parts = string.split(line, "|")
			local row = Instance.new("Frame")
			row.BackgroundColor3 = Theme.PanelDeep
			row.Size = UDim2.new(1, 0, 0, 0)
			row.AutomaticSize = Enum.AutomaticSize.Y
			row.LayoutOrder = i
			row.Parent = wishCard
			Theme.Round(row, 12)
			Theme.Pad(row, 6, 10, 6, 10)
			local icon = Theme.Label(row, parts[1] or "", UDim2.fromOffset(28, 28), UDim2.new())
			icon.TextScaled = true
			local text = Theme.Body(row, parts[2] or line, 15, UDim2.new(1, -36, 0, 0), UDim2.fromOffset(36, 0))
			text.AutomaticSize = Enum.AutomaticSize.Y
			text.TextWrapped = true
			text.TextXAlignment = Enum.TextXAlignment.Left
			text.Size = UDim2.new(1, -36, 0, 28)
		end
	end
	local happyTap = Instance.new("TextButton")
	happyTap.Name = "Tap"
	happyTap.Text = ""
	happyTap.BackgroundTransparency = 1
	happyTap.Size = UDim2.new(1, 30, 1, 0)
	happyTap.Position = UDim2.fromOffset(-30, 0)
	happyTap.ZIndex = 3
	happyTap.Parent = happy
	local function toggleWishes()
		wishCard.Visible = not wishCard.Visible
		if wishCard.Visible then
			fillWishes()
			bump(wishCard)
		end
	end
	happyTap.Activated:Connect(toggleWishes)
	local ratingTap = happyTap:Clone()
	ratingTap.Parent = rating
	ratingTap.Activated:Connect(function()
		if touch then
			toggleWishes()
		end
	end)
	wishCard.Activated:Connect(toggleWishes)
	-- A tap or click anywhere outside the card (and its pills) closes it (Cam, 22 Dec).
	local function over(target: GuiObject, at: Vector2): boolean
		local p, s = target.AbsolutePosition, target.AbsoluteSize
		return at.X >= p.X and at.X <= p.X + s.X and at.Y >= p.Y and at.Y <= p.Y + s.Y
	end
	UserInputService.InputBegan:Connect(function(input)
		if not wishCard.Visible then
			return
		end
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		-- The card is in a ScreenGui that keeps the top bar inset; input positions don't.
		local at = Vector2.new(input.Position.X, input.Position.Y) - GuiService:GetGuiInset()
		local atRaw = Vector2.new(input.Position.X, input.Position.Y)
		for _, target in { wishCard, happyTap, ratingTap } do
			if target.Visible and (over(target, at) or over(target, atRaw)) then
				return
			end
		end
		wishCard.Visible = false
	end)
	player:GetAttributeChangedSignal("VisitorWishes"):Connect(function()
		updateHappy()
		if wishCard.Visible then
			fillWishes()
		end
	end)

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
	local objectiveY = 12
	local tip = Instance.new("UISizeConstraint")
	tip.MaxSize = Vector2.new(620, 44)
	tip.Parent = objective
	objective.TextTruncate = Enum.TextTruncate.AtEnd

	local function updateObjective()
		local text = player:GetAttribute("Objective")
		if type(text) == "string" and text ~= "" then
			local changed = objective.Text ~= text
			objective.Text = text
			objective.Visible = not HudLayout.Building()
			if changed then
				-- A little bounce so a new objective gets noticed.
				objective.Position = UDim2.new(0.5, 0, 0, objectiveY - 12)
				local info = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				TweenService:Create(objective, info, { Position = UDim2.new(0.5, 0, 0, objectiveY) }):Play()
				bump(leaf)
			end
		else
			objective.Visible = false
			objective.Text = ""
		end
	end
	player:GetAttributeChangedSignal("Objective"):Connect(updateObjective)

	-- Big pills in the corner with a mouse, small ones in the top bar on touch.
	type Pill = { Frame: Frame, Label: TextLabel, Badge: Frame, Sub: TextLabel?, Y: number, Small: number, Size: number }
	local pills: { Pill } = {
		{ Frame = coinPill, Label = coinLabel, Badge = coinBadge, Y = 6, Small = 128, Size = 28 },
		{ Frame = rating, Label = ratingLabel, Badge = ratingBadge, Sub = visitorsLabel, Y = 66, Small = 88, Size = 24 },
		{ Frame = happy, Label = happyLabel, Badge = happyBadge, Sub = wishLabel, Y = 126, Small = 100, Size = 24 },
	}
	local function fitTopRow()
		-- Settings keeps the right-hand end of the bar.
		local wide = 30 + 128 + 32 + 88 + 32 + 100
		-- 15% smaller than they were (Cam, 22 Dec).
		topFit.Scale = math.clamp((topGui.AbsoluteSize.X - 66) / wide, 0.6, if Theme.IsPhone() then 0.85 else 0.935)
	end
	topGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitTopRow)
	HudLayout.Watch(function()
		touch = Theme.IsTouch()
		local building = HudLayout.Building()
		fit.Scale = if camera.ViewportSize.Y < 500 then 0.85 else 1
		for i, p in pills do
			p.Frame.Parent = if touch then topRow else corner
			p.Frame.LayoutOrder = i
			p.Frame.Position = UDim2.fromOffset(30, p.Y)
			p.Frame.Size = if touch then UDim2.fromOffset(p.Small, 36) else UDim2.fromOffset(190, 48)
			p.Badge.Size = if touch then UDim2.fromOffset(42, 42) else UDim2.fromOffset(54, 54)
			local tall = touch or not p.Sub
			p.Label.Position = UDim2.fromOffset(if touch then 28 else 36, if tall then 0 else 2)
			p.Label.Size = if tall then UDim2.new(1, if touch then -34 else -50, 1, 0) else UDim2.new(1, -50, 0, 30)
			p.Label.TextSize = if touch then 22 else p.Size
			if p.Sub then
				p.Sub.Visible = not touch
			end
		end
		fitTopRow()
		wishCard.Parent = if touch then gui else corner
		wishCard.AnchorPoint = Vector2.new(if touch then 0.5 else 0, 0)
		wishCard.Position = if touch then UDim2.new(0.5, 0, 0, 6) else UDim2.fromOffset(12, 182)
		if building then
			wishCard.Visible = false
		end
		-- Only the coins matter while building. The island has no zoo to rate.
		rating.Visible = not building and not onIsland
		-- The objective stays between the menu buttons and the right edge's.
		objectiveY = if touch then 6 else 12
		objective.Position = UDim2.new(0.5, 0, 0, objectiveY)
		objective.TextSize = if touch then 19 else 22
		tip.MaxSize = Vector2.new(if touch then math.clamp(camera.ViewportSize.X - 2 * (HudLayout.CornerSize() + 70), 180, 620) else 620, 44)
		update()
		updateRating()
		updateHappy()
		updateObjective()
	end)
end

return Hud
