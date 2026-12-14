--!strict
-- Starts every server service in order.

local Services = script:WaitForChild("Services")

local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local DevTools = require(Services:WaitForChild("DevTools"))
local MapBuilder = require(Services:WaitForChild("MapBuilder"))
local AnimalService = require(Services:WaitForChild("AnimalService"))
local VisitorService = require(Services:WaitForChild("VisitorService"))
local AnimalShowcase = require(Services:WaitForChild("AnimalShowcase"))

MapBuilder.Start()
PlayerData.Start()
DevTools.Start()
AnimalService.Start()
VisitorService.Start()
AnimalShowcase.Start()
AssetLibrary.ReportMissing()
