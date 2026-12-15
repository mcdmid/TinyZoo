--!strict
-- Handles the Studio-only test buttons. Does nothing in a live server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local AnimalShowcase = require(script.Parent:WaitForChild("AnimalShowcase"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local ZookeeperService = require(script.Parent:WaitForChild("ZookeeperService"))
local MapLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MapLayout"))

local DevTools = {}

local allowedCoins: { [number]: boolean } = {}
for _, amount in Config.Dev.CoinButtons do
	allowedCoins[amount] = true
end

function DevTools.Start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevAction") :: RemoteEvent
	if not RunService:IsStudio() then
		return
	end

	remote.OnServerEvent:Connect(function(player: Player, action: unknown, arg: unknown)
		if action == "AddCoins" and type(arg) == "number" and allowedCoins[arg] then
			PlayerData.AddCoins(player, arg, "DevButton")
		elseif action == "EconomyReport" then
			EconomyLog.Report(player)
		elseif action == "ResetData" then
			PlayerData.Reset(player)
			PlotService.Refresh(player)
			ZookeeperService.Reset(player)
			-- Back to the car park, as if joining for the first time.
			local character = player.Character
			if character then
				local spot = MapLayout.Spawn + Vector3.new(0, 4, 0)
				character:PivotTo(CFrame.lookAt(spot, spot + Vector3.new(0, 0, -1)))
			end
		elseif action == "Teleport" and (arg == "Showcase" or arg == "Zoo") then
			local character = player.Character
			if character then
				local spot = if arg == "Showcase" then AnimalShowcase.StartPosition() else MapLayout.Spawn + Vector3.new(0, 4, 0)
				-- Look along the showcase rows (+X), or into the zoo (-Z).
				local look = if arg == "Showcase" then Vector3.new(1, 0, 0) else Vector3.new(0, 0, -1)
				character:PivotTo(CFrame.lookAt(spot, spot + look))
			end
		end
	end)
end

return DevTools
