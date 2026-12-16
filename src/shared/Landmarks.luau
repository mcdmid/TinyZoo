--!strict
-- Places on the starter map that the intro, the guidance trail and the visitors use.

local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local ZooAreas = require(script.Parent:WaitForChild("ZooAreas"))
local ZooPlots = require(script.Parent:WaitForChild("ZooPlots"))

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
-- Cam (16 Dec): the ticket office stands IN the zoo's gateway, with a turnstile either side
-- of it, so the only way in is through the turnstiles. The gateway is the gap in the hedge
-- between the arch's brick pillars (x -10..10, hedge row z 25..30). The booth (10 x 7 studs)
-- sits just inside it with its window flush with the hedge, facing the car park, so its roof
-- sign stays clear of the arch's sign beam; the turnstiles fill the gaps to the pillars.
Landmarks.TicketOffice = Vector3.new(0, Landmarks.TicketOffice.Y, 21.55)
Landmarks.Turnstiles = {
	Vector3.new(-7.5, 6.719, 25.6), -- in
	Vector3.new(7.5, 6.719, 25.6), -- out
}
-- Visitors' walk in: car park -> the ticket window (pay) -> through the left turnstile.
Landmarks.VisitorIn = {
	Vector3.new(-3.125, ground, 52.188),
	Vector3.new(-3.125, ground, 36.25),
	Vector3.new(0, ground, 29), -- at the window
}
Landmarks.ThroughGate = {
	Vector3.new(-7.5, ground, 29.5),
	Vector3.new(-7.5, ground, 22),
}
-- Visitors pay at the window here (the last point of their walk in).
Landmarks.TicketWindow = Landmarks.VisitorIn[#Landmarks.VisitorIn]

-- The airplane (Zoo Island travel) parks in the car park's right-hand corner, nose to the
-- zoo. Cars that would sit under its wings aren't parked (AirplaneClear).
Landmarks.Airplane = CFrame.new(31, ground, 50)
Landmarks.AirplaneClear = { MinX = 21, MaxX = 41, MinZ = 40.5, MaxZ = 66 }

-- The middle of a plot's edge on the visitors' path side, at ground level.
function Landmarks.PlotEdge(plot: number): Vector3
	local centre, turn = ZooPlots.Centres[plot] or ZooAreas.Plots[1].Centre, ZooPlots.Turns[plot] or 0
	return centre + ZooAreas.PathDirection(turn) * (ZooAreas.PlotSize / 2)
end

-- A spot on the path just outside a plot, for the guidance trail to lead to.
function Landmarks.PlotFront(plot: number): Vector3
	return Landmarks.PlotEdge(plot) + ZooAreas.PathDirection(ZooPlots.Turns[plot] or 0) * 3
end

return Landmarks
