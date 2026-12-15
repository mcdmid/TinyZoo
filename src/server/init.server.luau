--!strict
-- Starts every server service in order.

local Services = script:WaitForChild("Services")

local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local DevTools = require(Services:WaitForChild("DevTools"))
local MapBuilder = require(Services:WaitForChild("MapBuilder"))
local AnimalService = require(Services:WaitForChild("AnimalService"))
local VisitorService = require(Services:WaitForChild("VisitorService"))
local PlotService = require(Services:WaitForChild("PlotService"))
local GachaService = require(Services:WaitForChild("GachaService"))
local AnimalShowcase = require(Services:WaitForChild("AnimalShowcase"))

MapBuilder.Start()
PlayerData.Start()
DevTools.Start()
AnimalService.Start()
PlotService.Start()
GachaService.Start()
VisitorService.Start()
AnimalShowcase.Start()
AssetLibrary.ReportMissing()
