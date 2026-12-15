--!strict
-- The Enclosure upgrades menu (the "Upgrades" prompt at a built enclosure). Two tabs, so it
-- fits a phone screen: "Decorate" lists every decor piece this zone's enclosure can buy
-- (picking one closes the menu and starts placing it with DecorPlacer), and "Gacha luck"
-- shows this zone's odds at the current level with a button to raise it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local Luck = require(Shared:WaitForChild("Luck"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local DecorPlacer = require(script.Parent:WaitForChild("DecorPlacer"))
local BuildCamera = require(script.Parent:WaitForChild("BuildCamera"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local UpgradesMenu = {}

local WIDTH, HEIGHT = 720, 440
local TOP = 92 -- below the tabs
local CARD_W, CARD_H, GAP = 148, 184, 12

local KIND_LABEL = { Pool = "Water floor", Den = "Sleeping nook", Climb = "Climb block", Prop = "Prop", Decor = "Little decor" }

local lastTab = "Decorate" -- reopening the menu goes back to the same tab

local function luckLevel(player: Player, zone: string): number
	local v = player:GetAttribute(Luck.Attribute(zone))
	return if type(v) == "number" then v else 0
end

-- buildMode: opened from the Build button (or back from placing): the camera is in its
-- bird's-eye view and the menu starts on Decorate; closing it leaves build mode.
function UpgradesMenu.Open(plot: number, penId: string?, buildMode: boolean?)
	local player = Players.LocalPlayer
	local pen = PenCatalog.ById[penId or ""]
	if not pen then
		return
	end
	if buildMode then
		lastTab = "Decorate"
		BuildCamera.Enter(plot)
	end
	local popup = Popup.Open("UpgradesMenu", WIDTH, HEIGHT, { Title = pen.Name, TitleColor = Theme.Sky })
	local panel = popup.Panel

	-- Tabs: a two-part pill switch.
	local tabBar = Instance.new("Frame")
	tabBar.AnchorPoint = Vector2.new(0.5, 0)
	tabBar.Position = UDim2.new(0.5, 0, 0, 30)
	tabBar.Size = UDim2.fromOffset(380, 52)
	tabBar.BackgroundColor3 = Theme.PanelDeep
	tabBar.Parent = panel
	Theme.Round(tabBar, 999)
	Theme.Pad(tabBar, 4)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local pages: { [string]: Frame } = {}
	local tabs: { [string]: TextButton } = {}
	local function selectTab(name: string)
		lastTab = name
		for tabName, page in pages do
			local on = tabName == name
			page.Visible = on
			tabs[tabName].BackgroundTransparency = if on then 0 else 1
			tabs[tabName].TextTransparency = if on then 0 else 0.35
		end
	end
	for i, name in { "Decorate", "Gacha luck" } do
		local tab = Instance.new("TextButton")
		tab.Name = name
		tab.LayoutOrder = i
		tab.AutoButtonColor = false
		tab.Size = UDim2.new(0.5, -2, 1, 0)
		tab.BackgroundColor3 = Theme.Card
		tab.Font = Theme.Font
		tab.TextSize = 22
		tab.TextColor3 = Theme.Text
		tab.Text = name
		tab.Parent = tabBar
		Theme.Round(tab, 999)
		Theme.Squish(tab)
		tab.Activated:Connect(function()
			selectTab(name)
		end)
		tabs[name] = tab
		local page = Instance.new("Frame")
		page.Name = name
		page.BackgroundTransparency = 1
		page.Position = UDim2.fromOffset(0, TOP)
		page.Size = UDim2.new(1, 0, 1, -TOP)
		page.Parent = panel
		pages[name] = page
	end

	-- Decorate ---------------------------------------------------------------
	local decorate = pages["Decorate"]
	local rules = Theme.Body(decorate, ("Just for looks. %s a piece, then place it. Up to %d blocks tall."):format(Theme.Verb(), Config.Decor.MaxHeight), 16, UDim2.new(1, -60, 0, 22), UDim2.fromOffset(30, 0))
	rules.TextXAlignment = Enum.TextXAlignment.Left

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(16, 28)
	scroll.Size = UDim2.new(1, -24, 1, -28 - 88)
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = Theme.PanelStroke
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = decorate
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CARD_W, CARD_H)
	layout.CellPadding = UDim2.fromOffset(GAP, GAP)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	Theme.Pad(scroll, 6, 10, 10, 6)

	local function reopen()
		UpgradesMenu.Open(plot, penId, true)
	end

	local pieces = if pen.Theme then DecorKit.ForTheme(pen.Theme) else {}
	if #pieces == 0 then
		local none = Theme.Body(scroll, if pen.Theme then "Decor pieces are missing: import the pen kit in Studio." else "This older enclosure can't be decorated.", 18, UDim2.new(1, -20, 0, 30), UDim2.new())
		none.TextColor3 = Theme.Text
	end
	for i, info in pieces do
		local card = Theme.CardFrame(scroll, "TextButton") :: TextButton
		card.LayoutOrder = i
		local preview = Theme.PreviewWell(card, UDim2.new(1, -12, 0, 96), UDim2.fromOffset(6, 6))
		local model = DecorKit.Model(info.Name)
		if model then
			ModelView.Piece(preview, model)
		end
		local name = Theme.Label(card, info.Short, UDim2.new(1, -16, 0, 24), UDim2.fromOffset(8, 106))
		Theme.MaxText(name, 22)
		local kind = Theme.Body(card, if info.Floor then "Water floor · sunk in" else ("%s · %d tall"):format(KIND_LABEL[info.Kind] or info.Kind, info.H), 13, UDim2.new(1, -12, 0, 16), UDim2.fromOffset(6, 130))
		kind.TextWrapped = false
		kind.TextTruncate = Enum.TextTruncate.AtEnd
		local price = Theme.Chip(card, if info.Price == 0 then "Free" else ("%d coins"):format(info.Price), if info.Price == 0 then Theme.Leaf else Theme.Coin, 15)
		price.AnchorPoint = Vector2.new(0.5, 1)
		price.Position = UDim2.new(0.5, 0, 1, -8)
		card.Activated:Connect(function()
			popup:Close()
			task.delay(0.25, function()
				DecorPlacer.Start(plot, pen, info.Name, reopen)
			end)
		end)
	end

	local pickUp = Theme.Button(decorate, "Pick up pieces", Theme.ButtonCream, UDim2.fromOffset(250, 60), UDim2.new(0, 30, 1, -76))
	pickUp.Activated:Connect(function()
		popup:Close()
		task.delay(0.25, function()
			DecorPlacer.Start(plot, pen, nil, reopen)
		end)
	end)
	local refund = Theme.Body(decorate, if Config.Decor.RefundShare >= 1 then "You get your coins back when you pick a piece up." else ("You get %d%% back when you pick a piece up."):format(math.floor(Config.Decor.RefundShare * 100)), 15, UDim2.new(1, -320, 0, 44), UDim2.new(0, 296, 1, -68))
	refund.TextXAlignment = Enum.TextXAlignment.Left

	-- Gacha luck -------------------------------------------------------------
	local luck = pages["Gacha luck"]
	local column = Instance.new("Frame")
	column.AnchorPoint = Vector2.new(0.5, 0)
	column.Position = UDim2.fromScale(0.5, 0)
	column.Size = UDim2.new(0, 560, 1, -20)
	column.BackgroundTransparency = 1
	column.Parent = luck

	local about = Theme.Body(column, ("Better odds for every %s spin."):format(pen.ZoneName), 16, UDim2.new(1, 0, 0, 22), UDim2.new())
	about.TextXAlignment = Enum.TextXAlignment.Left
	local stars = Theme.Label(column, "", UDim2.fromOffset(240, 40), UDim2.fromOffset(0, 26))
	stars.TextXAlignment = Enum.TextXAlignment.Left
	stars.TextColor3 = Theme.Coin
	stars.TextStrokeColor3 = Theme.Text
	stars.TextStrokeTransparency = 0.7
	local levelLabel = Theme.Label(column, "", UDim2.fromOffset(300, 30), UDim2.new(1, -300, 0, 32))
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right
	Theme.MaxText(levelLabel, 26)

	-- One row per rarity: odds now, and after the next upgrade.
	local chips: { [string]: TextLabel } = {}
	for i, rarity in Config.Rarities do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(0, 74 + (i - 1) * 38)
		row.Size = UDim2.new(1, 0, 0, 32)
		row.BackgroundColor3 = Theme.Rarity[rarity]
		row.FontFace = Theme.BodyFace
		row.TextSize = 18
		row.TextColor3 = Theme.Text
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Parent = column
		Theme.Round(row, 999)
		Theme.Pad(row, 0, 16, 0, 16)
		chips[rarity] = row
	end
	local buyLuck = Theme.Button(column, "", Theme.ButtonGreen, UDim2.fromOffset(340, 60), UDim2.new(0.5, -170, 1, -60))

	local function refreshLuck()
		local level = luckLevel(player, pen.Zone)
		levelLabel.Text = ("Level %d of %d"):format(level, Luck.MaxLevel)
		stars.Text = string.rep("★", level) .. string.rep("☆", Luck.MaxLevel - level)
		local now = Luck.Weights(level)
		local nextCost = Luck.NextCost(pen.Zone, level)
		local after = if nextCost then Luck.Weights(level + 1) else nil
		for _, rarity in Config.Rarities do
			local text = ("%s   %s%%"):format(rarity, tostring(now[rarity]))
			if after and after[rarity] ~= now[rarity] then
				text ..= ("   →   %s%%"):format(tostring(after[rarity]))
			end
			chips[rarity].Text = text
		end
		buyLuck.Text = if nextCost then ("Luck up  ·  %s coins"):format(Economy.Format(nextCost)) else "Max luck!"
		buyLuck.BackgroundColor3 = if nextCost then Theme.ButtonGreen else Theme.ButtonCream
	end
	refreshLuck()
	local luckConn = player:GetAttributeChangedSignal(Luck.Attribute(pen.Zone)):Connect(refreshLuck)
	popup.Gui.Destroying:Connect(function()
		luckConn:Disconnect()
		-- Closing the menu leaves build mode, unless a piece is about to be placed.
		if BuildCamera.IsActive() and not DecorPlacer.IsActive() then
			BuildCamera.ExitSoon()
		end
	end)

	local busy = false
	buyLuck.Activated:Connect(function()
		if busy or not Luck.NextCost(pen.Zone, luckLevel(player, pen.Zone)) then
			return
		end
		busy = true
		local ok, result = remote:InvokeServer("BuyLuck", plot)
		busy = false
		if ok then
			Popup.Toast(("%s luck is now level %d!"):format(pen.ZoneName, result))
			refreshLuck()
		else
			Popup.Toast(result or "Couldn't upgrade luck.")
		end
	end)

	selectTab(lastTab)
end

return UpgradesMenu
