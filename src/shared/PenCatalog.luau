--!strict
-- Every enclosure the player can build, as a list of model pieces.
-- To add a new enclosure: import its pieces into ReplicatedStorage > Assets > Pens, add an
-- entry below, and put its Id in StarterChoices (or a later zone's list).
--
-- Offset is from the centre of the plot at ground level, in studs (+X east, -Z towards the
-- back of the zoo). Turn is quarter turns. Solid pieces are walked around by the animals.

export type Piece = { Name: string, Offset: Vector3, Turn: number, Solid: boolean? }
export type Pen = {
	Id: string,
	Name: string,
	Blurb: string,
	Zone: string, -- AnimalCatalog zone whose gacha this enclosure uses
	ZoneName: string,
	Cost: number,
	Pieces: { Piece },
}

local FENCE: Piece = { Name = "GardenFence", Offset = Vector3.new(0, 3.594, 0.156), Turn = 0 }
local CARROTS: { Piece } = {
	{ Name = "Carrot", Offset = Vector3.new(-1.719, 0.625, -0.156), Turn = 0 },
	{ Name = "Carrot", Offset = Vector3.new(0.156, 0.625, -2.031), Turn = 0 },
	{ Name = "Carrot", Offset = Vector3.new(-2.969, 0.625, -3.281), Turn = 0 },
}

local PenCatalog = {}

PenCatalog.Pens = {
	{
		Id = "GardenMeadow_Simple",
		Name = "Garden Meadow",
		Blurb = "A white picket fence and a carrot patch.",
		Zone = "01_Garden",
		ZoneName = "Garden",
		Cost = 10,
		Pieces = { FENCE, CARROTS[1], CARROTS[2], CARROTS[3] },
	},
	{
		Id = "GardenMeadow_Cosy",
		Name = "Cosy Garden Meadow",
		Blurb = "Adds a hutch and grassy steps to climb.",
		Zone = "01_Garden",
		ZoneName = "Garden",
		Cost = 30,
		Pieces = {
			FENCE,
			{ Name = "Hutch", Offset = Vector3.new(5.625, 3.281, -5.938), Turn = 0, Solid = true },
			{ Name = "GrassStep_1", Offset = Vector3.new(-8.438, 2.969, -7.5), Turn = 0, Solid = true },
			{ Name = "GrassStep_2", Offset = Vector3.new(-3.438, 2.969, -7.5), Turn = 0, Solid = true },
			{ Name = "GrassStep_1", Offset = Vector3.new(-8.438, 2.969, -2.5), Turn = 0, Solid = true },
			{ Name = "GrassStep_2", Offset = Vector3.new(-8.438, 7.969, -7.5), Turn = 0, Solid = true },
			CARROTS[1],
			CARROTS[2],
			CARROTS[3],
		},
	},
} :: { Pen }

-- The two enclosures every empty starter plot offers.
PenCatalog.StarterChoices = { "GardenMeadow_Simple", "GardenMeadow_Cosy" }

PenCatalog.ById = {} :: { [string]: Pen }
for _, pen in PenCatalog.Pens do
	PenCatalog.ById[pen.Id] = pen
end

return PenCatalog
