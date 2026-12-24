--!strict
-- Visitors arrive in the car park, walk under the arch, pay the entrance fee at the ticket
-- office, stroll round the plots (stopping at each enclosure with animals and paying a viewing
-- fee for every animal in it, more for rarer ones), then head home. The zoo's owner gets the
-- coins. Visitors only come once the ticket office is built, and the zoo rating is how many
-- arrive each minute (see ZooRating). In a zoo with bought land, each visitor walks the
-- starter area plus a few of the other areas, picked at random (Config.Visitors.ExtraAreasPerVisit).
-- Amenities (toilets, snacks, cleaners; see Amenities) set the visitors' happiness, which
-- scales what they pay. Food amenities sell snacks on the way out. Visitors chat in little
-- speech bubbles (VisitorLines, some in Tagalog), and mention what the zoo's missing. The owner gets
-- "Happiness" (0-100) and "VisitorWish" (what they'd like next) attributes for the HUD.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local Config = require(Shared:WaitForChild("Config"))
local VipCatalog = require(Shared:WaitForChild("VipCatalog"))
local Services = script.Parent
local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local AnimalService = require(Services:WaitForChild("AnimalService"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local PlotService = require(Services:WaitForChild("PlotService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local ZooRating = require(Services:WaitForChild("ZooRating"))
local CoinPop = require(Services:WaitForChild("CoinPop"))
local EconomyLog = require(Services:WaitForChild("EconomyLog"))
local OfflineEarnings = require(Services:WaitForChild("OfflineEarnings"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Economy = require(Shared:WaitForChild("Economy"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local VisitorLines = require(Shared:WaitForChild("VisitorLines"))
local PathGrid = require(Shared:WaitForChild("PathGrid"))
local Benches = require(Services:WaitForChild("Benches"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))

local VisitorService = {}

type Visitor = { Part: BasePart, Pos: Vector3, Heading: Vector3, Moving: boolean, Watching: boolean, Spot: Vector3?, Sent: number?, Grid: PathGrid.Grid? }

local visitors: { Visitor } = {}
local rng = Random.new()
local folder: Folder
local grids: { [string]: PathGrid.Grid } = {} -- path cells, by the areas owned ("North,Starter")
local mood: Amenities.Mood = Amenities.Mood({}, 0)
local wishList: (data: PlayerData.Data) -> string?

-- scaled: multiply by the visitors' happiness (fees, not snacks). boost: an enclosure's bronze
-- token boost; like the whole-zoo boost, it doesn't count towards offline earnings.
local function payOwner(amount: number, from: BasePart, reason: string, scaled: boolean?, boost: number?)
	local owner = PlotService.GetOwner()
	if amount <= 0 or not owner then
		return
	end
	if scaled then
		amount = math.max(1, math.floor(amount * mood.Pay + 0.5))
	end
	if not from:FindFirstChild("VipGlow") then
		OfflineEarnings.Record(amount)
	end
	amount *= boost or 1
	local data = PlotService.ZooData()
	if data then
		amount *= UpgradeService.ZooBoostFor(data)
	end
	PlayerData.AddCoins(owner, amount, reason)
	CoinPop.Show(from, amount)
end

-- The highest zone with an enclosure built (snack prices grow with the zoo).
local function topZone(): string
	local data = PlotService.ZooData()
	local best, bestN = "01_Garden", 1
	if data then
		for _, saved in data.Plots do
			local pen = PenCatalog.ById[saved.Pen]
			if pen and Economy.ZoneNumber(pen.Zone) > bestN then
				best, bestN = pen.Zone, Economy.ZoneNumber(pen.Zone)
			end
		end
	end
	return best
end

-- A speech bubble over a visitor for a few seconds (only a few at once, for phones).
local bubbles = 0
local function say(part: BasePart, text: string)
	local cfg = Config.Visitors.Chatter
	if bubbles >= cfg.MaxBubbles or part:FindFirstChild("Speech") then
		return
	end
	bubbles += 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "Speech"
	gui.Size = UDim2.fromOffset(170, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 2.6, 0)
	gui.MaxDistance = 55
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(255, 252, 244)
	label.TextColor3 = Color3.fromRGB(92, 64, 51)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = label
	gui.Parent = part
	task.delay(cfg.Seconds, function()
		bubbles -= 1
		gui:Destroy()
	end)
end

local function pickLine(lines: { En: { string }, Tl: { string } }): string
	local list = if rng:NextNumber() < Config.Visitors.Chatter.TagalogShare and #lines.Tl > 0 then lines.Tl else lines.En
	return list[rng:NextInteger(1, #list)]
end

-- The path grid for the areas owned (rebuilt when land is bought: a new key).
local function gridFor(data: PlayerData.Data): PathGrid.Grid
	-- Rebuilt whenever the land changes (paths laid, buildings moved: PlotService.LandRev).
	local key = tostring(PlotService.LandRev()) .. "|" .. table.concat(data.Areas, ",")
	local grid = grids[key]
	if not grid then
		table.clear(grids)
		grid = PathGrid.Build(ZooLand.FromData(data))
		grids[key] = grid
	end
	return grid
end

-- Which areas a new visitor wanders: the starter area and up to ExtraAreasPerVisit other
-- bought areas, picked at random.
local function pickAreas(data: PlayerData.Data): { [string]: boolean }
	local others = {}
	for _, id in data.Areas do
		if id ~= "Starter" and ZooAreas.ById[id] then
			table.insert(others, id)
		end
	end
	local set: { [string]: boolean } = { Starter = true }
	for _ = 1, math.min(Config.Visitors.ExtraAreasPerVisit, #others) do
		local id = table.remove(others, rng:NextInteger(1, #others)) :: string
		set[id] = true
	end
	return set
end

-- walking: one of many steps, so only send it out Config.MoveSendRate times a second (each device
-- glides visitors in between: client SmoothMoves).
local function setCFrame(v: Visitor, hop: number, walking: boolean?)
	local now = os.clock()
	if walking and now - (v.Sent or 0) < 1 / Config.MoveSendRate - 0.001 then
		return
	end
	v.Sent = now
	local h = v.Part.Size.Y / 2
	local yaw = math.atan2(v.Heading.X, v.Heading.Z) + Config.ModelFacingYaw
	v.Part.CFrame = CFrame.new(v.Pos.X, v.Pos.Y + h + hop, v.Pos.Z) * CFrame.Angles(0, yaw, 0)
end

-- True if another visitor walking the same way is just ahead.
local function queued(v: Visitor, dir: Vector3): boolean
	for _, other in visitors do
		-- Someone stopped to watch an enclosure is stepped aside, so walk on past them.
		if other ~= v and not other.Watching then
			local offset = other.Pos - v.Pos
			local dist = offset.Magnitude
			if dist < 4.5 and dist > 0.01 and offset.Unit:Dot(dir) > 0.6 and other.Heading:Dot(dir) > 0.3 then
				return true
			end
		end
	end
	return false
end

-- Filming the store video (Studio only): visitors keep to the path and step round each other
-- instead of walking through.

-- Who would be in the way there. Two that are already close may still part.
local function inTheWay(v: Visitor, dir: Vector3, to: Vector3): Visitor?
	for _, other in visitors do
		if other == v then
			continue
		end
		local size = other.Part.Size
		-- Someone watching faces the enclosure, so they only take up their depth of the path.
		local need = if other.Watching
			then (v.Part.Size.X + size.Z) / 2 + 0.7
			else (math.max(v.Part.Size.X, v.Part.Size.Z) + math.max(size.X, size.Z)) * 0.64
		-- At the gate there's one line in and one out, so only the line ahead counts.
		local passing = v.Grid == nil and (other.Grid ~= nil or other.Heading:Dot(dir) < -0.3)
		local gap = (other.Pos - to).Magnitude
		if gap < need and gap <= (other.Pos - v.Pos).Magnitude and not passing then
			return other
		end
	end
	return nil
end

-- Which way to go now, or nil to wait.
local FILM_TURNS = { 0, 25, -25, 50, -50, 75, -75, 100, -100 } -- degrees, to their right first
local function wayRound(v: Visitor, dir: Vector3, step: number): Vector3?
	local function onPath(p: Vector3): boolean
		local grid = v.Grid
		return grid == nil or grid.Cells[PathGrid.Key(p.X, p.Z)] ~= nil
	end
	local startedOn = onPath(v.Pos)
	for i, degrees in FILM_TURNS do
		local way = CFrame.Angles(0, -math.rad(degrees), 0):VectorToWorldSpace(dir)
		local other = inTheWay(v, dir, v.Pos + way * math.max(step, 0.6))
		if not other then
			if not startedOn or onPath(v.Pos + way * 1.5) then
				return way
			end
		elseif i == 1 and (v.Grid == nil or (other.Moving and other.Heading:Dot(dir) > 0.5)) then
			return nil -- in a queue
		end
	end
	return nil
end

-- Moves a spot in from the edge of the path, at most this far, so nobody's side goes through a fence.
local FILM_EDGE = 1.9
local function offTheEdge(v: Visitor, p: Vector3, most: number): Vector3
	local grid = v.Grid
	local cell = grid and grid.Cells[PathGrid.Key(p.X, p.Z)]
	if not (grid and cell) then
		return p
	end
	local shift = Vector3.zero
	for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		local over = (p - cell):Dot(side) + FILM_EDGE - 2.5
		if over > 0 and not grid.Cells[PathGrid.Key(cell.X + side.X * 5, cell.Z + side.Z * 5)] then
			shift -= side * math.min(over, most)
		end
	end
	return p + shift
end

local function filmWalk(v: Visitor, to: Vector3)
	local cfg = Config.Visitors
	local target = offTheEdge(v, to, 5)
	local phase, waited = rng:NextNumber(0, math.pi), 0
	while true do
		local offset = (target - v.Pos) * Vector3.new(1, 0, 1)
		local dist = offset.Magnitude
		if dist < 0.05 or (waited > 1 and dist < 4 and v.Grid) then
			break -- there, or someone's standing there
		end
		local dt = RunService.Heartbeat:Wait()
		local step = math.min(dist, cfg.WalkSpeed * dt)
		local way = wayRound(v, offset.Unit, step)
		if not way and waited > (if v.Grid then 12 else 25) then
			way = offset.Unit -- never stand stuck for good
		end
		v.Moving = way ~= nil
		if way then
			local turned = v.Heading:Lerp(way, math.min(1, dt * 8))
			v.Heading = if turned.Magnitude > 0.01 then turned.Unit else way
			v.Pos += way * step
			local inside = offTheEdge(v, v.Pos, step)
			if inside ~= v.Pos and not inTheWay(v, way, inside) then
				v.Pos = inside
			end
			phase += dt * cfg.WalkSpeed * 2.4
			waited = math.max(0, waited - dt)
			setCFrame(v, math.abs(math.sin(phase)) * cfg.HopHeight, true)
		else
			waited += dt
			setCFrame(v, 0, true)
		end
	end
	v.Pos = Vector3.new(v.Pos.X, target.Y, v.Pos.Z)
	v.Moving = false
	setCFrame(v, 0)
end

local function walkTo(v: Visitor, target: Vector3)
	if StoreVideo.On() then
		filmWalk(v, target)
		return
	end
	local cfg = Config.Visitors
	local phase = rng:NextNumber(0, math.pi)
	-- Waiting behind someone is polite, but a ring of visitors can each wait on the next one
	-- forever (Cam saw the whole zoo freeze, 16 Dec). After a short wait they squeeze past.
	local waited = 0
	local pushUntil = 0
	local giveUpAt = os.clock() + 30 -- last resort: never stand stuck for good
	while true do
		local offset = target - v.Pos
		local dist = offset.Magnitude
		if dist < 0.05 then
			break
		end
		if os.clock() > giveUpAt then
			v.Pos = target
			break
		end
		local dir = offset.Unit
		local turned = v.Heading:Lerp(dir, 0.25)
		v.Heading = if turned.Magnitude > 0.01 then turned.Unit else dir
		local dt = RunService.Heartbeat:Wait()
		local now = os.clock()
		if now >= pushUntil and queued(v, dir) then
			v.Moving = false
			setCFrame(v, 0, true)
			waited += dt
			if waited > 1.5 + rng:NextNumber() then
				waited = 0
				pushUntil = now + 1.2
			end
		else
			waited = math.max(0, waited - dt)
			v.Moving = true
			v.Pos += dir * math.min(dist, cfg.WalkSpeed * dt)
			phase += dt * cfg.WalkSpeed * 2.4
			setCFrame(v, math.abs(math.sin(phase)) * cfg.HopHeight, true)
		end
	end
	v.Moving = false
	setCFrame(v, 0)
end

local function faceAndWait(v: Visitor, lookAt: Vector3, seconds: number)
	local flat = Vector3.new(lookAt.X - v.Pos.X, 0, lookAt.Z - v.Pos.Z)
	if flat.Magnitude > 0.01 then
		v.Heading = flat.Unit
	end
	setCFrame(v, 0)
	task.wait(seconds)
end

-- Stops to watch a plot's animals (sometimes saying something about them first), then pays
-- the viewing fee for each one.
local function watchPlot(v: Visitor, plot: number)
	local animals = AnimalService.GetPenAnimals(plot)
	if #animals == 0 then
		return
	end
	local centre = ZooPlots.Centres[plot]
	if not centre then
		return -- taken down while they walked over
	end
	local rare = false
	for _, animal in animals do
		rare = rare or animal.Rarity == "Rare" or animal.Rarity == "Epic" or animal.Rarity == "Legendary"
	end
	-- The reaction comes first, then the coins (Cam: not every time).
	local look = Vector3.new(centre.X, v.Pos.Y, centre.Z)
	faceAndWait(v, look, 0.4)
	if rng:NextNumber() < Config.Visitors.Chatter.WatchChance then
		say(v.Part, pickLine(if rare and rng:NextNumber() < 0.6 then VisitorLines.Rare else VisitorLines.Watch))
		task.wait(1.2)
	end
	faceAndWait(v, look, Config.Visitors.LookSeconds)
	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	local zone = if pen then pen.Zone else "01_Garden"
	local fee = 0
	for _, animal in AnimalService.GetPenAnimals(plot) do
		fee += Economy.ViewFee(animal.Rarity, zone)
	end
	local data = PlotService.ZooData()
	payOwner(fee, v.Part, "ViewFee", true, if data then UpgradeService.BoostFor(data, plot) else 1)
end

-- Walks a cell route, smoothed so they cut corners and keep off the grid lines, each
-- waypoint nudged a little to one side so visitors don't walk in single file.
local function walkRoute(v: Visitor, grid: PathGrid.Grid, route: { Vector3 })
	local smooth = PathGrid.Smooth(grid, route)
	for i = 2, #smooth do
		local p = smooth[i]
		if i < #smooth then
			p += Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		end
		if StoreVideo.On() then -- filming: keep right, so the two ways don't meet head-on
			local way = (smooth[i] - smooth[i - 1]) * Vector3.new(1, 0, 1)
			if way.Magnitude > 0.1 then
				p += Vector3.new(-way.Unit.Z, 0, way.Unit.X) * 2.4
			end
		end
		walkTo(v, p)
	end
end

-- Placed amenities of one need (Food, Drink), with where they stand.
local function stallsFor(data: PlayerData.Data, need: string): { Vector3 }
	local list = {}
	for _, item in data.Amenities do
		local kind = Amenities.ById[item.K]
		if kind and kind.Need == need then
			table.insert(list, Amenities.CFrame(kind, item.X, item.Z, item.T, MapLayout.GroundHeight).Position)
		end
	end
	return list
end

local TREATS = {
	{ Need = "Food", Share = "SnackShare", Fees = "SnackInViewFees", Reason = "Snack", Icon = "😋" },
	{ Need = "Drink", Share = "DrinkShare", Fees = "DrinkInViewFees", Reason = "Drink", Icon = "🥤" },
}

-- A hungry or thirsty visitor walks to a stall (the nearest one, or only one close by when
-- nearby is set), stops at its counter and buys something: a few coins for the owner (Cam,
-- 16 Dec). Returns true if they bought one.
local function visitStall(v: Visitor, grid: PathGrid.Grid, data: PlayerData.Data, treat: typeof(TREATS[1]), nearby: boolean): boolean
	local best, bestD = nil, if nearby then 18 else math.huge
	for _, at in stallsFor(data, treat.Need) do
		local d = (Vector3.new(at.X, v.Pos.Y, at.Z) - v.Pos).Magnitude
		if d < bestD then
			best, bestD = at, d
		end
	end
	if not best then
		return false
	end
	local stall = best :: Vector3
	local here = PathGrid.Nearest(grid, v.Pos)
	local counter = PathGrid.Nearest(grid, stall)
	if here and counter then
		local route = PathGrid.RouteTo(grid, PathGrid.Reach(grid, here), counter)
		if not route then
			return false
		end
		walkRoute(v, grid, route)
		-- Step up to the stall's edge of the path.
		local toward = Vector3.new(stall.X - counter.X, 0, stall.Z - counter.Z)
		if toward.Magnitude > 0.1 then
			walkTo(v, counter + toward.Unit * math.min(2, toward.Magnitude))
		end
	end
	faceAndWait(v, Vector3.new(stall.X, v.Pos.Y, stall.Z), 1.2)
	if rng:NextNumber() < 0.5 then
		say(v.Part, treat.Icon)
	end
	local price = Economy.Nice((Config.Amenities :: any)[treat.Fees] * Economy.ViewFee("Common", topZone()))
	payOwner(price, v.Part, treat.Reason)
	task.wait(0.6)
	return true
end

-- A rest on a bench nearby (Cam, 18 Dec): walk over, sit a while, then back to the path.
local function sitAWhile(v: Visitor, grid: PathGrid.Grid)
	local cfg = Config.Visitors
	local spot = Benches.Take(v.Pos, cfg.SitRadius, rng)
	if not spot then
		return
	end
	local here = PathGrid.Nearest(grid, v.Pos)
	local near = PathGrid.Nearest(grid, spot.Stand)
	if not (here and near) then
		Benches.Release(spot)
		return
	end
	local route = PathGrid.RouteTo(grid, PathGrid.Reach(grid, here), near)
	if not route then
		Benches.Release(spot)
		return
	end
	walkRoute(v, grid, route)
	local ground = Vector3.new(spot.Stand.X, v.Pos.Y, spot.Stand.Z)
	walkTo(v, ground)
	if spot.Slide and Benches.Ok(spot) then
		-- Up the ladder and down the chute.
		v.Watching = true
		local h = v.Part.Size.Y / 2
		for i = 1, #spot.Slide - 1 do
			local a, b = spot.Slide[i], spot.Slide[i + 1]
			local way = if i == 1 then spot.Face else b - a
			local yaw = math.atan2(way.X, way.Z) + Config.ModelFacingYaw
			local time, t = (b - a).Magnitude / (if i == 1 then 5 else 13), 0
			while t < time do
				t += task.wait()
				v.Part.CFrame = CFrame.new(a:Lerp(b, math.min(1, t / time)) + Vector3.new(0, h, 0)) * CFrame.Angles(0, yaw, 0)
			end
		end
		say(v.Part, "🎉")
		v.Watching = false
		local foot = spot.Slide[#spot.Slide]
		v.Pos = Vector3.new(foot.X, v.Pos.Y, foot.Z)
		setCFrame(v, 0)
	elseif Benches.Ok(spot) then
		-- Hop up and sit, facing out.
		v.Heading = spot.Face
		v.Watching = true
		local h = v.Part.Size.Y / 2
		local yaw = math.atan2(spot.Face.X, spot.Face.Z) + Config.ModelFacingYaw
		v.Part.CFrame = CFrame.new(spot.Pos + Vector3.new(0, h - 0.25, 0)) * CFrame.Angles(0, yaw, 0)
		Benches.Sitter(spot, v.Part)
		if rng:NextNumber() < 0.3 then
			say(v.Part, "😌")
		end
		local untilT = os.clock() + rng:NextNumber(cfg.SitMin, cfg.SitMax)
		while os.clock() < untilT and Benches.Ok(spot) do
			task.wait(0.5)
		end
		Benches.Sitter(spot, nil)
		v.Watching = false
		setCFrame(v, 0)
	end
	Benches.Release(spot)
	walkTo(v, near)
end

local function runVisitor(v: Visitor, areas: { [string]: boolean })
	-- In: car park to the ticket window, pay the entrance fee (more for a zoo with more
	-- animals), then through the turnstile.
	for _, p in Landmarks.VisitorIn do
		walkTo(v, p)
	end
	faceAndWait(v, Landmarks.TicketOffice, 1.2)
	local data = PlotService.ZooData()
	local animals = 0
	if data then
		for _, saved in data.Plots do
			animals += #saved.Animals
		end
	end
	payOwner(Economy.EntryFee(animals), v.Part, "EntryFee", true)
	for _, p in Landmarks.ThroughGate do
		walkTo(v, p)
	end
	for _, p in ZooAreas.TourStart do
		walkTo(v, p)
	end
	if not data then
		return
	end
	local grid = gridFor(data)
	v.Grid = grid

	-- Round the zoo their own way (Cam, 16 Dec): from wherever they are, on to one of the
	-- nearest enclosures they haven't seen yet, watching from whichever bit of path beside it
	-- is least crowded. Rarely the very nearest every time, so no two visitors walk the same loop.
	local toSee: { number } = {}
	for plot, area in ZooPlots.Area do
		if areas[area] and data.Plots[tostring(plot)] then
			table.insert(toSee, plot)
		end
	end
	local bought = { Food = false, Drink = false }
	while #toSee > 0 do
		local here = PathGrid.Nearest(grid, v.Pos)
		if not here then
			break
		end
		local reach = PathGrid.Reach(grid, here)
		-- Each plot's nearest viewing cell, and how far it is.
		type Option = { Index: number, Plot: number, Dist: number }
		local options: { Option } = {}
		for i, plot in toSee do
			local best = math.huge
			local centre = ZooPlots.Centres[plot]
			for _, cell in (if centre then PathGrid.ViewCells(grid, centre, ZooPlots.Size) else {}) do
				best = math.min(best, PathGrid.Distance(reach, cell.Pos) or math.huge)
			end
			table.insert(options, { Index = i, Plot = plot, Dist = best })
		end
		table.sort(options, function(a: Option, b: Option)
			return a.Dist < b.Dist
		end)
		local pick = options[1]
		if #options > 1 and rng:NextNumber() < 0.35 then
			pick = options[2]
		end
		table.remove(toSee, pick.Index)
		if pick.Dist == math.huge or #AnimalService.GetPenAnimals(pick.Plot) == 0 then
			continue
		end
		-- Where to stand: near, and away from anyone already watching.
		local centre = ZooPlots.Centres[pick.Plot]
		if not centre then
			continue
		end
		local signAt = PlotService.SignAt(pick.Plot)
		local bestCell, bestScore = nil, math.huge
		for _, cell in PathGrid.ViewCells(grid, centre, ZooPlots.Size) do
			local d = PathGrid.Distance(reach, cell.Pos)
			-- Never stand in front of the enclosure's sign (Cam, 16 Dec round 4).
			local bySign = signAt ~= nil and Vector2.new(cell.Pos.X - signAt.X, cell.Pos.Z - signAt.Z).Magnitude < 4
			if d and not bySign then
				local score = d + rng:NextNumber(0, 4)
				for _, other in visitors do
					if other ~= v and other.Spot and ((other.Spot :: Vector3) - cell.Pos).Magnitude < (if StoreVideo.On() then 9 else 4) then
						score += if StoreVideo.On() then 40 else 12 -- filming: never leave the path blocked
					end
				end
				if score < bestScore then
					bestCell, bestScore = cell, score
				end
			end
		end
		if bestCell then
			local route = PathGrid.RouteTo(grid, reach, bestCell.Pos)
			if route then
				local along = Vector3.new(-bestCell.Toward.Z, 0, bestCell.Toward.X)
				-- Stand back from the fence a little, about the middle of the path tile or just
				-- behind it, so visitors don't press up against the enclosure.
				local spot = bestCell.Pos + bestCell.Toward * rng:NextNumber(-1.2, 0.2) + along * rng:NextNumber(-1.6, 1.6)
				v.Spot = spot
				walkRoute(v, grid, route)
				walkTo(v, spot)
				v.Watching = true
				watchPlot(v, pick.Plot)
				v.Watching = false
				v.Spot = nil
			end
		end
		if rng:NextNumber() < Config.Visitors.SitChance then
			sitAWhile(v, grid)
		end
		-- Fancy a snack or a drink? Only from a stall close by, mid-visit.
		for _, treat in TREATS do
			if not bought[treat.Need] and rng:NextNumber() < (mood :: any)[treat.Share] * 0.4 then
				bought[treat.Need] = visitStall(v, grid, data, treat, true)
			end
		end
	end
	-- Still hungry or thirsty on the way out: the nearest stall, wherever it is.
	for _, treat in TREATS do
		if not bought[treat.Need] and rng:NextNumber() < (mood :: any)[treat.Share] * 0.5 then
			visitStall(v, grid, data, treat, false)
		end
	end
	-- Out: back along the paths to the exit turnstile.
	local here = PathGrid.Nearest(grid, v.Pos)
	local exit = PathGrid.Nearest(grid, ZooAreas.TourEnd[1])
	if here and exit then
		local route = PathGrid.RouteTo(grid, PathGrid.Reach(grid, here), exit)
		if route then
			walkRoute(v, grid, route)
		end
	end
	v.Grid = nil
	for _, p in ZooAreas.TourEnd do
		walkTo(v, p)
	end
end

-- The VIP visitor (Robux, ShopService): tours while the zoo's VipUntil lasts.
local vipOut = false
local function vipTime(): boolean
	local data = PlotService.ZooData()
	return data ~= nil and (data.VipUntil or 0) > os.time() and not PlotService.IsTour()
end

local VIP_GOLD = Color3.fromRGB(255, 206, 84)

-- A "⭐ VIP" name tag and a few soft sparkles. A VIP character keeps their own look; the old
-- fallback (when the VIP models aren't imported yet) is a random visitor in a gold crown.
local function dressVip(part: BasePart, who: string?)
	if not who then
		local crown = Instance.new("Part")
		crown.Name = "VipCrown"
		crown.Size = Vector3.new(math.max(1.2, part.Size.X * 0.45), 0.55, math.max(1.2, part.Size.Z * 0.45))
		crown.Color = VIP_GOLD
		crown.Material = Enum.Material.SmoothPlastic
		crown.CanCollide = false
		crown.CanQuery = false
		crown.CanTouch = false
		crown.Massless = true
		crown.Anchored = false
		crown.CFrame = part.CFrame * CFrame.new(0, part.Size.Y / 2 + 0.25, 0)
		for i = -1, 1 do
			local point = Instance.new("Part")
			point.Size = Vector3.new(0.35, 0.45, 0.35)
			point.Color = VIP_GOLD
			point.Material = Enum.Material.SmoothPlastic
			point.CanCollide = false
			point.CanQuery = false
			point.CanTouch = false
			point.Massless = true
			point.CFrame = crown.CFrame * CFrame.new(i * crown.Size.X * 0.36, 0.5, 0)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = crown
			weld.Part1 = point
			weld.Parent = point
			point.Parent = crown
		end
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = crown
		weld.Parent = crown
		crown.Parent = part
	end

	-- A soft golden glow instead of a name tag (Cam, 22 Dec). A Highlight and a small light,
	-- neither of which needs bloom, so it still shows on a slow phone with the effects off.
	local halo = Instance.new("Highlight")
	halo.Name = "VipGlow"
	halo.Adornee = part
	halo.DepthMode = Enum.HighlightDepthMode.Occluded
	halo.FillColor = VIP_GOLD
	halo.FillTransparency = 0.82
	halo.OutlineColor = VIP_GOLD
	halo.OutlineTransparency = 0.35
	halo.Parent = part
	local light = Instance.new("PointLight")
	light.Name = "VipLight"
	light.Color = VIP_GOLD
	light.Brightness = 1.2
	light.Range = 7
	light.Shadows = false
	light.Parent = part

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(VIP_GOLD)
	sparkles.LightEmission = 0.6
	sparkles.Rate = 5
	sparkles.Lifetime = NumberRange.new(0.8, 1.4)
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Parent = part
end

-- Visitors and Nikki are 20% slimmer, side to side and front to back, at the same height (Cam, 21 Dec).
local SLIM = Vector3.new(0.8, 1, 0.8)
local function slim(part: BasePart)
	local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
	if mesh then
		mesh.Scale *= SLIM
	end
	part.Size *= SLIM
end

local function spawnVisitor(template: BasePart, areas: { [string]: boolean }, vip: boolean?, vipIndex: number?)
	local part = template:Clone()
	slim(part)
	part.Anchored = true
	part.CanCollide = false
	local start = Landmarks.VisitorIn[1]
	local v: Visitor = { Part = part, Pos = start, Heading = Vector3.new(0, 0, -1), Moving = false, Watching = false }
	setCFrame(v, 0)
	if vip then
		vipOut = true
		local info = if vipIndex then VipCatalog[vipIndex] else nil
		dressVip(part, if info then info.Name else nil)
		task.delay(3, function()
			if part.Parent then
				say(part, "⭐ " .. (if info then info.Line else "I've heard wonderful things about this zoo!"))
			end
		end)
	end
	part.Parent = folder
	-- Some visitors say what they wish the zoo had (more of them the less it's met).
	local wants = mood.Wants
	if wants and rng:NextNumber() < (1 - (mood.Met[wants] or 1)) * Config.Visitors.Chatter.NeedChance then
		local need = Amenities.NeedInfo(wants)
		local lines = VisitorLines.Needs[wants]
		if need and lines then
			task.delay(rng:NextNumber(2, 8), function()
				if part.Parent then
					say(part, need.Icon .. " " .. pickLine(lines))
				end
			end)
		end
	end
	table.insert(visitors, v)
	local owner = PlotService.GetOwner()
	if owner then
		EconomyLog.Count(owner, "Visitor")
		EconomyLog.Milestone(owner, "FirstVisitor")
	end
	EconomyLog.SetVisitorsNow(#visitors)
	task.spawn(function()
		-- The VIP goes round again (from the car park) for as long as their visit lasts.
		-- If it ended and another was bought before they'd left, they make way for the new one.
		local function staying(): boolean
			local data = PlotService.ZooData()
			return vip == true and vipTime() and (vipIndex == nil or (data ~= nil and data.VipWho == vipIndex))
		end
		repeat
			local ok, err = pcall(runVisitor, v, areas)
			if not ok then
				warn("[VisitorService] " .. tostring(err))
			end
			if staying() then
				task.wait(1)
				v.Pos = start
				setCFrame(v, 0)
			end
		until not staying() or not part.Parent
		if vip then
			vipOut = false
		end
		local i = table.find(visitors, v)
		if i then
			table.remove(visitors, i)
		end
		EconomyLog.SetVisitorsNow(#visitors)
		part:Destroy()
	end)
end

-- What visitors would like, one per line as "icon|text", most wanted first: the amenity
-- needs they have that aren't fully met (toilets, snacks, drinks, tidiness, with how well
-- each is met), then wishes about the animals (more of them, rarer ones, a new kind of
-- enclosure). Cam (16 Dec): tapping the HUD's happiness pill shows this list.
function wishList(data: PlayerData.Data): string?
	local lines = {}
	type Need = { Id: string, Met: number }
	local needs: { Need } = {}
	for id, met in mood.Met do
		if met < 0.999 then
			table.insert(needs, { Id = id, Met = met })
		end
	end
	table.sort(needs, function(a: Need, b: Need)
		return a.Met < b.Met
	end)
	for _, n in needs do
		local info = Amenities.NeedInfo(n.Id)
		if info then
			table.insert(lines, ("%s|%s (%d%% happy)"):format(info.Icon, info.Wish, math.floor(n.Met * 100)))
		end
	end
	if #needs > 0 then
		table.insert(lines, "📣|Happier visitors tell their friends, so more of them come")
	end
	local enclosures, animals, room = 0, 0, 0
	local zones: { [string]: boolean } = {}
	local zoneCount = 0
	for _, saved in data.Plots do
		enclosures += 1
		animals += #saved.Animals
		room += math.max(0, Config.MaxAnimalsPerPen - #saved.Animals)
		local pen = PenCatalog.ById[saved.Pen]
		if pen and not zones[pen.Zone] then
			zones[pen.Zone] = true
			zoneCount += 1
		end
	end
	local rare = false
	for _, a in data.Animals do
		rare = rare or a.Rarity == "Rare" or a.Rarity == "Epic" or a.Rarity == "Legendary"
	end
	if room > 0 then
		table.insert(lines, "🐾|More animals to see (an enclosure has room)")
	end
	if animals >= 3 and not rare then
		table.insert(lines, "✨|A rare animal to spot")
	end
	if enclosures > 0 and room == 0 and zoneCount < 2 then
		table.insert(lines, "🌿|A new kind of enclosure")
	end
	return if #lines > 0 then table.concat(lines, "\n") else nil
end

function VisitorService.Start()
	-- Visitors come in many outfits (design pass 3: Visitor_01 ... Visitor_11 in
	-- Assets > Visitors, from blender/build_visitors.py). The original kid is the fallback.
	local templates: { BasePart } = {}
	for i = 1, 30 do
		local part = AssetLibrary.Find(("Visitor_%02d"):format(i))
		if part then
			table.insert(templates, part)
		end
	end
	local vipTemplates: { [number]: BasePart } = {}
	for i, vip in VipCatalog do
		vipTemplates[i] = AssetLibrary.Find(vip.Id)
	end
	if #templates == 0 then
		local only = AssetLibrary.Get("Visitor")
		if not only then
			return
		end
		table.insert(templates, only)
	end
	folder = Instance.new("Folder")
	folder.Name = "Visitors"
	folder.Parent = Workspace

	-- The tours are rebuilt when land is bought (a new set of areas makes a new key).

	-- Each tick adds rating/60 visitors' worth to a running total; a visitor arrives each time
	-- it reaches 1. Nobody comes until the ticket office is built.
	local due = 0
	local TICK = 0.25
	task.spawn(function()
		while true do
			task.wait(TICK)
			local owner = PlotService.GetOwner()
			local data = PlotService.ZooData()
			if not (data and data.TicketOffice) then
				due = 1 -- so the first visitor walks in as soon as the gates open
				continue
			end
			-- A VIP visitor (Robux) walks in as soon as one is bought.
			if not vipOut and vipTime() then
				-- One of the VIPs at random (any that are imported), each as likely as the next: the
				-- Shop promises these odds (UI/VipOdds).
				local choices = {}
				for i in vipTemplates do
					table.insert(choices, i)
				end
				if #choices > 0 then
					-- The same VIP for the whole visit, even after the keeper leaves and comes back.
					local i = if vipTemplates[data.VipWho] then data.VipWho else choices[rng:NextInteger(1, #choices)]
					data.VipWho = i
					spawnVisitor(vipTemplates[i], pickAreas(data), true, i)
				else
					spawnVisitor(templates[rng:NextInteger(1, #templates)], pickAreas(data), true)
				end
			end
			-- How happy visitors are with the amenities right now.
			mood = Amenities.Mood(data.Amenities, #visitors)
			local happiness = math.floor(mood.Happiness * 100 + 0.5)
			if owner and owner:GetAttribute("Happiness") ~= happiness then
				owner:SetAttribute("Happiness", happiness)
			end
			local needInfo = if mood.Wants then Amenities.NeedInfo(mood.Wants :: string) else nil
			local wish = if needInfo then needInfo.Wish else nil
			if owner and owner:GetAttribute("VisitorWish") ~= wish then
				owner:SetAttribute("VisitorWish", wish)
			end
			-- Everything they'd like, for the HUD's expanding wish list.
			local wishes = wishList(data)
			if owner and owner:GetAttribute("VisitorWishes") ~= wishes then
				owner:SetAttribute("VisitorWishes", wishes)
			end
			-- Happy visitors tell their friends: more arrive, and more fit in the zoo.
			local word = Config.Visitors.WordOfMouth
			local h = mood.Happiness
			local rate = word.RateAtZero + (word.RateAtFull - word.RateAtZero) * h
			due = math.min(due + ZooRating.Compute(data) * rate / 60 * TICK, 2)
			local enclosures = 0
			for _ in data.Plots do
				enclosures += 1
			end
			local cap = Economy.VisitorCap(enclosures, #data.Areas)
			cap = math.max(4, math.floor(cap * (word.CapAtZero + (1 - word.CapAtZero) * h) + 0.5))
			if StoreVideo.On() then
				cap = math.min(cap, 28) -- filming (Studio only): busy, but not walking through each other
			end
			if owner and owner:GetAttribute("VisitorCap") ~= cap then
				owner:SetAttribute("VisitorCap", cap)
			end
			if due < 1 or #visitors >= cap then
				continue
			end
			-- Only start a new visitor when the car park entrance is clear.
			local start = Landmarks.VisitorIn[1]
			local clear = true
			for _, other in visitors do
				if (other.Pos - start).Magnitude < 5 then
					clear = false
				end
			end
			if clear then
				due -= 1
				spawnVisitor(templates[rng:NextInteger(1, #templates)], pickAreas(data))
			end
		end
	end)
end

return VisitorService
