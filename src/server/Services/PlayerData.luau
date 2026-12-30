--!strict
-- Loads, saves and holds each player's data.
-- The server is the only owner of the data. Every field the UI needs is
-- mirrored to a Player attribute, and the client reads the attributes.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PenCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PenCatalog"))
local ZooAreas = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ZooAreas"))
local AnimalCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimalCatalog"))
local StoreVideo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoreVideo"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

-- Collection book: the animal ids in each zone, e.g. zoneIds["01_Garden"] = { "Puffbun", ... }.
local zoneIds: { [string]: { string } } = {}
for _, entry in AnimalCatalog do
	local list = zoneIds[entry.Zone] or {}
	zoneIds[entry.Zone] = list
	table.insert(list, entry.Id)
end

export type Animal = {
	Id: string, -- species id, e.g. "Garden_Bunny"
	Rarity: string,
}

-- One built enclosure. Plots are keyed by number as a string (string keys save safely in a
-- DataStore). "1"-"4" are the starter area's fixed plots; the rest were placed by the player
-- on their bought land and carry At (see src/shared/ZooLand.luau).
export type Plot = {
	Pen: string, -- PenCatalog id
	Animals: { string }, -- animal ids living in it, max PlayerData.Capacity
	Decor: { { P: string, X: number, Z: number, L: number, T: number } }?, -- placed decor (see DecorKit)
	Waiting: string?, -- a full enclosure's newly won animal, waiting to be released or swapped in
	AutoSell: { string }?, -- rarities released straight away when won for this enclosure while it's full
	At: { X: number, Z: number, T: number }?, -- placed enclosures: corner cell and sign side
	-- Combined enclosures (30 Dec): two plots side by side act as one. The lead half (Join = the
	-- second half's number) has the sign, all the animals and the gacha; the second half
	-- (JoinedTo = the lead's number) keeps only its own decor.
	Join: number?,
	JoinedTo: number?,
}

export type Data = {
	Coins: number,
	UnlockedZones: { string },
	Animals: { Animal },
	Plots: { [string]: Plot },
	MetKeeper: boolean, -- heard the zookeeper's welcome
	TicketOffice: boolean, -- bought the ticket office, so visitors come
	Luck: { [string]: number }, -- gacha luck level per zone, e.g. Luck["01_Garden"] = 2
	Areas: { string }, -- land areas bought (ZooAreas ids); the starter area is always owned
	AutoSell: { string }, -- old, unused: auto-release is per enclosure now (Plot.AutoSell)
	Storage: { Animal }, -- animals resting in the Animal House (from removed enclosures), max Config.Storage.Max
	UsedBuild: boolean, -- has opened build mode (or placed decor) at least once
	Amenities: { { K: string, X: number, Z: number, T: number } }, -- toilets, snack stalls... (see Amenities; half-grid steps)
	Paths: { string }, -- path tiles the player laid on bought land, "cx,cz" (ZooLand)
	PathTurn: { [string]: number }, -- quarter turns of path tiles the player turned ("cx,cz" -> 0-3)
	PathStyle: { [string]: string }, -- style of each path tile ("cx,cz" -> style id); missing = Config.Land.DefaultPathStyle
	ZooDecor: { { P: string, X: number, Z: number, R: number, X2: number?, Z2: number? } }, -- trees, benches... placed freely (ZooLand)
	LandV: number, -- save layout version (2 = free-build land)
	BoostDay: string, -- old (daily boost ticket), unused
	Boost: { Plot: number, Until: number }?, -- old, unused
	Boosts: { [string]: number }, -- bronze-token boosts on this zoo's enclosures: plot -> os.time() it ends
	PendingBoosts: { [string]: number }, -- tokens spent while the owner was away: plot -> minutes waiting
	Tokens: { [string]: string }, -- bronze tokens this player spent: zoo owner UserId -> UTC date
	ZooCode: string, -- this zoo's permanent visiting code ("" until one is claimed)
	Liked: { [string]: number }, -- zoos this player liked: owner UserId -> week number
	Likes: number, -- likes this zoo has had from visitors
	Photo: { number }, -- the billboard photo camera: position x,y,z + look x,y,z (empty = default view)
	-- The player's Settings menu choices. MusicVol/SfxVol are 0-1 sliders (Cam, 16 Dec); the old
	-- on/off switches (Music/Sfx) still count as 0 when they were turned off.
	Settings: { Music: boolean, Sfx: boolean?, MusicVol: number?, SfxVol: number? },
	Tips: { [string]: boolean }, -- one-off tips Nikki has already given (e.g. Tips.Toilets)
	GiftDay: number, -- UTC day number (os.time() // 86400) the daily gift was last opened
	ZooBoostUntil: number, -- daily gift: whole-zoo income boost ends at this os.time()
	LuckyRolls: { Plot: string, Left: number }?, -- daily gift: extra luck on the next spins in one enclosure
	Stamps: { { U: number, N: string, D: number } }, -- zoo passport: zoos visited (UserId, name, UTC day); U = 0 is Zoo Island
	StampRewards: number, -- passport milestones already rewarded (Config.Passport.Milestones)
	Gate: string, -- zoo gate (Cam, 17 Dec): "Open" to everyone, "Friends" only, or "Closed"
	StarterPack: number, -- starter pack enclosures bought but not placed yet (0 or 1)
	StarterClaimed: boolean, -- the starter pack game pass has been turned into an enclosure
	LuckBoostUntil: number, -- daily gift (17 Dec): every spin has extra luck until this os.time()
	VipUntil: number, -- the VIP visitor tours the zoo until this os.time()
	VipLeft: number, -- VIP seconds on hold while the keeper isn't in their own zoo (Cam, 23 Dec: a paid
	-- VIP keeps its time when they leave; the clock only runs in their own zoo)
	VipWho: number, -- which of the VIP characters is visiting (0 = pick one), so the same VIP comes back
	Receipts: { string }, -- the last few Robux purchase ids granted (so none is granted twice)
	Found: { string }, -- collection book: every animal id the player has ever got
	BookRewards: { string }, -- collection book: zones whose completion reward was claimed
	IncomeRate: number, -- usual coins a minute from visitors, without boosts (OfflineEarnings)
	IncomeSamples: number, -- minutes of play averaged into IncomeRate so far (stops at the average's length)
	LastInZoo: number, -- os.time() the keeper was last in their own open zoo (0 = never)
}

local PlayerData = {}

local store: DataStore? = nil
local cache: { [Player]: Data } = {}
local loaded: { [Player]: boolean } = {}
local home: { [Player]: boolean } = {} -- the player is in their own zoo (their VIP's clock runs)

local function defaultData(): Data
	return {
		Coins = Config.StartingCoins,
		Tips = {},
		UnlockedZones = { "Garden" },
		Animals = {},
		Plots = {},
		MetKeeper = false,
		TicketOffice = false,
		Luck = {},
		Areas = { "Starter" },
		AutoSell = {},
		Storage = {},
		UsedBuild = false,
		Amenities = {},
		Paths = {},
		PathStyle = {},
		PathTurn = {},
		ZooDecor = {},
		LandV = 2,
		BoostDay = "",
		Boost = nil,
		Boosts = {},
		PendingBoosts = {},
		Tokens = {},
		ZooCode = "",
		Liked = {},
		Likes = 0,
		Photo = {},
		Settings = { Music = true },
		GiftDay = 0,
		ZooBoostUntil = 0,
		LuckyRolls = nil,
		Stamps = {},
		StampRewards = 0,
		Gate = "Open",
		StarterPack = 0,
		StarterClaimed = false,
		VipUntil = 0,
		VipLeft = 0,
		VipWho = 0,
		LuckBoostUntil = 0,
		Receipts = {},
		Found = {},
		BookRewards = {},
		IncomeRate = 0,
		IncomeSamples = 0,
		LastInZoo = 0,
	}
end

-- Saves from before free-build land (Cam, 16 Dec round 4): bought areas came with fixed
-- plots and paths, and amenities sat on the 5-stud grid. Keep everything where it was: built
-- plots past the starter area become placed enclosures, the areas' old paths become laid
-- path tiles, and amenity positions move to the half grid.
local function upgradeLand(data: any)
	if data.LandV == 2 then
		return
	end
	for _, item in data.Amenities do
		item.X *= 2
		item.Z *= 2
	end
	for k, saved in data.Plots do
		local n = tonumber(k)
		local legacy = if n and n > 4 then ZooAreas.Plots[n] else nil
		if legacy and not saved.At then
			saved.At = { X = math.floor((legacy.Centre.X - 12.5) / 5 + 0.5), Z = math.floor((legacy.Centre.Z - 12.5) / 5 + 0.5), T = legacy.Turn }
		end
	end
	local seen: { [string]: boolean } = {}
	for _, id in data.Areas do
		local area = ZooAreas.ById[id]
		if area and id ~= "Starter" then
			for _, r in area.Paths do
				for x = r.MinX, r.MaxX - 5, 5 do
					for z = r.MinZ, r.MaxZ - 5, 5 do
						local k = math.floor(x / 5) .. "," .. math.floor(z / 5)
						if not seen[k] then
							seen[k] = true
							table.insert(data.Paths, k)
						end
					end
				end
			end
		end
	end
	data.LandV = 2
end

-- A combined enclosure is only one if both halves say so. Anything else goes back to ordinary
-- enclosures (none of their animals or decor are lost).
local function checkJoins(data: any)
	for k, saved in data.Plots do
		local lead = if saved.JoinedTo then data.Plots[tostring(saved.JoinedTo)] else nil
		if saved.JoinedTo and not (lead and lead.Join == tonumber(k) and lead.Pen == saved.Pen and lead.At and saved.At) then
			saved.JoinedTo = nil
		end
	end
	for k, saved in data.Plots do
		local second = if saved.Join then data.Plots[tostring(saved.Join)] else nil
		if saved.Join and not (second and second.JoinedTo == tonumber(k)) then
			saved.Join = nil
		elseif second then
			-- (A server still on an older version may have let animals into the second half.)
			for _, id in second.Animals do
				table.insert(saved.Animals, id)
			end
			second.Animals = {}
		end
	end
end

-- Fill in any fields added since the player last saved.
local function reconcile(data: any): Data
	local fresh = defaultData()
	if type(data) ~= "table" then
		return fresh
	end
	local old = data.LandV == nil
	for key, value in pairs(fresh :: any) do
		if data[key] == nil then
			data[key] = value
		end
	end
	if old then
		data.LandV = 1
	end
	upgradeLand(data)
	checkJoins(data)
	return data :: Data
end

local function withRetries<T>(label: string, fn: () -> T, attempts: number?): (boolean, T?)
	local lastErr: any = nil
	for attempt = 1, attempts or 3 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(attempt)
	end
	warn(("[PlayerData] %s failed: %s"):format(label, tostring(lastErr)))
	return false, nil
end

-- Adds every animal the player has now (enclosures, Animal House, history) to the
-- collection book, so saves from before the book fill it in.
local function fillBook(data: Data)
	local found = data.Found
	local seen: { [string]: boolean } = {}
	for _, id in found do
		seen[id] = true
	end
	local function add(id: string?)
		if id and not seen[id] then
			seen[id] = true
			table.insert(found, id)
		end
	end
	for _, a in data.Animals do
		add(a.Id)
	end
	for _, a in data.Storage do
		add(a.Id)
	end
	for _, plot in data.Plots do
		for _, id in plot.Animals do
			add(id)
		end
	end
end

-- Zones with every animal found, and whether each one's reward is still to claim.
function PlayerData.BookZones(data: Data): { [string]: boolean }
	local seen: { [string]: boolean } = {}
	for _, id in data.Found do
		seen[id] = true
	end
	local done = {}
	for zone, ids in zoneIds do
		local all = true
		for _, id in ids do
			if not seen[id] then
				all = false
				break
			end
		end
		if all then
			done[zone] = not table.find(data.BookRewards, zone)
		end
	end
	return done
end

local function mirror(player: Player)
	local data = cache[player]
	if not data then
		return
	end
	fillBook(data)
	local claimable = 0
	for _, waiting in PlayerData.BookZones(data) do
		if waiting then
			claimable += 1
		end
	end
	player:SetAttribute("BookFound", #data.Found)
	player:SetAttribute("BookReward", if claimable > 0 then claimable else nil)
	player:SetAttribute("Coins", data.Coins)
	player:SetAttribute("UnlockedZones", table.concat(data.UnlockedZones, ","))
	player:SetAttribute("AnimalCount", #data.Animals)
	player:SetAttribute("TutorialDone", PlayerData.TutorialDone(data))
	player:SetAttribute("NextZone", PenCatalog.NextZone(data.Plots))
	player:SetAttribute("Areas", table.concat(data.Areas, ","))
	local stored = {}
	for _, a in data.Storage do
		table.insert(stored, a.Id)
	end
	player:SetAttribute("Storage", table.concat(stored, ","))
	local hasHouse = false
	for _, item in data.Amenities do
		hasHouse = hasHouse or item.K == "AnimalHouse"
	end
	player:SetAttribute("HasAnimalHouse", hasHouse)
	-- Auto-release choices, one attribute per enclosure: "AutoSell_<plot>" = "Common,Uncommon".
	for i = 1, 128 do
		local saved = data.Plots[tostring(i)]
		local value = if saved and saved.AutoSell and #saved.AutoSell > 0 then table.concat(saved.AutoSell, ",") else nil
		if player:GetAttribute("AutoSell_" .. i) ~= value then
			player:SetAttribute("AutoSell_" .. i, value)
		end
	end
	player:SetAttribute("BoostDay", data.BoostDay)
	player:SetAttribute("ZooCode", if data.ZooCode ~= "" then data.ZooCode else nil)
	player:SetAttribute("Likes", data.Likes)
	local today = os.time() // 86400
	player:SetAttribute("GiftReady", data.GiftDay ~= today)
	player:SetAttribute("ZooBoostUntil", if data.ZooBoostUntil > os.time() then data.ZooBoostUntil else nil)
	local lucky = data.LuckyRolls
	player:SetAttribute("LuckyRolls", if lucky and lucky.Left > 0 then lucky.Left else nil)
	player:SetAttribute("LuckyPlot", if lucky and lucky.Left > 0 then tonumber(lucky.Plot) else nil)
	local luckyPlot = if lucky and lucky.Left > 0 then data.Plots[lucky.Plot] else nil
	local luckyPen = if luckyPlot then PenCatalog.ById[luckyPlot.Pen] else nil
	player:SetAttribute("LuckyPen", if luckyPen then luckyPen.Name else nil)
	player:SetAttribute("Stamps", #data.Stamps)
	player:SetAttribute("StarterPack", if data.StarterPack > 0 then data.StarterPack else nil)
	player:SetAttribute("StarterClaimed", data.StarterClaimed)
	player:SetAttribute("LuckBoostUntil", if data.LuckBoostUntil > os.time() then data.LuckBoostUntil else nil)
	player:SetAttribute("VipUntil", if data.VipUntil > os.time() then data.VipUntil else nil)
	player:SetAttribute("VipLeft", if data.VipLeft > 0 then data.VipLeft else nil)
	local set = data.Settings
	player:SetAttribute("MusicVol", set.MusicVol or (if set.Music == false then 0 else 1))
	player:SetAttribute("SfxVol", set.SfxVol or (if set.Sfx == false then 0 else 1))
	for zone, level in data.Luck do
		player:SetAttribute("Luck_" .. zone, level)
	end
end

-- The tutorial is over once the player has met the keeper, has an animal and owns the ticket office.
function PlayerData.TutorialDone(data: Data): boolean
	return data.MetKeeper and data.TicketOffice and #data.Animals > 0
end

local function key(player: Player): string
	return "Player_" .. player.UserId
end

-- Safe saving (Cam, 17 Dec, before launch) -----------------------------------------------
-- Every read-and-write goes through UpdateAsync with a SESSION LOCK stored in the save
-- (_Lock = { J = server JobId, T = time }). Only the server holding the lock may write, so
-- two servers can never both save the same zoo (no lost or duplicated progress when players
-- fly between zoos). The lock is released when the player leaves or teleports; if a server
-- crashes, the lock goes stale after LOCK_STALE seconds (autosaves keep it fresh) or is taken
-- over after the new server has waited LOCK_WAIT seconds for the old one to let go.
-- A copy of each save is also kept once a day in a backup store (BACKUP_STORE) so a bad save
-- can be rolled back by hand.
local LOCK_STALE = 300
local LOCK_WAIT = 20
local BACKUP_STORE = Config.DataStoreName .. "_Backup"
local backupStore: DataStore? = nil
local jobId = if game.JobId ~= "" then game.JobId else "Studio"

local function lockOf(raw: any): { J: string, T: number }?
	local lock = if type(raw) == "table" then raw._Lock else nil
	return if type(lock) == "table" and type(lock.J) == "string" and type(lock.T) == "number" then lock else nil
end

-- What gets written: the player's data plus this server's lock (or no lock when releasing).
local function stamped(data: Data, release: boolean): any
	local out = table.clone(data :: any)
	out._Lock = if release then nil else { J = jobId, T = os.time() }
	-- The VIP's time is saved as time left, so it waits while the keeper is away.
	out.VipLeft = (data.VipLeft or 0) + math.max(0, (data.VipUntil or 0) - os.time())
	out.VipUntil = 0
	return out
end

local function keepBackup(player: Player, data: any)
	if not backupStore or type(data) ~= "table" then
		return
	end
	local day = os.time() // 86400
	task.spawn(function()
		pcall(function()
			(backupStore :: DataStore):SetAsync(("Player_%d_%d"):format(player.UserId, day % 7), data, { player.UserId })
		end)
	end)
end

local function load(player: Player)
	local data: Data
	if store then
		local started = os.clock()
		local result: any = nil
		local ok = false
		while true do
			local busy = false
			ok = withRetries("Load " .. player.Name, function()
				return (store :: DataStore):UpdateAsync(key(player), function(old: any)
					busy = false
					local lock = lockOf(old)
					local waited = os.clock() - started
					if lock and lock.J ~= jobId and os.time() - lock.T < LOCK_STALE and waited < LOCK_WAIT then
						busy = true -- another server still has this zoo open: wait for it to save
						return nil
					end
					result = old
					local out = if type(old) == "table" then table.clone(old) else {}
					out._Lock = { J = jobId, T = os.time() }
					return out, { player.UserId }
				end)
			end)
			if not ok or not busy or player.Parent == nil then
				break
			end
			task.wait(2)
		end
		if not ok then
			if RunService:IsStudio() then
				-- Usually means Studio API access is off. Play with a fresh,
				-- unsaved zoo so testing still works.
				warn("[PlayerData] Using unsaved test data. Turn on Studio Access to API Services to test saving.")
				cache[player] = defaultData()
				mirror(player)
				player:SetAttribute("Saving", false)
				player:SetAttribute("DataLoaded", true)
				return
			end
			-- Never let a failed load overwrite a real save.
			player:Kick("Tiny Zoo couldn't load your zoo. Please rejoin in a moment.")
			return
		end
		if type(result) == "table" then
			keepBackup(player, result)
			result = table.clone(result)
			result._Lock = nil
		end
		data = reconcile(result)
		-- Saves from before 23 Dec hold an end time: put what's left of it on hold too.
		if (data.VipUntil or 0) > os.time() then
			data.VipLeft += data.VipUntil - os.time()
		end
		data.VipUntil = 0
	else
		data = defaultData()
		if StoreVideo.On() then
			-- Filming the store video: the showcase zoo, in memory only.
			local FilmZoo = require(script.Parent.Parent:WaitForChild("StudioTools"):WaitForChild("FilmZoo")) :: any
			if StoreVideo.TikTok() then
				local TikTokZoos = require(script.Parent.Parent:WaitForChild("StudioTools"):WaitForChild("TikTokZoos")) :: any
				data = TikTokZoos.Fill(data, StoreVideo.Mode())
			else
				data = FilmZoo.Fill(data)
			end
		end
	end
	if player.Parent == nil then
		-- They left while loading: let go of the lock straight away.
		if store then
			task.spawn(function()
				pcall(function()
					(store :: DataStore):UpdateAsync(key(player), function(old: any)
						local lock = lockOf(old)
						if not lock or lock.J ~= jobId then
							return nil
						end
						local out = table.clone(old)
						out._Lock = nil
						return out
					end)
				end)
			end)
		end
		return
	end
	cache[player] = data
	loaded[player] = store ~= nil
	mirror(player)
	-- Lets the Studio Dev panel show whether this session's progress is being saved.
	player:SetAttribute("Saving", store ~= nil)
	player:SetAttribute("DataLoaded", true)
end

-- Writes the player's data if this server still holds their lock. release = let go of the
-- lock (leaving or teleporting). Returns true once the data is safely in the DataStore.
local function write(player: Player, release: boolean): boolean
	local data = cache[player]
	if not (store and data and loaded[player]) then
		return false
	end
	local lostLock = false
	local ok = withRetries("Save " .. player.Name, function()
		(store :: DataStore):UpdateAsync(key(player), function(old: any)
			lostLock = false
			local lock = lockOf(old)
			if lock and lock.J ~= jobId then
				lostLock = true -- another server took this zoo over: never overwrite its progress
				return nil
			end
			return stamped(data, release), { player.UserId }
		end)
		return true
	end, if release then 5 else 3)
	if lostLock then
		warn(("[PlayerData] %s's zoo is open on another server; this server stops saving it."):format(player.Name))
		loaded[player] = false
		if player.Parent and not release then
			player:Kick("Your zoo was opened somewhere else. Please rejoin.")
		end
		return false
	end
	return ok == true
end

local function save(player: Player)
	write(player, false)
end

-- Public API -----------------------------------------------------------------

-- A brand-new save, not tied to anyone.
function PlayerData.Blank(): Data
	return defaultData()
end

-- How many animals can live in an enclosure: twice as many once it's combined with another.
-- The second half holds none of its own.
function PlayerData.Capacity(saved: Plot): number
	if saved.JoinedTo then
		return 0
	end
	return Config.MaxAnimalsPerPen * (if saved.Join then 2 else 1)
end

-- Reads another player's save without loading it as theirs (tour servers show an offline
-- keeper's zoo from it). The copy is never saved. nil if there's no save or it can't be read.
function PlayerData.Peek(userId: number): Data?
	if not store then
		return nil
	end
	local ok, result = withRetries("Peek " .. userId, function()
		return (store :: DataStore):GetAsync("Player_" .. userId)
	end)
	if not ok or type(result) ~= "table" then
		return nil
	end
	return reconcile(result)
end

-- Saves now and stops this server saving the player again (they're teleporting to another
-- server, which loads the save; a late save from here could overwrite newer progress there).
-- Resume undoes it if the teleport fails.
function PlayerData.SaveForTeleport(player: Player): boolean
	if not (store and cache[player] and loaded[player]) then
		return store == nil or not loaded[player]
	end
	local ok = write(player, true)
	if ok then
		loaded[player] = false
	end
	return ok
end

function PlayerData.Resume(player: Player)
	if cache[player] and store then
		loaded[player] = true
		task.spawn(save, player) -- take the lock back
	end
end

-- VIP visitor (Cam, 23 Dec): it's paid for, so its time only runs while the keeper is in
-- their own zoo. PlotService calls this once they are; the saved time left starts again.
function PlayerData.ResumeVip(player: Player)
	local data = cache[player]
	if not data then
		return
	end
	home[player] = true
	if data.VipLeft > 0 then
		data.VipUntil = math.max(os.time(), data.VipUntil) + data.VipLeft
		data.VipLeft = 0
		data.ZooBoostUntil = math.max(data.ZooBoostUntil, data.VipUntil) -- and their x2
		PlayerData.Refresh(player)
	end
end

-- Adds VIP time (a purchase). Runs straight away in their own zoo; otherwise waits for them.
function PlayerData.AddVip(player: Player, seconds: number): boolean
	local data = cache[player]
	if not data then
		return false
	end
	local now = os.time()
	if data.VipUntil <= now and data.VipLeft <= 0 then
		data.VipWho = 0 -- a new visit: a new VIP
	end
	if home[player] then
		-- Adds to whatever double income is running (daily gift, passport or an earlier VIP).
		local running = math.max(now, data.ZooBoostUntil, data.VipUntil)
		data.VipUntil = running + seconds
		data.ZooBoostUntil = data.VipUntil
	else
		data.VipLeft += seconds
	end
	PlayerData.Refresh(player)
	return true
end

-- Saves now (after a Robux purchase), rather than waiting for the player to leave.
-- True once the save is safely stored.
function PlayerData.SaveNow(player: Player): boolean
	return write(player, false)
end

-- True once the player's real save has loaded (not the stand-in used while loading).
function PlayerData.IsLoaded(player: Player): boolean
	return loaded[player] == true
end

-- Puts an animal in the player's collection book (as soon as it's won, even if released).
function PlayerData.MarkFound(player: Player, id: string)
	local data = cache[player]
	if data and not table.find(data.Found, id) then
		table.insert(data.Found, id)
		mirror(player)
	end
end

function PlayerData.Get(player: Player): Data?
	return cache[player]
end

function PlayerData.GetCoins(player: Player): number
	local data = cache[player]
	return if data then data.Coins else 0
end

function PlayerData.AddCoins(player: Player, amount: number, reason: string?)
	local data = cache[player]
	if not data then
		return
	end
	EconomyLog.Earn(player, amount, reason or "Other")
	data.Coins = math.max(0, math.floor(data.Coins + amount))
	mirror(player)
end

-- Returns true and takes the coins only if the player can afford it.
function PlayerData.SpendCoins(player: Player, amount: number, reason: string?): boolean
	local data = cache[player]
	if not data or amount < 0 or data.Coins < amount then
		return false
	end
	EconomyLog.Spend(player, amount, reason or "Other")
	data.Coins -= amount
	mirror(player)
	return true
end

-- Studio testing only: wipe this player's data back to a new save.
function PlayerData.Reset(player: Player)
	if not cache[player] then
		return
	end
	cache[player] = defaultData()
	for name in player:GetAttributes() do
		if name:sub(1, 5) == "Luck_" then
			player:SetAttribute(name, nil)
		end
	end
	mirror(player)
end

-- Studio testing only: replace the saved zoo with a brand-new one and write it straight away,
-- so the next Play starts from the very beginning (tutorial, empty land, starting coins).
-- Returns true if the blank save reached the DataStore (false when saving is off).
function PlayerData.Wipe(player: Player): boolean
	if not cache[player] then
		return false
	end
	cache[player] = defaultData()
	mirror(player)
	if not (store and loaded[player]) then
		return false
	end
	return write(player, false)
end

function PlayerData.Refresh(player: Player)
	mirror(player)
end

function PlayerData.Start()
	-- Settings menu choices (only known keys; volumes 0-1).
	local settingsRemote = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Settings") :: RemoteEvent
	settingsRemote.OnServerEvent:Connect(function(player: Player, key: unknown, value: unknown)
		local data = cache[player]
		if data and key == "Music" and type(value) == "boolean" then
			data.Settings.Music = value
			mirror(player)
		elseif data and key == "Sfx" and type(value) == "boolean" then
			data.Settings.Sfx = value
			mirror(player)
		elseif data and (key == "MusicVol" or key == "SfxVol") and type(value) == "number" and value == value then
			(data.Settings :: any)[key] = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
			mirror(player)
		end
	end)
	-- Filming the store video never opens a save (see shared/StoreVideo).
	local filming = StoreVideo.On()
	local ok, result = pcall(function(): DataStore?
		return if filming then nil else DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if filming then
		print("[PlayerData] Filming: the showcase zoo is in memory only, and nothing is saved.")
	elseif ok then
		store = result
		local okBackup, backup = pcall(function()
			return DataStoreService:GetDataStore(BACKUP_STORE)
		end)
		backupStore = if okBackup then backup else nil
	else
		warn("[PlayerData] DataStore unavailable, progress will not save this session.",
			"In Studio, turn on Experience Settings > Security > Enable Studio Access to API Services.")
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		write(player, true)
		cache[player] = nil
		loaded[player] = nil
		home[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(Config.AutosaveSeconds)
			for player in pairs(cache) do
				task.spawn(save, player)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in pairs(cache) do
			pending += 1
			task.spawn(function()
				write(player, true)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait()
		end
	end)
end

return PlayerData
