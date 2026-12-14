--!strict
-- Shared look for the cosy UI: soft colours and rounded corners.

local Theme = {}

Theme.Font = Enum.Font.FredokaOne
Theme.Panel = Color3.fromRGB(255, 248, 231)
Theme.PanelStroke = Color3.fromRGB(196, 160, 112)
Theme.Text = Color3.fromRGB(92, 64, 51)
Theme.Accent = Color3.fromRGB(126, 200, 120)
Theme.Coin = Color3.fromRGB(255, 196, 61)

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

return Theme
