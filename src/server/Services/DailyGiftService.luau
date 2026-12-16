--!strict
-- The daily gift (Cam, 16 Dec): once every UTC day the keeper has a present to open. Which
-- present changes from day to day (the same for everyone that day):
--   "Income": the whole zoo earns x2 for 5 minutes (Data.ZooBoostUntil, UpgradeService.ZooBoostFor)
--   "Luck": the next 5 spins in one of your enclosures, picked at random, get extra luck
--           levels (Data.LuckyRolls, used by GachaService)
-- Opened with the 🎁 button (client UI/DailyGift) through the DailyGift remote.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

local DailyGiftService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local studioOpens = 0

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
	local kind = DailyGiftService.KindFor(today())
	if game:GetService("RunService"):IsStudio() then
		-- Studio: take turns, so the Dev panel's "Gift again" shows both gifts.
		studioOpens += 1
		kind = if studioOpens % 2 == 1 then "Luck" else "Income"
	end
	-- Lucky rolls need an enclosure to roll in; without one, it's the income boost.
	local plots: { string } = {}
	for key, saved in data.Plots do
		if PenCatalog.ById[saved.Pen] then
			table.insert(plots, key)
		end
	end
	table.sort(plots)
	if #plots == 0 then
		kind = "Income"
	end
	data.GiftDay = today()
	local gift: { [string]: any } = { Kind = kind }
	if kind == "Income" then
		gift.Minutes = Config.DailyGift.IncomeMinutes
		gift.Multiplier = Config.DailyGift.IncomeMultiplier
		DailyGiftService.AddZooBoost(player, Config.DailyGift.IncomeMinutes)
	else
		local key = plots[math.random(1, #plots)]
		local pen = PenCatalog.ById[data.Plots[key].Pen]
		data.LuckyRolls = { Plot = key, Left = Config.DailyGift.LuckyRolls }
		gift.Rolls = Config.DailyGift.LuckyRolls
		gift.Plot = tonumber(key)
		gift.Pen = pen.Name
	end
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
			return true, DailyGiftService.KindFor(today())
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
