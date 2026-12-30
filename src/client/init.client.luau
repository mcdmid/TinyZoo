--!strict
-- Starts every client UI module. On Zoo Island (the visiting hub) only the parts that make
-- sense there start: no building, plots or zookeeper.

local Workspace = game:GetService("Workspace")

-- Phones and tablets stay sideways, either way round (Cam, 22 Dec). StarterGui says so too in
-- the project file; this also covers a place that was published without that setting.
local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor

local UI = script:WaitForChild("UI")
local World = script:WaitForChild("World")

while Workspace:GetAttribute("ServerMode") == nil do
	Workspace:GetAttributeChangedSignal("ServerMode"):Wait()
end
local hub = Workspace:GetAttribute("ServerMode") == "Hub"

require(World:WaitForChild("Preload")).Start()
require(World:WaitForChild("DayNight")).Start()
require(World:WaitForChild("Music")).Start()
require(World:WaitForChild("Horizon")).Start(hub)
require(World:WaitForChild("Playthings")).Start()
require(World:WaitForChild("Detail")).Start(hub)

require(UI:WaitForChild("Hud")).Start()
require(UI:WaitForChild("Prompts")).Start()
require(UI:WaitForChild("SettingsButton")).Start()
require(UI:WaitForChild("TravelMenu")).Start()
require(UI:WaitForChild("Passport")).Start()

-- Studio only: films the store page video or the TikTok footage (shared/StoreVideo); does nothing otherwise.
local StoreVideo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreVideo")) :: any
if StoreVideo.TikTok() then
	require(World:WaitForChild("FilmTikTok")).Start()
else
	require(World:WaitForChild("Film")).Start(hub)
end

if hub then
	require(World:WaitForChild("Billboards")).Start()
	-- Server messages (e.g. "that zoo is closed") show as toasts.
	local Popup = require(UI:WaitForChild("Popup"))
	local remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
	local notice = remotes:WaitForChild("Notice") :: RemoteEvent
	notice.OnClientEvent:Connect(function(text: string)
		Popup.Toast(text)
	end)
	return
end

require(World:WaitForChild("SmoothMoves")).Start()
require(World:WaitForChild("ChristmasHats")).Start() -- does nothing once Config.Christmas is over
require(UI:WaitForChild("DevPanel")).Start()
require(UI:WaitForChild("DailyGift")).Start()
require(UI:WaitForChild("Shop")).Start()
require(UI:WaitForChild("Book")).Start()
require(UI:WaitForChild("PopEffects")).Start()
require(UI:WaitForChild("PlotMenus")).Start()
require(UI:WaitForChild("ZooPlacer")).StartSync()
require(UI:WaitForChild("BuildButton")).Start()
require(UI:WaitForChild("PreviewWarm")).Start()
require(UI:WaitForChild("Dialogue")).Start()
require(UI:WaitForChild("Guidance")).Start()
