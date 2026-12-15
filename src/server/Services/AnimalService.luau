--!strict
-- Puts the Garden pen's animals in and lets them wander: each one strolls to a random
-- free spot, pauses, and picks another. They stay inside the fence, walk around the
-- hutch and grass steps, and keep apart from each other so they never overlap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))

local AnimalService = {}

type Box = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

type Animal = {
	Id: string,
	Rarity: string,
	Part: BasePart,
	Radius: number,
	HalfHeight: number,
	Pos: Vector2, -- X, Z
	Target: Vector2,
	Yaw: number,
	Wait: number,
	Phase: number,
}

local INSET = 1.2 -- keep this far inside the fence
local rng = Random.new()
local animals: { Animal } = {}
local pen: Box
local obstacles: { Box } = {}

local rarityById: { [string]: string } = {}
for _, entry in AnimalCatalog do
	rarityById[entry.Id] = entry.Rarity
end

local function inBox(p: Vector2, b: Box, pad: number): boolean
	return p.X > b.MinX - pad and p.X < b.MaxX + pad and p.Y > b.MinZ - pad and p.Y < b.MaxZ + pad
end

local function blocked(p: Vector2, radius: number): boolean
	if p.X < pen.MinX + radius or p.X > pen.MaxX - radius or p.Y < pen.MinZ + radius or p.Y > pen.MaxZ - radius then
		return true
	end
	for _, b in obstacles do
		if inBox(p, b, radius) then
			return true
		end
	end
	return false
end

local function pathClear(a: Vector2, b: Vector2, radius: number): boolean
	local steps = math.max(2, math.ceil((b - a).Magnitude / 0.75))
	for i = 1, steps do
		if blocked(a:Lerp(b, i / steps), radius) then
			return false
		end
	end
	return true
end

local function tooClose(me: Animal?, p: Vector2, radius: number): boolean
	for _, other in animals do
		if other ~= me then
			local gap = radius + other.Radius + 0.6
			if (other.Pos - p).Magnitude < gap or (other.Target - p).Magnitude < gap then
				return true
			end
		end
	end
	return false
end

local function randomSpot(me: Animal?, from: Vector2?, radius: number): Vector2?
	for _ = 1, 30 do
		local p = Vector2.new(rng:NextNumber(pen.MinX, pen.MaxX), rng:NextNumber(pen.MinZ, pen.MaxZ))
		if not blocked(p, radius) and not tooClose(me, p, radius) and (from == nil or pathClear(from, p, radius)) then
			return p
		end
	end
	return nil
end

local function place(a: Animal, hop: number)
	local ground = MapLayout.GroundHeight
	a.Part.CFrame = CFrame.new(a.Pos.X, ground + a.HalfHeight + hop, a.Pos.Y) * CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0)
end

-- Pen kit pieces animals walk round: fences, gates, climbing blocks and big props standing on
-- the floor. Floor, water and small decor (flowers, shells...) can be walked over.
local WALK_OVER = { Floor = true, Water = true, Decor = true }

local function designObstacles(design: Model)
	local ground = MapLayout.GroundHeight
	for _, piece in design:GetChildren() do
		local kind = piece:GetAttribute("Kind")
		if not piece:IsA("Model") or kind == nil or WALK_OVER[kind] then
			continue
		end
		for _, part in piece:GetChildren() do
			if part:IsA("BasePart") and part.Name ~= "Cell" then
				local cf, size = part.CFrame, part.Size
				local half = Vector3.new(
					math.abs(cf.RightVector.X) * size.X + math.abs(cf.UpVector.X) * size.Y + math.abs(cf.LookVector.X) * size.Z,
					math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z,
					math.abs(cf.RightVector.Z) * size.X + math.abs(cf.UpVector.Z) * size.Y + math.abs(cf.LookVector.Z) * size.Z
				) / 2
				local p = cf.Position
				-- only things an animal would bump into (not clouds or treetops overhead)
				if p.Y - half.Y < ground + 2 and p.Y + half.Y > ground + 0.2 then
					table.insert(obstacles, { MinX = p.X - half.X, MaxX = p.X + half.X, MinZ = p.Z - half.Z, MaxZ = p.Z + half.Z })
				end
			end
		end
	end
end

local function buildObstacles()
	local design = MapBuilder.GetPlotDesign(1)
	if design then
		designObstacles(design)
		return
	end
	-- The hutch and grass steps inside the pen, from the map layout and the piece sizes.
	for _, item in MapLayout.Items do
		local p = item.Position
		local inside = p.X > pen.MinX and p.X < pen.MaxX and p.Z > pen.MinZ and p.Z < pen.MaxZ
		if inside and (item.Name == "Hutch" or string.sub(item.Name, 1, 9) == "GrassStep") then
			local template = AssetLibrary.Get(item.Name)
			if template then
				local size = template.Size
				local hx, hz = size.X / 2, size.Z / 2
				if item.Turn % 2 == 1 then
					hx, hz = hz, hx
				end
				table.insert(obstacles, { MinX = p.X - hx, MaxX = p.X + hx, MinZ = p.Z - hz, MaxZ = p.Z + hz })
			end
		end
	end
end

local function step(dt: number)
	local cfg = Config.Animals
	for _, a in animals do
		if a.Wait > 0 then
			a.Wait -= dt
			place(a, 0)
			if a.Wait <= 0 then
				a.Target = randomSpot(a, a.Pos, a.Radius) or a.Pos
			end
			continue
		end

		local toTarget = a.Target - a.Pos
		local dist = toTarget.Magnitude
		if dist < 0.1 then
			a.Wait = rng:NextNumber(cfg.PauseMin, cfg.PauseMax)
			continue
		end
		local dir = toTarget.Unit
		local nextPos = a.Pos + dir * math.min(dist, cfg.WalkSpeed * dt)

		-- Stop (and later pick somewhere else) rather than walk into another animal.
		local bump = false
		for _, other in animals do
			if other ~= a and (other.Pos - nextPos).Magnitude < a.Radius + other.Radius then
				bump = true
				break
			end
		end
		if bump then
			a.Target = a.Pos
			a.Wait = rng:NextNumber(0.5, 1.5)
			continue
		end

		a.Pos = nextPos
		local wantYaw = math.atan2(dir.X, dir.Y) -- heading; Config.ModelFacingYaw is added when placing
		local diff = (wantYaw - a.Yaw + math.pi) % (2 * math.pi) - math.pi
		a.Yaw += diff * math.min(1, dt * 8)
		a.Phase += dt * cfg.WalkSpeed * 2.2
		place(a, math.abs(math.sin(a.Phase)) * cfg.HopHeight)
	end
end

-- Animals in the pen, for visitors to look at.
function AnimalService.GetAnimals(): { { Id: string, Rarity: string, Position: Vector3 } }
	local list = {}
	for _, a in animals do
		table.insert(list, { Id = a.Id, Rarity = a.Rarity, Position = a.Part.Position })
	end
	return list
end

function AnimalService.Start()
	local p = MapLayout.GardenPen
	pen = { MinX = p.Min.X + INSET, MaxX = p.Max.X - INSET, MinZ = p.Min.Z + INSET, MaxZ = p.Max.Z - INSET }
	buildObstacles()

	local folder = Instance.new("Folder")
	folder.Name = "GardenPenAnimals"
	folder.Parent = Workspace

	for i, id in Config.GardenPenAnimals do
		if i > Config.MaxAnimalsPerPen then
			break
		end
		local template = AssetLibrary.Get(id)
		if template then
			local part = template:Clone()
			part.Anchored = true
			part.CanCollide = false
			local size = part.Size
			local radius = math.max(size.X, size.Z) / 2 * 0.85
			local a: Animal = {
				Id = id,
				Rarity = rarityById[id] or "Common",
				Part = part,
				Radius = radius,
				HalfHeight = size.Y / 2,
				Pos = Vector2.zero,
				Target = Vector2.zero,
				Yaw = rng:NextNumber(0, 2 * math.pi),
				Wait = rng:NextNumber(0, 2),
				Phase = 0,
			}
			local spot = randomSpot(nil, nil, radius)
			if spot then
				a.Pos, a.Target = spot, spot
				table.insert(animals, a)
				place(a, 0)
				part.Parent = folder
			else
				warn("[AnimalService] No room in the pen for " .. id)
			end
		end
	end

	RunService.Heartbeat:Connect(step)
end

return AnimalService
