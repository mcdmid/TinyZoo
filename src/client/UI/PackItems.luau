--!strict
-- A Robux decor pack, shown as one packaged thing (Cam, 21 Dec: never its loose pieces on
-- the menu): PackItems.Picture draws its thumbnail, and PackItems.Open is the "See items"
-- window with every piece inside. The Shop and the Build menu's Packs tab both use these.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))

local PackItems = {}

export type Options = {
	OnBuy: () -> (), -- the buy button, while the pack isn't owned
	OnPlace: ((id: string) -> ())?, -- tapping a piece once it's owned (nil: pieces can't be tapped)
	OnBack: () -> (), -- back to the menu this was opened from
}

local WIDTH, HEIGHT = 720, 400
local CARD_W, CARD_H = 140, 178
local PREVIEW_H = 124

function PackItems.Owned(pack: Config.DecorPack): boolean
	return Players.LocalPlayer:GetAttribute("Pass_" .. pack.Key) == true
end

function PackItems.Price(pack: Config.DecorPack): number
	return (Config.GamePasses :: any)[pack.Key].Price
end

-- The pack's thumbnail: its game pass picture (a little scene of the pack's pieces), or
-- pack.Image if Config gives one. The emoji shows until the picture has loaded.
function PackItems.Picture(parent: GuiObject, pack: Config.DecorPack, size: number, position: UDim2): Frame
	local well = Theme.PreviewWell(parent, UDim2.fromOffset(size, size), position)
	local icon = Theme.Label(well, pack.Icon, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.2, 0.2))
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Fit
	image.ZIndex = 2
	image.Image = pack.Image or ("rbxthumb://type=GamePass&id=%d&w=150&h=150"):format((Config.GamePasses :: any)[pack.Key].Id)
	image.Parent = well
	local function loaded()
		if image.IsLoaded then
			icon.Visible = false
			well.BackgroundTransparency = 1 -- the picture has its own rounded frame
		end
	end
	image:GetPropertyChangedSignal("IsLoaded"):Connect(loaded)
	loaded()
	return well
end

function PackItems.Open(pack: Config.DecorPack, options: Options)
	local owned = PackItems.Owned(pack)
	local place = if owned then options.OnPlace else nil
	local popup = Popup.Open("PackItems", WIDTH, HEIGHT, { Title = pack.Icon .. " " .. pack.Name .. " pack", TitleColor = Theme.Berry })
	local panel = popup.Panel

	local note = if place then "It's yours! Tap a piece to place it, as often as you like."
		elseif owned then "It's yours! Place these from Build, then Packs."
		else "Everything inside. Buy the pack once, then place each piece as often as you like."
	local sub = Theme.Body(panel, note, 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 34))
	sub.TextXAlignment = Enum.TextXAlignment.Left

	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(20, 70)
	row.Size = UDim2.new(1, -40, 0, CARD_H + 26)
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
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	for i, info in ZooLand.Decor do
		if info.Pack ~= pack.Key then
			continue
		end
		local card = Theme.CardFrame(row, if place then "TextButton" else "Frame")
		card.LayoutOrder = i
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local well = Theme.PreviewWell(card, UDim2.new(1, -12, 0, PREVIEW_H), UDim2.fromOffset(6, 6))
		if not ModelView.Decor(well, info, (CARD_W - 12) / PREVIEW_H) then
			Theme.Label(well, info.Icon, UDim2.fromScale(0.6, 0.6), UDim2.fromScale(0.2, 0.2))
		end
		local name = Theme.Label(card, info.Name, UDim2.new(1, -16, 0, 34), UDim2.fromOffset(8, PREVIEW_H + 12))
		Theme.MaxText(name, 20)
		if place and card:IsA("TextButton") then
			card.Activated:Connect(function()
				popup:Close()
				place(info.Id)
			end)
		end
	end

	local back = Theme.Button(panel, "‹  Back", Theme.ButtonCream, UDim2.fromOffset(200, 64), UDim2.new(0, 30, 1, -88))
	back.Activated:Connect(function()
		popup:Close()
		options.OnBack()
	end)
	if not owned then
		local buy = Theme.Button(panel, ("Get the pack  ·  R$ %d"):format(PackItems.Price(pack)), Theme.Berry, UDim2.fromOffset(330, 64), UDim2.new(1, -360, 1, -88))
		buy.Activated:Connect(function()
			popup:Close()
			options.OnBuy()
		end)
	end
end

return PackItems
