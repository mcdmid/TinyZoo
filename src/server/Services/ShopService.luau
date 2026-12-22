--!strict
-- The Robux shop (Cam, 17 Dec), opened with the 🛍 Shop button (client UI/Shop):
--   Starter pack (game pass, once): a free Garden enclosure with 4 animals already inside.
--     Owning the pass gives Data.StarterPack = 1 once (Data.StarterClaimed); PlotService
--     uses it up when the player places a Garden enclosure from the Build menu.
--   VIP visitor (developer product, any number of times): Config.Vip.Minutes of double
--     income for the whole zoo, added to any double income already running, and a sparkly
--     VIP visitor tours the zoo meanwhile (Data.VipUntil, VisitorService).
--   Auto-roll (game pass): see GamePassService and GachaMenu.
-- Studio can't sell anything, so there the shop's buttons hand the item over for free
-- ("StudioBuy" on the Shop remote) to test it.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local GamePassService = require(script.Parent:WaitForChild("GamePassService"))

local ShopService = {}

local MAX_RECEIPTS = 30

-- The starter pack becomes an enclosure to place, once ever per player.
local function claimStarter(player: Player)
	local data = PlayerData.Get(player)
	if not data or not PlayerData.IsLoaded(player) or data.StarterClaimed then
		return
	end
	data.StarterClaimed = true
	data.StarterPack += 1
	PlayerData.Refresh(player)
	PlayerData.SaveNow(player)
end

local function grantVip(player: Player): boolean
	local data = PlayerData.Get(player)
	if not data or not PlayerData.IsLoaded(player) then
		return false
	end
	local now = os.time()
	-- Adds to whatever double income is running (daily gift, passport or an earlier VIP).
	local running = math.max(now, data.ZooBoostUntil or 0, data.VipUntil or 0)
	data.VipUntil = running + Config.Vip.Minutes * 60
	data.ZooBoostUntil = data.VipUntil
	PlayerData.Refresh(player)
	return true
end

-- Studio only (Dev panel): exactly what a VIP purchase grants once it's paid for.
function ShopService.GrantVip(player: Player): boolean
	return grantVip(player)
end

local function processReceipt(info: { PlayerId: number, ProductId: number, PurchaseId: string }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local data = if player then PlayerData.Get(player) else nil
	if not player or not data or not PlayerData.IsLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox tries again later
	end
	-- Already granted (an earlier try whose save didn't land): grant only once it's saved.
	if table.find(data.Receipts, info.PurchaseId) then
		return if PlayerData.SaveNow(player) then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if info.ProductId ~= Config.Vip.ProductId or not grantVip(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	table.insert(data.Receipts, info.PurchaseId)
	while #data.Receipts > MAX_RECEIPTS do
		table.remove(data.Receipts, 1)
	end
	-- Only tell Roblox it's done once the save holding it is stored. If this server crashes
	-- first, Roblox asks again later and the purchase is granted from the last good save.
	if not PlayerData.SaveNow(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ShopService.Start()
	MarketplaceService.ProcessReceipt = processReceipt :: any

	local remote = Instance.new("RemoteFunction")
	remote.Name = "Shop"
	remote.OnServerInvoke = function(player: Player, action: unknown, item: unknown): (boolean, string?)
		if action ~= "StudioBuy" or not RunService:IsStudio() then
			return false, "Something went wrong."
		end
		if item == "StarterPack" then
			local data = PlayerData.Get(player)
			if data and data.StarterClaimed then
				data.StarterClaimed = false -- Studio: buy it again as often as you like
			end
			player:SetAttribute("Pass_StarterPack", true)
			claimStarter(player)
			return true, "Starter pack (free in Studio)"
		elseif item == "Vip" then
			return grantVip(player), "VIP visitor (free in Studio)"
		elseif item == "AutoRoll" then
			player:SetAttribute("Pass_AutoRoll", true)
			return true, "Auto-roll (free in Studio)"
		end
		for _, pack in Config.DecorPacks do
			if item == pack.Key then
				player:SetAttribute("Pass_" .. pack.Key, true)
				return true, pack.Name .. " decor pack (free in Studio)"
			end
		end
		return false, "Something went wrong."
	end
	remote.Parent = ReplicatedStorage:WaitForChild("Remotes")

	-- Starter pack owners get their enclosure once their save has loaded (checked every few
	-- seconds, so a purchase made right now is picked up too).
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				if GamePassService.Owns(player, "StarterPack") then
					claimStarter(player)
				end
			end
			task.wait(3)
		end
	end)
end

return ShopService
