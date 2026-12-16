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
local LandService = require(Services:WaitForChild("LandService"))
local AmenityService = require(Services:WaitForChild("AmenityService"))
local ZooBuildService = require(Services:WaitForChild("ZooBuildService"))
local GachaService = require(Services:WaitForChild("GachaService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local ZookeeperService = require(Services:WaitForChild("ZookeeperService"))
local TicketOfficeService = require(Services:WaitForChild("TicketOfficeService"))
local AnimalShowcase = require(Services:WaitForChild("AnimalShowcase"))
local EconomyLog = require(Services:WaitForChild("EconomyLog"))
local ZooRating = require(Services:WaitForChild("ZooRating"))
local VisitService = require(Services:WaitForChild("VisitService"))

MapBuilder.Start()
PlayerData.Start()
DevTools.Start()
AnimalService.Start()
LandService.Start() -- before PlotService: it lays the bought land the plots sit on
AmenityService.Start() -- before PlotService too
ZooBuildService.Start() -- and this (zoo decor)
PlotService.Start()
GachaService.Start()
UpgradeService.Start()
ZookeeperService.Start()
TicketOfficeService.Start()
VisitorService.Start()
AnimalShowcase.Start()
VisitService.Start()
EconomyLog.SetSources(PlayerData.GetCoins, function(player: Player): number
	local data = PlayerData.Get(player)
	return if data then ZooRating.Compute(data) else 0
end)
EconomyLog.Start()
AssetLibrary.ReportMissing()
