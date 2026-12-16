--!strict
-- Visitor amenities: toilets, snack stalls, ice cream carts and cleaners' sheds that the
-- player places on the zoo's grass (build mode > Zoo). Visitors start wanting each kind of
-- amenity once enough of them are in the zoo at once (Need.StartAt), and each amenity looks
-- after Serves visitors. Happiness is how well those needs are met: happy visitors pay a
-- little more, unhappy ones a little less (it's cosy, never a punishment). Snack stalls and
-- ice cream carts also sell snacks to visitors on their way out.
--
-- A placed one is saved as { K = kind, X, Z = its lowest corner in 2.5-stud steps, T = turn
-- (0-3 quarter turns) }. Where they may go is in src/shared/ZooLand.luau: zoo grass or paths
-- on bought land, plus two grass strips in the starter area's entrance plaza.

local Config = require(script.Parent:WaitForChild("Config"))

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
-- Amenities sit on a grid half the size of a path tile (Cam, 16 Dec round 4), so X and Z
-- count 2.5-stud steps. Footprints (W, D) are still in 5-stud blocks.
Amenities.Grid = CELL / 2

function Amenities.Footprint(kind: Kind, turn: number): (number, number)
	if turn % 2 == 1 then
		return kind.D, kind.W
	end
	return kind.W, kind.D
end

-- World position of an amenity's middle at ground level, and its rotation.
function Amenities.CFrame(kind: Kind, x: number, z: number, turn: number, ground: number): CFrame
	local w, d = Amenities.Footprint(kind, turn)
	local centre = Vector3.new(x * Amenities.Grid + w * CELL / 2, ground, z * Amenities.Grid + d * CELL / 2)
	return CFrame.new(centre) * CFrame.Angles(0, -math.rad(90 * turn), 0)
end

-- The corner (in half-grid steps) for an amenity whose middle is nearest this point.
function Amenities.CornerNear(kind: Kind, turn: number, x: number, z: number): (number, number)
	local w, d = Amenities.Footprint(kind, turn)
	return math.floor((x - w * CELL / 2) / Amenities.Grid + 0.5), math.floor((z - d * CELL / 2) / Amenities.Grid + 0.5)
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
