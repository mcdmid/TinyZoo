--!strict
-- Starts every server service in order.

local Services = script:WaitForChild("Services")

local PlayerData = require(Services:WaitForChild("PlayerData"))
local DevTools = require(Services:WaitForChild("DevTools"))
local MapBuilder = require(Services:WaitForChild("MapBuilder"))

MapBuilder.Start()
PlayerData.Start()
DevTools.Start()
