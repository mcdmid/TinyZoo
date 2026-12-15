--!strict
-- Economy log for tuning progression, prices, coin earning and visitor numbers.
-- Every coin in and out is recorded with a reason, plus milestones (first time each thing
-- happens) and a sample of coins / rating / visitors every minute. It prints:
-- * a one-line summary to Output every Config.EconomyLog.SummarySeconds ("[EconLog] ..."),
-- * a full JSON report when the Dev panel's "Economy report" is pressed or the session ends
--   ("[EconLog:REPORT] {...}"). Copy that line from Output and send it over to analyse.
-- Studio only by default (Config.EconomyLog.Enabled).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EconomyLog = {}

type Session = {
	Started: number,
	Earned: { [string]: number },
	Spent: { [string]: number },
	Counts: { [string]: number },
	Milestones: { { Event: string, AtSeconds: number, Coins: number } },
	Seen: { [string]: boolean },
	Samples: { { T: number, Coins: number, Rating: number, Visitors: number } },
}

local sessions: { [Player]: Session } = {}
local visitorsNow = 0
local getCoins: ((Player) -> number)? = nil
local getRating: ((Player) -> number)? = nil

local function enabled(): boolean
	return Config.EconomyLog.Enabled and (RunService:IsStudio() or Config.EconomyLog.InLiveGames)
end

local function session(player: Player): Session
	local s = sessions[player]
	if not s then
		s = {
			Started = os.clock(),
			Earned = {},
			Spent = {},
			Counts = {},
			Milestones = {},
			Seen = {},
			Samples = {},
		}
		sessions[player] = s
	end
	return s
end

local function elapsed(s: Session): number
	return math.floor((os.clock() - s.Started) * 10) / 10
end

local function coins(player: Player): number
	local fn = getCoins
	return if fn then fn(player) else 0
end

local function rating(player: Player): number
	local fn = getRating
	return if fn then fn(player) else 0
end

-- Hooks so this module doesn't require the services that call it.
function EconomyLog.SetSources(coinsFn: (Player) -> number, ratingFn: (Player) -> number)
	getCoins, getRating = coinsFn, ratingFn
end

-- The first time something happens (first enclosure, first Rare, ticket office...).
function EconomyLog.Milestone(player: Player, event: string)
	if not enabled() then
		return
	end
	local s = session(player)
	if s.Seen[event] then
		return
	end
	s.Seen[event] = true
	table.insert(s.Milestones, { Event = event, AtSeconds = elapsed(s), Coins = coins(player) })
	print(("[EconLog] %6.1fs  milestone: %s  (coins %d)"):format(elapsed(s), event, coins(player)))
end

-- Counts something (spins, visitors, pieces placed...).
function EconomyLog.Count(player: Player, what: string, n: number?)
	if not enabled() then
		return
	end
	local s = session(player)
	s.Counts[what] = (s.Counts[what] or 0) + (n or 1)
end

function EconomyLog.Earn(player: Player, amount: number, reason: string)
	if not enabled() or amount == 0 then
		return
	end
	local s = session(player)
	s.Earned[reason] = (s.Earned[reason] or 0) + amount
	EconomyLog.Milestone(player, "FirstEarn_" .. reason)
end

function EconomyLog.Spend(player: Player, amount: number, reason: string)
	if not enabled() or amount == 0 then
		return
	end
	local s = session(player)
	s.Spent[reason] = (s.Spent[reason] or 0) + amount
	EconomyLog.Count(player, "Buy_" .. reason)
	EconomyLog.Milestone(player, "FirstBuy_" .. reason)
end

function EconomyLog.SetVisitorsNow(n: number)
	visitorsNow = n
end

local function total(t: { [string]: number }): number
	local sum = 0
	for _, v in t do
		sum += v
	end
	return sum
end

local function summary(player: Player, s: Session): string
	local minutes = math.max(elapsed(s) / 60, 1 / 60)
	local earned = total(s.Earned)
	return ("[EconLog] %6.1fs  coins %d  earned %d (%.0f/min)  spent %d  rating %d  visitors now %d  visitors total %d"):format(
		elapsed(s),
		coins(player),
		earned,
		earned / minutes,
		total(s.Spent),
		rating(player),
		visitorsNow,
		s.Counts.Visitor or 0
	)
end

-- Full report as one JSON line, for copying out of Output.
function EconomyLog.Report(player: Player)
	if not enabled() then
		print("[EconLog] Economy log is off (Config.EconomyLog.Enabled).")
		return
	end
	local s = session(player)
	print(summary(player, s))
	local report = {
		Player = player.Name,
		SessionSeconds = elapsed(s),
		CoinsNow = coins(player),
		Earned = s.Earned,
		Spent = s.Spent,
		Counts = s.Counts,
		Milestones = s.Milestones,
		Samples = s.Samples,
		Config = {
			StartingCoins = Config.StartingCoins,
			ZonePrices = Config.ZonePrices,
			Areas = Config.Areas,
			VisitorCap = Config.Visitors.Cap,
			DecorPrices = Config.Decor.PriceByKind,
			TicketOffice = Config.TicketOffice.Cost,
			EntryFee = Config.Visitors.EntryFee,
			ViewFeeByRarity = Config.Visitors.ViewFeeByRarity,
		},
	}
	print("[EconLog:REPORT] " .. HttpService:JSONEncode(report))
end

function EconomyLog.Start()
	if not enabled() then
		return
	end
	Players.PlayerRemoving:Connect(function(player)
		if sessions[player] then
			EconomyLog.Report(player)
			sessions[player] = nil
		end
	end)
	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			if sessions[player] then
				EconomyLog.Report(player)
			end
		end
	end)
	task.spawn(function()
		local nextSummary = Config.EconomyLog.SummarySeconds
		local t = 0
		while true do
			task.wait(Config.EconomyLog.SampleSeconds)
			t += Config.EconomyLog.SampleSeconds
			for _, player in Players:GetPlayers() do
				local s = session(player)
				table.insert(s.Samples, {
					T = elapsed(s),
					Coins = coins(player),
					Rating = rating(player),
					Visitors = visitorsNow,
				})
				if t >= nextSummary then
					print(summary(player, s))
				end
			end
			if t >= nextSummary then
				nextSummary += Config.EconomyLog.SummarySeconds
			end
		end
	end)
end

return EconomyLog
