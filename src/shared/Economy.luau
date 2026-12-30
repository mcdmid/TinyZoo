--!strict
-- Prices and fees that grow zone by zone, from Config.ZonePrices. Zones are numbered 1-20
-- (AnimalCatalog's ZoneNumber; zone ids look like "01_Garden"). tools/economy_sim.py plays
-- the same numbers through to see how long each zone takes.

local Config = require(script.Parent:WaitForChild("Config"))

local Economy = {}

-- Rounds a price to two significant figures so it reads nicely (2,540 -> 2,500).
function Economy.Nice(n: number): number
	if n < 20 then
		return math.floor(n + 0.5)
	end
	local digits = math.floor(math.log10(n)) + 1
	local step = 10 ^ (digits - 2)
	return math.floor(n / step + 0.5) * step
end

-- Zone number from a zone id like "07_Jungle" (1 if it can't tell).
function Economy.ZoneNumber(zone: string): number
	return tonumber(string.sub(zone, 1, 2)) or 1
end

-- Zone 1 costs First, zone 2 Second, then each zone Growth times the last. From zone LateFrom
-- on (if set) each grows by LateGrowth instead, to pace out the end game. Times (if set) makes
-- the zones from Times.From on cost more: Times.First times that (rounded) price, rising evenly
-- to Times.Last.
type Times = { From: number, First: number, Until: number, Last: number }

local function zonePrice(price: { First: number, Second: number, Growth: number }, n: number): number
	if n <= 1 then
		return price.First
	end
	local cost = price.Second * price.Growth ^ (n - 2)
	local from: number?, late: number? = (price :: any).LateFrom, (price :: any).LateGrowth
	if from and late and n > from then
		cost = price.Second * price.Growth ^ (from - 2) * late ^ (n - from)
	end
	cost = Economy.Nice(cost)
	local times: Times? = (price :: any).Times
	if times and n >= times.From then
		local t = math.min(1, (n - times.From) / (times.Until - times.From))
		cost = math.floor(cost * (times.First + (times.Last - times.First) * t) + 0.5)
	end
	-- RoundUpTo (if set): up to the next hundred, say. Zone 1 keeps its exact price.
	local up: number? = (price :: any).RoundUpTo
	return if up then math.ceil(cost / up) * up else cost
end

function Economy.EnclosureCost(zone: string): number
	return zonePrice(Config.ZonePrices.Enclosure, Economy.ZoneNumber(zone))
end

function Economy.SpinCost(zone: string): number
	return zonePrice(Config.ZonePrices.Spin, Economy.ZoneNumber(zone))
end

-- Price of the next gacha luck level in a zone, or nil at max luck.
function Economy.LuckCost(zone: string, level: number): number?
	local spins = Config.ZonePrices.LuckInSpins[level + 1]
	return if spins then Economy.Nice(spins * Economy.SpinCost(zone)) else nil
end

-- Coins for releasing an animal the player didn't keep (a full enclosure's extra animal).
-- The same for every zone (Cam: it shouldn't be a way of making money).
function Economy.SellValue(rarity: string, _zone: string?): number
	return Config.Gacha.ReleaseValue[rarity] or Config.Gacha.ReleaseValue.Common
end

-- What a visitor pays at the ticket office, for a zoo with this many animals.
function Economy.EntryFee(animals: number): number
	return Config.Visitors.EntryFee + math.floor(Config.Visitors.EntryFeePerAnimal * animals)
end

-- What a visitor pays to watch one animal.

function Economy.ViewFee(rarity: string, zone: string): number
	local base = Config.Visitors.ViewFeeByRarity[rarity] or 0
	return math.max(1, math.floor(base * Config.ZonePrices.ViewFeeGrowth ^ (Economy.ZoneNumber(zone) - 1) + 0.5))
end

-- Most visitors walking round at once, for a zoo with this many enclosures and bought areas
-- (the starter area counts as one).
function Economy.VisitorCap(enclosures: number, areas: number): number
	local cap = Config.Visitors.Cap
	return math.min(cap.Max, cap.Base + cap.PerEnclosure * enclosures + cap.PerArea * math.max(0, areas - 1))
end

-- 1,234,567 -> "1,234,567"
function Economy.Format(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

return Economy
