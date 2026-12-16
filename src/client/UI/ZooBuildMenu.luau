--!strict
-- The Build button's menu: amenities for the visitors (toilets, snack stall, ice cream cart,
-- cleaner's shed), each with its price and what it does, plus a button to decorate the
-- nearest enclosure. Picking an amenity starts AmenityPlacer.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Amenities = require(Shared:WaitForChild("Amenities"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local AmenityPlacer = require(script.Parent:WaitForChild("AmenityPlacer"))

local ZooBuildMenu = {}

local WIDTH, HEIGHT = 700, 430
local CARD_W, CARD_H = 140, 200

-- decorate: opens the nearest enclosure's decor pieces (nil when there's no enclosure yet).
function ZooBuildMenu.Open(decorate: (() -> ())?)
	local player = Players.LocalPlayer
	local popup = Popup.Open("ZooBuildMenu", WIDTH, HEIGHT, { Title = "Build", TitleColor = Theme.Sun })
	local panel = popup.Panel

	local wish = player:GetAttribute("VisitorWish")
	local intro = if type(wish) == "string" then wish .. "!" else "Amenities keep your visitors happy, and happy visitors pay more."
	local sub = Theme.Body(panel, intro, 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 30))
	sub.TextXAlignment = Enum.TextXAlignment.Left

	-- Cards in a row that scrolls sideways when there are more than fit.
	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(20, 62)
	row.Size = UDim2.new(1, -40, 0, CARD_H + 22)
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

	local coins = player:GetAttribute("Coins")
	for i, kind in Amenities.Kinds do
		local card = Theme.CardFrame(row, "TextButton") :: TextButton
		card.LayoutOrder = i
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local icon = Theme.Label(card, kind.Icon, UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 10))
		icon.TextSize = 52
		local name = Theme.Label(card, kind.Name, UDim2.new(1, -16, 0, 26), UDim2.fromOffset(8, 78))
		Theme.MaxText(name, 22)
		local blurb = Theme.Body(card, kind.Blurb, 14, UDim2.new(1, -16, 0, 40), UDim2.fromOffset(8, 106))
		blurb.TextWrapped = true
		local affordable = type(coins) ~= "number" or coins >= kind.Price
		local price = Theme.Chip(card, ("%s coins"):format(Economy.Format(kind.Price)), if affordable then Theme.Sun else Theme.PanelDeep, 16)
		if kind.Id == "AnimalHouse" and player:GetAttribute("HasAnimalHouse") == true then
			price.Text = "Built"
		end
		price.AnchorPoint = Vector2.new(0.5, 1)
		price.Position = UDim2.new(0.5, 0, 1, -12)
		card.Activated:Connect(function()
			popup:Close()
			AmenityPlacer.Start(kind.Id, function()
				ZooBuildMenu.Open(decorate)
			end)
		end)
	end

	local decorButton = Theme.Button(panel, "🌼  Decorate an enclosure", Theme.ButtonGreen, UDim2.fromOffset(330, 64), UDim2.new(0, 30, 1, -88))
	decorButton.Visible = decorate ~= nil
	decorButton.Activated:Connect(function()
		popup:Close()
		if decorate then
			decorate()
		end
	end)
	local pickUp = Theme.Button(panel, "✋  Move or pick up", Theme.ButtonCream, UDim2.fromOffset(270, 64), UDim2.new(1, -300, 1, -88))
	pickUp.Activated:Connect(function()
		popup:Close()
		AmenityPlacer.Start(nil, function()
			ZooBuildMenu.Open(decorate)
		end)
	end)
end

return ZooBuildMenu
