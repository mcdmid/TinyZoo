--!strict
-- Visitors arrive in the car park, walk under the arch, pay at the ticket booth, stroll
-- past the Garden pen (stopping to watch the animals and tip), then head home.
-- Prototype: every player in the server gets the coins.

local Players = game:GetService("Players")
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
local CoinPop = require(Services:WaitForChild("CoinPop"))

local VisitorService = {}

type Visitor = { Part: BasePart, Pos: Vector3, Heading: Vector3, Moving: boolean }

local visitors: { Visitor } = {}
local rng = Random.new()
local folder: Folder

local function payAll(amount: number, from: BasePart)
	if amount <= 0 then
		return
	end
	for _, player in Players:GetPlayers() do
		PlayerData.AddCoins(player, amount)
	end
	CoinPop.Show(from, amount)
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

local function watchAnimals(v: Visitor, spot: { Stand: Vector3, LookAt: Vector3 })
	faceAndWait(v, spot.LookAt, Config.Visitors.LookSeconds)
	local best = 0
	for _, animal in AnimalService.GetAnimals() do
		local d = Vector3.new(animal.Position.X - spot.LookAt.X, 0, animal.Position.Z - spot.LookAt.Z).Magnitude
		if d < 16 then
			best = math.max(best, Config.Visitors.TipByRarity[animal.Rarity] or 0)
		end
	end
	payAll(best, v.Part)
end

local function viewSpotAt(p: Vector3): { Stand: Vector3, LookAt: Vector3 }?
	for _, spot in MapLayout.ViewSpots do
		if (spot.Stand - p).Magnitude < 0.5 then
			return spot
		end
	end
	return nil
end

local function runVisitor(v: Visitor)
	-- In: car park to the ticket window, then pay.
	for _, p in MapLayout.VisitorIn do
		walkTo(v, p)
	end
	faceAndWait(v, v.Pos + Vector3.new(0, 0, -5), 1.2)
	payAll(Config.Visitors.EntryFee, v.Part)

	-- Tour and out, stopping at each view spot.
	for _, list in { MapLayout.VisitorTour, MapLayout.VisitorOut } do
		for _, p in list do
			walkTo(v, p)
			local spot = viewSpotAt(p)
			if spot then
				watchAnimals(v, spot)
			end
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
	task.spawn(function()
		local ok, err = pcall(runVisitor, v)
		if not ok then
			warn("[VisitorService] " .. tostring(err))
		end
		local i = table.find(visitors, v)
		if i then
			table.remove(visitors, i)
		end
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

	task.spawn(function()
		while true do
			-- Only start a new visitor when the car park entrance is clear.
			local start = MapLayout.VisitorIn[1]
			local clear = true
			for _, other in visitors do
				if (other.Pos - start).Magnitude < 5 then
					clear = false
				end
			end
			if clear and #visitors < Config.Visitors.MaxVisitors then
				spawnVisitor(template :: BasePart)
			end
			task.wait(Config.Visitors.SpawnEvery)
		end
	end)
end

return VisitorService
