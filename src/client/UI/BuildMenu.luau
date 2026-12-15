--!strict
-- "Build an enclosure" menu for an empty plot: one card per choice in PenCatalog.Choices(),
-- each with a 3D preview, name, blurb and price. A few choices sit in a row; more (all 20
-- zone enclosures when testing in Studio) go in a scrolling grid.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))

local buildPen = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuildPen") :: RemoteFunction

local BuildMenu = {}

local CARD_W, CARD_H, GAP = 280, 330, 20
local GRID_COLUMNS, GRID_ROWS_SHOWN = 4, 1.6

-- onBuilt runs after the server has built the enclosure.
function BuildMenu.Open(plot: number, onBuilt: (penId: string) -> ())
	local choices = PenCatalog.Choices(game:GetService("Players").LocalPlayer:GetAttribute("TutorialDone") == true)
	local grid = #choices > 3
	local columns = if grid then GRID_COLUMNS else #choices
	local width = columns * CARD_W + (columns + 1) * GAP + (if grid then 16 else 0)
	local height = if grid then math.floor(GRID_ROWS_SHOWN * (CARD_H + GAP)) + 120 else CARD_H + 130
	local popup = Popup.Open("BuildMenu", width, height)
	local panel = popup.Panel

	Theme.Label(panel, "Build an enclosure", UDim2.new(1, -120, 0, 44), UDim2.fromOffset(60, 14))
	local subText = if grid
		then ("Plot %d  ·  %d enclosures (Studio test: every zone)"):format(plot, #choices)
		else ("Plot %d  ·  pick one to start your zoo"):format(plot)
	local sub = Theme.Label(panel, subText, UDim2.new(1, -40, 0, 24), UDim2.fromOffset(20, 60))
	sub.TextTransparency = 0.25

	local close = Theme.Button(panel, "X", Theme.ButtonCream, UDim2.fromOffset(44, 44), UDim2.new(1, -58, 0, 14))
	close.Activated:Connect(function()
		popup:Close()
	end)

	local holder: GuiObject = panel
	if grid then
		local scroll = Instance.new("ScrollingFrame")
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.Position = UDim2.fromOffset(0, 96)
		scroll.Size = UDim2.new(1, -8, 1, -106)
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
		pad.PaddingLeft = UDim.new(0, GAP)
		pad.PaddingTop = UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, GAP)
		pad.Parent = scroll
		holder = scroll
	end

	local busy = false
	for i, penId in choices do
		local pen = PenCatalog.ById[penId]
		local card = Instance.new("Frame")
		card.BackgroundColor3 = Color3.new(1, 1, 1)
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		card.Position = UDim2.fromOffset(GAP + (i - 1) * (CARD_W + GAP), 100)
		card.LayoutOrder = i
		card.Parent = holder
		Theme.Round(card, 16)
		Theme.Stroke(card, 3)

		local preview = Instance.new("Frame")
		preview.BackgroundColor3 = Color3.fromRGB(214, 236, 250)
		preview.Size = UDim2.new(1, -16, 0, 160)
		preview.Position = UDim2.fromOffset(8, 8)
		preview.ClipsDescendants = true
		preview.Parent = card
		Theme.Round(preview, 12)
		ModelView.Pen(preview, pen)

		Theme.Label(card, pen.Name, UDim2.new(1, -20, 0, 30), UDim2.fromOffset(10, 176))
		local blurb = Theme.Label(card, pen.Blurb, UDim2.new(1, -20, 0, 44), UDim2.fromOffset(10, 208))
		blurb.TextTransparency = 0.25
		blurb.TextWrapped = true

		local buy = Theme.Button(card, ("Build  ·  %d coins"):format(pen.Cost), Theme.ButtonGreen, UDim2.new(1, -20, 0, 56), UDim2.new(0, 10, 1, -66))
		buy.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			buy.Text = "Building..."
			local ok, err = buildPen:InvokeServer(plot, penId)
			if ok then
				popup:Close()
				onBuilt(penId)
			else
				Popup.Toast(err or "Couldn't build that.")
				buy.Text = ("Build  ·  %d coins"):format(pen.Cost)
				busy = false
			end
		end)
	end
end

return BuildMenu
