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
local online: MemoryStoreSortedMap? = nil
local hubs: MemoryStoreSortedMap? = nil
local accessCode: string? = nil -- this server's reserved-server access code, if it is one
local mode = "Zoo"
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

function VisitService.IsOpen(userId: number): boolean
	if not online then
		return false
	end
	local ok, entry = pcall(function()
		return (online :: MemoryStoreSortedMap):GetAsync(tostring(userId))
	end)
	return ok and type(entry) == "table"
end

-- Online list -------------------------------------------------------------------------------------

local function register()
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
	local entry = { J = game.JobId, A = accessCode, N = o.DisplayName }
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
	if type(entry) ~= "table" or type(entry.J) ~= "string" then
		return false, "That zoo is closed right now: its keeper isn't playing. Try again later!"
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

function VisitService.GoHome(player: Player): (boolean, any)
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
	return teleport(player, reserved(code, { Mode = "Zoo", Home = true }))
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

local function guestCheck(player: Player): (Player?, string?)
	local o = owner()
	if not o then
		return nil, "Nobody's zoo is open here."
	end
	if o == player then
		return nil, "Tokens and likes are for other people's zoos. Fly to a friend's zoo to use them!"
	end
	local data = PlayerData.Get(player)
	if not (data and PlayerData.TutorialDone(data)) then
		return nil, "Finish setting up your own zoo first."
	end
	if player.AccountAge < cfg.MinAccountDays then
		return nil, "Your account is a bit too new for that. Come back in a few days!"
	end
	return o, nil
end

-- Has this guest still got today's token for this zoo?
local function hasToken(player: Player): boolean
	local o = owner()
	local data = PlayerData.Get(player)
	return o ~= nil and o ~= player and data ~= nil and data.Tokens[tostring(o.UserId)] ~= today()
end

local function mirrorBoosts()
	local o = owner()
	local data = if o then PlayerData.Get(o) else nil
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
	local o, err = guestCheck(player)
	if not o then
		return false, err
	end
	local data = PlayerData.Get(player)
	local hostData = PlayerData.Get(o)
	if not (data and hostData) then
		return false, "One moment..."
	end
	local key = tostring(o.UserId)
	if data.Tokens[key] == today() then
		return false, "You've used your bronze token here today. Come back tomorrow!"
	end
	local now = os.time()
	local plotKey = tostring(plot)
	local current = hostData.Boosts[plotKey]
	local base = if current and current > now then current else now
	local untilTime = math.min(base + Config.Boost.Minutes * 60, now + Config.Boost.MaxMinutes * 60)
	if untilTime <= base then
		return false, ("This enclosure is boosted for the next %d minutes already. Try another one!"):format(Config.Boost.MaxMinutes)
	end
	data.Tokens[key] = today()
	-- Forget tokens from other days so the save stays small.
	for k, day in data.Tokens do
		if day ~= today() then
			data.Tokens[k] = nil
		end
	end
	hostData.Boosts[plotKey] = untilTime
	PlayerData.Refresh(player)
	PlayerData.Refresh(o)
	UpgradeService.Sparkle(plot, untilTime - now)
	mirrorBoosts()
	EconomyLog.Count(player, "TokenGiven")
	local minutes = math.floor((untilTime - now) / 60 + 0.5)
	PlotService.Notify(o, ("%s used a bronze token on your enclosure! It earns x%d for %d minutes ✨"):format(
		player.DisplayName, Config.Boost.Multiplier, minutes))
	return true, ("Thank you! That enclosure earns x%d for %d minutes 🥉"):format(Config.Boost.Multiplier, minutes)
end

local function like(player: Player): (boolean, any)
	local o, err = guestCheck(player)
	if not o then
		return false, err
	end
	local data = PlayerData.Get(player)
	local hostData = PlayerData.Get(o)
	if not (data and hostData) then
		return false, "One moment..."
	end
	local key = tostring(o.UserId)
	if data.Liked[key] == week() then
		return false, "You've liked this zoo this week. Thank you!"
	end
	data.Liked[key] = week()
	for k, w in data.Liked do
		if w < week() then
			data.Liked[k] = nil
		end
	end
	hostData.Likes += 1
	PlayerData.Refresh(o)
	Workspace:SetAttribute("ZooLikes", hostData.Likes)
	PlotService.Notify(o, ("%s liked your zoo! 💛"):format(player.DisplayName))
	task.spawn(saveCard, o)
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

local function info(player: Player): (boolean, any)
	local o = owner()
	local data = PlayerData.Get(player)
	local hostData = if o then PlayerData.Get(o) else nil
	local key = if o then tostring(o.UserId) else ""
	return true, {
		Mode = mode,
		Code = if data then data.ZooCode else "",
		Host = if o and o ~= player then o.DisplayName else nil,
		HostCode = if hostData and o ~= player then hostData.ZooCode else nil,
		Token = hasToken(player),
		Liked = data ~= nil and data.Liked[key] == week(),
		Likes = if hostData then hostData.Likes else (if data then data.Likes else 0),
		Studio = RunService:IsStudio(),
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
	local o = owner()
	local data = if o then PlayerData.Get(o) else nil
	Workspace:SetAttribute("ZooLikes", if data then data.Likes else 0)
	Workspace:SetAttribute("ZooOwnerName", if o then o.DisplayName else nil)
	mirrorBoosts()
end

-- The owner is back: tokens spent while they were away start now (Cam: if the owner leaves
-- again before they finish, the time just runs out).
local function applyPending(player: Player)
	local data = PlayerData.Get(player)
	if not data or next(data.PendingBoosts) == nil then
		return
	end
	local now = os.time()
	for plot, minutes in data.PendingBoosts do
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

local function joined(player: Player)
	local ok, join = pcall(function()
		return player:GetJoinData()
	end)
	local tdata: any = if ok and type(join) == "table" then (join :: any).TeleportData else nil
	if type(tdata) == "table" and type(tdata.A) == "string" and game.PrivateServerId ~= "" then
		accessCode = tdata.A
	end
	local function ready()
		ensureCode(player)
		if mode == "Zoo" and owner() == player then
			applyPending(player)
			register()
			mirrorZoo()
			task.delay(3, sparkleAll)
			task.delay(5, saveCard, player)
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
	pcall(function()
		codes = DataStoreService:GetDataStore("ZooCodes_v1")
		cards = DataStoreService:GetDataStore("ZooCards_v1")
		likesBoard = DataStoreService:GetOrderedDataStore("ZooLikes_v1")
	end)
	pcall(function()
		online = MemoryStoreService:GetSortedMap("OnlineZoos_v1")
		hubs = MemoryStoreService:GetSortedMap("ZooIslands_v1")
	end)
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

	PlotService.SetGuestPrompt(function(player: Player, plot: number)
		local _, msg = useToken(player, plot)
		if msg then
			PlotService.Notify(player, msg)
		end
	end)
	parkAirplane()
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
