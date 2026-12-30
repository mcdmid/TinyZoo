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

-- Combined enclosures (30 Dec): two matching ones side by side, joined into one. Each half keeps
-- its own plot number, floor and decor grid. The LEAD half has the sign, the animals and the
-- gacha; the second half is only more room. Both tables are filled by Sync.
ZooPlots.Second = {} :: { [number]: number } -- lead -> its second half
ZooPlots.Lead = {} :: { [number]: number } -- second half -> its lead

-- Replaces the placed enclosures with this set: plot number -> { X, Z, T, L } (ZooLand.PlotAt).
function ZooPlots.Sync(placed: { [number]: { X: number, Z: number, T: number, L: number? } })
	table.clear(ZooPlots.Second)
	table.clear(ZooPlots.Lead)
	for n, at in placed do
		if at.L and placed[at.L] then
			ZooPlots.Lead[n] = at.L
			ZooPlots.Second[at.L] = n
		end
	end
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

-- The plot that has the sign and animals: itself, unless it's the second half of a combined one.
function ZooPlots.LeadOf(plot: number): number
	return ZooPlots.Lead[plot] or plot
end

-- The other half of a combined enclosure, if this is one.
function ZooPlots.OtherHalf(plot: number): number?
	return ZooPlots.Second[plot] or ZooPlots.Lead[plot]
end

-- Both halves of the enclosure this plot is in (just itself when it isn't combined).
function ZooPlots.Halves(plot: number): { number }
	local other = ZooPlots.OtherHalf(plot)
	return if other then { plot, other } else { plot }
end

-- The middle of the whole enclosure at ground level, and its size (X and Z) in studs.
function ZooPlots.Whole(plot: number): (Vector3, Vector3)
	local centre = ZooPlots.Centres[plot]
	local size = Vector3.new(ZooPlots.Size, 0, ZooPlots.Size)
	local other = ZooPlots.OtherHalf(plot)
	local otherCentre = if other then ZooPlots.Centres[other] else nil
	if not otherCentre then
		return centre, size
	end
	local apart = otherCentre - centre
	return centre + apart / 2, size + Vector3.new(math.abs(apart.X), 0, math.abs(apart.Z))
end

-- Which side of this half is open to the other (0 = +X, 1 = -Z, 2 = -X, 3 = +Z), if it's combined.
function ZooPlots.OpenSide(plot: number): number?
	local other = ZooPlots.OtherHalf(plot)
	local a, b = ZooPlots.Centres[plot], if other then ZooPlots.Centres[other] else nil
	if not a or not b then
		return nil
	end
	if math.abs(b.X - a.X) > math.abs(b.Z - a.Z) then
		return if b.X > a.X then 0 else 2
	end
	return if b.Z < a.Z then 1 else 3
end

-- The half of this enclosure nearest a point.
function ZooPlots.HalfNear(plot: number, p: Vector3): number
	local best, bestAway = plot, math.huge
	for _, n in ZooPlots.Halves(plot) do
		local c = ZooPlots.Centres[n]
		if c then
			local away = (c.X - p.X) ^ 2 + (c.Z - p.Z) ^ 2
			if away < bestAway then
				best, bestAway = n, away
			end
		end
	end
	return best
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
