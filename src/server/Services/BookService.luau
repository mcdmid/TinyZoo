--!strict
-- The collection book (Cam's plan): a page per zone showing every animal the player has ever
-- got. Finding all 10 in a zone gives a one-off coin reward, claimed from the book.
-- PlayerData keeps the list (Data.Found, filled from old saves) and GachaService adds to it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

local BookService = {}

function BookService.Reward(zone: string): number
	return Economy.Nice(Economy.SpinCost(zone) * Config.Book.RewardSpins)
end

local function onInvoke(player: Player, action: unknown, zone: unknown): (boolean, any)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Your zoo is still loading."
	end
	if action == "Get" then
		return true, { Found = data.Found, Rewarded = data.BookRewards }
	elseif action == "Claim" and type(zone) == "string" then
		local done = PlayerData.BookZones(data)
		if done[zone] ~= true then
			return false, if done[zone] == false then "Already claimed!" else "Find every animal in this zone first."
		end
		table.insert(data.BookRewards, zone)
		local amount = BookService.Reward(zone)
		PlayerData.AddCoins(player, amount, "BookReward")
		EconomyLog.Milestone(player, "BookZone_" .. zone)
		PlayerData.Refresh(player)
		return true, amount
	end
	return false, "Something went wrong."
end

function BookService.Start()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "Book"
	remote.OnServerInvoke = onInvoke
	remote.Parent = ReplicatedStorage:WaitForChild("Remotes")
end

return BookService
