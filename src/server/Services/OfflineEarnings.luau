--!strict
-- Offline earnings (Cam, 22 Dec): while the keeper is away, their zoo makes a share of its
-- usual coins for a few hours (Config.OfflineEarnings), and Nikki tells them the total when
-- they come back. "Away" is any time their own zoo isn't open: out of the game, on Zoo Island
-- or visiting someone else.
--
-- While they play, VisitorService reports every coin visitors pay (Record, before any boosts)
-- and each minute goes into a running average, Data.IncomeRate. Data.LastInZoo is kept up to
-- date all the time they're here, so whichever save turns out to be the last one is right.
-- The coins and LastInZoo change together, so the same time away is never paid twice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Story = require(Shared:WaitForChild("Story"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local ZookeeperService = require(script.Parent:WaitForChild("ZookeeperService"))

local OfflineEarnings = {}

local cfg = Config.OfflineEarnings

local current: Player? = nil -- the keeper whose visit is being measured
local minutes = 0 -- minutes measured this visit
local minuteStart = 0
local earned = 0 -- coins from visitors this minute, without boosts

-- Coins for this long away (seconds), at this many coins a minute.
function OfflineEarnings.Pay(rate: number, away: number): number
	if away < cfg.MinMinutes * 60 then
		return 0
	end
	return math.floor(rate * cfg.Share * math.min(away / 60, cfg.MaxHours * 60))
end

local function commas(n: number): string
	local s = ("%d"):format(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (s:gsub("^,", ""))
end

-- "25 minutes", "1 hour", "3 hours and 20 minutes".
local function duration(seconds: number): string
	local total = math.floor(seconds / 60)
	local h, m = total // 60, total % 60
	local hours = ("%d hour%s"):format(h, if h == 1 then "" else "s")
	local mins = ("%d minute%s"):format(m, if m == 1 then "" else "s")
	if h == 0 then
		return mins
	end
	return if m == 0 then hours else hours .. " and " .. mins
end

-- Pays for the time since they were last in their zoo. Returns the coins paid.
local function settle(player: Player, data: PlayerData.Data): number
	local now = os.time()
	local away = if data.LastInZoo > 0 then now - data.LastInZoo else 0
	data.LastInZoo = now
	local coins = if data.TicketOffice then OfflineEarnings.Pay(data.IncomeRate, away) else 0
	if coins < 1 then
		return 0
	end
	PlayerData.AddCoins(player, coins, "Offline")

	local most = cfg.MaxHours * 3600
	local lines = table.clone(Story.WelcomeBack)
	lines[1] = lines[1]:format("%s", commas(coins)) -- Say fills in their name
	lines[2] = lines[2]:format(duration(math.min(away, most)))
	if away > most then
		table.insert(lines, Story.WelcomeBackFull:format(duration(most)))
	end
	ZookeeperService.WelcomeBack(player, lines)
	return coins
end

-- Adds a finished minute to the running average.
local function sample(data: PlayerData.Data, income: number)
	minutes += 1
	if minutes <= cfg.WarmUpMinutes and income < data.IncomeRate then
		return -- the zoo is still filling up
	end
	data.IncomeSamples = math.min(data.IncomeSamples + 1, cfg.AverageMinutes)
	data.IncomeRate += (income - data.IncomeRate) / data.IncomeSamples
end

-- A visitor paid this much, before any boosts (VisitorService).
function OfflineEarnings.Record(amount: number)
	earned += amount
end

-- Studio only (Dev panel): as if they'd just come back after five hours away.
function OfflineEarnings.TestAway(player: Player)
	local data = PlayerData.Get(player)
	if not data or player ~= current then
		return
	end
	data.LastInZoo = os.time() - 5 * 3600
	if settle(player, data) == 0 then
		PlotService.Notify(player, "Nothing earned yet: let visitors pay for a minute first.")
	end
end

local function step()
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
	if not (owner and data) then
		current = nil
		return
	end
	if owner ~= current then
		current = owner
		minutes, earned, minuteStart = 0, 0, os.clock()
		settle(owner, data)
		return
	end
	data.LastInZoo = os.time()
	if not data.TicketOffice then
		-- No visitors yet: start measuring once the gates open.
		minutes, earned, minuteStart = 0, 0, os.clock()
		return
	end
	local passed = os.clock() - minuteStart
	if passed >= 60 then
		sample(data, earned * 60 / passed)
		earned, minuteStart = 0, os.clock()
	end
end

function OfflineEarnings.Start()
	task.spawn(function()
		while true do
			step()
			task.wait(1)
		end
	end)
end

return OfflineEarnings
