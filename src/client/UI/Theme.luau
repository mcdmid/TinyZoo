--!strict
-- Shared look for the cosy UI: soft colours and rounded corners.

local Theme = {}

Theme.Font = Enum.Font.FredokaOne
Theme.Panel = Color3.fromRGB(255, 248, 231)
Theme.PanelStroke = Color3.fromRGB(196, 160, 112)
Theme.Text = Color3.fromRGB(92, 64, 51)
Theme.Accent = Color3.fromRGB(126, 200, 120)
Theme.Coin = Color3.fromRGB(255, 196, 61)

Theme.Dim = Color3.fromRGB(40, 30, 24)
Theme.ButtonGreen = Color3.fromRGB(126, 200, 120)
Theme.ButtonCream = Color3.fromRGB(255, 255, 255)
Theme.Silhouette = Color3.fromRGB(46, 36, 30)

-- Card colours for each rarity.
Theme.Rarity = {
	Common = Color3.fromRGB(176, 186, 170),
	Uncommon = Color3.fromRGB(120, 200, 110),
	Rare = Color3.fromRGB(96, 160, 240),
	Epic = Color3.fromRGB(186, 110, 230),
	Legendary = Color3.fromRGB(255, 190, 50),
} :: { [string]: Color3 }

function Theme.Round(parent: GuiObject, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 14)
	corner.Parent = parent
end

function Theme.Stroke(parent: GuiObject, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.PanelStroke
	stroke.Thickness = thickness or 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

function Theme.Label(parent: Instance, text: string, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Font = Theme.Font
	label.TextColor3 = Theme.Text
	label.TextScaled = true
	label.Text = text
	label.Parent = parent
	return label
end

function Theme.Button(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = color
	button.Size = size
	button.Position = position
	button.Font = Theme.Font
	button.TextColor3 = Theme.Text
	button.TextScaled = true
	button.Text = text
	button.Parent = parent
	Theme.Round(button, 12)
	Theme.Stroke(button, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = button
	return button
end

return Theme
