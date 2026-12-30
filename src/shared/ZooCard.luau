--!strict
-- A zoo's "card": everything Zoo Island needs to show a zoo on its billboard (Cam, 16 Dec).
-- The zoo's own server writes it from the owner's save (ZooCard.FromData); the island's
-- clients turn it back into a small 3D copy of the zoo (ZooCard.Build) and look at it through
-- the owner's billboard photo camera (ZooCard.Camera).
--
-- The copy uses the same world positions as the real zoo, so the photo camera saved in the
-- zoo works on the copy unchanged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent:WaitForChild("Config"))
local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))
local ZooLand = require(script.Parent:WaitForChild("ZooLand"))
local DecorParts = require(script.Parent:WaitForChild("DecorParts"))
local Strung = require(script.Parent:WaitForChild("Strung"))
local PenCatalog = require(script.Parent:WaitForChild("PenCatalog"))
local AmenityModels = require(script.Parent:WaitForChild("AmenityModels"))
local Amenities = require(script.Parent:WaitForChild("Amenities"))
local BuildingSet = require(script.Parent:WaitForChild("BuildingSet"))

local ZooCard = {}

export type PlotCard = { P: string, X: number, Z: number, T: number, A: { string }, O: number? } -- O: the side open to the other half of a combined enclosure
export type Card = {
	V: number, -- card version
	U: number, -- owner UserId
	N: string, -- owner display name
	C: string, -- zoo code
	L: number, -- likes
	Ar: { string }, -- land areas owned
	Pl: { PlotCard }, -- enclosures
	Pa: string, -- player-laid paths (ZooLand.EncodePaths)
	Am: { { K: string, X: number, Z: number, T: number } }, -- buildings
	De: { { P: string, X: number, Z: number, R: number, X2: number?, Z2: number? } }, -- decor
	Tk: boolean, -- has the ticket office
	Ph: { number }, -- photo camera (position + look), empty = default
	At: number, -- os.time() written
	G: string?, -- zoo gate: "Open", "Friends" or "Closed" (nil = open)
}

local MAX_DECOR = 120

-- Builds a card from a zoo owner's save. centres/turns: where each plot is in the live zoo
-- (ZooPlots.Centres / Turns on the zoo's server).
function ZooCard.FromData(data: any, userId: number, name: string, centres: { [number]: Vector3 }, turns: { [number]: number }): Card
	local plots = {}
	for key, saved in data.Plots do
		local n = tonumber(key)
		local centre = if n then centres[n] else nil
		if n and centre and saved.Pen then
			-- A combined enclosure's animals are all saved with its lead half: show half of them in
			-- each, with the fence between them open.
			local lead = if saved.JoinedTo then data.Plots[tostring(saved.JoinedTo)] else nil
			local other = saved.JoinedTo or saved.Join
			local otherCentre = if other then centres[other] else nil
			local open: number? = nil
			if otherCentre then
				local d = otherCentre - centre
				open = if math.abs(d.X) > math.abs(d.Z) then (if d.X > 0 then 0 else 2) else (if d.Z < 0 then 1 else 3)
			end
			local from = if lead then lead.Animals else saved.Animals or {}
			local first = if lead then Config.MaxAnimalsPerPen else 0
			local animals = {}
			for i = first + 1, first + Config.MaxAnimalsPerPen do
				if from[i] then
					table.insert(animals, from[i])
				end
			end
			table.insert(plots, { P = saved.Pen, X = centre.X, Z = centre.Z, T = turns[n] or 0, A = animals, O = open })
		end
	end
	local decor = {}
	for i, item in data.ZooDecor do
		if i > MAX_DECOR then
			break
		end
		table.insert(decor, { P = item.P, X = item.X, Z = item.Z, R = item.R, X2 = item.X2, Z2 = item.Z2 })
	end
	local paths: { [string]: boolean } = {}
	for _, k in data.Paths do
		paths[k] = true
	end
	return {
		V = 1,
		U = userId,
		N = name,
		C = data.ZooCode,
		L = data.Likes,
		Ar = table.clone(data.Areas),
		Pl = plots,
		Pa = ZooLand.EncodePaths(paths, data.PathStyle),
		Am = table.clone(data.Amenities),
		De = decor,
		Tk = data.TicketOffice == true,
		Ph = table.clone(data.Photo),
		At = os.time(),
		G = data.Gate,
	}
end

-- A short fingerprint, so the zoo's server only rewrites the card when something changed.
function ZooCard.Fingerprint(card: Card): string
	local parts = { card.N, card.C, tostring(card.L), table.concat(card.Ar, ","), card.Pa, tostring(card.Tk), table.concat(card.Ph, ","), card.G or "Open" }
	for _, p in card.Pl do
		table.insert(parts, ("%s@%g,%g,%d:%s"):format(p.P, p.X, p.Z, p.T, table.concat(p.A, ",")) .. (if p.O then "/" .. p.O else ""))
	end
	for _, a in card.Am do
		table.insert(parts, ("%s@%d,%d,%d"):format(a.K, a.X, a.Z, a.T))
	end
	for _, d in card.De do
		table.insert(parts, ("%s@%.1f,%.1f,%d"):format(d.P, d.X, d.Z, d.R) .. (if d.X2 and d.Z2 then (",%.1f,%.1f"):format(d.X2, d.Z2) else ""))
	end
	return table.concat(parts, "|")
end

-- Building the copy ------------------------------------------------------------------------------

local PATH_COLOURS: { [string]: Color3 } = {
	Dirt = Color3.fromRGB(196, 150, 104),
	Brick = Color3.fromRGB(214, 128, 92),
	Stepping = Color3.fromRGB(150, 205, 110),
	Stone = Color3.fromRGB(222, 214, 200),
	Boardwalk = Color3.fromRGB(201, 143, 88),
	Terracotta = Color3.fromRGB(233, 133, 90),
	Paving = Color3.fromRGB(216, 214, 208),
}
local GRASS = Color3.fromRGB(132, 200, 100)
local COBBLE = Color3.fromRGB(226, 150, 96)
local TARMAC = Color3.fromRGB(120, 118, 128)
local CELL = 5
local GROUND = MapLayout.GroundHeight

local function find(name: string): BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local part = if assets then assets:FindFirstChild(name, true) else nil
	if part and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function slab(parent: Instance, minX: number, maxX: number, minZ: number, maxZ: number, top: number, colour: Color3, thick: number?)
	local h = thick or 1
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.Color = colour
	part.Size = Vector3.new(maxX - minX, h, maxZ - minZ)
	part.Position = Vector3.new((minX + maxX) / 2, top - h / 2, (minZ + maxZ) / 2)
	part.Parent = parent
end

local function put(parent: Instance, name: string, cf: CFrame): BasePart?
	local template = find(name)
	if not template then
		return nil
	end
	local part = template:Clone()
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = cf
	part.Parent = parent
	return part
end

-- Flat cells (keys "cx,cz" -> colour) merged into strips along x, so a whole path is a handful
-- of parts instead of one per cell.
local function strips(parent: Instance, cells: { [string]: Color3 }, top: number)
	type Cell = { x: number, c: Color3 }
	local rows: { [number]: { Cell } } = {}
	for key, colour in cells do
		local cx, cz = ZooLand.ParseKey(key)
		if cx and cz then
			local row = rows[cz] or {}
			rows[cz] = row
			table.insert(row, { x = cx, c = colour })
		end
	end
	for cz, row in rows do
		table.sort(row, function(a: Cell, b: Cell)
			return a.x < b.x
		end)
		local i = 1
		while i <= #row do
			local j = i
			while j < #row and row[j + 1].x == row[j].x + 1 and row[j + 1].c == row[i].c do
				j += 1
			end
			slab(parent, row[i].x * CELL, (row[j].x + 1) * CELL, cz * CELL, (cz + 1) * CELL, top, row[i].c, 0.4)
			i = j + 1
		end
	end
end

-- The starter map, simplified: grass, the cobble paths, car park, hedges, arch and cars.
local starterCobble: { [string]: Color3 } = {}
local starterTarmac: { [string]: Color3 } = {}
for _, item in MapLayout.Items do
	local p = item.Position
	local key = ZooLand.Key(math.floor(p.X / CELL), math.floor(p.Z / CELL))
	if string.sub(item.Name, 1, 11) == "Tile_Cobble" or string.sub(item.Name, 1, 13) == "Tile_Pavement" then
		starterCobble[key] = COBBLE
	elseif string.sub(item.Name, 1, 11) == "Tile_Tarmac" then
		starterTarmac[key] = TARMAC
	end
end

local function starter(parent: Instance, ticketOffice: boolean)
	local half = MapLayout.Size / 2
	slab(parent, -half.X, half.X, -half.Z, 27.5, GROUND, GRASS, 2)
	slab(parent, -half.X, half.X, 27.5, half.Z, GROUND, Color3.fromRGB(205, 200, 196), 2)
	strips(parent, starterCobble, GROUND + 0.4)
	strips(parent, starterTarmac, GROUND + 0.4)
	for _, item in MapLayout.Items do
		local n = item.Name
		local keep = string.sub(n, 1, 10) == "TallHedge_" or n == "EntranceArch" or n == "Turnstile" or string.sub(n, 1, 4) == "Car_"
		if keep then
			local swap = BuildingSet.Swaps[n]
			local cf = CFrame.new(item.Position) * CFrame.Angles(0, math.rad(90 * item.Turn), 0)
			if not (swap and put(parent, swap.Mesh, cf * CFrame.new(swap.Shift))) then
				put(parent, n, cf)
			end
		end
	end
	if ticketOffice then
		local swap = BuildingSet.Swaps.TicketBooth
		local cf = CFrame.new(Vector3.new(0, 11.406, 21.55)) -- Landmarks.TicketOffice
		if not put(parent, swap.Mesh, cf * CFrame.new(swap.Shift)) then
			put(parent, "TicketBooth", cf)
		end
	end
end

local function enclosure(parent: Instance, plot: PlotCard)
	local pen = PenCatalog.ById[plot.P]
	local centre = Vector3.new(plot.X, GROUND, plot.Z)
	if not pen or #pen.Pieces == 0 then
		slab(parent, plot.X - 12.5, plot.X + 12.5, plot.Z - 12.5, plot.Z + 12.5, GROUND + 0.5, Color3.fromRGB(160, 214, 120), 0.6)
		return
	end
	for _, piece in pen.Pieces do
		local name, at = PenCatalog.PieceAt(piece, centre, plot.T, plot.O, find)
		put(parent, name, at)
	end
	-- Its animals, spread round the middle.
	for i, id in plot.A do
		local a = (i - 1) / math.max(1, #plot.A) * math.pi * 2 + 0.6
		local part = put(parent, id, CFrame.new(centre + Vector3.new(math.cos(a) * 5, 0, math.sin(a) * 5)))
		if part then
			part.CFrame = CFrame.new(centre + Vector3.new(math.cos(a) * 5, 0.6 + part.Size.Y / 2, math.sin(a) * 5)) * CFrame.Angles(0, -a, 0)
		end
	end
end

-- A copy of the zoo in a Model (not parented), in the zoo's own world positions.
function ZooCard.Build(card: Card): Model
	local model = Instance.new("Model")
	model.Name = "ZooCopy"
	starter(model, card.Tk)
	for _, id in card.Ar do
		local area = ZooAreas.ById[id]
		if area and id ~= "Starter" then
			local b = area.Bounds
			slab(model, b.MinX, b.MaxX, b.MinZ, b.MaxZ, GROUND, GRASS, 2)
		end
	end
	local paths, styles = ZooLand.DecodePaths(card.Pa)
	local cells: { [string]: Color3 } = {}
	for key in paths do
		cells[key] = PATH_COLOURS[styles[key] or Config.Land.DefaultPathStyle] or PATH_COLOURS.Brick
	end
	strips(model, cells, GROUND + 0.45)
	for _, plot in card.Pl do
		enclosure(model, plot)
	end
	for _, item in card.Am do
		local built = AmenityModels.Build(item.K)
		local info = Amenities.ById[item.K]
		if built and info then
			built:PivotTo(Amenities.CFrame(info, item.X, item.Z, item.T, GROUND))
			for _, part in built:GetDescendants() do
				if part:IsA("BasePart") then
					part.CanCollide = false
					part.CastShadow = false
				end
			end
			built.Parent = model
		end
	end
	for _, item in card.De do
		local info = ZooLand.DecorById[item.P]
		if info and info.Span and item.X2 and item.Z2 then
			local strung = Strung.Build(info.Span, Vector3.new(item.X, GROUND, item.Z), Vector3.new(item.X2, GROUND, item.Z2), find)
			for _, part in strung:GetChildren() do
				if part:IsA("BasePart") then
					part.CastShadow = false
					part.CanQuery = false
				end
			end
			strung.Parent = model
		elseif info then
			local base = CFrame.new(item.X, GROUND, item.Z) * CFrame.Angles(0, math.rad(item.R), 0)
			for _, entry in DecorParts.List(info, find) do
				put(model, entry.Name, base * entry.At)
			end
		end
	end
	return model
end

-- The billboard photo: the owner's saved camera, or a default isometric view of the whole zoo.
function ZooCard.Camera(card: Card): CFrame
	local ph = card.Ph
	if #ph == 6 then
		local at = Vector3.new(ph[1], ph[2], ph[3])
		local look = Vector3.new(ph[4], ph[5], ph[6])
		if look.Magnitude > 0.01 then
			return CFrame.lookAt(at, at + look.Unit)
		end
	end
	-- Fit the zoo's land in view from the default angle.
	local minX: number, maxX: number, minZ: number, maxZ: number = -40, 40, -65, 27.5
	for _, id in card.Ar do
		local area = ZooAreas.ById[id]
		if area then
			local b: ZooAreas.Rect = area.Bounds
			minX = math.min(minX, b.MinX)
			maxX = math.max(maxX, b.MaxX)
			minZ = math.min(minZ, b.MinZ)
			maxZ = math.max(maxZ, b.MaxZ)
		end
	end
	local centre = Vector3.new((minX + maxX) / 2, GROUND, (minZ + maxZ) / 2)
	local size = math.max(maxX - minX, maxZ - minZ)
	local yaw, pitch = math.rad(Config.Visiting.PhotoYaw), math.rad(Config.Visiting.PhotoPitch)
	local dir = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), math.cos(yaw) * math.cos(pitch))
	local at = centre + dir * size * 1.25
	return CFrame.lookAt(at, centre)
end

return ZooCard
