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
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local DenDoors = require(Shared:WaitForChild("DenDoors"))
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
	Step: number?, -- lookout platforms: animals may hop straight up this far onto it (its ladder)
}

-- A den on the enclosure floor: middle, the way its doorway faces, and half its width.
export type Den = { Centre: Vector2, Look: Vector2, Half: number, Door: DenDoors.Door? }
local DEFAULT_DOOR: DenDoors.Door = { W = 1.875, H = 2.188, Depth = 1.875, Side = 0, Front = 0 }

-- An animal's shape on the ground: a sausage as wide as its narrow side and as long as its long
-- side. Long animals (the dinosaurs) used to count as circles as wide as they are long, so a few
-- of them filled a whole enclosure and nobody could move.
type Body = {
	Wide: number, -- half the narrow side
	Spine: number, -- from the middle to the centre of either rounded end
	Sideways: boolean, -- wider than it is long (spread wings)
}

type DenState = { Den: Den, Busy: any? }

type Hide = {
	State: DenState,
	Phase: string, -- "in" (popping in), "hidden" (eyes peeping), "out" (popping out)
	T: number,
	From: Vector2, -- the spot outside the doorway
	Until: number,
	Blink: number,
	Eyes: Model?,
	Transparency: number,
}

type Animal = {
	Id: string,
	Rarity: string,
	Part: BasePart,
	Radius: number, -- reach of the long side: keeps any way it turns inside the fence
	Body: Body,
	Squashed: number, -- strolls in a row with nowhere to go
	Squeeze: boolean, -- on a stroll that may brush past others, to get unstuck
	HalfHeight: number,
	Pos: Vector2, -- X, Z
	Target: Vector2,
	Yaw: number,
	Wait: number,
	Phase: number,
	Level: number, -- height of what it stands on, studs above the floor
	JumpFrom: number,
	JumpT: number, -- 0..1 while hopping between levels, 1 when settled
	NextDen: number, -- os.clock() when it may hide in a den again
	DenGoal: DenState?, -- walking to this den's doorway
	Hide: Hide?,
	Swim: number?, -- sea animals in a water tank: studs above the floor they glide at (Config.Animals.Swim)
	Seed: number, -- offsets its bobbing, so swimmers don't all bob together
}

type Pen = {
	Area: Box,
	Ground: number,
	Obstacles: { Box },
	Climbs: { Box },
	Dens: { DenState },
	Animals: { Animal },
	Folder: Folder,
	Max: number, -- how many animals can live here (Config.MaxAnimalsPerPen, or twice that when combined)
	Water: boolean?, -- a water tank (the coral reef): sea animals swim in it
}

local INSET = 1.2 -- keep this far inside the fence
-- How much of an animal's real size counts for bumping into things. A little brushing past keeps
-- a busy enclosure moving; for the store video (Studio only) nothing may clip at all.
local FILMING = StoreVideo.On()
local BODY = if FILMING then 1.15 else 0.85 -- (corners stick out further when they turn)
local STAND_GAP = if FILMING then 1 else 0.6 -- studs between two animals standing about
local PASS_GAP = if FILMING then 0.5 else 0.1 -- and while one walks past
local BRUSH = if FILMING then 1 else 0.8 -- how much of that counts while walking past something solid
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

-- The biggest hop allowed onto or off what's under a point: one block, or a platform's deck.
local function stepAt(pen: Pen, p: Vector2): number
	local s = Config.Animals.ClimbStep
	for _, b in pen.Climbs do
		if b.Step and inBox(p, b, 0) then
			s = math.max(s, b.Step)
		end
	end
	return s
end

-- Is something solid in the way of an animal standing at this level?
local function solidAt(pen: Pen, p: Vector2, radius: number, level: number): boolean
	for _, b in pen.Obstacles do
		local bottom, top = b.Bottom or 0, b.Top or 2
		if bottom < level + 1.8 and top > level + 0.2 and inBox(p, b, radius) then
			return true
		end
	end
	if FILMING then -- keep clear of lookout platforms, instead of hopping up through the deck
		for _, b in pen.Climbs do
			if (b.Top or 0) > level + 0.3 and inBox(p, b, radius) then
				return true
			end
		end
	end
	return false
end

-- Which way the body's long side points for a heading.
local function spineOf(body: Body, yaw: number): Vector2
	if body.Sideways then
		return Vector2.new(math.cos(yaw), -math.sin(yaw)) * body.Spine
	end
	return Vector2.new(math.sin(yaw), math.cos(yaw)) * body.Spine
end

local function yawTo(a: Vector2, b: Vector2): number
	return math.atan2(b.X - a.X, b.Y - a.Y)
end

-- Is any part of the body in something solid?
local function bodySolid(pen: Pen, p: Vector2, body: Body, yaw: number, level: number, pad: number): boolean
	local spine = spineOf(body, yaw)
	return solidAt(pen, p, pad, level) or solidAt(pen, p + spine, pad, level) or solidAt(pen, p - spine, pad, level)
end

-- The level an animal would stand at here, facing this way, or nil if it can't stand here
-- (outside the fence, in something solid, or hanging half off the edge of a block).
local function standLevel(pen: Pen, p: Vector2, radius: number, body: Body, yaw: number): number?
	if not inArea(pen, p, radius) then
		return nil
	end
	local level = heightAt(pen, p)
	if FILMING and level > 0.3 and body.Wide + body.Spine > 2.5 then
		return nil -- too big for a platform: its posts and railings would cut through it
	end
	local r = body.Wide * 0.8
	local spine = spineOf(body, yaw)
	for _, q in { p, p + spine, p - spine } do
		for _, off in { Vector2.new(r, r), Vector2.new(-r, r), Vector2.new(r, -r), Vector2.new(-r, -r) } do
			if math.abs(heightAt(pen, q + off) - level) > 0.3 then
				return nil
			end
		end
	end
	if bodySolid(pen, p, body, yaw, level, body.Wide) then
		return nil
	end
	return level
end

-- Can an animal walk (and hop) in a straight line from a to b? Each hop is one block at most,
-- and it never brushes along the side of a block it isn't hopping onto or off.
-- squeeze = it's stuck: let it turn on the spot even if its nose or tail brushes something.
local function pathClear(
	pen: Pen,
	a: Vector2,
	b: Vector2,
	radius: number,
	body: Body,
	squeeze: boolean?
): boolean
	local delta = b - a
	if delta.Magnitude < 0.05 then
		return true
	end
	local dir = delta.Unit
	local yaw = yawTo(a, b)
	local steps = math.max(2, math.ceil(delta.Magnitude / 0.75))
	local prev = heightAt(pen, a)
	local prevP = a
	local left: { [Box]: boolean } = {} -- blocks it has stood on along the way
	for _, c in pen.Climbs do
		left[c] = inBox(a, c, 0)
	end
	for i = 1, steps do
		local p = a:Lerp(b, i / steps)
		if not inArea(pen, p, radius) then
			return false
		end
		local level = heightAt(pen, p)
		if math.abs(level - prev) > (if FILMING then 0.3 else math.max(stepAt(pen, p), stepAt(pen, prevP))) then
			return false
		end
		if squeeze and (p - a).Magnitude < body.Spine then
			if solidAt(pen, p, 0, level) then
				return false
			end
		elseif bodySolid(pen, p, body, yaw, level, body.Wide * BRUSH) then
			return false
		end
		-- Higher blocks beside the path are walls unless it's about to hop onto them, or has
		-- just hopped down off them.
		local ahead = heightAt(pen, p + dir * radius)
		for _, c in pen.Climbs do
			local top = c.Top or 0
			if inBox(p, c, 0) then
				left[c] = true
			elseif
				not left[c]
				and top > level + 0.3
				and math.abs(top - ahead) > 0.3
				and inBox(p, c, body.Wide * 0.7)
			then
				return false
			end
		end
		prev = level
		prevP = p
	end
	return standLevel(pen, b, radius, body, yaw) ~= nil
end

local function pointToSegment(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp((p - a):Dot(ab) / len2, 0, 1) else 0
	return (a + ab * t - p).Magnitude
end

local function segmentGap(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2): number
	local function side(p: Vector2, q: Vector2, r: Vector2): number
		return (q.X - p.X) * (r.Y - p.Y) - (q.Y - p.Y) * (r.X - p.X)
	end
	if side(a1, a2, b1) * side(a1, a2, b2) < 0 and side(b1, b2, a1) * side(b1, b2, a2) < 0 then
		return 0 -- they cross
	end
	return math.min(
		pointToSegment(a1, b1, b2),
		pointToSegment(a2, b1, b2),
		pointToSegment(b1, a1, a2),
		pointToSegment(b2, a1, a2)
	)
end

-- Studs between two animals' bodies (negative when they overlap).
local function bodyGap(p: Vector2, yaw: number, body: Body, q: Vector2, otherYaw: number, other: Body): number
	local s, o = spineOf(body, yaw), spineOf(other, otherYaw)
	return segmentGap(p - s, p + s, q - o, q + o) - body.Wide - other.Wide
end

-- Would an animal standing here, facing this way, be too near another one or where it's going?
local function tooClose(pen: Pen, me: Animal?, p: Vector2, body: Body, yaw: number): boolean
	for _, other in pen.Animals do
		if other ~= me then
			if bodyGap(p, yaw, body, other.Pos, other.Yaw, other.Body) < STAND_GAP then
				return true
			end
			if (other.Target - other.Pos).Magnitude > 0.1 then
				local goalYaw = yawTo(other.Pos, other.Target)
				if bodyGap(p, yaw, body, other.Target, goalYaw, other.Body) < STAND_GAP then
					return true
				end
			end
		end
	end
	return false
end

-- Can this animal turn towards p and walk there without bumping into anyone standing about?
-- squeeze = it's stuck, so turning may brush past others and it may walk out of an overlap.
local function wayFree(pen: Pen, me: Animal, p: Vector2, squeeze: boolean): boolean
	local body, yaw = me.Body, yawTo(me.Pos, p)
	local turn = (yaw - me.Yaw + math.pi) % (2 * math.pi) - math.pi
	local spine = if body.Sideways then Vector2.zero else spineOf(body, yaw)
	local wide = if body.Sideways then body.Wide + body.Spine else body.Wide
	if FILMING then
		for i = 1, 8 do -- and nothing solid in the way as it turns
			if bodySolid(pen, me.Pos, body, me.Yaw + turn * i / 8, me.Level, body.Wide) then
				return false
			end
		end
	end
	for _, other in pen.Animals do
		if other == me then
			continue
		end
		if squeeze and bodyGap(me.Pos, yaw, body, other.Pos, other.Yaw, other.Body) < 0.1 then
			continue
		end
		-- Filming: two that ended up close may still part, as long as they never get closer.
		local least = PASS_GAP
		if FILMING then
			least = math.min(least, bodyGap(me.Pos, me.Yaw, body, other.Pos, other.Yaw, other.Body) - 0.05)
		end
		local o = spineOf(other.Body, other.Yaw)
		local gap = segmentGap(me.Pos - spine, p + spine, other.Pos - o, other.Pos + o)
		if gap < wide + other.Body.Wide + least then
			return false
		end
		if not squeeze then
			for i = 1, 4 do
				if bodyGap(me.Pos, me.Yaw + turn * i / 4, body, other.Pos, other.Yaw, other.Body) < least then
					return false
				end
			end
		end
	end
	return true
end

-- Can this animal stroll to p from where it is?
local function canStroll(pen: Pen, a: Animal, p: Vector2, squeeze: boolean): boolean
	return not tooClose(pen, a, p, a.Body, yawTo(a.Pos, p))
		and wayFree(pen, a, p, squeeze)
		and pathClear(pen, a.Pos, p, a.Radius, a.Body, squeeze)
end

local function randomPoint(pen: Pen, onClimb: boolean, radius: number): Vector2
	local a = pen.Area
	if onClimb then
		local c = pen.Climbs[rng:NextInteger(1, #pen.Climbs)]
		return Vector2.new(rng:NextNumber(c.MinX, c.MaxX), rng:NextNumber(c.MinZ, c.MaxZ))
	end
	return Vector2.new(
		rng:NextNumber(a.MinX + radius, a.MaxX - radius),
		rng:NextNumber(a.MinZ + radius, a.MaxZ - radius)
	)
end

-- Somewhere to stroll to next, or nil if there's nowhere right now.
local function strollSpot(pen: Pen, a: Animal, squeeze: boolean): Vector2?
	local climbFirst = #pen.Climbs > 0 and rng:NextNumber() < Config.Animals.ClimbChance
	for i = 1, 40 do
		local p = randomPoint(pen, climbFirst and i <= 20, a.Radius)
		if canStroll(pen, a, p, squeeze) then
			return p
		end
	end
	return nil
end

-- Anywhere free to put an animal down, and the way to face there.
local function freeSpot(pen: Pen, me: Animal): (Vector2?, number)
	for _ = 1, 80 do
		local p = randomPoint(pen, false, me.Radius)
		local yaw = rng:NextNumber(0, 2 * math.pi)
		if standLevel(pen, p, me.Radius, me.Body, yaw) and not tooClose(pen, me, p, me.Body, yaw) then
			return p, yaw
		end
	end
	return nil, me.Yaw
end

-- The animals think every frame but are only sent out Config.MoveSendRate times a second; each
-- device glides them in between (client SmoothMoves). True except in the frames that aren't sent.
local sending = true

local function put(a: Animal, at: CFrame)
	if sending then
		a.Part.CFrame = at
	end
end

local function place(pen: Pen, a: Animal, hop: number)
	if a.Swim and pen.Water then
		-- Swimming (Cam, 20 Dec): glide at a steady depth with a slow bob and sway, rising
		-- smoothly over rocks instead of hopping.
		local t = a.JumpT
		local base = if t < 1 then a.JumpFrom + (a.Level - a.JumpFrom) * (t * t * (3 - 2 * t)) else a.Level
		local now = os.clock() + a.Seed
		local y = base + a.Swim + math.sin(now * 1.7) * 0.3
		put(a, CFrame.new(a.Pos.X, pen.Ground + y + a.HalfHeight, a.Pos.Y)
			* CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0)
			* CFrame.Angles(math.sin(now * 1.1) * 0.06, 0, math.sin(now * 1.3) * 0.08))
		return
	end
	local y = a.Level
	if a.JumpT < 1 then
		local t = a.JumpT
		y = a.JumpFrom + (a.Level - a.JumpFrom) * t + math.sin(math.pi * t) * Config.Animals.JumpArc
		hop = 0
	end
	put(a, CFrame.new(a.Pos.X, pen.Ground + y + a.HalfHeight + hop, a.Pos.Y)
		* CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0))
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

-- Dens ---------------------------------------------------------------------------------------

local function doorSpot(den: Den, radius: number): Vector2
	return den.Centre + den.Look * (den.Half + radius + 0.3)
end

local function insideSpot(den: Den): Vector2
	return den.Centre + den.Look * (den.Half * 0.35)
end

-- While an animal hides, its den's doorway turns solid dark with big glowing eyes in the
-- middle (Cam, 18 Dec). The doorway's size comes from shared/DenDoors (generated from the
-- Blender dens).
local function makeEyes(pen: Pen, den: Den): Model
	local eyes = Instance.new("Model")
	eyes.Name = "DenEyes"
	local door = den.Door or DEFAULT_DOOR
	local look3 = Vector3.new(den.Look.X, 0, den.Look.Y)
	local mouth = den.Centre + den.Look * (den.Half - door.Front - 0.12)
	local centreY = if door.Round then pen.Ground + (door.Y or door.H / 2) else pen.Ground + door.H * 0.5
	local at = Vector3.new(mouth.X, centreY, mouth.Y)
	local function bare(part: Part)
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = eyes
	end
	local dark = Instance.new("Part")
	dark.Name = "Dark"
	dark.Material = Enum.Material.SmoothPlastic
	dark.Color = Color3.fromRGB(12, 9, 8)
	if door.Round then
		local r = door.R or door.W / 2
		dark.Shape = Enum.PartType.Cylinder
		dark.Size = Vector3.new(0.1, r * 2, r * 2)
		dark.CFrame = CFrame.lookAt(at, at + look3) * CFrame.Angles(0, math.rad(90), 0)
	else
		dark.Size = Vector3.new(door.W, door.H, 0.1)
		dark.CFrame = CFrame.lookAt(at, at + look3)
	end
	bare(dark)
	-- Two big eyes, side by side in the middle of the dark.
	local size = math.clamp(door.W * 0.3, 0.4, 0.75)
	local side = Vector3.new(-den.Look.Y, 0, den.Look.X)
	for _, s in { -1, 1 } do
		local p = at + side * (size * 0.62 * s) + look3 * 0.06
		local eye = Instance.new("Part")
		eye.Name = "Eye"
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(size, size, size)
		eye.Material = Enum.Material.Neon
		eye.Color = Color3.fromRGB(255, 246, 214)
		eye.CFrame = CFrame.lookAt(p, p + look3)
		bare(eye)
		local pupil = Instance.new("Part")
		pupil.Name = "Pupil"
		pupil.Shape = Enum.PartType.Ball
		pupil.Size = Vector3.one * (size * 0.5)
		pupil.Material = Enum.Material.SmoothPlastic
		pupil.Color = Color3.fromRGB(40, 28, 24)
		pupil.CFrame = eye.CFrame * CFrame.new(0, -size * 0.05, -size * 0.3)
		bare(pupil)
	end
	eyes.Parent = pen.Folder
	return eyes
end

local function setBlink(eyes: Model?, closed: boolean)
	if not eyes then
		return
	end
	for _, part in eyes:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "Dark" then
			part.Transparency = if closed then 1 else 0
		end
	end
end

local function releaseDen(a: Animal)
	if a.DenGoal and a.DenGoal.Busy == a then
		a.DenGoal.Busy = nil
	end
	a.DenGoal = nil
end

-- Ends a hide at once (den picked up, animal released...): visible again, eyes gone.
local function abortHide(a: Animal)
	local h = a.Hide
	if h then
		if h.Eyes then
			h.Eyes:Destroy()
		end
		a.Part.Transparency = h.Transparency
		if h.State.Busy == a then
			h.State.Busy = nil
		end
		a.Hide = nil
		a.Pos, a.Target = h.From, h.From
		a.NextDen = os.clock() + Config.Animals.DenCooldown
	end
	releaseDen(a)
end

-- Maybe send an animal that's ready to hide to a free den's doorway. True if it's going.
local function tryDen(pen: Pen, a: Animal): boolean
	if a.Swim and pen.Water then
		return false -- swimmers stay out in the water
	end
	local cfg = Config.Animals
	if #pen.Dens == 0 or os.clock() < a.NextDen or rng:NextNumber() > cfg.DenChance then
		return false
	end
	local start = rng:NextInteger(1, #pen.Dens)
	for i = 0, #pen.Dens - 1 do
		local state = pen.Dens[(start + i - 1) % #pen.Dens + 1]
		if state.Busy == nil then
			local door = doorSpot(state.Den, a.Radius)
			if heightAt(pen, door) == 0 and canStroll(pen, a, door, false) then
				state.Busy = a
				a.DenGoal = state
				a.Target = door
				return true
			end
		end
	end
	return false
end

local function startHide(a: Animal)
	local state = a.DenGoal :: DenState
	a.DenGoal = nil
	local look = state.Den.Look
	a.Yaw = math.atan2(-look.X, -look.Y)
	a.Hide = {
		State = state,
		Phase = "in",
		T = 0,
		From = a.Pos,
		Until = 0,
		Blink = rng:NextNumber(2, 4),
		Eyes = nil,
		Transparency = a.Part.Transparency,
	}
end

local function stepHide(pen: Pen, a: Animal, dt: number)
	local h = a.Hide :: Hide
	local den = h.State.Den
	local inside = insideSpot(den)
	local hopTime = 0.45
	if h.Phase == "in" or h.Phase == "out" then
		h.T = math.min(1, h.T + dt / hopTime)
		local t = if h.Phase == "in" then h.T else 1 - h.T
		local p = h.From:Lerp(inside, t)
		local arc = math.sin(math.pi * h.T) * 1.2
		-- shrink a little into the dark as it goes in
		put(a, CFrame.new(p.X, pen.Ground + a.HalfHeight + arc, p.Y)
			* CFrame.Angles(0, a.Yaw + Config.ModelFacingYaw, 0))
		if h.T >= 1 then
			if h.Phase == "in" then
				a.Part.Transparency = 1
				h.Eyes = makeEyes(pen, den)
				h.Phase = "hidden"
				h.Until = os.clock() + Config.Animals.DenHideTime
			else
				a.Hide = nil
				if h.State.Busy == a then
					h.State.Busy = nil
				end
				a.Pos, a.Target = h.From, h.From
				a.Level, a.JumpT = 0, 1
				a.Yaw += math.pi -- facing out of the den
				a.Wait = rng:NextNumber(1, 2.5)
				a.NextDen = os.clock() + Config.Animals.DenCooldown
				place(pen, a, 0)
			end
		end
	elseif h.Phase == "hidden" then
		h.Blink -= dt
		if h.Blink <= 0 then
			setBlink(h.Eyes, true)
			if h.Blink <= -0.15 then
				setBlink(h.Eyes, false)
				h.Blink = rng:NextNumber(2, 4.5)
			end
		end
		if os.clock() >= h.Until then
			if h.Eyes then
				h.Eyes:Destroy()
				h.Eyes = nil
			end
			a.Part.Transparency = h.Transparency
			h.Phase, h.T = "out", 0
		end
	end
end

local function stepAnimal(pen: Pen, a: Animal, dt: number)
	local cfg = Config.Animals
	if a.Hide then
		stepHide(pen, a, dt)
		return
	end
	advanceJump(a, dt)
	if a.Wait > 0 then
		a.Wait -= dt
		if a.Swim and pen.Water then
			a.Yaw += math.sin(os.clock() * 0.7 + a.Seed) * dt * 0.25
		end
		place(pen, a, 0)
		if a.Wait <= 0 then
			releaseDen(a)
			if not tryDen(pen, a) then
				-- After a few goes with nowhere to walk, squeeze past whoever is in the way.
				a.Squeeze = a.Squashed >= 2 and not FILMING
				local spot = strollSpot(pen, a, a.Squeeze)
				a.Squashed = if spot then 0 else a.Squashed + 1
				a.Target = spot or a.Pos
			else
				a.Squeeze, a.Squashed = false, 0
			end
		end
		return
	end

	local toTarget = a.Target - a.Pos
	local dist = toTarget.Magnitude
	if dist < 0.1 then
		if a.DenGoal and (a.Pos - doorSpot(a.DenGoal.Den, a.Radius)).Magnitude < 0.3 then
			startHide(a)
			return
		end
		a.Wait = rng:NextNumber(cfg.PauseMin, cfg.PauseMax)
		return
	end
	local dir = toTarget.Unit
	local nextPos = a.Pos + dir * math.min(dist, cfg.WalkSpeed * dt)

	local wantYaw = math.atan2(dir.X, dir.Y) -- heading; Config.ModelFacingYaw is added when placing
	local diff = (wantYaw - a.Yaw + math.pi) % (2 * math.pi) - math.pi
	local nextYaw = a.Yaw + diff * math.min(1, dt * (if FILMING then 5 else 8))
	if FILMING and math.abs(diff) > 0.12 then
		-- Turn on the spot first, so its tail doesn't swing into anything on the way.
		a.Yaw = nextYaw
		place(pen, a, 0)
		return
	end

	-- Stop (and later pick somewhere else) rather than walk into another animal. Walking away
	-- from one it already touches is fine.
	if not a.Squeeze then
		for _, other in pen.Animals do
			if other ~= a then
				local gap = bodyGap(nextPos, nextYaw, a.Body, other.Pos, other.Yaw, other.Body)
				if gap < (if FILMING then 0.3 else 0) and gap < bodyGap(a.Pos, a.Yaw, a.Body, other.Pos, other.Yaw, other.Body) then
					a.Target = a.Pos
					a.Wait = rng:NextNumber(0.5, 1.5)
					return
				end
			end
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
	a.Yaw = nextYaw
	a.Phase += dt * cfg.WalkSpeed * 2.2
	place(pen, a, math.abs(math.sin(a.Phase)) * cfg.HopHeight)
end

local sinceSent = 0
local function step(dt: number)
	sinceSent += dt
	sending = sinceSent >= 1 / Config.MoveSendRate - 0.001
	if sending then
		sinceSent = 0
	end
	for _, pen in pens do
		for _, a in pen.Animals do
			stepAnimal(pen, a, dt)
		end
	end
	sending = true -- anything moved outside this loop (added, picked up) shows at once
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

-- Makes (or replaces) the walkable area for a plot's enclosure: its middle at ground level, its
-- size in studs (X and Z; a combined enclosure is longer one way), and how many animals fit.
function AnimalService.SetPen(plot: number, centre: Vector3, size: Vector3, obstacles: { Box }, max: number)
	AnimalService.ClearPen(plot)
	local half = size / 2
	local folder = Instance.new("Folder")
	folder.Name = "Plot" .. plot .. "Animals"
	folder.Parent = root
	pens[plot] = {
		Area = {
			MinX = centre.X - half.X + INSET,
			MaxX = centre.X + half.X - INSET,
			MinZ = centre.Z - half.Z + INSET,
			MaxZ = centre.Z + half.Z - INSET,
		},
		Ground = centre.Y,
		Obstacles = {},
		Climbs = {},
		Dens = {},
		Animals = {},
		Max = max,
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
		if a.Hide then
			continue
		end
		local level = standLevel(pen, a.Pos, a.Radius, a.Body, a.Yaw)
		if level == nil then
			local spot, yaw = freeSpot(pen, a)
			if spot then
				a.Yaw = yaw
				setSpot(pen, a, spot)
				a.Wait = rng:NextNumber(0.5, 1.5)
			end
		elseif math.abs(level - a.Level) > 0.05 then
			-- A block was built under it or picked up from under it: hop to the new level.
			a.JumpFrom, a.Level, a.JumpT = a.Level, level, 0
			a.Target = a.Pos
		elseif not pathClear(pen, a.Pos, a.Target, a.Radius, a.Body) then
			a.Target = a.Pos
		end
		place(pen, a, 0)
	end
end

-- Tells the animals in a plot where its floor dens are (after decor changes).
function AnimalService.SetDens(plot: number, dens: { Den })
	local pen = pens[plot]
	if not pen then
		return
	end
	local old = pen.Dens
	local new: { DenState } = {}
	for _, den in dens do
		local state: DenState = { Den = den, Busy = nil }
		for _, o in old do
			if (o.Den.Centre - den.Centre).Magnitude < 0.1 and (o.Den.Look - den.Look).Magnitude < 0.1 then
				state.Busy = o.Busy -- same den, keep whoever is using it
				for _, a in pen.Animals do
					if a.DenGoal == o then
						a.DenGoal = state
					end
					if a.Hide and a.Hide.State == o then
						a.Hide.State = state
					end
				end
			end
		end
		table.insert(new, state)
	end
	pen.Dens = new
	-- Anyone still tied to a den that's gone comes out now.
	for _, a in pen.Animals do
		local h = a.Hide
		if h and not table.find(new, h.State) then
			abortHide(a)
			place(pen, a, 0)
		elseif a.DenGoal and not table.find(new, a.DenGoal) then
			a.DenGoal = nil
			a.Target = a.Pos
		end
	end
end

-- Removes a plot's enclosure area and every animal in it.
-- Marks a plot's enclosure as a water tank (or not), so its sea animals swim.
function AnimalService.SetWater(plot: number, water: boolean)
	local pen = pens[plot]
	if pen then
		pen.Water = water
	end
end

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
			abortHide(a)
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
	if not pen or #pen.Animals >= pen.Max then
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
	local radius = math.max(size.X, size.Z) / 2 * BODY
	local wide = math.min(size.X, size.Z) / 2 * BODY
	local a: Animal = {
		Id = id,
		Rarity = rarityById[id] or "Common",
		Part = part,
		Radius = radius,
		Body = { Wide = wide, Spine = radius - wide, Sideways = size.X > size.Z },
		Squashed = 0,
		Squeeze = false,
		HalfHeight = size.Y / 2,
		Pos = Vector2.zero,
		Target = Vector2.zero,
		Yaw = rng:NextNumber(0, 2 * math.pi),
		Wait = rng:NextNumber(1, 2.5),
		Phase = 0,
		Level = 0,
		JumpFrom = 0,
		JumpT = 1,
		NextDen = os.clock() + rng:NextNumber(Config.Animals.DenFirstMin, Config.Animals.DenFirstMax),
		Swim = Config.Animals.Swim[id],
		Seed = rng:NextNumber(0, 100),
	}
	-- Somewhere free if possible; otherwise the middle (it will find room as others move).
	local spot, yaw = freeSpot(pen, a)
	a.Yaw = yaw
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
