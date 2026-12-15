--!strict
-- The four enclosure plots on the starter map (5 x 5 blocks each), numbered 1-4.
-- Plot 1 is the one beside the visitor path, so it's the one visitors look into first.

local ZooPlots = {}

ZooPlots.Size = 25 -- studs along each side (5 blocks of 5 studs)
ZooPlots.GroundHeight = 5

-- Centre of each plot at ground level.
ZooPlots.Centres = {
	Vector3.new(-22.5, 5, -12.5),
	Vector3.new(22.5, 5, -12.5),
	Vector3.new(-22.5, 5, -47.5),
	Vector3.new(22.5, 5, -47.5),
}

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

-- Which plot (1-4) a map position is on, or nil if it isn't on one.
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
