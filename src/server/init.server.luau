--!strict
-- Starts every server service in order. One place runs two kinds of server (Cam, 16 Dec):
-- a player's ZOO, or ZOO ISLAND (the visiting hub). Reserved servers learn which from the
-- first player's teleport data; public servers are always zoos. In Studio, Config.Dev.HubInStudio
-- previews the island.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Services = script:WaitForChild("Services")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local function detectMode(): string
	if RunService:IsStudio() then
		return if Config.Dev.HubInStudio then "Hub" else "Zoo"
	end
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return "Zoo"
	end
	local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local ok, join = pcall(function()
		return first:GetJoinData()
	end)
	local data: any = if ok and type(join) == "table" then (join :: any).TeleportData else nil
	return if type(data) == "table" and data.Mode == "Hub" then "Hub" else "Zoo"
end

local mode = detectMode()
Workspace:SetAttribute("ServerMode", mode)

local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local VisitService = require(Services:WaitForChild("VisitService"))

if mode == "Hub" then
	local HubService = require(Services:WaitForChild("HubService"))
	PlayerData.Start()
	VisitService.Start("Hub")
	HubService.Start()
	AssetLibrary.ReportMissing()
	return
end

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
VisitService.Start("Zoo")
EconomyLog.SetSources(PlayerData.GetCoins, function(player: Player): number
	local data = PlayerData.Get(player)
	return if data then ZooRating.Compute(data) else 0
end)
EconomyLog.SetZooSize(function(player: Player)
	local data = PlayerData.Get(player)
	if not data then
		return {}
	end
	local pens, animals = 0, 0
	for _, plot in data.Plots do
		pens += 1
		animals += #plot.Animals
	end
	return {
		Pens = pens,
		Animals = animals,
		Zones = #data.UnlockedZones,
		Areas = #data.Areas,
		Amenities = #data.Amenities,
		Decor = #data.ZooDecor,
		Paths = #data.Paths,
		Stored = #data.Storage,
	}
end)
EconomyLog.Start()
AssetLibrary.ReportMissing()
