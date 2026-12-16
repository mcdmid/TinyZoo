--!strict
-- The enclosure decorating menu, opened from the Build menu. Cam (16 Dec): only the Decorate
-- page shows now; gacha luck moved into the gacha box (LuckMenu) and the boost tab is hidden
-- (boosts are for visiting other zoos). The tab bar and the other pages are kept, hidden,
-- for later. Originally three tabs: "Decorate" lists every decor piece this zone's enclosure can buy
-- (picking one closes the menu and starts placing it with DecorPlacer), "Gacha luck"
-- shows this zone's odds at the current level with a button to raise it, and "Boost" spends
-- the free daily boost on this enclosure (Config.Boost).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local UpgradesMenu = {}

local WIDTH, HEIGHT = 720, 440

local PAGE_TOP = 44 -- the tab bar is hidden: only Decorate shows
local CARD_W, CARD_H, GAP = 148, 184, 12

local KIND_LABEL = { Pool = "Water floor", Den = "Sleeping nook", Climb = "Climb block", Prop = "Prop", Decor = "Little decor" }


local function luckLevel(player: Player, zone: string): number
	local v = player:GetAttribute(Luck.Attribute(zone))
	return if type(v) == "number" then v else 0
end

-- buildMode: opened from the Build button (or back from placing): starts on Decorate.
function UpgradesMenu.Open(plot: number, penId: string?, buildMode: boolean?)
	local player = Players.LocalPlayer
	local pen = PenCatalog.ById[penId or ""]
	if not pen then
		return
	end
	local _ = buildMode
	local popup = Popup.Open("UpgradesMenu", WIDTH, HEIGHT, { Title = pen.Name, TitleColor = Theme.Sky })
	local panel = popup.Panel

	-- Tabs: a two-part pill switch.
	local tabBar = Instance.new("Frame")
	tabBar.AnchorPoint = Vector2.new(0.5, 0)
	tabBar.Position = UDim2.new(0.5, 0, 0, 30)
	tabBar.Size = UDim2.fromOffset(520, 52)
	tabBar.BackgroundColor3 = Theme.PanelDeep
	tabBar.Parent = panel
	Theme.Round(tabBar, 999)
	Theme.Pad(tabBar, 4)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar
	tabBar.Visible = false

	local pages: { [string]: Frame } = {}
	local tabs: { [string]: TextButton } = {}
	local function selectTab(name: string)
		for tabName, page in pages do
			local on = tabName == name
			page.Visible = on
			tabs[tabName].BackgroundTransparency = if on then 0 else 1
			tabs[tabName].TextTransparency = if on then 0 else 0.35
		end
	end
	for i, name in { "Decorate", "Gacha luck", "Boost" } do
		local tab = Instance.new("TextButton")
		tab.Name = name
		tab.LayoutOrder = i
		tab.AutoButtonColor = false
		tab.Size = UDim2.new(1 / 3, -3, 1, 0)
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
		page.Position = UDim2.fromOffset(0, PAGE_TOP)
		page.Size = UDim2.new(1, 0, 1, -PAGE_TOP)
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
	local refund = Theme.Body(decorate, "Coins back when you pick a piece up.", 15, UDim2.fromOffset(150, 44), UDim2.new(0, 292, 1, -68))
	refund.TextXAlignment = Enum.TextXAlignment.Left
	refund.TextWrapped = true

	-- Take the whole enclosure down (Cam, 16 Dec), after a check.
	local removeButton = Theme.Button(decorate, "Remove enclosure", Theme.Peach, UDim2.fromOffset(240, 60), UDim2.new(1, -270, 1, -76))
	removeButton.Activated:Connect(function()
		popup:Close()
		task.delay(0.15, function()
			UpgradesMenu.ConfirmRemove(plot, pen)
		end)
	end)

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

	-- Daily boost -------------------------------------------------------------
	local boostPage = pages["Boost"]
	local boostColumn = Instance.new("Frame")
	boostColumn.AnchorPoint = Vector2.new(0.5, 0)
	boostColumn.Position = UDim2.fromScale(0.5, 0)
	boostColumn.Size = UDim2.new(0, 560, 1, -20)
	boostColumn.BackgroundTransparency = 1
	boostColumn.Parent = boostPage
	local sparkles = Theme.Label(boostColumn, "✨", UDim2.new(1, 0, 0, 70), UDim2.fromOffset(0, 0))
	sparkles.TextSize = 60
	local boostAbout = Theme.Body(boostColumn, ("Once a day, pick an enclosure: its visitors pay x%d for %d minutes."):format(Config.Boost.Multiplier, Config.Boost.Minutes), 18, UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 80))
	boostAbout.TextWrapped = true
	local boostStatus = Theme.Label(boostColumn, "", UDim2.new(1, 0, 0, 36), UDim2.fromOffset(0, 140))
	Theme.MaxText(boostStatus, 26)
	local boostButton = Theme.Button(boostColumn, "", Theme.Sun, UDim2.fromOffset(360, 64), UDim2.new(0.5, -180, 1, -64))

	local function today(): string
		return os.date("!%Y-%m-%d", math.floor(Workspace:GetServerTimeNow())) :: string
	end
	local function refreshBoost()
		local untilTime = player:GetAttribute("BoostUntil")
		local boostPlot = player:GetAttribute("BoostPlot")
		local left = if type(untilTime) == "number" then untilTime - Workspace:GetServerTimeNow() else 0
		local used = player:GetAttribute("BoostDay") == today()
		if left > 0 then
			local where = if boostPlot == plot then "This enclosure" else "Another enclosure"
			boostStatus.Text = ("%s is boosted: %d:%02d left"):format(where, math.floor(left / 60), math.floor(left % 60))
		elseif used then
			boostStatus.Text = "Today's boost is used. Back tomorrow!"
		else
			boostStatus.Text = "Your boost is ready!"
		end
		boostButton.Visible = not used
		boostButton.Text = "Boost this enclosure  ·  free"
	end
	refreshBoost()
	local ticking = true
	popup.Gui.Destroying:Connect(function()
		ticking = false
	end)
	task.spawn(function()
		while ticking do
			task.wait(1)
			if ticking then
				refreshBoost()
			end
		end
	end)
	boostButton.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local ok, err = remote:InvokeServer("Boost", plot)
		busy = false
		if ok then
			Popup.Toast(("Boosted! x%d coins here for %d minutes."):format(Config.Boost.Multiplier, Config.Boost.Minutes))
		else
			Popup.Toast(err or "Couldn't boost.")
		end
		task.wait(0.2)
		refreshBoost()
	end)

	selectTab("Decorate")
end

-- "Are you sure?" for taking an enclosure down: says what happens to its animals.
function UpgradesMenu.ConfirmRemove(plot: number, pen: PenCatalog.Pen)
	local player = Players.LocalPlayer
	local hasHouse = player:GetAttribute("HasAnimalHouse") == true
	local stored = tostring(player:GetAttribute("Storage") or "")
	local used = if stored == "" then 0 else #string.split(stored, ",")
	local room = Config.Storage.Max - used
	local popup = Popup.Open("RemoveEnclosure", 560, 300, { Title = "Remove " .. pen.Name .. "?", TitleColor = Theme.Peach })
	local panel = popup.Panel
	local text = if hasHouse
		then ("Its animals move to your Animal House (room for %d more). Any that don't fit are released into the wild. Decor is refunded."):format(room)
		else "Its animals will be released into the wild. Build an Animal House first (Build menu) to keep them. Decor is refunded."
	local body = Theme.Body(panel, text, 18, UDim2.new(1, -60, 0, 120), UDim2.fromOffset(30, 40))
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	local yes = Theme.Button(panel, "Remove it", Theme.Peach, UDim2.fromOffset(230, 64), UDim2.new(0, 30, 1, -88))
	local no = Theme.Button(panel, "Keep it", Theme.ButtonGreen, UDim2.fromOffset(230, 64), UDim2.new(1, -260, 1, -88))
	no.Activated:Connect(function()
		popup:Close()
	end)
	local busy = false
	yes.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local ok, result = remote:InvokeServer("RemoveEnclosure", plot)
		popup:Close()
		if ok and type(result) == "table" then
			local parts = { "Enclosure removed." }
			if (result.Stored or 0) > 0 then
				table.insert(parts, ("%d moved to the Animal House."):format(result.Stored))
			end
			if (result.Released or 0) > 0 then
				table.insert(parts, ("%d released into the wild."):format(result.Released))
			end
			Popup.Toast(table.concat(parts, " "))
		else
			Popup.Toast(if type(result) == "string" then result else "Couldn't remove it.")
		end
	end)
end

return UpgradesMenu
