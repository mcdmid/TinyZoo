--!strict
-- A small round settings button on the right edge (above Build, clear of the phone's jump
-- button). For now it holds the music switch; more settings can join it later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local SettingsButton = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Settings") :: RemoteEvent

local function open()
	local player = Players.LocalPlayer
	local popup = Popup.Open("SettingsMenu", 420, 260, { Title = "Settings", TitleColor = Theme.Sky })
	local panel = popup.Panel
	local label = Theme.Label(panel, "🎵  Music", UDim2.fromOffset(200, 40), UDim2.fromOffset(40, 60))
	label.TextXAlignment = Enum.TextXAlignment.Left
	local toggle = Theme.Button(panel, "", Theme.ButtonCream, UDim2.fromOffset(130, 56), UDim2.new(1, -170, 0, 52))
	local function paint()
		local on = player:GetAttribute("MusicOn") ~= false
		toggle.Text = if on then "On" else "Off"
		toggle.BackgroundColor3 = if on then Theme.Leaf else Theme.ButtonCream
	end
	paint()
	toggle.Activated:Connect(function()
		local on = player:GetAttribute("MusicOn") ~= false
		player:SetAttribute("MusicOn", not on) -- instant here; the server saves it
		remote:FireServer("Music", not on)
		paint()
	end)
	if #Config.Music.Day == 0 and #Config.Music.Night == 0 then
		local note = Theme.Body(panel, "Music is coming soon!", 15, UDim2.new(1, -80, 0, 22), UDim2.fromOffset(40, 130))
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
