--!strict
-- Cosy, thumb-sized ProximityPrompts. Every prompt in the game is switched to a custom look:
-- a cream bubble with a round green badge. On a keyboard the badge shows the key (E, F...),
-- on a gamepad the button, and on a phone the whole bubble is a big button you tap. On touch
-- the bubbles stack up at the bottom middle of the screen, between the thumbstick and the jump
-- button, instead of floating in the zoo: always the same place, never behind another button.
-- Prompts are taps; if one ever needs holding, a round dot grows to fill the badge.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local Prompts = {}

local WIDTH, HEIGHT = 300, 72
local TOUCH_SCALE = 0.85 -- the bubbles are 15% smaller on touch (Cam, 22 Dec)

local GAMEPAD_NAMES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
}

local function makeCustom(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Style = Enum.ProximityPromptStyle.Custom
	end
end

local function badgeText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "Tap"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD_NAMES[prompt.GamepadKeyCode] or prompt.GamepadKeyCode.Name
	end
	local key = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
	return if key ~= "" then key else prompt.KeyboardKeyCode.Name
end

-- The bottom-middle stack for touch, made the first time it's needed.
local dock: Frame? = nil
local dockCount = 0
local function touchDock(): Frame
	if dock then
		return dock
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PromptDock"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 1
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	HudLayout.HideWhileBuilding(gui)
	local frame = Instance.new("Frame")
	frame.Name = "Stack"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -12)
	frame.Size = UDim2.fromOffset(WIDTH, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 2)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	dock = frame
	return frame
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	local player = Players.LocalPlayer
	local adornee = prompt.Parent
	if not adornee then
		return
	end
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local full = if touch then TOUCH_SCALE else 1
	-- Some prompts read differently for visitors from other zoos (e.g. bronze tokens).
	local plots = Workspace:FindFirstChild("ZooPlots")
	local ownerId = if plots then plots:GetAttribute("OwnerId") else nil
	-- A tour (the keeper is offline) makes everyone a guest.
	local guest = Workspace:GetAttribute("TourHost") ~= nil
		or (type(ownerId) == "number" and ownerId ~= 0 and ownerId ~= player.UserId)
	local guestAction = prompt:GetAttribute("GuestAction")
	local guestObject = prompt:GetAttribute("GuestObject")
	local actionText = if guest and type(guestAction) == "string" then guestAction else prompt.ActionText
	local objectText = if guest and type(guestObject) == "string" then guestObject else prompt.ObjectText

	local board: Instance
	if touch then
		local slot = Instance.new("Frame")
		slot.Name = "Prompt"
		slot.BackgroundTransparency = 1
		slot.Size = UDim2.fromOffset(WIDTH, HEIGHT * full)
		dockCount += 1
		slot.LayoutOrder = dockCount
		board = slot
	else
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "Prompt"
		billboard.AlwaysOnTop = true
		billboard.ResetOnSpawn = false
		billboard.Active = true
		billboard.Size = UDim2.fromOffset(WIDTH, HEIGHT)
		billboard.SizeOffset = Vector2.new(prompt.UIOffset.X / WIDTH, -prompt.UIOffset.Y / HEIGHT)
		billboard.Adornee = adornee
		billboard.MaxDistance = prompt.MaxActivationDistance * 3
		board = billboard
	end

	local bubble = Instance.new("TextButton")
	bubble.Name = "Bubble"
	bubble.Text = ""
	bubble.AutoButtonColor = false
	bubble.AnchorPoint = Vector2.new(0.5, 0.5)
	bubble.Position = UDim2.fromScale(0.5, 0.5)
	bubble.Size = UDim2.new(0, 0, 0, HEIGHT - 8)
	bubble.AutomaticSize = Enum.AutomaticSize.X
	bubble.BackgroundColor3 = Theme.Panel
	bubble.Parent = board
	Theme.Round(bubble, 999)
	Theme.Stroke(bubble, 3)
	Theme.Pad(bubble, 0, 20, 0, 70)

	-- The round badge on the left, with the key or "Tap".
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, -64, 0.5, 0)
	badge.Size = UDim2.fromOffset(54, 54)
	badge.BackgroundColor3 = Theme.Leaf
	badge.Parent = bubble
	Theme.Round(badge, 999)
	Theme.Stroke(badge, 3, Color3.new(1, 1, 1))

	-- A round sunny dot that grows from the middle until it fills the badge while a hold
	-- prompt is held (a round fill, so it never shows square corners).
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.fromScale(0, 0)
	fill.BackgroundColor3 = Theme.Sun
	fill.BorderSizePixel = 0
	fill.Parent = badge
	Theme.Round(fill, 999)

	local key = Theme.Label(badge, badgeText(prompt, inputType), UDim2.fromScale(0.7, if touch then 0.42 else 0.55), UDim2.fromScale(0.15, if touch then 0.29 else 0.22))
	key.TextColor3 = Color3.new(1, 1, 1)
	key.TextStrokeColor3 = Theme.Text
	key.TextStrokeTransparency = 0.6
	key.ZIndex = 2

	-- Words on the right: the thing (small) above the action (big).
	local words = Instance.new("Frame")
	words.BackgroundTransparency = 1
	words.AutomaticSize = Enum.AutomaticSize.X
	words.Size = UDim2.fromScale(0, 1)
	words.Parent = bubble
	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = words
	if objectText ~= "" then
		local object = Instance.new("TextLabel")
		object.BackgroundTransparency = 1
		object.AutomaticSize = Enum.AutomaticSize.X
		object.Size = UDim2.fromOffset(0, 18)
		object.FontFace = Theme.BodyFace
		object.TextSize = 15
		object.TextColor3 = Theme.TextSoft
		object.TextXAlignment = Enum.TextXAlignment.Left
		object.Text = objectText
		object.LayoutOrder = 1
		object.Parent = words
	end
	local action = Instance.new("TextLabel")
	action.BackgroundTransparency = 1
	action.AutomaticSize = Enum.AutomaticSize.X
	action.Size = UDim2.fromOffset(0, 30)
	action.Font = Theme.Font
	action.TextSize = 26
	action.TextColor3 = Theme.Text
	action.TextXAlignment = Enum.TextXAlignment.Left
	action.Text = if actionText ~= "" then actionText else "Use"
	action.LayoutOrder = 2
	action.Parent = words

	-- Pop in.
	local scale = Instance.new("UIScale")
	scale.Scale = 0.5 * full
	scale.Parent = bubble
	TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()

	-- Holding: fill the badge, and squish the bubble a little.
	local conns: { RBXScriptConnection } = {}
	local fillTween: Tween? = nil
	table.insert(conns, prompt.PromptButtonHoldBegan:Connect(function()
		if prompt.HoldDuration > 0 then
			fill.Size = UDim2.fromScale(0, 0)
			fillTween = TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) })
			;(fillTween :: Tween):Play()
		end
		TweenService:Create(scale, TweenInfo.new(0.1), { Scale = 0.94 * full }):Play()
	end))
	table.insert(conns, prompt.PromptButtonHoldEnded:Connect(function()
		if fillTween then
			fillTween:Cancel()
			fillTween = nil
		end
		TweenService:Create(fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(0, 0) }):Play()
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	end))
	table.insert(conns, prompt.Triggered:Connect(function()
		scale.Scale = 1.12 * full
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
	end))

	-- Tapping (or clicking) the bubble uses the prompt, so phones don't need a key.
	local holding = false
	table.insert(conns, bubble.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if (t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1) and input.UserInputState ~= Enum.UserInputState.Change then
			holding = true
			prompt:InputHoldBegin()
		end
	end))
	local function release()
		if holding then
			holding = false
			prompt:InputHoldEnd()
		end
	end
	table.insert(conns, bubble.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
			release()
		end
	end))
	table.insert(conns, bubble.MouseLeave:Connect(release))

	board.Parent = if touch then touchDock() else player:WaitForChild("PlayerGui")

	prompt.PromptHidden:Wait()
	release()
	for _, c in conns do
		c:Disconnect()
	end
	TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0.3 * full }):Play()
	task.delay(0.16, function()
		board:Destroy()
	end)
end

function Prompts.Start()
	for _, d in Workspace:GetDescendants() do
		makeCustom(d)
	end
	Workspace.DescendantAdded:Connect(makeCustom)

	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
			return
		end
		show(prompt, inputType)
	end)
end

return Prompts
