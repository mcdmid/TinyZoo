--!strict
-- Every enclosure plot in the zoo (5 x 5 blocks each). Plots 1-4 are the starter map's;
-- the rest come with the land areas in ZooAreas. Plot 1 is the one beside the visitor path,
-- so it's the one visitors look into first.

local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))

local ZooPlots = {}

ZooPlots.Size = 25 -- studs along each side (5 blocks of 5 studs)
ZooPlots.GroundHeight = MapLayout.GroundHeight

-- Centre of each plot at ground level, and which way its enclosure turns: designs are made
-- with the visitors' path on the east (+X) side; Turns counts quarter turns from that
-- (0 = path on +X, 1 = -Z, 2 = -X, 3 = +Z).
ZooPlots.Centres = {} :: { Vector3 }
ZooPlots.Turns = {} :: { number }
ZooPlots.Area = ZooAreas.PlotArea
for i, plot in ZooAreas.Plots do
	ZooPlots.Centres[i] = plot.Centre
	ZooPlots.Turns[i] = plot.Turn
end

-- Pieces the map file still bakes onto the plots. MapBuilder leaves them out, because plots
-- now start empty and the player's enclosures are built by PlotService.
ZooPlots.BakedPenPieces = {
	GardenFence = true,
	Hutch = true,
	GrassStep_1 = true,
	GrassStep_2 = true,
	Carrot = true,
	PlotMarker_Plus = true,
} :: { [string]: boolean }

-- Which plot a map position is on, or nil if it isn't on one.
function ZooPlots.At(position: Vector3): number?
	local half = ZooPlots.Size / 2
	for i, c in ZooPlots.Centres do
		if math.abs(position.X - c.X) < half and math.abs(position.Z - c.Z) < half then
			return i
		end
	end
	return nil
end

return ZooPlots
