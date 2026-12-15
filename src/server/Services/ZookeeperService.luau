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

local SKIN = Color3.fromRGB(240, 196, 150)
local SHIRT = Color3.fromRGB(196, 170, 112)
local SHORTS = Color3.fromRGB(92, 128, 72)
local BOOTS = Color3.fromRGB(110, 74, 48)
local HAIR = Color3.fromRGB(150, 84, 46)
local HAT = Color3.fromRGB(222, 196, 140)
local BAND = Color3.fromRGB(92, 128, 72)
local DARK = Color3.fromRGB(46, 36, 30)

-- Size and centre (from her feet, +X = her left, -Z = her front) of each block.
local BLOCKS: { { Name: string, Size: Vector3, At: Vector3, Color: Color3 } } = {
	{ Name = "BootL", Size = Vector3.new(0.8, 0.5, 1.0), At = Vector3.new(-0.5, 0.25, -0.1), Color = BOOTS },
	{ Name = "BootR", Size = Vector3.new(0.8, 0.5, 1.0), At = Vector3.new(0.5, 0.25, -0.1), Color = BOOTS },
	{ Name = "LegL", Size = Vector3.new(0.7, 0.7, 0.7), At = Vector3.new(-0.5, 0.85, 0), Color = SKIN },
	{ Name = "LegR", Size = Vector3.new(0.7, 0.7, 0.7), At = Vector3.new(0.5, 0.85, 0), Color = SKIN },
	{ Name = "Shorts", Size = Vector3.new(1.9, 0.6, 1.1), At = Vector3.new(0, 1.5, 0), Color = SHORTS },
	{ Name = "Shirt", Size = Vector3.new(1.9, 1.4, 1.1), At = Vector3.new(0, 2.5, 0), Color = SHIRT },
	{ Name = "Pocket", Size = Vector3.new(0.45, 0.4, 0.05), At = Vector3.new(-0.45, 2.75, -0.575), Color = SHORTS },
	{ Name = "ArmL", Size = Vector3.new(0.55, 1.2, 0.6), At = Vector3.new(-1.25, 2.55, 0), Color = SHIRT },
	{ Name = "ArmR", Size = Vector3.new(0.55, 1.2, 0.6), At = Vector3.new(1.25, 2.55, 0), Color = SHIRT },
	{ Name = "HandL", Size = Vector3.new(0.5, 0.45, 0.55), At = Vector3.new(-1.25, 1.72, 0), Color = SKIN },
	{ Name = "HandR", Size = Vector3.new(0.5, 0.45, 0.55), At = Vector3.new(1.25, 1.72, 0), Color = SKIN },
	{ Name = "Head", Size = Vector3.new(1.7, 1.6, 1.6), At = Vector3.new(0, 4.0, 0), Color = SKIN },
	{ Name = "Hair", Size = Vector3.new(1.8, 1.3, 0.5), At = Vector3.new(0, 3.95, 0.6), Color = HAIR },
	{ Name = "Plait", Size = Vector3.new(0.45, 1.1, 0.45), At = Vector3.new(0, 3.0, 0.8), Color = HAIR },
	{ Name = "Fringe", Size = Vector3.new(1.8, 0.35, 0.3), At = Vector3.new(0, 4.62, -0.7), Color = HAIR },
	{ Name = "EyeL", Size = Vector3.new(0.25, 0.35, 0.05), At = Vector3.new(-0.38, 4.05, -0.82), Color = DARK },
	{ Name = "EyeR", Size = Vector3.new(0.25, 0.35, 0.05), At = Vector3.new(0.38, 4.05, -0.82), Color = DARK },
	{ Name = "CheekL", Size = Vector3.new(0.3, 0.15, 0.05), At = Vector3.new(-0.6, 3.7, -0.82), Color = Color3.fromRGB(240, 150, 140) },
	{ Name = "CheekR", Size = Vector3.new(0.3, 0.15, 0.05), At = Vector3.new(0.6, 3.7, -0.82), Color = Color3.fromRGB(240, 150, 140) },
	{ Name = "Smile", Size = Vector3.new(0.4, 0.1, 0.05), At = Vector3.new(0, 3.55, -0.82), Color = DARK },
	{ Name = "HatBrim", Size = Vector3.new(2.5, 0.2, 2.4), At = Vector3.new(0, 4.9, 0), Color = HAT },
	{ Name = "HatBand", Size = Vector3.new(1.85, 0.2, 1.75), At = Vector3.new(0, 5.1, 0), Color = BAND },
	{ Name = "HatTop", Size = Vector3.new(1.7, 0.45, 1.6), At = Vector3.new(0, 5.42, 0), Color = HAT },
}

local function buildModel(): Model
	local model = Instance.new("Model")
	model.Name = "Zookeeper"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = true -- players bump into her rather than walk through
	root.Transparency = 1
	root.Size = Vector3.new(2.6, 5.6, 2)
	root.CFrame = CFrame.new(0, 2.8, 0)
	root.PivotOffset = CFrame.new(0, -2.8, 0) -- pivot at her feet
	root.Parent = model
	model.PrimaryPart = root

	local imported = AssetLibrary.Get("Zookeeper")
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
