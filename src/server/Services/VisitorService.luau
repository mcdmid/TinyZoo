--!strict
-- Visitors arrive in the car park, walk under the arch, pay the entrance fee at the ticket
-- office, stroll round the plots (stopping at each enclosure with animals and paying a viewing
-- fee for every animal in it, more for rarer ones), then head home. The zoo's owner gets the
-- coins. Visitors only come once the ticket office is built, and the zoo rating is how many
-- arrive each minute (see ZooRating).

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
local ZooRating = require(Services:WaitForChild("ZooRating"))
local CoinPop = require(Services:WaitForChild("CoinPop"))
local EconomyLog = require(Services:WaitForChild("EconomyLog"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))

local VisitorService = {}

type Visitor = { Part: BasePart, Pos: Vector3, Heading: Vector3, Moving: boolean }
-- A point on the tour. Plot is set where visitors stop to watch that plot's enclosure.
type Stop = { Pos: Vector3, Plot: number? }

local visitors: { Visitor } = {}
local rng = Random.new()
local folder: Folder
local tour: { Stop } = {}

local function payOwner(amount: number, from: BasePart, reason: string)
	local owner = PlotService.GetOwner()
	if amount <= 0 or not owner then
		return
	end
	PlayerData.AddCoins(owner, amount, reason)
	CoinPop.Show(from, amount)
end

-- The tour (VisitorTour then VisitorOut), with a viewing stop added on the path at the point
-- nearest to each plot.
local function buildTour(): { Stop }
	local points = {}
	for _, list in { MapLayout.VisitorTour, MapLayout.VisitorOut } do
		for _, p in list do
			table.insert(points, p)
		end
	end
	-- For each plot, the nearest point on the path to the middle of its path-side edge.
	type Extra = { T: number, Stop: Stop }
	local extra: { [number]: { Extra } } = {}
	for plot in MapLayout.Plots do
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
	local centre = (MapLayout.Plots[plot].Min + MapLayout.Plots[plot].Max) / 2
	faceAndWait(v, Vector3.new(centre.X, v.Pos.Y, centre.Z), Config.Visitors.LookSeconds)
	local fee = 0
	for _, animal in AnimalService.GetPenAnimals(plot) do
		fee += Config.Visitors.ViewFeeByRarity[animal.Rarity] or 0
	end
	payOwner(fee, v.Part, "ViewFee")
end

local function runVisitor(v: Visitor)
	-- In: car park to the ticket window, then pay the entrance fee.
	for _, p in MapLayout.VisitorIn do
		walkTo(v, p)
	end
	faceAndWait(v, Landmarks.TicketOffice, 1.2)
	payOwner(Config.Visitors.EntryFee, v.Part, "EntryFee")

	-- Round the zoo and out, stopping at each enclosure.
	for _, stop in tour do
		walkTo(v, stop.Pos)
		if stop.Plot then
			watchPlot(v, stop.Plot)
		end
	end
end

local function spawnVisitor(template: BasePart)
	local part = template:Clone()
	part.Anchored = true
	part.CanCollide = false
	local start = MapLayout.VisitorIn[1]
	local v: Visitor = { Part = part, Pos = start, Heading = Vector3.new(0, 0, -1), Moving = false }
	setCFrame(v, 0)
	part.Parent = folder
	table.insert(visitors, v)
	local owner = PlotService.GetOwner()
	if owner then
		EconomyLog.Count(owner, "Visitor")
		EconomyLog.Milestone(owner, "FirstVisitor")
	end
	EconomyLog.SetVisitorsNow(#visitors)
	task.spawn(function()
		local ok, err = pcall(runVisitor, v)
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

	tour = buildTour()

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
			due = math.min(due + ZooRating.Compute(data) / 60 * TICK, 2)
			if due < 1 or #visitors >= Config.Visitors.MaxVisitors then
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
				spawnVisitor(template :: BasePart)
			end
		end
	end)
end

return VisitorService
