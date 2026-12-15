--!strict
-- A centred pop-up panel over a dimmed screen, which bounces open and scales to fit small
-- screens. Also a little toast message at the top of the screen.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local Popup = {}

export type Popup = {
	Gui: ScreenGui,
	Panel: Frame,
	Close: (self: Popup) -> (),
}

local openCount = 0

function Popup.Open(name: string, width: number, height: number): Popup
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10

	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.BackgroundColor3 = Theme.Dim
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(width, height)
	panel.BackgroundColor3 = Theme.Panel
	panel.Parent = gui
	Theme.Round(panel, 22)
	Theme.Stroke(panel, 4)

	-- Shrink the whole panel on small screens (phones).
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	local camera = Workspace.CurrentCamera
	local function refit()
		local view = camera.ViewportSize
		fit.Scale = math.min(1, (view.X - 24) / width, (view.Y - 24) / height)
	end
	refit()
	local fitConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)

	-- Bounce open from 60% size.
	local fullScale = fit.Scale
	fit.Scale = fullScale * 0.6
	TweenService:Create(fit, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fullScale }):Play()
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	openCount += 1
	ProximityPromptService.Enabled = false

	local popup = {} :: Popup
	popup.Gui = gui
	popup.Panel = panel
	local closed = false
	function popup.Close(_self: Popup)
		if closed then
			return
		end
		closed = true
		fitConn:Disconnect()
		openCount -= 1
		if openCount <= 0 then
			openCount = 0
			ProximityPromptService.Enabled = true
		end
		TweenService:Create(fit, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = fit.Scale * 0.5 }):Play()
		TweenService:Create(dim, TweenInfo.new(0.18), { BackgroundTransparency = 1 }):Play()
		task.delay(0.2, function()
			gui:Destroy()
		end)
	end
	return popup
end

local toastGui: ScreenGui? = nil

function Popup.Toast(text: string)
	local player = Players.LocalPlayer
	if not toastGui then
		local g = Instance.new("ScreenGui")
		g.Name = "Toasts"
		g.ResetOnSpawn = false
		g.DisplayOrder = 20
		g.Parent = player:WaitForChild("PlayerGui")
		toastGui = g
	end
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 70)
	label.Size = UDim2.fromOffset(420, 46)
	label.BackgroundColor3 = Theme.Panel
	label.Font = Theme.Font
	label.TextColor3 = Theme.Text
	label.TextScaled = true
	label.Text = text
	label.Parent = toastGui
	Theme.Round(label, 12)
	Theme.Stroke(label, 3)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = label
	task.delay(2.2, function()
		TweenService:Create(label, TweenInfo.new(0.3), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.wait(0.35)
		label:Destroy()
	end)
end

return Popup
