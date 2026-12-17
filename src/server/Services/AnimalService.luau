--!strict
-- Puts animals into the enclosures and lets them wander: each one strolls to a random free
-- spot, pauses, and picks another. They stay inside the fence, walk around solid pieces
-- (hutch, den...) and keep apart from each other so they never overlap.
-- Climb blocks are surfaces: animals hop up onto them (one block at a time, so stacks
-- need a step), wander on top and hop down. The fence area is a hard limit at every height.
-- PlotService tells this service where each enclosure is and which animals live in it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local AnimalService = {}

-- Bottom/Top are studs above the enclosure floor. Climb boxes can be stood on (at Top).
export type Box = {
	MinX: number,
	MaxX: number,
	MinZ: number,
	MaxZ: number,
	Bottom: number?,
	Top: number?,
	Climb: boolean?,
}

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
	Level: number, -- height of what it stands on, studs above the floor
	JumpFrom: number,
	JumpT: number, -- 0..1 while hopping between levels, 1 when settled
}

type Pen = {
	Area: Box,
	Ground: number,
	Obstacles: { Box },
	Climbs: { Box },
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

local function inArea(pen: Pen, p: Vector2, radius: number): boolean
	local a = pen.Area
	return p.X >= a.MinX + radius and p.X <= a.MaxX - radius and p.Y >= a.MinZ + radius and p.Y <= a.MaxZ - radius
end

-- Height of the ground at a point: the top of the highest climb block under it, or 0.
local function heightAt(pen: Pen, p: Vector2): number
	local h = 0
	for _, b in pen.Climbs do
		if inBox(p, b, 0) then
			h = math.max(h, b.Top or 0)
		end
	end
	return h
end

-- Is something solid in the way of an animal standing at this level?
local function solidAt(pen: Pen, p: Vector2, radius: number, level: number): boolean
	for _, b in pen.Obstacles do
		local bottom, top = b.Bottom or 0, b.Top or 2
		if bottom < level + 1.8 and top > level + 0.2 and inBox(p, b, radius) then
			return true
		end
	end
	return false
end

-- The level an animal would stand at here, or nil if it can't stand here (outside the fence,
-- in something solid, or hanging half off the edge of a block).
local function standLevel(pen: Pen, p: Vector2, radius: number): number?
	if not inArea(pen, p, radius) then
		return nil
	end
	local level = heightAt(pen, p)
	local r = radius * 0.8
	for _, off in { Vector2.new(r, r), Vector2.new(-r, r), Vector2.new(r, -r), Vector2.new(-r, -r) } do
		if math.abs(heightAt(pen, p + off) - level) > 0.3 then
			return nil
		end
	end
	if solidAt(pen, p, radius, level) then
		return nil
	end
	return level
end

local function blocked(pen: Pen, p: Vector2, radius: number): boolean
	return standLevel(pen, p, radius) == nil
end

-- Can an animal walk (and hop) in a straight line from a to b? Each hop is one block at most,
-- and it never brushes along the side of a block it isn't hopping onto.
local function pathClear(pen: Pen, a: Vector2, b: Vector2, radius: number): boolean
	local delta = b - a
	if delta.Magnitude < 0.05 then
		return true
	end
	local dir = delta.Unit
	local step = Config.Animals.ClimbStep
	local steps = math.max(2, math.ceil(delta.Magnitude / 0.75))
	local prev = heightAt(pen, a)
	for i = 1, steps do
		local p = a:Lerp(b, i / steps)
		if not inArea(pen, p, radius) then
			return false
		end
		local level = heightAt(pen, p)
		if math.abs(level - prev) > step then
			return false
		end
		if solidAt(pen, p, radius * 0.8, level) then
			return false
		end
		-- Higher blocks beside the path are walls unless it's about to hop onto them.
		local ahead = heightAt(pen, p + dir * radius)
		for _, c in pen.Climbs do
			local top = c.Top or 0
			if top > level + 0.3 and math.abs(top - ahead) > 0.3 and inBox(p, c, radius * 0.6) then
				return false
			end
		end
		prev = level
	end
	return standLevel(pen, b, radius) ~= nil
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
	local climbFirst = #pen.Climbs > 0 and rng:NextNumber() < Config.Animals.ClimbChance
	for i = 1, 40 do
		local p = Vector2.new(rng:NextNumber(a.MinX, a.MaxX), rng:NextNumber(a.MinZ, a.MaxZ))
		if climbFirst and i <= 20 then
			local c = pen.Climbs[rng:NextInteger(1, #pen.Climbs)]
			p = Vector2.new(rng:NextNumber(c.MinX, c.MaxX), rng:NextNumber(c.MinZ, c.MaxZ))
		end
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
	local y = a.Level
	if a.JumpT < 1 then
		local t = a.JumpT
		y = a.JumpFrom + (a.Level - a.JumpFrom) * t + math.sin(math.pi * t) * Config.Animals.JumpArc
		hop = 0
	end
	a.Part.CFrame = CFrame.new(a.Pos.X, pen.Ground + y + a.HalfHeight + hop, a.Pos.Y)
		* CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0)
end

-- Moves an animal straight to a spot (no hop), e.g. when it's added or its spot is built over.
local function setSpot(pen: Pen, a: Animal, spot: Vector2)
	a.Pos, a.Target = spot, spot
	a.Level = heightAt(pen, spot)
	a.JumpT = 1
end

local function advanceJump(a: Animal, dt: number)
	if a.JumpT < 1 then
		a.JumpT = math.min(1, a.JumpT + dt / Config.Animals.JumpTime)
	end
end

local function stepAnimal(pen: Pen, a: Animal, dt: number)
	local cfg = Config.Animals
	advanceJump(a, dt)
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
	local level = heightAt(pen, nextPos)
	if math.abs(level - a.Level) > 0.05 then
		-- Hop up onto (or down off) a block, starting from wherever it is mid-air.
		local from = a.Level
		if a.JumpT < 1 then
			from = a.JumpFrom + (a.Level - a.JumpFrom) * a.JumpT
		end
		a.JumpFrom, a.Level, a.JumpT = from, level, 0
	end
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
		Obstacles = {},
		Climbs = {},
		Animals = {},
		Folder = folder,
	}
	AnimalService.SetObstacles(plot, obstacles)
end

-- Changes what the animals in a plot walk round (after decor is placed or picked up). Any
-- animal now standing inside something hops to a free spot.
function AnimalService.SetObstacles(plot: number, obstacles: { Box })
	local pen = pens[plot]
	if not pen then
		return
	end
	local solid, climbs = {}, {}
	for _, b in obstacles do
		table.insert(if b.Climb then climbs else solid, b)
	end
	pen.Obstacles, pen.Climbs = solid, climbs
	for _, a in pen.Animals do
		local level = standLevel(pen, a.Pos, a.Radius)
		if level == nil then
			local spot = randomSpot(pen, a, nil, a.Radius)
			if spot then
				setSpot(pen, a, spot)
				a.Wait = rng:NextNumber(0.5, 1.5)
			end
		elseif math.abs(level - a.Level) > 0.05 then
			-- A block was built under it or picked up from under it: hop to the new level.
			a.JumpFrom, a.Level, a.JumpT = a.Level, level, 0
			a.Target = a.Pos
		elseif not pathClear(pen, a.Pos, a.Target, a.Radius) then
			a.Target = a.Pos
		end
		place(pen, a, 0)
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
		Level = 0,
		JumpFrom = 0,
		JumpT = 1,
	}
	-- Somewhere free if possible; otherwise the middle (it will find room as others move).
	local spot = randomSpot(pen, nil, nil, radius)
	if not spot then
		local area = pen.Area
		spot = Vector2.new((area.MinX + area.MaxX) / 2, (area.MinZ + area.MaxZ) / 2)
	end
	setSpot(pen, a, spot :: Vector2)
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
