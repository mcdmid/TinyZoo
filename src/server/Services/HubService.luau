--!strict
-- Zoo Island (Cam, 16 Dec): the visiting hub. A round, sunny island with a ring of wooden
-- billboards, one per zoo (10-20 of them: the most liked, then zoos open right now). Each
-- billboard shows a live little copy of its zoo through the owner's billboard photo camera
-- (drawn on players' devices: client/World/Billboards), with the zoo's likes pinned to its
-- wooden frame as little yellow hearts. Tap a billboard to fly to that zoo's car park; the
-- airplane in the middle flies you home or to a zoo code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Airplane = require(Shared:WaitForChild("Airplane"))
local ZooCard = require(Shared:WaitForChild("ZooCard"))
local VisitService = require(script.Parent:WaitForChild("VisitService"))

local HubService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local hubRemote = remotes:WaitForChild("Hub") :: RemoteFunction
local openTravel = remotes:WaitForChild("TravelOpen") :: RemoteEvent
local cfg = Config.Visiting

local GROUND = 5
local RING = 62 -- billboards stand in a circle this far from the middle
local BOARD_W, BOARD_H = 16, 10

local C = {
	Sea = Color3.fromRGB(110, 200, 235),
	SeaDeep = Color3.fromRGB(80, 170, 220),
	Sand = Color3.fromRGB(246, 226, 172),
	Grass = Color3.fromRGB(132, 200, 100),
	Cobble = Color3.fromRGB(226, 170, 120),
	Wood = Color3.fromRGB(185, 130, 79),
	WoodDark = Color3.fromRGB(143, 96, 64),
	Cream = Color3.fromRGB(255, 244, 224),
	Heart = Color3.fromRGB(255, 214, 92),
	Leaf = Color3.fromRGB(111, 191, 98),
	Trunk = Color3.fromRGB(176, 128, 84),
}

local world: Folder
local boardsFolder: Folder
local cards: { ZooCard.Card } = {}

local function part(parent: Instance, size: Vector3, cf: CFrame, colour: Color3, shape: Enum.PartType?, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Parent = parent
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder's axis to point up

local function disc(parent: Instance, radius: number, top: number, thick: number, colour: Color3, collide: boolean?)
	part(parent, Vector3.new(thick, radius * 2, radius * 2), CFrame.new(0, top - thick / 2, 0) * UPRIGHT, colour, Enum.PartType.Cylinder, collide)
end

local function palm(parent: Instance, at: Vector3, lean: number)
	local up = GROUND
	for i = 0, 5 do
		part(parent, Vector3.new(1.4, 2, 1.4), CFrame.new(at + Vector3.new(i * lean * 0.3, up + 1 + i * 2, 0)), if i % 2 == 0 then C.Trunk else C.WoodDark)
	end
	local top = at + Vector3.new(6 * lean * 0.3, up + 13, 0)
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		part(parent, Vector3.new(7, 0.6, 2.2), CFrame.new(top) * CFrame.Angles(0, a, math.rad(-18)) * CFrame.new(3.2, -0.6, 0), C.Leaf)
	end
	part(parent, Vector3.new(1.2, 1.2, 1.2), CFrame.new(top + Vector3.new(0.6, -1, 0.4)), C.WoodDark, Enum.PartType.Ball)
end

local function sign(parent: Instance, text: string, cf: CFrame, w: number, h: number)
	local board = part(parent, Vector3.new(w, h, 0.5), cf, C.Wood)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = C.Cream
	label.Text = text
	label.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = label
	gui.Parent = board
	return board
end

local function buildIsland()
	world = Instance.new("Folder")
	world.Name = "ZooIsland"
	-- Sea (you can paddle in the shallows; invisible walls keep you near the island).
	part(world, Vector3.new(3000, 2, 3000), CFrame.new(0, GROUND - 2.2, 0), C.SeaDeep)
	disc(world, 120, GROUND - 1.1, 0.4, C.Sea, false)
	disc(world, 100, GROUND - 0.4, 2, C.Sand)
	disc(world, 86, GROUND, 1, C.Grass)
	disc(world, 18, GROUND + 0.15, 0.3, C.Cobble)
	-- Paths from the plaza out to the billboards.
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + math.pi / 4
		part(world, Vector3.new(5, 0.3, RING - 20), CFrame.new(0, GROUND + 0.15, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -(RING - 20) / 2 - 16), C.Cobble)
	end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2 + 0.2
		palm(world, Vector3.new(math.cos(a) * 92, 0, math.sin(a) * 92), if i % 2 == 0 then 1 else -1)
	end
	-- Invisible walls round the shallows.
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		local wall = part(world, Vector3.new(24, 60, 2), CFrame.new(math.cos(a) * 112, GROUND + 25, math.sin(a) * 112) * CFrame.Angles(0, -a + math.pi / 2, 0), C.Sea)
		wall.Transparency = 1
		wall.CanQuery = false
	end
	sign(world, "🏝️ Zoo Island", CFrame.new(0, GROUND + 9, -17) * CFrame.Angles(0, math.pi, 0), 16, 4)
	part(world, Vector3.new(0.8, 9, 0.8), CFrame.new(-6, GROUND + 4.5, -17), C.WoodDark)
	part(world, Vector3.new(0.8, 9, 0.8), CFrame.new(6, GROUND + 4.5, -17), C.WoodDark)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "IslandSpawn"
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(0, GROUND + 0.5, 10)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = world

	local plane, door = Airplane.Build()
	plane:ScaleTo(0.8)
	plane:PivotTo(CFrame.new(0, GROUND, 0) * CFrame.Angles(0, math.rad(90), 0))
	plane.Parent = world
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Airplane"
	prompt.ActionText = "Fly ✈"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		openTravel:FireClient(player)
	end)

	boardsFolder = Instance.new("Folder")
	boardsFolder.Name = "Billboards"
	boardsFolder.Parent = world
	world.Parent = Workspace
end

-- One billboard: posts, a wooden frame with heart pins for its likes, a name plank, and the
-- picture board (the client fills it with a ViewportFrame).
local function billboard(index: number, total: number, card: ZooCard.Card, open: boolean)
	local a = (index - 1) / total * math.pi * 2
	local at = Vector3.new(math.cos(a) * RING, GROUND, math.sin(a) * RING)
	local face = CFrame.lookAt(at, Vector3.new(0, GROUND, 0)) -- front (-Z) faces the plaza
	local model = Instance.new("Model")
	model.Name = "Billboard" .. index
	local mid = BOARD_H / 2 + 4
	for _, x in { -BOARD_W / 2 + 1, BOARD_W / 2 - 1 } do
		part(model, Vector3.new(1, mid + BOARD_H / 2, 1), face * CFrame.new(x, (mid + BOARD_H / 2) / 2, 0.6), C.WoodDark)
	end
	local board = part(model, Vector3.new(BOARD_W, BOARD_H, 0.4), face * CFrame.new(0, mid, 0), C.Cream)
	board.Name = "Picture"
	board:SetAttribute("U", card.U)
	board:SetAttribute("N", card.N)
	board:SetAttribute("L", card.L)
	board:SetAttribute("Open", open)
	-- Frame.
	local t = 0.9
	part(model, Vector3.new(BOARD_W + t * 2, t, 0.8), face * CFrame.new(0, mid + BOARD_H / 2 + t / 2, -0.1), C.Wood)
	part(model, Vector3.new(BOARD_W + t * 2, t, 0.8), face * CFrame.new(0, mid - BOARD_H / 2 - t / 2, -0.1), C.Wood)
	part(model, Vector3.new(t, BOARD_H, 0.8), face * CFrame.new(-BOARD_W / 2 - t / 2, mid, -0.1), C.Wood)
	part(model, Vector3.new(t, BOARD_H, 0.8), face * CFrame.new(BOARD_W / 2 + t / 2, mid, -0.1), C.Wood)
	-- Likes: a yellow heart-ish pin on the frame for each (up to 30), working round from the top.
	local pins = math.min(card.L, 30)
	local perimeter = (BOARD_W + BOARD_H) * 2
	for i = 1, pins do
		local d = (i - 0.5) / 30 * perimeter
		local x, y
		if d < BOARD_W then
			x, y = -BOARD_W / 2 + d, BOARD_H / 2 + t / 2
		elseif d < BOARD_W + BOARD_H then
			x, y = BOARD_W / 2 + t / 2, BOARD_H / 2 - (d - BOARD_W)
		elseif d < BOARD_W * 2 + BOARD_H then
			x, y = BOARD_W / 2 - (d - BOARD_W - BOARD_H), -BOARD_H / 2 - t / 2
		else
			x, y = -BOARD_W / 2 - t / 2, -BOARD_H / 2 + (d - BOARD_W * 2 - BOARD_H)
		end
		local pin = part(model, Vector3.new(0.7, 0.7, 0.7), face * CFrame.new(x, mid + y, -0.55), C.Heart, Enum.PartType.Ball, false)
		pin.Name = "LikePin"
	end
	-- Name plank on top.
	local label = ("%s's zoo  ·  💛 %d"):format(card.N, card.L)
	sign(model, label, face * CFrame.new(0, mid + BOARD_H / 2 + 2.2, -0.2), BOARD_W * 0.8, 2.4)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = if open then ("%s's zoo  ·  keeper's here 🟢"):format(card.N) else ("%s's zoo  ·  keeper away 💤"):format(card.N)
	prompt.ActionText = "Fly there ✈"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = board
	prompt.Triggered:Connect(function(player)
		-- Same path as the travel menu's code box, so all the checks live in VisitService.
		local ok, msg = HubService.Travel(player, card.U)
		if not ok and msg then
			(remotes:WaitForChild("Notice") :: RemoteEvent):FireClient(player, msg)
		end
	end)
	model.Parent = boardsFolder
end

-- A sample zoo for Studio previews (no saved zoos to show yet).
local function demoCards(): { ZooCard.Card }
	local out = {}
	for i = 1, 6 do
		table.insert(out, {
			V = 1, U = -i, N = "Sample " .. i, C = "", L = (i * 7) % 31,
			Ar = { "Starter" }, Pl = {}, Pa = "", Am = {}, De = {}, Tk = i % 2 == 0, Ph = {}, At = os.time(),
		} :: ZooCard.Card)
	end
	return out
end

local function refresh()
	local ids = VisitService.ListZoos(cfg.HubZoos)
	local list: { ZooCard.Card } = {}
	local open: { [number]: boolean } = {}
	for _, id in ids do
		local card = VisitService.LoadCard(id)
		if card then
			table.insert(list, card)
			open[id] = VisitService.IsOpen(id)
		end
	end
	if #list == 0 then
		list = demoCards()
	end
	cards = list
	boardsFolder:ClearAllChildren()
	for i, card in list do
		billboard(i, math.max(#list, 10), card, open[card.U] == true)
	end
	local rev = Workspace:GetAttribute("HubCardsRev")
	Workspace:SetAttribute("HubCardsRev", (if type(rev) == "number" then rev else 0) + 1)
end

-- Travel from a billboard (hooked up by VisitService's remote handler logic).
function HubService.Travel(player: Player, userId: number): (boolean, string?)
	if userId <= 0 then
		return false, "That's a sample zoo. Real zoos appear here once players have saved zoos."
	end
	return VisitService.Invoke(player, "GoUser", userId)
end

function HubService.Start()
	buildIsland()
	hubRemote.OnServerInvoke = function(_player: Player, action: unknown): any
		return if action == "Cards" then cards else nil
	end
	refresh()
	task.spawn(function()
		while true do
			VisitService.ListHub()
			task.wait(30)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(300)
			refresh()
		end
	end)
end

return HubService
