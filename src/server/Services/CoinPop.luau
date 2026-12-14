--!strict
-- A little "+5" that floats up from a part and fades out.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local CoinPop = {}

function CoinPop.Show(part: BasePart, amount: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 90, 0, 36)
	gui.StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 196, 61)
	label.TextStrokeColor3 = Color3.fromRGB(120, 70, 20)
	label.TextStrokeTransparency = 0
	label.Text = "+" .. tostring(amount)
	label.Parent = gui
	gui.Adornee = part
	gui.Parent = part

	local info = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = gui.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(gui, 1.3)
end

return CoinPop
