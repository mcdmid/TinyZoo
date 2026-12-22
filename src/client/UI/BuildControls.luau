--!strict
-- The title and buttons shown while building, shared by ZooPlacer (the zoo's land) and
-- DecorPlacer (inside an enclosure).
--   Mouse: a row along the bottom middle.
--   Touch: Place and Turn sit under the right thumb, Done, the menu and Move under the left.
--   (The thumbstick and jump button are hidden while building with touch, see BuildCamera.)

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local BuildControls = {}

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
-- (cancel). The plus and cross are drawn: iPads have no "✚" or "✕" in their fonts and showed
-- blank buttons (Cam, 21 Dec).
function BuildControls.Icon(button: TextButton, icon: string)
	button.Text = if icon == "Hand" then "✋" else ""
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
	local hint = Theme.Body(top, "", 15, UDim2.new(1, -40, 0, 22), UDim2.fromOffset(20, 44))

	local function group(groupName: string, anchorX: number, align: Enum.HorizontalAlignment): (Frame, UIScale)
		local frame = Instance.new("Frame")
		frame.Name = groupName
		frame.AnchorPoint = Vector2.new(anchorX, 1)
		frame.Size = UDim2.fromOffset(0, 84)
		frame.AutomaticSize = Enum.AutomaticSize.X
		frame.BackgroundTransparency = 1
		frame.Parent = gui
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = align
		layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
		layout.Padding = UDim.new(0, 20)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = frame
		local scale = Instance.new("UIScale")
		scale.Parent = frame
		return frame, scale
	end
	local middle, middleScale = group("Buttons", 0.5, Enum.HorizontalAlignment.Center)
	local left, leftScale = group("LeftThumb", 0, Enum.HorizontalAlignment.Left)
	local right, rightScale = group("RightThumb", 1, Enum.HorizontalAlignment.Right)
	middle.Position = UDim2.new(0.5, 0, 1, -30)
	left.Position = UDim2.new(0, 14, 1, -32)
	right.Position = UDim2.new(1, -14, 1, -32)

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
			for order, button in { done, menu, mode } do
				button.Parent = left
				button.LayoutOrder = order
			end
			for order, button in { sell, rotate, place } do
				button.Parent = right
				button.LayoutOrder = order
			end
			local scale = if Theme.IsPhone() then math.min(1, (view.X - 40) / 520) else 1.2
			leftScale.Scale, rightScale.Scale = scale, scale
			top.Size = UDim2.fromOffset(math.min(460, view.X - 40), 66)
			top.Position = UDim2.new(0.5, 0, 0, 6)
			title.Size = UDim2.new(1, -40, 0, 28)
			hint.Position = UDim2.fromOffset(20, 36)
		else
			for order, button in { rotate, mode, place, sell, menu, done } do
				button.Parent = middle
				button.LayoutOrder = order
			end
			middleScale.Scale = math.min(1, (view.X - 300) / 460)
			top.Size = UDim2.fromOffset(math.min(520, view.X - 24), 74)
			top.Position = UDim2.new(0.5, 0, 0, 12)
			title.Size = UDim2.new(1, -40, 0, 34)
			hint.Position = UDim2.fromOffset(20, 44)
		end
		BuildControls.Caption(rotate, "Turn", "R")
		BuildControls.Caption(done, "Done", "Q")
	end
	local conns: { RBXScriptConnection } = { camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout) }
	local inputConn = Theme.OnInputChanged(relayout) -- also lays out now
	if inputConn then
		table.insert(conns, inputConn)
	end
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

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
