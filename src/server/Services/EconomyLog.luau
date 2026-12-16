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
	Samples: { { [string]: number } },
	Buys: { { T: number, R: string, A: number, C: number } },
	IdleSeconds: number,
	LastIdle: number,
}

-- Zoo size in each sample (enclosures, animals, land...), read from the player's save.
type ZooSize = { [string]: number }
local MAX_BUYS = 400

local sessions: { [Player]: Session } = {}
local visitorsNow = 0
local getCoins: ((Player) -> number)? = nil
local getRating: ((Player) -> number)? = nil
local getZooSize: ((Player) -> ZooSize)? = nil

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
			Buys = {},
			IdleSeconds = 0,
			LastIdle = 0,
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

-- Zoo size for the per-minute samples (kept separate so this module needs no save code).
function EconomyLog.SetZooSize(fn: (Player) -> ZooSize)
	getZooSize = fn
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
	-- Every purchase in order, to see how long each next thing took to save up for.
	if #s.Buys < MAX_BUYS then
		table.insert(s.Buys, { T = elapsed(s), R = reason, A = amount, C = coins(player) })
	end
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

-- Longest waits between purchases (seconds), biggest first: where saving up dragged.
type Wait = { From: number, Wait: number, Next: string }
local function longestWaits(s: Session): { Wait }
	local waits: { Wait } = {}
	local last = 0
	for _, buy in s.Buys do
		table.insert(waits, { From = last, Wait = math.floor(buy.T - last), Next = buy.R })
		last = buy.T
	end
	table.insert(waits, { From = last, Wait = math.floor(elapsed(s) - last), Next = "(end of session)" })
	table.sort(waits, function(a: Wait, b: Wait): boolean
		return a.Wait > b.Wait
	end)
	local top: { Wait } = {}
	for i = 1, math.min(5, #waits) do
		top[i] = waits[i]
	end
	return top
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
		IdleSeconds = math.floor(s.IdleSeconds),
		Buys = s.Buys,
		LongestWaits = longestWaits(s),
		ZooNow = if getZooSize then (getZooSize :: (Player) -> ZooSize)(player) else nil,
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
			Amenities = Config.Amenities,
			Gacha = Config.Gacha,
		},
	}
	print("[EconLog:REPORT] " .. HttpService:JSONEncode(report))
end

function EconomyLog.Start()
	if not enabled() then
		return
	end
	-- Time away from the keyboard (Roblox calls Idled after 2 minutes without input, then
	-- again every ~30 s with the total), so long AFK stretches don't skew earning per minute.
	local function watchIdle(player: Player)
		player.Idled:Connect(function(seconds: number)
			local s = session(player)
			if seconds < s.LastIdle then
				s.LastIdle = 0
			end
			-- The first call covers the 2 minutes before it too.
			local add = if s.LastIdle == 0 then seconds + 120 else seconds - s.LastIdle
			s.IdleSeconds += math.max(0, add)
			s.LastIdle = seconds
		end)
	end
	Players.PlayerAdded:Connect(watchIdle)
	for _, player in Players:GetPlayers() do
		watchIdle(player)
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
				local sample: { [string]: number } = {
					T = elapsed(s),
					Coins = coins(player),
					Rating = rating(player),
					Visitors = visitorsNow,
					Cap = (player:GetAttribute("VisitorCap") :: number?) or 0,
					Happy = (player:GetAttribute("Happiness") :: number?) or 0,
					Idle = math.floor(s.IdleSeconds),
				}
				local size = getZooSize
				if size then
					for k, v in size(player) do
						sample[k] = v
					end
				end
				table.insert(s.Samples, sample)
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
