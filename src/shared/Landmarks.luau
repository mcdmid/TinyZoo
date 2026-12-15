--!strict
-- Places on the starter map that the intro, the guidance trail and the visitors use.

local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))

local Landmarks = {}

local ground = MapLayout.GroundHeight

-- The zookeeper stands in the car park, a few steps in front of where players spawn, facing them.
Landmarks.KeeperPosition = Vector3.new(-6, ground, MapLayout.Spawn.Z - 9)
Landmarks.KeeperLooksAt = Vector3.new(MapLayout.Spawn.X, ground, MapLayout.Spawn.Z)
-- Where the trail leads to talk to her: just in front of her.
Landmarks.KeeperFront = Landmarks.KeeperPosition + (Landmarks.KeeperLooksAt - Landmarks.KeeperPosition).Unit * 4

-- The ticket office (the map's TicketBooth piece). Built only once the player buys it.
Landmarks.TicketOffice = Vector3.new(0, 11.406, 12.969)
Landmarks.TicketOfficeTurn = 0
for _, item in MapLayout.Items do
	if item.Name == "TicketBooth" then
		Landmarks.TicketOffice = item.Position
		Landmarks.TicketOfficeTurn = item.Turn
		break
	end
end
-- Visitors pay at the window here (the last point of their walk in).
Landmarks.TicketWindow = MapLayout.VisitorIn[#MapLayout.VisitorIn]

-- The middle of a plot's edge on the visitors' path side, at ground level.
function Landmarks.PlotEdge(plot: number): Vector3
	local info = ZooAreas.Plots[plot]
	return info.Centre + ZooAreas.PathDirection(info.Turn) * (ZooAreas.PlotSize / 2)
end

-- A spot on the path just outside a plot, for the guidance trail to lead to.
function Landmarks.PlotFront(plot: number): Vector3
	local info = ZooAreas.Plots[plot]
	return Landmarks.PlotEdge(plot) + ZooAreas.PathDirection(info.Turn) * 3
end

return Landmarks
