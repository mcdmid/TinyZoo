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
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

export type Animal = {
	Id: string, -- species id, e.g. "Garden_Bunny"
	Rarity: string,
}

-- One built enclosure. Plots are keyed "1"-"40" (string keys save safely in a DataStore);
-- see ZooAreas for which plots are in which land area.
export type Plot = {
	Pen: string, -- PenCatalog id
	Animals: { string }, -- animal ids living in it, max Config.MaxAnimalsPerPen
	Decor: { { P: string, X: number, Z: number, L: number, T: number } }?, -- placed decor (see DecorKit)
	Waiting: string?, -- a full enclosure's newly won animal, waiting to be released or swapped in
	AutoSell: { string }?, -- rarities released straight away when won for this enclosure while it's full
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
	Amenities: { { K: string, X: number, Z: number, T: number } }, -- toilets, snack stalls... (see Amenities)
	BoostDay: string, -- UTC date ("2026-12-15") the daily boost was last used
	Boost: { Plot: number, Until: number }?, -- the running boost (Until is os.time())
	Settings: { Music: boolean, Sfx: boolean? }, -- the player's Settings menu choices
}

local PlayerData = {}

local store: DataStore? = nil
local cache: { [Player]: Data } = {}
local loaded: { [Player]: boolean } = {}

local function defaultData(): Data
	return {
		Coins = Config.StartingCoins,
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
		BoostDay = "",
		Boost = nil,
		Settings = { Music = true },
	}
end

-- Fill in any fields added since the player last saved.
local function reconcile(data: any): Data
	local fresh = defaultData()
	if type(data) ~= "table" then
		return fresh
	end
	for key, value in pairs(fresh :: any) do
		if data[key] == nil then
			data[key] = value
		end
	end
	return data :: Data
end

local function withRetries<T>(label: string, fn: () -> T): (boolean, T?)
	local lastErr: any = nil
	for attempt = 1, 3 do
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

local function mirror(player: Player)
	local data = cache[player]
	if not data then
		return
	end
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
	for i = 1, 64 do
		local saved = data.Plots[tostring(i)]
		local value = if saved and saved.AutoSell and #saved.AutoSell > 0 then table.concat(saved.AutoSell, ",") else nil
		if player:GetAttribute("AutoSell_" .. i) ~= value then
			player:SetAttribute("AutoSell_" .. i, value)
		end
	end
	player:SetAttribute("BoostDay", data.BoostDay)
	player:SetAttribute("MusicOn", data.Settings.Music ~= false)
	player:SetAttribute("SfxOn", data.Settings.Sfx ~= false)
	player:SetAttribute("BoostPlot", if data.Boost then data.Boost.Plot else nil)
	player:SetAttribute("BoostUntil", if data.Boost then data.Boost.Until else nil)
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

local function load(player: Player)
	local data: Data
	if store then
		local ok, result = withRetries("Load " .. player.Name, function()
			return (store :: DataStore):GetAsync(key(player))
		end)
		if not ok then
			if RunService:IsStudio() then
				-- Usually means Studio API access is off. Play with a fresh,
				-- unsaved zoo so testing still works.
				warn("[PlayerData] Using unsaved test data. Turn on Studio Access to API Services to test saving.")
				cache[player] = defaultData()
				mirror(player)
				player:SetAttribute("DataLoaded", true)
				return
			end
			-- Never let a failed load overwrite a real save.
			player:Kick("Tiny Zoo couldn't load your zoo. Please rejoin in a moment.")
			return
		end
		data = reconcile(result)
	else
		data = defaultData()
	end
	if player.Parent == nil then
		return
	end
	cache[player] = data
	loaded[player] = true
	mirror(player)
	player:SetAttribute("DataLoaded", true)
end

local function save(player: Player)
	local data = cache[player]
	if not (store and data and loaded[player]) then
		return
	end
	withRetries("Save " .. player.Name, function()
		(store :: DataStore):SetAsync(key(player), data, { player.UserId })
		return nil
	end)
end

-- Public API -----------------------------------------------------------------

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

function PlayerData.Refresh(player: Player)
	mirror(player)
end

function PlayerData.Start()
	-- Settings menu choices (only known keys, only booleans).
	local settingsRemote = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Settings") :: RemoteEvent
	settingsRemote.OnServerEvent:Connect(function(player: Player, key: unknown, value: unknown)
		local data = cache[player]
		if data and key == "Music" and type(value) == "boolean" then
			data.Settings.Music = value
			mirror(player)
		elseif data and key == "Sfx" and type(value) == "boolean" then
			data.Settings.Sfx = value
			mirror(player)
		end
	end)
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[PlayerData] DataStore unavailable, progress will not save this session.",
			"In Studio, turn on Experience Settings > Security > Enable Studio Access to API Services.")
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		save(player)
		cache[player] = nil
		loaded[player] = nil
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
				save(player)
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
