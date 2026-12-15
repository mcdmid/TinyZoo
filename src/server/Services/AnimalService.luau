--!strict
-- Puts animals into the enclosures and lets them wander: each one strolls to a random free
-- spot, pauses, and picks another. They stay inside the fence, walk around solid pieces
-- (hutch, grass steps...) and keep apart from each other so they never overlap.
-- PlotService tells this service where each enclosure is and which animals live in it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local AnimalService = {}

export type Box = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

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

type Pen = {
	Area: Box,
	Ground: number,
	Obstacles: { Box },
	Animals: { Animal },
	Folder: Folder,
}

local INSET = 1.2 -- keep this far inside the fence
local rng = Random.new()
local pens: { [number]: Pen } = {}
local root: Folder

local rarityById: { [string]: string } = {}
for _, entry in AnimalCatalog do
	rarityById[entry.Id] = entry.Rarity
end

local function inBox(p: Vector2, b: Box, pad: number): boolean
	return p.X > b.MinX - pad and p.X < b.MaxX + pad and p.Y > b.MinZ - pad and p.Y < b.MaxZ + pad
end

local function blocked(pen: Pen, p: Vector2, radius: number): boolean
	local a = pen.Area
	if p.X < a.MinX + radius or p.X > a.MaxX - radius or p.Y < a.MinZ + radius or p.Y > a.MaxZ - radius then
		return true
	end
	for _, b in pen.Obstacles do
		if inBox(p, b, radius) then
			return true
		end
	end
	return false
end

local function pathClear(pen: Pen, a: Vector2, b: Vector2, radius: number): boolean
	local steps = math.max(2, math.ceil((b - a).Magnitude / 0.75))
	for i = 1, steps do
		if blocked(pen, a:Lerp(b, i / steps), radius) then
			return false
		end
	end
	return true
end

local function tooClose(pen: Pen, me: Animal?, p: Vector2, radius: number): boolean
	for _, other in pen.Animals do
		if other ~= me then
			local gap = radius + other.Radius + 0.6
			if (other.Pos - p).Magnitude < gap or (other.Target - p).Magnitude < gap then
				return true
			end
		end
	end
	return false
end

local function randomSpot(pen: Pen, me: Animal?, from: Vector2?, radius: number): Vector2?
	local a = pen.Area
	for _ = 1, 40 do
		local p = Vector2.new(rng:NextNumber(a.MinX, a.MaxX), rng:NextNumber(a.MinZ, a.MaxZ))
		if
			not blocked(pen, p, radius)
			and not tooClose(pen, me, p, radius)
			and (from == nil or pathClear(pen, from :: Vector2, p, radius))
		then
			return p
		end
	end
	return nil
end

local function place(pen: Pen, a: Animal, hop: number)
	a.Part.CFrame = CFrame.new(a.Pos.X, pen.Ground + a.HalfHeight + hop, a.Pos.Y)
		* CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0)
end

local function stepAnimal(pen: Pen, a: Animal, dt: number)
	local cfg = Config.Animals
	if a.Wait > 0 then
		a.Wait -= dt
		place(pen, a, 0)
		if a.Wait <= 0 then
			a.Target = randomSpot(pen, a, a.Pos, a.Radius) or a.Pos
		end
		return
	end

	local toTarget = a.Target - a.Pos
	local dist = toTarget.Magnitude
	if dist < 0.1 then
		a.Wait = rng:NextNumber(cfg.PauseMin, cfg.PauseMax)
		return
	end
	local dir = toTarget.Unit
	local nextPos = a.Pos + dir * math.min(dist, cfg.WalkSpeed * dt)

	-- Stop (and later pick somewhere else) rather than walk into another animal.
	for _, other in pen.Animals do
		if other ~= a and (other.Pos - nextPos).Magnitude < a.Radius + other.Radius then
			a.Target = a.Pos
			a.Wait = rng:NextNumber(0.5, 1.5)
			return
		end
	end

	a.Pos = nextPos
	local wantYaw = math.atan2(dir.X, dir.Y) -- heading; Config.ModelFacingYaw is added when placing
	local diff = (wantYaw - a.Yaw + math.pi) % (2 * math.pi) - math.pi
	a.Yaw += diff * math.min(1, dt * 8)
	a.Phase += dt * cfg.WalkSpeed * 2.2
	place(pen, a, math.abs(math.sin(a.Phase)) * cfg.HopHeight)
end

local function step(dt: number)
	for _, pen in pens do
		for _, a in pen.Animals do
			stepAnimal(pen, a, dt)
		end
	end
end

-- Public API -----------------------------------------------------------------

-- Animals in every enclosure, for visitors to look at.
function AnimalService.GetAnimals(): { { Id: string, Rarity: string, Position: Vector3 } }
	local list = {}
	for _, pen in pens do
		for _, a in pen.Animals do
			table.insert(list, { Id = a.Id, Rarity = a.Rarity, Position = a.Part.Position })
		end
	end
	return list
end

-- Makes (or replaces) the walkable area for a plot's enclosure. centre is at ground level.
function AnimalService.SetPen(plot: number, centre: Vector3, size: number, obstacles: { Box })
	AnimalService.ClearPen(plot)
	local half = size / 2
	local folder = Instance.new("Folder")
	folder.Name = "Plot" .. plot .. "Animals"
	folder.Parent = root
	pens[plot] = {
		Area = {
			MinX = centre.X - half + INSET,
			MaxX = centre.X + half - INSET,
			MinZ = centre.Z - half + INSET,
			MaxZ = centre.Z + half - INSET,
		},
		Ground = centre.Y,
		Obstacles = obstacles,
		Animals = {},
		Folder = folder,
	}
end

-- Changes what the animals in a plot walk round (after decor is placed or picked up). Any
-- animal now standing inside something hops to a free spot.
function AnimalService.SetObstacles(plot: number, obstacles: { Box })
	local pen = pens[plot]
	if not pen then
		return
	end
	pen.Obstacles = obstacles
	for _, a in pen.Animals do
		if blocked(pen, a.Pos, a.Radius) then
			local spot = randomSpot(pen, a, nil, a.Radius)
			if spot then
				a.Pos, a.Target = spot, spot
				a.Wait = rng:NextNumber(0.5, 1.5)
				place(pen, a, 0)
			end
		elseif not pathClear(pen, a.Pos, a.Target, a.Radius) then
			a.Target = a.Pos
		end
	end
end

-- Removes a plot's enclosure area and every animal in it.
function AnimalService.ClearPen(plot: number)
	local pen = pens[plot]
	if pen then
		pen.Folder:Destroy()
		pens[plot] = nil
	end
end

-- The animals in one plot's enclosure right now, for visitors watching it.
function AnimalService.GetPenAnimals(plot: number): { { Id: string, Rarity: string } }
	local list = {}
	local pen = pens[plot]
	if pen then
		for _, a in pen.Animals do
			table.insert(list, { Id = a.Id, Rarity = a.Rarity })
		end
	end
	return list
end

function AnimalService.Count(plot: number): number
	local pen = pens[plot]
	return if pen then #pen.Animals else 0
end

-- Takes one animal of this species out of a plot's enclosure (set free into the wild).
function AnimalService.RemoveAnimal(plot: number, id: string): boolean
	local pen = pens[plot]
	if not pen then
		return false
	end
	for i, a in pen.Animals do
		if a.Id == id then
			a.Part:Destroy()
			table.remove(pen.Animals, i)
			return true
		end
	end
	return false
end

-- Puts one animal into a plot's enclosure. With pop, players see it bounce in.
function AnimalService.AddAnimal(plot: number, id: string, pop: boolean?): boolean
	local pen = pens[plot]
	if not pen or #pen.Animals >= Config.MaxAnimalsPerPen then
		return false
	end
	local template = AssetLibrary.Get(id)
	if not template then
		warn("[AnimalService] Model missing for " .. id)
		return false
	end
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
		Wait = rng:NextNumber(1, 2.5),
		Phase = 0,
	}
	-- Somewhere free if possible; otherwise the middle (it will find room as others move).
	local spot = randomSpot(pen, nil, nil, radius)
	if not spot then
		local area = pen.Area
		spot = Vector2.new((area.MinX + area.MaxX) / 2, (area.MinZ + area.MaxZ) / 2)
	end
	a.Pos, a.Target = spot :: Vector2, spot :: Vector2
	table.insert(pen.Animals, a)
	place(pen, a, 0)
	if pop then
		part:SetAttribute("PopAt", Workspace:GetServerTimeNow())
	end
	part.Parent = pen.Folder
	return true
end

function AnimalService.Start()
	root = Instance.new("Folder")
	root.Name = "ZooAnimals"
	root.Parent = Workspace
	RunService.Heartbeat:Connect(step)
end

return AnimalService
