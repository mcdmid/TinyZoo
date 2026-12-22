--!strict
-- The title and buttons shown while building, shared by ZooPlacer (the zoo's land) and
-- DecorPlacer (inside an enclosure).
--   Mouse: a row along the bottom middle.
--   Touch: Place and Turn sit round the jump button, under the right thumb. Done, the menu and
--   Move are a small square in the top-left corner, where the menu buttons were. The thumbstick
--   and jump button stay: you walk to aim (see BuildAhead).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local BuildControls = {}

local HINT_TIME = 5 -- seconds a hint stays up on touch

export type Controls = {
	Gui: ScreenGui,
	Title: TextLabel,
	Hint: TextLabel,
	Rotate: TextButton,
	Mode: TextButton,
	Place: TextButton,
	Menu: TextButton,
	Sell: TextButton,
	Done: TextButton,
	Destroy: () -> (),
}

-- A caption under a round button, with its key when there's a keyboard.
function BuildControls.Caption(button: TextButton, text: string, key: string?)
	local label = button:FindFirstChild("Caption") :: TextLabel?
	if label then
		label.Text = if key and Theme.ShowKeys() then ("%s (%s)"):format(text, key) else text
	end
end

-- What the Mode button does now: "Hand" (pick things up), "Plus" (back to placing), "Cross"
-- (cancel), "Tick" (place). The plus and cross are drawn: iPads have no "✚" or "✕" in their fonts and showed
-- blank buttons (Cam, 21 Dec).
function BuildControls.Icon(button: TextButton, icon: string)
	button.Text = if icon == "Hand" then "✋" elseif icon == "Tick" then "✓" else ""
	local old = button:FindFirstChild("Drawn")
	if old then
		old:Destroy()
	end
	if icon == "Plus" or icon == "Cross" then
		Theme.Cross(button, 26, Theme.Text, icon == "Plus").Name = "Drawn"
	end
end

function BuildControls.Create(name: string, menuName: string, modeName: string): Controls
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets

	-- What you're placing, in a pill at the top.
	local top = Instance.new("Frame")
	top.Name = "Info"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.BackgroundColor3 = Theme.Panel
	top.Parent = gui
	Theme.Round(top, 30)
	Theme.Stroke(top, 3)
	local title = Theme.Label(top, "", UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 6))
	Theme.MaxText(title, 28)
	title.BackgroundColor3 = Theme.Panel
	Theme.Round(title, 999)
	Theme.Stroke(title, 2.5)
	local titleEdge = title:FindFirstChildOfClass("UIStroke") :: UIStroke
	titleEdge.Enabled = false
	local hint = Theme.Body(top, "", 15, UDim2.new(1, -40, 0, 22), UDim2.fromOffset(20, 44))
	-- Touch: the title is its own small one-line pill, and the hint is loose text under it that goes away
	-- after a few seconds (Cam, 22 Dec: the big pill was "way too big").
	local hintEdge = Instance.new("UIStroke")
	hintEdge.Color = Theme.Panel
	hintEdge.Thickness = 2.5
	hintEdge.Enabled = false
	hintEdge.Parent = hint
	local hintShown = 0
	local function showHint()
		hintShown += 1
		hint.Visible = true
		local this = hintShown
		if Theme.IsTouch() then
			task.delay(HINT_TIME, function()
				if this == hintShown and Theme.IsTouch() then
					hint.Visible = false
				end
			end)
		end
	end

	local middle = Instance.new("Frame")
	middle.Name = "Buttons"
	middle.AnchorPoint = Vector2.new(0.5, 1)
	middle.Position = UDim2.new(0.5, 0, 1, -30)
	middle.Size = UDim2.fromOffset(0, 84)
	middle.AutomaticSize = Enum.AutomaticSize.X
	middle.BackgroundTransparency = 1
	middle.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 20)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = middle
	local middleScale = Instance.new("UIScale")
	middleScale.Parent = middle

	local rotate = Theme.IconButton(middle, "🔄", "Turn", Theme.ButtonCream, 62)
	local mode = Theme.IconButton(middle, "✋", modeName, Theme.ButtonCream, 62)
	local place = Theme.IconButton(middle, "✓", "Place", Theme.Leaf, 84)
	local sell = Theme.IconButton(middle, "", "Sell", Theme.Sun, 62)
	local menu = Theme.IconButton(middle, "🔨", menuName, Theme.ButtonCream, 62)
	local done = Theme.IconButton(middle, "", "Done", Theme.Peach, 62)
	Theme.Cross(done, 28, Color3.new(1, 1, 1))
	local coin = Theme.CoinIcon(sell, 32)
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.Position = UDim2.new(0.5, 0, 0.5, 0)
	sell.Visible = false

	local camera = Workspace.CurrentCamera
	local function relayout()
		local view = camera.ViewportSize
		if Theme.IsTouch() then
			local phone = Theme.IsPhone()
			local size = if phone then 48 else 62
			for i, button in { done, menu, mode, sell } do
				local column, row = (i - 1) % 2, (i - 1) // 2
				button.Parent = gui
				button.AnchorPoint = Vector2.zero
				button.Size = UDim2.fromOffset(size, size)
				button.Position = UDim2.fromOffset(16 + column * (size + 34), 8 + row * (size + 42))
			end
			-- Roblox's jump button: 70 across on phones and 120 on tablets, this far in.
			local jump = if math.min(view.X, view.Y) <= 500 then 70 else 120
			local jumpLeft = jump * 1.5 - 10
			local jumpTop = if jump == 70 then jump + 20 else jump * 1.75
			local placeSize = if phone then 80 else 104
			local turnSize = if phone then 56 else 74
			place.Parent = gui
			place.AnchorPoint = Vector2.new(1, 1)
			place.Size = UDim2.fromOffset(placeSize, placeSize)
			place.Position = UDim2.new(1, -(jumpLeft + 18), 1, -math.max(44, jumpTop - jump))
			rotate.Parent = gui
			rotate.AnchorPoint = Vector2.new(0.5, 1)
			rotate.Size = UDim2.fromOffset(turnSize, turnSize)
			rotate.Position = UDim2.new(1, -(jumpLeft - jump / 2), 1, -(jumpTop + 48))
			top.Visible = false
			title.Parent = gui
			title.AnchorPoint = Vector2.new(0.5, 0)
			title.BackgroundTransparency = 0
			titleEdge.Enabled = true
			title.AutomaticSize = Enum.AutomaticSize.X
			title.TextScaled = false
			title.TextSize = 16
			title.Size = UDim2.fromOffset(0, 28)
			title.Position = UDim2.new(0.5, 0, 0, 4)
			Theme.Pad(title, 0, 14, 0, 14)
			hint.Parent = gui
			hint.AnchorPoint = Vector2.new(0.5, 0)
			hint.Size = UDim2.fromOffset(math.max(200, gui.AbsoluteSize.X - 2 * (2 * size + 60)), 16)
			hint.Position = UDim2.new(0.5, 0, 0, 37)
			hint.TextSize = 13
			hintEdge.Enabled = true
		else
			for order, button in { rotate, mode, place, sell, menu, done } do
				local size = if button == place then 84 else 62
				button.Parent = middle
				button.AnchorPoint = Vector2.zero
				button.Size = UDim2.fromOffset(size, size)
				button.LayoutOrder = order
			end
			middleScale.Scale = math.min(1, (view.X - 300) / 460)
			top.Size = UDim2.fromOffset(math.min(520, view.X - 24), 74)
			top.Position = UDim2.new(0.5, 0, 0, 12)
			top.Visible = true
			title.Parent = top
			title.AnchorPoint = Vector2.zero
			title.BackgroundTransparency = 1
			titleEdge.Enabled = false
			title.AutomaticSize = Enum.AutomaticSize.None
			title.TextScaled = true
			title.Size = UDim2.new(1, -40, 0, 34)
			title.Position = UDim2.fromOffset(20, 6)
			Theme.Pad(title, 0)
			hint.Parent = top
			hint.AnchorPoint = Vector2.zero
			hint.Size = UDim2.new(1, -40, 0, 22)
			hint.Position = UDim2.fromOffset(20, 44)
			hint.TextSize = 15
			hintEdge.Enabled = false
		end
		showHint()
		BuildControls.Caption(rotate, "Turn", "R")
		BuildControls.Caption(done, "Done", "Q")
	end
	local conns: { RBXScriptConnection } = {
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout),
		hint:GetPropertyChangedSignal("Text"):Connect(showHint),
	}
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") -- first, so its size is known
	local inputConn = Theme.OnInputChanged(relayout) -- also lays out now
	if inputConn then
		table.insert(conns, inputConn)
	end
	table.insert(conns, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout))

	return {
		Gui = gui,
		Title = title,
		Hint = hint,
		Rotate = rotate,
		Mode = mode,
		Place = place,
		Menu = menu,
		Sell = sell,
		Done = done,
		Destroy = function()
			for _, c in conns do
				c:Disconnect()
			end
			gui:Destroy()
		end,
	}
end

return BuildControls
