--!strict
-- The daily gift (Cam, 16 Dec): once every UTC day the keeper has a present to open.
-- Cam (17 Dec): it's always 5 minutes of boosted luck on every spin (Data.LuckBoostUntil,
-- used by GachaService). Double income is now the VIP visitor's job (ShopService).
-- Opened with the 🎁 button (client UI/DailyGift) through the DailyGift remote.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

local DailyGiftService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")

local function today(): number
	return os.time() // 86400
end

-- Today's kind of gift. A seeded pick, so it's a surprise but the same all day.
function DailyGiftService.KindFor(day: number): string
	local rng = Random.new(day * 7919 + 17)
	return if rng:NextInteger(1, 2) == 1 then "Income" else "Luck"
end

-- Starts (or lengthens) the whole-zoo income boost.
function DailyGiftService.AddZooBoost(player: Player, minutes: number)
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	data.ZooBoostUntil = math.max(os.time(), data.ZooBoostUntil or 0) + minutes * 60
	PlayerData.Refresh(player)
end

local function open(player: Player): (boolean, any)
	local data = PlayerData.Get(player)
	if not data then
		return false, "Your zoo is still loading."
	end
	if player ~= PlotService.GetOwner() then
		return false, "Open your gift back in your own zoo!"
	end
	if data.GiftDay == today() then
		return false, "You've opened today's gift. Come back tomorrow!"
	end
	-- Cam (17 Dec): the gift is always a few minutes of boosted luck on every spin.
	local kind = "Luck"
	data.GiftDay = today()
	data.LuckBoostUntil = math.max(os.time(), data.LuckBoostUntil or 0) + Config.DailyGift.LuckMinutes * 60
	local gift: { [string]: any } = { Kind = kind, Minutes = Config.DailyGift.LuckMinutes }
	EconomyLog.Milestone(player, "DailyGift_" .. kind)
	PlayerData.Refresh(player)
	return true, gift
end

function DailyGiftService.Start()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "DailyGift"
	remote.OnServerInvoke = function(player: Player, action: unknown): (boolean, any)
		if action == "Open" then
			return open(player)
		elseif action == "Kind" then
			return true, "Luck"
		end
		return false, "Something went wrong."
	end
	remote.Parent = remotes
	-- A new day starts while you play: the gift comes back (the mirror sets GiftReady).
	task.spawn(function()
		local day = today()
		while true do
			task.wait(30)
			if today() ~= day then
				day = today()
				for _, player in game:GetService("Players"):GetPlayers() do
					PlayerData.Refresh(player)
				end
			end
		end
	end)
end

return DailyGiftService
