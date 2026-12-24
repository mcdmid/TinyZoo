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
local StoreVideo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoreVideo"))

-- Returns the server's mode, and on a TOUR (an offline keeper's zoo) whose zoo it shows.
local function detectMode(): (string, number?)
	if RunService:IsStudio() then
		if StoreVideo.On() then
			return if StoreVideo.Mode() == "Island" then "Hub" else "Zoo", nil
		end
		if Config.Dev.HubInStudio then
			return "Hub", nil
		end
		if Config.Dev.TourInStudio then
			-- Tour your own saved zoo, as a guest would see it while you're away.
			local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
			return "Zoo", first.UserId
		end
		return "Zoo", nil
	end
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return "Zoo", nil
	end
	local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	local ok, join = pcall(function()
		return first:GetJoinData()
	end)
	local data: any = if ok and type(join) == "table" then (join :: any).TeleportData else nil
	if type(data) == "table" and data.Mode == "Hub" then
		return "Hub", nil
	end
	local tour = if type(data) == "table" then tonumber(data.Tour) else nil
	return "Zoo", tour
end

local mode, tour = detectMode()
Workspace:SetAttribute("ServerMode", mode)

local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local VisitService = require(Services:WaitForChild("VisitService"))

if mode == "Hub" then
	local HubService = require(Services:WaitForChild("HubService"))
	PlayerData.Start()
	VisitService.Start("Hub")
	require(Services:WaitForChild("PassportService")).Start("Hub")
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
local OfflineEarnings = require(Services:WaitForChild("OfflineEarnings"))
local ZooRating = require(Services:WaitForChild("ZooRating"))

if tour then
	-- Before PlotService starts, so no guest claims the zoo.
	PlotService.SetTour(tour)
	VisitService.SetTour(tour)
end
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
OfflineEarnings.Start()
AnimalShowcase.Start()
VisitService.Start("Zoo")
require(Services:WaitForChild("DailyGiftService")).Start()
require(Services:WaitForChild("PassportService")).Start("Zoo")
require(Services:WaitForChild("GamePassService")).Start()
require(Services:WaitForChild("ShopService")).Start()
require(Services:WaitForChild("BookService")).Start()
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
