--!strict
-- "Build an enclosure" menu for an empty plot: one card per choice in PenCatalog.Choices(),
-- each with a 3D preview, name, blurb and price. Cards sit in a row, Garden Meadow first on
-- the left (Cam), that you can swipe sideways, with a scroll bar along the bottom when there
-- are more than fit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local buildPen = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuildPen") :: RemoteFunction

local BuildMenu = {}

local CARD_W, CARD_H, GAP = 236, 316, 16
local MAX_SHOWN = 3 -- cards visible at once; more scroll sideways
local TOP = 62 -- room for the subtitle under the title tag

-- onBuilt runs after the server has built the enclosure. With no plot (free-build land, from
-- the Build button) nothing is bought here: onBuilt gets the pick and build mode places it.
function BuildMenu.Open(plot: number?, onBuilt: (penId: string) -> ())
	local player = Players.LocalPlayer
	local nextZone = player:GetAttribute("NextZone")
	local choices = PenCatalog.Choices(player:GetAttribute("TutorialDone") == true, if type(nextZone) == "number" then nextZone else 1)
	local shown = math.clamp(#choices, 1, MAX_SHOWN)
	local scrolls = #choices > MAX_SHOWN
	local SIDE = 30 -- room either side of the row, so cards never touch the panel's edge
	local width = math.max(460, shown * CARD_W + (shown - 1) * GAP + SIDE * 2 + (if scrolls then CARD_W * 0.35 else 0))
	local height = TOP + CARD_H + GAP * 2 + (if scrolls then 20 else 0)
	local popup = Popup.Open("BuildMenu", width, height, { Title = "Build an enclosure" })
	local panel = popup.Panel

	local subText = if plot == nil then ("Pick one, then choose where it goes on your land%s"):format(if #choices > MAX_SHOWN then "  ·  swipe for more" else "")
		elseif #choices > MAX_SHOWN then ("Plot %d  ·  %d enclosures  ·  swipe for more"):format(plot, #choices)
		else ("Plot %d  ·  pick one to start your zoo"):format(plot)
	local sub = Theme.Body(panel, subText, 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 30))
	sub.TextXAlignment = Enum.TextXAlignment.Left

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, TOP)
	scroll.Size = UDim2.new(1, 0, 1, -TOP - 6)
	scroll.ScrollBarThickness = if scrolls then 12 else 0
	scroll.ScrollBarImageColor3 = Theme.TextSoft
	scroll.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
	-- Only a row that scrolls grows its canvas; a short row stays the panel's width and centres
	-- (Cam, 16 Dec: with two cards the row sat off to the right and clipped).
	scroll.AutomaticCanvasSize = if scrolls then Enum.AutomaticSize.X else Enum.AutomaticSize.None
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.X
	scroll.ElasticBehavior = Enum.ElasticBehavior.Always
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = if scrolls then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	Theme.Pad(scroll, 8, SIDE, GAP, SIDE)

	local busy = false
	for i, penId in choices do
		local pen = PenCatalog.ById[penId]
		local card = Theme.CardFrame(scroll)
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		card.LayoutOrder = i

		local preview = Theme.PreviewWell(card, UDim2.new(1, -16, 0, 146), UDim2.fromOffset(8, 8))
		ModelView.Pen(preview, pen)

		local name = Theme.Label(card, pen.Name, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 160))
		Theme.MaxText(name, 26)
		Theme.Body(card, pen.Blurb, 15, UDim2.new(1, -24, 0, 50), UDim2.fromOffset(12, 190)).TextYAlignment = Enum.TextYAlignment.Top

		local label = if pen.Cost == 0 then "Build  ·  free" else ("Build  ·  %s"):format(Economy.Format(pen.Cost))
		local buy = Theme.Button(card, "", Theme.ButtonGreen, UDim2.new(1, -24, 0, 60), UDim2.new(0, 12, 1, -70))
		Theme.CoinText(buy, label, pen.Cost == 0)
		buy.Activated:Connect(function()
			if busy then
				return
			end
			if plot == nil then
				popup:Close()
				onBuilt(penId)
				return
			end
			busy = true
			Theme.CoinText(buy, "Building...", true)
			local ok, err = buildPen:InvokeServer(plot, penId)
			Sounds.Build(if ok then "PlaceEnclosure" else "CantPlace") -- (PopEffects usually got there first)
			if ok then
				popup:Close()
				onBuilt(penId)
			else
				Popup.Toast(err or "Couldn't build that.")
				Theme.CoinText(buy, label, pen.Cost == 0)
				busy = false
			end
		end)
	end
end

return BuildMenu
