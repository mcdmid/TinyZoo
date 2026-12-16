--!strict
-- Free-build land (Cam, 16 Dec round 4). The starter area keeps its fixed layout; every area
-- bought after it starts as plain grass, and the player builds on it:
--   * paths: 5 x 5 stud tiles on the world grid (cell cx covers x = cx*5 .. cx*5+5)
--   * enclosures: 5 x 5 cells on the same grid, saved as { X, Z, T } = lowest corner cell
--     and which side its sign faces (T: 0 = +X, 1 = -Z, 2 = -X, 3 = +Z)
--   * buildings (amenities): on a grid half that size (2.5 studs), allowed on paths
--   * decor (trees, benches, lamps...): anywhere on grass, turned freely
-- This module holds the rules, shared by the server (the real check) and the client's ghost.
-- Visitors only reach an enclosure if a path touches one of its sides.

local Config = require(script.Parent:WaitForChild("Config"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))
local Amenities = require(script.Parent:WaitForChild("Amenities"))
local MapLayout = require(script.Parent:WaitForChild("MapLayout"))

local ZooLand = {}

local CELL = 5
local PLOT = 5 -- cells along each side of an enclosure
ZooLand.Cell = CELL
ZooLand.PlotCells = PLOT
ZooLand.Ground = MapLayout.GroundHeight

export type PlotAt = { X: number, Z: number, T: number }
export type DecorItem = { P: string, X: number, Z: number, R: number }
export type DecorInfo = { Id: string, Name: string, Icon: string, Price: number, Radius: number, Extra: { string }? }
export type PathStyle = { Id: string, Name: string, Icon: string, Price: number, Blurb: string }
export type State = {
	Owned: { [string]: boolean },
	Paths: { [string]: boolean }, -- player path cells, "cx,cz"
	PathStyles: { [string]: string }, -- style of each path cell that isn't the default
	PathTurns: { [string]: number }, -- quarter turns of path cells the player turned (bricks' direction)
	Plots: { [number]: PlotAt }, -- placed enclosures (not the starter area's four)
	Amenities: { Amenities.Item },
	Decor: { DecorItem },
}

ZooLand.PathStyles = {} :: { PathStyle }
ZooLand.PathStyleById = {} :: { [string]: PathStyle }
for _, item in Config.Land.PathStyles do
	local style = item :: PathStyle
	table.insert(ZooLand.PathStyles, style)
	ZooLand.PathStyleById[style.Id] = style
end

function ZooLand.StyleOf(state: State, k: string): string
	return state.PathStyles[k] or Config.Land.DefaultPathStyle
end

ZooLand.Decor = {} :: { DecorInfo }
ZooLand.DecorById = {} :: { [string]: DecorInfo }
for _, item in Config.ZooDecor.Items do
	local info = item :: DecorInfo
	table.insert(ZooLand.Decor, info)
	ZooLand.DecorById[info.Id] = info
end

function ZooLand.Key(cx: number, cz: number): string
	return cx .. "," .. cz
end

function ZooLand.ParseKey(k: string): (number?, number?)
	local a, b = string.match(k, "^(%-?%d+),(%-?%d+)$")
	return tonumber(a), tonumber(b)
end

function ZooLand.CellOf(x: number, z: number): (number, number)
	return math.floor(x / CELL), math.floor(z / CELL)
end

function ZooLand.CellCentre(cx: number, cz: number): Vector3
	return Vector3.new((cx + 0.5) * CELL, ZooLand.Ground, (cz + 0.5) * CELL)
end

-- Which owned free-build area (not the starter area) a world point is in, if any.
function ZooLand.AreaAt(owned: { [string]: boolean }, x: number, z: number): string?
	for _, area in ZooAreas.List do
		if area.Id ~= "Starter" and owned[area.Id] and ZooAreas.InRect(area.Bounds, x, z) then
			return area.Id
		end
	end
	return nil
end

-- Grass in the starter area that buildings and decor may use (either side of the entrance plaza).
ZooLand.StarterGrass = {
	{ MinX = -35, MaxX = -25, MinZ = 0, MaxZ = 25 },
	{ MinX = 25, MaxX = 35, MinZ = 0, MaxZ = 25 },
} :: { ZooAreas.Rect }

local function onStarterGrass(x: number, z: number): boolean
	for _, r in ZooLand.StarterGrass do
		if ZooAreas.InRect(r, x, z) then
			return true
		end
	end
	return false
end

-- Anywhere in the starter garden apart from its four enclosures, the ticket office and the
-- turnstiles (Cam, 16 Dec: "decor anywhere apart from in enclosures and on buildings", e.g. a
-- bench behind the ticket office). The hedge runs along z = 27.5, so stop short of it.
local STARTER = { MinX = -39, MaxX = 39, MinZ = -64, MaxZ = 25.5 }
local NO_DECOR = {
	{ MinX = -6.5, MaxX = 6.5, MinZ = 16, MaxZ = 27 }, -- ticket office
	{ MinX = -10, MaxX = -5, MinZ = 11, MaxZ = 16 }, -- turnstiles
	{ MinX = 5, MaxX = 10, MinZ = 11, MaxZ = 16 },
} :: { ZooAreas.Rect }
local function onStarterLand(x: number, z: number, margin: number): boolean
	if not ZooAreas.InRect(STARTER, x, z) then
		return false
	end
	for _, r in NO_DECOR do
		if ZooAreas.InRect(r, x, z) then
			return false
		end
	end
	for _, plot in MapLayout.Plots do
		if x > plot.Min.X - margin and x < plot.Max.X + margin and z > plot.Min.Z - margin and z < plot.Max.Z + margin then
			return false
		end
	end
	return true
end

-- Enclosures --------------------------------------------------------------------------------

function ZooLand.PlotCentre(at: PlotAt): Vector3
	return Vector3.new((at.X + PLOT / 2) * CELL, ZooLand.Ground, (at.Z + PLOT / 2) * CELL)
end

-- Where an enclosure's wooden sign stands: just outside the side it faces, near one corner
-- (PlotService builds it here).
function ZooLand.SignPoint(at: PlotAt): Vector3
	local out = ZooAreas.PathDirection(at.T)
	local along = ZooAreas.PathDirection(at.T + 1)
	return ZooLand.PlotCentre(at) + out * (PLOT * CELL / 2 + 1.75) - along * 7.5
end

-- The corner cell for an enclosure whose middle is nearest this point.
function ZooLand.PlotCornerNear(x: number, z: number): (number, number)
	return math.floor(x / CELL - PLOT / 2 + 0.5), math.floor(z / CELL - PLOT / 2 + 0.5)
end

local function inPlot(at: PlotAt, cx: number, cz: number): boolean
	return cx >= at.X and cx < at.X + PLOT and cz >= at.Z and cz < at.Z + PLOT
end

-- The placed enclosure covering this cell, if any.
function ZooLand.PlotAtCell(state: State, cx: number, cz: number): number?
	for n, at in state.Plots do
		if inPlot(at, cx, cz) then
			return n
		end
	end
	return nil
end

-- Is the world point inside (or within margin studs of) a placed enclosure?
local function nearPlot(state: State, x: number, z: number, margin: number): boolean
	for _, at in state.Plots do
		local minX, minZ = at.X * CELL, at.Z * CELL
		if x > minX - margin and x < minX + PLOT * CELL + margin and z > minZ - margin and z < minZ + PLOT * CELL + margin then
			return true
		end
	end
	return false
end

-- Does a path touch one side of this enclosure (so visitors can see in)?
function ZooLand.PlotHasPath(state: State, at: PlotAt): boolean
	for i = 0, PLOT - 1 do
		if state.Paths[ZooLand.Key(at.X + i, at.Z - 1)] or state.Paths[ZooLand.Key(at.X + i, at.Z + PLOT)]
			or state.Paths[ZooLand.Key(at.X - 1, at.Z + i)] or state.Paths[ZooLand.Key(at.X + PLOT, at.Z + i)] then
			return true
		end
	end
	return false
end

-- Amenities and decor in the way of a 5x5 enclosure (or a single cell).
local function amenityInCells(state: State, minX: number, minZ: number, maxX: number, maxZ: number, skip: number?): boolean
	for i, item in state.Amenities do
		local kind = Amenities.ById[item.K]
		if kind and i ~= skip then
			local w, d = Amenities.Footprint(kind, item.T)
			local ax, az = item.X * Amenities.Grid, item.Z * Amenities.Grid
			local bx, bz = ax + w * CELL, az + d * CELL
			if ax < maxX and bx > minX and az < maxZ and bz > minZ then
				return true
			end
		end
	end
	return false
end

local function decorInRect(state: State, minX: number, minZ: number, maxX: number, maxZ: number): boolean
	for _, item in state.Decor do
		local info = ZooLand.DecorById[item.P]
		local r = if info then info.Radius * 0.6 else 1
		if item.X > minX - r and item.X < maxX + r and item.Z > minZ - r and item.Z < maxZ + r then
			return true
		end
	end
	return false
end

function ZooLand.CheckEnclosure(state: State, cx: number, cz: number, turn: number, skipPlot: number?): (boolean, string?)
	for i = 0, PLOT - 1 do
		for j = 0, PLOT - 1 do
			local x, z = (cx + i + 0.5) * CELL, (cz + j + 0.5) * CELL
			if not ZooLand.AreaAt(state.Owned, x, z) then
				return false, "Enclosures go on land you've bought (past the starter garden)."
			end
			if state.Paths[ZooLand.Key(cx + i, cz + j)] then
				return false, "There's a path in the way."
			end
			local other = ZooLand.PlotAtCell(state, cx + i, cz + j)
			if other and other ~= skipPlot then
				return false, "That's on top of another enclosure."
			end
		end
	end
	local minX, minZ = cx * CELL, cz * CELL
	local maxX, maxZ = minX + PLOT * CELL, minZ + PLOT * CELL
	if amenityInCells(state, minX, minZ, maxX, maxZ) then
		return false, "A building is in the way."
	end
	if decorInRect(state, minX, minZ, maxX, maxZ) then
		return false, "Move the decorations out of the way first."
	end
	-- Signs mustn't end up inside an enclosure: this one's, or a neighbour's facing this way.
	local sign = ZooLand.SignPoint({ X = cx, Z = cz, T = turn })
	local scx, scz = ZooLand.CellOf(sign.X, sign.Z)
	local under = ZooLand.PlotAtCell(state, scx, scz)
	if under and under ~= skipPlot then
		return false, "Its sign would be inside the next enclosure. Turn it round."
	end
	for n, at in state.Plots do
		if n ~= skipPlot then
			local p = ZooLand.SignPoint(at)
			local px, pz = ZooLand.CellOf(p.X, p.Z)
			if px >= cx and px < cx + PLOT and pz >= cz and pz < cz + PLOT then
				return false, "That covers another enclosure's sign."
			end
		end
	end
	return true, nil
end

-- Paths ---------------------------------------------------------------------------------------

-- style: laying a different style over an existing path swaps it.
-- turn: lay it turned this many quarter turns (nil = don't care). A path already there of the
-- same style can still be re-laid to turn it.
function ZooLand.CheckPath(state: State, cx: number, cz: number, style: string?, turn: number?): (boolean, string?)
	local centre = ZooLand.CellCentre(cx, cz)
	if not ZooLand.AreaAt(state.Owned, centre.X, centre.Z) then
		return false, "Paths go on land you've bought (past the starter garden)."
	end
	local k = ZooLand.Key(cx, cz)
	if state.Paths[k] and (style == nil or ZooLand.StyleOf(state, k) == style)
		and (turn == nil or state.PathTurns[k] == turn) then
		return false, "There's a path here already."
	end
	if ZooLand.PlotAtCell(state, cx, cz) then
		return false, "That's inside an enclosure."
	end
	return true, nil
end

-- Buildings (amenities, on the half grid) ---------------------------------------------------

function ZooLand.CheckAmenity(state: State, kind: Amenities.Kind, hx: number, hz: number, turn: number, skip: number?): (boolean, string?)
	local count = 0
	for i, item in state.Amenities do
		if i ~= skip then
			count += 1
		end
	end
	if count >= Config.Amenities.MaxPlaced then
		return false, "That's as many buildings as the zoo can hold."
	end
	if kind.Max then
		local have = 0
		for i, item in state.Amenities do
			if i ~= skip and item.K == kind.Id then
				have += 1
			end
		end
		if have >= kind.Max then
			return false, ("Your zoo already has a %s."):format(kind.Name)
		end
	end
	local half = Amenities.Grid
	local w, d = Amenities.Footprint(kind, turn)
	local minX, minZ = hx * half, hz * half
	local maxX, maxZ = minX + w * CELL, minZ + d * CELL
	-- Every half cell must be zoo grass or path you own.
	local x = minX + half / 2
	while x < maxX do
		local z = minZ + half / 2
		while z < maxZ do
			if not (ZooLand.AreaAt(state.Owned, x, z) or onStarterGrass(x, z)) then
				return false, "Buildings go on your zoo's grass or paths."
			end
			if nearPlot(state, x, z, 0) then
				return false, "That's inside an enclosure."
			end
			z += half
		end
		x += half
	end
	if amenityInCells(state, minX, minZ, maxX, maxZ, skip) then
		return false, "Something's already there."
	end
	return true, nil
end

-- Decor (free form) -------------------------------------------------------------------------

function ZooLand.CheckDecor(state: State, info: DecorInfo, x: number, z: number, skip: number?): (boolean, string?)
	if #state.Decor >= Config.ZooDecor.MaxPlaced and skip == nil then
		return false, "That's as much decor as the zoo can hold."
	end
	-- Decor can sit on grass or on paths (Cam, 16 Dec).
	if not (ZooLand.AreaAt(state.Owned, x, z) or onStarterLand(x, z, info.Radius * 0.5)) then
		return false, if ZooAreas.InRect(STARTER, x, z) then "Not on an enclosure or a building." else "Decor goes inside your zoo."
	end
	if nearPlot(state, x, z, info.Radius * 0.5) then
		return false, "Too close to an enclosure."
	end
	local r = info.Radius
	if amenityInCells(state, x - r * 0.5, z - r * 0.5, x + r * 0.5, z + r * 0.5) then
		return false, "A building is in the way."
	end
	for i, item in state.Decor do
		local other = ZooLand.DecorById[item.P]
		if i ~= skip and other then
			local gap = (r + other.Radius) * 0.55
			if (item.X - x) ^ 2 + (item.Z - z) ^ 2 < gap * gap then
				return false, "Too close to another decoration."
			end
		end
	end
	return true, nil
end

-- Visitors' walking cells -------------------------------------------------------------------

-- Is this path cell's middle under a building (so visitors walk round it)?
function ZooLand.Blocked(state: State, cx: number, cz: number): boolean
	local c = ZooLand.CellCentre(cx, cz)
	return amenityInCells(state, c.X, c.Z, c.X, c.Z)
end

-- The land as a save describes it (server).
function ZooLand.FromData(data: any): State
	local paths = {}
	for _, k in data.Paths or {} do
		paths[k] = true
	end
	local styles = {}
	for k, style in data.PathStyle or {} do
		if paths[k] and style ~= Config.Land.DefaultPathStyle then
			styles[k] = style
		end
	end
	local turns = {}
	for k, turn in data.PathTurn or {} do
		if paths[k] and type(turn) == "number" then
			turns[k] = turn
		end
	end
	local plots = {}
	for k, saved in data.Plots or {} do
		local n = tonumber(k)
		if n and saved.At then
			plots[n] = saved.At
		end
	end
	return {
		Owned = ZooAreas.Owned(data.Areas),
		Paths = paths,
		PathStyles = styles,
		PathTurns = turns,
		Plots = plots,
		Amenities = data.Amenities or {},
		Decor = data.ZooDecor or {},
	}
end

-- Encoding for the replicated copies (attributes on Workspace.ZooPlots) --------------------

function ZooLand.EncodePlots(plots: { [number]: PlotAt }): string
	local parts = {}
	for n, at in plots do
		table.insert(parts, ("%d:%d:%d:%d"):format(n, at.X, at.Z, at.T))
	end
	table.sort(parts)
	return table.concat(parts, ";")
end

function ZooLand.DecodePlots(text: string?): { [number]: PlotAt }
	local plots = {}
	for _, chunk in string.split(text or "", ";") do
		local n, x, z, t = string.match(chunk, "^(%d+):(%-?%d+):(%-?%d+):(%d)$")
		if n then
			plots[tonumber(n) :: number] = { X = tonumber(x) :: number, Z = tonumber(z) :: number, T = tonumber(t) :: number }
		end
	end
	return plots
end

-- "cx,cz" for default-style tiles, "cx,cz=Style" for the rest.
-- "cx,cz" or "cx,cz=Style", with "@turn" on the end of a turned tile.
function ZooLand.EncodePaths(paths: { [string]: boolean }, styles: { [string]: string }?, turns: { [string]: number }?): string
	local list = {}
	for k in paths do
		local style = if styles then styles[k] else nil
		local turn = if turns then turns[k] else nil
		local entry = if style then k .. "=" .. style else k
		table.insert(list, if turn then entry .. "@" .. turn else entry)
	end
	table.sort(list)
	return table.concat(list, ";")
end

function ZooLand.DecodePaths(text: string?): ({ [string]: boolean }, { [string]: string }, { [string]: number })
	local set, styles, turns = {}, {}, {}
	for _, raw in string.split(text or "", ";") do
		local head, t = string.match(raw, "^(.-)@(%d)$")
		local chunk: string = head or raw
		if chunk ~= "" then
			local key = string.match(chunk, "^([^=]+)") or chunk
			if t then
				turns[key] = tonumber(t) :: number
			end
			local k, style = string.match(chunk, "^([^=]+)=(.+)$")
			if k and style then
				set[k] = true
				styles[k] = style
			else
				set[chunk] = true
			end
		end
	end
	return set, styles, turns
end

return ZooLand
