--!strict
-- Zoo Island's billboard pictures, drawn on this device (Cam, 16 Dec). Each billboard's board
-- gets a SurfaceGui; the nearest few show a live little copy of their zoo (ZooCard.Build) in a
-- ViewportFrame, seen through the owner's billboard photo camera. Billboards further away
-- show a soft name card instead, so phones only ever draw a couple of mini zoos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local ZooCard = require(Shared:WaitForChild("ZooCard"))

local Billboards = {}

local LIVE = 3 -- how many billboards draw their zoo at once
local LIVE_RANGE = 70 -- and only within this many studs
if StoreVideo.On() then -- filming the store video (Studio only): the wide shot shows them all
	LIVE, LIVE_RANGE = math.huge, math.huge
end

local hubRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Hub") :: RemoteFunction

type Board = { Part: BasePart, Card: ZooCard.Card?, Gui: SurfaceGui, View: ViewportFrame, Label: TextLabel, Live: boolean }

local boards: { Board } = {}
local cardsByUser: { [number]: ZooCard.Card } = {}

local function makeGui(part: BasePart): Board
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Picture"
	gui.ResetOnSpawn = false -- or the picture is gone for good once the character spawns
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 32
	gui.LightInfluence = 0
	gui.Adornee = part
	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundColor3 = Color3.fromRGB(196, 232, 248)
	view.Ambient = Color3.fromRGB(190, 190, 190)
	view.LightColor = Color3.fromRGB(255, 244, 226)
	view.LightDirection = Vector3.new(-0.5, -1, -0.3)
	view.Parent = gui
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(110, 82, 60)
	label.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.12, 0)
	pad.PaddingRight = UDim.new(0.12, 0)
	pad.PaddingTop = UDim.new(0.28, 0)
	pad.PaddingBottom = UDim.new(0.28, 0)
	pad.Parent = label
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { Part = part, Card = nil, Gui = gui, View = view, Label = label, Live = false }
end

local function setLive(board: Board, live: boolean)
	if board.Live == live then
		return
	end
	board.Live = live
	board.View:ClearAllChildren()
	local card = board.Card
	board.Label.Visible = not live or card == nil
	local name = board.Part:GetAttribute("N")
	board.Label.Text = ("🦒 %s's zoo"):format(tostring(name or "A"))
	if not live or not card then
		return
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 50
	camera.CFrame = ZooCard.Camera(card)
	camera.Parent = board.View
	board.View.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = board.View
	local ok, err = pcall(function()
		ZooCard.Build(card).Parent = world
	end)
	if not ok then
		warn("[Billboards] " .. tostring(err))
	end
end

local function addBoard(part: Instance)
	if part.Name ~= "Picture" or not part:IsA("BasePart") then
		return
	end
	for _, board in boards do
		if board.Part == part then
			return
		end
	end
	local board = makeGui(part)
	local u = part:GetAttribute("U")
	board.Card = if type(u) == "number" then cardsByUser[u] else nil
	board.Live = true
	setLive(board, false)
	table.insert(boards, board)
end

local arrivals: RBXScriptConnection? = nil -- billboards that reach this device late
local round = 0

local function rebuild()
	round += 1
	local mine = round
	if arrivals then
		arrivals:Disconnect()
		arrivals = nil
	end
	for _, board in boards do
		board.Gui:Destroy()
	end
	boards = {}
	local ok, list = pcall(function()
		return hubRemote:InvokeServer("Cards")
	end)
	if mine ~= round then
		return -- a newer list came in meanwhile
	end
	cardsByUser = {}
	if ok and type(list) == "table" then
		for _, card in list do
			if type(card) == "table" and type(card.U) == "number" then
				cardsByUser[card.U] = card
			end
		end
	end
	local island = Workspace:WaitForChild("ZooIsland", 30)
	local folder = island and island:WaitForChild("Billboards", 10)
	if not folder or mine ~= round then
		return
	end
	arrivals = folder.DescendantAdded:Connect(addBoard)
	for _, part in folder:GetDescendants() do
		addBoard(part)
	end
end

function Billboards.Start()
	if Workspace:GetAttribute("ServerMode") ~= "Hub" then
		return
	end
	task.spawn(rebuild)
	Workspace:GetAttributeChangedSignal("HubCardsRev"):Connect(function()
		task.wait(1)
		rebuild()
	end)
	task.spawn(function()
		while true do
			task.wait(0.75)
			local camera = Workspace.CurrentCamera
			local from = camera.Focus.Position
			local order = table.clone(boards)
			table.sort(order, function(a: Board, b: Board)
				return (a.Part.Position - from).Magnitude < (b.Part.Position - from).Magnitude
			end)
			for i, board in order do
				setLive(board, i <= LIVE and (board.Part.Position - from).Magnitude < LIVE_RANGE)
			end
		end
	end)
end

return Billboards
