--!strict
-- A small round settings button on the right edge (above Build, clear of the phone's jump
-- button). Holds the music and sound effects volume sliders.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local SettingsButton = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings") :: RemoteEvent

local function open()
	local player = Players.LocalPlayer
	local popup = Popup.Open("SettingsMenu", 460, 300, { Title = "Settings", TitleColor = Theme.Sky })
	local panel = popup.Panel
	-- One row per slider: a label, a cosy track with a round knob, and the percentage. Dragging
	-- changes the attribute at once (so you hear it); the server saves it when you let go.
	local UserInputService = game:GetService("UserInputService")
	local function row(text: string, attribute: string, y: number)
		local label = Theme.Label(panel, text, UDim2.fromOffset(200, 40), UDim2.fromOffset(40, y))
		label.TextXAlignment = Enum.TextXAlignment.Left
		local pct = Theme.Body(panel, "", 18, UDim2.fromOffset(70, 40), UDim2.new(1, -110, 0, y))
		pct.TextXAlignment = Enum.TextXAlignment.Right
		local track = Instance.new("TextButton")
		track.Text = ""
		track.AutoButtonColor = false
		track.BackgroundColor3 = Theme.PanelDeep
		track.Position = UDim2.fromOffset(40, y + 52)
		track.Size = UDim2.new(1, -80, 0, 16)
		track.Parent = panel
		Theme.Round(track, 999)
		local fill = Instance.new("Frame")
		fill.BackgroundColor3 = Theme.Leaf
		fill.BorderSizePixel = 0
		fill.Size = UDim2.fromScale(0.5, 1)
		fill.Parent = track
		Theme.Round(fill, 999)
		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.Size = UDim2.fromOffset(36, 36)
		knob.Position = UDim2.fromScale(0.5, 0.5)
		knob.Parent = track
		Theme.Round(knob, 999)
		Theme.Stroke(knob, 3)
		local function value(): number
			local v = player:GetAttribute(attribute)
			return if type(v) == "number" then v else 1
		end
		local function paint()
			local v = value()
			fill.Size = UDim2.fromScale(v, 1)
			knob.Position = UDim2.fromScale(v, 0.5)
			pct.Text = if v <= 0 then "Off" else ("%d%%"):format(math.floor(v * 100 + 0.5))
		end
		paint()
		local dragging = false
		local function setFrom(x: number)
			local v = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			v = math.floor(v * 20 + 0.5) / 20 -- 5% steps
			player:SetAttribute(attribute, v)
			paint()
		end
		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				setFrom(input.Position.X)
			end
		end)
		local moved = UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				setFrom(input.Position.X)
			end
		end)
		local ended = UserInputService.InputEnded:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
				dragging = false
				remote:FireServer(attribute, value())
			end
		end)
		panel.Destroying:Connect(function()
			moved:Disconnect()
			ended:Disconnect()
		end)
	end
	row("🎵  Music", "MusicVol", 44)
	row("🔔  Sound effects", "SfxVol", 134)
	local Music = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Music"))
	if not Music.HasTracks() then
		local note = Theme.Body(panel, "Music is coming soon!", 15, UDim2.new(1, -80, 0, 22), UDim2.fromOffset(40, 228))
		note.TextXAlignment = Enum.TextXAlignment.Left
	end
end

function SettingsButton.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "SettingsButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 2
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Theme.IconButton(gui, "⚙", nil, Theme.ButtonCream, 56)
	-- Top right (Cam, 17 Dec), with Build just below. On touch it goes up into the top bar,
	-- with Build under it.
	HudLayout.HideWhileBuilding(gui)
	HudLayout.Watch(function()
		local touch = Theme.IsTouch()
		gui.ScreenInsets = if touch then Enum.ScreenInsets.TopbarSafeInsets else Enum.ScreenInsets.CoreUISafeInsets
		button.AnchorPoint = if touch then Vector2.new(1, 0.5) else Vector2.new(1, 0)
		button.Position = if touch then UDim2.new(1, -8, 0.5, 0) else UDim2.new(1, -24, 0, 16)
		button.Size = if touch then UDim2.fromOffset(HudLayout.CornerButton, HudLayout.CornerButton) else UDim2.fromOffset(56, 56)
	end)
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("SettingsMenu") then
			open()
		end
	end)
end

return SettingsButton
