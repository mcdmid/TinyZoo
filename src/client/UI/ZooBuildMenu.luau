--!strict
-- The Build button's menu, in tabs along the top (Cam, 16 Dec round 4):
--   Paths      lay path tiles on your bought land (visitors need one beside each enclosure)
--   Enclosures pick one, then place it on your land
--   Buildings  toilets, snack stalls, carts... (on a half-size grid, fine on paths)
--   Decor      trees, benches, lamps... placed anywhere on the grass
--   Packs      the Robux decor packs (Config.DecorPacks), one card each; "See items" shows the pieces
-- plus a button to decorate the nearest enclosure, and move mode (move or sell things). Picking anything starts
-- ZooPlacer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Amenities = require(Shared:WaitForChild("Amenities"))
local Economy = require(Shared:WaitForChild("Economy"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local CombineMenu = require(script.Parent:WaitForChild("CombineMenu"))
local ZooPlacer = require(script.Parent:WaitForChild("ZooPlacer"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local PenCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PenCatalog"))
local Config = require(Shared:WaitForChild("Config"))
local Shop = require(script.Parent:WaitForChild("Shop"))
local PackItems = require(script.Parent:WaitForChild("PackItems"))

local ZooBuildMenu = {}

local WIDTH, HEIGHT = 720, 450
-- Phones: wide and short, so it fills the screen at nearly full size (Cam, 21 Dec).
local PHONE_WIDTH, PHONE_HEIGHT = 820, 336
local SIDE = 124 -- phones: the two buttons to the left of the cards
local CARD_W, CARD_H = 140, 220
local PACK_W = 328 -- two packs fit side by side
local PREVIEW_H = 96
local ASPECT = (CARD_W - 12) / PREVIEW_H
local TABS = { "Paths", "Enclosures", "Buildings", "Decor", "Packs" }
local lastTab = "Buildings"

local function ownsLand(): boolean
	local owned = ZooAreas.Owned(Players.LocalPlayer:GetAttribute("Areas") :: string?)
	for id in owned do
		if id ~= "Starter" then
			return true
		end
	end
	return false
end

-- decorate: opens the nearest enclosure's decor pieces (nil when there's no enclosure yet).
function ZooBuildMenu.Open(decorate: (() -> ())?, tab: string?)
	local player = Players.LocalPlayer
	local phone = Theme.IsPhone()
	local popup = Popup.Open("ZooBuildMenu", if phone then PHONE_WIDTH else WIDTH, if phone then PHONE_HEIGHT else HEIGHT, { Title = "Build", TitleColor = Theme.Sun })
	local panel = popup.Panel
	local current = tab or lastTab
	local function reopen()
		ZooBuildMenu.Open(decorate, current)
	end

	-- Tabs: chips you tap, the open one filled in.
	local tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.Position = UDim2.fromOffset(30, 28)
	tabRow.Size = UDim2.new(1, -60, 0, 44)
	tabRow.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 10)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow

	local sub = Theme.Body(panel, "", 16, UDim2.new(1, -60, 0, 22), UDim2.fromOffset(30, 78))
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.Visible = not phone

	-- Cards in a row that scrolls sideways when there are more than fit.
	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = if phone then UDim2.fromOffset(SIDE + 30, 84) else UDim2.fromOffset(20, 104)
	row.Size = UDim2.new(1, if phone then -SIDE - 46 else -40, 0, CARD_H + 22)
	row.ScrollingDirection = Enum.ScrollingDirection.X
	row.AutomaticCanvasSize = Enum.AutomaticSize.X
	row.CanvasSize = UDim2.new()
	row.ScrollBarThickness = 10
	row.ScrollBarImageColor3 = Theme.TextSoft
	row.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
	row.Parent = panel
	Theme.Pad(row, 4, 4, 4, 4)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	-- view: draws the real game model into the card's picture. The emoji icon only shows when
	-- that model isn't in this place (view returned nothing).
	local function card(order: number, icon: string, title: string, blurb: string, priceText: string, affordable: boolean, onPick: () -> (), view: (GuiObject) -> ViewportFrame?)
		local c = Theme.CardFrame(row, "TextButton") :: TextButton
		c.LayoutOrder = order
		c.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local preview = Theme.PreviewWell(c, UDim2.new(1, -12, 0, PREVIEW_H), UDim2.fromOffset(6, 6))
		if not view(preview) then
			preview:Destroy()
			local iconLabel = Theme.Label(c, icon, UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 22))
			iconLabel.TextSize = 52
		end
		local name = Theme.Label(c, title, UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, PREVIEW_H + 8))
		Theme.MaxText(name, 22)
		local text = Theme.Body(c, blurb, 14, UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, PREVIEW_H + 35))
		text.TextWrapped = true
		local price = Theme.Chip(c, priceText, if affordable then Theme.Sun else Theme.PanelDeep, 16)
		price.AnchorPoint = Vector2.new(0.5, 1)
		price.Position = UDim2.new(0.5, 0, 1, -12)
		c.Activated:Connect(function()
			popup:Close()
			onPick()
		end)
		return price
	end

	-- A decor pack is one card with its picture; its pieces are behind the button (Cam, 21 Dec).
	local function showPack(pack: Config.DecorPack)
		PackItems.Open(pack, {
			OnBuy = function()
				Shop.BuyPack(pack.Key)
			end,
			OnPlace = function(id: string)
				ZooPlacer.Start({ Kind = "Decor", Id = id }, function()
					showPack(pack)
				end)
			end,
			OnBack = reopen,
		})
	end
	local function packCard(order: number, pack: Config.DecorPack)
		local owned = PackItems.Owned(pack)
		local c = Theme.CardFrame(row)
		c.LayoutOrder = order
		c.Size = UDim2.fromOffset(PACK_W, CARD_H)
		PackItems.Picture(c, pack, 138, UDim2.fromOffset(8, 8))
		local name = Theme.Label(c, pack.Name, UDim2.new(1, -168, 0, 30), UDim2.fromOffset(156, 12))
		Theme.MaxText(name, 24)
		local text = Theme.Body(c, pack.Blurb, 15, UDim2.new(1, -168, 0, 100), UDim2.fromOffset(156, 44))
		text.TextYAlignment = Enum.TextYAlignment.Top
		local see = Theme.Button(c, if owned then "Place items" else "See items", if owned then Theme.ButtonGreen else Theme.ButtonCream,
			UDim2.new(0.5, -14, 0, 56), UDim2.new(0, 10, 1, -66))
		Theme.MaxText(see, 22)
		see.Activated:Connect(function()
			popup:Close()
			showPack(pack)
		end)
		if owned then
			local chip = Theme.Chip(c, "Owned ✓", Theme.Sun, 18)
			chip.AnchorPoint = Vector2.new(0.5, 0.5)
			chip.Position = UDim2.new(0.75, 0, 1, -38)
		else
			local buy = Theme.Button(c, ("R$ %d"):format(PackItems.Price(pack)), Theme.Berry, UDim2.new(0.5, -14, 0, 56), UDim2.new(0.5, 4, 1, -66))
			Theme.MaxText(buy, 22)
			buy.Activated:Connect(function()
				popup:Close()
				Shop.BuyPack(pack.Key)
			end)
		end
	end

	local function needLand(): boolean
		if ownsLand() then
			return false
		end
		local note = Theme.Body(row, "Buy some land first: walk to a For Sale sign at the edge of the zoo. Then lay paths and place enclosures and decor wherever you like.", 18, UDim2.fromOffset(600, 120), UDim2.new())
		note.TextWrapped = true
		return true
	end

	local function fill()
		for _, child in row:GetChildren() do
			if child ~= layout and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
		local coins = player:GetAttribute("Coins")
		local function canPay(price: number): boolean
			return type(coins) ~= "number" or coins >= price
		end
		if current == "Paths" then
			sub.Text = (if Theme.IsTouch() then "Hold Place and walk" else "Click and drag") .. " to lay paths. Lay another style over a path to swap it."
			if not needLand() then
				for i, style in ZooLand.PathStyles do
					local priceText = if style.Price > 0 then ("%s a tile"):format(Economy.Format(style.Price)) else "Free"
					card(i, style.Icon, style.Name, style.Blurb, priceText, canPay(style.Price), function()
						ZooPlacer.Start({ Kind = "Path", Id = style.Id }, reopen)
					end, function(well)
						return ModelView.Path(well, style.Id, ASPECT)
					end)
				end
				-- Dig paths back up to grass (Cam, 18 Dec), coins back.
				card(#ZooLand.PathStyles + 1, "⛏", "Dig up", "Turn path tiles back into grass. Coins back", "Coins back", true, function()
					ZooPlacer.Start({ Kind = "Path", Id = Config.Land.DefaultPathStyle, Erase = true }, reopen)
				end, function(well)
					return ModelView.Path(well, "Grass", ASPECT)
				end)
			end
		elseif current == "Enclosures" then
			sub.Text = "Place enclosures anywhere on your land, then lay a path up to one side."
			if not needLand() then
				-- The enclosures themselves, straight away (Cam, 16 Dec: no extra menu to open).
				local nextZone = player:GetAttribute("NextZone")
				local choices = PenCatalog.Choices(player:GetAttribute("TutorialDone") == true, if type(nextZone) == "number" then nextZone else 1)
				for i, penId in choices do
					local pen = PenCatalog.ById[penId]
					local priceText = if pen.Cost == 0 then "Free" else ("%s coins"):format(Economy.Format(pen.Cost))
					-- A starter pack waiting to be placed: this Garden enclosure is free, animals and all.
					local pack = player:GetAttribute("StarterPack")
					local starter = penId == Config.StarterPack.Pen and type(pack) == "number" and pack > 0
					if starter then
						priceText = "🎁 Free + 4 animals"
					end
					card(i, "", pen.Name, pen.Blurb, priceText, starter or canPay(pen.Cost), function()
						ZooPlacer.Start({ Kind = "Enclosure", Id = penId }, reopen)
					end, function(well)
						return ModelView.Pen(well, pen)
					end)
				end
				-- Two matching enclosures side by side can become one (30 Dec). First in the row when
				-- there's a pair ready, last when there isn't.
				local ready = CombineMenu.Find()
				local pair = ready[1]
				local garden = PenCatalog.ById.Garden_Enclosure
				if PenCatalog.CanCombine(garden) then
					local cost = if pair then PenCatalog.CombineCost(pair.Pen) else 0
					card(if pair then 0 else #choices + 1, "", "Combine two",
						if pair then "Join your matching pair into one" else "Put two alike side by side to join",
						if pair then ("%s coins"):format(Economy.Format(cost)) else ("%dx its price"):format(Config.CombineCostTimes),
						pair ~= nil and canPay(cost), function()
							CombineMenu.Open(ready)
						end, function(well)
							return ModelView.Pen(well, if pair then pair.Pen else garden, true)
						end)
				end
			end
		elseif current == "Buildings" then
			local wish = player:GetAttribute("VisitorWish")
			sub.Text = if type(wish) == "string" then wish .. "!" else "Buildings keep your visitors happy, and happy visitors pay more."
			for i, kind in Amenities.Kinds do
				local price = card(i, kind.Icon, kind.Name, kind.Blurb, ("%s coins"):format(Economy.Format(kind.Price)), canPay(kind.Price), function()
					ZooPlacer.Start({ Kind = "Amenity", Id = kind.Id }, reopen)
				end, function(well)
					return ModelView.Amenity(well, kind.Id, ASPECT)
				end)
				if kind.Id == "AnimalHouse" and player:GetAttribute("HasAnimalHouse") == true then
					price.Text = "Built"
				end
			end
		elseif current == "Packs" then
			sub.Text = "Buy a pack once, then place everything in it as often as you like, for free."
			for i, pack in Config.DecorPacks do
				packCard(i, pack)
			end
		else
			sub.Text = "Trees, benches and lamps go anywhere in your zoo, on grass or path. Turn them any way you like."
			for i, info in ZooLand.Decor do
				if info.Pack then
					continue
				end
				local priceText = if info.Price > 0 then ("%s coins"):format(Economy.Format(info.Price)) else "Free"
				card(i, info.Icon, info.Name, if info.Group then info.Group else "Place it anywhere in your zoo", priceText, canPay(info.Price), function()
					ZooPlacer.Start({ Kind = "Decor", Id = info.Id }, reopen)
				end, function(well)
					return ModelView.Decor(well, info, ASPECT)
				end)
			end
		end
	end

	local chips: { [string]: TextButton } = {}
	local function paintTabs()
		for name, chip in chips do
			local on = name == current
			chip.BackgroundColor3 = if on then Theme.Sun else Theme.PanelDeep
			local stroke = chip:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Enabled = on
			end
		end
	end
	for i, name in TABS do
		local chip = Instance.new("TextButton")
		chip.AutoButtonColor = false
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.Size = UDim2.fromOffset(0, 42)
		chip.Font = Theme.Font
		chip.TextSize = 20
		chip.TextColor3 = Theme.Text
		chip.Text = name
		chip.LayoutOrder = i
		chip.Parent = tabRow
		Theme.Round(chip, 999)
		Theme.Pad(chip, 0, 18, 0, 18)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Theme.Text
		stroke.Thickness = 2.5
		stroke.Parent = chip
		chips[name] = chip
		chip.Activated:Connect(function()
			current = name
			lastTab = name
			paintTabs()
			fill()
		end)
	end
	paintTabs()
	fill()

	local decorButton = if phone
		then Theme.IconButton(panel, "🌼", "Decorate pen", Theme.ButtonGreen, 72, UDim2.fromOffset(42, 194))
		else Theme.Button(panel, "🌼  Decorate an enclosure", Theme.ButtonGreen, UDim2.fromOffset(330, 64), UDim2.new(0, 30, 1, -88))
	decorButton.Visible = decorate ~= nil
	decorButton.Activated:Connect(function()
		popup:Close()
		if decorate then
			decorate()
		end
	end)
	local pickUp = if phone
		then Theme.IconButton(panel, "✋", "Move or sell", Theme.ButtonCream, 72, UDim2.fromOffset(42, 90))
		else Theme.Button(panel, "✋  Move or sell", Theme.ButtonCream, UDim2.fromOffset(240, 64), UDim2.new(1, -270, 1, -88))
	pickUp.Activated:Connect(function()
		popup:Close()
		ZooPlacer.Start(nil, reopen)
	end)
end

return ZooBuildMenu
