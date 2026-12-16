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
--
-- Only the starter area's plots (1-4) are fixed. Past the starter area the player places
-- enclosures wherever they like (ZooLand, Cam 16 Dec round 4); those get numbers from 5 up
-- and are added here by Sync (the server from the save, the client from Workspace.ZooPlots'
-- "Placed" attribute). Iterate with `for plot in ZooPlots.Centres` (the numbers have gaps).
ZooPlots.Centres = {} :: { [number]: Vector3 }
ZooPlots.Turns = {} :: { [number]: number }
ZooPlots.Area = {} :: { [number]: string }
ZooPlots.FixedCount = 4
for i = 1, ZooPlots.FixedCount do
	local plot = ZooAreas.Plots[i]
	ZooPlots.Centres[i] = plot.Centre
	ZooPlots.Turns[i] = plot.Turn
	ZooPlots.Area[i] = "Starter"
end

-- Replaces the placed enclosures with this set: plot number -> { X, Z, T } (ZooLand.PlotAt).
function ZooPlots.Sync(placed: { [number]: { X: number, Z: number, T: number } })
	for n in table.clone(ZooPlots.Centres) do
		if n > ZooPlots.FixedCount then
			ZooPlots.Centres[n] = nil
			ZooPlots.Turns[n] = nil
			ZooPlots.Area[n] = nil
		end
	end
	for n, at in placed do
		if n > ZooPlots.FixedCount then
			local centre = Vector3.new((at.X + 2.5) * 5, ZooPlots.GroundHeight, (at.Z + 2.5) * 5)
			ZooPlots.Centres[n] = centre
			ZooPlots.Turns[n] = at.T
			local areaId = "Starter"
			for _, area in ZooAreas.List do
				if ZooAreas.InRect(area.Bounds, centre.X, centre.Z) then
					areaId = area.Id
				end
			end
			ZooPlots.Area[n] = areaId
		end
	end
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
