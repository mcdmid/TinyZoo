--!strict
-- Places, saves and builds the zoo owner's amenities (toilets, snack stalls...; see
-- src/shared/Amenities.luau). The client's build mode calls the "Amenities" remote:
--   ("Place", kind, cellX, cellZ, turn) -> ok, error
--   ("Remove", cellX, cellZ) -> ok, error   (picked-up amenities refund their price)
--   ("Move", oldX, oldZ, x, z, turn) -> ok, error   (free)
-- Models live in Workspace.Amenities, each with K/X/Z/T attributes for the client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local AmenityModels = require(Shared:WaitForChild("AmenityModels"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))

local AmenityService = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Amenities") :: RemoteFunction
local GROUND = MapLayout.GroundHeight

local folder: Folder

local function render(item: Amenities.Item, pop: boolean)
	local kind = Amenities.ById[item.K]
	local model = if kind then AmenityModels.Build(item.K) else nil
	if not kind or not model then
		return
	end
	model:PivotTo(Amenities.CFrame(kind, item.X, item.Z, item.T, GROUND))
	model:SetAttribute("Amenity", true)
	model:SetAttribute("K", item.K)
	model:SetAttribute("X", item.X)
	model:SetAttribute("Z", item.Z)
	model:SetAttribute("T", item.T)
	if pop then
		local at = Workspace:GetServerTimeNow()
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part:SetAttribute("PopAt", at)
			end
		end
	end
	model.Parent = folder
end

local function renderAll()
	folder:ClearAllChildren()
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
	if not data then
		return
	end
	for _, item in data.Amenities do
		render(item, false)
	end
end

local function int(value: unknown, min: number, max: number): number?
	if type(value) ~= "number" or value ~= value or value % 1 ~= 0 or value < min or value > max then
		return nil
	end
	return value
end

local function onRemote(player: Player, action: unknown, a: unknown, b: unknown, c: unknown, d: unknown, e: unknown): (boolean, string?)
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can build here."
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "Still loading your zoo."
	end
	if action == "Place" then
		local kind = if type(a) == "string" then Amenities.ById[a] else nil
		local x, z, turn = int(b, -400, 400), int(c, -400, 400), int(d, 0, 3)
		if not (kind and x and z and turn) then
			return false, "Something went wrong."
		end
		local ok, err = ZooLand.CheckAmenity(ZooLand.FromData(data), kind, x, z, turn)
		if not ok then
			return false, err
		end
		if not PlayerData.SpendCoins(player, kind.Price, "Amenity_" .. kind.Id) then
			return false, ("You need %d coins for that."):format(kind.Price)
		end
		local item: Amenities.Item = { K = kind.Id, X = x, Z = z, T = turn }
		table.insert(data.Amenities, item)
		data.UsedBuild = true
		EconomyLog.Milestone(player, "FirstAmenity_" .. kind.Id)
		render(item, true)
		PlotService.SyncLand() -- a building on a path changes the visitors' routes
		PlayerData.Refresh(player)
		return true, nil
	elseif action == "Move" then
		-- Pick up and put down somewhere else, free (Cam, 16 Dec: move without losing it).
		local ox, oz = int(a, -400, 400), int(b, -400, 400)
		local x, z, turn = int(c, -400, 400), int(d, -400, 400), int(e, 0, 3)
		if not (ox and oz and x and z and turn) then
			return false, "Something went wrong."
		end
		for i, item in data.Amenities do
			if item.X == ox and item.Z == oz then
				local kind = Amenities.ById[item.K]
				if not kind then
					return false, "Something went wrong."
				end
				local ok, err = ZooLand.CheckAmenity(ZooLand.FromData(data), kind, x, z, turn, i)
				if not ok then
					return false, err
				end
				item.X, item.Z, item.T = x, z, turn
				for _, model in folder:GetChildren() do
					if model:GetAttribute("X") == ox and model:GetAttribute("Z") == oz then
						model:Destroy()
					end
				end
				render(item, true)
				PlotService.SyncLand()
				return true, nil
			end
		end
		return false, "Couldn't find that."
	elseif action == "Remove" then
		local x, z = int(a, -400, 400), int(b, -400, 400)
		for i, item in data.Amenities do
			if item.X == x and item.Z == z then
				if item.K == "AnimalHouse" and #data.Storage > 0 then
					return false, "Move the animals out of the Animal House first."
				end
				table.remove(data.Amenities, i)
				local kind = Amenities.ById[item.K]
				if kind then
					PlayerData.AddCoins(player, math.floor(kind.Price * Config.Amenities.RefundShare), "AmenityRefund")
				end
				for _, model in folder:GetChildren() do
					if model:GetAttribute("X") == x and model:GetAttribute("Z") == z then
						model:Destroy()
					end
				end
				PlotService.SyncLand()
				PlayerData.Refresh(player)
				return true, nil
			end
		end
		return false, "Couldn't find that."
	end
	return false, "Something went wrong."
end

function AmenityService.Start()
	folder = Instance.new("Folder")
	folder.Name = "Amenities"
	folder.Parent = Workspace
	remote.OnServerInvoke = onRemote
	PlotService.SetBeforeRender(renderAll)
end

return AmenityService
