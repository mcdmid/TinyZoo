--!strict
-- Handles the Studio-only test buttons. Does nothing in a live server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))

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
			PlayerData.AddCoins(player, arg)
		elseif action == "ResetData" then
			PlayerData.Reset(player)
		end
	end)
end

return DevTools
