--!strict
-- Starts every client UI module.

local UI = script:WaitForChild("UI")

require(UI:WaitForChild("Hud")).Start()
require(UI:WaitForChild("Prompts")).Start()
require(UI:WaitForChild("DevPanel")).Start()
require(UI:WaitForChild("PopEffects")).Start()
require(UI:WaitForChild("PlotMenus")).Start()
require(UI:WaitForChild("BuildButton")).Start()
require(UI:WaitForChild("Dialogue")).Start()
require(UI:WaitForChild("Guidance")).Start()
