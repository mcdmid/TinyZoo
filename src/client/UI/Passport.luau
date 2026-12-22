--!strict
-- The zoo passport: a 📔 button on the left (under the coins). It opens a cream passport
-- page of inky stamps, one for each zoo you've visited (and Zoo Island), each a little
-- tilted like a real rubber stamp. Empty rings show how far it is to the next present.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local Passport = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Passport") :: RemoteFunction

local INKS = {
	Color3.fromRGB(226, 110, 128), -- berry
	Color3.fromRGB(96, 160, 214), -- sky
	Color3.fromRGB(110, 178, 104), -- leaf
	Color3.fromRGB(162, 124, 214), -- lilac
	Color3.fromRGB(232, 150, 72), -- marmalade
}
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local CELL = 128

local function stamp(parent: Instance, order: number, entry: { U: number, N: string, D: number }?)
	local cell = Instance.new("Frame")
	cell.BackgroundTransparency = 1
	cell.LayoutOrder = order
	cell.Parent = parent
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(CELL - 14, CELL - 14)
	ring.BackgroundTransparency = 1
	ring.Parent = cell
	Theme.Round(ring, 999)
	if not entry then
		-- An empty spot waiting for a stamp.
		Theme.Stroke(ring, 3, Theme.PanelStroke)
		local q = Theme.Body(ring, "?", 30, UDim2.fromScale(1, 1), UDim2.new())
		q.TextColor3 = Theme.PanelStroke
		return
	end
	local rng = Random.new(entry.U + 3)
	local ink = if entry.U == 0 then Color3.fromRGB(96, 160, 214) else INKS[rng:NextInteger(1, #INKS)]
	ring.Rotation = rng:NextNumber(-14, 14)
	ring.BackgroundColor3 = ink
	ring.BackgroundTransparency = 0.86
	Theme.Stroke(ring, 4, ink)
	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.new(1, -16, 1, -16)
	inner.BackgroundTransparency = 1
	inner.Parent = ring
	Theme.Round(inner, 999)
	Theme.Stroke(inner, 2, ink)
	local icon = Theme.Body(ring, if entry.U == 0 then "🏝" else "🐾", 26, UDim2.new(1, 0, 0, 30), UDim2.fromOffset(0, 16))
	icon.TextColor3 = ink
	local name = Theme.Body(ring, if entry.U == 0 then "Zoo Island" else entry.N, 15, UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 46))
	name.TextColor3 = ink
	name.TextWrapped = true
	name.TextScaled = true
	Theme.MaxText(name, 15, 10)
	local date = os.date("!*t", entry.D * 86400)
	local when = Theme.Body(ring, ("%d %s"):format(date.day, MONTHS[date.month]), 13, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 80))
	when.TextColor3 = ink
end

local function open()
	local popup = Popup.Open("PassportMenu", 640, 470, { Title = "Zoo passport", TitleColor = Theme.Sky })
	local panel = popup.Panel
	local info = remote:InvokeServer()
	local stamps: { any } = if type(info) == "table" then info.Stamps else {}
	local nextGoal: number? = if type(info) == "table" then info.Next else nil
	local head = Theme.Label(panel, ("%d stamp%s"):format(#stamps, if #stamps == 1 then "" else "s"), UDim2.fromOffset(200, 34), UDim2.fromOffset(30, 34))
	head.TextXAlignment = Enum.TextXAlignment.Left
	local hint = if nextGoal
		then ("%d more for a present: x2 zoo income 🎁"):format(nextGoal - #stamps)
		else "Every present collected. What a traveller!"
	local sub = Theme.Body(panel, hint, 17, UDim2.new(1, -260, 0, 34), UDim2.fromOffset(230, 34))
	sub.TextXAlignment = Enum.TextXAlignment.Right

	local page = Instance.new("ScrollingFrame")
	page.BackgroundColor3 = Theme.PanelDeep
	page.BorderSizePixel = 0
	page.Position = UDim2.fromOffset(24, 80)
	page.Size = UDim2.new(1, -48, 1, -104)
	page.CanvasSize = UDim2.new()
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.ScrollBarThickness = 8
	page.ScrollBarImageColor3 = Theme.PanelStroke
	page.ScrollingDirection = Enum.ScrollingDirection.Y
	page.Parent = panel
	Theme.Round(page, 20)
	Theme.Pad(page, 10, 10, 10, 10)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CELL, CELL)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = page

	for i, entry in stamps do
		stamp(page, i, entry)
	end
	local slots = math.max(nextGoal or 0, #stamps + 1, 8)
	for i = #stamps + 1, slots do
		stamp(page, i, nil)
	end
	if #stamps == 0 then
		local tip = Theme.Body(panel, "Take the airplane in your car park to Zoo Island or a friend's zoo for your first stamp ✈", 17, UDim2.new(1, -80, 0, 44), UDim2.new(0, 40, 1, -70))
		tip.TextWrapped = true
		tip.BackgroundColor3 = Theme.Panel
		tip.BackgroundTransparency = 0
		tip.ZIndex = 3
		Theme.Round(tip, 14)
	end
end

function Passport.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "PassportButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = -1 -- under the HUD's wishes card when it drops down
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Theme.IconButton(gui, "📔", nil, Theme.Sky, 60)
	HudLayout.Dock(gui, button, 1)
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("PassportMenu") then
			open()
		end
	end)
end

return Passport
