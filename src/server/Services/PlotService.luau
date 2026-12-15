--!strict
-- The four enclosure plots. Empty plots show a "+" marker and a prompt to build; the player
-- picks one of PenCatalog.StarterChoices, pays for it, and it pops in. A built plot with room
-- offers the animal gacha (GachaService).
--
-- For now the server's zoo belongs to one player (the first to join): the plots are built
-- from their save, and only they can build or spin. Others can walk round and watch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local AnimalService = require(script.Parent:WaitForChild("AnimalService"))

local PlotService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local plotPrompt = remotes:WaitForChild("PlotPrompt") :: RemoteEvent
local buildPen = remotes:WaitForChild("BuildPen") :: RemoteFunction
local notice = remotes:WaitForChild("Notice") :: RemoteEvent

local POP_STAGGER = 0.09 -- seconds between each piece popping in

local root: Folder
local owner: Player? = nil
local plotModels: { [number]: Model } = {}
local prompts: { [number]: ProximityPrompt } = {}
local busy: { [Player]: boolean } = {}

local function key(plot: number): string
	return tostring(plot)
end

-- The owner's saved enclosure on a plot, if any.
function PlotService.GetPlot(plot: number): PlayerData.Plot?
	if not owner then
		return nil
	end
	local data = PlayerData.Get(owner)
	return if data then data.Plots[key(plot)] else nil
end

function PlotService.GetOwner(): Player?
	return owner
end

function PlotService.Notify(player: Player, text: string)
	notice:FireClient(player, text)
end

-- Shows the right prompt text for a plot: build, add an animal, or nothing when full.
function PlotService.UpdatePrompt(plot: number)
	local prompt = prompts[plot]
	if not prompt then
		return
	end
	local saved = PlotService.GetPlot(plot)
	if not saved then
		prompt.ObjectText = "Empty plot"
		prompt.ActionText = "Build an enclosure"
		prompt.Enabled = true
		return
	end
	local pen = PenCatalog.ById[saved.Pen]
	local count = AnimalService.Count(plot)
	prompt.ObjectText = ("%s (%d/%d)"):format(if pen then pen.Name else "Enclosure", count, Config.MaxAnimalsPerPen)
	prompt.ActionText = "Add an animal"
	prompt.Enabled = count < Config.MaxAnimalsPerPen
end

local function makeMarker(plot: number, parent: Instance)
	local centre = ZooPlots.Centres[plot]
	local marker = AssetLibrary.Get("PlotMarker_Plus")
	if marker then
		local m = marker:Clone()
		m.Anchored = true
		m.CFrame = CFrame.new(centre + Vector3.new(0, 3.438, 0))
		m.Parent = parent
	end
	local sign = Instance.new("BillboardGui")
	sign.Name = "BuildHereSign"
	sign.Size = UDim2.new(0, 200, 0, 44)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	sign.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 231)
	label.TextStrokeColor3 = Color3.fromRGB(92, 64, 51)
	label.TextStrokeTransparency = 0
	label.Text = "Build an enclosure!"
	label.Parent = sign
	sign.Parent = parent
	return sign
end

-- Solid pieces of an enclosure, as boxes on the ground for the animals to walk round.
local function obstaclesFor(pen: PenCatalog.Pen, centre: Vector3): { AnimalService.Box }
	local boxes = {}
	for _, piece in pen.Pieces do
		local template = if piece.Solid then AssetLibrary.Get(piece.Name) else nil
		if template then
			local p = centre + piece.Offset
			local hx, hz = template.Size.X / 2, template.Size.Z / 2
			if piece.Turn % 2 == 1 then
				hx, hz = hz, hx
			end
			table.insert(boxes, { MinX = p.X - hx, MaxX = p.X + hx, MinZ = p.Z - hz, MaxZ = p.Z + hz })
		end
	end
	return boxes
end

-- Rebuilds one plot from the owner's save. With pop, the enclosure bounces in piece by piece.
local function renderPlot(plot: number, pop: boolean)
	local old = plotModels[plot]
	if old then
		old:Destroy()
	end
	AnimalService.ClearPen(plot)

	local centre = ZooPlots.Centres[plot]
	local model = Instance.new("Model")
	model.Name = "Plot" .. plot
	-- Stream the whole enclosure in at once so the pop animation sees every piece.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.WorldPivot = CFrame.new(centre)

	local anchor = Instance.new("Part")
	anchor.Name = "PromptAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(centre + Vector3.new(0, 3, 0))
	anchor.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 18
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = anchor
	prompts[plot] = prompt
	prompt.Triggered:Connect(function(player)
		PlotService.OnPrompt(player, plot)
	end)

	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	if saved and pen then
		local startAt = Workspace:GetServerTimeNow()
		for i, piece in pen.Pieces do
			local template = AssetLibrary.Get(piece.Name)
			if template then
				local part = template:Clone()
				part.Anchored = true
				part.CFrame = CFrame.new(centre + piece.Offset) * CFrame.Angles(0, math.rad(90 * piece.Turn), 0)
				if pop then
					part:SetAttribute("PopAt", startAt + (i - 1) * POP_STAGGER)
					part:SetAttribute("PopFromGround", true)
				end
				part.Parent = model
			end
		end
		if pop then
			model:SetAttribute("PopAt", startAt)
		end
		AnimalService.SetPen(plot, centre, ZooPlots.Size, obstaclesFor(pen, centre))
		for _, id in saved.Animals do
			AnimalService.AddAnimal(plot, id, false)
		end
	else
		makeMarker(plot, model)
	end

	model.Parent = root
	plotModels[plot] = model
	PlotService.UpdatePrompt(plot)
end

local function renderAll()
	for plot in ZooPlots.Centres do
		renderPlot(plot, false)
	end
end

function PlotService.OnPrompt(player: Player, plot: number)
	if player ~= owner then
		PlotService.Notify(player, if owner then ("This is %s's zoo."):format(owner.DisplayName) else "Loading the zoo...")
		return
	end
	local saved = PlotService.GetPlot(plot)
	if not saved then
		plotPrompt:FireClient(player, plot, "Build")
	elseif AnimalService.Count(plot) < Config.MaxAnimalsPerPen then
		plotPrompt:FireClient(player, plot, "Gacha", saved.Pen)
	end
end

-- Player picked an enclosure in the build menu.
local function onBuildPen(player: Player, plot: unknown, penId: unknown): (boolean, string?)
	if player ~= owner then
		return false, "Only the zoo's owner can build here."
	end
	if type(plot) ~= "number" or ZooPlots.Centres[plot] == nil or type(penId) ~= "string" then
		return false, "Something went wrong."
	end
	if not table.find(PenCatalog.StarterChoices, penId) then
		return false, "That enclosure isn't available yet."
	end
	local data = PlayerData.Get(player)
	if not data or busy[player] then
		return false, "One moment..."
	end
	if data.Plots[key(plot)] then
		return false, "This plot already has an enclosure."
	end
	local pen = PenCatalog.ById[penId]
	if not PlayerData.SpendCoins(player, pen.Cost) then
		return false, ("You need %d coins for this one."):format(pen.Cost)
	end
	busy[player] = true
	data.Plots[key(plot)] = { Pen = penId, Animals = {} }
	renderPlot(plot, true)
	busy[player] = nil
	return true, nil
end

local function claimZoo(player: Player)
	if owner ~= nil or player.Parent == nil then
		return
	end
	owner = player
	renderAll()
end

local function watchPlayer(player: Player)
	if player:GetAttribute("DataLoaded") then
		claimZoo(player)
	else
		player:GetAttributeChangedSignal("DataLoaded"):Once(function()
			claimZoo(player)
		end)
	end
end

-- Rebuilds every plot from the owner's save (after a data reset, for example).
function PlotService.Refresh(player: Player)
	if player == owner then
		renderAll()
	end
end

function PlotService.Start()
	root = Instance.new("Folder")
	root.Name = "ZooPlots"
	root.Parent = Workspace

	buildPen.OnServerInvoke = onBuildPen
	renderAll() -- empty plots until someone's zoo loads

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(watchPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		if player ~= owner then
			return
		end
		owner = nil
		renderAll()
		-- Hand the zoo to whoever else is here.
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("DataLoaded") then
				claimZoo(other)
				break
			end
		end
	end)
end

return PlotService
