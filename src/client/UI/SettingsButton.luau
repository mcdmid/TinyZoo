--!strict
-- A small round settings button on the right edge (above Build, clear of the phone's jump
-- button). Holds the music and sound effects switches.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local SettingsButton = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings") :: RemoteEvent

local function open()
	local player = Players.LocalPlayer
	local popup = Popup.Open("SettingsMenu", 420, 300, { Title = "Settings", TitleColor = Theme.Sky })
	local panel = popup.Panel
	-- One row per switch: a label and an On/Off pill. The attribute changes at once here; the
	-- server saves it.
	local function row(text: string, attribute: string, key: string, y: number)
		local label = Theme.Label(panel, text, UDim2.fromOffset(220, 40), UDim2.fromOffset(40, y + 8))
		label.TextXAlignment = Enum.TextXAlignment.Left
		local toggle = Theme.Button(panel, "", Theme.ButtonCream, UDim2.fromOffset(130, 56), UDim2.new(1, -170, 0, y))
		local function paint()
			local on = player:GetAttribute(attribute) ~= false
			toggle.Text = if on then "On" else "Off"
			toggle.BackgroundColor3 = if on then Theme.Leaf else Theme.ButtonCream
		end
		paint()
		toggle.Activated:Connect(function()
			local on = player:GetAttribute(attribute) ~= false
			player:SetAttribute(attribute, not on)
			remote:FireServer(key, not on)
			paint()
		end)
	end
	row("🎵  Music", "MusicOn", "Music", 52)
	row("🔔  Sound effects", "SfxOn", "Sfx", 120)
	local Music = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("Music"))
	if not Music.HasTracks() then
		local note = Theme.Body(panel, "Music is coming soon!", 15, UDim2.new(1, -80, 0, 22), UDim2.fromOffset(40, 190))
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
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -34, 0.24, 0)
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("SettingsMenu") then
			open()
		end
	end)
end

return SettingsButton
