--!strict
-- Decor pieces players buy and place inside their enclosures (purely for looks), and the
-- build rules both the client (green/red ghost) and the server (the real check) use.
--
-- Pieces are the pen kit models in ReplicatedStorage > Assets > PenKit > <Theme>: dens,
-- climb blocks, props and little decor. An enclosure is a 5x5 grid of cells (5 studs each),
-- in the plot's own frame (visitors' path on the +X side). A placed piece is saved as
-- { P = piece name, X = cell column 0-4, Z = cell row 0-4, L = level in blocks, T = quarter turns }.
-- Rules: stay inside the 5x5, only stack on climb blocks (full or half), and nothing may poke
-- above Config.Decor.MaxHeight blocks. Heights and levels count in half blocks (Cam, 18 Dec:
-- blocks and half blocks stack on each other), so L can be 0, 0.5, 1, 1.5...
--
-- Pool blocks (Kind "Pool", e.g. "Pond_Pool") are floor pieces: they replace the floor tile of
-- their cell with a sunken pool (mud bottom, water on top). They go on an empty cell, and only
-- little decor (lily pads, flowers) and reeds can go on top of them. Their meshes are in
-- Assets > Enclosures (see EnclosureSet.Pool); the game adds mud walls where no pool is next door.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent:WaitForChild("Config"))
local EnclosureSet = require(script.Parent:WaitForChild("EnclosureSet"))

local DecorKit = {}

local CELL = 5
local GRID = 5

export type Info = {
	Name: string,
	Short: string, -- display name, e.g. "Den"
	Kind: string,
	Theme: string,
	Price: number,
	W: number, -- footprint in cells along X (before turning)
	D: number, -- footprint in cells along Z
	H: number, -- height in blocks, rounded up to a half block
	CellHeight: number, -- studs, height of the piece's Cell box
	Stackable: boolean, -- other pieces can sit on top (full and half climb blocks)
	Floor: boolean, -- a pool block that replaces the floor tile
	Free: boolean, -- little decor and props move freely (X, Z need not be whole cells); blocks snap
	Deck: number?, -- lookout platforms: studs above the piece's bottom that animals stand at
}

export type Item = { P: string, X: number, Z: number, L: number, T: number }

local infos: { [string]: Info } = {}
local byTheme: { [string]: { Info } } = {}
local scanned = false

local KIND_ORDER: { [string]: number } = { Pool = 0, Den = 1, Platform = 2, Climb = 3, Prop = 4, Decor = 5 }
local poolByName: { [string]: EnclosureSet.Pool } = {}

local function words(short: string): string
	-- "FoodBowl" -> "Food bowl", "Floor2" -> "Floor 2"
	local out = ""
	for i = 1, #short do
		local c = short:sub(i, i)
		local prev = if i > 1 then short:sub(i - 1, i - 1) else ""
		if prev:match("%l") and c:match("%u") then
			out ..= " " .. c:lower()
		elseif prev:match("%a") and c:match("%d") then
			out ..= " " .. c
		else
			out ..= c
		end
	end
	return out
end

local function scan()
	if scanned then
		return
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local kit = assets and assets:FindFirstChild("PenKit")
	if not kit then
		return -- try again later (assets may not have replicated yet)
	end
	scanned = true
	-- Pool blocks, for zones whose enclosure floor is cut into tiles.
	for _, e in EnclosureSet do
		if e.Pool then
			local name = e.Key .. "_Pool"
			poolByName[name] = e.Pool
			local info: Info = {
				Name = name,
				Short = "Pool",
				Kind = "Pool",
				Theme = e.Key,
				Price = Config.Decor.PriceByKind.Pool or 0,
				W = 1,
				D = 1,
				H = 0,
				CellHeight = 0.2,
				Stackable = false,
				Floor = true,
				Free = false,
				Deck = nil,
			}
			infos[name] = info
			byTheme[e.Key] = byTheme[e.Key] or {}
			table.insert(byTheme[e.Key], info)
		end
	end
	for _, model in kit:GetDescendants() do
		if not model:IsA("Model") then
			continue
		end
		local kind = model:GetAttribute("Kind")
		local theme = model:GetAttribute("Zone")
		local price = if type(kind) == "string" then Config.Decor.PriceByKind[kind] else nil
		local cell = model:FindFirstChild("Cell")
		if not (price and type(theme) == "string" and cell and cell:IsA("BasePart")) then
			continue
		end
		-- Real top of the visible mesh above the cell's floor, to count height in blocks.
		local bottom = cell.Position.Y - cell.Size.Y / 2
		local top = bottom
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") and part ~= cell then
				top = math.max(top, part.Position.Y + part.Size.Y / 2)
			end
		end
		local height = top - bottom
		local short = model.Name:sub(#theme + 2)
		local info: Info = {
			Name = model.Name,
			Short = words(short),
			Kind = kind :: string,
			Theme = theme,
			Price = price,
			W = math.max(1, math.round(cell.Size.X / CELL)),
			D = math.max(1, math.round(cell.Size.Z / CELL)),
			-- Half-block steps: a half block (2.5 studs) is 0.5, a low trough or flower patch too.
			H = math.max(0.5, math.ceil((height - 0.3) / (CELL / 2)) / 2),
			CellHeight = cell.Size.Y,
			Stackable = kind == "Climb" and height >= CELL / 2 - 0.3,
			Floor = false,
			-- Cam: block pieces (climb blocks, dens, pools) snap to the grid; decorative
			-- pieces move freely.
			Free = kind == "Decor" or kind == "Prop",
			Deck = if type(model:GetAttribute("Deck")) == "number" then model:GetAttribute("Deck") :: number else nil,
		}
		infos[model.Name] = info
		local list = byTheme[theme] or {}
		byTheme[theme] = list
		table.insert(list, info)
	end
	for _, list in byTheme do
		table.sort(list, function(a: Info, b: Info): boolean
			local ka, kb = KIND_ORDER[a.Kind] or 9, KIND_ORDER[b.Kind] or 9
			if ka ~= kb then
				return ka < kb
			end
			return a.Name < b.Name
		end)
	end
end

-- "½", "1", "1½"... for a height in blocks.
function DecorKit.HeightText(h: number): string
	local whole = math.floor(h)
	local half = h - whole >= 0.25
	if whole == 0 then
		return if half then "½" else "0"
	end
	return tostring(whole) .. (if half then "½" else "")
end

-- Pieces that may stand in a pool block: little decor, and reeds (Cam, 18 Dec).
function DecorKit.WaterOk(info: Info): boolean
	return info.Kind == "Decor" or info.Short == "Reeds"
end

function DecorKit.Info(name: string): Info?
	scan()
	return infos[name]
end

-- Every piece a zone's enclosure can buy, dens first.
function DecorKit.ForTheme(theme: string): { Info }
	scan()
	return byTheme[theme] or {}
end

-- The pool's meshes (offsets from the cell centre at floor level), for PlotService's walls.
function DecorKit.Pool(name: string): EnclosureSet.Pool?
	scan()
	return poolByName[name]
end

local function enclosurePart(name: string): BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Enclosures")
	local part = folder and folder:FindFirstChild(name, true)
	return if part and part:IsA("BasePart") then part else nil
end

-- A pool block as a Model: a thin invisible Cell at floor level plus its mud bed and water.
local function poolModel(name: string, pool: EnclosureSet.Pool): Model?
	local model = Instance.new("Model")
	model.Name = name
	local cell = Instance.new("Part")
	cell.Name = "Cell"
	cell.Size = Vector3.new(CELL, 0.2, CELL)
	cell.Transparency = 1
	cell.Anchored = true
	cell.CanCollide = false
	cell.CanTouch = false
	cell.CFrame = CFrame.new()
	cell.Parent = model
	model.PrimaryPart = cell
	for _, piece in { pool.Bed, pool.Water } do
		local template = enclosurePart(piece.Name)
		if not template then
			model:Destroy()
			return nil
		end
		local part = template:Clone()
		part.Anchored = true
		part.CFrame = CFrame.new(piece.Offset)
		part.Parent = model
	end
	model:SetAttribute("Kind", "Pool")
	return model
end

-- The pen kit model for a piece (pool blocks are put together from the enclosure meshes).
function DecorKit.Model(name: string): Model?
	local info = DecorKit.Info(name)
	local pool = DecorKit.Pool(name)
	if pool then
		return poolModel(name, pool)
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local kit = assets and assets:FindFirstChild("PenKit")
	local folder = info and kit and kit:FindFirstChild(info.Theme)
	local model = folder and folder:FindFirstChild(name)
	return if model and model:IsA("Model") then model else nil
end

-- Footprint in cells after turning.
function DecorKit.Footprint(info: Info, turn: number): (number, number)
	if turn % 2 == 1 then
		return info.D, info.W
	end
	return info.W, info.D
end

-- Where a placed piece's Cell box goes, relative to the plot centre at floor level (plot frame).
function DecorKit.LocalCFrame(info: Info, x: number, z: number, level: number, turn: number): CFrame
	local w, d = DecorKit.Footprint(info, turn)
	local half = GRID * CELL / 2
	local y = if info.Floor then 0 else level * CELL + info.CellHeight / 2
	local pos = Vector3.new(-half + (x + w / 2) * CELL, y, -half + (z + d / 2) * CELL)
	return CFrame.new(pos) * CFrame.Angles(0, math.rad(90 * turn), 0)
end

-- The same decor, standing exactly where it does now, for a plot whose frame turns by this many
-- quarter turns under it (when only the enclosure's sign changes sides).
function DecorKit.StayPut(items: { Item }, by: number): { Item }
	local list = {}
	for _, item in items do
		local info = DecorKit.Info(item.P)
		local moved = table.clone(item)
		if info then
			local w, d = DecorKit.Footprint(info, item.T)
			local u, v = item.X + w / 2 - GRID / 2, item.Z + d / 2 - GRID / 2
			for _ = 1, by % 4 do
				u, v = -v, u
			end
			moved.T = (item.T - by) % 4
			w, d = DecorKit.Footprint(info, moved.T)
			moved.X, moved.Z = u - w / 2 + GRID / 2, v - d / 2 + GRID / 2
		end
		table.insert(list, moved)
	end
	return list
end

-- The cell a free piece's middle is over (key x * 5 + z).
function DecorKit.CentreCell(info: Info, x: number, z: number, turn: number): number
	local w, d = DecorKit.Footprint(info, turn)
	local cx = math.clamp(math.floor(x + w / 2), 0, GRID - 1)
	local cz = math.clamp(math.floor(z + d / 2), 0, GRID - 1)
	return cx * GRID + cz
end

-- What's in each column: the top of the climb stack, whether a non-stackable piece sits
-- there, pools, anything at all, and free decor (by the cell its middle is over).
local function columns(items: { Item }): ({ [number]: number }, { [number]: boolean }, { [number]: boolean }, { [number]: boolean }, { [number]: boolean })
	local top, blocked, pool, used, decor = {}, {}, {}, {}, {}
	for _, item in items do
		local info = DecorKit.Info(item.P)
		if not info then
			continue
		end
		if info.Free then
			local k = DecorKit.CentreCell(info, item.X, item.Z, item.T)
			decor[k] = true
			used[k] = true
			continue
		end
		local w, d = DecorKit.Footprint(info, item.T)
		for cx = item.X, item.X + w - 1 do
			for cz = item.Z, item.Z + d - 1 do
				local k = cx * GRID + cz
				used[k] = true
				if info.Floor then
					pool[k] = true
					continue
				end
				top[k] = math.max(top[k] or 0, item.L + info.H)
				if not info.Stackable then
					blocked[k] = true
				end
			end
		end
	end
	return top, blocked, pool, used, decor
end

-- Cells (key x * 5 + z) that have a pool block.
function DecorKit.PoolCells(items: { Item }): { [number]: boolean }
	local _, _, pool = columns(items)
	return pool
end

-- Can this piece go at (x, z) with this turn? x and z are whole cells for blocks, and any
-- number for free pieces. Returns true and the level it lands on, or false and a reason.
function DecorKit.Check(items: { Item }, info: Info, x: number, z: number, turn: number): (boolean, number | string)
	local w, d = DecorKit.Footprint(info, turn)
	if x < -0.001 or z < -0.001 or x + w > GRID + 0.001 or z + d > GRID + 0.001 then
		return false, "Keep it inside the enclosure."
	end
	if not info.Free and (x ~= math.floor(x) or z ~= math.floor(z)) then
		return false, "Blocks snap to the grid."
	end
	-- Free pool blocks don't use up the piece limit.
	local counted = 0
	for _, item in items do
		local other = DecorKit.Info(item.P)
		if not (other and other.Floor) then
			counted += 1
		end
	end
	if not info.Floor and counted >= Config.Decor.MaxPieces then
		return false, ("This enclosure has the most pieces it can hold (%d)."):format(Config.Decor.MaxPieces)
	end
	local top, blocked, pool, used, decor = columns(items)
	if info.Free then
		-- Free pieces sit on whatever is under their middle: the floor, a pool or a climb block.
		local k = DecorKit.CentreCell(info, x, z, turn)
		if pool[k] and not DecorKit.WaterOk(info) then
			return false, "Only little decor and reeds can go in the water."
		end
		if blocked[k] then
			return false, "Something's already there."
		end
		local lvl = top[k] or 0
		if lvl + info.H > Config.Decor.MaxHeight then
			return false, ("Too tall! Enclosures have a %d block height limit."):format(Config.Decor.MaxHeight)
		end
		return true, lvl
	end
	if info.Floor then
		local k = x * GRID + z
		if used[k] then
			return false, "Pools go on an empty spot."
		end
		local pools = 0
		for _ in pool do
			pools += 1
		end
		if pools + 1 > math.floor(GRID * GRID * Config.Decor.MaxPoolShare) then
			return false, "At least half the enclosure has to stay as floor."
		end
		return true, 0
	end
	local level: number? = nil
	for cx = x, x + w - 1 do
		for cz = z, z + d - 1 do
			local k = cx * GRID + cz
			if pool[k] and not DecorKit.WaterOk(info) then
				return false, "Only little decor and reeds can go in the water."
			end
			if blocked[k] then
				return false, "Something's already there."
			end
			if decor[k] then
				return false, "Move the decor out of the way first."
			end
			local t = top[k] or 0
			if level == nil then
				level = t
			elseif level ~= t then
				return false, "It needs a flat spot."
			end
		end
	end
	local lvl = level or 0
	if lvl + info.H > Config.Decor.MaxHeight then
		return false, ("Too tall! Enclosures have a %d block height limit."):format(Config.Decor.MaxHeight)
	end
	return true, lvl
end

-- Can this placed piece be picked up? Not while something sits on top of it.
function DecorKit.CanRemove(items: { Item }, target: Item): (boolean, string?)
	local info = DecorKit.Info(target.P)
	if not info or not (info.Stackable or info.Floor) then
		return true, nil
	end
	local w, d = DecorKit.Footprint(info, target.T)
	for _, item in items do
		if item ~= target and (info.Floor or item.L >= target.L + info.H) then
			local other = DecorKit.Info(item.P)
			if other then
				local ow, od = DecorKit.Footprint(other, item.T)
				local overlap = item.X < target.X + w and target.X < item.X + ow and item.Z < target.Z + d and target.Z < item.Z + od
				if overlap then
					return false, "Take off what's on top first."
				end
			end
		end
	end
	return true, nil
end

return DecorKit
