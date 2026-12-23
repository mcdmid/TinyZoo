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
		elseif action == "GiftAgain" then
			-- Today's gift can be opened again; flips the kind too, to try both.
			local data = PlayerData.Get(player)
			if data then
				data.GiftDay = 0
				PlayerData.Refresh(player)
			end
		elseif action == "SummonVip" then
			-- What a VIP purchase does once paid: a random VIP and x2 coins for Config.Vip.Minutes.
			local ShopService = require(script.Parent:WaitForChild("ShopService")) :: any
			ShopService.GrantVip(player)
		elseif action == "EndVip" then
			-- Sends the VIP home (and ends their x2), so the next summon can bring someone else.
			local data = PlayerData.Get(player)
			if data then
				local now = os.time()
				if (data.VipUntil or 0) > now then
					data.ZooBoostUntil = math.min(data.ZooBoostUntil or 0, now)
				end
				data.VipUntil = math.min(data.VipUntil or 0, now)
				data.VipLeft = 0
				PlayerData.Refresh(player)
			end
		elseif action == "TestAway" then
			-- As if they'd just come back after a long time away (Nikki's greeting and the coins).
			local OfflineEarnings = require(script.Parent:WaitForChild("OfflineEarnings")) :: any
			OfflineEarnings.TestAway(player)
		elseif action == "TestStamp" then
			-- A pretend zoo visit, to see the passport fill up (and its presents).
			local PassportService = require(script.Parent:WaitForChild("PassportService")) :: any
			PassportService.Stamp(player, -math.random(1, 1e6), ("Test Zoo %d"):format(math.random(1, 99)))
		elseif action == "BookPage" then
			-- Finds the next zone's animals in the collection book (to test a page reward).
			local AnimalCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimalCatalog")) :: any
			local data = PlayerData.Get(player)
			if data then
				for _, entry in AnimalCatalog do
					if not table.find(data.Found, entry.Id) then
						local zone = entry.Zone
						for _, e in AnimalCatalog do
							if e.Zone == zone then
								PlayerData.MarkFound(player, e.Id)
							end
						end
						break
					end
				end
			end
		elseif action == "WipeSave" then
			-- A full fresh start: blank save written now, then the player is removed so every
			-- service rebuilds from scratch on the next Play (enclosures, land, Nikki, tutorial).
			local saved = PlayerData.Wipe(player)
			player:Kick(if saved
				then "Save wiped. Press Stop, then Play to start a brand-new zoo."
				else "Save wiped for this test only (saving is off in Studio). Press Stop, then Play.")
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
