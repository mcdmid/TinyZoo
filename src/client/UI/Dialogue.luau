--!strict
-- The zookeeper's speech bubble along the bottom of the screen. A tilted name tag sits on
-- its edge and the words type themselves out. Tap anywhere on the bubble (or the bouncing
-- arrow, or press Enter) to finish the line or move on. It doesn't block the game, so you
-- can keep walking while she talks. On phones it leaves the thumbstick and jump button
-- clear. When the last line is done the server is told.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Sounds = require(script.Parent:WaitForChild("Sounds"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local dialogueRemote = remotes:WaitForChild("Dialogue") :: RemoteEvent
local dialogueDone = remotes:WaitForChild("DialogueDone") :: RemoteEvent

local Dialogue = {}

local MAX_WIDTH, HEIGHT = 680, 160
local TOUCH_SIDES = 170 -- room kept clear on each side for the thumbstick and jump button
local CHARS_PER_SECOND = 45
local SYLLABLE = 0.13 -- seconds between the syllables she mumbles while the words appear

function Dialogue.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Dialogue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Enabled = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local box = Instance.new("TextButton")
	box.Name = "Box"
	box.AutoButtonColor = false
	box.Text = ""
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -18)
	box.Size = UDim2.fromOffset(MAX_WIDTH, HEIGHT)
	box.BackgroundColor3 = Theme.Panel
	box.Parent = gui
	Theme.Round(box, 40)
	Theme.Stroke(box, 4)
	Theme.SoftFill(box, 0.03)

	local fit = Instance.new("UIScale")
	fit.Parent = box

	-- Width follows the screen: as wide as fits, but never under the phone controls.
	local camera = Workspace.CurrentCamera
	local function refit()
		local view = camera.ViewportSize
		local sides = if Theme.IsTouch() then TOUCH_SIDES else 24
		local width = math.clamp(view.X - sides * 2, 380, MAX_WIDTH)
		box.Size = UDim2.fromOffset(width, HEIGHT)
		fit.Scale = math.min(1, (view.X - 16) / width, (view.Y * 0.42) / HEIGHT)
	end
	refit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)
	Theme.OnInputChanged(refit)

	local nameTag = Theme.TitleTag(box, "", Theme.Leaf)
	nameTag.Name = "Speaker"
	nameTag.Position = UDim2.fromOffset(34, 0)
	nameTag.TextSize = 24
	nameTag.Size = UDim2.fromOffset(0, 40)

	local text = Instance.new("TextLabel")
	text.Name = "Line"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(34, 30)
	text.Size = UDim2.new(1, -110, 1, -46)
	text.FontFace = Theme.BodyFace
	text.TextColor3 = Theme.Text
	text.TextScaled = true
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Parent = box
	Theme.MaxText(text, 25, 15)

	-- A round "next" arrow that bobs once the line has finished typing.
	local nextButton = Theme.Button(box, "", Theme.Sun, UDim2.fromOffset(Theme.TouchSize, Theme.TouchSize), UDim2.new(1, -72, 1, -70))
	nextButton.Name = "Next"
	Theme.Pad(nextButton, 10, 8, 14, 8)
	local bob = 0
	RunService.RenderStepped:Connect(function(dt)
		if gui.Enabled then
			bob += dt
			nextButton.Position = UDim2.new(1, -72, 1, -70 + math.sin(bob * 6) * 3)
		end
	end)

	local id = ""
	local lines: { string } = {}
	local index = 0
	local typing = false
	local token = 0

	local arrow = Theme.DownArrow(nextButton, 26, Theme.Text)
	local function setArrow()
		local more = not typing and index < #lines
		nextButton.Text = if typing then "…" elseif more then "" else "✓"
		arrow.Visible = more
		nextButton.BackgroundColor3 = if index < #lines or typing then Theme.Sun else Theme.Leaf
	end

	local function show(i: number)
		index = i
		token += 1
		local mine = token
		local line = lines[i]
		text.Text = line
		text.MaxVisibleGraphemes = 0
		typing = true
		setArrow()
		local breath = false -- a sentence has just ended
		-- She mumbles along until the line is finished or skipped, pausing between sentences.
		task.spawn(function()
			while token == mine and typing and gui.Enabled do
				if breath then
					breath = false
				elseif Players.LocalPlayer:GetAttribute("UiHidden") ~= true then
					Sounds.Mumble()
				end
				task.wait(SYLLABLE * (0.9 + math.random() * 0.2))
			end
		end)
		task.spawn(function()
			local total = utf8.len(line) or #line
			local shown = 0
			while shown < total and token == mine do
				shown += 1
				text.MaxVisibleGraphemes = shown
				if string.find(string.sub(line, shown, shown + 1), "^[%.!%?] ") then
					breath = true
				end
				task.wait(1 / CHARS_PER_SECOND)
			end
			if token == mine then
				text.MaxVisibleGraphemes = -1
				typing = false
				setArrow()
			end
		end)
	end

	local function close()
		token += 1
		local shrink = fit.Scale * 0.8
		TweenService:Create(fit, TweenInfo.new(0.15), { Scale = shrink }):Play()
		task.delay(0.15, function()
			gui.Enabled = false
			refit()
		end)
		dialogueDone:FireServer(id)
	end

	local function advance()
		if not gui.Enabled then
			return
		end
		if typing then
			-- First tap finishes the line.
			token += 1
			typing = false
			text.MaxVisibleGraphemes = -1
			setArrow()
		elseif index < #lines then
			show(index + 1)
		else
			close()
		end
	end

	box.Activated:Connect(advance)
	nextButton.Activated:Connect(advance)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and gui.Enabled and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonA) then
			advance()
		end
	end)

	dialogueRemote.OnClientEvent:Connect(function(newId: string, speaker: string, newLines: { string })
		if #newLines == 0 then
			return
		end
		id, lines = newId, newLines
		nameTag.Text = speaker
		gui.Enabled = true
		refit()
		local full = fit.Scale
		fit.Scale = full * 0.7
		TweenService:Create(fit, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
		show(1)
	end)
end

return Dialogue
