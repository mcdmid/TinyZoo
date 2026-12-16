--!strict
-- Visiting other players' zoos (Option B, Cam 16 Dec), like island visits in a cosy life game.
--
--   * Every zoo has a permanent Zoo Code (5 characters, no vowels), saved in the ZooCodes
--     DataStore (code -> owner UserId).
--   * While a zoo's owner is playing, the server registers it in the OnlineZoos MemoryStore map
--     (owner UserId -> how to reach this server). Entering a code teleports you there.
--   * "Go home" teleports you to a fresh reserved server of your own. Reserved servers learn
--     their access code from the teleport data, so visitors can follow.
--   * Guests can give the zoo their daily Boost Ticket (the whole zoo earns x2 for 10 minutes;
--     more tickets add time) and Like it once a week. Neither works on your own zoo.
--
-- Teleports don't work in Studio: the menu still opens and shows your code there.

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

local VisitService = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Visit") :: RemoteFunction
local cfg = Config.Visiting

local codes: DataStore? = nil
local online: MemoryStoreSortedMap? = nil
local accessCode: string? = nil -- this server's reserved-server access code, if it is one
local busy: { [Player]: boolean } = {}
local registered: number? = nil -- owner UserId this server last registered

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
			return -- store unavailable (Studio without API access): try again next visit
		end
		if mine then
			data.ZooCode = code
			PlayerData.Refresh(player)
			return
		end
	end
end

-- Tells the OnlineZoos map that this server holds the owner's zoo.
local function register()
	local owner = PlotService.GetOwner()
	if not online then
		return
	end
	if registered and (not owner or owner.UserId ~= registered) then
		local old = registered
		registered = nil
		pcall(function()
			(online :: MemoryStoreSortedMap):RemoveAsync(tostring(old))
		end)
	end
	if not owner or game.JobId == "" then
		return
	end
	local entry = { J = game.JobId, A = accessCode, N = owner.DisplayName }
	local ok = pcall(function()
		(online :: MemoryStoreSortedMap):SetAsync(tostring(owner.UserId), entry, cfg.OnlineSeconds)
	end)
	if ok then
		registered = owner.UserId
	end
end

local function teleport(player: Player, options: TeleportOptions): (boolean, string?)
	if RunService:IsStudio() then
		return false, "Visiting works in the live game, not in a Studio test."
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
		return false, "The tour bus couldn't get there. Try again in a moment."
	end
	return true, nil
end

local function visit(player: Player, value: unknown): (boolean, any)
	local code = cleanCode(value)
	if not code then
		return false, ("Zoo codes are %d letters and numbers, like %s."):format(cfg.CodeLength, "BK7RT")
	end
	local data = PlayerData.Get(player)
	if data and data.ZooCode == code then
		return false, "That's your own zoo's code!"
	end
	if not (codes and online) then
		return false, "Visiting isn't available right now."
	end
	local ok, ownerId = pcall(function()
		return (codes :: DataStore):GetAsync(code)
	end)
	if not ok then
		return false, "Couldn't look that code up. Try again in a moment."
	end
	if type(ownerId) ~= "number" then
		return false, "No zoo has that code. Check the letters and try again."
	end
	local owner = PlotService.GetOwner()
	if owner and owner.UserId == ownerId then
		return false, "You're already here!"
	end
	local found, entry = pcall(function()
		return (online :: MemoryStoreSortedMap):GetAsync(tostring(ownerId))
	end)
	if not found then
		return false, "Couldn't reach that zoo. Try again in a moment."
	end
	if type(entry) ~= "table" or type(entry.J) ~= "string" then
		return false, "That zoo is closed right now: its keeper isn't playing. Try again later!"
	end
	local options = Instance.new("TeleportOptions")
	if type(entry.A) == "string" then
		local writable: any = options -- the property is writable (Roblox docs); the type file says read-only
		writable.ReservedServerAccessCode = entry.A
		options:SetTeleportData({ A = entry.A, Visit = ownerId })
	else
		options.ServerInstanceId = entry.J
		options:SetTeleportData({ Visit = ownerId })
	end
	EconomyLog.Count(player, "Visit")
	return teleport(player, options)
end

local function goHome(player: Player): (boolean, any)
	if PlotService.GetOwner() == player then
		return false, "You're already at your zoo."
	end
	if RunService:IsStudio() then
		return false, "Visiting works in the live game, not in a Studio test."
	end
	local ok, code = pcall(function()
		return TeleportService:ReserveServer(game.PlaceId)
	end)
	if not ok then
		return false, "The tour bus couldn't leave. Try again in a moment."
	end
	local options = Instance.new("TeleportOptions")
	local writable: any = options
	writable.ReservedServerAccessCode = code
	options:SetTeleportData({ A = code, Home = true })
	return teleport(player, options)
end

-- Can this guest give or like here? (Not your own zoo, tutorial done, account old enough.)
local function guestCheck(player: Player): (Player?, string?)
	local owner = PlotService.GetOwner()
	if not owner then
		return nil, "Nobody's zoo is open here."
	end
	if owner == player then
		return nil, "That's for other people's zoos. Visit a friend's zoo to use it!"
	end
	local data = PlayerData.Get(player)
	if not (data and PlayerData.TutorialDone(data)) then
		return nil, "Finish setting up your own zoo first."
	end
	if player.AccountAge < cfg.MinAccountDays then
		return nil, "Your account is a bit too new for that. Come back in a few days!"
	end
	return owner, nil
end

local function giveBoost(player: Player): (boolean, any)
	local owner, err = guestCheck(player)
	if not owner then
		return false, err
	end
	local data = PlayerData.Get(player)
	local hostData = PlayerData.Get(owner)
	if not (data and hostData) then
		return false, "One moment..."
	end
	local today = UpgradeService.Today()
	if data.BoostDay == today then
		return false, "You've given today's Boost Ticket. You get a new one tomorrow!"
	end
	local now = os.time()
	local current = hostData.Boost
	local base = if current and current.Plot == 0 and current.Until > now then current.Until else now
	local untilTime = math.min(base + Config.Boost.Minutes * 60, now + Config.Boost.MaxMinutes * 60)
	if untilTime <= base then
		return false, ("This zoo is boosted for the next %d minutes already!"):format(Config.Boost.MaxMinutes)
	end
	data.BoostDay = today
	hostData.Boost = { Plot = 0, Until = untilTime }
	PlayerData.Refresh(player)
	PlayerData.Refresh(owner)
	Workspace:SetAttribute("ZooBoostUntil", untilTime)
	local plots = {}
	for k in hostData.Plots do
		local n = tonumber(k)
		if n then
			table.insert(plots, n)
		end
	end
	UpgradeService.SparkleZoo(plots, untilTime - now)
	EconomyLog.Count(player, "BoostGiven")
	PlotService.Notify(owner, ("%s gave your zoo a Boost Ticket! Visitors pay x%d for %d minutes ✨"):format(
		player.DisplayName, Config.Boost.Multiplier, Config.Boost.Minutes))
	return true, ("Thank you! %s's zoo earns x%d for %d minutes."):format(owner.DisplayName, Config.Boost.Multiplier, Config.Boost.Minutes)
end

local function like(player: Player): (boolean, any)
	local owner, err = guestCheck(player)
	if not owner then
		return false, err
	end
	local data = PlayerData.Get(player)
	local hostData = PlayerData.Get(owner)
	if not (data and hostData) then
		return false, "One moment..."
	end
	local key = tostring(owner.UserId)
	if data.Liked[key] == week() then
		return false, "You've liked this zoo this week. Thank you!"
	end
	data.Liked[key] = week()
	-- Forget likes from earlier weeks so the save stays small.
	for k, w in data.Liked do
		if w < week() then
			data.Liked[k] = nil
		end
	end
	hostData.Likes += 1
	PlayerData.Refresh(owner)
	Workspace:SetAttribute("ZooLikes", hostData.Likes)
	PlotService.Notify(owner, ("%s liked your zoo! 💛"):format(player.DisplayName))
	return true, "You liked this zoo 💛"
end

-- What the menu needs to show.
local function info(player: Player): (boolean, any)
	local owner = PlotService.GetOwner()
	local data = PlayerData.Get(player)
	local hostData = if owner then PlayerData.Get(owner) else nil
	local key = if owner then tostring(owner.UserId) else ""
	return true, {
		Code = if data then data.ZooCode else "",
		Host = if owner and owner ~= player then owner.DisplayName else nil,
		HostCode = if hostData and owner ~= player then hostData.ZooCode else nil,
		TicketUsed = data ~= nil and data.BoostDay == UpgradeService.Today(),
		Liked = data ~= nil and data.Liked[key] == week(),
		Likes = if hostData then hostData.Likes else 0,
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
			return visit(player, arg)
		elseif action == "Home" then
			return goHome(player)
		elseif action == "Boost" then
			return giveBoost(player)
		elseif action == "Like" then
			return like(player)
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

local function joined(player: Player)
	-- A teleport into a reserved server carries its access code, so this server can tell
	-- visitors how to follow.
	local ok, join = pcall(function()
		return player:GetJoinData()
	end)
	local tdata: any = if ok and type(join) == "table" then (join :: any).TeleportData else nil
	if type(tdata) == "table" and type(tdata.A) == "string" and game.PrivateServerId ~= "" then
		accessCode = tdata.A
	end
	local function ready()
		ensureCode(player)
		register()
	end
	if player:GetAttribute("DataLoaded") then
		task.spawn(ready)
	else
		player:GetAttributeChangedSignal("DataLoaded"):Once(ready)
	end
end

-- Mirrors the open zoo's likes and boost on Workspace for everyone's HUD.
local function mirrorZoo()
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
	Workspace:SetAttribute("ZooLikes", if data then data.Likes else 0)
	local boost = if data then data.Boost else nil
	Workspace:SetAttribute("ZooBoostUntil", if boost and boost.Plot == 0 then boost.Until else nil)
	Workspace:SetAttribute("ZooOwnerName", if owner then owner.DisplayName else nil)
end

function VisitService.Start()
	pcall(function()
		codes = DataStoreService:GetDataStore("ZooCodes_v1")
	end)
	pcall(function()
		online = MemoryStoreService:GetSortedMap("OnlineZoos_v1")
	end)
	remote.OnServerInvoke = onInvoke
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		task.defer(function()
			register()
			mirrorZoo()
		end)
	end)
	task.spawn(function()
		while true do
			mirrorZoo()
			register()
			task.wait(60)
		end
	end)
	PlotService.SetBeforeRender(function()
		task.defer(function()
			mirrorZoo()
			register()
		end)
	end)
	game:BindToClose(function()
		if registered and online then
			local old = registered
			pcall(function()
				(online :: MemoryStoreSortedMap):RemoveAsync(tostring(old))
			end)
		end
	end)
end

return VisitService
