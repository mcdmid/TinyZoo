--!strict
-- The zoo's paths as a grid of 5-stud cells, for visitors to find their own way round
-- (Cam, 16 Dec: visitors take different routes to see the enclosures, not one fixed loop, and
-- watch from any bit of path beside an enclosure). A cell is "x,z" of its middle; cells are
-- the starter map's cobble tiles, the joins into each bought area, and the path tiles the
-- player has laid (ZooLand), less any covered by a building.

local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))
local ZooLand = require(script.Parent:WaitForChild("ZooLand"))
local ZooPlots = require(script.Parent:WaitForChild("ZooPlots"))

local PathGrid = {}

export type Grid = {
	Cells: { [string]: Vector3 }, -- by key, the middle of each path cell at ground level
	Count: number,
}

local CELL = 5
local GROUND = MapLayout.GroundHeight

function PathGrid.Key(x: number, z: number): string
	-- Snap to the middle of the cell (cell middles sit at 2.5 + 5k).
	local cx = math.floor(x / CELL) * CELL + CELL / 2
	local cz = math.floor(z / CELL) * CELL + CELL / 2
	return ("%d,%d"):format(math.floor(cx * 2 + 0.5), math.floor(cz * 2 + 0.5))
end

local function centreOf(x: number, z: number): Vector3
	return Vector3.new(math.floor(x / CELL) * CELL + CELL / 2, GROUND, math.floor(z / CELL) * CELL + CELL / 2)
end

-- The starter map's path cells never change, so they're read once.
local starterCells: { Vector3 } = {}
for _, item in MapLayout.Items do
	if string.sub(item.Name, 1, 11) == "Tile_Cobble" then
		table.insert(starterCells, centreOf(item.Position.X, item.Position.Z))
	end
end

-- All path cells in the zoo as it stands.
function PathGrid.Build(state: ZooLand.State): Grid
	local grid: Grid = { Cells = {}, Count = 0 }
	local function add(p: Vector3)
		local k = PathGrid.Key(p.X, p.Z)
		if not grid.Cells[k] then
			grid.Cells[k] = p
			grid.Count += 1
		end
	end
	for _, p in starterCells do
		add(p)
	end
	for _, area in ZooAreas.List do
		if state.Owned[area.Id] then
			for _, at in area.Opens do
				add(centreOf(at.X, at.Z))
			end
		end
	end
	for k in state.Paths do
		local cx, cz = ZooLand.ParseKey(k)
		if cx and cz and not ZooLand.Blocked(state, cx, cz) then
			add(ZooLand.CellCentre(cx, cz))
		end
	end
	return grid
end

-- The path cell nearest a point (nil if the grid is empty).
function PathGrid.Nearest(grid: Grid, p: Vector3): Vector3?
	local exact = grid.Cells[PathGrid.Key(p.X, p.Z)]
	if exact then
		return exact
	end
	local best, bestD = nil, math.huge
	for _, c in grid.Cells do
		local d = (c.X - p.X) ^ 2 + (c.Z - p.Z) ^ 2
		if d < bestD then
			best, bestD = c, d
		end
	end
	return best
end

local STEPS = { { CELL, 0 }, { -CELL, 0 }, { 0, CELL }, { 0, -CELL } }

-- Walking distances (in cells) from one cell to every cell it can reach, and how each was
-- reached, for PathGrid.RouteTo.
export type Reach = { Dist: { [string]: number }, CameFrom: { [string]: string }, Start: string }

function PathGrid.Reach(grid: Grid, from: Vector3): Reach
	local startKey = PathGrid.Key(from.X, from.Z)
	local reach: Reach = { Dist = { [startKey] = 0 }, CameFrom = {}, Start = startKey }
	if not grid.Cells[startKey] then
		return reach
	end
	local queue = { startKey }
	local head = 1
	while head <= #queue do
		local k = queue[head]
		head += 1
		local c = grid.Cells[k]
		for _, s in STEPS do
			local nk = PathGrid.Key(c.X + s[1], c.Z + s[2])
			if grid.Cells[nk] and reach.Dist[nk] == nil then
				reach.Dist[nk] = reach.Dist[k] + 1
				reach.CameFrom[nk] = k
				table.insert(queue, nk)
			end
		end
	end
	return reach
end

-- The cell route (cell middles) from a Reach's start to a cell; nil if it can't be reached.
function PathGrid.RouteTo(grid: Grid, reach: Reach, to: Vector3): { Vector3 }?
	local k = PathGrid.Key(to.X, to.Z)
	if reach.Dist[k] == nil then
		return nil
	end
	local list = {}
	while k ~= reach.Start do
		table.insert(list, 1, grid.Cells[k])
		k = reach.CameFrom[k]
	end
	table.insert(list, 1, grid.Cells[reach.Start])
	return list
end

function PathGrid.Distance(reach: Reach, to: Vector3): number?
	return reach.Dist[PathGrid.Key(to.X, to.Z)]
end

-- True if a straight walk from a to b stays on path cells the whole way.
function PathGrid.Clear(grid: Grid, a: Vector3, b: Vector3): boolean
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local steps = math.max(1, math.ceil(d.Magnitude / 1))
	for i = 0, steps do
		local p = a + d * (i / steps)
		-- Check a little to each side too, so the walk doesn't clip a corner.
		for _, side in { 0, 1.2, -1.2 } do
			local n = if d.Magnitude > 0 then Vector3.new(-d.Z, 0, d.X).Unit * side else Vector3.zero
			if not grid.Cells[PathGrid.Key(p.X + n.X, p.Z + n.Z)] then
				return false
			end
		end
	end
	return true
end

-- Straightens a cell route: drops corners that can be cut while staying on the path.
function PathGrid.Smooth(grid: Grid, route: { Vector3 }): { Vector3 }
	if #route <= 2 then
		return route
	end
	local out = { route[1] }
	local i = 1
	while i < #route do
		local j = #route
		while j > i + 1 and not PathGrid.Clear(grid, route[i], route[j]) do
			j -= 1
		end
		table.insert(out, route[j])
		i = j
	end
	return out
end

-- Path cells right beside a plot's fence (sharing a side with the plot, not just a corner),
-- each with the direction from the cell towards the plot.
function PathGrid.ViewCells(grid: Grid, centre: Vector3, size: number): { { Pos: Vector3, Toward: Vector3 } }
	local half = size / 2
	local list = {}
	local x = centre.X - half + CELL / 2
	while x < centre.X + half do
		for _, side in { -1, 1 } do
			local c = grid.Cells[PathGrid.Key(x, centre.Z + side * (half + CELL / 2))]
			if c then
				table.insert(list, { Pos = c, Toward = Vector3.new(0, 0, -side) })
			end
		end
		x += CELL
	end
	local z = centre.Z - half + CELL / 2
	while z < centre.Z + half do
		for _, side in { -1, 1 } do
			local c = grid.Cells[PathGrid.Key(centre.X + side * (half + CELL / 2), z)]
			if c then
				table.insert(list, { Pos = c, Toward = Vector3.new(-side, 0, 0) })
			end
		end
		z += CELL
	end
	return list
end

-- The same for a whole enclosure: round both halves of a combined one.
function PathGrid.PlotViewCells(grid: Grid, plot: number): { { Pos: Vector3, Toward: Vector3 } }
	local list = {}
	for _, n in ZooPlots.Halves(plot) do
		local centre = ZooPlots.Centres[n]
		if centre then
			for _, cell in PathGrid.ViewCells(grid, centre, ZooPlots.Size) do
				table.insert(list, cell)
			end
		end
	end
	return list
end

return PathGrid
