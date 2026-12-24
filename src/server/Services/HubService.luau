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
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local VisitService = require(script.Parent:WaitForChild("VisitService"))
local IslandKit = require(script.Parent:WaitForChild("IslandKit"))
local EarlyArrivals = require(script.Parent:WaitForChild("EarlyArrivals"))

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


local function sign(parent: Instance, text: string, cf: CFrame, w: number, h: number, cream: boolean?)
	local board = part(parent, Vector3.new(w, h, 0.5), cf, if cream then C.Cream else C.Wood)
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
	label.TextColor3 = if cream then Color3.fromRGB(110, 82, 60) else C.Cream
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
	-- Cam's approved design (16 Dec, design/island/zoo_island.png): a round island with a
	-- foamy shore, sandy beach and grass; a cobbled plaza with the departures hut; a ring path
	-- in front of the billboards joined by four paths; the airplane on its pad to the south;
	-- palms round the beach, a lighthouse, bushes, log benches and string lights.
	local K = IslandKit
	local O = Vector3.zero
	K.Disc(world, O, 124, GROUND - 1.1, 0.4, K.Colors.Shallow)
	K.Disc(world, O, 106, GROUND - 0.9, 0.4, K.Colors.Foam)
	K.Disc(world, O, 100, GROUND - 0.4, 2, C.Sand, true)
	K.Disc(world, O, 86, GROUND, 1, C.Grass, true)
	K.Disc(world, O, 18, GROUND + 0.15, 0.3, C.Cobble)
	K.Disc(world, O, 16.6, GROUND + 0.2, 0.3, C.Cream)
	K.Disc(world, O, 15.6, GROUND + 0.25, 0.3, C.Cobble)
	-- The ring path (short tangent slabs) and four paths out to it.
	local segs = 48
	for i = 0, segs - 1 do
		local a = (i + 0.5) / segs * math.pi * 2
		local r = (RING - 8)
		part(world, Vector3.new(6, 0.3, r * 2 * math.pi / segs + 0.6), CFrame.new(math.cos(a) * r, GROUND + 0.15, math.sin(a) * r) * CFrame.Angles(0, -a, 0), C.Cobble)
	end
	for k = 0, 3 do
		local a = k / 4 * math.pi * 2 + math.pi / 4
		local len = RING - 8 - 17
		part(world, Vector3.new(5, 0.3, len), CFrame.new(0, GROUND + 0.15, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -(len / 2 + 17)), C.Cobble)
	end
	-- The airplane's pad, in front of the hut's door.
	part(world, Vector3.new(18, 0.3, 22), CFrame.new(0, GROUND + 0.15, 35), C.Cobble)
	K.Hut(world, Vector3.new(0, GROUND, 0), "Zoo Island")
	K.Lighthouse(world, Vector3.new(66, GROUND, 66))
	K.StringLights(world, Vector3.new(-9, GROUND, 23), Vector3.new(9, GROUND, 23))
	local rng = Random.new(16)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2 + 0.2
		K.Palm(world, Vector3.new(math.cos(a) * 92, GROUND, math.sin(a) * 92), rng:NextNumber(0, 6.28))
	end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2 + math.pi / 8
		K.Decor(world, "Dec_FloweringBush", Vector3.new(math.cos(a) * 44, GROUND, math.sin(a) * 44), 0)
	end
	for i = 0, 3 do
		local a = i / 4 * math.pi * 2
		K.Decor(world, "Dec_LogBench", Vector3.new(math.cos(a) * 22, GROUND, math.sin(a) * 22), -a + math.pi / 2)
	end
	for _ = 1, 220 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(20, 84)
		local spoke = (a - math.pi / 4) % (math.pi / 2)
		local nearSpoke = math.min(spoke, math.pi / 2 - spoke) * r < 4
		local onPath = math.abs(r - (RING - 8)) < 4.5 or math.abs(r - RING) < 4 or nearSpoke
		if not onPath then
			K.Flower(world, Vector3.new(math.cos(a) * r, GROUND, math.sin(a) * r), rng)
		end
	end
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		local wall = part(world, Vector3.new(24, 60, 2), CFrame.new(math.cos(a) * 104, GROUND + 25, math.sin(a) * 104) * CFrame.Angles(0, -a + math.pi / 2, 0), C.Sea)
		wall.Transparency = 1
		wall.CanQuery = false
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "IslandSpawn"
	spawn.Anchored = true
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(0, GROUND + 0.5, 15)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = world

	local plane, door = Airplane.Build()
	plane:ScaleTo(0.8)
	plane:PivotTo(CFrame.new(0, GROUND, 37) * CFrame.Angles(0, math.pi, 0))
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
	EarlyArrivals.MoveTo(spawn.CFrame)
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
	sign(model, label, face * CFrame.new(0, mid + BOARD_H / 2 + 2.2, -0.2), BOARD_W * 0.8, 2.4, true)
	-- The keeper lamp on top (Cam's approved design): a glowing green lantern while the
	-- keeper's home, a sleepy moon while they're away.
	local lampAt = face * CFrame.new(0, mid + BOARD_H / 2 + 4.6, -0.2)
	if open then
		local lamp = part(model, Vector3.new(1.6, 1.9, 1.6), lampAt, Color3.fromRGB(158, 240, 138), Enum.PartType.Ball, false)
		lamp.Material = Enum.Material.Neon
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(158, 240, 138)
		glow.Range = 10
		glow.Parent = lamp
		part(model, Vector3.new(0.2, 0.6, 0.2), lampAt * CFrame.new(0, 1.2, 0), C.WoodDark, nil, false)
	else
		local anchor = part(model, Vector3.new(0.2, 0.2, 0.2), lampAt, C.Cream, nil, false)
		anchor.Name = "AwayMoon"
		anchor.Transparency = 1
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(3, 3)
		gui.LightInfluence = 0
		gui.MaxDistance = 120
		local moon = Instance.new("TextLabel")
		moon.BackgroundTransparency = 1
		moon.Size = UDim2.fromScale(1, 1)
		moon.TextScaled = true
		moon.Text = "🌙"
		moon.Parent = gui
		gui.Parent = anchor
	end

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
	if StoreVideo.On() then
		local FilmZoo = require(script.Parent.Parent:WaitForChild("StudioTools"):WaitForChild("FilmZoo")) :: any
		return FilmZoo.Cards(PlayerData.Blank())
	end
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
		if card and card.G ~= "Closed" then -- closed gates stay off the island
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
