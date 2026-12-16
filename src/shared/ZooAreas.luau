--!strict
-- The zoo's land. The starter area (the map from MapLayout, plots 1-4) is always yours; the
-- other areas are fields until you buy them (Config.Areas has the prices). Each area adds
-- four 5x5 enclosure plots, and grass round them for paths, decor and amenities.
-- Fully bought, the zoo is one rectangle (Footprint) of 5 x 2 areas = 40 plots:
--
--   NorthFarWest | NorthWest | North   | NorthEast | NorthFarEast    avenue z = -100
--   FarWest      | West      | Starter | East      | FarEast         avenue z = -30
--                          (entrance, z = 27.5)
--
-- Inside the zoo the visitors' paths form a tree: the starter path from the ticket office,
-- a cross avenue at z = -30 that runs west and east, the main path carrying on north, and
-- a second cross avenue at z = -100 through the north row.
--
-- Turn says which side of a plot its visitors' path is on (pen designs are made with the
-- path on +X): 0 = +X, 1 = -Z, 2 = -X, 3 = +Z.

local MapLayout = require(script.Parent:WaitForChild("MapLayout"))

export type Plot = { Centre: Vector3, Turn: number }
export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
export type Area = {
	Id: string,
	Name: string,
	Requires: string?, -- must own this area first
	Bounds: Rect,
	Plots: { number }, -- plot numbers in this area
	Paths: { Rect }, -- cobbled paths to lay when it's bought
	Opens: { Vector3 }, -- edge blocks of the neighbouring area to swap for path
	Route: { Vector3 }, -- visitors' path: Route[1] is on the parent area's path
	Entry: Vector3, -- the For Sale sign
	EntryFacing: Vector3, -- the way the sign faces (towards the zoo)
}

local ZooAreas = {}

local GROUND = MapLayout.GroundHeight
local function v(x: number, z: number): Vector3
	return Vector3.new(x, GROUND, z)
end

ZooAreas.PlotSize = 25

-- Every plot in the zoo, numbered. 1-4 are the starter map's plots.
ZooAreas.Plots = {} :: { Plot }
for i, plot in MapLayout.Plots do
	local c = (plot.Min + plot.Max) / 2
	ZooAreas.Plots[i] = { Centre = v(c.X, c.Z), Turn = if plot.PathSide == "W" then 2 else 0 }
end

local function addPlots(list: { { number } }): { number }
	local numbers = {}
	for _, p in list do
		table.insert(ZooAreas.Plots, { Centre = v(p[1], p[2]), Turn = p[3] })
		table.insert(numbers, #ZooAreas.Plots)
	end
	return numbers
end

-- A side area (west or east of the middle column, along a cross avenue at z = avenue).
-- side = -1 west, 1 east. inner is the x of its edge nearest the zoo's middle. front is
-- its south edge (the front row reaches the entrance hedge, so it has a lawn there).
-- opens: the middle area's edge blocks to swap for path (only the starter map has them).
local function sideArea(id: string, name: string, requires: string, side: number, inner: number, avenue: number, front: number, opens: boolean): Area
	local outer = inner + side * 85
	local near, far = inner + side * 22.5, inner + side * 57.5
	local minX, maxX = math.min(inner, outer), math.max(inner, outer)
	local south, north = avenue + 17.5, avenue - 17.5
	return {
		Id = id,
		Name = name,
		Requires = requires,
		Bounds = { MinX = minX, MaxX = maxX, MinZ = avenue - 35, MaxZ = front },
		-- South of the avenue the path is on the plot's -Z side (turn 1), north of it +Z (turn 3).
		Plots = addPlots({ { near, south, 1 }, { near, north, 3 }, { far, south, 1 }, { far, north, 3 } }),
		Paths = { { MinX = math.min(inner, outer - side * 5), MaxX = math.max(inner, outer - side * 5), MinZ = avenue - 5, MaxZ = avenue + 5 } },
		Opens = if opens then { v(inner - side * 2.5, avenue - 2.5), v(inner - side * 2.5, avenue + 2.5) } else {},
		Route = { v(inner - side * 3, avenue), v(outer - side * 8, avenue) },
		Entry = v(inner + side * 1.5, avenue + 8.5),
		EntryFacing = Vector3.new(-side, 0, 0),
	}
end

local starter: Area = {
	Id = "Starter",
	Name = "Starter Garden",
	Requires = nil,
	Bounds = { MinX = -40, MaxX = 40, MinZ = -65, MaxZ = 65 },
	Plots = { 1, 2, 3, 4 },
	Paths = {},
	Opens = {},
	-- Ticket office -> the cross avenue -> the far end of the starter path.
	Route = { v(0, -2), v(0, -30), v(0, -52) },
	Entry = v(0, 0),
	EntryFacing = Vector3.new(0, 0, 1),
}

local north: Area = {
	Id = "North",
	Name = "North Meadow",
	Requires = "Starter",
	Bounds = { MinX = -40, MaxX = 40, MinZ = -135, MaxZ = -65 },
	Plots = addPlots({ { -22.5, -82.5, 0 }, { 22.5, -82.5, 2 }, { -22.5, -117.5, 0 }, { 22.5, -117.5, 2 } }),
	Paths = {
		{ MinX = -10, MaxX = 10, MinZ = -130, MaxZ = -65 },
		-- The north cross avenue, edge to edge so it carries on into the north row.
		{ MinX = -40, MaxX = 40, MinZ = -105, MaxZ = -95 },
	},
	Opens = { v(-7.5, -62.5), v(-2.5, -62.5), v(2.5, -62.5), v(7.5, -62.5) },
	Route = { v(0, -52), v(0, -100), v(0, -124) },
	Entry = v(-12.5, -66.5),
	EntryFacing = Vector3.new(0, 0, 1),
}

-- Plot numbers come from the order these are made, and saves use them: only add new
-- areas at the end.
local FRONT = 25 -- the entrance hedge runs along z = 27.5
local west = sideArea("West", "West Field", "Starter", -1, -40, -30, FRONT, true)
local east = sideArea("East", "East Field", "Starter", 1, 40, -30, FRONT, true)
local farWest = sideArea("FarWest", "Far West Woods", "West", -1, -125, -30, FRONT, false)
local farEast = sideArea("FarEast", "Far East Woods", "East", 1, 125, -30, FRONT, false)
local northWest = sideArea("NorthWest", "Orchard", "North", -1, -40, -100, -65, false)
local northEast = sideArea("NorthEast", "Sunny Slope", "North", 1, 40, -100, -65, false)
local northFarWest = sideArea("NorthFarWest", "Bluebell Wood", "NorthWest", -1, -125, -100, -65, false)
local northFarEast = sideArea("NorthFarEast", "Hilltop", "NorthEast", 1, 125, -100, -65, false)
-- The far areas carry on from the near ones' avenues.
farWest.Route[1] = west.Route[2]
farEast.Route[1] = east.Route[2]
west.Route[1] = starter.Route[2]
east.Route[1] = starter.Route[2]
northWest.Route[1] = north.Route[2]
northEast.Route[1] = north.Route[2]
northFarWest.Route[1] = northWest.Route[2]
northFarEast.Route[1] = northEast.Route[2]

-- In buying order.
ZooAreas.List = { starter, north, west, east, northWest, northEast, farWest, farEast, northFarWest, northFarEast } :: { Area }

ZooAreas.ById = {} :: { [string]: Area }
ZooAreas.PlotArea = {} :: { [number]: string }
for _, area in ZooAreas.List do
	ZooAreas.ById[area.Id] = area
	for _, n in area.Plots do
		ZooAreas.PlotArea[n] = area.Id
	end
end

-- The whole zoo when every area is bought.
ZooAreas.Footprint = { MinX = -210, MaxX = 210, MinZ = -135, MaxZ = 65 } :: Rect -- (65 takes in the car park)

-- Visitors walk in from the car park and through the turnstile to here, then round the
-- tour, then back out past the other turnstile.
ZooAreas.TourStart = { Vector3.new(-7.5, GROUND, 18.125), Vector3.new(-7.5, GROUND, 6.875) }
ZooAreas.TourEnd = {
	Vector3.new(7.5, GROUND, 6.875),
	Vector3.new(7.5, GROUND, 18.125),
	Vector3.new(7.5, GROUND, 30), -- out through the right-hand turnstile, beside the ticket office
	Vector3.new(3.75, GROUND, 33),
	Vector3.new(3.75, GROUND, 36.25),
	Vector3.new(3.75, GROUND, 52.188),
}
ZooAreas.LaneOffset = 4 -- visitors keep to the left of the path by this many studs

-- Owned areas as a set from the "Areas" list or attribute string.
function ZooAreas.Owned(list: { string } | string | nil): { [string]: boolean }
	local set = { Starter = true }
	local items: { string } = {}
	if type(list) == "string" then
		items = string.split(list, ",")
	elseif type(list) == "table" then
		items = list
	end
	for _, id in items do
		if ZooAreas.ById[id] then
			set[id] = true
		end
	end
	return set
end

function ZooAreas.CanBuy(owned: { [string]: boolean }, id: string): boolean
	local area = ZooAreas.ById[id]
	return area ~= nil and not owned[id] and (area.Requires == nil or owned[area.Requires] == true)
end

-- Unit vector from a plot's middle towards its visitors' path.
function ZooAreas.PathDirection(turn: number): Vector3
	local dirs = { Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1) }
	return dirs[(turn % 4) + 1]
end

function ZooAreas.InRect(r: Rect, x: number, z: number): boolean
	return x > r.MinX and x < r.MaxX and z > r.MinZ and z < r.MaxZ
end

local function key(p: Vector3): string
	return ("%d,%d"):format(math.floor(p.X + 0.5), math.floor(p.Z + 0.5))
end

local function left(d: Vector3): Vector3
	-- Facing -Z your left is -X, so left of (x, z) is (z, -x).
	return Vector3.new(d.Z, 0, -d.X)
end

-- The visitors' walk round the given areas, as points at ground level. It walks every path
-- out and back keeping to the left (always taking the leftmost turn first), so visitors
-- never cross the path and pass every plot on its own side.
function ZooAreas.Tour(areas: { [string]: boolean }): { Vector3 }
	-- Path tree from the routes of these areas (and anything they're reached through).
	local include: { [string]: boolean } = {}
	for id in areas do
		local a: Area? = ZooAreas.ById[id]
		while a do
			include[a.Id] = true
			a = if a.Requires then ZooAreas.ById[a.Requires] else nil
		end
	end
	local points: { [string]: Vector3 } = {}
	local links: { [string]: { string } } = {}
	local function link(a: Vector3, b: Vector3)
		local ka, kb = key(a), key(b)
		points[ka], points[kb] = a, b
		links[ka] = links[ka] or {}
		links[kb] = links[kb] or {}
		if not table.find(links[ka], kb) then
			table.insert(links[ka], kb)
			table.insert(links[kb], ka)
		end
	end
	for _, area in ZooAreas.List do
		if include[area.Id] then
			for i = 1, #area.Route - 1 do
				link(area.Route[i], area.Route[i + 1])
			end
		end
	end
	-- Walk the tree, leftmost turn first.
	local visit: { Vector3 } = {}
	local function walk(at: string, from: string?)
		local here = points[at]
		table.insert(visit, here)
		local incoming = if from then (here - points[from]).Unit else Vector3.new(0, 0, -1)
		local kids = {}
		for _, k in links[at] or {} do
			if k ~= from then
				table.insert(kids, k)
			end
		end
		local function turnAngle(k: string): number
			local d = (points[k] - here).Unit
			return math.atan2(left(incoming):Dot(d), incoming:Dot(d))
		end
		table.sort(kids, function(a: string, b: string)
			return turnAngle(a) > turnAngle(b)
		end)
		for _, k in kids do
			walk(k, at)
			table.insert(visit, here)
		end
	end
	local root = starter.Route[1]
	walk(key(root), nil)

	-- Shift each point onto the left lane. Corners use a mitre; dead ends turn in a U.
	local lane = ZooAreas.LaneOffset
	local out: { Vector3 } = {}
	for i, p in visit do
		local dIn = if i > 1 then (p - visit[i - 1]).Unit else nil
		local dOut = if i < #visit then (visit[i + 1] - p).Unit else nil
		if dIn and dOut then
			local l1, l2 = left(dIn), left(dOut)
			local dot = l1:Dot(l2)
			if dot < -0.9 then
				table.insert(out, p + l1 * lane)
				table.insert(out, p + l2 * lane)
			else
				table.insert(out, p + (l1 + l2) / (1 + dot) * lane)
			end
		else
			table.insert(out, p + left((dIn or dOut) :: Vector3) * lane)
		end
	end
	local tour = table.clone(ZooAreas.TourStart)
	table.move(out, 1, #out, #tour + 1, tour)
	table.move(ZooAreas.TourEnd, 1, #ZooAreas.TourEnd, #tour + 1, tour)
	return tour
end

return ZooAreas
