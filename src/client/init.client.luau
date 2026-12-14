--!strict
-- Starts every client UI module.

local UI = script:WaitForChild("UI")

require(UI:WaitForChild("Hud")).Start()
require(UI:WaitForChild("DevPanel")).Start()
