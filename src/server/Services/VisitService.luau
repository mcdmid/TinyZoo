--!strict
-- Travel between zoos and Zoo Island (Cam, 16 Dec).
--
--   * Every zoo has a permanent Zoo Code (5 characters, no vowels) in the ZooCodes store.
--   * The zoo's server keeps the owner's ZOO CARD (layout, likes, billboard photo) up to date in
--     the ZooCards store, and the zoo's likes in the ZooLikes ordered store; Zoo Island reads
--     these to put up its billboards.
--   * While the owner plays, the zoo is listed in the OnlineZoos memory map (how to reach this
--     server), so codes and billboards can send visitors here.
--   * An airplane in the car park flies you to Zoo Island, to a code, or home.
--   * Visitors get one bronze token per zoo per day: tap an enclosure's sign to spend it, and
--     that enclosure earns x2 for 10 minutes (more tokens add time).
--   * Visitors can Like a zoo once a week; likes show as pins on its billboard.
--   * A zoo whose keeper is OFFLINE can still be visited (Cam, 16 Dec): the visitor's plane opens
--     a TOUR server that builds the zoo from a read-only copy of the keeper's save. Visitors
--     walk round and pay nobody. Tokens and likes go into the ZooGifts store, and the keeper's
--     server collects them when they next play (token time starts then and runs in real time).
--     A tour lists itself in OnlineZoos with T = true so later visitors join the same tour,
--     but a live zoo always takes the entry over.
--
--   * Joining a friend from Roblox (their profile's Join button) no longer drops you straight into
--     the zoo they're in (Cam, 21 Dec): Roblox still lands you on their server first, so a "taking
--     you to your zoo" card covers the screen while you're flown home, and your own car park then
--     asks if you'd like to visit (teleport data Ask).
--
-- One place runs both kinds of server: a zoo, or Zoo Island (HubService). Teleports carry
-- {Mode, A = reserved server access code}. Teleports don't work in Studio.

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local ZooCard = require(Shared:WaitForChild("ZooCard"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Airplane = require(Shared:WaitForChild("Airplane"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

-- Zoo-only services, loaded when a zoo starts (Zoo Island doesn't run them).
local PlotService: any = nil
local UpgradeService: any = nil

local VisitService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = remotes:WaitForChild("Visit") :: RemoteFunction
local openTravel = remotes:WaitForChild("TravelOpen") :: RemoteEvent
local cfg = Config.Visiting

local codes: DataStore? = nil
local cards: DataStore? = nil
local likesBoard: OrderedDataStore? = nil
local gifts: DataStore? = nil -- tokens and likes left at a zoo while its keeper was away
local online: MemoryStoreSortedMap? = nil
local hubs: MemoryStoreSortedMap? = nil
local accessCode: string? = nil -- this server's reserved-server access code, if it is one
local mode = "Zoo"
local tourHost: number? = nil -- tour server: the offline keeper's UserId
local busy: { [Player]: boolean } = {}
local registered: number? = nil -- owner UserId this server last listed as online
local lastCard: { [number]: string } = {} -- owner UserId -> card fingerprint last saved

local function today(): string
	return os.date("!%Y-%m-%d") :: string
end

local function week(): number
	return math.floor(os.time() / (7 * 24 * 3600))
end

local function cleanCode(value: unknown): string?
	if type(value) ~= "string" then
		return nil
	end
	local code = string.upper((string.gsub(value, "[%s%-]", "")))
	if #code ~= cfg.CodeLength then
		return nil
	end
	for i = 1, #code do
		if not string.find(cfg.CodeChars, string.sub(code, i, i), 1, true) then
			return nil
		end
	end
	return code
end

local function randomCode(rng: Random): string
	local out = table.create(cfg.CodeLength)
	for i = 1, cfg.CodeLength do
		local k = rng:NextInteger(1, #cfg.CodeChars)
		out[i] = string.sub(cfg.CodeChars, k, k)
	end
	return table.concat(out)
end

local function owner(): Player?
	return if PlotService then PlotService.GetOwner() else nil
end

-- The zoo on show here: its keeper's UserId, name and save (the live owner's, or on a tour the
-- offline keeper's read-only copy). nil until a zoo has loaded.
type Host = { Id: number, Name: string, Data: PlayerData.Data, Player: Player? }
local function host(): Host?
	if not PlotService then
		return nil
	end
	local id = PlotService.ZooUserId()
	local data = PlotService.ZooData()
	if not (id and data) then
		return nil
	end
	return { Id = id, Name = PlotService.ZooName() or "Someone", Data = data, Player = PlotService.GetOwner() }
end

-- Zoo codes ---------------------------------------------------------------------------------------

-- Gives the player's zoo a code the first time (claims an unused one in the ZooCodes store).
local function ensureCode(player: Player)
	local data = PlayerData.Get(player)
	if not (data and codes) or data.ZooCode ~= "" then
		return
	end
	local rng = Random.new(player.UserId + os.time())
	for _ = 1, 8 do
		local code = randomCode(rng)
		local ok, mine = pcall(function()
			local claimed = false
			;(codes :: DataStore):UpdateAsync(code, function(current: any)
				if current == nil or current == player.UserId then
					claimed = true
					return player.UserId
				end
				return nil
			end)
			return claimed
		end)
		if not ok then
			return -- store unavailable (Studio without API access): try again next time
		end
		if mine then
			data.ZooCode = code
			PlayerData.Refresh(player)
			return
		end
	end
end

local function userForCode(code: string): (number?, string?)
	if not codes then
		return nil, "Travel isn't available right now."
	end
	local ok, userId = pcall(function()
		return (codes :: DataStore):GetAsync(code)
	end)
	if not ok then
		return nil, "Couldn't look that code up. Try again in a moment."
	end
	if type(userId) ~= "number" then
		return nil, "No zoo has that code. Check the letters and try again."
	end
	return userId, nil
end

-- Zoo cards ---------------------------------------------------------------------------------------

-- Saves the owner's zoo card if it changed since the last save.
local function saveCard(player: Player)
	local data = PlayerData.Get(player)
	if not (data and cards) or data.ZooCode == "" then
		return
	end
	local card = ZooCard.FromData(data, player.UserId, player.DisplayName, ZooPlots.Centres, ZooPlots.Turns)
	local print = ZooCard.Fingerprint(card)
	if lastCard[player.UserId] == print then
		return
	end
	local ok = pcall(function()
		(cards :: DataStore):SetAsync(tostring(player.UserId), card, { player.UserId })
	end)
	if ok then
		lastCard[player.UserId] = print
		if likesBoard then
			pcall(function()
				(likesBoard :: OrderedDataStore):SetAsync(tostring(player.UserId), data.Likes)
			end)
		end
	end
end

function VisitService.LoadCard(userId: number): ZooCard.Card?
	if not cards then
		return nil
	end
	local ok, card = pcall(function()
		return (cards :: DataStore):GetAsync(tostring(userId))
	end)
	return if ok and type(card) == "table" then card :: any else nil
end

-- The zoos Zoo Island should show: the most liked, then zoos open right now.
function VisitService.ListZoos(count: number): { number }
	local out: { number } = {}
	local seen: { [number]: boolean } = {}
	local function add(id: number?)
		if id and not seen[id] and #out < count then
			seen[id] = true
			table.insert(out, id)
		end
	end
	if likesBoard then
		pcall(function()
			local pages = (likesBoard :: OrderedDataStore):GetSortedAsync(false, math.ceil(count / 2))
			for _, entry in pages:GetCurrentPage() do
				add(tonumber(entry.key))
			end
		end)
	end
	if online then
		pcall(function()
			for _, entry in (online :: MemoryStoreSortedMap):GetRangeAsync(Enum.SortDirection.Descending, count) do
				add(tonumber(entry.key))
			end
		end)
	end
	if likesBoard and #out < count then
		pcall(function()
			local pages = (likesBoard :: OrderedDataStore):GetSortedAsync(false, count)
			for _, entry in pages:GetCurrentPage() do
				add(tonumber(entry.key))
			end
		end)
	end
	return out
end

-- Is the keeper playing right now? (A tour of their zoo doesn't count.)
function VisitService.IsOpen(userId: number): boolean
	if not online then
		return false
	end
	local ok, entry = pcall(function()
		return (online :: MemoryStoreSortedMap):GetAsync(tostring(userId))
	end)
	return ok and type(entry) == "table" and not entry.T
end

-- Online list -------------------------------------------------------------------------------------

-- A tour lists itself so later visitors join it, unless the keeper's live zoo is listed.
local function registerTour()
	-- Later visitors can only join a reserved server with its access code.
	if not (online and tourHost and accessCode) or game.JobId == "" then
		return
	end
	local zoo = PlotService.ZooData()
	local entry = { J = game.JobId, A = accessCode, N = PlotService.ZooName(), T = true, G = if zoo then zoo.Gate else "Open", P = #Players:GetPlayers() }
	pcall(function()
		(online :: MemoryStoreSortedMap):UpdateAsync(tostring(tourHost), function(old: any)
			if type(old) == "table" and not old.T and old.J ~= game.JobId then
				return nil -- the keeper is playing: leave their entry alone
			end
			return entry
		end, cfg.OnlineSeconds)
	end)
end

local function unregisterTour()
	if not (online and tourHost) then
		return
	end
	pcall(function()
		(online :: MemoryStoreSortedMap):UpdateAsync(tostring(tourHost), function(old: any)
			if type(old) == "table" and old.J == game.JobId then
				return { J = "", T = true } -- gone; expires in a few seconds
			end
			return nil
		end, 5)
	end)
end

local function register()
	if tourHost then
		registerTour()
		return
	end
	local o = owner()
	if not online then
		return
	end
	if registered and (not o or o.UserId ~= registered) then
		local old = registered
		registered = nil
		pcall(function()
			(online :: MemoryStoreSortedMap):RemoveAsync(tostring(old))
		end)
	end
	if not o or game.JobId == "" then
		return
	end
	local data = PlayerData.Get(o)
	local entry = { J = game.JobId, A = accessCode, N = o.DisplayName, G = if data then data.Gate else "Open", P = #Players:GetPlayers() }
	local ok = pcall(function()
		(online :: MemoryStoreSortedMap):SetAsync(tostring(o.UserId), entry, cfg.OnlineSeconds)
	end)
	if ok then
		registered = o.UserId
	end
end

-- Teleports ---------------------------------------------------------------------------------------

local function teleport(player: Player, options: TeleportOptions): (boolean, string?)
	if RunService:IsStudio() then
		return false, "Flying works in the live game, not in a Studio test."
	end
	if not PlayerData.SaveForTeleport(player) then
		return false, "Couldn't save your zoo just now. Try again in a moment."
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		PlayerData.Resume(player)
		warn("[VisitService] Teleport failed: " .. tostring(err))
		return false, "The airplane couldn't take off. Try again in a moment."
	end
	return true, nil
end

local function reserved(code: string, data: { [string]: any }): TeleportOptions
	local options = Instance.new("TeleportOptions")
	local writable: any = options -- the property is writable (Roblox docs); the type file says read-only
	writable.ReservedServerAccessCode = code
	data.A = code
	options:SetTeleportData(data)
	return options
end

-- The zoo gate (Cam, 17 Dec): keepers choose who may fly in.
local function gateAllows(player: Player, userId: number, gate: unknown, name: unknown): (boolean, string?)
	local who = if type(name) == "string" then name .. "'s" else "That"
	if gate == "Closed" then
		return false, ("🔒 %s zoo gate is closed right now."):format(who)
	end
	if gate == "Friends" then
		local ok, friends = pcall(function()
			return player:IsFriendsWithAsync(userId)
		end)
		if not (ok and friends) then
			return false, ("👫 %s zoo is open to friends only."):format(who)
		end
	end
	return true, nil
end

-- Flies the player to the zoo of userId (only while that zoo is open).
local function flyToZoo(player: Player, userId: number): (boolean, any)
	if userId == player.UserId and mode == "Hub" then
		return VisitService.GoHome(player)
	end
	if userId == player.UserId then
		return false, "That's your own zoo!"
	end
	local o = owner()
	if o and o.UserId == userId then
		return false, "You're already here!"
	end
	if not online then
		return false, "Travel isn't available right now."
	end
	local found, entry = pcall(function()
		return (online :: MemoryStoreSortedMap):GetAsync(tostring(userId))
	end)
	if not found then
		return false, "Couldn't reach that zoo. Try again in a moment."
	end
	if tourHost == userId then
		return false, "You're already here!"
	end
	if type(entry) ~= "table" or type(entry.J) ~= "string" or entry.J == "" then
		-- Keeper offline and no tour open: start one, if they have a zoo to show.
		local card = VisitService.LoadCard(userId)
		if not card then
			return false, "That zoo isn't open for visitors yet."
		end
		local allowed, why = gateAllows(player, userId, card.G, card.N)
		if not allowed then
			return false, why
		end
		if RunService:IsStudio() then
			return false, "Flying works in the live game, not in a Studio test."
		end
		local ok, code = pcall(function()
			return TeleportService:ReserveServer(game.PlaceId)
		end)
		if not ok then
			return false, "The airplane couldn't take off. Try again in a moment."
		end
		EconomyLog.Count(player, "Visit")
		EconomyLog.Count(player, "Tour")
		return teleport(player, reserved(code, { Mode = "Zoo", Tour = userId }))
	end
	local allowed, why = gateAllows(player, userId, entry.G, entry.N)
	if not allowed then
		return false, why
	end
	if type(entry.P) == "number" and entry.P >= cfg.ZooPlayers then
		return false, "That zoo is full right now. Try again in a little while!"
	end
	local options
	if type(entry.A) == "string" then
		options = reserved(entry.A, { Mode = "Zoo", Visit = userId })
	else
		options = Instance.new("TeleportOptions")
		options.ServerInstanceId = entry.J
		options:SetTeleportData({ Mode = "Zoo", Visit = userId })
	end
	EconomyLog.Count(player, "Visit")
	return teleport(player, options)
end

-- What to ask someone once they're home: fly to this zoo? (They joined a friend who's there.)
type Ask = { Zoo: number, Friend: string }

-- ask: a question for their car park, if they came here by joining a friend.
function VisitService.GoHome(player: Player, ask: Ask?): (boolean, any)
	if mode == "Zoo" and owner() == player then
		return false, "You're already at your zoo."
	end
	if RunService:IsStudio() then
		return false, "Flying works in the live game, not in a Studio test."
	end
	local ok, code = pcall(function()
		return TeleportService:ReserveServer(game.PlaceId)
	end)
	if not ok then
		return false, "The airplane couldn't take off. Try again in a moment."
	end
	return teleport(player, reserved(code, { Mode = "Zoo", Home = true, Ask = ask }))
end

-- Flies to a Zoo Island server with room, or opens a new one.
local function flyToHub(player: Player): (boolean, any)
	if mode == "Hub" then
		return false, "You're on Zoo Island!"
	end
	if RunService:IsStudio() then
		return false, "Flying works in the live game. To preview Zoo Island in Studio, set Config.Dev.HubInStudio."
	end
	local code: string? = nil
	if hubs then
		pcall(function()
			for _, entry in (hubs :: MemoryStoreSortedMap):GetRangeAsync(Enum.SortDirection.Ascending, 20) do
				local v = entry.value
				if type(v) == "table" and type(v.A) == "string" and (v.N or 0) < cfg.HubPlayers then
					code = v.A
					break
				end
			end
		end)
	end
	if not code then
		local ok, newCode = pcall(function()
			return TeleportService:ReserveServer(game.PlaceId)
		end)
		if not ok then
			return false, "The airplane couldn't take off. Try again in a moment."
		end
		code = newCode
		if hubs then
			pcall(function()
				(hubs :: MemoryStoreSortedMap):SetAsync(newCode, { A = newCode, N = 0 }, 120)
			end)
		end
	end
	return teleport(player, reserved(code :: string, { Mode = "Hub" }))
end

-- Zoo Island calls this every half minute so travellers can find it.
function VisitService.ListHub()
	if not (hubs and accessCode) then
		return
	end
	local code = accessCode :: string
	pcall(function()
		(hubs :: MemoryStoreSortedMap):SetAsync(code, { A = code, N = #Players:GetPlayers() }, 90)
	end)
end

-- Guests: bronze tokens and likes -----------------------------------------------------------------

local function guestCheck(player: Player): (Host?, string?)
	local h = host()
	if not h then
		return nil, "Nobody's zoo is open here."
	end
	-- Studio's tour of your own zoo lets you try tokens and likes on it.
	local studioTour = tourHost ~= nil and RunService:IsStudio()
	if h.Id == player.UserId and not studioTour then
		return nil, "Tokens and likes are for other people's zoos. Fly to a friend's zoo to use them!"
	end
	local data = PlayerData.Get(player)
	if not (data and PlayerData.TutorialDone(data)) then
		return nil, "Finish setting up your own zoo first."
	end
	if player.AccountAge < cfg.MinAccountDays and not RunService:IsStudio() then
		return nil, "Your account is a bit too new for that. Come back in a few days!"
	end
	return h, nil
end

-- Has this guest still got today's token for this zoo?
local function hasToken(player: Player): boolean
	local h = host()
	local data = PlayerData.Get(player)
	local mine = h ~= nil and h.Id == player.UserId and not (tourHost and RunService:IsStudio())
	return h ~= nil and not mine and data ~= nil and data.Tokens[tostring(h.Id)] ~= today()
end

-- Leaves a gift for an offline keeper: minutes of boost on a plot and/or a like. Their zoo's
-- server collects it next time they play. Returns false if the store couldn't be reached.
local function leaveGift(hostId: number, plot: string?, minutes: number, addLike: number): boolean
	if not gifts then
		return false
	end
	local ok = pcall(function()
		(gifts :: DataStore):UpdateAsync(tostring(hostId), function(old: any)
			local g = if type(old) == "table" then old else {}
			g.B = if type(g.B) == "table" then g.B else {}
			g.L = (if type(g.L) == "number" then g.L else 0) + addLike
			if plot then
				g.B[plot] = math.min((g.B[plot] or 0) + minutes, Config.Boost.MaxMinutes)
			end
			return g
		end)
	end)
	return ok
end

local function mirrorBoosts()
	local o = owner()
	local data = if o then PlayerData.Get(o) else nil -- tours don't run boosts
	local now = os.time()
	local parts = {}
	if data then
		for plot, untilTime in data.Boosts do
			if untilTime > now then
				table.insert(parts, plot .. "=" .. untilTime)
			end
		end
	end
	Workspace:SetAttribute("ZooBoosts", table.concat(parts, ";"))
end

local function useToken(player: Player, plot: number): (boolean, any)
	local h, err = guestCheck(player)
	if not h then
		return false, err
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "One moment..."
	end
	local key = tostring(h.Id)
	if data.Tokens[key] == today() then
		return false, "You've used your bronze token here today. Come back tomorrow!"
	end
	local plotKey = tostring(plot)
	local minutes: number
	if not h.Player then
		-- Keeper offline (a tour): the token waits for them. The tour's copy keeps count so
		-- one enclosure can't be given more than the cap while they're away.
		local waiting = h.Data.PendingBoosts[plotKey] or 0
		minutes = math.min(Config.Boost.Minutes, Config.Boost.MaxMinutes - waiting)
		if minutes <= 0 then
			return false, ("This enclosure already has %d minutes of tokens waiting. Try another one!"):format(Config.Boost.MaxMinutes)
		end
		if not leaveGift(h.Id, plotKey, minutes, 0) then
			return false, "Couldn't leave your token just now. Try again in a moment."
		end
		h.Data.PendingBoosts[plotKey] = waiting + minutes
	else
		local hostData = h.Data
		local now = os.time()
		local current = hostData.Boosts[plotKey]
		local base = if current and current > now then current else now
		local untilTime = math.min(base + Config.Boost.Minutes * 60, now + Config.Boost.MaxMinutes * 60)
		if untilTime <= base then
			return false, ("This enclosure is boosted for the next %d minutes already. Try another one!"):format(Config.Boost.MaxMinutes)
		end
		hostData.Boosts[plotKey] = untilTime
		minutes = math.floor((untilTime - now) / 60 + 0.5)
		PlayerData.Refresh(h.Player)
		UpgradeService.Sparkle(plot, untilTime - now)
		mirrorBoosts()
		PlotService.Notify(h.Player, ("%s used a bronze token on your enclosure! It earns x%d for %d minutes ✨"):format(
			player.DisplayName, Config.Boost.Multiplier, minutes))
	end
	data.Tokens[key] = today()
	-- Forget tokens from other days so the save stays small.
	for k, day in data.Tokens do
		if day ~= today() then
			data.Tokens[k] = nil
		end
	end
	PlayerData.Refresh(player)
	EconomyLog.Count(player, "TokenGiven")
	if not h.Player then
		return true, ("Thank you! %s is away, so your token will make that enclosure earn x%d for %d minutes when they're back 🥉"):format(
			h.Name, Config.Boost.Multiplier, minutes)
	end
	return true, ("Thank you! That enclosure earns x%d for %d minutes 🥉"):format(Config.Boost.Multiplier, minutes)
end

local function like(player: Player): (boolean, any)
	local h, err = guestCheck(player)
	if not h then
		return false, err
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "One moment..."
	end
	local key = tostring(h.Id)
	if data.Liked[key] == week() then
		return false, "You've liked this zoo this week. Thank you!"
	end
	if not h.Player and not leaveGift(h.Id, nil, 0, 1) then
		return false, "Couldn't leave your like just now. Try again in a moment."
	end
	if not h.Player and cards then
		-- Their billboard shows the new pin straight away (the card is theirs to rewrite later).
		task.spawn(pcall, function()
			(cards :: DataStore):UpdateAsync(key, function(card: any)
				if type(card) ~= "table" then
					return nil
				end
				card.L = (tonumber(card.L) or 0) + 1
				return card
			end)
		end)
	end
	data.Liked[key] = week()
	for k, w in data.Liked do
		if w < week() then
			data.Liked[k] = nil
		end
	end
	h.Data.Likes += 1
	Workspace:SetAttribute("ZooLikes", h.Data.Likes)
	if h.Player then
		PlayerData.Refresh(h.Player)
		PlotService.Notify(h.Player, ("%s liked your zoo! 💛"):format(player.DisplayName))
		task.spawn(saveCard, h.Player)
	end
	return true, "You liked this zoo 💛 It'll show on its billboard."
end

-- The owner's billboard photo: camera position + look direction.
local function savePhoto(player: Player, value: unknown): (boolean, any)
	if mode ~= "Zoo" or owner() ~= player then
		return false, "Take your billboard photo at your own zoo."
	end
	if type(value) ~= "table" or #(value :: any) ~= 6 then
		return false, "Something went wrong."
	end
	local nums = {}
	for i = 1, 6 do
		local n = (value :: any)[i]
		if type(n) ~= "number" or n ~= n or math.abs(n) > 2000 then
			return false, "Something went wrong."
		end
		nums[i] = math.floor(n * 100 + 0.5) / 100
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "One moment..."
	end
	data.Photo = nums
	task.spawn(saveCard, player)
	return true, "Snap! 📷 That's your zoo's billboard photo now."
end

-- Sets this keeper's zoo gate (only at their own zoo).
local function setGate(player: Player, value: unknown): (boolean, any)
	if value ~= "Open" and value ~= "Friends" and value ~= "Closed" then
		return false, "Something went wrong."
	end
	local data = PlayerData.Get(player)
	if not data or mode ~= "Zoo" or owner() ~= player then
		return false, "Change your gate at your own zoo."
	end
	data.Gate = value :: string
	task.spawn(function()
		register()
		saveCard(player)
	end)
	return true, if value == "Open" then "🔓 Your zoo is open to everyone."
		elseif value == "Friends" then "👫 Only your friends can fly in now."
		else "🔒 Your gate is closed. Nobody new can fly in."
end

-- Friends' zoos for the travel menu: friends playing now first (🟢), then friends whose
-- zoo can be toured while they're away (💤). Cards are cached for a few minutes.
local cardCache: { [number]: { Card: ZooCard.Card?, At: number } } = {}
local function cachedCard(userId: number): ZooCard.Card?
	local hit = cardCache[userId]
	if hit and os.clock() - hit.At < 300 then
		return hit.Card
	end
	local card = VisitService.LoadCard(userId)
	cardCache[userId] = { Card = card, At = os.clock() }
	return card
end

local function friendZoos(player: Player): { any }
	local friends: { { Id: number, Name: string } } = {}
	pcall(function()
		local pages = Players:GetFriendsAsync(player.UserId)
		while #friends < 200 do
			for _, f in pages:GetCurrentPage() do
				table.insert(friends, { Id = f.Id, Name = f.DisplayName or f.Username })
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	local live: { [number]: any } = {}
	if online then
		pcall(function()
			for _, e in (online :: MemoryStoreSortedMap):GetRangeAsync(Enum.SortDirection.Descending, 200) do
				local id = tonumber(e.key)
				if id and type(e.value) == "table" and not e.value.T and e.value.J ~= "" then
					live[id] = e.value
				end
			end
		end)
	end
	type Row = { U: number, N: string, Open: boolean, Gate: string, L: number? }
	local rows: { Row } = {}
	local looked = 0
	for _, f in friends do
		local entry = live[f.Id]
		if entry then
			table.insert(rows, { U = f.Id, N = f.Name, Open = true, Gate = entry.G or "Open" })
		elseif looked < 30 then
			looked += 1
			local card = cachedCard(f.Id)
			if card then
				table.insert(rows, { U = f.Id, N = f.Name, Open = false, Gate = card.G or "Open", L = card.L })
			end
		end
	end
	table.sort(rows, function(a: Row, b: Row): boolean
		if a.Open ~= b.Open then
			return a.Open
		end
		return a.N < b.N
	end)
	return rows
end

local function info(player: Player): (boolean, any)
	local h = host()
	local data = PlayerData.Get(player)
	local guest = h ~= nil and (h.Player ~= player)
	local key = if h then tostring(h.Id) else ""
	return true, {
		Mode = mode,
		Code = if data then data.ZooCode else "",
		Host = if h and guest then h.Name else nil,
		HostCode = if h and guest then h.Data.ZooCode else nil,
		Away = tourHost ~= nil, -- a tour: the keeper is offline
		Token = hasToken(player),
		Liked = data ~= nil and data.Liked[key] == week(),
		Likes = if h then h.Data.Likes else (if data then data.Likes else 0),
		Studio = RunService:IsStudio() and not StoreVideo.On(),
		Gate = if data then data.Gate else "Open",
	}
end

local function onInvoke(player: Player, action: unknown, arg: unknown): (boolean, any)
	if busy[player] then
		return false, "One moment..."
	end
	busy[player] = true
	local ok, done, result = pcall(function(): (boolean, any)
		if action == "Info" then
			return info(player)
		elseif action == "Go" then
			local code = cleanCode(arg)
			if not code then
				return false, ("Zoo codes are %d letters and numbers, like %s."):format(cfg.CodeLength, "BK7RT")
			end
			local data = PlayerData.Get(player)
			if data and data.ZooCode == code then
				if mode == "Hub" then
					return VisitService.GoHome(player)
				end
				return false, "That's your own zoo's code!"
			end
			local userId, err = userForCode(code)
			if not userId then
				return false, err
			end
			return flyToZoo(player, userId)
		elseif action == "GoUser" and type(arg) == "number" then
			return flyToZoo(player, arg)
		elseif action == "Home" then
			return VisitService.GoHome(player)
		elseif action == "Hub" then
			return flyToHub(player)
		elseif action == "Like" and mode == "Zoo" then
			return like(player)
		elseif action == "Photo" then
			return savePhoto(player, arg)
		elseif action == "Gate" then
			return setGate(player, arg)
		elseif action == "Friends" then
			return true, friendZoos(player)
		end
		return false, "Something went wrong."
	end)
	busy[player] = nil
	if not ok then
		warn("[VisitService] " .. tostring(done))
		return false, "Something went wrong."
	end
	return done, result
end

-- For Zoo Island's billboards: the same actions as the travel menu.
VisitService.Invoke = onInvoke

-- Mirrors the open zoo's likes and owner on Workspace for everyone's HUD.
local function mirrorZoo()
	local h = host()
	Workspace:SetAttribute("ZooLikes", if h then h.Data.Likes else 0)
	Workspace:SetAttribute("ZooOwnerName", if h then h.Name else nil)
	mirrorBoosts()
end

-- Collects gifts left by visitors while the keeper was away (or on a tour that's still open):
-- likes are added now, token minutes go to PendingBoosts and start straight away.
local function collectGifts(player: Player): boolean
	local data = PlayerData.Get(player)
	if not (gifts and data) then
		return false
	end
	local ok, g = pcall(function()
		return (gifts :: DataStore):RemoveAsync(tostring(player.UserId))
	end)
	if not ok or type(g) ~= "table" then
		return false
	end
	local likes = if type(g.L) == "number" then math.max(0, math.floor(g.L)) else 0
	if likes > 0 then
		data.Likes += likes
		PlotService.Notify(player, ("Visitors liked your zoo %d time%s while you were away 💛"):format(likes, if likes == 1 then "" else "s"))
	end
	local any = false
	if type(g.B) == "table" then
		for plot, minutes in g.B do
			if type(plot) == "string" and type(minutes) == "number" and minutes > 0 then
				data.PendingBoosts[plot] = math.min((data.PendingBoosts[plot] or 0) + minutes, Config.Boost.MaxMinutes)
				any = true
			end
		end
	end
	PlayerData.Refresh(player)
	return any or likes > 0
end

-- The owner is back: tokens spent while they were away start now (Cam: if the owner leaves
-- again before they finish, the time just runs out).
local function applyPending(player: Player)
	local data = PlayerData.Get(player)
	if not data or next(data.PendingBoosts) == nil then
		return
	end
	local now = os.time()
	for given, minutes in data.PendingBoosts do
		-- (The enclosure may have been combined with another since the token was given.)
		local saved = data.Plots[given]
		local plot = if saved and saved.JoinedTo then tostring(saved.JoinedTo) else given
		local current = data.Boosts[plot]
		local base = if current and current > now then current else now
		data.Boosts[plot] = math.min(base + minutes * 60, now + Config.Boost.MaxMinutes * 60)
	end
	data.PendingBoosts = {}
	PlotService.Notify(player, "Visitors left bronze tokens while you were away! Those enclosures earn x2 for a while ✨")
end

-- Sparkles on every enclosure that's boosted right now (after the zoo is built).
local function sparkleAll()
	local o = owner()
	local data = if o then PlayerData.Get(o) else nil
	if not data then
		return
	end
	local now = os.time()
	for plot, untilTime in data.Boosts do
		local n = tonumber(plot)
		if n and untilTime > now then
			UpgradeService.Sparkle(n, untilTime - now)
		elseif untilTime <= now then
			data.Boosts[plot] = nil
		end
	end
	mirrorBoosts()
end

-- Joining a friend ---------------------------------------------------------------------------------

-- The zoo of userId in the online list right now, if any (T = true for a tour of it).
local function onlineEntry(userId: number): any
	if not online then
		return nil
	end
	local ok, entry = pcall(function()
		return (online :: MemoryStoreSortedMap):GetAsync(tostring(userId))
	end)
	return if ok and type(entry) == "table" and type(entry.J) == "string" and entry.J ~= "" then entry else nil
end

-- In the player's own car park: would they like to fly to the zoo their friend is in?
local function askToVisit(player: Player, ask: Ask)
	-- A brand new keeper hears Nikki's hello first, so two windows never overlap.
	while true do
		local data = PlayerData.Get(player)
		if not (data and player.Parent) then
			return
		end
		if data.MetKeeper then
			break
		end
		task.wait(1)
	end
	task.wait(1.5)
	-- Nor while she's telling them what the zoo made while they were away.
	while player.Parent and player:GetAttribute("WelcomingBack") do
		task.wait(0.5)
	end
	if not player.Parent then
		return
	end
	local entry = onlineEntry(ask.Zoo)
	if not entry then
		PlotService.Notify(player, ("%s has left that zoo. Tap your airplane to visit friends any time ✈"):format(ask.Friend))
		return
	end
	local allowed, why = gateAllows(player, ask.Zoo, entry.G, entry.N)
	if not allowed then
		if why then
			PlotService.Notify(player, why)
		end
		return
	end
	openTravel:FireClient(player, {
		Ask = ask.Zoo,
		Friend = ask.Friend,
		ZooName = if type(entry.N) == "string" then entry.N else ask.Friend,
	})
end

-- The friend this player followed here from Roblox, or nil if they came any other way (Play, or
-- one of our own flights, which always carry a Mode).
local function followedId(player: Player, tdata: any): number?
	if type(tdata) == "table" and tdata.Mode ~= nil then
		return nil
	end
	return if player.FollowUserId ~= 0 then player.FollowUserId else nil
end

-- Which zoo to ask about once they're home: the one shown here if the friend is here (it may be
-- someone else's, if the friend is visiting too), otherwise the friend's own.
local function askFor(friendId: number): Ask?
	local friend = Players:GetPlayerByUserId(friendId)
	if friend then
		local h = host()
		return { Zoo = if h then h.Id else friendId, Friend = friend.DisplayName }
	end
	-- Friend on a server Roblox can't join directly (a zoo they flew to, or Zoo Island):
	-- Roblox puts the follower on a public server instead.
	local entry = onlineEntry(friendId)
	if entry and not entry.T then
		return { Zoo = friendId, Friend = if type(entry.N) == "string" then entry.N else "Your friend" }
	end
	return nil
end

-- Is this someone else's zoo to the player?
local function isGuest(player: Player): boolean
	return tourHost ~= nil or (owner() ~= nil and owner() ~= player)
end

local function joined(player: Player)
	local ok, join = pcall(function()
		return player:GetJoinData()
	end)
	local tdata: any = if ok and type(join) == "table" then (join :: any).TeleportData else nil
	if type(tdata) == "table" and type(tdata.A) == "string" and game.PrivateServerId ~= "" then
		accessCode = tdata.A
	end
	local friendId = if mode == "Zoo" and not RunService:IsStudio() then followedId(player, tdata) else nil
	if friendId and isGuest(player) then
		openTravel:FireClient(player, { Cover = true }) -- straight away, while their save loads
	end
	local function ready()
		if friendId and isGuest(player) then
			local ask = askFor(friendId)
			if ask and ask.Zoo == player.UserId then
				ask = nil -- the friend is looking round the player's own zoo
			end
			local ok, err = VisitService.GoHome(player, ask)
			if not ok then
				-- Couldn't take off: they're in their friend's zoo, so let them look round.
				openTravel:FireClient(player, { Cover = false })
				if type(err) == "string" then
					PlotService.Notify(player, err)
				end
			end
			return
		end
		if friendId then
			openTravel:FireClient(player, { Cover = false }) -- the keeper left meanwhile: this is their zoo now
		end
		ensureCode(player)
		-- One zoo per server (Cam, 21 Dec: server size). A stranger who lands in someone else's
		-- public zoo from the Play button goes to a zoo of their own; a full zoo sends extras home.
		if mode == "Zoo" and not RunService:IsStudio() and owner() ~= nil and owner() ~= player then
			local visiting = type(tdata) == "table" and (tdata.Visit ~= nil or tdata.Tour ~= nil)
			local msg: string? = nil
			if game.PrivateServerId == "" and not visiting then
				msg = "Taking you to your own zoo! ✈"
			elseif #Players:GetPlayers() > cfg.ZooPlayers then
				msg = "This zoo is full right now, so we're flying you home ✈"
			end
			if msg then
				PlotService.Notify(player, msg)
				task.delay(2, function()
					if player.Parent then
						VisitService.GoHome(player)
					end
				end)
				return
			end
		end
		if mode == "Zoo" and owner() == player then
			collectGifts(player)
			applyPending(player)
			register()
			mirrorZoo()
			task.delay(3, sparkleAll)
			task.delay(5, saveCard, player)
			-- They joined a friend: ask about it here, in their own car park.
			local ask: Ask? = nil
			local sent = if type(tdata) == "table" then tdata.Ask else nil
			if type(sent) == "table" and type(sent.Zoo) == "number" and type(sent.Friend) == "string" then
				ask = { Zoo = sent.Zoo, Friend = sent.Friend }
			elseif friendId then
				ask = askFor(friendId)
			end
			if ask and ask.Zoo ~= player.UserId then
				local question: Ask = ask
				task.spawn(function()
					askToVisit(player, question)
				end)
			elseif RunService:IsStudio() and Config.Dev.JoinAskInStudio then
				openTravel:FireClient(player, { Ask = player.UserId, Friend = "Your friend", ZooName = "Your friend" })
			end
		end
	end
	if player:GetAttribute("DataLoaded") then
		task.spawn(ready)
	else
		player:GetAttributeChangedSignal("DataLoaded"):Once(function()
			task.wait(1) -- let PlotService claim the zoo first
			ready()
		end)
	end
end

-- The airplane in the car park: walk up and tap to open the travel menu.
local function parkAirplane()
	local model, door = Airplane.Build()
	model:ScaleTo(0.8)
	model:PivotTo(Landmarks.Airplane)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Airplane"
	prompt.ActionText = "Fly ✈"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		openTravel:FireClient(player)
	end)
	model.Parent = Workspace
end

local function openStores()
	if StoreVideo.On() then
		return -- filming the store video: no cards, codes, likes or gifts are read or written
	end
	pcall(function()
		gifts = DataStoreService:GetDataStore("ZooGifts_v1")
		codes = DataStoreService:GetDataStore("ZooCodes_v1")
		cards = DataStoreService:GetDataStore("ZooCards_v1")
		likesBoard = DataStoreService:GetOrderedDataStore("ZooLikes_v1")
	end)
	pcall(function()
		online = MemoryStoreService:GetSortedMap("OnlineZoos_v1")
		hubs = MemoryStoreService:GetSortedMap("ZooIslands_v1")
	end)
end

-- Makes this zoo server a tour of an offline keeper's zoo. Call before PlotService.Start.
function VisitService.SetTour(userId: number)
	tourHost = userId
end

-- Reads the keeper's save and card and builds their zoo (after the services have started).
local function openTour(userId: number)
	local data = PlayerData.Peek(userId)
	local card = VisitService.LoadCard(userId)
	local name = if card then card.N else nil
	if not name then
		local ok, username = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		name = if ok then username else "A keeper"
	end
	if not data then
		for _, player in Players:GetPlayers() do
			PlotService.Notify(player, "Couldn't open that zoo just now. Take the airplane home or to Zoo Island.")
		end
		return
	end
	PlotService.ShowTour(data, name :: string)
	mirrorZoo()
	registerTour()
	local function welcome(player: Player)
		task.delay(3, function()
			if player.Parent then
				PlotService.Notify(player, ("%s is away, but you're welcome to look round! Spend your bronze token on an enclosure for when they're back 🥉"):format(name :: string))
			end
		end)
	end
	Players.PlayerAdded:Connect(welcome)
	for _, player in Players:GetPlayers() do
		welcome(player)
	end
end

-- serverMode: "Zoo" or "Hub".
function VisitService.Start(serverMode: string)
	mode = serverMode
	openStores()
	remote.OnServerInvoke = onInvoke
	if mode == "Zoo" then
		local Services = script.Parent
		PlotService = require(Services:WaitForChild("PlotService")) :: any
		UpgradeService = require(Services:WaitForChild("UpgradeService")) :: any
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	if mode ~= "Zoo" then
		return
	end

	PlotService.OnCombined(sparkleAll)
	PlotService.SetGuestPrompt(function(player: Player, plot: number)
		local _, msg = useToken(player, plot)
		if msg then
			PlotService.Notify(player, msg)
		end
	end)
	parkAirplane()
	if tourHost then
		task.spawn(openTour, tourHost :: number)
	end
	Players.PlayerRemoving:Connect(function(player)
		if registered == player.UserId then
			saveCard(player)
		end
		task.defer(function()
			register()
			mirrorZoo()
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(60)
			mirrorZoo()
			register()
			local o = owner()
			if o then
				saveCard(o)
				-- Gifts from a tour that was still open when the keeper came back.
				if collectGifts(o) then
					applyPending(o)
					sparkleAll()
				end
			end
		end
	end)
	PlotService.SetBeforeRender(function()
		task.defer(function()
			mirrorZoo()
			register()
		end)
	end)
	game:BindToClose(function()
		unregisterTour()
		local o = owner()
		if o then
			saveCard(o)
		end
		if registered and online then
			local old = registered
			pcall(function()
				(online :: MemoryStoreSortedMap):RemoveAsync(tostring(old))
			end)
		end
	end)
end

return VisitService
