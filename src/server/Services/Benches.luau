--!strict
-- Benches you can sit on (Cam, 18 Dec): every bench-like decoration in the zoo gets a seat or
-- two (Config.Benches says where). Players sit with a "Sit" prompt; visitors now and then
-- wander over for a rest (VisitorService). One person per seat: a seat someone is sitting on,
-- or that a visitor is walking to, can't be taken.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ZooLand = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ZooLand"))

local Benches = {}

export type SeatSpot = {
	Seat: Seat,
	Pos: Vector3, -- where a visitor sits (on the seat)
	Face: Vector3, -- the way they face, flat
	Stand: Vector3, -- on the ground in front of the seat
	Slide: { Vector3 }?, -- a slide: the ride down, top first (nobody sits, they whoosh)
}

-- What the prompt says on decor that moves (client Playthings does the moving).
local ACTION: { [string]: string } = { Swing = "Swing", Seesaw = "Ride", Rock = "Ride" }

local seats: { SeatSpot } = {}

local function busy(seat: Seat): boolean
	-- A visitor's claim runs out on its own, in case they never arrive.
	local taken = seat:GetAttribute("Taken")
	return seat.Occupant ~= nil or (type(taken) == "number" and os.clock() - taken < 90)
end

local function refresh(seat: Seat)
	local prompt = seat:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = not busy(seat)
	end
end

-- A slide: one spot at the ladder that nobody sits on. Its prompt starts the ride (the player's
-- own client moves them, see Playthings), and visitors take turns on it like a bench.
local function addSlide(model: Model, path: { Vector3 }, part: BasePart)
	local ground = part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)
	local world: { Vector3 } = {}
	for i, p in path do
		world[i] = ground:PointToWorldSpace(p)
		model:SetAttribute("Slide" .. i, world[i])
	end
	local out = world[1] - world[2]
	out = Vector3.new(out.X, 0, out.Z).Unit
	local seat = Instance.new("Seat")
	seat.Name = "SlideSpot"
	seat.Disabled = true
	seat.Size = Vector3.new(1, 0.2, 1)
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = false
	seat.CanQuery = false
	seat.CFrame = CFrame.new(world[1] + out + Vector3.new(0, 1.5, 0))
	seat.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Slide"
	prompt.ActionText = "Slide"
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = seat
	table.insert(seats, {
		Seat = seat :: Seat,
		Pos = world[2],
		Face = -out,
		Stand = Vector3.new(world[1].X, ground.Position.Y, world[1].Z) + out * 2,
		Slide = world :: { Vector3 }?,
	})
end

-- Seats for one decoration (a single part, from ZooBuildService). Nothing for non-benches.
function Benches.Add(model: Model, id: string, part: BasePart)
	local spec = (Config.Benches :: any)[id] :: { ZooLand.DecorSeat }?
	local info = ZooLand.DecorById[id]
	if not spec and info then
		spec = info.Seats -- the newer pieces bring their own seats (DecorSet)
	end
	if info and info.Slide then
		addSlide(model, info.Slide, part)
	end
	if not spec and id == "Bench" then
		-- The plain park bench: two seats along its long side, about halfway up.
		local long = part.Size.X >= part.Size.Z
		local l = if long then part.Size.X else part.Size.Z
		local y = part.Size.Y * 0.45
		spec = {}
		for _, s in { -1, 1 } do
			table.insert(spec :: any, if long then { X = s * l / 4, Z = 0, Y = y, FX = 0, FZ = -1 } else { X = 0, Z = s * l / 4, Y = y, FX = -1, FZ = 0 })
		end
	end
	if not spec then
		return
	end
	local cf = part.CFrame
	local bottom = cf.Position.Y - part.Size.Y / 2
	for i, s in spec do
		local local3 = Vector3.new(s.X, 0, s.Z)
		local world = cf:PointToWorldSpace(local3)
		local face = cf:VectorToWorldSpace(Vector3.new(s.FX, 0, s.FZ))
		face = Vector3.new(face.X, 0, face.Z)
		face = if face.Magnitude > 0.01 then face.Unit else Vector3.new(0, 0, -1)
		local at = Vector3.new(world.X, bottom + s.Y, world.Z)
		local seat = Instance.new("Seat")
		seat.Name = "Seat" .. i
		seat.Size = Vector3.new(1.6, 0.2, 1.6)
		seat.Transparency = 1
		seat.Anchored = true
		seat.CanCollide = false
		seat.CanTouch = false -- only the prompt sits you down, never walking into it
		seat.CFrame = CFrame.lookAt(at - Vector3.new(0, 0.1, 0), at - Vector3.new(0, 0.1, 0) + face)
		if s.Move then
			seat:SetAttribute("Moves", true)
		end
		seat.Parent = model
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = if s.Move and info and info.Move then ACTION[info.Move.Kind] or "Sit" else "Sit"
		prompt.ObjectText = ""
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.Parent = seat
		prompt.Triggered:Connect(function(player: Player)
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and not busy(seat) and not humanoid.Sit then
				seat:Sit(humanoid)
			end
		end)
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			refresh(seat)
		end)
		seat:GetAttributeChangedSignal("Taken"):Connect(function()
			refresh(seat)
		end)
		-- See-saw riders face the middle, so they get on from the side.
		local off = if info and info.Move and info.Move.Kind == "Seesaw" then Vector3.new(-face.Z, 0, face.X) else face
		table.insert(seats, {
			Seat = seat,
			Pos = at,
			Face = face,
			Stand = Vector3.new(world.X, bottom, world.Z) + off * (Config.Visitors.SitStandOff or 2),
		})
	end
end

-- Forget seats whose bench has gone (the decor is rebuilt whenever it changes).
local function prune()
	for i = #seats, 1, -1 do
		if not seats[i].Seat.Parent then
			table.remove(seats, i)
		end
	end
end

-- A free seat near a point (within radius studs), taken for the caller. Nil if none.
function Benches.Take(near: Vector3, radius: number, rng: Random): SeatSpot?
	prune()
	local options = {}
	for _, spot in seats do
		local flat = Vector3.new(spot.Stand.X - near.X, 0, spot.Stand.Z - near.Z)
		if flat.Magnitude <= radius and not busy(spot.Seat) then
			table.insert(options, spot)
		end
	end
	if #options == 0 then
		return nil
	end
	local spot = options[rng:NextInteger(1, #options)]
	spot.Seat:SetAttribute("Taken", os.clock())
	return spot
end

function Benches.Release(spot: SeatSpot)
	if spot.Seat.Parent then
		spot.Seat:SetAttribute("Taken", nil)
	end
end

-- A visitor is on a moving seat: clients carry their part along (nil when they get off).
function Benches.Sitter(spot: SeatSpot, part: BasePart?)
	local old = spot.Seat:FindFirstChild("Sitter")
	if old then
		old:Destroy()
	end
	if part and spot.Seat.Parent and spot.Seat:GetAttribute("Moves") then
		local value = Instance.new("ObjectValue")
		value.Name = "Sitter"
		value.Value = part
		value:SetAttribute("Rest", part.CFrame)
		value.Parent = spot.Seat
	end
end

-- Still there, and nobody (a player) sat down in the meantime?
function Benches.Ok(spot: SeatSpot): boolean
	return spot.Seat.Parent ~= nil and spot.Seat.Occupant == nil
end

return Benches
