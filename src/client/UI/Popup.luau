--!strict
-- A centred pop-up panel over a softly dimmed screen. It bounces open, wears a tilted name
-- tag, has a big round close button in its corner (easy to hit with a thumb) and shrinks
-- to fit phone screens. Also a little toast message at the top of the screen.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local StoreVideo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreVideo"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local Popup = {}

export type Options = {
	Title: string?, -- shown in a tilted tag on the panel's top edge
	TitleColor: Color3?,
	CloseButton: boolean?, -- round X in the top-right corner (default: true when there's a title)
}

export type Popup = {
	Gui: ScreenGui,
	Panel: Frame,
	CloseButton: TextButton?,
	Close: (self: Popup) -> (),
}

local MARGIN = 14 -- screen edge gap on each side
local OVERHANG = 26 -- the title tag and close button poke out past the panel edge
-- Phones are short: use every pixel, so panels shrink less and stay readable.
local PHONE_MARGIN, PHONE_OVERHANG = 5, 19

local openCount = 0
-- Set by ZooPlacer and DecorPlacer while they're running.
Popup.Placing = false

-- The world's prompts show unless a menu is open, something is being placed (build mode keeps
-- them off until it ends) or the UI is hidden for recording (HideUi).
function Popup.UpdatePrompts()
	ProximityPromptService.Enabled = openCount <= 0 and not Popup.Placing
		and Players.LocalPlayer:GetAttribute("UiHidden") ~= true
end

function Popup.Open(name: string, width: number, height: number, options: Options?): Popup
	local opts: Options = options or {}
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10

	local dim = Instance.new("TextButton") -- a button so taps behind the panel don't reach the world
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Theme.Dim
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui

	-- The holder scales the panel and its shadow together.
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(width, height)
	holder.Parent = gui

	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = Theme.Shadow
	shadow.BackgroundTransparency = 0.78
	shadow.Position = UDim2.fromOffset(0, 8)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Parent = holder
	Theme.Round(shadow, 30)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Theme.Panel
	panel.Parent = holder
	Theme.Round(panel, 30)
	Theme.Stroke(panel, 4)
	Theme.SoftFill(panel, 0.03)

	local popup = {} :: Popup
	popup.Gui = gui
	popup.Panel = panel

	if opts.Title then
		Theme.TitleTag(panel, opts.Title, opts.TitleColor)
	end
	local wantsClose = if opts.CloseButton == nil then opts.Title ~= nil else opts.CloseButton
	if wantsClose then
		local close = Theme.CloseButton(panel, UDim2.new(1, -Theme.TouchSize + 14, 0, -14))
		close.ZIndex = 5
		close.Activated:Connect(function()
			popup:Close()
		end)
		popup.CloseButton = close
	end

	-- Shrink the whole panel on small screens (phones), leaving room for the overhangs.
	local fit = Instance.new("UIScale")
	fit.Parent = holder
	local camera = Workspace.CurrentCamera
	local function target(): number
		local view = StoreVideo.Frame(camera.ViewportSize) -- (Studio only: TikTok films an upright strip)
		local phone = Theme.IsPhone()
		local margin = if phone then PHONE_MARGIN else MARGIN
		local overhang = if phone then PHONE_OVERHANG else OVERHANG
		-- Tablets have room to spare: a bit bigger, for fingers.
		-- Filming the store video (Studio only): as big as on a phone, so it can be read.
		-- "Play" shows what a 1920x1080 player sees, however many pixels the game view has.
		local most = if StoreVideo.Mode() == "Play" then math.clamp(view.Y / 1080, 1, 1.7) elseif StoreVideo.On() then 1.7 elseif Theme.IsTouch() and not phone then 1.25 else 1
		return math.min(most, (view.X - margin * 2) / (width + 16), (view.Y - margin * 2) / (height + overhang * 2))
	end
	local fullScale = target()
	local fitConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		fullScale = target()
		fit.Scale = fullScale
	end)

	-- Bounce open from 60% size.
	fit.Scale = fullScale * 0.6
	TweenService:Create(fit, TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fullScale }):Play()
	TweenService:Create(dim, TweenInfo.new(0.25), { BackgroundTransparency = 0.5 }):Play()

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	openCount += 1
	Popup.UpdatePrompts()

	local closed = false
	function popup.Close(_self: Popup)
		if closed then
			return
		end
		closed = true
		fitConn:Disconnect()
		openCount -= 1
		Popup.UpdatePrompts()
		TweenService:Create(fit, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = fit.Scale * 0.5 }):Play()
		TweenService:Create(dim, TweenInfo.new(0.18), { BackgroundTransparency = 1 }):Play()
		task.delay(0.2, function()
			gui:Destroy()
		end)
	end
	return popup
end

local toastGui: ScreenGui? = nil
local toastList: Frame? = nil
local toastCount = 0

-- A short message that drops in at the top of the screen and fades away.
function Popup.Toast(text: string)
	local player = Players.LocalPlayer
	if not toastGui then
		local g = Instance.new("ScreenGui")
		g.Name = "Toasts"
		g.ResetOnSpawn = false
		g.DisplayOrder = 20
		g.Parent = player:WaitForChild("PlayerGui")
		local list = Instance.new("Frame")
		list.BackgroundTransparency = 1
		list.AnchorPoint = Vector2.new(0.5, 0)
		list.Position = UDim2.new(0.5, 0, 0, 80)
		list.Size = UDim2.new(1, -40, 0, 0)
		list.Parent = g
		local layout = Instance.new("UIListLayout")
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = list
		toastGui, toastList = g, list
	end
	-- One at a time: a new banner replaces the last, so they never stack up.
	for _, old in toastList:GetChildren() do
		if old:IsA("TextLabel") then
			old:Destroy()
		end
	end
	local phone = Theme.IsPhone()
	local label = Instance.new("TextLabel")
	toastCount += 1
	label.LayoutOrder = toastCount
	-- Short messages hug their text; long ones wrap at a fixed width.
	local long = (utf8.len(text) or #text) > 40
	label.AutomaticSize = if long then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY
	label.Size = if long then UDim2.fromOffset(if phone then 300 else 380, 0) else UDim2.new()
	label.BackgroundColor3 = Theme.Panel
	label.FontFace = Theme.BodyFace
	label.TextColor3 = Theme.Text
	label.TextSize = if phone then 14 else 17
	label.TextWrapped = long
	label.Text = text
	label.Parent = toastList
	Theme.Round(label, 999)
	Theme.Stroke(label, 2)
	Theme.Pad(label, 6, 14, 6, 14)

	local pop = Instance.new("UIScale")
	pop.Scale = 0.6
	pop.Parent = label
	TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(2.6, function()
		TweenService:Create(label, TweenInfo.new(0.3), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end
		task.wait(0.35)
		label:Destroy()
	end)
end

return Popup
