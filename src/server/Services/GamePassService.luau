--!strict
-- Robux game passes (Config.GamePasses). Ownership shows as a player attribute, e.g.
-- "Pass_AutoRoll" = true. The client prompts the purchase (MarketplaceService); when it
-- goes through, the attribute flips at once. In Studio, Config.Dev.AutoRollInStudio
-- treats the Auto-roll pass as owned so it can be tested without a real pass.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local GamePassService = {}

local function check(player: Player)
	for name, pass in Config.GamePasses :: { [string]: { Id: number, Price: number } } do
		local owned = false
		if name == "AutoRoll" and RunService:IsStudio() and Config.Dev.AutoRollInStudio then
			owned = true
		elseif pass.Id ~= 0 then
			local ok, result = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
			end)
			owned = ok and result == true
		end
		player:SetAttribute("Pass_" .. name, owned)
	end
end

function GamePassService.Owns(player: Player, name: string): boolean
	return player:GetAttribute("Pass_" .. name) == true
end

function GamePassService.Start()
	Players.PlayerAdded:Connect(check)
	for _, player in Players:GetPlayers() do
		task.spawn(check, player)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, bought: boolean)
		if not bought then
			return
		end
		for name, pass in Config.GamePasses :: { [string]: { Id: number, Price: number } } do
			if pass.Id == passId then
				player:SetAttribute("Pass_" .. name, true)
			end
		end
	end)
end

return GamePassService
