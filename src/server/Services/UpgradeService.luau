--!strict
-- The Enclosure upgrades menu (press F at a built enclosure):
-- * BuyLuck: raise this zone's gacha luck one level (see Luck and Config.Luck).
-- * RemoveEnclosure: take the enclosure down (PlotService.RemoveEnclosure).
-- * Combine, other: join this enclosure with the matching one beside it (PlotService.Combine).
-- * FromHouse, index: move an animal from the Animal House into this enclosure.
-- * Place: buy one decor piece and put it in the enclosure (see DecorKit for the build rules).
-- * Remove: pick a placed piece up again (refunds Config.Decor.RefundShare of its price).
-- Decor is purely for looks. The server checks everything; the client's ghost is a preview.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local Luck = require(Shared:WaitForChild("Luck"))
local Economy = require(Shared:WaitForChild("Economy"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Workspace = game:GetService("Workspace")

local UpgradeService = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local busy: { [Player]: boolean } = {}

local function whole(v: unknown, lo: number, hi: number): number?
	if type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi then
		return v
	end
	return nil
end

local function buyLuck(player: Player, data: PlayerData.Data, pen: PenCatalog.Pen): (boolean, any)
	local level = data.Luck[pen.Zone] or 0
	local cost = Luck.NextCost(pen.Zone, level)
	if not cost then
		return false, "Luck is already at its best for this zone!"
	end
	if not PlayerData.SpendCoins(player, cost, "Luck") then
		return false, ("You need %s coins for the next luck level."):format(Economy.Format(cost))
	end
	data.Luck[pen.Zone] = level + 1
	EconomyLog.Milestone(player, ("Luck_%s_%d"):format(pen.Zone, level + 1))
	PlayerData.Refresh(player)
	return true, level + 1
end

-- A free piece's position: any number from 0 to 5, kept to 0.05 of a cell.
-- Today's date in UTC, the day the daily boost resets.
function UpgradeService.Today(): string
	return os.date("!%Y-%m-%d") :: string
end

-- Is this plot boosted right now? (VisitorService doubles its viewing fees.) Visitors' bronze
-- tokens boost one enclosure each.
function UpgradeService.BoostFor(data: PlayerData.Data, plot: number): number
	local untilTime = data.Boosts[tostring(plot)]
	if untilTime and os.time() < untilTime then
		return Config.Boost.Multiplier
	end
	return 1
end

-- The daily gift's (and passport rewards') whole-zoo income boost: every coin visitors pay.
function UpgradeService.ZooBoostFor(data: PlayerData.Data): number
	if (data.ZooBoostUntil or 0) > os.time() or (data.VipUntil or 0) > os.time() then
		return Config.DailyGift.IncomeMultiplier
	end
	return 1
end

-- Sparkles over a boosted enclosure while it lasts (a few cheap particles).
local function sparkle(plot: number, seconds: number)
	local centre = ZooPlots.Centres[plot]
	if not centre or seconds <= 0 then
		return
	end
	for _, n in ZooPlots.Halves(plot) do -- a combined enclosure sparkles as one
		local old = Workspace:FindFirstChild("BoostSparkles_" .. n)
		if old then
			old:Destroy()
		end
	end
	local middle, size = ZooPlots.Whole(plot)
	local part = Instance.new("Part")
	part.Name = "BoostSparkles_" .. plot
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = size + Vector3.new(-3, 1, -3)
	part.Position = middle + Vector3.new(0, 4, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110))
	emitter.LightEmission = 0.6
	emitter.Rate = 6
	emitter.Lifetime = NumberRange.new(1.2, 2)
	emitter.Speed = NumberRange.new(1, 2)
	emitter.Size = NumberSequence.new(0.8, 0)
	emitter.Parent = part
	part.Parent = Workspace
	task.delay(seconds, function()
		part:Destroy()
	end)
end

-- Sparkles over a boosted enclosure until its boost ends (replacing any already there).
function UpgradeService.Sparkle(plot: number, seconds: number)
	sparkle(plot, seconds)
end

local function free(v: unknown): number?
	if type(v) == "number" and v == v and v >= 0 and v <= 5 then
		return math.floor(v * 20 + 0.5) / 20
	end
	return nil
end

local function place(player: Player, plot: number, saved: PlayerData.Plot, pen: PenCatalog.Pen, args: { any }): (boolean, any)
	local name = args[1]
	local info = if type(name) == "string" then DecorKit.Info(name) else nil
	local isFree = info ~= nil and info.Free
	local x = if isFree then free(args[2]) else whole(args[2], 0, 4)
	local z = if isFree then free(args[3]) else whole(args[3], 0, 4)
	local turn = whole(args[4], 0, 3)
	if not (info and x and z and turn) or info.Theme ~= pen.Theme then
		return false, "That piece doesn't go in this enclosure."
	end
	local items = saved.Decor or {}
	local ok, result = DecorKit.Check(items, info, x, z, turn)
	if not ok then
		return false, result
	end
	if not PlayerData.SpendCoins(player, info.Price, "Decor_" .. info.Kind) then
		return false, ("You need %d coins for that."):format(info.Price)
	end
	local item: DecorKit.Item = { P = info.Name, X = x, Z = z, L = result :: number, T = turn }
	table.insert(items, item)
	saved.Decor = items
	local data = PlayerData.Get(player)
	if data then
		data.UsedBuild = true
	end
	PlotService.RenderDecor(plot, item)
	return true, nil
end

local function remove(player: Player, plot: number, saved: PlayerData.Plot, args: { any }): (boolean, any)
	local x, z, level = free(args[1]), free(args[2]), whole(args[3], 0, Config.Decor.MaxHeight)
	if not (x and z and level) then
		return false, "Couldn't find that piece."
	end
	local items = saved.Decor or {}
	for i, item in items do
		if math.abs(item.X - x) < 0.01 and math.abs(item.Z - z) < 0.01 and item.L == level then
			local ok, err = DecorKit.CanRemove(items, item)
			if not ok then
				return false, err
			end
			table.remove(items, i)
			local info = DecorKit.Info(item.P)
			if info then
				PlayerData.AddCoins(player, math.floor(info.Price * Config.Decor.RefundShare), "DecorRefund")
			end
			PlotService.RenderDecor(plot, nil)
			return true, nil
		end
	end
	return false, "Nothing to pick up there."
end

local function onInvoke(player: Player, action: unknown, plot: unknown, ...: any): (boolean, any)
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can change this enclosure."
	end
	local plotNum = whole(plot, 1, 99)
	local saved = if plotNum then PlotService.GetPlot(plotNum) else nil
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	local data = PlayerData.Get(player)
	if not (plotNum and saved and pen and data) then
		return false, "Build an enclosure first."
	end
	if busy[player] then
		return false, "One moment..."
	end
	busy[player] = true
	local ok, result
	if action == "BuyLuck" then
		ok, result = buyLuck(player, data, pen)
	elseif action == "RemoveEnclosure" then
		ok, result = PlotService.RemoveEnclosure(player, plotNum)
	elseif action == "Combine" then
		local other = whole((...), 1, 99)
		if other then
			ok, result = PlotService.Combine(player, plotNum, other)
		else
			ok, result = false, "Something went wrong."
		end
	elseif action == "FromHouse" then
		local index = whole((...), 1, Config.Storage.Max)
		if index then
			ok, result = PlotService.FromAnimalHouse(player, plotNum, index)
		else
			ok, result = false, "Something went wrong."
		end
	elseif action == "Place" or action == "Remove" then
		if not pen.Theme then
			ok, result = false, "This enclosure can't be decorated."
		elseif action == "Place" then
			ok, result = place(player, plotNum, saved, pen, { ... })
		else
			ok, result = remove(player, plotNum, saved, { ... })
		end
	else
		ok, result = false, "Something went wrong."
	end
	busy[player] = nil
	return ok, result
end

function UpgradeService.Start()
	remote.OnServerInvoke = onInvoke
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return UpgradeService
