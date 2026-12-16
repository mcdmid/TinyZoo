--!strict
-- Starts every client UI module.

local UI = script:WaitForChild("UI")
local World = script:WaitForChild("World")

require(World:WaitForChild("DayNight")).Start()
require(World:WaitForChild("Music")).Start()

require(UI:WaitForChild("Hud")).Start()
require(UI:WaitForChild("Prompts")).Start()
require(UI:WaitForChild("DevPanel")).Start()
require(UI:WaitForChild("PopEffects")).Start()
require(UI:WaitForChild("PlotMenus")).Start()
require(UI:WaitForChild("ZooPlacer")).StartSync()
require(UI:WaitForChild("BuildButton")).Start()
require(UI:WaitForChild("SettingsButton")).Start()
require(UI:WaitForChild("VisitMenu")).Start()
require(UI:WaitForChild("Dialogue")).Start()
require(UI:WaitForChild("Guidance")).Start()
