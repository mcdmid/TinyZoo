--!strict
-- The Enclosure upgrades menu (F at a built enclosure). Left: this zone's gacha luck, with
-- the odds at the current level and a button to raise it. Right: every decor piece this
-- zone's enclosure can buy. Picking one closes the menu and starts placing it (DecorPlacer).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local Luck = require(Shared:WaitForChild("Luck"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local DecorPlacer = require(script.Parent:WaitForChild("DecorPlacer"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local UpgradesMenu = {}

local WIDTH, HEIGHT = 960, 600
local LEFT_W = 300
local CARD_W, CARD_H, GAP = 150, 190, 12

local KIND_LABEL = { Pool = "Water floor", Den = "Sleeping nook", Climb = "Climb block", Prop = "Prop", Decor = "Little decor" }

local function luckLevel(player: Player, zone: string): number
	local v = player:GetAttribute(Luck.Attribute(zone))
	return if type(v) == "number" then v else 0
end

function UpgradesMenu.Open(plot: number, penId: string?)
	local player = Players.LocalPlayer
	local pen = PenCatalog.ById[penId or ""]
	if not pen then
		return
	end
	local popup = Popup.Open("UpgradesMenu", WIDTH, HEIGHT)
	local panel = popup.Panel

	Theme.Label(panel, pen.Name .. " upgrades", UDim2.new(1, -120, 0, 44), UDim2.fromOffset(60, 12))
	local close = Theme.Button(panel, "X", Theme.ButtonCream, UDim2.fromOffset(44, 44), UDim2.new(1, -58, 0, 12))
	close.Activated:Connect(function()
		popup:Close()
	end)

	-- Gacha luck ---------------------------------------------------------------
	local left = Instance.new("Frame")
	left.BackgroundColor3 = Color3.new(1, 1, 1)
	left.Position = UDim2.fromOffset(20, 70)
	left.Size = UDim2.new(0, LEFT_W, 1, -90)
	left.Parent = panel
	Theme.Round(left, 16)
	Theme.Stroke(left, 3)
	Theme.Label(left, "Gacha luck", UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 10))
	local about = Theme.Label(left, ("Better odds for every %s spin."):format(pen.ZoneName), UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 46))
	about.TextTransparency = 0.3
	local levelLabel = Theme.Label(left, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 76))
	local stars = Theme.Label(left, "", UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 108))
	stars.TextColor3 = Theme.Coin

	local chips: { [string]: TextLabel } = {}
	for i, rarity in Config.Rarities do
		local chip = Theme.Label(left, "", UDim2.new(1, -40, 0, 32), UDim2.fromOffset(20, 146 + (i - 1) * 38))
		chip.BackgroundTransparency = 0
		chip.BackgroundColor3 = Theme.Rarity[rarity]
		Theme.Round(chip, 10)
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 5)
		pad.PaddingBottom = UDim.new(0, 5)
		pad.Parent = chip
		chips[rarity] = chip
	end
	local buyLuck = Theme.Button(left, "", Theme.ButtonGreen, UDim2.new(1, -20, 0, 60), UDim2.new(0, 10, 1, -70))

	local function refreshLuck()
		local level = luckLevel(player, pen.Zone)
		levelLabel.Text = ("Level %d of %d"):format(level, Luck.MaxLevel)
		stars.Text = string.rep("★", level) .. string.rep("☆", Luck.MaxLevel - level)
		local now = Luck.Weights(level)
		local nextCost = Luck.NextCost(level)
		local after = if nextCost then Luck.Weights(level + 1) else nil
		for _, rarity in Config.Rarities do
			local text = ("%s  %s%%"):format(rarity, tostring(now[rarity]))
			if after and after[rarity] ~= now[rarity] then
				text ..= ("  →  %s%%"):format(tostring(after[rarity]))
			end
			chips[rarity].Text = text
		end
		buyLuck.Text = if nextCost then ("Luck up  ·  %d coins"):format(nextCost) else "Max luck!"
		buyLuck.AutoButtonColor = nextCost ~= nil
		buyLuck.BackgroundColor3 = if nextCost then Theme.ButtonGreen else Theme.ButtonCream
	end
	refreshLuck()
	local luckConn = player:GetAttributeChangedSignal(Luck.Attribute(pen.Zone)):Connect(refreshLuck)
	popup.Gui.Destroying:Connect(function()
		luckConn:Disconnect()
	end)

	local busy = false
	buyLuck.Activated:Connect(function()
		if busy or not Luck.NextCost(luckLevel(player, pen.Zone)) then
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

	-- Decor pieces -----------------------------------------------------------
	local rightX = 20 + LEFT_W + 20
	Theme.Label(panel, "Decorate", UDim2.new(0, 200, 0, 34), UDim2.fromOffset(rightX, 70)).TextXAlignment = Enum.TextXAlignment.Left
	local rules = Theme.Label(panel, ("Just for looks. Click a piece, then place it. Up to %d blocks tall."):format(Config.Decor.MaxHeight), UDim2.new(1, -rightX - 20, 0, 20), UDim2.fromOffset(rightX, 106))
	rules.TextXAlignment = Enum.TextXAlignment.Left
	rules.TextTransparency = 0.3

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(rightX, 136)
	scroll.Size = UDim2.new(1, -rightX - 12, 1, -136 - 90)
	scroll.ScrollBarThickness = 10
	scroll.ScrollBarImageColor3 = Theme.PanelStroke
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = panel
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CARD_W, CARD_H)
	layout.CellPadding = UDim2.fromOffset(GAP, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = scroll

	local function reopen()
		UpgradesMenu.Open(plot, penId)
	end

	local pieces = if pen.Theme then DecorKit.ForTheme(pen.Theme) else {}
	if #pieces == 0 then
		local none = Theme.Label(scroll, if pen.Theme then "Decor pieces are missing: import the pen kit in Studio." else "This older enclosure can't be decorated.", UDim2.new(1, -20, 0, 30), UDim2.new())
		none.TextTransparency = 0.3
	end
	for i, info in pieces do
		local card = Instance.new("TextButton")
		card.Text = ""
		card.AutoButtonColor = true
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.LayoutOrder = i
		card.Parent = scroll
		Theme.Round(card, 14)
		Theme.Stroke(card, 3)
		local preview = Instance.new("Frame")
		preview.BackgroundColor3 = Color3.fromRGB(214, 236, 250)
		preview.Size = UDim2.new(1, -12, 0, 100)
		preview.Position = UDim2.fromOffset(6, 6)
		preview.ClipsDescendants = true
		preview.Parent = card
		Theme.Round(preview, 10)
		local model = DecorKit.Model(info.Name)
		if model then
			ModelView.Piece(preview, model)
		end
		Theme.Label(card, info.Short, UDim2.new(1, -12, 0, 24), UDim2.fromOffset(6, 110))
		local kind = Theme.Label(card, if info.Floor then "Water floor  ·  sunk in" else ("%s  ·  %d tall"):format(KIND_LABEL[info.Kind] or info.Kind, info.H), UDim2.new(1, -12, 0, 16), UDim2.fromOffset(6, 136))
		kind.TextTransparency = 0.35
		local price = Theme.Label(card, if info.Price == 0 then "Free" else ("%d coins"):format(info.Price), UDim2.new(1, -24, 0, 26), UDim2.new(0, 12, 1, -32))
		price.BackgroundTransparency = 0
		price.BackgroundColor3 = Theme.Coin
		Theme.Round(price, 8)
		card.Activated:Connect(function()
			popup:Close()
			task.delay(0.25, function()
				DecorPlacer.Start(plot, pen, info.Name, reopen)
			end)
		end)
	end

	local pickUp = Theme.Button(panel, "Pick up pieces", Theme.ButtonCream, UDim2.fromOffset(240, 56), UDim2.new(0, rightX, 1, -76))
	pickUp.Activated:Connect(function()
		popup:Close()
		task.delay(0.25, function()
			DecorPlacer.Start(plot, pen, nil, reopen)
		end)
	end)
	local refund = Theme.Label(panel, if Config.Decor.RefundShare >= 1 then "You get your coins back when you pick a piece up." else ("You get %d%% back when you pick a piece up."):format(math.floor(Config.Decor.RefundShare * 100)), UDim2.new(1, -rightX - 290, 0, 20), UDim2.new(0, rightX + 256, 1, -58))
	refund.TextXAlignment = Enum.TextXAlignment.Left
	refund.TextTransparency = 0.3
end

return UpgradesMenu
