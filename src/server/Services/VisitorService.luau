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
local Config = require(Shared:WaitForChild("Config"))
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local Services = script.Parent
local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local AnimalService = require(Services:WaitForChild("AnimalService"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local PlotService = require(Services:WaitForChild("PlotService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local ZooRating = require(Services:WaitForChild("ZooRating"))
local CoinPop = require(Services:WaitForChild("CoinPop"))
local EconomyLog = require(Services:WaitForChild("EconomyLog"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Economy = require(Shared:WaitForChild("Economy"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local VisitorLines = require(Shared:WaitForChild("VisitorLines"))

local VisitorService = {}

type Visitor = { Part: BasePart, Pos: Vector3, Heading: Vector3, Moving: boolean }
-- A point on the tour. Plot is set where visitors stop to watch that plot's enclosure.
type Stop = { Pos: Vector3, Plot: number? }

local visitors: { Visitor } = {}
local rng = Random.new()
local folder: Folder
local tours: { [string]: { Stop } } = {} -- by the areas walked, e.g. "North,Starter"
local mood: Amenities.Mood = Amenities.Mood({}, 0)

-- scaled: multiply by the visitors' happiness (fees, not snacks).
local function payOwner(amount: number, from: BasePart, reason: string, scaled: boolean?)
	local owner = PlotService.GetOwner()
	if amount <= 0 or not owner then
		return
	end
	if scaled then
		amount = math.max(1, math.floor(amount * mood.Pay + 0.5))
	end
	PlayerData.AddCoins(owner, amount, reason)
	CoinPop.Show(from, amount)
end

-- The highest zone with an enclosure built (snack prices grow with the zoo).
local function topZone(): string
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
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

-- The walk round some areas (ZooAreas.Tour), with a viewing stop added on the path at the
-- point nearest to each of their plots.
local function buildTour(areas: { [string]: boolean }): { Stop }
	local points = ZooAreas.Tour(areas)
	-- Plots along this walk: those in the areas walked through.
	local plots = {}
	for plot, area in ZooPlots.Area do
		if areas[area] then
			table.insert(plots, plot)
		end
	end
	-- For each plot, the nearest point on the path to the middle of its path-side edge.
	type Extra = { T: number, Stop: Stop }
	local extra: { [number]: { Extra } } = {}
	for _, plot in plots do
		local edge = Landmarks.PlotEdge(plot)
		local bestDist, bestSeg, bestT, bestPos = math.huge, 1, 0, points[1]
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local ab = b - a
			local t = if ab.Magnitude > 0 then math.clamp((edge - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
			local pos = a + ab * t
			local d = (Vector3.new(edge.X, pos.Y, edge.Z) - pos).Magnitude
			if d < bestDist - 0.01 then
				bestDist, bestSeg, bestT, bestPos = d, i, t, pos
			end
		end
		local list = extra[bestSeg] or {}
		extra[bestSeg] = list
		table.insert(list, { T = bestT, Stop = { Pos = bestPos, Plot = plot } })
	end
	local result: { Stop } = {}
	for i, p in points do
		table.insert(result, { Pos = p })
		local list = extra[i]
		if list then
			table.sort(list, function(x: Extra, y: Extra)
				return x.T < y.T
			end)
			for _, e in list do
				table.insert(result, e.Stop)
			end
		end
	end
	return result
end

-- A walk for a new visitor: the starter area and up to ExtraAreasPerVisit other bought areas.
local function pickTour(data: PlayerData.Data): { Stop }
	local others = {}
	for _, id in data.Areas do
		if id ~= "Starter" and ZooAreas.ById[id] then
			table.insert(others, id)
		end
	end
	local set: { [string]: boolean } = { Starter = true }
	local ids: { string } = { "Starter" }
	for _ = 1, math.min(Config.Visitors.ExtraAreasPerVisit, #others) do
		local id = table.remove(others, rng:NextInteger(1, #others)) :: string
		set[id] = true
		table.insert(ids, id)
	end
	table.sort(ids)
	local key = table.concat(ids, ",")
	local tour = tours[key]
	if not tour then
		tour = buildTour(set)
		tours[key] = tour
	end
	return tour
end

local function setCFrame(v: Visitor, hop: number)
	local h = v.Part.Size.Y / 2
	local yaw = math.atan2(v.Heading.X, v.Heading.Z) + Config.ModelFacingYaw
	v.Part.CFrame = CFrame.new(v.Pos.X, v.Pos.Y + h + hop, v.Pos.Z) * CFrame.Angles(0, yaw, 0)
end

-- True if another visitor walking the same way is just ahead.
local function queued(v: Visitor, dir: Vector3): boolean
	for _, other in visitors do
		if other ~= v then
			local offset = other.Pos - v.Pos
			local dist = offset.Magnitude
			if dist < 4.5 and dist > 0.01 and offset.Unit:Dot(dir) > 0.6 and other.Heading:Dot(dir) > 0.3 then
				return true
			end
		end
	end
	return false
end

local function walkTo(v: Visitor, target: Vector3)
	local cfg = Config.Visitors
	local phase = rng:NextNumber(0, math.pi)
	while true do
		local offset = target - v.Pos
		local dist = offset.Magnitude
		if dist < 0.05 then
			break
		end
		local dir = offset.Unit
		local turned = v.Heading:Lerp(dir, 0.25)
		v.Heading = if turned.Magnitude > 0.01 then turned.Unit else dir
		local dt = RunService.Heartbeat:Wait()
		if queued(v, dir) then
			v.Moving = false
			setCFrame(v, 0)
		else
			v.Moving = true
			v.Pos += dir * math.min(dist, cfg.WalkSpeed * dt)
			phase += dt * cfg.WalkSpeed * 2.4
			setCFrame(v, math.abs(math.sin(phase)) * cfg.HopHeight)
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

-- Stops to watch a plot's animals, then pays the viewing fee for each one.
local function watchPlot(v: Visitor, plot: number)
	local animals = AnimalService.GetPenAnimals(plot)
	if #animals == 0 then
		return
	end
	local centre = ZooPlots.Centres[plot]
	faceAndWait(v, Vector3.new(centre.X, v.Pos.Y, centre.Z), Config.Visitors.LookSeconds)
	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	local zone = if pen then pen.Zone else "01_Garden"
	local fee = 0
	local rare = false
	for _, animal in AnimalService.GetPenAnimals(plot) do
		fee += Economy.ViewFee(animal.Rarity, zone)
		rare = rare or animal.Rarity == "Rare" or animal.Rarity == "Epic" or animal.Rarity == "Legendary"
	end
	if rng:NextNumber() < Config.Visitors.Chatter.WatchChance then
		say(v.Part, pickLine(if rare and rng:NextNumber() < 0.6 then VisitorLines.Rare else VisitorLines.Watch))
	end
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
	if data then
		fee *= UpgradeService.BoostFor(data, plot)
	end
	payOwner(fee, v.Part, "ViewFee", true)
end

local function runVisitor(v: Visitor, tour: { Stop })
	-- In: car park to the ticket window, then pay the entrance fee.
	for _, p in MapLayout.VisitorIn do
		walkTo(v, p)
	end
	faceAndWait(v, Landmarks.TicketOffice, 1.2)
	payOwner(Config.Visitors.EntryFee, v.Part, "EntryFee", true)

	-- Round the zoo and out, stopping at each enclosure. Halfway round, if there's a snack
	-- stall or ice cream cart free, they buy a treat.
	local snackAt = math.max(1, math.floor(#tour / 2))
	for i, stop in tour do
		walkTo(v, stop.Pos)
		if stop.Plot then
			watchPlot(v, stop.Plot)
		end
		if i == snackAt and rng:NextNumber() < mood.SnackShare then
			local price = Economy.Nice(Config.Amenities.SnackInViewFees * Economy.ViewFee("Common", topZone()))
			payOwner(price, v.Part, "Snack")
		end
	end
end

local function spawnVisitor(template: BasePart, tour: { Stop })
	local part = template:Clone()
	part.Anchored = true
	part.CanCollide = false
	local start = MapLayout.VisitorIn[1]
	local v: Visitor = { Part = part, Pos = start, Heading = Vector3.new(0, 0, -1), Moving = false }
	setCFrame(v, 0)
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
		local ok, err = pcall(runVisitor, v, tour)
		if not ok then
			warn("[VisitorService] " .. tostring(err))
		end
		local i = table.find(visitors, v)
		if i then
			table.remove(visitors, i)
		end
		EconomyLog.SetVisitorsNow(#visitors)
		part:Destroy()
	end)
end

function VisitorService.Start()
	local template = AssetLibrary.Get("Visitor")
	if not template then
		return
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
			local data = if owner then PlayerData.Get(owner) else nil
			if not (data and data.TicketOffice) then
				due = 1 -- so the first visitor walks in as soon as the gates open
				continue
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
			due = math.min(due + ZooRating.Compute(data) / 60 * TICK, 2)
			local enclosures = 0
			for _ in data.Plots do
				enclosures += 1
			end
			if due < 1 or #visitors >= Economy.VisitorCap(enclosures, #data.Areas) then
				continue
			end
			-- Only start a new visitor when the car park entrance is clear.
			local start = MapLayout.VisitorIn[1]
			local clear = true
			for _, other in visitors do
				if (other.Pos - start).Magnitude < 5 then
					clear = false
				end
			end
			if clear then
				due -= 1
				spawnVisitor(template :: BasePart, pickTour(data))
			end
		end
	end)
end

return VisitorService
