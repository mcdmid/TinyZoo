--!strict
-- Visitor amenities: toilets, snack stalls, ice cream carts and cleaners' sheds that the
-- player places on the zoo's grass (build mode > Zoo). Visitors start wanting each kind of
-- amenity once enough of them are in the zoo at once (Need.StartAt), and each amenity looks
-- after Serves visitors. Happiness is how well those needs are met: happy visitors pay a
-- little more, unhappy ones a little less (it's cosy, never a punishment). Snack stalls and
-- ice cream carts also sell snacks to visitors on their way out.
--
-- Amenities sit on the 5-stud world grid. A placed one is saved as { K = kind, X = cell x,
-- Z = cell z, T = turn }, where cell x covers world x from X*5 to X*5+5 (its lowest corner
-- cell) and turn is 0-3 quarter turns. Only grass counts: owned land areas minus their
-- paths and plots, plus two grass strips in the starter area's entrance plaza.

local Config = require(script.Parent:WaitForChild("Config"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))

export type Kind = {
	Id: string,
	Name: string,
	Icon: string, -- emoji for menus and visitors' thought bubbles
	Need: string, -- the need it looks after (Config.Amenities.Needs); "" for none
	Max: number?, -- most a zoo can have (the Animal House: 1)
	W: number, -- cells across (before turning)
	D: number, -- cells deep
	Price: number,
	Serves: number, -- visitors it looks after
	Blurb: string,
}
export type Item = { K: string, X: number, Z: number, T: number }

local Amenities = {}

Amenities.Kinds = {} :: { Kind }
Amenities.ById = {} :: { [string]: Kind }
for _, k in Config.Amenities.Kinds do
	local kind = k :: Kind
	table.insert(Amenities.Kinds, kind)
	Amenities.ById[kind.Id] = kind
end

local CELL = 5

-- Grass in the starter area that amenities may use (either side of the entrance plaza).
local STARTER_GRASS: { ZooAreas.Rect } = {
	{ MinX = -35, MaxX = -25, MinZ = 0, MaxZ = 25 },
	{ MinX = 25, MaxX = 35, MinZ = 0, MaxZ = 25 },
}

function Amenities.Footprint(kind: Kind, turn: number): (number, number)
	if turn % 2 == 1 then
		return kind.D, kind.W
	end
	return kind.W, kind.D
end

-- World position of an amenity's middle at ground level, and its rotation.
function Amenities.CFrame(kind: Kind, x: number, z: number, turn: number, ground: number): CFrame
	local w, d = Amenities.Footprint(kind, turn)
	local centre = Vector3.new((x + w / 2) * CELL, ground, (z + d / 2) * CELL)
	return CFrame.new(centre) * CFrame.Angles(0, -math.rad(90 * turn), 0)
end

-- Is the cell at (cx, cz) grass the player owns (not path, not a plot)?
function Amenities.CellFree(owned: { [string]: boolean }, cx: number, cz: number): boolean
	local x, z = (cx + 0.5) * CELL, (cz + 0.5) * CELL
	for _, r in STARTER_GRASS do
		if ZooAreas.InRect(r, x, z) then
			return true
		end
	end
	for _, area in ZooAreas.List do
		if area.Id ~= "Starter" and owned[area.Id] and ZooAreas.InRect(area.Bounds, x, z) then
			for _, path in area.Paths do
				if ZooAreas.InRect(path, x, z) then
					return false
				end
			end
			for _, n in area.Plots do
				local c = ZooAreas.Plots[n].Centre
				-- The plot, plus the strip in front of it where its sign stands.
				local out = ZooAreas.PathDirection(ZooAreas.Plots[n].Turn)
				local half = ZooAreas.PlotSize / 2
				local minX, maxX = c.X - half, c.X + half
				local minZ, maxZ = c.Z - half, c.Z + half
				if out.X > 0 then
					maxX += CELL
				elseif out.X < 0 then
					minX -= CELL
				elseif out.Z > 0 then
					maxZ += CELL
				else
					minZ -= CELL
				end
				if x > minX and x < maxX and z > minZ and z < maxZ then
					return false
				end
			end
			return true
		end
	end
	return false
end

-- The cells an amenity would cover.
function Amenities.Cells(kind: Kind, x: number, z: number, turn: number): { { number } }
	local w, d = Amenities.Footprint(kind, turn)
	local cells = {}
	for i = 0, w - 1 do
		for j = 0, d - 1 do
			table.insert(cells, { x + i, z + j })
		end
	end
	return cells
end

-- Can this amenity go here? Returns false and a reason if not.
function Amenities.Check(owned: { [string]: boolean }, placed: { Item }, kind: Kind, x: number, z: number, turn: number): (boolean, string?)
	if #placed >= Config.Amenities.MaxPlaced then
		return false, "That's as many amenities as the zoo can hold."
	end
	local taken: { [string]: boolean } = {}
	for _, item in placed do
		local other = Amenities.ById[item.K]
		if other then
			for _, c in Amenities.Cells(other, item.X, item.Z, item.T) do
				taken[c[1] .. "," .. c[2]] = true
			end
		end
	end
	for _, c in Amenities.Cells(kind, x, z, turn) do
		if taken[c[1] .. "," .. c[2]] then
			return false, "Something's already there."
		end
		if not Amenities.CellFree(owned, c[1], c[2]) then
			return false, "Amenities go on the zoo's grass (not paths or enclosures)."
		end
	end
	return true, nil
end

export type Mood = {
	Happiness: number, -- 0-1
	Pay: number, -- multiplier for what visitors pay
	SnackShare: number, -- share of visitors who can buy a snack (food stalls' room for them)
	DrinkShare: number, -- the same for drinks
	Wants: string?, -- the need that's least met right now, if any
	Met: { [string]: number }, -- 0-1 for each need that has started
}

-- How happy visitors are with these amenities when this many are in the zoo.
function Amenities.Mood(placed: { Item }, visitorsNow: number): Mood
	local serves: { [string]: number } = {}
	for _, item in placed do
		local kind = Amenities.ById[item.K]
		if kind then
			serves[kind.Need] = (serves[kind.Need] or 0) + kind.Serves
		end
	end
	local total, count = 0, 0
	local worst, worstValue = nil, 1
	local met: { [string]: number } = {}
	for _, need in Config.Amenities.Needs do
		if visitorsNow >= need.StartAt then
			local value = math.min(1, (serves[need.Id] or 0) / math.max(1, visitorsNow))
			met[need.Id] = value
			total += value
			count += 1
			if value < worstValue - 0.001 then
				worst, worstValue = need.Id, value
			end
		end
	end
	local happiness = if count > 0 then total / count else 1
	local pay = Config.Amenities.PayAtZero + (Config.Amenities.PayAtFull - Config.Amenities.PayAtZero) * happiness
	local snack = math.min(1, (serves.Food or 0) / math.max(1, visitorsNow))
	local drink = math.min(1, (serves.Drink or 0) / math.max(1, visitorsNow))
	return { Happiness = happiness, Pay = pay, SnackShare = snack, DrinkShare = drink, Wants = worst, Met = met }
end

function Amenities.NeedInfo(id: string): { Id: string, Name: string, Icon: string, StartAt: number, Wish: string }?
	for _, need in Config.Amenities.Needs do
		if need.Id == id then
			return need
		end
	end
	return nil
end

return Amenities
