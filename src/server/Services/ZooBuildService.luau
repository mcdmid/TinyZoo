--!strict
-- Building on the player's bought land (free-build land, src/shared/ZooLand.luau): laying and
-- taking up paths, placing enclosures, and placing zoo decor (trees, benches, lamps...).
-- Buildings (amenities) have their own remote in AmenityService. The client's build mode
-- calls the "ZooBuild" remote:
--   ("Paths", { {cx, cz}, ... }, style) -> ok, error, laid      lay path tiles (a drag lays several)
--   ("RemovePaths", { {cx, cz}, ... })  -> ok, error, removed   take them up (coins back)
--   ("Enclosure", penId, cx, cz, turn)  -> ok, error | plot     a new enclosure (PlotService)
--   ("Decor", id, x, z, yaw)            -> ok, error            place a decoration
--   ("RemoveDecor", index)              -> ok, error            pick one up (coins back)
--   ("MoveDecor", index, x, z, yaw)     -> ok, error            move one (free)
--   ("MoveEnclosure", plot, cx, cz, turn) -> ok, error          move a placed enclosure, animals and all
-- Decor models live in Workspace.ZooDecor with I/P/X/Z/R attributes for the client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local LandService = require(script.Parent:WaitForChild("LandService"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local EconomyLog = require(script.Parent:WaitForChild("EconomyLog"))
local Benches = require(script.Parent:WaitForChild("Benches"))

local ZooBuildService = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ZooBuild") :: RemoteFunction
local GROUND = ZooLand.Ground
local MAX_BATCH = 60 -- path tiles in one call

local folder: Folder

-- Decor ---------------------------------------------------------------------------------------

local function decorModel(item: ZooLand.DecorItem, index: number): Model?
	local info = ZooLand.DecorById[item.P]
	if not info then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = item.P
	local turn = CFrame.Angles(0, math.rad(item.R), 0)
	local main = if info.Mesh and AssetLibrary.Find(info.Mesh) then info.Mesh else item.P
	local names = { main }
	for _, extra in (if main == item.P then info.Extra else nil) or {} do
		table.insert(names, extra)
	end
	for _, name in names do
		local source = AssetLibrary.Get(name)
		if source then
			local part = source:Clone()
			part.Anchored = true
			local solid = item.P ~= "Lamp" and not string.find(item.P, "Tree") and info.Solid ~= false and name == main
			-- A piece with a Collider blocks players only with that smaller box (a mesh's own
			-- collision is its whole bounding box, parasol and all).
			part.CanCollide = solid and info.Collider == nil
			part.CFrame = CFrame.new(item.X, GROUND + part.Size.Y / 2, item.Z) * turn
			part.Parent = model
			if name == main then
				Benches.Add(model, item.P, part)
				if solid and info.Collider then
					local box = Instance.new("Part")
					box.Name = "Collider"
					box.Size = info.Collider
					box.CFrame = CFrame.new(item.X, GROUND + info.Collider.Y / 2, item.Z) * turn
					box.Anchored, box.CanCollide, box.CanTouch, box.CastShadow = true, true, false, false
					box.Transparency = 1
					box.Parent = model
				end
			end
		end
	end
	if not model:FindFirstChildWhichIsA("BasePart") then
		model:Destroy()
		return nil
	end
	model.WorldPivot = CFrame.new(item.X, GROUND, item.Z) * turn
	model:SetAttribute("ZooDecor", true)
	model:SetAttribute("I", index)
	model:SetAttribute("P", item.P)
	model:SetAttribute("X", item.X)
	model:SetAttribute("Z", item.Z)
	model:SetAttribute("R", item.R)
	return model
end

local function renderDecor(popIndex: number?)
	folder:ClearAllChildren()
	local data = PlotService.ZooData()
	if not data then
		return
	end
	for i, item in data.ZooDecor do
		local model = decorModel(item, i)
		if model then
			if i == popIndex then
				local at = Workspace:GetServerTimeNow()
				for _, part in model:GetDescendants() do
					if part:IsA("BasePart") and not part:IsA("Seat") then
						part:SetAttribute("PopAt", at)
					end
				end
			end
			model.Parent = folder
		end
	end
end

-- Remote ----------------------------------------------------------------------------------------

local function int(value: unknown, limit: number): number?
	if type(value) ~= "number" or value ~= value or value % 1 ~= 0 or math.abs(value) > limit then
		return nil
	end
	return value
end

local function num(value: unknown, limit: number): number?
	if type(value) ~= "number" or value ~= value or math.abs(value) > limit then
		return nil
	end
	return value
end

local function cellList(value: unknown): { { number } }?
	if type(value) ~= "table" then
		return nil
	end
	local list = {}
	for i, cell in value :: { any } do
		if i > MAX_BATCH then
			break
		end
		local cx = if type(cell) == "table" then int(cell[1], 1000) else nil
		local cz = if type(cell) == "table" then int(cell[2], 1000) else nil
		if not cx or not cz then
			return nil
		end
		table.insert(list, { cx, cz })
	end
	return list
end

local function landChanged()
	PlotService.SyncLand()
	LandService.Refresh()
end

local function onRemote(player: Player, action: unknown, a: unknown, b: unknown, c: unknown, d: unknown): (boolean, any, any)
	if player ~= PlotService.GetOwner() then
		return false, "Only the zoo's owner can build here."
	end
	local data = PlayerData.Get(player)
	if not data then
		return false, "Still loading your zoo."
	end

	if action == "Paths" then
		local cells = cellList(a)
		local style = if type(b) == "string" then ZooLand.PathStyleById[b] else ZooLand.PathStyleById[Config.Land.DefaultPathStyle]
		if not cells or not style then
			return false, "Something went wrong."
		end
		-- Which way the tiles face (quarter turns), so bricks can all run one way (Cam, 16 Dec).
		local turn = if type(c) == "number" and c == math.floor(c) and c >= 0 and c <= 3 then c else nil
		local state = ZooLand.FromData(data)
		local laid, lastErr = 0, nil
		for _, cell in cells do
			local k = ZooLand.Key(cell[1], cell[2])
			local existing = state.Paths[k]
			if not existing and #data.Paths >= Config.Land.MaxPaths then
				lastErr = "That's as many path tiles as the zoo can hold."
				break
			end
			local ok, err = ZooLand.CheckPath(state, cell[1], cell[2], style.Id, turn)
			if ok then
				-- Swapping a style: the old tile's coins come back, the new one is paid for.
				local old = if existing then ZooLand.PathStyleById[ZooLand.StyleOf(state, k)] else nil
				local refund = if old then old.Price else 0
				if style.Price > data.Coins + refund then
					lastErr = ("You need %d coins for a tile of %s."):format(style.Price, style.Name:lower())
					break
				end
				if refund > 0 then
					PlayerData.AddCoins(player, refund, "PathRefund")
				end
				if style.Price > 0 then
					PlayerData.SpendCoins(player, style.Price, "Path")
				end
				if not existing then
					table.insert(data.Paths, k)
					state.Paths[k] = true
				end
				data.PathStyle[k] = if style.Id == Config.Land.DefaultPathStyle then nil else style.Id
				state.PathStyles[k] = data.PathStyle[k]
				if turn then
					data.PathTurn[k] = turn
					state.PathTurns[k] = turn
				end
				laid += 1
			else
				lastErr = err
			end
		end
		if laid > 0 then
			data.UsedBuild = true
			EconomyLog.Milestone(player, "FirstPath")
			landChanged()
		end
		return laid > 0, if laid > 0 then nil else lastErr, laid
	elseif action == "RemovePaths" then
		local cells = cellList(a)
		if not cells then
			return false, "Something went wrong."
		end
		local removed, refund = 0, 0
		for _, cell in cells do
			local k = ZooLand.Key(cell[1], cell[2])
			local i = table.find(data.Paths, k)
			if i then
				table.remove(data.Paths, i)
				local style = ZooLand.PathStyleById[data.PathStyle[k] or Config.Land.DefaultPathStyle]
				refund += if style then style.Price else 0
				data.PathStyle[k] = nil
				data.PathTurn[k] = nil
				removed += 1
			end
		end
		if removed > 0 then
			if refund > 0 then
				PlayerData.AddCoins(player, refund, "PathRefund")
			end
			landChanged()
		end
		return removed > 0, if removed > 0 then nil else "There's no path of yours there.", removed
	elseif action == "Enclosure" then
		local ok, result = PlotService.PlaceEnclosure(player, a, b, c, d)
		if ok then
			return true, nil, result
		end
		return false, result
	elseif action == "Decor" then
		local info = if type(a) == "string" then ZooLand.DecorById[a] else nil
		local x, z, r = num(b, 2000), num(c, 2000), num(d, 360)
		if not info or not x or not z or not r then
			return false, "Something went wrong."
		end
		x = math.floor(x * 20 + 0.5) / 20
		z = math.floor(z * 20 + 0.5) / 20
		r = math.floor(r + 0.5) % 360
		-- Robux decor pack pieces: free to place once the pack's game pass is owned.
		if info.Pack and player:GetAttribute("Pass_" .. info.Pack) ~= true then
			return false, "Get this decor pack in the Shop first."
		end
		local ok, err = ZooLand.CheckDecor(ZooLand.FromData(data), info, x, z)
		if not ok then
			return false, err
		end
		if info.Price > 0 and not PlayerData.SpendCoins(player, info.Price, "ZooDecor_" .. info.Id) then
			return false, ("You need %d coins for that."):format(info.Price)
		end
		table.insert(data.ZooDecor, { P = info.Id, X = x, Z = z, R = r })
		data.UsedBuild = true
		renderDecor(#data.ZooDecor)
		PlayerData.Refresh(player)
		return true, nil
	elseif action == "MoveDecor" then
		local i = int(a, 10000)
		local item = if i then data.ZooDecor[i] else nil
		local x, z, r = num(b, 2000), num(c, 2000), num(d, 360)
		local info = if item then ZooLand.DecorById[item.P] else nil
		if not i or not item or not info or not x or not z or not r then
			return false, "Something went wrong."
		end
		x = math.floor(x * 20 + 0.5) / 20
		z = math.floor(z * 20 + 0.5) / 20
		local ok, err = ZooLand.CheckDecor(ZooLand.FromData(data), info, x, z, i)
		if not ok then
			return false, err
		end
		item.X, item.Z, item.R = x, z, math.floor(r + 0.5) % 360
		renderDecor(i)
		return true, nil
	elseif action == "MoveEnclosure" then
		return PlotService.MoveEnclosure(player, a, b, c, d)
	elseif action == "RemoveDecor" then
		local i = int(a, 10000)
		local item = if i then data.ZooDecor[i] else nil
		if not i or not item then
			return false, "Couldn't find that."
		end
		table.remove(data.ZooDecor, i)
		local info = ZooLand.DecorById[item.P]
		if info and info.Price > 0 then
			PlayerData.AddCoins(player, math.floor(info.Price * Config.ZooDecor.RefundShare), "ZooDecorRefund")
		end
		renderDecor(nil)
		PlayerData.Refresh(player)
		return true, nil
	end
	return false, "Something went wrong."
end

function ZooBuildService.Start()
	folder = Instance.new("Folder")
	folder.Name = "ZooDecor"
	folder.Parent = Workspace
	remote.OnServerInvoke = onRemote
	PlotService.SetBeforeRender(function()
		renderDecor(nil)
	end)
end

return ZooBuildService
