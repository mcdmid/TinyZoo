--!strict
-- The zookeeper in the car park, and the first-play objectives.
--
-- She greets a new player with Story.Intro, then each player with an unfinished objective
-- gets "Objective" (text) and "ObjectiveTarget" (a Vector3) attributes, which the client
-- shows at the top of the screen and as a sparkly trail along the path. Objectives, in order:
-- say hello to her, build an enclosure, get an animal, buy the ticket office.
-- This service also keeps the "ZooRating" and "GatesOpen" attributes up to date.
--
-- Her model is built from blocks here. To use a Blender model instead, import a part named
-- "Zookeeper" into ReplicatedStorage > Assets (facing -Z like the other models).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local Story = require(Shared:WaitForChild("Story"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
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

local rng = Random.new()
local keeper: Model
local bubble: BillboardGui
-- The dialogue each player was last sent, so only that one can be finished.
local talking: { [Player]: string } = {}
local lastObjective: { [Player]: string } = {}
local greeted: { [Player]: boolean } = {}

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
	{ 5, 2, 10, 6, 3, 11, WHITE }, { 11, 2, 10, 12, 3, 11, WHITE },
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

local function buildModel(): Model
	local model = Instance.new("Model")
	model.Name = "Zookeeper"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = true -- players bump into her rather than walk through
	root.Transparency = 1
	root.Size = Vector3.new(5, 5.6, 4)
	root.CFrame = CFrame.new(0, 2.8, 0)
	root.PivotOffset = CFrame.new(0, -2.8, 0) -- pivot at her feet
	root.Parent = model
	model.PrimaryPart = root

	local imported = AssetLibrary.Find("Zookeeper")
	if imported then
		local part = imported:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CFrame = CFrame.new(0, part.Size.Y / 2, 0)
		part.Parent = model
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
			part.Size = block.Size
			part.CFrame = CFrame.new(block.At)
			part.Parent = model
		end
	end
	return model
end

local function makeLabel(parent: Instance, text: string, height: number, offset: number, color: Color3): BillboardGui
	local gui = Instance.new("BillboardGui")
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

local function onTalk(player: Player)
	local owner = PlotService.GetOwner()
	if player ~= owner then
		PlotService.Notify(player, if owner then ("This is %s's zoo."):format(owner.DisplayName) else "Loading the zoo...")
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
		ZookeeperService.Say(player, "Chat", { Story.Chat[rng:NextInteger(1, #Story.Chat)] })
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
	end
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

-- Objectives and rating ------------------------------------------------------------------

local function setAttr(player: Player, name: string, value: any)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

local function update()
	local owner = PlotService.GetOwner()
	local ownerData = if owner then PlayerData.Get(owner) else nil
	local rating = if ownerData then ZooRating.Compute(ownerData) else 0
	local open = ownerData ~= nil and ownerData.TicketOffice
	local someoneToMeet = false

	for _, player in Players:GetPlayers() do
		setAttr(player, "ZooRating", rating)
		setAttr(player, "GatesOpen", open)
		local key, target = objectiveFor(player)
		setAttr(player, "Objective", if key then Story.Objectives[key] else nil)
		setAttr(player, "ObjectiveTarget", target)
		if key == "MeetKeeper" then
			someoneToMeet = true
			tryGreet(player)
		end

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
end

function ZookeeperService.Start()
	keeper = buildModel()
	local spot = Landmarks.KeeperPosition
	local look = Landmarks.KeeperLooksAt
	keeper:PivotTo(CFrame.lookAt(spot, Vector3.new(look.X, spot.Y, look.Z)))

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

	keeper.Parent = Workspace

	dialogueDone.OnServerEvent:Connect(onDialogueDone)
	Players.PlayerRemoving:Connect(function(player)
		talking[player] = nil
		lastObjective[player] = nil
		greeted[player] = nil
	end)

	task.spawn(function()
		while true do
			update()
			task.wait(0.5)
		end
	end)
end

-- After a data reset (Studio), so she greets the player again.
function ZookeeperService.Reset(player: Player)
	greeted[player] = nil
	talking[player] = nil
	lastObjective[player] = nil
end

return ZookeeperService
