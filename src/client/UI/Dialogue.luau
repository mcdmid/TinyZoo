--!strict
-- The zookeeper's speech box along the bottom of the screen. Text types itself out; click
-- the box (or Next) to finish the line or move on. It doesn't block the game, so you can
-- keep walking while she talks. When the last line is done the server is told.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local dialogueRemote = remotes:WaitForChild("Dialogue") :: RemoteEvent
local dialogueDone = remotes:WaitForChild("DialogueDone") :: RemoteEvent

local Dialogue = {}

local WIDTH, HEIGHT = 640, 150
local CHARS_PER_SECOND = 45

function Dialogue.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Dialogue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local box = Instance.new("TextButton")
	box.Name = "Box"
	box.AutoButtonColor = false
	box.Text = ""
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -24)
	box.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	box.BackgroundColor3 = Theme.Panel
	box.Parent = gui
	Theme.Round(box, 20)
	Theme.Stroke(box, 4)

	-- Shrink on small screens.
	local fit = Instance.new("UIScale")
	fit.Parent = box
	local camera = Workspace.CurrentCamera
	local function refit()
		fit.Scale = math.min(1, (camera.ViewportSize.X - 24) / WIDTH)
	end
	refit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)

	local nameTag = Instance.new("TextLabel")
	nameTag.Name = "Speaker"
	nameTag.AnchorPoint = Vector2.new(0, 0.5)
	nameTag.Position = UDim2.fromOffset(24, 0)
	nameTag.Size = UDim2.fromOffset(170, 36)
	nameTag.BackgroundColor3 = Theme.ButtonGreen
	nameTag.Font = Theme.Font
	nameTag.TextColor3 = Theme.Text
	nameTag.TextScaled = true
	nameTag.Parent = box
	Theme.Round(nameTag, 12)
	Theme.Stroke(nameTag, 3)
	local tagPad = Instance.new("UIPadding")
	tagPad.PaddingTop = UDim.new(0, 5)
	tagPad.PaddingBottom = UDim.new(0, 5)
	tagPad.Parent = nameTag

	local text = Instance.new("TextLabel")
	text.Name = "Line"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(26, 30)
	text.Size = UDim2.new(1, -52, 1, -78)
	text.Font = Theme.Font
	text.TextColor3 = Theme.Text
	text.TextSize = 24
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Parent = box

	local nextButton = Theme.Button(box, "Next", Theme.ButtonGreen, UDim2.fromOffset(120, 42), UDim2.new(1, -136, 1, -54))

	local id = ""
	local lines: { string } = {}
	local index = 0
	local typing = false
	local token = 0

	local function show(i: number)
		index = i
		token += 1
		local mine = token
		local line = lines[i]
		text.Text = line
		text.MaxVisibleGraphemes = 0
		nextButton.Text = if i < #lines then "Next" else "OK!"
		typing = true
		task.spawn(function()
			local total = utf8.len(line) or #line
			local shown = 0
			while shown < total and token == mine do
				shown += 1
				text.MaxVisibleGraphemes = shown
				task.wait(1 / CHARS_PER_SECOND)
			end
			if token == mine then
				text.MaxVisibleGraphemes = -1
				typing = false
			end
		end)
	end

	local function close()
		token += 1
		TweenService:Create(fit, TweenInfo.new(0.15), { Scale = fit.Scale * 0.8 }):Play()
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
			-- First click finishes the line.
			token += 1
			typing = false
			text.MaxVisibleGraphemes = -1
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
		TweenService:Create(fit, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = full }):Play()
		show(1)
	end)
end

return Dialogue
