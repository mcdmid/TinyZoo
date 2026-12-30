--!strict
-- Zookeeper Nikki, and the first-play objectives.
--
-- During the tutorial she waits in the car park. Once it's done she walks the zoo's paths:
-- she stands at the entrance for a while, then sometimes goes to check on an enclosure or
-- two (Config.Zookeeper). If the zoo's owner hasn't tried build mode after
-- Config.Zookeeper.BuildNudgeAfter seconds, she walks over and suggests it.
--
-- She greets a new player with Story.Intro, then each player with an unfinished objective
-- gets "Objective" (text) and "ObjectiveTarget" (a Vector3) attributes, which the client
-- shows at the top of the screen and as a sparkly trail along the path. Objectives, in order:
-- say hello to her (no banner: she greets you herself), build an enclosure, get an animal, buy the ticket office.
-- This service also keeps the "ZooRating" and "GatesOpen" attributes up to date.
--
-- Her model is built from blocks here. To use a Blender model instead, import a part named
-- "Zookeeper" into ReplicatedStorage > Assets (facing -Z like the other models).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local Amenities = require(Shared:WaitForChild("Amenities"))
local Story = require(Shared:WaitForChild("Story"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local PathGrid = require(Shared:WaitForChild("PathGrid"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local animalById: { [string]: AnimalCatalog.Animal } = {}
for _, a in AnimalCatalog do
	animalById[a.Id] = a
end
local Services = script.Parent
local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local PlotService = require(Services:WaitForChild("PlotService"))
local AnimalService = require(Services:WaitForChild("AnimalService"))
local ZooRating = require(Services:WaitForChild("ZooRating"))

local ZookeeperService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local dialogueRemote = remotes:WaitForChild("Dialogue") :: RemoteEvent
local dialogueDone = remotes:WaitForChild("DialogueDone") :: RemoteEvent
local buildOpened = remotes:WaitForChild("BuildOpened") :: RemoteEvent

local rng = Random.new()
local keeper: Model
local bubble: BillboardGui
local talkPrompt: ProximityPrompt
-- The dialogue each player was last sent, so only that one can be finished.
local talking: { [Player]: string } = {}
local lastObjective: { [Player]: string } = {}
local greeted: { [Player]: boolean } = {}
local joinedAt: { [Player]: number } = {}
local nudged: { [Player]: boolean } = {}
-- Enclosures with animals but no path beside them: when that was first seen, and whether
-- she has already been over to say so (Cam, 16 Dec round 4).
local pathlessSince: { [number]: number } = {}
local pathNudged: { [number]: boolean } = {}
local nudgeLines: { string }? = nil -- what she'll say when she gets to the player (default: BuildNudge)
local nudgeId = "NeedsPath" -- the dialogue id for nudgeLines
local landGrid: PathGrid.Grid? = nil
local landGridRev = -1

-- Model ------------------------------------------------------------------------

-- She's built like the visitors (one chunky head-body cube on tiny legs, arm nubs; see
-- blender/kit/animals.py visitor()), dressed as a zookeeper: khaki shirt and safari hat,
-- light brown skin and a black bob.
local SKIN = Color3.fromRGB(198, 142, 94)
local HAIR = Color3.fromRGB(30, 26, 31)
local SHIRT = Color3.fromRGB(196, 170, 112)
local SHIRT_D = Color3.fromRGB(176, 150, 94)
local GREEN = Color3.fromRGB(70, 122, 72)
local SHORTS = Color3.fromRGB(92, 128, 72)
local BOOTS = Color3.fromRGB(110, 74, 48)
local HAT = Color3.fromRGB(226, 202, 148)
local GOLD = Color3.fromRGB(255, 208, 77)
local DARK = Color3.fromRGB(43, 35, 48)
local BLUSH = Color3.fromRGB(226, 128, 112)
local WHITE = Color3.fromRGB(255, 255, 255)

-- Voxel boxes {x0, y0, z0, x1, y1, z1, colour} on the visitors' 16-voxel grid: x across,
-- y front (0) to back (16), z up. A voxel is 5/16 stud, so she's one block wide like them.
local VOXELS: { { any } } = {
	{ 4, 6, 0, 7, 10, 1, BOOTS }, { 9, 6, 0, 12, 10, 1, BOOTS },
	{ 4, 6, 1, 7, 10, 2, SHORTS }, { 9, 6, 1, 12, 10, 2, SHORTS },
	-- the cube: shirt below, head above
	{ 2, 4, 2, 14, 13, 8, SHIRT },
	{ 2, 3, 2, 14, 4, 7, SHIRT_D },
	{ 2, 3, 7, 14, 4, 8, GREEN }, -- collar
	{ 2, 4, 8, 14, 13, 14, HAIR },
	{ 3, 3, 8, 13, 4, 12, SKIN }, -- face
	{ 2, 3, 8, 3, 4, 14, HAIR }, { 13, 3, 8, 14, 4, 14, HAIR }, -- hair at the sides of her face
	{ 3, 3, 12, 13, 4, 14, HAIR }, -- straight fringe
	-- the bob flares out at the sides and back, down to her chin
	{ 1, 4, 7, 2, 13, 13, HAIR }, { 14, 4, 7, 15, 13, 13, HAIR }, { 2, 13, 7, 14, 14, 13, HAIR },
	-- face, one voxel proud
	{ 4, 2, 9, 6, 3, 11, DARK }, { 10, 2, 9, 12, 3, 11, DARK },
	-- eye shines sit a hair in front of the eyes (sharing the same space made them flicker)
	{ 5, 1.9, 10, 6, 2.9, 11, WHITE }, { 11, 1.9, 10, 12, 2.9, 11, WHITE },
	{ 3, 2, 8, 4, 3, 9, BLUSH }, { 12, 2, 8, 13, 3, 9, BLUSH },
	{ 7, 2, 8, 9, 3, 9, Color3.fromRGB(160, 90, 70) },
	-- shirt pocket and gold name badge
	{ 4, 2, 4, 7, 3, 6, GREEN }, { 9, 2, 5, 11, 3, 6, GOLD },
	-- arm nubs
	{ 1, 6, 4, 2, 10, 7, SHIRT }, { 1, 6, 3, 2, 10, 4, SKIN },
	{ 14, 6, 4, 15, 10, 7, SHIRT }, { 14, 6, 3, 15, 10, 4, SKIN },
	-- safari hat
	{ 0, 2, 14, 16, 15, 15, HAT },
	{ 3, 4, 15, 13, 12, 16, GREEN },
	{ 3, 4, 16, 13, 12, 18, HAT },
}
local VOXEL = 5 / 16

local BLOCKS: { { Name: string, Size: Vector3, At: Vector3, Color: Color3 } } = {}
for i, b in VOXELS do
	local x0, y0, z0, x1, y1, z1 = b[1], b[2], b[3], b[4], b[5], b[6]
	table.insert(BLOCKS, {
		Name = "Block" .. i,
		Size = Vector3.new(x1 - x0, z1 - z0, y1 - y0) * VOXEL,
		-- +X = her left, -Z = her front (y = 0 is the front of the grid)
		At = Vector3.new((x0 + x1) / 2 - 8, (z0 + z1) / 2, (y0 + y1) / 2 - 8) * VOXEL,
		Color = b[7],
	})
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

local function buildModel(): Model
	local model = Instance.new("Model")
	model.Name = "Zookeeper"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = true -- players bump into her rather than walk through
	root.Transparency = 1
	root.Size = Vector3.new(5, 5.6, 4) * SLIM
	root.CFrame = CFrame.new(0, 2.8, 0)
	root.PivotOffset = CFrame.new(0, -2.8, 0) -- pivot at her feet
	root.Parent = model
	model.PrimaryPart = root

	-- Every other part is welded to the root, so she walks by moving the root alone.
	local function attach(part: BasePart)
		part.Anchored = false
		part.Massless = true
		-- A Weld with a fixed offset (a WeldConstraint would lock in wherever the parts
		-- happen to be when the model reaches the workspace).
		local weld = Instance.new("Weld")
		weld.Part0 = root
		weld.Part1 = part
		weld.C0 = root.CFrame:ToObjectSpace(part.CFrame)
		weld.Parent = part
		part.Parent = model
	end
	local imported = AssetLibrary.Find("Zookeeper")
	if imported then
		local part = imported:Clone()
		part.CanCollide = false
		slim(part)
		part.CFrame = CFrame.new(0, part.Size.Y / 2, 0)
		attach(part)
	else
		for _, block in BLOCKS do
			local part = Instance.new("Part")
			part.Name = block.Name
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.Material = Enum.Material.SmoothPlastic
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.Color = block.Color
			part.Size = block.Size * SLIM
			part.CFrame = CFrame.new(block.At * SLIM)
			attach(part)
		end
	end
	return model
end

local function makeLabel(parent: Instance, text: string, height: number, offset: number, color: Color3): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "KeeperLabel" -- the client's HideUi looks for this name
	gui.Size = UDim2.new(0, 160, 0, height)
	gui.StudsOffsetWorldSpace = Vector3.new(0, offset, 0)
	gui.MaxDistance = 70
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeColor3 = Color3.fromRGB(92, 64, 51)
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = gui
	gui.Parent = parent
	return gui
end

-- Walking ------------------------------------------------------------------------

local GROUND = Landmarks.KeeperPosition.Y
-- From the car park, in through the exit turnstile (the visitors' way out, walked backwards).
local WAY_IN = {
	Landmarks.KeeperPosition,
	Vector3.new(3.75, GROUND, 36.25),
	Vector3.new(7.5, GROUND, 30), -- through the right-hand turnstile, beside the ticket office
	Vector3.new(7.5, GROUND, 18.125),
	Vector3.new(7.5, GROUND, 6.875),
	Vector3.new(0, GROUND, -2),
}
-- Her spot just inside the entrance, beside the path, watching visitors come in.
local ENTRANCE = Vector3.new(-12.5, GROUND, 2)
local ENTRANCE_LOOK = Vector3.new(0, GROUND, 10)

local pos = Landmarks.KeeperPosition
local look = Landmarks.KeeperLooksAt
local pauseUntil = 0 -- she stops while someone talks to her
local faceWhilePaused: Vector3? = nil
local WELCOME_HOLD = 25 -- longest (seconds) her welcome back holds up other windows
local nudgeFor: Player? = nil -- a player she's about to go and see
local resetting = false

-- walking: one of many steps, so only send it out Config.MoveSendRate times a second (each device
-- glides her in between: client SmoothMoves).
local sent = 0
local function pose(hop: number, walking: boolean?)
	local now = os.clock()
	if walking and now - sent < 1 / Config.MoveSendRate - 0.001 then
		return
	end
	sent = now
	local root = keeper.PrimaryPart :: BasePart
	local facing = Vector3.new(look.X, pos.Y, look.Z)
	if (facing - pos).Magnitude < 0.05 then
		facing = pos + Vector3.new(0, 0, -1)
	end
	root.CFrame = CFrame.lookAt(pos, facing) * CFrame.new(0, 2.8 + hop, 0)
end

local function key(p: Vector3): string
	return ("%d,%d"):format(math.floor(p.X + 0.5), math.floor(p.Z + 0.5))
end

-- The paths she can walk: the car park way in plus the visitors' paths of owned areas.
local function segments(): { { Vector3 } }
	local data = PlotService.ZooData()
	local owned = ZooAreas.Owned(if data then data.Areas else nil)
	local list = {}
	for i = 1, #WAY_IN - 1 do
		table.insert(list, { WAY_IN[i], WAY_IN[i + 1] })
	end
	for _, area in ZooAreas.List do
		if owned[area.Id] and area.Id == "Starter" then
			for i = 1, #area.Route - 1 do
				table.insert(list, { area.Route[i], area.Route[i + 1] })
			end
		end
	end
	return list
end

local function nearestOn(list: { { Vector3 } }, p: Vector3): ({ Vector3 }, Vector3)
	local best, bestQ, bestD = list[1], list[1][1], math.huge
	for _, seg in list do
		local a, b = seg[1], seg[2]
		local ab = b - a
		local t = if ab.Magnitude > 0 then math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
		local q = a + ab * t
		local d = (q - p).Magnitude
		if d < bestD then
			best, bestQ, bestD = seg, q, d
		end
	end
	return best, bestQ
end

local function currentGrid(): PathGrid.Grid?
	local rev = PlotService.LandRev()
	if rev ~= landGridRev then
		local state = PlotService.LandState()
		landGrid = if state then PathGrid.Build(state) else nil
		landGridRev = rev
	end
	return landGrid
end

local function inZoo(p: Vector3): boolean
	return p.Z < 26 and math.abs(p.X) < 215 and p.Z > -140
end

-- Points to walk from here to there along the paths (then straight to there).
local function route(from: Vector3, to: Vector3): { Vector3 }
	-- Inside the zoo she follows the real paths, like the visitors (the player lays most of them).
	local grid = currentGrid()
	if grid and inZoo(from) and inZoo(to) then
		local a, b = PathGrid.Nearest(grid, from), PathGrid.Nearest(grid, to)
		if a and b then
			local cells = PathGrid.RouteTo(grid, PathGrid.Reach(grid, a), b)
			if cells then
				local path = PathGrid.Smooth(grid, cells)
				table.insert(path, 1, from)
				table.insert(path, to)
				return path
			end
		end
	end
	local list = segments()
	local points: { [string]: Vector3 } = {}
	local links: { [string]: { string } } = {}
	local function link(a: Vector3, b: Vector3)
		local ka, kb = key(a), key(b)
		if ka == kb then
			return
		end
		points[ka], points[kb] = a, b
		links[ka] = links[ka] or {}
		links[kb] = links[kb] or {}
		table.insert(links[ka], kb)
		table.insert(links[kb], ka)
	end
	for _, seg in list do
		link(seg[1], seg[2])
	end
	local segFrom, qFrom = nearestOn(list, from)
	local segTo, qTo = nearestOn(list, to)
	link(qFrom, segFrom[1])
	link(qFrom, segFrom[2])
	link(qTo, segTo[1])
	link(qTo, segTo[2])
	if segFrom == segTo then
		link(qFrom, qTo)
	end
	points[key(qFrom)], points[key(qTo)] = qFrom, qTo
	-- Breadth-first search (the paths are a small tree).
	local start, goal = key(qFrom), key(qTo)
	local cameFrom: { [string]: string } = {}
	local seen = { [start] = true }
	local queue = { start }
	local head = 1
	while head <= #queue do
		local at = queue[head]
		head += 1
		if at == goal then
			break
		end
		for _, nextKey in links[at] or {} do
			if not seen[nextKey] then
				seen[nextKey] = true
				cameFrom[nextKey] = at
				table.insert(queue, nextKey)
			end
		end
	end
	local path = { to }
	local at: string? = goal
	while at do
		table.insert(path, 1, points[at])
		at = cameFrom[at]
	end
	table.insert(path, 1, from)
	return path
end

-- True while she should drop what she's doing (a player to go and see, or a data reset).
local function interrupted(): boolean
	return resetting or nudgeFor ~= nil
end

-- Walks along the points. Returns false if interrupted on the way.
local function walk(path: { Vector3 }, canInterrupt: boolean): boolean
	local speed = Config.Zookeeper.WalkSpeed
	local travelled = 0
	for _, target in path do
		while (target - pos).Magnitude > 0.1 do
			if canInterrupt and interrupted() then
				pose(0)
				return false
			end
			local dt = RunService.Heartbeat:Wait()
			if os.clock() < pauseUntil then
				if faceWhilePaused then
					look = faceWhilePaused
				end
				pose(0)
			else
				local to = target - pos
				local step = math.min(to.Magnitude, speed * dt)
				pos += to.Unit * step
				look = pos + to.Unit
				travelled += step
				pose(math.abs(math.sin(travelled * 1.2)) * 0.35, true)
			end
		end
	end
	pose(0)
	return true
end

-- Stands still for a while (facing lookAt). Returns false if interrupted.
local function rest(seconds: number, lookAt: Vector3): boolean
	local untilTime = os.clock() + seconds
	look = lookAt
	pose(0)
	while os.clock() < untilTime or os.clock() < pauseUntil do
		if interrupted() then
			return false
		end
		if os.clock() < pauseUntil and faceWhilePaused then
			look = faceWhilePaused
		else
			look = lookAt
		end
		pose(0)
		task.wait(0.2)
	end
	return true
end

local function between(range: { number }): number
	return rng:NextNumber(range[1], range[2])
end

-- Talking ------------------------------------------------------------------------

-- Shows the player a conversation with the zookeeper. id comes back in DialogueDone.
function ZookeeperService.Say(player: Player, id: string, lines: { string })
	local filled = {}
	for i, line in lines do
		filled[i] = if string.find(line, "%%s") then line:format(player.DisplayName) else line
	end
	talking[player] = id
	dialogueRemote:FireClient(player, id, Config.Zookeeper.Name, filled)
end

-- The current objective's key (see Story.Objectives) and where the trail should lead.
local function objectiveFor(player: Player): (string?, Vector3?)
	local data = PlayerData.Get(player)
	if not data or player ~= PlotService.GetOwner() then
		return nil, nil
	end
	if not data.MetKeeper then
		return "MeetKeeper", Landmarks.KeeperFront
	end
	local builtPlot: number? = nil
	local animals = 0
	for plot in ZooPlots.Centres do
		if data.Plots[tostring(plot)] then
			builtPlot = builtPlot or plot
			animals += AnimalService.Count(plot)
		end
	end
	if not builtPlot then
		return "BuildPen", Landmarks.PlotFront(1)
	end
	if animals == 0 then
		return "GetAnimal", Landmarks.PlotFront(builtPlot)
	end
	if not data.TicketOffice then
		return "TicketOffice", Landmarks.TicketWindow
	end
	return nil, nil
end

-- A friendly chat (Story.Talk): a hello, one topic about Nikki or the zoo, sometimes a goodbye.
-- Doesn't repeat the last few topics.
local lastTalk: { [Player]: number } = {}
local recentTopics: { [Player]: { string } } = {}

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function chatLines(player: Player, data: PlayerData.Data): { string }
	local T = Story.Talk
	local name = player.DisplayName
	local lines: { string } = {}
	local now = os.clock()
	local again = lastTalk[player] ~= nil and now - (lastTalk[player] :: number) < 120
	lastTalk[player] = now
	table.insert(lines, (pick(if again then T.Again else T.Hello)):format(name))

	-- What's true about the zoo right now, as topics with their filled-in lines.
	local topics: { { Key: string, Lines: { string } } } = {}
	local function add(key: string, set: { { string } }, ...: any)
		local chosen = pick(set)
		local args = { ... }
		local filled = {}
		for i, line in chosen do
			local count = select(2, string.gsub(line, "%%s", ""))
			if count > 0 then
				local use = {}
				for _ = 1, count do
					table.insert(use, table.remove(args, 1) or "")
				end
				filled[i] = string.format(line, table.unpack(use))
			else
				filled[i] = line
			end
		end
		table.insert(topics, { Key = key, Lines = filled })
	end
	for _, m in T.Musings do
		table.insert(topics, { Key = "Muse:" .. m[1], Lines = m })
	end
	if os.date("!*t").month == 12 then
		for _, m in T.Winter do
			table.insert(topics, { Key = "Winter:" .. m[1], Lines = m })
		end
	end
	local animals = data.Animals or {}
	if #animals > 0 then
		local newest = animalById[animals[#animals].Id]
		if newest then
			add("Newest", T.Newest, newest.Name)
		end
		local best, bestRank = nil, 0
		for _, a in animals do
			local rank = table.find(Config.Rarities, a.Rarity) or 0
			if rank > bestRank then
				best, bestRank = a, rank
			end
		end
		local rare = if best then animalById[best.Id] else nil
		if rare and bestRank >= 3 then
			add("Rarest", T.Rarest, rare.Name, string.lower(best and best.Rarity or ""))
		end
		if #animals >= 3 then
			add("Count", T.Count, tostring(#animals), tostring(#animals))
		end
	end
	local pens = 0
	for _, saved in data.Plots or {} do
		pens += if saved.JoinedTo then 0 else 1 -- a combined enclosure is one
	end
	if pens >= 2 then
		add("Enclosures", T.Enclosures, tostring(pens))
	end
	if data.TicketOffice then
		add("Visitors", T.Visitors)
		local hasToilet = false
		for _, a in data.Amenities or {} do
			if string.find(string.lower(a.K), "toilet") then
				hasToilet = true
			end
		end
		if not hasToilet then
			add("NoToilets", T.NoToilets, name)
		end
		if ZooRating.Compute(data) >= Config.Zookeeper.BusyRating then
			add("Busy", T.Busy)
		end
	else
		add("NoVisitors", T.NoVisitors)
	end
	if (data.Likes or 0) >= 1 then
		add("Likes", T.Likes, tostring(data.Likes))
	end
	if #(data.Stamps or {}) >= 1 then
		add("Stamps", T.Stamps, tostring(#data.Stamps))
	end

	-- Zoo topics come up a bit more often than musings; skip the last few she used.
	local recent = recentTopics[player] or {}
	recentTopics[player] = recent
	local pool = {}
	for _, t in topics do
		if not table.find(recent, t.Key) then
			table.insert(pool, t)
			if string.sub(t.Key, 1, 5) ~= "Muse:" then
				table.insert(pool, t)
			end
		end
	end
	if #pool == 0 then
		pool = topics
	end
	local topic = pick(pool)
	table.insert(recent, topic.Key)
	if #recent > 6 then
		table.remove(recent, 1)
	end
	for _, line in topic.Lines do
		table.insert(lines, line)
	end
	if not again and rng:NextNumber() < 0.5 then
		table.insert(lines, (pick(T.Bye)):format(name))
	end
	return lines
end

local function onTalk(player: Player)
	-- Stop and turn to face them.
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		faceWhilePaused = hrp.Position
		pauseUntil = os.clock() + 8
	end
	local owner = PlotService.GetOwner()
	if player ~= owner then
		local name = PlotService.ZooName()
		PlotService.Notify(player, if name then ("This is %s's zoo."):format(name) else "Loading the zoo...")
		return
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	if not data.MetKeeper then
		ZookeeperService.Say(player, "Intro", Story.Intro)
		return
	end
	local key = objectiveFor(player)
	local hint = if key then Story.Hints[key] else nil
	if hint then
		ZookeeperService.Say(player, "Hint", hint)
	else
		ZookeeperService.Say(player, "Chat", chatLines(player, data))
	end
end

local function onDialogueDone(player: Player, id: unknown)
	if type(id) ~= "string" or talking[player] ~= id then
		return
	end
	talking[player] = nil
	local data = PlayerData.Get(player)
	if id == "Intro" and data then
		data.MetKeeper = true
	elseif id == "WelcomeBack" then
		player:SetAttribute("WelcomingBack", nil)
	end
end

-- Greets a returning keeper with what the zoo made while they were away (OfflineEarnings).
-- The WelcomingBack attribute holds back other windows until they've read it.
function ZookeeperService.WelcomeBack(player: Player, lines: { string })
	player:SetAttribute("WelcomingBack", true)
	task.delay(WELCOME_HOLD, function()
		player:SetAttribute("WelcomingBack", nil)
	end)
	task.spawn(function()
		while player.Parent and not player.Character do
			task.wait(0.2)
		end
		-- She waits where she is and turns to them, rather than setting off on her rounds.
		local character = player.Character
		local hrp = character and character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if hrp then
			faceWhilePaused = hrp.Position
			pauseUntil = os.clock() + Config.Zookeeper.GreetDelay + 8
		end
		task.wait(Config.Zookeeper.GreetDelay)
		while player.Parent and talking[player] ~= nil do
			task.wait(0.5)
		end
		if player.Parent then
			ZookeeperService.Say(player, "WelcomeBack", lines)
		end
	end)
end

-- Says hello to a new player a moment after they first appear in the car park.
local function tryGreet(player: Player)
	if greeted[player] or not player.Character then
		return
	end
	greeted[player] = true
	task.delay(Config.Zookeeper.GreetDelay, function()
		if player.Parent and talking[player] == nil then
			ZookeeperService.Say(player, "Intro", Story.Intro)
		end
	end)
end

-- Her day --------------------------------------------------------------------------

local function ownerReady(): (Player?, PlayerData.Data?)
	local owner = PlotService.GetOwner()
	local data = PlotService.ZooData()
	if owner and data and PlayerData.TutorialDone(data) then
		return owner, data
	end
	return nil, nil
end

-- Built plots with animals in, for her to check on.
local function plotsWithAnimals(): { number }
	local list = {}
	for plot in ZooPlots.Centres do
		if PlotService.GetPlot(plot) and AnimalService.Count(plot) > 0 then
			table.insert(list, plot)
		end
	end
	return list
end

local function goTo(target: Vector3): boolean
	return walk(route(pos, target), true)
end

-- Walks over to the player and suggests building.
local function visitForNudge(player: Player)
	nudgeFor = nil
	for _ = 1, 2 do
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp or not player.Parent then
			return
		end
		local at = Vector3.new(hrp.Position.X, GROUND, hrp.Position.Z)
		if (at - pos).Magnitude < 8 then
			break
		end
		-- Stop a few studs short of them.
		local path = route(pos, at)
		local last = path[#path]
		local before = path[#path - 1] or pos
		if (last - before).Magnitude > 5 then
			path[#path] = last + (before - last).Unit * 5
		else
			table.remove(path)
		end
		walk(path, false)
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		look = hrp.Position
		pose(0)
	end
	local lines = nudgeLines
	nudgeLines = nil
	if player.Parent and talking[player] == nil then
		if lines then
			ZookeeperService.Say(player, nudgeId, lines)
		else
			ZookeeperService.Say(player, "BuildNudge", Story.BuildNudge)
		end
		player:SetAttribute("BuildHint", true)
	end
	pauseUntil = os.clock() + 6
	faceWhilePaused = if hrp then hrp.Position else nil
	rest(6, look)
end

-- Her routine, forever: car park during the tutorial, then entrance and enclosure visits.
local function brain()
	local atCarPark = true
	while true do
		if resetting then
			resetting = false
			atCarPark = true
			nudgeFor = nil
			pos = Landmarks.KeeperPosition
			look = Landmarks.KeeperLooksAt
			pose(0)
		end
		local owner = ownerReady()
		if not owner then
			if not atCarPark then
				walk(route(pos, Landmarks.KeeperPosition), true)
				atCarPark = (pos - Landmarks.KeeperPosition).Magnitude < 0.5
				look = Landmarks.KeeperLooksAt
				pose(0)
			end
			task.wait(1)
		elseif nudgeFor then
			atCarPark = false
			visitForNudge(nudgeFor :: Player)
		else
			atCarPark = false
			if goTo(ENTRANCE) and rest(between(Config.Zookeeper.EntranceWait), ENTRANCE_LOOK) then
				if rng:NextNumber() < Config.Zookeeper.CheckChance then
					local plots = plotsWithAnimals()
					for _ = 1, math.min(#plots, rng:NextInteger(1, 2)) do
						local plot = table.remove(plots, rng:NextInteger(1, #plots)) :: number
						if not goTo(Landmarks.PlotFront(plot)) then
							break
						end
						local centre = ZooPlots.Centres[plot]
						if not centre or not rest(between(Config.Zookeeper.CheckWait), centre) then
							break
						end
					end
				end
			end
		end
	end
end

-- Can this player afford a decor piece, and is there an enclosure with room for one?
local function canBuild(data: PlayerData.Data): boolean
	local cheapest = math.huge
	for _, price in Config.Decor.PriceByKind do
		if price > 0 then
			cheapest = math.min(cheapest, price)
		end
	end
	if data.Coins < cheapest then
		return false
	end
	for _, saved in data.Plots do
		if #(saved.Decor or {}) < Config.Decor.MaxPieces then
			return true
		end
	end
	return false
end

local function checkNudge(player: Player)
	if nudged[player] or nudgeFor or player ~= PlotService.GetOwner() then
		return
	end
	local data = PlayerData.Get(player)
	local since = joinedAt[player]
	if not data or not since or data.UsedBuild or not PlayerData.TutorialDone(data) then
		return
	end
	if os.clock() - since < Config.Zookeeper.BuildNudgeAfter or talking[player] ~= nil or not canBuild(data) then
		return
	end
	nudged[player] = true
	nudgeFor = player
end

-- Objectives and rating ------------------------------------------------------------------

local function setAttr(player: Player, name: string, value: any)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- An enclosure can't earn without a path beside it. After a while with animals in and no
-- path, she goes over to the player to say so (once per enclosure, until it gets a path).
local function checkPaths(owner: Player, data: PlayerData.Data)
	local grid = currentGrid()
	if not grid then
		return
	end
	local now = os.clock()
	for k, saved in data.Plots do
		local plot = tonumber(k)
		local centre = if plot then ZooPlots.Centres[plot] else nil
		if plot and centre and saved.At then
			local hasPath = #PathGrid.PlotViewCells(grid, plot) > 0
			if hasPath or #saved.Animals == 0 then
				pathlessSince[plot] = nil
				if hasPath then
					pathNudged[plot] = nil
				end
			elseif not pathlessSince[plot] then
				pathlessSince[plot] = now
			elseif not pathNudged[plot] and now - pathlessSince[plot] >= Config.Land.NoPathNudgeAfter
				and nudgeFor == nil and talking[owner] == nil and PlayerData.TutorialDone(data) then
				pathNudged[plot] = true
				local pen = PenCatalog.ById[saved.Pen]
				local lines = table.clone(Story.NeedsPath)
				lines[1] = lines[1]:format("%s", if pen then pen.Name else "new enclosure")
				nudgeLines = lines
				nudgeId = "NeedsPath"
				nudgeFor = owner
			end
		end
	end
	for plot in pathlessSince do
		if not data.Plots[tostring(plot)] then
			pathlessSince[plot] = nil
			pathNudged[plot] = nil
		end
	end
end

-- The first time visitors' happiness drops because there are no toilets, she walks over and
-- tells the player about the Build menu's buildings (once ever, Data.Tips.Toilets).
local function checkToilets(owner: Player, data: PlayerData.Data)
	if data.Tips.Toilets or nudgeFor ~= nil or talking[owner] ~= nil or not PlayerData.TutorialDone(data) then
		return
	end
	local happiness = owner:GetAttribute("Happiness")
	if type(happiness) ~= "number" or happiness >= 100 then
		return
	end
	for _, item in data.Amenities do
		local kind = Amenities.ById[item.K]
		if kind and kind.Need == "Toilet" then
			return
		end
	end
	local need = Amenities.NeedInfo("Toilet")
	if not need or owner:GetAttribute("VisitorWish") ~= need.Wish then
		return
	end
	data.Tips.Toilets = true
	nudgeLines = Story.ToiletTip
	nudgeId = "ToiletTip"
	nudgeFor = owner
end

-- Feature tips (Cam, 17 Dec): after the tutorial she tells each keeper about the daily
-- gift, then the passport a few minutes later, and about Auto-roll once they've spun a lot
-- in one go. Each tip is given once ever (Data.Tips.Gift / Passport / AutoRoll), and only
-- after she's been quiet for a while, so she doesn't chatter.
local quietSince = os.clock()
local giftTipAt = 0
local function checkFeatureTips(owner: Player, data: PlayerData.Data)
	if nudgeFor ~= nil or talking[owner] ~= nil or not PlayerData.TutorialDone(data) or not data.TicketOffice then
		quietSince = os.clock()
		return
	end
	if os.clock() - quietSince < Config.Zookeeper.TipQuietSeconds then
		return
	end
	local lines, id = nil, ""
	if not data.Tips.Gift and owner:GetAttribute("GiftReady") == true then
		lines, id = Story.GiftTip, "GiftTip"
		data.Tips.Gift = true
		giftTipAt = os.clock()
	elseif not data.Tips.Passport and (data.Tips.Gift and os.clock() - giftTipAt >= Config.Zookeeper.PassportTipAfter) then
		lines, id = Story.PassportTip, "PassportTip"
		data.Tips.Passport = true
	elseif not data.Tips.AutoRoll and ((owner:GetAttribute("SessionSpins") :: number?) or 0) >= Config.Zookeeper.AutoRollTipSpins then
		lines, id = Story.AutoRollTip, "AutoRollTip"
		data.Tips.AutoRoll = true
	end
	if lines then
		nudgeLines = lines
		nudgeId = id
		nudgeFor = owner
		quietSince = os.clock()
	end
end

local function update()
	local owner = PlotService.GetOwner()
	local ownerData = PlotService.ZooData()
	if owner and ownerData then
		checkPaths(owner, ownerData)
		checkToilets(owner, ownerData)
		if not PlotService.IsTour() then
			checkFeatureTips(owner, ownerData)
		end
	end
	local rating = if ownerData then ZooRating.Compute(ownerData) else 0
	local open = ownerData ~= nil and ownerData.TicketOffice
	local someoneToMeet = false

	for _, player in Players:GetPlayers() do
		setAttr(player, "ZooRating", rating)
		setAttr(player, "GatesOpen", open)
		local key, target = objectiveFor(player)
		-- No banner or trail for meeting Nikki: she walks up and greets you as soon as you
		-- arrive, so the first objective you see is building an enclosure.
		local shown = key ~= nil and key ~= "MeetKeeper"
		setAttr(player, "Objective", if shown and key then Story.Objectives[key] else nil)
		setAttr(player, "ObjectiveTarget", if shown then target else nil)
		if key == "MeetKeeper" then
			someoneToMeet = true
			tryGreet(player)
		end
		checkNudge(player)

		-- Once the first animal has moved in, she tells you about the ticket office.
		local before = lastObjective[player]
		lastObjective[player] = key or ""
		if before == "GetAnimal" and key == "TicketOffice" then
			task.delay(1.5, function()
				if player.Parent then
					ZookeeperService.Say(player, "FirstAnimal", Story.FirstAnimal)
				end
			end)
		end
	end
	bubble.Enabled = someoneToMeet
	-- No "Talk" prompt while she still has to greet you (she walks up and talks first),
	-- or while a conversation is open.
	talkPrompt.Enabled = not someoneToMeet and next(talking) == nil
end

function ZookeeperService.Start()
	keeper = buildModel()
	pose(0)

	local root = keeper.PrimaryPart :: BasePart
	makeLabel(root, Config.Zookeeper.Name, 30, 3.6, Color3.fromRGB(255, 248, 231))
	bubble = makeLabel(root, "!", 54, 5.6, Color3.fromRGB(255, 214, 90))
	bubble.Size = UDim2.new(0, 54, 0, 54)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = Config.Zookeeper.Name
	prompt.ActionText = "Talk"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = root
	prompt.Triggered:Connect(onTalk)
	talkPrompt = prompt

	keeper.Parent = Workspace

	dialogueDone.OnServerEvent:Connect(onDialogueDone)
	buildOpened.OnServerEvent:Connect(function(player: Player)
		local data = PlayerData.Get(player)
		if data then
			data.UsedBuild = true
		end
		player:SetAttribute("BuildHint", nil)
	end)
	local function joined(player: Player)
		joinedAt[player] = os.clock()
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		talking[player] = nil
		lastTalk[player] = nil
		recentTopics[player] = nil
		lastObjective[player] = nil
		greeted[player] = nil
		joinedAt[player] = nil
		nudged[player] = nil
		if nudgeFor == player then
			nudgeFor = nil
		end
	end)
	task.spawn(brain)

	task.spawn(function()
		while true do
			update()
			task.wait(0.5)
		end
	end)
end

-- After a data reset (Studio), so she greets the player again.
function ZookeeperService.Reset(player: Player)
	resetting = true
	table.clear(pathlessSince)
	table.clear(pathNudged)
	nudgeLines = nil
	nudged[player] = nil
	joinedAt[player] = os.clock()
	player:SetAttribute("BuildHint", nil)
	greeted[player] = nil
	talking[player] = nil
	lastObjective[player] = nil
end

return ZookeeperService
